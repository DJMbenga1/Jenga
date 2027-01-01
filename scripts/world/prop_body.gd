class_name PropBody
extends LooseBody
## Furniture and equipment players can grab, shove, throw and break.

var item: String = ""
var size := Vector3.ONE
var mesh: MeshInstance3D
## Its entry in data/furniture.json: what falls out of it, and how it takes a blast.
var traits: Dictionary = {}
var _damage_shown: float = 0.0
static var _colors: Dictionary = {}


## Impact energy per hit point compared to design size: bigger furniture falls harder.
static func toughness() -> float:
	var f := Tuning.file("furniture")
	return float(f["scale"]) * float(f["mass_scale"])


static func create(id: String) -> PropBody:
	var f := Tuning.file("furniture")
	var d: Dictionary = f["items"][id]
	var design := Vector3(d["size"][0], d["size"][1], d["size"][2])
	var p := PropBody.new()
	p.item = id
	p.name = id
	p.size = design * float(f["scale"])
	p.mass = float(d["mass"]) * float(f["mass_scale"])
	p.max_hp = d["hp"]
	p.hp = p.max_hp
	p.value = int(d["value"])
	p.label = d["label"]
	p.material_id = d["material"]
	p.traits = d
	p.recipe = ["item", id]
	p._build(FurnitureArt.mesh_for(id, design, float(f["scale"])), d.get("shape", ""), float(d.get("bounce", -1.0)))
	return p


static func bowling_ball() -> PropBody:
	var d := Tuning.equipment("ball")
	var p := PropBody.new()
	p.item = "ball"
	p.name = "bowling_ball"
	p.size = Vector3.ONE * float(d["radius"]) * 2.0
	p.mass = d["mass"]
	p.max_hp = 0.0
	p.label = d["label"]
	p.set_material("steel", 6, 0.12)
	p.collision_layer = Layers.LOOSE | Layers.PICK
	p.collision_mask = Layers.ALL_BODIES
	p.angular_damp = 0.12
	p.linear_damp = 0.02
	p.continuous_cd = true
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = d["radius"]
	cs.shape = sphere
	p.add_child(cs)
	p.mesh = MeshInstance3D.new()
	p.mesh.mesh = FurnitureArt.ball_mesh(d["radius"])
	p.add_child(p.mesh)
	return p


static func barrel_mesh(size: Vector3) -> ArrayMesh:
	var k := MeshKit.new()
	var r := size.x * 0.5
	k.cylinder(r * 0.94, size.y, Vector3.ZERO, Color("d8351f"), MeshKit.Pattern.PLAIN, 20)
	for y in [-0.34, 0.0, 0.34]:
		k.cylinder(r, size.y * 0.06, Vector3(0, y * size.y, 0), Color("f5b82e"), MeshKit.Pattern.PLAIN, 20)
	k.cylinder(r * 0.98, size.y * 0.2, Vector3(0, size.y * 0.17, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 20)
	k.cylinder(r * 0.2, size.y * 0.08, Vector3(r * 0.4, size.y * 0.52, 0), Color("2a2530"), MeshKit.Pattern.PLAIN, 10)
	return k.commit()


## Carry it, throw it, shoot it, or leave it where something heavy is going to land.
static func barrel() -> PropBody:
	var d := Tuning.equipment("barrel")
	var p := PropBody.new()
	p.item = "barrel"
	p.name = "barrel"
	p.size = Vector3(0.9, 1.15, 0.9)
	p.mass = d["mass"]
	p.max_hp = d["hp"]
	p.hp = p.max_hp
	p.label = d["label"]
	p.material_id = "steel"
	p.blast = d
	p._build(barrel_mesh(p.size), "cylinder")
	return p


func _build(m: ArrayMesh, form := "", bounce := -1.0) -> void:
	collision_layer = Layers.LOOSE | Layers.PICK
	collision_mask = Layers.ALL_BODIES
	set_material(material_id, 5 if mass >= 25.0 else 2, bounce)
	var cs := CollisionShape3D.new()
	if form == "":
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
	else:
		# Round things roll, and nobody has told them where to stop.
		var round_one := CylinderShape3D.new()
		if form == "axle":
			round_one.radius = size.y * 0.5
			round_one.height = size.x
			cs.rotation.z = PI * 0.5
		else:
			round_one.radius = minf(size.x, size.z) * 0.5
			round_one.height = size.y
		cs.shape = round_one
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -size.y * 0.12, 0)
	mesh = MeshInstance3D.new()
	mesh.mesh = m
	add_child(mesh)


## The colour most of it is painted in, read off its mesh once.
func color() -> Color:
	if not _colors.has(item):
		var paint: Variant = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] if mesh.mesh.get_surface_count() > 0 else null
		var c := Color(Tuning.material(material_id)["tint"])
		if paint is PackedColorArray and not (paint as PackedColorArray).is_empty():
			var seen := {}
			for i in range(0, (paint as PackedColorArray).size(), 7):
				var p: Color = paint[i]
				p.a = 1.0
				seen[p] = int(seen.get(p, 0)) + 1
			var most := 0
			for p: Color in seen:
				if seen[p] > most:
					most = seen[p]
					c = p
		_colors[item] = c
	return _colors[item]


func _process(_delta: float) -> void:
	if max_hp <= 0.0:
		set_process(false)
		return
	var d := 1.0 - hp / max_hp
	if absf(d - _damage_shown) > 0.05:
		_damage_shown = d
		mesh.set_instance_shader_parameter("damage", d * 0.7)
