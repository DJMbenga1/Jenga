class_name WorkerVisual
extends Node3D
## Puts a WorkerLook on its feet: places every part each frame, bends arms and legs to where hands and
## feet want to be, and hands everything over to the ragdoll when that fails.
##
## Poses are written for a worker of standard size. _fit() turns them into poses for this one.

const INK := Color("241d24")
const STD_HAND_Y := 0.55
const STD_SHOULDER_Y := 0.88
const LIMP := ["torso", "hips", "head", "hat", "upper_0", "fore_0", "hand_0", "upper_1", "fore_1", "hand_1",
		"thigh_0", "shin_0", "foot_0", "thigh_1", "shin_1", "foot_1"]

static var _material_cache: Dictionary = {}

var look: WorkerLook
## Parts of the body by name, and where their joints are when standing straight.
var dims: Dictionary
var nodes: Dictionary = {}

var _root: Node3D
var _torso: Node3D
var _head: Node3D
var _hat: Node3D
var _hands: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _brows: Array[Node3D] = []
var _mouth: Node3D
## Wished-for hands: in standard poses, or exact when _exact is set.
var _want: Array[Vector3] = [Vector3(-0.44, 0.55, 0.05), Vector3(0.44, 0.55, 0.05)]
var _exact: Array[bool] = [false, false]
var _hip := Vector3.ZERO
var _arm: float = 0.5
var _hand_rest := Vector3.ZERO
var _shoulder_y: float = 0.8
var _leg_x: float = 0.15
var _stride: float = 1.0
var _waddle: float = 1.0
var _girth: float = 0.3
var _was_tumbling: bool = false
var _from: Dictionary = {}
var _squash: float = 0.0
var _squash_speed: float = 0.0
var _sway := Vector3.ZERO
var _sway_speed := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _last_fall: float = 0.0
var _gaze: float = 0.0
var _gaze_to: float = 0.0
var _gaze_wait: float = 1.0
var _tools: Dictionary = {}
var _marker: MeshInstance3D
var _name: Label3D
var _phase: float = 0.0
var _lean := Vector2.ZERO
var _blink: float = 2.0
var _air: float = 0.0
var _use_kick: float = 0.0
var _team: int = 0
var _skins: Array = []

## THROUGH: also seen through walls, as a flat shape in the colour of the company (tools).
## MARKED: marks where it can be seen, so that silhouette() can draw the rest (workers).
enum Show { THROUGH, MARKED, PLAIN }
## Width of the light edge around a silhouette, metres.
const OUTLINE := 0.05

static func toy_material(team: int, how := Show.THROUGH) -> BaseMaterial3D:
	var key := team + int(how) * 10
	if not _material_cache.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.45
		m.metallic_specular = 0.5
		if how == Show.THROUGH:
			m.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
			m.stencil_color = Color(UiTheme.TEAM_COLORS[team], 0.75)
		elif how == Show.MARKED:
			m.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
			m.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
			m.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
			m.stencil_reference = 1
		_material_cache[key] = m
	return _material_cache[key]


## Drawn over a worker wherever something is in front of them.
static func silhouette(team: int) -> ShaderMaterial:
	var key := team + 100
	if not _material_cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/silhouette.gdshader")
		m.set_shader_parameter("paint", Color("fff6e2"))
		m.set_shader_parameter("grow", OUTLINE)
		var fill := m.duplicate() as ShaderMaterial
		fill.set_shader_parameter("paint", UiTheme.TEAM_COLORS[team])
		fill.set_shader_parameter("grow", 0.0)
		fill.render_priority = 1  # Over the outlines of all their parts.
		m.next_pass = fill
		_material_cache[key] = m
	return _material_cache[key]


func setup(team: int, index: int, who: WorkerLook) -> void:
	look = who
	_team = team
	dims = who.parts(team)
	_waddle = WorkerLook.BODIES[who.body]["waddle"]
	_root = Node3D.new()
	add_child(_root)
	_hip = dims["torso"]["at"]
	_torso = _part("torso", _root)
	_part("hips", _root)
	_head = _part("head", _torso)
	_head.position -= _hip
	_hat = _part("hat", _head)
	_hat.position -= dims["head"]["at"]
	_mouth = _part("mouth", _head)
	_mouth.position -= dims["head"]["at"]
	for i in 2:
		for id: String in ["upper", "fore", "thigh", "shin"]:
			_part("%s_%d" % [id, i], _root)
		# The grip stays level for tools; the glove around it follows the arm.
		var grip := Node3D.new()
		_root.add_child(grip)
		_hands.append(grip)
		_part("hand_%d" % i, _root)
		_feet.append(_part("foot_%d" % i, _root))
		for id: String in ["eye", "brow"]:
			var n := _part("%s_%d" % [id, i], _head)
			n.position -= dims["head"]["at"]
			(_eyes if id == "eye" else _brows).append(n)
	var chest: AABB = dims["torso"]["box"]
	var shoulder: Vector3 = dims["upper_1"]["at"]
	_girth = chest.size.x * 0.5
	_shoulder_y = shoulder.y
	_arm = (shoulder.y - (dims["hand_1"]["at"] as Vector3).y)
	# Arms hang beside the body, however much of it there is.
	var out := maxf(shoulder.x + 0.07, _girth + 0.03)
	var aside := minf(out - shoulder.x, _arm * 0.6)
	_hand_rest = Vector3(shoulder.x + aside, shoulder.y - sqrt(_arm * _arm - aside * aside) * 0.96, 0.05)
	_hand_rest.y = maxf(_hand_rest.y, 0.1)
	_leg_x = (dims["foot_1"]["at"] as Vector3).x
	_stride = clampf(_hip.y / 0.4, 0.55, 1.6)
	var number := Label3D.new()
	number.text = str(index + 1)
	number.font = UiTheme.display_font()
	number.font_size = 64
	number.pixel_size = 0.0034
	number.outline_size = 0
	number.modulate = INK
	number.position = (dims["number"]["at"] as Vector3) - _hip + Vector3(0, 0, -0.012)
	number.rotation.y = PI
	_torso.add_child(number)
	_skins = _root.find_children("*", "MeshInstance3D", true, false)
	for s: MeshInstance3D in _skins:
		s.material_override = toy_material(team, Show.MARKED)
		s.material_overlay = silhouette(team)
	var mat := toy_material(team)
	for id: String in ToolArt.IDS:
		var node := MeshInstance3D.new()
		node.mesh = ToolArt.held(id, mat)
		node.visible = false
		_hands[1].add_child(node)
		_tools[id] = node
	_marker = MeshInstance3D.new()
	_marker.mesh = MeshKit.new().cylinder(0.02, 0.2, Vector3.ZERO, Color.WHITE, 0, 4, Basis(), 0.15).commit(mat)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)


func _part(id: String, parent: Node3D) -> Node3D:
	var n := MeshInstance3D.new()
	n.mesh = dims[id]["mesh"]
	n.position = dims[id]["at"]
	parent.add_child(n)
	nodes[id] = n
	return n


## Who that is, over the heads of those who are played at another computer.
func show_name(text: String) -> void:
	if _name == null:
		if text == "":
			return
		_name = Label3D.new()
		_name.font = UiTheme.display_font()
		_name.font_size = 52
		_name.pixel_size = 0.0085
		_name.outline_size = 18
		_name.outline_modulate = UiTheme.TEAM_COLORS[_team].darkened(0.35)
		_name.modulate = UiTheme.PAPER
		_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_name.no_depth_test = true
		_name.render_priority = 4
		_name.outline_render_priority = 3
		_name.position.y = height() + 0.55
		add_child(_name)
	_name.text = text
	_name.visible = text != ""


func height() -> float:
	return (dims["hat"]["at"] as Vector3).y + (dims["hat"]["box"] as AABB).end.y


## Where the working hand is.
func grip() -> Vector3:
	return _hands[1].global_position


func kick() -> void:
	_use_kick = 1.0


## Where every part is right now, for the ragdoll to start from.
func pose() -> Dictionary:
	var out := {}
	for id: String in LIMP:
		out[id] = (nodes[id] as Node3D).global_transform
	return out


func animate(w: Worker, delta: float) -> void:
	var tumbling := w.state == Worker.State.TUMBLING
	var holding := is_instance_valid(w.carried)
	var busy := w.is_carrying()
	var top := height() + 0.42
	_marker.visible = w.controlled and not tumbling
	_marker.position.y = top + sin(Time.get_ticks_msec() * 0.005) * 0.05 \
			+ (maxf(0.0, w.carried.global_position.y + Worker.reach_of(w.carried, Vector3.UP) - w.global_position.y - top + 0.25) if holding else 0.0)
	_marker.rotation.y += delta * 2.0
	var shown := w.held_tool()
	for id: String in _tools:
		(_tools[id] as Node3D).visible = id == shown and not busy and w.state == Worker.State.NORMAL
	_face(w, delta, tumbling)
	if tumbling:
		_was_tumbling = true
		_go_limp(w.ragdoll())
		return
	if _was_tumbling:
		_was_tumbling = false
		_from = pose()
		_sway = Vector3.ZERO
		_sway_speed = Vector3.ZERO
		_root.transform = Transform3D(Basis(Vector3.UP, atan2(w.facing.x, w.facing.z)), Vector3.ZERO)
	_root.rotation = Vector3(0, lerp_angle(_root.rotation.y, atan2(w.facing.x, w.facing.z), 1.0 - exp(-18.0 * delta)), 0)
	_root.position = Vector3.ZERO
	if w.state == Worker.State.OPERATING and w.machine is Vehicle:
		_root.basis = (w.machine as Vehicle).tilt()
	var speed := Vector2(w.velocity.x, w.velocity.z).length()
	var grounded := w.on_ground() and w.state == Worker.State.NORMAL
	_air = lerpf(_air, 0.0 if grounded else 1.0, 1.0 - exp(-12.0 * delta))
	# Landing squashes the body like a spring, harder after a longer fall.
	if grounded and _last_fall > 2.5:
		_squash_speed -= minf(_last_fall, 9.0) * 0.55
	_last_fall = -w.velocity.y if not w.on_ground() else 0.0
	_squash_speed += (-_squash * 260.0 - _squash_speed * 17.0) * delta
	_squash = clampf(_squash + _squash_speed * delta, -0.32, 0.2)
	# Belly, head and hat lag behind whatever the feet decide.
	var jerk := _root.global_basis.inverse() * (w.velocity - _last_velocity)
	_last_velocity = w.velocity
	_sway_speed += -jerk.limit_length(3.0) * 0.55 - (_sway * 190.0 + _sway_speed * 8.5) * delta
	_sway = (_sway + _sway_speed * delta).limit_length(0.3)
	var strain := clampf(w.carried.mass / Worker.drag_limit(w.carried), 0.0, 1.0) if holding else 0.0
	_phase += delta * (2.0 + speed * lerpf(2.9, 4.2, strain) / lerpf(1.0, _stride, 0.7))
	var go := clampf(speed / Worker.RUN_SPEED, 0.0, 1.0)
	var beat := sin(_phase)
	var t := Time.get_ticks_msec() * 0.001 + w.index * 1.7 + w.team * 0.8
	var breathe := sin(t * (2.2 + w.fear * 5.0)) * 0.012
	var shiver := sin(t * 47.0) * 0.012 * w.fear * (1.0 - go)
	var crouch := w.fear * 0.13 * (1.0 - go)
	_torso.position = _hip + Vector3(shiver, (absf(cos(_phase)) * 0.07 * go + breathe * (1.0 - go) - crouch + _squash * 0.35 - 0.02) * _stride, 0)
	var turn := angle_difference(_root.rotation.y, atan2(w.facing.x, w.facing.z))
	_lean = _lean.lerp(Vector2(go * go * 0.26 + w.fear * 0.12, beat * 0.1 * go * _waddle - turn * 0.5), 1.0 - exp(-10.0 * delta))
	_torso.rotation = Vector3(_lean.x + _sway.z * 1.1, beat * 0.16 * go, _lean.y - _sway.x * 1.1)
	_torso.scale = Vector3(1.0 - _air * 0.05 - _squash * 0.45, 1.0 + _air * 0.08 + _squash, 1.0 - _air * 0.05 - _squash * 0.45)
	_gaze_wait -= delta
	if _gaze_wait <= 0.0:
		_gaze_wait = randf_range(0.25, 0.8) if w.fear > 0.3 else randf_range(0.9, 3.4)
		_gaze_to = randf_range(-0.75, 0.75)
	_gaze = lerpf(_gaze, _gaze_to * (1.0 - go * 0.8), 1.0 - exp(-(5.0 + w.fear * 9.0) * delta))
	_head.position = (dims["head"]["at"] as Vector3) - _hip
	_head.rotation = Vector3(-_lean.x * 0.7 + sin(t * 0.9) * 0.03 - w.fear * 0.28 + _sway.z * 1.6, _gaze, -_lean.y * 0.8 - _sway.x * 1.6)
	_hat.position = (dims["hat"]["at"] as Vector3) - (dims["head"]["at"] as Vector3) + Vector3(0, maxf(0.0, -_sway.y * 0.5) + _air * 0.025, 0)
	_hat.rotation = Vector3(_sway.z * 0.9, 0, -_sway.x * 0.9)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var swing := beat * side
		_foot(i, Vector3(side * (0.15 + w.fear * 0.03), 0.1 + maxf(0.0, cos(_phase) * side) * 0.17 * go, 0.02 + swing * 0.27 * go),
				Vector3(swing * 0.5 * go + _air * 0.4 * side, side * 0.12, 0))
		var rest := Vector3(side * 0.43, 0.55 + breathe - crouch + _squash * 0.3, 0.06 - swing * 0.3 * go)
		rest.y += go * 0.1 + _air * 0.4
		rest.x += side * (_air * 0.12 - _squash * 0.3)
		if w.fear > 0.55 and not busy and go < 0.4:
			rest = Vector3(side * 0.2, 1.22 + sin(t * 31.0 + i) * 0.015, 0.12)  # Hands on the hard hat.
		if _exact[i]:
			_exact[i] = false
			_want[i] = rest
		_want[i] = _want[i].lerp(rest, 1.0 - exp(-20.0 * delta))
		_hands[i].rotation = Vector3.ZERO
	# Tapping a foot while nothing happens.
	if go < 0.02 and w.fear < 0.2 and fmod(t, 9.0) > 6.5:
		_feet[1].rotation.x = -maxf(0.0, sin(t * 13.0)) * 0.35
	_use_kick = maxf(0.0, _use_kick - delta * 3.0)
	match w.state:
		Worker.State.CLIMBING:
			_pose_climb(w)
		Worker.State.HANGING, Worker.State.RIDING:
			_pose_hang(t)
		Worker.State.HOISTING:
			_pose_pull_up(w.hoist_progress())
		Worker.State.OPERATING:
			_pose_levers(w, t)
		_:
			if busy:
				_pose_carry(w, t, strain)
			elif w.cheer > 0.0:
				var hop := absf(sin(t * 8.0))
				_root.position.y = hop * 0.16
				for i in 2:
					_reach(i, Vector3((-1.0 if i == 0 else 1.0) * 0.36, 1.35 + hop * 0.12, 0.05))
			else:
				_pose_tool(w)
				if w.gesture != Worker.Gesture.NONE:
					_pose_gesture(w, t)
	_bend_limbs()
	if w.state == Worker.State.RISING:
		_get_up(w.rise_left(), t)


# --- Limbs --------------------------------------------------------------------------------------

## A standard pose: shoulders at STD_SHOULDER_Y, hands hanging at STD_HAND_Y.
func _reach(i: int, at: Vector3) -> void:
	_want[i] = at
	_exact[i] = false


## A real place, seen from the worker's feet.
func _touch(i: int, at: Vector3) -> void:
	_want[i] = at
	_exact[i] = true


func _foot(i: int, at: Vector3, turn: Vector3) -> void:
	var side := -1.0 if i == 0 else 1.0
	_feet[i].position = Vector3(side * _leg_x + at.x - side * 0.15, at.y + 0.01, at.z * _stride)
	_feet[i].rotation = turn


func _fit(p: Vector3) -> Vector3:
	var reach := _arm / 0.42
	var y := remap(p.y, STD_HAND_Y, STD_SHOULDER_Y, _hand_rest.y, _shoulder_y) if p.y < STD_SHOULDER_Y else _shoulder_y + (p.y - STD_SHOULDER_Y) * lerpf(1.0, reach, 0.8)
	var ahead := p.z * lerpf(1.0, reach, 0.6)
	# Hands in front of the body have to get round it.
	if absf(p.x) < 0.38 and p.z > 0.1 and p.y < 1.1:
		ahead = maxf(ahead, _depth() + 0.1)
	return Vector3(p.x * _hand_rest.x / 0.43, y, ahead)


func _depth() -> float:
	return (dims["torso"]["box"] as AABB).end.z


func _bend_limbs() -> void:
	var hips: Node3D = nodes["hips"]
	hips.position = _torso.position
	hips.rotation = Vector3(_torso.rotation.x * 0.3, _torso.rotation.y * -0.5, _torso.rotation.z * 0.6)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var shoulder := _torso.transform * ((dims["upper_%d" % i]["at"] as Vector3) - _hip)
		var hand := _want[i] if _exact[i] else _fit(_want[i])
		_hands[i].position = hand
		var fore := _limb("upper_%d" % i, "fore_%d" % i, shoulder, hand, Vector3(side * 0.7, -0.35, -1.0),
				((dims["fore_%d" % i]["at"] as Vector3) - (dims["hand_%d" % i]["at"] as Vector3)).length())
		var glove: Node3D = nodes["hand_%d" % i]
		glove.transform = Transform3D(fore, hand)
		var top := hips.transform * ((dims["thigh_%d" % i]["at"] as Vector3) - _hip)
		_limb("thigh_%d" % i, "shin_%d" % i, top, _feet[i].position + Vector3(0, 0.02, 0), Vector3(side * 0.12 * _waddle, 0.1, 1.0),
				((dims["shin_%d" % i]["at"] as Vector3) - (dims["foot_%d" % i]["at"] as Vector3)).length())


## Two bones from `a` to `b`, bending towards `pole`. Out of reach they stretch, like everything else about
## these people. Returns the direction of the lower bone.
func _limb(upper: String, lower: String, a: Vector3, b: Vector3, pole: Vector3, l2: float) -> Basis:
	var l1 := ((dims[upper]["at"] as Vector3) - (dims[lower]["at"] as Vector3)).length()
	var to := b - a
	var d := maxf(to.length(), 0.02)
	var dir := to / d
	var stretch := maxf(1.0, d / ((l1 + l2) * 0.998))
	var e1 := l1 * stretch
	var e2 := l2 * stretch
	var along := clampf((d * d + e1 * e1 - e2 * e2) / (2.0 * d), -e1, e1)
	var out := (pole - dir * pole.dot(dir)).normalized()
	var elbow := a + dir * along + out * sqrt(maxf(0.0, e1 * e1 - along * along))
	(nodes[upper] as Node3D).transform = Transform3D(_down(elbow - a, pole) * Basis.from_scale(Vector3(1, stretch, 1)), a)
	var turn := _down(b - elbow, pole)
	(nodes[lower] as Node3D).transform = Transform3D(turn * Basis.from_scale(Vector3(1, stretch, 1)), elbow)
	return turn


## Limbs are modelled hanging down. This turns one towards `dir`.
func _down(dir: Vector3, pole: Vector3) -> Basis:
	var y := -dir.normalized()
	var z := Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP
	var x := y.cross(z).normalized()
	return Basis(x, y, x.cross(y))


## Every part follows its ragdoll body.
func _go_limp(doll: Ragdoll) -> void:
	if doll == null:
		return
	_torso.scale = Vector3.ONE
	for id: String in ["torso", "hips", "head", "upper_0", "upper_1", "fore_0", "fore_1", "thigh_0", "thigh_1", "shin_0", "shin_1"]:
		(nodes[id] as Node3D).global_transform = (doll.parts[id] as Node3D).global_transform.orthonormalized()
	for i in 2:
		_follow("hand_%d" % i, "fore_%d" % i)
		_follow("foot_%d" % i, "shin_%d" % i)
	if doll.hat != null:
		_hat.global_transform = doll.hat.global_transform.orthonormalized()


func _follow(id: String, on: String) -> void:
	(nodes[id] as Node3D).global_transform = (nodes[on] as Node3D).global_transform \
			* Transform3D(Basis(), (dims[id]["at"] as Vector3) - (dims[on]["at"] as Vector3))


## From wherever the ragdoll left them, the parts gather themselves; the hat comes last.
func _get_up(left: float, t: float) -> void:
	var goal := pose()
	for id: String in LIMP:
		if not _from.has(id):
			return
		var late := 0.25 if id == "hat" else (0.12 if id.begins_with("head") or id.begins_with("upper") else 0.0)
		var k := smoothstep(late, 0.75 + late, 1.0 - left)
		var at := (_from[id] as Transform3D).interpolate_with(goal[id], k)
		at.origin.y += sin(k * PI) * (0.35 if id == "hat" else 0.05)
		(nodes[id] as Node3D).global_transform = at
	_head.rotate_object_local(Vector3.UP, sin(t * 26.0) * 0.45 * smoothstep(0.5, 0.1, left) * smoothstep(0.0, 0.1, left))


# --- Poses --------------------------------------------------------------------------------------

func _pose_climb(w: Worker) -> void:
	var beat := sin(w.global_position.y * 5.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_touch(i, Vector3(side * 0.2, _shoulder_y + 0.18 + beat * side * 0.24, _depth() + 0.14))
		_foot(i, Vector3(side * 0.16, 0.16 - beat * side * 0.16, 0.22), Vector3(-0.35, 0, 0))
	_torso.rotation = Vector3(-0.08, beat * 0.12, beat * 0.09)
	_head.rotation = Vector3(-0.35, 0, 0)


func _pose_hang(t: float) -> void:
	var sway := sin(t * 2.6)
	_torso.position = Vector3(sway * 0.03, maxf(_hip.y, Worker.HANG_DEPTH - _shoulder_y + _hip.y - _arm * 1.05), 0.02)
	_torso.rotation = Vector3(-0.05, 0, sway * 0.09)
	_torso.scale = Vector3(0.94, 1.08, 0.94)
	_head.rotation = Vector3(-0.45, _gaze * 0.6, 0)
	var lift := _torso.position.y - _hip.y
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_touch(i, Vector3(side * 0.24, Worker.HANG_DEPTH + 0.03, 0.4))
		_foot(i, Vector3(side * 0.13 + sway * 0.07, 0.04 + lift, 0.02 + sin(t * 5.0 + i * PI) * 0.12), Vector3(0.5, 0, 0))


## Sits at the controls, one hand on each lever, leaning along with the machine.
func _pose_levers(w: Worker, t: float) -> void:
	var low := minf(_hip.y, 0.34) - _hip.y
	_torso.position.y = _hip.y + low
	var pull := w.input.move.length()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_touch(i, Vector3(side * 0.24, 0.72 + sin(t * 9.0 + i) * 0.015, _depth() + 0.24 + pull * 0.08 * side))
		_foot(i, Vector3(side * 0.16, 0.1, 0.3), Vector3.ZERO)
	_torso.rotation = Vector3(0.1 + pull * 0.1 + _sway.z, 0, -_sway.x)
	_head.rotation = Vector3(-0.2, _gaze * 0.3, 0)


func _pose_pull_up(p: float) -> void:
	var push := smoothstep(0.1, 0.65, p)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_touch(i, Vector3(side * 0.28, lerpf(1.4, 0.25, push), 0.42))
		_foot(i, Vector3(side * 0.16, 0.1 + sin(p * PI) * (0.3 if i == 0 else 0.1), 0.1), Vector3.ZERO)
	_torso.rotation.x = sin(p * PI) * 0.5


## Gloves go to where the object actually is.
func _pose_carry(w: Worker, t: float, strain: float) -> void:
	if is_instance_valid(w.held):
		var wind := maxf(0.0, w.throw_charge())
		for i in 2:
			_reach(i, Vector3((-1.0 if i == 0 else 1.0) * 0.3, 1.0 + wind * 0.5 + sin(t * 9.0 + i) * 0.02, 0.5 - wind * 0.35))
		_torso.rotation.x = -0.16 - wind * 0.3
		return
	var load := w.carried if is_instance_valid(w.carried) else w.helping
	var inverse := _root.global_transform.affine_inverse()
	var right := _root.global_basis.x.normalized()
	var back := -_root.global_basis.z.normalized()
	var light := load.mass <= Worker.ONE_HAND_KG
	var lifted := load.mass <= Worker.lift_limit(load)
	var shake := sin(t * 24.0) * 0.014 * strain
	var bottom := load.global_position - Vector3(0, Worker.reach_of(load, Vector3.UP), 0)
	var near := back * maxf(0.0, Worker.reach_of(load, back) - 0.1)
	var spread := minf(Worker.reach_of(load, right) + 0.02, 0.62)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if light and i == 0:
			continue  # The free arm keeps swinging.
		var grip := bottom + near + right * side * (0.0 if light else spread) + Vector3(0, 0.0 if light else 0.16, 0)
		if not lifted:
			grip.y = w.global_position.y + 0.78
		var from := Vector3(side * _hand_rest.x * 0.6, _shoulder_y, 0.0)
		_touch(i, from + (inverse * grip - from).limit_length(maxf(_arm * 1.35, 0.75)) + Vector3(0, shake * side, 0))
	var charge := maxf(0.0, w.throw_charge())
	_torso.rotation.x = (-0.05 - strain * 0.1 if lifted else (0.45 if w.input.move.dot(w.facing) > 0.0 else -0.35)) - charge * 0.38
	_torso.position.y -= strain * 0.06 + charge * 0.06
	if not light:
		_torso.rotation.z += sin(_phase) * 0.06 * strain


## Eyes, brows and mouth say how the job is going.
func _face(w: Worker, delta: float, tumbling: bool) -> void:
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.6, 4.5)
	var lid := 0.12 if _blink < 0.1 else 1.0
	var alarm := 1.0 if tumbling or w.lift == null and _air > 0.75 and w.velocity.y < -6.0 else w.fear
	var effort := 0.0
	if is_instance_valid(w.carried) and w.carried.mass > Worker.ONE_HAND_KG or w.throw_charge() > 0.2:
		effort = 1.0
	if w.engine != "":
		effort = 1.0
		alarm = maxf(alarm, w.engine_heat())
	for e in _eyes:
		var open := (1.0 + alarm * 0.4) * (1.0 - effort * 0.35)
		e.scale = Vector3(1.0 + alarm * 0.3, lid * open, 1.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var at: Vector3 = (dims["brow_%d" % i]["at"] as Vector3) - (dims["head"]["at"] as Vector3)
		_brows[i].position.y = at.y + alarm * 0.03 - effort * 0.022
		_brows[i].rotation.z = side * (effort * 0.45 - alarm * 0.5)
	var smile := 1.0 if w.cheer > 0.0 else 0.0
	var mouth := Vector3(0.9 - alarm * 0.1 + effort * 0.4 + smile * 0.5, lerpf(0.3, 1.45, maxf(alarm, smile * 0.7)), 1.0)
	_mouth.scale = _mouth.scale.lerp(mouth, 1.0 - exp(-14.0 * delta))


## Residents at work.
func _pose_gesture(w: Worker, t: float) -> void:
	match w.gesture:
		Worker.Gesture.SIGN:
			if w.held_tool() == "":
				_reach(1, Vector3(0.36, 1.02 + absf(sin(t * 4.0)) * 0.2, 0.2))
		Worker.Gesture.WIND:
			for i in 2:
				_reach(i, Vector3((-1.0 if i == 0 else 1.0) * 0.34, 0.98, -0.12))
			_torso.rotation.x -= 0.34
			_head.rotation.x += 0.2
		Worker.Gesture.SHOVE:
			for i in 2:
				_reach(i, Vector3((-1.0 if i == 0 else 1.0) * 0.2, 0.94, 0.72))
			_torso.rotation.x += 0.36
		Worker.Gesture.BLOCK:
			for i in 2:
				_reach(i, Vector3((-1.0 if i == 0 else 1.0) * 0.78, 0.98 + sin(t * 3.0 + i) * 0.03, 0.08))
		Worker.Gesture.HAMMER:
			_reach(0, Vector3(-0.16, 1.0, 0.45))
			_reach(1, Vector3(0.2, 0.95 + absf(sin(t * 8.7)) * 0.4, 0.42))


func _pose_tool(w: Worker) -> void:
	var id := w.held_tool()
	if id == "":
		return
	var on := w.engine == id
	var shake := sin(Time.get_ticks_msec() * 0.09) * (0.03 + 0.05 * w.engine_heat()) if on else 0.0
	var reach := sin(_use_kick * PI)
	match id:
		"drill", "saw", "mender":
			_reach(1, Vector3(0.24, 0.84 + shake, 0.42))
			_reach(0, Vector3(-0.04, 0.9 + shake, 0.42))
			var dip := clampf(-asin(clampf(w.engine_dir.y, -1.0, 1.0)), -0.9, 0.9) if on else 0.35
			_hands[1].rotation.x = (dip - PI * 0.5 if id == "drill" else dip) + shake * 2.0
			if on:
				_torso.rotation.x += -0.2 if id != "mender" else 0.1
				_torso.position.x += shake * 0.6
				_head.rotation.z += shake * 3.0
				_hat.position.y += absf(shake) * 0.8
		"thumper":
			var hop := absf(sin(Time.get_ticks_msec() * 0.012)) if on else 0.0
			_reach(1, Vector3(0.2, 0.7 + hop * 0.3, 0.4))
			_reach(0, Vector3(-0.2, 0.7 + hop * 0.3, 0.4))
			if on:
				_root.position.y = hop * 0.22
				_torso.rotation.x += 0.3 - hop * 0.4
		"rocket", "winch", "foam":
			_reach(1, Vector3(0.3, 0.98, 0.14 - reach * 0.22))
			_reach(0, Vector3(0.12, 0.86, 0.42 - reach * 0.22))
			_torso.rotation.x -= reach * 0.22
		"bomb", "ball", "barrel", "gas", "big":
			_reach(1, Vector3(0.24, 0.72, 0.38 + reach * 0.35))
			_reach(0, Vector3(-0.2, 0.68, 0.38 + reach * 0.35))
		_:
			_reach(1, Vector3(0.2, 0.62 + reach * 0.4, 0.36))
			_reach(0, Vector3(-0.16, 0.66 + reach * 0.4, 0.4))