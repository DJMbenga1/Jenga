class_name Ragdoll
extends Node3D
## A worker who has lost all say in the matter. Eleven bodies on loose joints: hips, chest, head, two-part
## arms and legs, plus a hard hat that comes off. The worker's own parts follow these bodies.

const SHARE := {"hips": 0.2, "torso": 0.32, "head": 0.09, "upper": 0.035, "fore": 0.045, "thigh": 0.065, "shin": 0.05}
## How far each joint swings and twists. Generous on purpose.
const LOOSE := {"torso": [0.55, 0.5], "head": [0.75, 0.9], "upper": [2.3, 1.4], "fore": [1.9, 0.6], "thigh": [1.6, 0.7], "shin": [1.7, 0.3]}

var torso: RigidBody3D
var parts: Dictionary = {}
var hat: RigidBody3D
## Where the chest is, seen from the hip joint it turns on.
var middle := Vector3(0, 0.25, 0)

var _clock: float = 0.0
var _free: float = 0.0
var _kg: float = 90.0
var _dims: Dictionary


## `dims` are the parts of a WorkerLook.
func setup(weight: float, dims: Dictionary) -> void:
	_kg = weight
	_dims = dims
	var chest: AABB = dims["torso"]["box"]
	middle = chest.get_center() * Vector3(0, 1, 0)
	var radius := minf(chest.size.x, chest.size.z) * 0.46
	_body("torso", "torso", [_capsule(radius, maxf(chest.size.y * 0.95, radius * 2.02), chest.get_center())])
	torso = parts["torso"]
	torso.continuous_cd = true
	torso.collision_layer = Layers.WORKER
	var seat: AABB = dims["hips"]["box"]
	_body("hips", "hips", [_ball(minf(seat.size.x, seat.size.z) * 0.44, seat.get_center() * Vector3(0, 0.5, 0))])
	_body("head", "head", [_ball(maxf((dims["head"]["box"] as AABB).size.y * 0.44, 0.15), Vector3.ZERO)])
	for i in 2:
		var elbow: Vector3 = dims["fore_%d" % i]["at"] - dims["upper_%d" % i]["at"]
		var wrist: Vector3 = dims["hand_%d" % i]["at"] - dims["fore_%d" % i]["at"]
		var knee: Vector3 = dims["shin_%d" % i]["at"] - dims["thigh_%d" % i]["at"]
		var ankle: Vector3 = dims["foot_%d" % i]["at"] - dims["shin_%d" % i]["at"]
		_body("upper_%d" % i, "upper", [_limb(dims["upper_%d" % i]["box"], elbow)])
		var glove: AABB = dims["hand_%d" % i]["box"]
		_body("fore_%d" % i, "fore", [_limb(dims["fore_%d" % i]["box"], wrist), _ball(glove.size.x * 0.42, wrist + glove.get_center())])
		_body("thigh_%d" % i, "thigh", [_limb(dims["thigh_%d" % i]["box"], knee)])
		var boot: AABB = dims["foot_%d" % i]["box"]
		var sole := BoxShape3D.new()
		sole.size = boot.size * 0.9
		_body("shin_%d" % i, "shin", [_limb(dims["shin_%d" % i]["box"], ankle), [sole, ankle + boot.get_center()]])


func _body(id: String, kind: String, shapes: Array) -> void:
	var b := RigidBody3D.new()
	b.name = id
	b.mass = maxf(1.5, _kg * float(SHARE[kind]))
	b.collision_layer = 0
	b.collision_mask = Layers.SOLID | Layers.RUBBLE
	b.angular_damp = 1.1 if id == "torso" else 1.9
	b.linear_damp = 0.04
	var skin := PhysicsMaterial.new()
	skin.friction = 0.55
	skin.bounce = 0.28
	b.physics_material_override = skin
	for s: Array in shapes:
		var cs := CollisionShape3D.new()
		cs.shape = s[0]
		cs.position = s[1]
		b.add_child(cs)
	parts[id] = b


func _ball(radius: float, at: Vector3) -> Array:
	var s := SphereShape3D.new()
	s.radius = maxf(radius, 0.04)
	return [s, at]


func _capsule(radius: float, height: float, at: Vector3) -> Array:
	var s := CapsuleShape3D.new()
	s.radius = radius
	s.height = height
	return [s, at]


func _limb(box: AABB, end: Vector3) -> Array:
	var r := maxf(0.035, minf(box.size.x, box.size.z) * 0.42)
	return _capsule(r, maxf(end.length() + r, r * 2.05), end * 0.5)


## `pose`: part name -> where the worker's own parts are right now (world).
func launch(pose: Dictionary, speed: Vector3) -> void:
	var spin := Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * clampf(speed.length() * 1.15, 2.0, 11.0)
	for id: String in parts:
		var b: RigidBody3D = parts[id]
		add_child(b)
		b.global_transform = (pose[id] as Transform3D).orthonormalized()
		b.linear_velocity = speed * randf_range(0.85, 1.12)
		b.angular_velocity = spin * (1.0 if id in ["torso", "hips"] else randf_range(0.2, 1.4))
	_tie("torso", "hips")
	_tie("head", "torso", Vector3(0, -(_dims["head"]["box"] as AABB).size.y * 0.42, 0))
	for i in 2:
		_tie("upper_%d" % i, "torso")
		_tie("fore_%d" % i, "upper_%d" % i)
		_tie("thigh_%d" % i, "hips")
		_tie("shin_%d" % i, "thigh_%d" % i)
	if speed.length() > 4.5:
		_lose_hat(pose["hat"], speed)


## The same parts without any physics, for a worker another computer throws about.
func stand_in(pose: Dictionary) -> void:
	set_physics_process(false)
	for id: String in parts:
		_still(parts[id], pose[id])


func add_hat(at: Transform3D) -> void:
	hat = RigidBody3D.new()
	_still(hat, at)


func _still(b: RigidBody3D, at: Transform3D) -> void:
	b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	b.freeze = true
	b.collision_layer = 0
	b.collision_mask = 0
	add_child(b)
	b.global_transform = at.orthonormalized()


func _lose_hat(at: Transform3D, speed: Vector3) -> void:
	hat = RigidBody3D.new()
	hat.mass = 1.2
	hat.collision_layer = 0
	hat.collision_mask = Layers.SOLID | Layers.RUBBLE
	hat.angular_damp = 0.6
	var bouncy := PhysicsMaterial.new()
	bouncy.bounce = 0.5
	hat.physics_material_override = bouncy
	var box: AABB = _dims["hat"]["box"]
	var s := CylinderShape3D.new()
	s.radius = box.size.x * 0.46
	s.height = box.size.y * 0.8
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.position = box.get_center()
	hat.add_child(cs)
	add_child(hat)
	hat.global_transform = at.orthonormalized()
	hat.linear_velocity = speed * 0.8 + Vector3(randf_range(-1.5, 1.5), randf_range(3.0, 5.5), randf_range(-1.5, 1.5))
	hat.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-12, 12), randf_range(-9, 9))


## Not everybody is as slim as a window. Until they are through, only the ground is in their way.
func fit_through(seconds: float) -> void:
	_free = seconds
	_touch(Layers.GROUND)


func _touch(what: int) -> void:
	for b: RigidBody3D in parts.values() + ([hat] if is_instance_valid(hat) else []):
		b.collision_mask = what


func shove(speed: Vector3) -> void:
	for id: String in parts:
		(parts[id] as RigidBody3D).linear_velocity += speed


func center() -> Vector3:
	return torso.global_transform * middle


## Arms and legs paddle while there is nothing underneath. Nobody has a say in where the rest goes.
func _physics_process(delta: float) -> void:
	_clock += delta
	if _free > 0.0:
		_free -= delta
		if _free <= 0.0:
			_touch(Layers.SOLID | Layers.RUBBLE)
	var falling := torso.linear_velocity.length() > 4.5 and _clock > 0.12
	if falling:
		for i in 2:
			var beat := sin(_clock * 17.0 + i * PI)
			_twist("upper_%d" % i, Vector3(beat, 0.3, cos(_clock * 13.0) * 0.8), 62.0)
			_twist("thigh_%d" % i, Vector3(-beat, 0, 0.2), 48.0)
			_twist("shin_%d" % i, Vector3(beat * 0.6, 0, 0), 30.0)


func _twist(id: String, axis: Vector3, power: float) -> void:
	var b: RigidBody3D = parts[id]
	b.apply_torque(b.global_basis * axis * power * b.mass * 0.03)


func _tie(id: String, to: String, shift := Vector3.ZERO) -> void:
	var j := ConeTwistJoint3D.new()
	var kind := id.get_slice("_", 0)
	j.swing_span = minf(LOOSE[kind][0], PI)
	j.twist_span = LOOSE[kind][1]
	add_child(j)
	# The cone opens along the joint's X axis: point it down the limb.
	var b: RigidBody3D = parts[id]
	var out := b.global_basis.y if kind in ["torso", "head"] else -b.global_basis.y
	var side := b.global_basis.z
	j.global_transform = Transform3D(Basis(out, side, out.cross(side)).orthonormalized(), b.global_transform * shift)
	j.node_a = j.get_path_to(parts[to])
	j.node_b = j.get_path_to(b)
