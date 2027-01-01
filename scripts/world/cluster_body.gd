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
## The way back into the frame of each member, in the order of member_ids, and half its size. A heap asks which
## member was hit hundreds of times a second.
var _back: Array[Transform3D] = []
var _half := PackedVector3Array()
## Halfway between the two members of each bond, in the order of bond_ids.
var _bond_spots := PackedVector3Array()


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
		# Slightly smaller than the mesh, so neighbours do not start out interpenetrating.
		for spec in MemberBody.shapes_of(m, 0.1 * m.art_scale):
			var o := c.create_shape_owner(c)
			c.shape_owner_add_shape(o, spec["shape"])
			c.shape_owner_set_transform(o, local * Transform3D(Basis(), spec["at"]))
			c.shape_owner_ids.append(id)
		var node: MeshInstance3D = mesh_nodes[id]
		if node.get_parent():
			node.get_parent().remove_child(node)
		c.add_child(node)
		node.transform = local
		c.meshes[id] = node
		c._seats[id] = local
		c._back.append(local.affine_inverse())
		c._half.append(m.size * 0.5)
		if shown.has(id):
			var from: Transform3D = shown[id]
			from.origin -= com
			node.transform = from
			c._eased_from[id] = from
			c._ease = 0.0
	for jid in bonds:
		var j := graph.joints[jid]
		c._bond_spots.append(((c._seats[j.a] as Transform3D).origin + (c._seats[j.b] as Transform3D).origin) * 0.5)
	if single:
		var m := graph.members[ids[0]]
		c.label = m.label()
		c.material_id = m.material
		var d := Tuning.material(m.material)
		c.hard = d["hard"]
		c.physics_material_override = skin(minf(0.5, d["friction"]), float(d["bounce"]) * 0.5)
		c.linear_damp = d["drag"]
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
func member_near(at: Vector3, _graph: StructureGraph) -> int:
	var nearest := member_ids[0]
	if member_ids.size() == 1:
		return nearest
	var best := 1e9
	var here := global_transform.affine_inverse() * at
	for i in member_ids.size():
		var local := _back[i] * here
		var gap := local.distance_squared_to(local.clamp(-_half[i], _half[i]))
		if gap < best:
			best = gap
			nearest = member_ids[i]
	return nearest


## The bonds from the nearest to a world point to the furthest.
func bonds_near(at: Vector3) -> PackedInt32Array:
	var here := global_transform.affine_inverse() * at
	var keys := PackedInt64Array()
	for i in bond_ids.size():
		keys.append(int(_bond_spots[i].distance_squared_to(here) * 1000.0) * 65536 + bond_ids[i])
	keys.sort()
	var out := PackedInt32Array()
	for k in keys:
		out.append(k & 65535)
	return out


func has_member(kind: String, graph: StructureGraph) -> bool:
	for id in member_ids:
		if graph.members[id].kind == kind:
			return true
	return false
