class_name Duck
extends Node3D
## The company's structural inspection mascot. Presentation only: the loss condition reads the
## platform under it, so wobbling can never end a match by accident.

signal squeaked(distress: float)

const YELLOW := Color("ffc919")
const BEAK := Color("f47a1f")
const HAT := Color("fbf6ea")

## 0 calm .. 1 terrified. Fed by the match from structural strain and platform movement.
var worry: float = 0.0

var _tilt := Vector2.ZERO
var _tilt_velocity := Vector2.ZERO
var _last_position := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _primed: bool = false
var _squash: float = 0.0
var _next_squeak: float = 6.0
var _body: Node3D
var _brows: Array[MeshInstance3D] = []
var _eyes: Array[MeshInstance3D] = []


func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	var sdf := SdfMesher.new()
	sdf.add(Vector3(0, 0.78, -0.05), Vector3(0.92, 0.72, 1.1), YELLOW, 0.3)
	sdf.add(Vector3(0, 0.45, -0.05), Vector3(0.78, 0.45, 0.92), YELLOW, 0.3)
	sdf.add(Vector3(0, 1.12, -1.02), Vector3(0.36, 0.34, 0.36), YELLOW, 0.45)
	sdf.add(Vector3(0.82, 0.86, -0.18), Vector3(0.2, 0.36, 0.58), YELLOW.darkened(0.04), 0.14)
	sdf.add(Vector3(-0.82, 0.86, -0.18), Vector3(0.2, 0.36, 0.58), YELLOW.darkened(0.04), 0.14)
	sdf.add(Vector3(0, 1.82, 0.42), Vector3(0.68, 0.64, 0.66), YELLOW, 0.28)
	sdf.add(Vector3(0, 1.72, 1.08), Vector3(0.36, 0.1, 0.32), BEAK, 0.06)
	sdf.add(Vector3(0, 1.58, 1.02), Vector3(0.28, 0.08, 0.24), BEAK.darkened(0.12), 0.05)
	var kit := MeshKit.new()
	sdf.build(kit, AABB(Vector3(-1.25, -0.15, -1.6), Vector3(2.5, 2.85, 3.2)), 0.085)
	# Hard hat with brim, ridge and company badge.
	var hat := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-9.0)), Vector3(0, 2.12, 0.36))
	kit.ball(Vector3(0.68, 0.56, 0.72), hat.origin, HAT, 24, hat.basis, 0.0, 1.0)
	kit.cylinder(0.86, 0.09, hat * Vector3(0, 0.03, 0.08), HAT, MeshKit.Pattern.PLAIN, 28, hat.basis)
	kit.box(Vector3(0.17, 0.12, 0.8), hat * Vector3(0, 0.53, 0), HAT.darkened(0.06), MeshKit.Pattern.PLAIN, 0.05, hat.basis)
	kit.cylinder(0.17, 0.06, hat * Vector3(0, 0.27, 0.66), Color("e8502e"), MeshKit.Pattern.PLAIN, 18,
			hat.basis * Basis(Vector3.RIGHT, deg_to_rad(68.0)))
	var toy := StandardMaterial3D.new()
	toy.vertex_color_use_as_albedo = true
	toy.vertex_color_is_srgb = true
	toy.roughness = 0.28
	toy.metallic_specular = 0.55
	toy.clearcoat_enabled = true
	toy.clearcoat = 0.4
	# A little glow keeps the duck unmistakably yellow in its own shadow.
	toy.emission_enabled = true
	toy.emission = Color(0.36, 0.2, 0.01)
	toy.emission_energy_multiplier = 0.55
	var shell := MeshInstance3D.new()
	shell.mesh = kit.commit(toy)
	_body.add_child(shell)
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = MeshKit.new() \
				.ball(Vector3(0.13, 0.18, 0.07), Vector3.ZERO, Color("16121a"), 16) \
				.ball(Vector3(0.045, 0.055, 0.03), Vector3(0.035, 0.07, 0.055), Color.WHITE, 10).commit(toy)
		eye.position = Vector3(side * 0.32, 1.95, 0.98)
		eye.rotation.y = side * 0.42
		_body.add_child(eye)
		_eyes.append(eye)
		var brow := MeshInstance3D.new()
		brow.mesh = MeshKit.new().box(Vector3(0.24, 0.055, 0.06), Vector3.ZERO, Color("a36a00"),
				MeshKit.Pattern.PLAIN, 0.025).commit(toy)
		brow.position = Vector3(side * 0.33, 2.17, 0.99)
		brow.rotation.y = side * 0.42
		_body.add_child(brow)
		_brows.append(brow)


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
	var local := global_basis.inverse() * push
	var idle := sin(Time.get_ticks_msec() * 0.0021) * 0.4 * (0.25 + worry)
	_tilt_velocity += (Vector2(local.z, -local.x) * 0.10 - _tilt * 60.0 + Vector2(idle, idle * 0.7)) * delta
	_tilt_velocity *= exp(-1.7 * delta)
	_tilt += _tilt_velocity * delta
	_tilt = _tilt.limit_length(0.4)
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-7.0 * delta))
	var fear := smoothstep(0.35, 1.0, worry)
	var tremble := sin(Time.get_ticks_msec() * 0.05) * 0.012 * fear
	_body.rotation = Vector3(_tilt.x, 0.0, _tilt.y + tremble)
	_body.scale = Vector3(1.0 + _squash * 0.5, 1.0 - _squash, 1.0 + _squash * 0.5)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_brows[i].rotation.z = -side * lerpf(-0.05, 0.6, fear)
		_brows[i].position.y = lerpf(2.17, 2.24, fear)
		_eyes[i].scale = Vector3.ONE * lerpf(1.0, 1.28, fear)
	_next_squeak -= delta * (1.0 + worry * 5.0 + minf(velocity.length(), 4.0))
	if _next_squeak <= 0.0:
		squeak()


func squeak() -> void:
	_next_squeak = randf_range(9.0, 16.0)
	_squash = 0.2
	_tilt_velocity += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (0.4 + worry)
	squeaked.emit(worry)
