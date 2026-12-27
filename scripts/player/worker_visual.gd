class_name WorkerVisual
extends Node3D
## A vinyl-toy contractor: huge hard hat, detached gloves, tiny face, animated from code.

const SKIN := [Color("f2c09a"), Color("8d5a3b"), Color("d99a6c"), Color("5f3d2a")]
const GLOVE := Color("fff2d6")
const BOOT := Color("4a3528")
const VEST := Color("d8f23c")
const INK := Color("241d24")

static var _material_cache: Dictionary = {}

var _root: Node3D
var _torso: Node3D
var _head: Node3D
var _hands: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _brows: Array[Node3D] = []
var _mouth: Node3D
var _was_tumbling: bool = false
var _squash: float = 0.0
var _squash_speed: float = 0.0
var _last_fall: float = 0.0
var _look: float = 0.0
var _look_to: float = 0.0
var _look_wait: float = 1.0
var _tools: Dictionary = {}
var _marker: MeshInstance3D
var _phase: float = 0.0
var _lean := Vector2.ZERO
var _blink: float = 2.0
var _air: float = 0.0
var _use_kick: float = 0.0
var _team: int = 0
var _skins: Array = []
var _was_controlled: bool = true


static func toy_material(team: int, through_walls := true) -> StandardMaterial3D:
	var key := team + (0 if through_walls else 10)
	if not _material_cache.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.45
		m.metallic_specular = 0.5
		# Seen through walls as a flat team-coloured silhouette.
		if through_walls:
			m.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
			m.stencil_color = Color(UiTheme.TEAM_COLORS[team], 0.75)
		_material_cache[key] = m
	return _material_cache[key]


func setup(team: int, index: int) -> void:
	var color: Color = UiTheme.TEAM_COLORS[team]
	var skin: Color = SKIN[index % SKIN.size()]
	var girth: float = [1.0, 1.12, 0.92, 1.05][index % 4]
	var mat := toy_material(team)
	_team = team
	_root = Node3D.new()
	add_child(_root)
	_torso = _pivot(_root, Vector3(0, 0.58, 0))
	var body := MeshKit.new()
	body.ball(Vector3(0.31 * girth, 0.36, 0.27 * girth), Vector3.ZERO, color, 20)
	body.cylinder(0.318 * girth, 0.09, Vector3(0, 0.02, 0), VEST, 0, 22, Basis.from_scale(Vector3(1, 1, 0.9)))
	for x in [-0.14, 0.14]:
		body.box(Vector3(0.07, 0.34, 0.03), Vector3(x, 0.13, 0.225 * girth), VEST, 0, 0.012, Basis(Vector3.RIGHT, -0.35))
	body.box(Vector3(0.42 * girth, 0.07, 0.46 * girth), Vector3(0, -0.16, 0), INK, 0, 0.03)
	body.box(Vector3(0.1, 0.09, 0.05), Vector3(0, -0.16, 0.24 * girth), Color("f2c14b"), 0, 0.015)
	_mesh(_torso, body, mat)
	_head = _pivot(_torso, Vector3(0, 0.42, 0))
	var head := MeshKit.new()
	head.ball(Vector3(0.255, 0.235, 0.24), Vector3.ZERO, skin, 20)
	head.ball(Vector3(0.05, 0.045, 0.055), Vector3(0, -0.035, 0.24), skin.lightened(0.1), 10)
	head.ball(Vector3(0.36, 0.3, 0.38), Vector3(0, 0.07, -0.01), color, 24, Basis(Vector3.RIGHT, -0.1), 0.0, 1.0)
	head.cylinder(0.42, 0.05, Vector3(0, 0.08, 0.035), color.lightened(0.06), 0, 26, Basis(Vector3.RIGHT, -0.1))
	head.box(Vector3(0.1, 0.07, 0.62), Vector3(0, 0.35, -0.02), color.lightened(0.18), 0, 0.03, Basis(Vector3.RIGHT, -0.1))
	match index % 4:
		1:
			head.box(Vector3(0.24, 0.06, 0.05), Vector3(0, -0.085, 0.235), INK, 0, 0.025)
		2:
			head.box(Vector3(0.44, 0.11, 0.1), Vector3(0, 0.21, 0.28), Color("7fd0e0"), 0, 0.045, Basis(Vector3.RIGHT, -0.35))
		3:
			head.ball(Vector3(0.09, 0.09, 0.09), Vector3(0.2, 0.0, -0.18), Color("b5482e"), 10)
			head.ball(Vector3(0.09, 0.09, 0.09), Vector3(-0.2, 0.0, -0.18), Color("b5482e"), 10)
	_mesh(_head, head, mat)
	_mouth = _pivot(_head, Vector3(0, -0.125, 0.205))
	_mesh(_mouth, MeshKit.new().ball(Vector3(0.045, 0.045, 0.025), Vector3.ZERO, INK, 12), mat)
	for side in [-1.0, 1.0]:
		var eye := _pivot(_head, Vector3(side * 0.095, 0.015, 0.222))
		_mesh(eye, MeshKit.new().ball(Vector3(0.034, 0.05, 0.02), Vector3.ZERO, INK, 12)
				.ball(Vector3(0.011, 0.014, 0.01), Vector3(0.01, 0.02, 0.017), Color.WHITE, 8), mat)
		_eyes.append(eye)
		var brow := _pivot(_head, Vector3(side * 0.095, 0.085, 0.238))
		_mesh(brow, MeshKit.new().box(Vector3(0.095, 0.026, 0.03), Vector3.ZERO, INK, 0, 0.01), mat)
		_brows.append(brow)
		var hand := _pivot(_root, Vector3(side * 0.44, 0.55, 0.05))
		var glove := MeshKit.new().ball(Vector3(0.13, 0.125, 0.13), Vector3.ZERO, GLOVE, 14)
		glove.ball(Vector3(0.05, 0.05, 0.075), Vector3(-side * 0.09, 0.05, 0.05), GLOVE, 10)
		glove.cylinder(0.105, 0.06, Vector3(0, 0.1, -0.02), color, 0, 14)
		_mesh(hand, glove, mat)
		_hands.append(hand)
		var foot := _pivot(_root, Vector3(side * 0.15, 0.1, 0.02))
		_mesh(foot, MeshKit.new().box(Vector3(0.2, 0.17, 0.32), Vector3(0, 0, 0.03), BOOT, 0, 0.07)
				.box(Vector3(0.22, 0.05, 0.35), Vector3(0, -0.075, 0.03), INK, 0, 0.02), mat)
		_feet.append(foot)
	var number := Label3D.new()
	number.text = str(index + 1)
	number.font = UiTheme.display_font()
	number.font_size = 64
	number.pixel_size = 0.0032
	number.outline_size = 0
	number.modulate = Color("fff6e2")
	number.position = Vector3(0, 0.06, -0.285 * girth)
	number.rotation.y = PI
	_torso.add_child(number)
	_skins = _root.find_children("*", "MeshInstance3D", true, false)
	_build_tools(mat)
	_marker = MeshInstance3D.new()
	_marker.mesh = MeshKit.new().cylinder(0.02, 0.2, Vector3.ZERO, Color.WHITE, 0, 4, Basis(), 0.15).commit(mat)
	_marker.position.y = 1.85
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)


func _build_tools(mat: Material) -> void:
	var hammer := MeshKit.new()
	hammer.cylinder(0.032, 0.95, Vector3(0, 0.28, 0), Color("c98a45"), 0, 10)
	hammer.box(Vector3(0.2, 0.2, 0.42), Vector3(0, 0.76, 0), Color("56616e"), 0, 0.035)
	hammer.box(Vector3(0.21, 0.21, 0.08), Vector3(0, 0.76, 0.17), Color("f5b82e"), 0, 0.02)
	var bomb := StickyBomb.build_mesh()
	var ball := MeshKit.new().ball(Vector3.ONE * 0.22, Vector3(0, 0.16, 0.1), Color("6b3fa0"), 18)
	var jack := MeshKit.new().cylinder(0.12, 0.3, Vector3(0, 0.15, 0.1), Color("e8502e"), 0, 14)
	jack.cylinder(0.07, 0.3, Vector3(0, 0.4, 0.1), Color("d5dde2"), 0, 12)
	jack.box(Vector3(0.24, 0.05, 0.24), Vector3(0, 0.56, 0.1), Color("3a3540"), 0, 0.02)
	var brace := MeshKit.new().box(Vector3(0.12, 1.7, 0.12), Vector3(0, 0.15, 0.05), Color("c98a45"), 0, 0.02, Basis(Vector3.BACK, 1.15))
	var strap := MeshKit.new()
	for i in 3:
		strap.cylinder(0.17 - i * 0.02, 0.05, Vector3(0, 0.08 + i * 0.055, 0.1), Color("f5b82e") if i % 2 == 0 else INK, 0, 18)
	for pair in [["hammer", hammer.commit(mat)], ["bomb", bomb], ["ball", ball.commit(mat)], ["jack", jack.commit(mat)],
			["brace", brace.commit(mat)], ["strap", strap.commit(mat)]]:
		var node := MeshInstance3D.new()
		node.mesh = pair[1]
		node.visible = false
		_hands[1].add_child(node)
		_tools[pair[0]] = node
	(_tools["bomb"] as Node3D).position = Vector3(0, 0.1, 0.08)


func kick() -> void:
	_use_kick = 1.0


func animate(w: Worker, delta: float) -> void:
	var tumbling := w.state == Worker.State.TUMBLING
	if w.controlled != _was_controlled:
		# Only the worker being played shows through walls.
		_was_controlled = w.controlled
		for s: MeshInstance3D in _skins:
			s.material_override = null if w.controlled else toy_material(_team, false)
	var holding := is_instance_valid(w.carried)
	var busy := w.is_carrying()
	_marker.visible = w.controlled and not tumbling
	_marker.position.y = 1.85 + sin(Time.get_ticks_msec() * 0.005) * 0.05 \
			+ (maxf(0.0, w.carried.global_position.y + Worker.reach_of(w.carried, Vector3.UP) - w.global_position.y - 1.6) if holding else 0.0)
	_marker.rotation.y += delta * 2.0
	for id: String in _tools:
		(_tools[id] as Node3D).visible = w.controlled and id == w.input.tool_id and not busy \
				and w.state == Worker.State.NORMAL
	_face(w, delta, tumbling)
	if tumbling:
		_was_tumbling = true
		_go_limp(w.ragdoll())
		return
	if _was_tumbling:
		_was_tumbling = false
		_root.transform = Transform3D(Basis(Vector3.UP, atan2(w.facing.x, w.facing.z)), Vector3.ZERO)
		_head.transform = Transform3D(Basis(), Vector3(0, 0.42, 0))
		_torso.transform = Transform3D(Basis(), Vector3(0, 0.58, 0))
	_root.rotation = Vector3(0, lerp_angle(_root.rotation.y, atan2(w.facing.x, w.facing.z), 1.0 - exp(-18.0 * delta)), 0)
	_root.position = Vector3.ZERO
	var speed := Vector2(w.velocity.x, w.velocity.z).length()
	var grounded := w.is_on_floor() and w.state == Worker.State.NORMAL
	_air = lerpf(_air, 0.0 if grounded else 1.0, 1.0 - exp(-12.0 * delta))
	# Landing squashes the body like a spring, harder after a longer fall.
	if grounded and _last_fall > 2.5:
		_squash_speed -= minf(_last_fall, 9.0) * 0.55
	_last_fall = -w.velocity.y if not w.is_on_floor() else 0.0
	_squash_speed += (-_squash * 260.0 - _squash_speed * 17.0) * delta
	_squash = clampf(_squash + _squash_speed * delta, -0.32, 0.2)
	var strain := clampf(w.carried.mass / Worker.drag_limit(w.carried), 0.0, 1.0) if holding else 0.0
	_phase += delta * (2.0 + speed * lerpf(2.9, 4.2, strain))
	var go := clampf(speed / Worker.RUN_SPEED, 0.0, 1.0)
	var beat := sin(_phase)
	var t := Time.get_ticks_msec() * 0.001 + w.index * 1.7 + w.team * 0.8
	var breathe := sin(t * (2.2 + w.fear * 5.0)) * 0.012
	var shiver := sin(t * 47.0) * 0.012 * w.fear * (1.0 - go)
	var crouch := w.fear * 0.13 * (1.0 - go)
	_torso.position = Vector3(shiver, 0.58 + absf(cos(_phase)) * 0.075 * go + breathe * (1.0 - go) - crouch + _squash * 0.35, 0)
	var turn := angle_difference(_root.rotation.y, atan2(w.facing.x, w.facing.z))
	_lean = _lean.lerp(Vector2(go * go * 0.3 + w.fear * 0.12, beat * 0.13 * go - turn * 0.5), 1.0 - exp(-10.0 * delta))
	_torso.rotation = Vector3(_lean.x, beat * 0.14 * go, _lean.y)
	_torso.scale = Vector3(1.0 - _air * 0.05 - _squash * 0.45, 1.0 + _air * 0.08 + _squash, 1.0 - _air * 0.05 - _squash * 0.45)
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = randf_range(0.25, 0.8) if w.fear > 0.3 else randf_range(0.9, 3.4)
		_look_to = randf_range(-0.75, 0.75)
	_look = lerpf(_look, _look_to * (1.0 - go * 0.8), 1.0 - exp(-(5.0 + w.fear * 9.0) * delta))
	_head.position = Vector3(0, 0.42, 0)
	_head.rotation = Vector3(-_lean.x * 0.7 + sin(t * 0.9) * 0.03 - w.fear * 0.28, _look, -_lean.y * 0.8)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var swing := beat * side
		_feet[i].position = Vector3(side * (0.15 + w.fear * 0.03), 0.1 + maxf(0.0, cos(_phase) * side) * 0.17 * go, 0.02 + swing * 0.27 * go)
		_feet[i].rotation = Vector3(swing * 0.5 * go + _air * 0.4 * side, side * 0.12, 0)
		var rest := Vector3(side * 0.43, 0.55 + breathe - crouch + _squash * 0.3, 0.06 - swing * 0.3 * go)
		rest.y += go * 0.1 + _air * 0.4
		rest.x += side * (_air * 0.12 - _squash * 0.3)
		if w.fear > 0.55 and not busy and go < 0.4:
			rest = Vector3(side * 0.24, 1.22 + sin(t * 31.0 + i) * 0.015, 0.12)  # Hands on the hard hat.
		_hands[i].position = _hands[i].position.lerp(rest, 1.0 - exp(-20.0 * delta))
		_hands[i].rotation = Vector3.ZERO
	# Tapping a foot while nothing happens.
	if go < 0.02 and w.fear < 0.2 and fmod(t, 9.0) > 6.5:
		_feet[1].rotation.x = -maxf(0.0, sin(t * 13.0)) * 0.35
	_use_kick = maxf(0.0, _use_kick - delta * 3.0)
	match w.state:
		Worker.State.RISING:
			_get_up(w.rise_left(), t)
		Worker.State.CLIMBING:
			_pose_climb(w)
		Worker.State.HANGING:
			_pose_hang(t)
		Worker.State.HOISTING:
			_pose_pull_up(w.hoist_progress())
		_:
			if busy:
				_pose_carry(w, t, strain)
			elif w.cheer > 0.0:
				var hop := absf(sin(t * 8.0))
				_root.position.y = hop * 0.16
				for i in 2:
					_hands[i].position = Vector3((-1.0 if i == 0 else 1.0) * 0.36, 1.35 + hop * 0.12, 0.05)
			else:
				_pose_tool(w, delta)


## Every part follows its ragdoll body.
func _go_limp(doll: Ragdoll) -> void:
	if doll == null:
		return
	_torso.scale = Vector3.ONE
	_place(_torso, doll.parts["torso"], Vector3(0, -0.02, 0))
	_place(_head, doll.parts["head"], Vector3(0, -0.03, 0))
	for i in 2:
		_place(_hands[i], doll.parts["hand%d" % i], Vector3.ZERO)
		_place(_feet[i], doll.parts["foot%d" % i], Vector3.ZERO)


func _place(part: Node3D, body: RigidBody3D, shift: Vector3) -> void:
	part.global_transform = body.global_transform.orthonormalized() * Transform3D(Basis(), shift)


## Rolls onto the feet, then shakes the head clear.
func _get_up(left: float, t: float) -> void:
	var down := smoothstep(0.35, 1.0, left)
	_root.rotation.x = -down * 1.35
	_root.position = _root.basis.z * down * 0.35 + Vector3(0, down * 0.16, 0)
	_head.rotation.y = sin(t * 26.0) * 0.45 * (1.0 - absf(left * 2.0 - 1.0))
	for i in 2:
		_hands[i].position = Vector3((-1.0 if i == 0 else 1.0) * 0.36, lerpf(0.55, 0.3, down), lerpf(0.1, -0.2, down))


func _pose_climb(w: Worker) -> void:
	var reach := sin(w.global_position.y * 5.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_hands[i].position = Vector3(side * 0.2, 1.05 + reach * side * 0.24, 0.38)
		_feet[i].position = Vector3(side * 0.16, 0.16 - reach * side * 0.16, 0.22)
		_feet[i].rotation = Vector3(-0.35, 0, 0)
	_torso.rotation = Vector3(-0.08, reach * 0.12, reach * 0.09)
	_head.rotation = Vector3(-0.35, 0, 0)


func _pose_hang(t: float) -> void:
	var sway := sin(t * 2.6)
	_torso.position = Vector3(sway * 0.03, 0.62, 0.02)
	_torso.rotation = Vector3(-0.05, 0, sway * 0.09)
	_torso.scale = Vector3(0.94, 1.1, 0.94)
	_head.rotation = Vector3(-0.45, _look * 0.6, 0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_hands[i].position = Vector3(side * 0.24, Worker.HANG_DEPTH + 0.03, 0.4)
		_feet[i].position = Vector3(side * 0.13 + sway * 0.07, 0.04, 0.02 + sin(t * 5.0 + i * PI) * 0.12)
		_feet[i].rotation = Vector3(0.5, 0, 0)


func _pose_pull_up(p: float) -> void:
	var push := smoothstep(0.1, 0.65, p)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_hands[i].position = Vector3(side * 0.28, lerpf(1.4, 0.25, push), 0.42)
		_feet[i].position = Vector3(side * 0.16, 0.1 + sin(p * PI) * (0.3 if i == 0 else 0.1), 0.1)
	_torso.rotation.x = sin(p * PI) * 0.5


## Gloves go to where the object actually is.
func _pose_carry(w: Worker, t: float, strain: float) -> void:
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
		var at := inverse * grip
		var pull := at - Vector3(side * 0.25, 0.75, 0.0)
		_hands[i].position = Vector3(side * 0.25, 0.75, 0.0) + pull.limit_length(0.72) + Vector3(0, shake * side, 0)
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
	if is_instance_valid(w.carried) and w.carried.mass > Worker.ONE_HAND_KG:
		effort = 1.0
	if w.swing_progress() > 0.0 or w.throw_charge() > 0.2:
		effort = 1.0
	for e in _eyes:
		var open := (1.0 + alarm * 0.4) * (1.0 - effort * 0.35)
		e.scale = Vector3(1.0 + alarm * 0.3, lid * open, 1.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_brows[i].position.y = 0.085 + alarm * 0.03 - effort * 0.022
		_brows[i].rotation.z = side * (effort * 0.45 - alarm * 0.5)
	var smile := 1.0 if w.cheer > 0.0 else 0.0
	var mouth := Vector3(0.9 - alarm * 0.1 + effort * 0.4 + smile * 0.5, lerpf(0.22, 1.35, maxf(alarm, smile * 0.7)), 1.0)
	_mouth.scale = _mouth.scale.lerp(mouth, 1.0 - exp(-14.0 * delta))


func _pose_tool(w: Worker, _delta: float) -> void:
	if not w.controlled:
		return
	match w.input.tool_id:
		"hammer":
			var s := w.swing_progress()
			var angle := -0.55
			var hand := Vector3(0.36, 0.62, 0.2)
			if s > 0.0:
				# Wind up, slam, recover.
				angle = lerpf(-0.55, -2.3, smoothstep(0.0, 0.26, s))
				angle = lerpf(angle, 1.55, smoothstep(0.28, 0.46, s))
				angle = lerpf(angle, -0.55, smoothstep(0.62, 1.0, s))
				var raise := smoothstep(0.0, 0.26, s) * (1.0 - smoothstep(0.28, 0.46, s))
				hand = Vector3(0.22, 0.68 + raise * 0.5, 0.36 - raise * 0.26)
				_torso.rotation.x = lerpf(0.34, -0.22, raise) * (1.0 - smoothstep(0.7, 1.0, s))
			_hands[1].position = hand
			_hands[1].rotation.x = angle
			var grip := Basis(Vector3.RIGHT, angle) * Vector3(0, 0.3, 0)
			_hands[0].position = hand + grip + Vector3(-0.1, 0, 0)
		"bomb", "ball":
			var reach := sin(_use_kick * PI) * 0.35
			_hands[1].position = Vector3(0.24, 0.72, 0.38 + reach)
			_hands[0].position = Vector3(-0.2, 0.68, 0.38 + reach)
		"jack", "brace", "strap":
			var reach := sin(_use_kick * PI) * 0.4
			_hands[1].position = Vector3(0.2, 0.62 + reach, 0.36)
			_hands[0].position = Vector3(-0.16, 0.66 + reach, 0.4)


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n


func _mesh(parent: Node3D, kit: MeshKit, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = kit.commit(mat)
	parent.add_child(m)
