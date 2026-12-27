class_name MemberBody
extends StaticBody3D
## Scene-side stand-in for one intact structural member: collider plus mesh.

var member: StructuralMember
var mesh: MeshInstance3D
## Current visual and collision offset caused by deflection.
var offset := Transform3D.IDENTITY
## Offset at which things resting here were last woken, so tiny shifts do not keep them awake.
var settled_offset := Vector3.ZERO
var _target := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _blend: float = 1.0
var _bend := Vector3.ZERO
var _bend_target := Vector3.ZERO


static func create(m: StructuralMember, room_floors: Dictionary) -> MemberBody:
	var b := MemberBody.new()
	b.member = m
	b.name = m.key.replace("/", "_")
	b.transform = m.rest
	b.collision_layer = Layers.MEMBER | Layers.PICK
	b.collision_mask = 0
	for spec in shape_boxes(m):
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec["size"]
		cs.shape = box
		cs.position = spec["offset"]
		b.add_child(cs)
	var mat := PhysicsMaterial.new()
	mat.friction = 0.75
	b.physics_material_override = mat
	b.mesh = MeshInstance3D.new()
	b.mesh.mesh = MemberArt.mesh_for(m, room_floors)
	b.add_child(b.mesh)
	if m.kind in MemberArt.BENDING:
		var h := (m.size * 0.5).max(Vector3.ONE * 0.01)
		var span := Vector3(1.0 / h.x, 0, 1.0 / h.z) if m.kind == "slab" else (Vector3(0, 1.0 / h.y, 0) if m.vertical \
				else (Vector3(1.0 / h.x, 0, 0) if h.x > h.z else Vector3(0, 0, 1.0 / h.z)))
		b.mesh.set_instance_shader_parameter("bend_span", span)
	return b


## Beams and floors sag between their supports, columns and walls bow out sideways.
func set_strain_bend(amount: float) -> bool:
	if not member.kind in MemberArt.BENDING:
		return false
	var dir := Vector3.DOWN
	if member.vertical:
		dir = Vector3(0, 0, 1) if member.size.x > member.size.z * 2.0 else Vector3(1, 0, 0).rotated(Vector3.UP, member.id * 2.4)
	_bend_target = dir * amount
	return not _bend.is_equal_approx(_bend_target)


static func shape_boxes(m: StructuralMember) -> Array:
	if m.boxes.is_empty():
		return [{"size": m.size, "offset": Vector3.ZERO}]
	return m.boxes


func set_deflection(target: Transform3D) -> void:
	_from = offset
	_target = target
	_blend = 0.0


## Eases towards the solved deflection. Returns true while moving.
func advance(delta: float) -> bool:
	var bending := not _bend.is_equal_approx(_bend_target)
	if bending:
		_bend = _bend.move_toward(_bend_target, delta * 0.35)
		mesh.set_instance_shader_parameter("bend", _bend)
	if _blend >= 1.0:
		return bending
	_blend = minf(1.0, _blend + delta * 1.6)
	var t := 1.0 - pow(1.0 - _blend, 2.0)
	offset = _from.interpolate_with(_target, t)
	apply_offset(offset, member.rest)
	return true


## Rotates about `pivot` (the member's own centre, or its host's) and then shifts.
func apply_offset(o: Transform3D, pivot: Transform3D) -> void:
	var about := Transform3D(Basis(), pivot.origin)
	transform = about * o * about.affine_inverse() * member.rest


## Steel bands with hazard paint, the sign of a strapped component.
func add_straps() -> void:
	var s := member.size
	var kit := MeshKit.new()
	var long := s.max_axis_index()
	for t in [-0.32, 0.0, 0.32]:
		var band := s + Vector3.ONE * 0.12
		band[long] = 0.28
		var at := Vector3.ZERO
		at[long] = s[long] * t
		kit.box(band, at, Color.WHITE, MeshKit.Pattern.HAZARD, 0.03)
	var node := MeshInstance3D.new()
	node.name = "straps"
	node.mesh = kit.commit()
	mesh.add_child(node)


func set_damage(amount: float) -> void:
	mesh.set_instance_shader_parameter("damage", amount)
