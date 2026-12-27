class_name RubbleBody
extends LooseBody
## A chunk of a broken member. Heavy enough to matter, never worth points, never breaks further.

static var _meshes: Dictionary = {}

var mesh: MeshInstance3D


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


static func create(m: StructuralMember, size: Vector3, tint: Color) -> RubbleBody:
	var r := RubbleBody.new()
	r.max_hp = 0.0
	r.material_id = m.material
	r.label = "DEBRIS"
	r.mass = maxf(6.0, m.mass / maxf(0.01, m.size.x * m.size.y * m.size.z)
			* size.x * size.y * size.z * 0.8)
	r.collision_layer = Layers.RUBBLE
	r.collision_mask = Layers.GROUND | Layers.MEMBER | Layers.LOOSE | Layers.RUBBLE
	r.setup_physics(0.85, 0.02, 3 if r.mass > 60.0 else 0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = (size - Vector3.ONE * 0.06).max(Vector3.ONE * 0.05)
	cs.shape = box
	r.add_child(cs)
	r.mesh = MeshInstance3D.new()
	r.mesh.mesh = _chunk_mesh(size, tint, m.material, randi() % 3)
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
