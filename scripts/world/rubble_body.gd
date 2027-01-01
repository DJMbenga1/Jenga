class_name RubbleBody
extends LooseBody
## A chunk of a broken member, a splinter of furniture or what was inside it. Heavy enough to matter,
## never worth points. A large one that lands hard breaks once more. While it flies it is a projectile:
## it hits workers and damages what it meets. Once slow, it is scenery again.

## A cell with less of the member in it than this only leaves dust.
const LEAST_CELL := 0.12
## Faster than this a chunk counts as flying, slower than the second it has landed.
const FLYING := 5.5
const LANDED := 3.0
const PUNCH := 1.5

static var _meshes: Dictionary = {}

var mesh: MeshInstance3D
var brittle: bool = false
var tint := Color.WHITE
var flying: bool = false
## Running over it is not advisable.
var slippery: bool = false
var _contacts: int = 0
## The cells of a component this consists of, while it still holds together.
var source: StructuralMember
var cells := PackedInt32Array()
## Where the component's own frame is, seen from here, and the middle of these cells in it.
var cell_frame := Transform3D.IDENTITY
var cell_center := Vector3.ZERO
## Half its width, roughly.
var reach: float = 0.4


static func tint_for(m: StructuralMember) -> Color:
	match m.material:
		"brick":
			return Color(m.style.get("tint", "c8553d"))
		"steel":
			return MemberArt.STEEL
		"wood":
			return MemberArt.TIMBER
		"plaster":
			return Color(m.style.get("paint", "efe6d2"))
		"glass":
			return Color("bfeaf2")
	return MemberArt.CONCRETE


static func _plain(material: String, kg: float, color: Color) -> RubbleBody:
	var r := RubbleBody.new()
	r.max_hp = 0.0
	r.label = "DEBRIS"
	r.tint = color
	r.mass = maxf(6.0, kg)
	r.collision_layer = Layers.RUBBLE
	r.collision_mask = Layers.GROUND | Layers.MEMBER | Layers.LOOSE | Layers.RUBBLE
	r._contacts = 3 if r.mass > 60.0 else 0
	r.set_material(material, r._contacts)
	return r


## Sends it off. Anything fast enough becomes a projectile.
func launch(velocity: Vector3) -> void:
	linear_velocity = velocity
	if velocity.length() < FLYING or flying:
		return
	flying = true
	ram = PUNCH
	report(maxi(_contacts, 2))
	collision_mask |= Layers.WORKER


func land() -> void:
	flying = false
	ram = 1.0
	report(_contacts)
	collision_mask &= ~Layers.WORKER


## A piece of a broken item.
static func shard(material: String, size: Vector3, kg: float, color: Color) -> RubbleBody:
	var r := _plain(material, kg, color)
	size = size.clamp(Vector3.ONE * 0.16, Vector3.ONE * 1.1).snapped(Vector3.ONE * 0.1)
	r._box(size, 0.35, randi() % 3)
	return r


## Something that was inside: a can, a cushion, a duckling (data/furniture.json, "contents").
## `tint`: which of its colours, or -1 for any.
static func content(id: String, which := -1) -> RubbleBody:
	var d: Dictionary = Tuning.file("furniture")["contents"][id]
	var tints: Array = d["tints"]
	if which < 0:
		which = randi() % tints.size()
	var color := Color(tints[which])
	var size := Vector3(d["size"][0], d["size"][1], d["size"][2])
	var r := _plain(d["material"], d["mass"], color)
	r.set_material(d["material"], 0, float(d.get("bounce", -1.0)))
	r.recipe = ["content", id, which]
	r.slippery = d.get("slippery", false)
	r.label = id
	var cs := CollisionShape3D.new()
	match d["shape"]:
		"ball":
			var ball := SphereShape3D.new()
			ball.radius = size.x * 0.5
			cs.shape = ball
		"axle":
			var roll := CylinderShape3D.new()
			roll.radius = size.y * 0.5
			roll.height = size.x
			cs.shape = roll
			cs.rotation.z = PI * 0.5
		_:
			var box := BoxShape3D.new()
			box.size = size
			cs.shape = box
	r.add_child(cs)
	r.mesh = MeshInstance3D.new()
	r.mesh.mesh = FurnitureArt.content_mesh(id, size, color)
	r.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.add_child(r.mesh)
	return r


func _box(size: Vector3, damage: float, variant: int) -> void:
	recipe = ["chunk", size, tint, material_id, variant, damage, mass]
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size * 0.9
	cs.shape = box
	add_child(cs)
	mesh = MeshInstance3D.new()
	mesh.mesh = _chunk_mesh(size, tint, material_id, variant)
	mesh.set_instance_shader_parameter("damage", damage)
	add_child(mesh)


## The piece that filled some neighbouring cells of a wall, floor or column, or null if there is hardly anything
## of it. Its transform is its place in the component.
static func from_cells(m: StructuralMember, ids: PackedInt32Array) -> RubbleBody:
	var p := Fracture.of(m)
	var solid := PackedInt32Array()
	var area := 0.0
	var center := Vector3.ZERO
	for k in ids:
		var body: float = p["cells"][k]["body"]
		if body >= LEAST_CELL:
			solid.append(k)
			area += body
			center += Fracture.cell_center(m, k) * body
	if solid.is_empty():
		return null
	center /= area
	var r := _plain(m.material, m.mass * area / float(p["total"]) * 0.8, tint_for(m))
	r.source = m
	r.cells = solid
	r.cell_center = center
	r.cell_frame = Transform3D(Basis(), -center)
	r.position = center
	r.reach = sqrt(area) * 0.5
	r.brittle = solid.size() > 1 or (r.mass > 150.0 and not m.material in ["wood", "steel"])
	var like := Fracture.chunk_scale(m)
	for k in solid:
		var at := Fracture.cell_center(m, k) - center
		var o := r.create_shape_owner(r)
		r.shape_owner_add_shape(o, Fracture.shape(m, k, true))
		r.shape_owner_set_transform(o, Transform3D(Basis(), at))
		var part := MeshInstance3D.new()
		part.mesh = Fracture.chunk_mesh(m, k)
		part.set_instance_shader_parameter("damage", 0.3)
		Fracture.paint_chunk(part, m)
		if r.mesh == null:
			r.mesh = part
			r.add_child(part)
			part.position = at
			part.scale = like
		else:
			# (Children of the first one, so that the whole clump can be moved and shrunk by it.)
			r.mesh.add_child(part)
			part.position = (at - r.mesh.position) / like
	return r


## A fragment of a chunk.
static func crumb(of: RubbleBody) -> RubbleBody:
	var size := Vector3(randf_range(0.35, 0.65), randf_range(0.25, 0.42), randf_range(0.35, 0.6)).snapped(Vector3.ONE * 0.1)
	var r := _plain(of.material_id, of.mass * 0.2, of.tint)
	r._box(size, 0.4, randi() % 3)
	return r


## One that has been described by another computer.
static func like(size: Vector3, color: Color, material: String, variant: int, damage: float, kg: float) -> RubbleBody:
	var r := _plain(material, kg, color)
	r._box(size, damage, variant)
	return r


static func create(m: StructuralMember, size: Vector3, color: Color) -> RubbleBody:
	var r := _plain(m.material, m.mass / maxf(0.01, m.size.x * m.size.y * m.size.z) * size.x * size.y * size.z * 0.8, color)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = (size - Vector3.ONE * 0.06).max(Vector3.ONE * 0.05)
	cs.shape = box
	r.add_child(cs)
	r.mesh = MeshInstance3D.new()
	var variant := randi() % 3
	r.recipe = ["chunk", size, color, m.material, variant, 0.55, r.mass]
	r.mesh.mesh = _chunk_mesh(size, color, m.material, variant)
	r.mesh.set_instance_shader_parameter("damage", 0.55)
	r.add_child(r.mesh)
	return r


## A broken lump: a box with a couple of knocked-off corners.
static func _chunk_mesh(size: Vector3, tint: Color, material: String, variant: int) -> ArrayMesh:
	var key := "%s|%s|%s|%d" % [size.snapped(Vector3.ONE * 0.05), tint.to_html(), material, variant]
	if _meshes.has(key):
		return _meshes[key]
	var pattern: MeshKit.Pattern = {
		"concrete": MeshKit.Pattern.CONCRETE, "brick": MeshKit.Pattern.BRICK, "wood": MeshKit.Pattern.GRAIN,
		"steel": MeshKit.Pattern.PLAIN, "plaster": MeshKit.Pattern.PLASTER,
	}.get(material, MeshKit.Pattern.PLAIN)
	var kit := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 77 + 5
	kit.box(size * Vector3(0.94, 0.94, 0.8), Vector3.ZERO, tint, pattern, 0.06,
			Basis(Vector3.UP, rng.randf_range(-0.12, 0.12)))
	kit.box(size * Vector3(0.7, 0.9, 0.95), Vector3.ZERO, tint.darkened(0.08), pattern, 0.07,
			Basis(Vector3(1, 1, 0).normalized(), rng.randf_range(-0.16, 0.16)))
	_meshes[key] = kit.commit()
	return _meshes[key]


## Shrinks away once there is too much debris on site.
func retire() -> void:
	building = null
	freeze = true
	collision_layer = 0
	collision_mask = 0
	var t := create_tween()
	t.tween_property(mesh, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)
