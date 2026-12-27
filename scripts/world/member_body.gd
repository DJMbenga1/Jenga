class_name MemberBody
extends StaticBody3D
## Scene-side stand-in for one intact structural member: collider plus mesh.

var member: StructuralMember
var mesh: MeshInstance3D
## Current visual and collision offset caused by deflection.
var offset := Transform3D.IDENTITY
var _target := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _blend: float = 1.0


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
	return b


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
	if _blend >= 1.0:
		return false
	_blend = minf(1.0, _blend + delta * 1.6)
	var t := 1.0 - pow(1.0 - _blend, 2.0)
	offset = _from.interpolate_with(_target, t)
	apply_offset(offset, member.rest)
	return true


## Rotates about `pivot` (the member's own centre, or its host's) and then shifts.
func apply_offset(o: Transform3D, pivot: Transform3D) -> void:
	var about := Transform3D(Basis(), pivot.origin)
	transform = about * o * about.affine_inverse() * member.rest


func set_damage(amount: float) -> void:
	mesh.set_instance_shader_parameter("damage", amount)
