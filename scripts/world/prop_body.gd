class_name PropBody
extends LooseBody
## Furniture and equipment players can grab, shove, throw and break.

var item: String = ""
var size := Vector3.ONE
var mesh: MeshInstance3D
var _damage_shown: float = 0.0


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
	p._build(FurnitureArt.mesh_for(id, design, float(f["scale"])))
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
	p.material_id = "steel"
	p.collision_layer = Layers.LOOSE | Layers.PICK
	p.collision_mask = Layers.ALL_BODIES
	p.setup_physics(0.55, 0.12, 6)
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


func _build(m: ArrayMesh) -> void:
	collision_layer = Layers.LOOSE | Layers.PICK
	collision_mask = Layers.ALL_BODIES
	setup_physics(0.6, 0.05, 5 if mass >= 25.0 else 2)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	add_child(cs)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -size.y * 0.12, 0)
	mesh = MeshInstance3D.new()
	mesh.mesh = m
	add_child(mesh)


func _process(_delta: float) -> void:
	if max_hp <= 0.0:
		set_process(false)
		return
	var d := 1.0 - hp / max_hp
	if absf(d - _damage_shown) > 0.05:
		_damage_shown = d
		mesh.set_instance_shader_parameter("damage", d * 0.7)
