class_name ClusterBody
extends LooseBody
## One or more detached structural members falling as a single rigid piece until impacts split it.

var member_ids := PackedInt32Array()
## Joints that still hold the piece together (ids into the graph).
var bond_ids := PackedInt32Array()
var meshes: Dictionary = {}
## Part of a large collapse: its connections are spent, so it cannot hang from its neighbours.
var fragile: bool = false
var age: float = 0.0
## Collision shape index -> member id.
var shape_owner_ids := PackedInt32Array()
## Member id -> its place in the piece. Meshes ease towards it from the sagging pose they were seen in.
var _seats: Dictionary = {}
var _eased_from: Dictionary = {}
var _ease: float = 1.0


## `poses`: member id -> world transform. `mesh_nodes`: member id -> MeshInstance3D to adopt.
## `shown`: member id -> where the mesh was last drawn, when that differs from its pose.
static func create(graph: StructureGraph, ids: PackedInt32Array, bonds: PackedInt32Array,
		poses: Dictionary, mesh_nodes: Dictionary, shown := {}) -> ClusterBody:
	var c := ClusterBody.new()
	c.member_ids = ids
	c.bond_ids = bonds
	var total := 0.0
	var com := Vector3.ZERO
	for id in ids:
		var m := graph.members[id]
		total += m.mass
		com += (poses[id] as Transform3D).origin * m.mass
	com /= maxf(total, 0.001)
	c.position = com
	c.mass = maxf(total, 1.0)
	c.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	c.center_of_mass = Vector3.ZERO
	c.collision_layer = Layers.LOOSE | Layers.PICK
	c.collision_mask = Layers.ALL_BODIES
	c.setup_physics(0.4, 0.02, 8)
	var single := ids.size() == 1
	for id in ids:
		var m := graph.members[id]
		var local: Transform3D = poses[id]
		local.origin -= com
		for spec in MemberBody.shape_boxes(m):
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			# Slightly smaller than the mesh, so neighbours do not start out interpenetrating.
			box.size = ((spec["size"] as Vector3) - Vector3.ONE * 0.1 * m.art_scale).max(Vector3.ONE * 0.05)
			cs.shape = box
			cs.transform = local * Transform3D(Basis(), spec["offset"])
			c.add_child(cs)
			c.shape_owner_ids.append(id)
		var node: MeshInstance3D = mesh_nodes[id]
		if node.get_parent():
			node.get_parent().remove_child(node)
		c.add_child(node)
		node.transform = local
		c.meshes[id] = node
		c._seats[id] = local
		if shown.has(id):
			var from: Transform3D = shown[id]
			from.origin -= com
			node.transform = from
			c._eased_from[id] = from
			c._ease = 0.0
	if single:
		var m := graph.members[ids[0]]
		c.label = m.label()
		c.material_id = m.material
	else:
		c.label = "UNLICENSED FALLING OBJECT"
		c.material_id = "concrete"
	return c


func pose_of(id: int) -> Transform3D:
	return global_transform * (_seats[id] as Transform3D)


func lowest_member_height() -> float:
	var y := 1e9
	for id in member_ids:
		y = minf(y, pose_of(id).origin.y)
	return y


func _process(delta: float) -> void:
	if _ease >= 1.0:
		set_process(false)
		return
	_ease = minf(1.0, _ease + delta * 2.2)
	for id: int in _eased_from:
		(meshes[id] as MeshInstance3D).transform = (_eased_from[id] as Transform3D).interpolate_with(
				_seats[id], smoothstep(0.0, 1.0, _ease))


## The member whose box lies closest to a world point.
func member_near(at: Vector3, graph: StructureGraph) -> int:
	var nearest := member_ids[0]
	var best := 1e9
	for id in member_ids:
		var local := pose_of(id).affine_inverse() * at
		var half := graph.members[id].size * 0.5
		var gap := local.distance_squared_to(local.clamp(-half, half))
		if gap < best:
			best = gap
			nearest = id
	return nearest


func has_member(kind: String, graph: StructureGraph) -> bool:
	for id in member_ids:
		if graph.members[id].kind == kind:
			return true
	return false
