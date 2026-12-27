class_name Duck
extends Node3D
## The company's structural inspection mascot. Presentation only: the loss condition reads the
## platform under it, so wobbling can never end a match by accident.

signal squeaked(distress: float)

enum Act { STAND, LOOK, PREEN, NAP, HOP, INSPECT }

const YELLOW := Color("ffc919")
const BEAK := Color("f47a1f")
const HAT := Color("fbf6ea")
const NECK := Vector3(0, 1.3, 0.26)

## 0 calm .. 1 terrified. Fed by the match from structural strain and platform movement.
var worry: float = 0.0
var act: Act = Act.STAND

var _tilt := Vector2.ZERO
var _tilt_velocity := Vector2.ZERO
var _last_position := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _primed: bool = false
var _squash: float = 0.0
var _next_squeak: float = 6.0
var _act_left: float = 3.0
var _calm: float = 0.0
var _flap: float = 0.0
var _talk: float = 0.0
var _blink: float = 2.0
var _shock: float = 0.0
## What the inspector is staring at, in world space, and for how much longer.
var _interest := Vector3.ZERO
var _interest_left: float = 0.0
var _gaze := Vector2.ZERO
var _toy: StandardMaterial3D
var _body: Node3D
var _head: Node3D
var _jaw: Node3D
var _hat: Node3D
var _wings: Array[Node3D] = []
var _brows: Array[Node3D] = []
var _eyes: Array[Node3D] = []


func _ready() -> void:
	_toy = StandardMaterial3D.new()
	_toy.vertex_color_use_as_albedo = true
	_toy.vertex_color_is_srgb = true
	_toy.roughness = 0.28
	_toy.metallic_specular = 0.55
	_toy.clearcoat_enabled = true
	_toy.clearcoat = 0.4
	# A little glow keeps the duck unmistakably yellow in its own shadow.
	_toy.emission_enabled = true
	_toy.emission = Color(0.36, 0.2, 0.01)
	_toy.emission_energy_multiplier = 0.55
	_body = _joint(self, Vector3.ZERO)
	var torso := SdfMesher.new()
	torso.add(Vector3(0, 0.78, -0.05), Vector3(0.92, 0.72, 1.1), YELLOW, 0.3)
	torso.add(Vector3(0, 0.45, -0.05), Vector3(0.78, 0.45, 0.92), YELLOW, 0.3)
	torso.add(Vector3(0, 1.12, -1.02), Vector3(0.36, 0.34, 0.36), YELLOW, 0.45)
	torso.add(Vector3(0, 1.3, 0.3), Vector3(0.5, 0.4, 0.5), YELLOW, 0.3)
	var kit := MeshKit.new()
	torso.build(kit, AABB(Vector3(-1.1, -0.15, -1.6), Vector3(2.2, 2.1, 2.8)), 0.085)
	_shape(_body, kit)
	_head = _joint(_body, NECK)
	var skull := SdfMesher.new()
	skull.add(Vector3(0, 0.52, 0.16), Vector3(0.68, 0.64, 0.66), YELLOW, 0.28)
	skull.add(Vector3(0, 0.42, 0.82), Vector3(0.36, 0.1, 0.32), BEAK, 0.06)
	var face := MeshKit.new()
	skull.build(face, AABB(Vector3(-0.85, -0.25, -0.65), Vector3(1.7, 1.55, 2.0)), 0.075)
	_shape(_head, face)
	_jaw = _joint(_head, Vector3(0, 0.33, 0.6))
	_shape(_jaw, MeshKit.new().ball(Vector3(0.27, 0.065, 0.27), Vector3(0, -0.03, 0.16), BEAK.darkened(0.12), 18))
	# Hard hat with brim, ridge and company badge.
	_hat = _joint(_head, Vector3(0, 0.82, 0.1))
	_hat.rotation.x = deg_to_rad(-9.0)
	var hat := MeshKit.new()
	hat.ball(Vector3(0.68, 0.56, 0.72), Vector3.ZERO, HAT, 24, Basis(), 0.0, 1.0)
	hat.cylinder(0.86, 0.09, Vector3(0, 0.03, 0.08), HAT, MeshKit.Pattern.PLAIN, 28)
	hat.box(Vector3(0.17, 0.12, 0.8), Vector3(0, 0.53, 0), HAT.darkened(0.06), MeshKit.Pattern.PLAIN, 0.05)
	hat.cylinder(0.17, 0.06, Vector3(0, 0.27, 0.66), Color("e8502e"), MeshKit.Pattern.PLAIN, 18,
			Basis(Vector3.RIGHT, deg_to_rad(68.0)))
	_shape(_hat, hat)
	for side: float in [-1.0, 1.0]:
		var wing := _joint(_body, Vector3(side * 0.76, 1.08, 0.12))
		var feather := MeshKit.new().ball(Vector3(0.17, 0.36, 0.6), Vector3(side * 0.07, -0.24, -0.28), YELLOW.darkened(0.04), 20)
		feather.ball(Vector3(0.12, 0.2, 0.3), Vector3(side * 0.09, -0.3, -0.74), YELLOW.darkened(0.08), 14)
		_shape(wing, feather)
		_wings.append(wing)
		var eye := _joint(_head, Vector3(side * 0.32, 0.65, 0.72))
		eye.rotation.y = side * 0.42
		_shape(eye, MeshKit.new().ball(Vector3(0.13, 0.18, 0.07), Vector3.ZERO, Color("16121a"), 16)
				.ball(Vector3(0.045, 0.055, 0.03), Vector3(0.035, 0.07, 0.055), Color.WHITE, 10))
		_eyes.append(eye)
		var brow := _joint(_head, Vector3(side * 0.33, 0.83, 0.77))
		brow.rotation.y = side * 0.42
		_shape(brow, MeshKit.new().box(Vector3(0.24, 0.055, 0.06), Vector3.ZERO, Color("a36a00"), MeshKit.Pattern.PLAIN, 0.025))
		_brows.append(brow)


func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n


func _shape(parent: Node3D, kit: MeshKit) -> void:
	var m := MeshInstance3D.new()
	m.mesh = kit.commit(_toy)
	parent.add_child(m)


## Something loud happened over there.
func notice(at: Vector3, energy: float) -> void:
	if _interest_left > 0.0 and energy < 60.0:
		return
	_interest = at
	_interest_left = 1.6 + minf(energy, 400.0) * 0.004
	_shock = maxf(_shock, clampf(energy / 250.0, 0.15, 1.0))
	if act == Act.NAP:
		_begin(Act.LOOK, 2.0)
		squeak()


func _physics_process(delta: float) -> void:
	var p := global_position
	if not _primed:
		_primed = true
		_last_position = p
	var velocity := (p - _last_position) / delta
	var push := (velocity - _last_velocity) / delta
	_last_position = p
	_last_velocity = velocity
	push = push.limit_length(60.0)
	var local := global_basis.orthonormalized().inverse() * push
	var t := Time.get_ticks_msec() * 0.001
	var idle := sin(t * 2.1) * 0.4 * (0.25 + worry)
	_tilt_velocity += (Vector2(local.z, -local.x) * 0.10 - _tilt * 60.0 + Vector2(idle, idle * 0.7)) * delta
	_tilt_velocity *= exp(-1.7 * delta)
	_tilt += _tilt_velocity * delta
	_tilt = _tilt.limit_length(0.4)
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-7.0 * delta))
	_shock = maxf(0.0, _shock - delta * 0.7)
	_talk = maxf(0.0, _talk - delta * 3.4)
	_interest_left -= delta
	var fear := smoothstep(0.35, 1.0, maxf(worry, _shock * 0.8))
	_choose(delta, fear)
	_pose(delta, t, fear, velocity)
	_next_squeak -= delta * (1.0 + worry * 5.0 + minf(velocity.length(), 4.0))
	if _next_squeak <= 0.0 and act != Act.NAP:
		squeak()


func _begin(what: Act, seconds: float) -> void:
	act = what
	_act_left = seconds


func _choose(delta: float, fear: float) -> void:
	_calm = _calm + delta if fear < 0.05 and _shock <= 0.0 else 0.0
	_act_left -= delta
	if fear > 0.2:
		if act != Act.STAND:
			_begin(Act.STAND, 1.0)
		return
	if _act_left > 0.0:
		return
	if act != Act.STAND:
		_begin(Act.STAND, randf_range(1.0, 3.5))
	elif _calm > 26.0 and randf() < 0.45:
		_begin(Act.NAP, randf_range(7.0, 14.0))
	else:
		_begin([Act.LOOK, Act.LOOK, Act.PREEN, Act.HOP, Act.INSPECT].pick_random(), randf_range(1.6, 3.2))


func _pose(delta: float, t: float, fear: float, velocity: Vector3) -> void:
	var tremble := sin(t * 50.0) * 0.012 * fear
	var hop := 0.0
	var gaze := Vector2(sin(t * 0.7) * 0.18, 0.0)
	var roll := 0.0
	var lids := 1.0
	var flap := fear * 0.35 + clampf(velocity.length() * 0.12 - 0.05, 0.0, 1.0)
	match act:
		Act.LOOK:
			gaze = Vector2(sin(t * 1.5) * 0.85, -0.05)
		Act.PREEN:
			gaze = Vector2(1.5, 0.42 + sin(t * 11.0) * 0.07)
			flap += 0.18
		Act.NAP:
			gaze = Vector2(0.1, 0.4 + sin(t * 1.3) * 0.05)
			lids = 0.08
		Act.HOP:
			hop = absf(sin(t * 7.5)) * 0.22
			flap += 0.4
		Act.INSPECT:
			# Leans over to examine the paperwork, or whatever is down there.
			gaze = Vector2(0.45 * signf(sin(t * 0.8)), 0.62)
			roll = 0.16 * signf(sin(t * 0.8))
	if _interest_left > 0.0:
		var to := (global_basis.orthonormalized().inverse() * (_interest - global_position)).normalized()
		gaze = Vector2(clampf(atan2(to.x, to.z), -1.25, 1.25), clampf(-to.y * 0.8, -0.35, 0.6))
	_gaze = _gaze.lerp(gaze, 1.0 - exp(-(5.0 + _shock * 10.0) * delta))
	_body.position.y = hop
	_body.rotation = Vector3(_tilt.x, 0.0, _tilt.y + tremble)
	_body.scale = Vector3(1.0 + _squash * 0.5, 1.0 - _squash, 1.0 + _squash * 0.5)
	_head.rotation = Vector3(_gaze.y - _tilt.x * 0.6, _gaze.x, roll - _tilt.y * 0.8)
	_head.position = NECK + Vector3(0, -0.18 * fear * smoothstep(0.75, 1.0, worry), 0)
	_jaw.rotation.x = maxf(_talk, fear * 0.35) * 0.7
	# At its wits' end the inspector pulls the hat down over both eyes.
	var hide := smoothstep(0.8, 1.0, worry)
	_hat.position = Vector3(0, 0.82 - hide * 0.2, 0.1 + hide * 0.05) + Vector3(0, _shock * 0.14, 0)
	_flap = lerpf(_flap, flap, 1.0 - exp(-9.0 * delta))
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.8, 5.0)
	if _blink < 0.12:
		lids = 0.08
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var beat := sin(t * (9.0 + 13.0 * fear) + i * 0.4) * 0.5 + 0.5
		_wings[i].rotation = Vector3(0, 0, side * _flap * (0.35 + beat * 1.15))
		_brows[i].rotation.z = -side * lerpf(-0.05, 0.6, fear)
		_brows[i].position.y = 0.83 - 0.03 * fear - hide * 0.12
		var open := lerpf(1.0, 1.28, fear)
		_eyes[i].scale = _eyes[i].scale.lerp(Vector3(open, open * lids, 1.0), 1.0 - exp(-22.0 * delta))


func squeak() -> void:
	_next_squeak = randf_range(9.0, 16.0)
	_squash = 0.2
	_talk = 1.0
	_tilt_velocity += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (0.4 + worry)
	squeaked.emit(worry)
