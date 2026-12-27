class_name Ragdoll
extends Node3D
## A worker who has lost all say in the matter: torso, head, gloves and boots on loose joints.
## The worker's own meshes follow these bodies while it exists.

const PARTS := {
	"torso": [Vector3(0, 0.6, 0), 0.5], "head": [Vector3(0, 1.03, 0), 0.09],
	"hand0": [Vector3(-0.44, 0.55, 0.05), 0.05], "hand1": [Vector3(0.44, 0.55, 0.05), 0.05],
	"foot0": [Vector3(-0.16, 0.11, 0.02), 0.1], "foot1": [Vector3(0.16, 0.11, 0.02), 0.1],
}

var torso: RigidBody3D
var parts: Dictionary = {}


func setup(weight: float) -> void:
	for id: String in PARTS:
		var b := RigidBody3D.new()
		b.name = id
		b.mass = weight * float(PARTS[id][1])
		b.collision_layer = Layers.WORKER if id == "torso" else 0
		b.collision_mask = Layers.SOLID | Layers.RUBBLE
		b.continuous_cd = id == "torso"
		b.angular_damp = 1.4 if id == "torso" else 2.5
		b.linear_damp = 0.05
		b.position = PARTS[id][0]
		var cs := CollisionShape3D.new()
		match id.left(4):
			"tors":
				var capsule := CapsuleShape3D.new()
				capsule.radius = 0.27
				capsule.height = 0.72
				cs.shape = capsule
			"head":
				var ball := SphereShape3D.new()
				ball.radius = 0.29
				cs.shape = ball
			"hand":
				var glove := SphereShape3D.new()
				glove.radius = 0.12
				cs.shape = glove
			_:
				var boot := BoxShape3D.new()
				boot.size = Vector3(0.2, 0.18, 0.32)
				cs.shape = boot
		b.add_child(cs)
		parts[id] = b
	torso = parts["torso"]


## Places the body at the worker's feet and lets go.
func launch(at: Transform3D, speed: Vector3) -> void:
	global_transform = at
	for id: String in parts:
		add_child(parts[id])
	_tie("head", Vector3(0, 0.88, 0), 0.6)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_tie("hand%d" % i, Vector3(side * 0.29, 0.76, 0), 1.9)
		_tie("foot%d" % i, Vector3(side * 0.15, 0.36, 0), 1.2)
	var spin := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() \
			* clampf(speed.length(), 2.0, 9.0)
	for id: String in parts:
		var b: RigidBody3D = parts[id]
		b.linear_velocity = speed * randf_range(0.85, 1.1)
		b.angular_velocity = spin * (1.0 if id == "torso" else 0.4)


func shove(speed: Vector3) -> void:
	for id: String in parts:
		(parts[id] as RigidBody3D).linear_velocity += speed


func _tie(id: String, at: Vector3, swing: float) -> void:
	var j := ConeTwistJoint3D.new()
	j.position = at
	j.swing_span = swing
	j.twist_span = swing
	add_child(j)
	j.node_a = j.get_path_to(torso)
	j.node_b = j.get_path_to(parts[id])
