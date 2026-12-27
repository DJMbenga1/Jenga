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
	head.box(Vector3(0.075, 0.02, 0.02), Vector3(0, -0.13, 0.215), INK, 0, 0.008)
	_mesh(_head, head, mat)
	for side in [-1.0, 1.0]:
		var eye := _pivot(_head, Vector3(side * 0.095, 0.015, 0.222))
		_mesh(eye, MeshKit.new().ball(Vector3(0.034, 0.05, 0.02), Vector3.ZERO, INK, 12)
				.ball(Vector3(0.011, 0.014, 0.01), Vector3(0.01, 0.02, 0.017), Color.WHITE, 8), mat)
		_eyes.append(eye)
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
	for pair in [["hammer", hammer.commit(mat)], ["bomb", bomb], ["ball", ball.commit(mat)]]:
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
	_marker.visible = w.controlled and not tumbling
	_marker.position.y = 1.85 + sin(Time.get_ticks_msec() * 0.005) * 0.05
	_marker.rotation.y += delta * 2.0
	var carrying := is_instance_valid(w.carried)
	for id: String in _tools:
		(_tools[id] as Node3D).visible = w.controlled and id == w.input.tool_id and not carrying \
				and w.state == Worker.State.NORMAL
	if not tumbling:
		_root.rotation.y = lerp_angle(_root.rotation.y, atan2(w.facing.x, w.facing.z), 1.0 - exp(-18.0 * delta))
	else:
		_root.rotation.y = 0.0
	var speed := Vector2(w.velocity.x, w.velocity.z).length()
	var grounded := w.is_on_floor() and w.state == Worker.State.NORMAL
	_air = lerpf(_air, 0.0 if grounded else 1.0, 1.0 - exp(-12.0 * delta))
	_phase += delta * (2.0 + speed * 2.9)
	var go := clampf(speed / Worker.RUN_SPEED, 0.0, 1.0)
	var beat := sin(_phase)
	var t := Time.get_ticks_msec() * 0.001 + w.index * 1.7
	var breathe := sin(t * 2.2) * 0.012
	_torso.position.y = 0.58 + absf(cos(_phase)) * 0.075 * go + breathe * (1.0 - go)
	_lean = _lean.lerp(Vector2(go * 0.24, beat * 0.13 * go), 1.0 - exp(-10.0 * delta))
	_torso.rotation = Vector3(_lean.x, 0, _lean.y)
	_torso.scale = Vector3(1.0 - _air * 0.05, 1.0 + _air * 0.08, 1.0 - _air * 0.05)
	_head.rotation = Vector3(-_lean.x * 0.7 + sin(t * 0.9) * 0.03, sin(t * 0.6) * 0.16 * (1.0 - go), -_lean.y * 0.8)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var swing := beat * side
		_feet[i].position = Vector3(side * 0.15, 0.1 + maxf(0.0, cos(_phase) * side) * 0.17 * go, 0.02 + swing * 0.27 * go)
		_feet[i].rotation.x = swing * 0.5 * go + _air * 0.4 * side
		var rest := Vector3(side * 0.43, 0.55 + breathe, 0.06 - swing * 0.3 * go)
		rest.y += go * 0.1 + _air * 0.4
		rest.x += side * _air * 0.12
		_hands[i].position = _hands[i].position.lerp(rest, 1.0 - exp(-20.0 * delta))
		_hands[i].rotation = Vector3.ZERO
	_use_kick = maxf(0.0, _use_kick - delta * 3.0)
	if tumbling:
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			_hands[i].position = Vector3(side * 0.55, 0.75 + sin(t * 17.0 + i * 2.0) * 0.18, cos(t * 15.0 + i) * 0.2)
			_feet[i].position = Vector3(side * 0.2, 0.08, sin(t * 16.0 + i * 3.0) * 0.24)
	elif w.state == Worker.State.CLIMBING or w.state == Worker.State.HOISTING:
		var reach := sin(w.global_position.y * 5.0)
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			_hands[i].position = Vector3(side * 0.22, 1.05 + reach * side * 0.22, 0.38)
			_feet[i].position = Vector3(side * 0.16, 0.16 - reach * side * 0.14, 0.2)
	elif carrying:
		var up := 1.0 if w.carried.mass <= Worker.LIFT_LIMIT_KG else 0.72
		var strain := sin(t * 24.0) * 0.012 * clampf(w.carried.mass / 120.0, 0.0, 1.0)
		_hands[0].position = Vector3(-0.28, up + strain, 0.44)
		_hands[1].position = Vector3(0.28, up - strain, 0.44)
		_torso.rotation.x = -0.16 if up < 1.0 else 0.05
	else:
		_pose_tool(w, delta)
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.6, 4.5)
	var lid := 0.12 if _blink < 0.1 else 1.0
	var alarm := 1.35 if tumbling or _air > 0.6 else 1.0
	for e in _eyes:
		e.scale = Vector3(alarm, lid * alarm, 1.0)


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


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n


func _mesh(parent: Node3D, kit: MeshKit, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = kit.commit(mat)
	parent.add_child(m)
