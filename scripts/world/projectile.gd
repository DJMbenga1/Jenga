class_name Projectile
extends Node3D
## Something that flies in a straight line until it hits anything solid, and then explodes: rockets,
## returned photocopiers and the company satellite.

signal struck(at: Vector3)

var lifetime: float = 9.0

var building: Building
var effects: Effects
var velocity := Vector3.ZERO
## {"radius", "damage", "push"} for Building.explode.
var blast: Dictionary = {}
var spin := Vector3.ZERO
var smoke: float = 0.7
## How far it corkscrews off its line, in radians per second.
var wobble: float = 0.0

var _age: float = 0.0
var _trail: float = 0.0


static func rocket_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	var ahead := Basis(Vector3.RIGHT, PI * 0.5)
	k.cylinder(0.14, 0.7, Vector3.ZERO, Color("fbf1dc"), MeshKit.Pattern.PLAIN, 14, ahead)
	k.cylinder(0.14, 0.32, Vector3(0, 0, 0.5), Color("e8502e"), MeshKit.Pattern.PLAIN, 14, ahead, 0.02)
	for i in 4:
		k.box(Vector3(0.03, 0.3, 0.22), Vector3(0, 0.2, -0.3).rotated(Vector3.BACK, i * PI * 0.5), Color("e8502e"),
				MeshKit.Pattern.PLAIN, 0.01, Basis(Vector3.BACK, i * PI * 0.5))
	return k.commit()


func launch(mesh: Mesh, from: Vector3, speed: Vector3) -> void:
	velocity = speed
	position = from
	var m := MeshInstance3D.new()
	m.mesh = mesh
	add_child(m)
	var ahead := speed.normalized()
	basis = Basis.looking_at(-ahead, Vector3.UP if absf(ahead.y) < 0.95 else Vector3.RIGHT)
	building.incoming += 1


## For whatever knows where it wants to go.
func _steer(_delta: float) -> void:
	pass


func _exit_tree() -> void:
	if is_instance_valid(building):
		building.incoming -= 1


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_age += delta
	_steer(delta)
	if wobble > 0.0:
		velocity = velocity.rotated(Vector3.UP, sin(_age * 15.0) * wobble * delta)
		velocity = velocity.rotated(velocity.cross(Vector3.UP).normalized(), cos(_age * 15.0) * wobble * delta)
	_trail -= delta
	if _trail <= 0.0:
		_trail = 0.045
		effects.puff(global_position - velocity.normalized() * 0.5, 2, 0.25 * smoke, 0.7 * smoke, Color("ffcf8a") if _age < 0.2 else Color("efe6d8"), 0.7)
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit["position"] - velocity.normalized() * 0.1
		building.explode(global_position, blast["radius"], blast["damage"], blast["push"])
		struck.emit(global_position)
		queue_free()
		return
	global_position = to
	rotate_object_local(Vector3.RIGHT, spin.x * delta)
	rotate_object_local(Vector3.UP, spin.y * delta)
	if _age > lifetime or to.y < -10.0:
		queue_free()
