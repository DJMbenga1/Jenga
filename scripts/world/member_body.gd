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
var shown_damage: float = 0.0
## Goes up whenever it is to look different. Whoever passes that on compares this.
var changes: int = 0:
	set(to):
		changes = to
		member.mark()


static func create(m: StructuralMember, room_floors: Dictionary) -> MemberBody:
	var b := MemberBody.new()
	b.member = m
	b.name = m.key.replace("/", "_")
	b.transform = m.rest
	b.collision_layer = Layers.MEMBER | Layers.PICK
	b.collision_mask = 0
	if m.kind == "fixture":
		b.collision_layer = Layers.PICK  # Nobody bumps into a picture frame while it hangs.
	b._add_shapes()
	b.physics_material_override = LooseBody.skin(minf(0.75, Tuning.material(m.material)["friction"]), 0.0)
	b.mesh = MeshInstance3D.new()
	b.mesh.mesh = MemberArt.mesh_for(m, room_floors)
	b.add_child(b.mesh)
	if m.kind == "fixture" and m.size.z < 0.4:
		b.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if m.kind in MemberArt.BENDING:
		var h := (m.size * 0.5).max(Vector3.ONE * 0.01)
		var span := Vector3(1.0 / h.x, 0, 1.0 / h.z) if m.kind == "slab" else (Vector3(0, 1.0 / h.y, 0) if m.vertical \
				else (Vector3(1.0 / h.x, 0, 0) if h.x > h.z else Vector3(0, 0, 1.0 / h.z)))
		b.mesh.set_instance_shader_parameter("bend_span", span)
	return b


## Shape owner of every cell that still stands, once the member has a hole.
var _cells: Dictionary = {}
## The holes the collision was last made for.
var _made_for: int = 0


## (Straight to the physics object: a node for every piece of every wall would be thousands.)
func _add_shape(shape: Shape3D, at: Vector3) -> int:
	var owner_id := create_shape_owner(self)
	shape_owner_add_shape(owner_id, shape)
	shape_owner_set_transform(owner_id, Transform3D(Basis(), at))
	return owner_id


func _add_shapes() -> void:
	for spec in shapes_of(member):
		_add_shape(spec["shape"], spec["at"])


## After cells were knocked out or put back: collision and picture follow.
func refresh_cells() -> void:
	if member.gone != _made_for:
		if _made_for == 0 or member.gone == 0:
			for o in get_shape_owners():
				remove_shape_owner(o)
			_cells.clear()
		if member.gone == 0:
			_add_shapes()
		else:
			for k in (Fracture.of(member)["cells"] as Array).size():
				var stands := not member.gone >> k & 1
				if stands and not _cells.has(k) and Fracture.is_solid(member, k):
					_cells[k] = _add_shape(Fracture.shape(member, k, false), Fracture.cell_center(member, k))
				elif not stands and _cells.has(k):
					remove_shape_owner(_cells[k])
					_cells.erase(k)
		_made_for = member.gone
	Fracture.show_on(mesh, member)


## [{"shape", "at"}] of what is left of a member. `margin` shrinks boxes a little on all sides, for something that
## has come loose, which also does without the exact outline of its holes.
static func shapes_of(m: StructuralMember, margin := 0.0) -> Array:
	if m.gone != 0:
		return Fracture.rough_shapes(m) if margin > 0.0 else Fracture.remaining_shapes(m)
	var out: Array = []
	for spec in shape_boxes(m):
		var box := BoxShape3D.new()
		box.size = ((spec["size"] as Vector3) - Vector3.ONE * margin).max(Vector3.ONE * 0.05)
		out.append({"shape": box, "at": spec["offset"]})
	return out


## Beams and floors sag between their supports, columns and walls bow out sideways.
func set_strain_bend(amount: float) -> bool:
	if not member.kind in MemberArt.BENDING:
		return false
	var dir := Vector3.DOWN
	if member.vertical:
		dir = Vector3(0, 0, 1) if member.size.x > member.size.z * 2.0 else Vector3(1, 0, 0).rotated(Vector3.UP, member.id * 2.4)
	if _bend_target.distance_to(dir * amount) > 0.004:
		changes += 1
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
	changes += 1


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
	if mesh.has_node("straps"):
		return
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
	if absf(amount - shown_damage) > 0.004:
		changes += 1
	shown_damage = amount
	mesh.set_instance_shader_parameter("damage", amount)
