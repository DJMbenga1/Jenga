class_name FoamBlob
extends Node3D
## A glob of construction foam in flight. Whatever it hits, it swells: into a pillar where there is a floor below
## and a ceiling above, and into a block anywhere else. Neither asks who is standing there.

var world: GameWorld
var velocity := Vector3.ZERO

var _d: Dictionary = Tuning.equipment("foam")
var _age: float = 0.0
var _mesh: MeshInstance3D


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	_mesh.mesh = MeshKit.new().ball(Vector3(0.3, 0.26, 0.34), Vector3.ZERO, Color("ffdf8f"), 14).commit()
	add_child(_mesh)
	world.building.incoming += 1


func _exit_tree() -> void:
	if is_instance_valid(world) and is_instance_valid(world.building):
		world.building.incoming -= 1


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_age += delta
	velocity.y -= float(_d["gravity"]) * delta
	var wobble := sin(_age * 26.0) * 0.25
	_mesh.scale = Vector3(1.0 + wobble, 1.0 - wobble, 1.0 + wobble) * (1.0 + _age * 0.5)
	var to := global_position + velocity * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, to, Layers.SOLID))
	if not hit.is_empty():
		_swell(hit["position"], hit["normal"])
		queue_free()
		return
	global_position = to
	if to.y < -10.0 or _age > 8.0:
		queue_free()


func _swell(at: Vector3, normal: Vector3) -> void:
	var b := world.building
	var width := float(_d["width"])
	var p := at + Vector3(normal.x, 0, normal.z) * (width * 0.5 + 0.1)
	var down := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.15 if normal.y > -0.5 else -0.15, 0), p - Vector3(0, 9.0, 0), Layers.SOLID)
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	var spot := {"why": ""}
	if not ground.is_empty():
		spot = world.spot_between(Vector3(p.x, ground["position"].y, p.z), 9.0)
	if not spot.has("why"):
		var body := b.add_support("foam", spot["floor"], spot["ceiling"], spot["foot"], spot["height"], spot["base"])
		_grow(body.mesh, float(spot["height"]) * 0.5)
		_make_room((spot["foot"] as Vector3), float(spot["height"]), Vector3.INF)
		world.effects.puff(spot["foot"], 8, width, 0.8, Color("fff0c4"))
	else:
		_block(at + normal * 0.2)
	world.effects.sfx.play("boing", at, -2.0, 0.6)
	world.effects.sfx.play("hiss", at, -8.0, 1.2, 0.1)


## Nothing overhead to hold up: a springy block. Good to stand on, better to be thrown by.
func _block(at: Vector3) -> void:
	var p := PropBody.new()
	p.item = "foam"
	p.name = "foam"
	p.label = "FOAM BLOCK"
	p.size = Vector3(_d["block"][0], _d["block"][1], _d["block"][2])
	p.mass = _d["mass"]
	p.max_hp = _d["hp"]
	p.hp = p.max_hp
	p.material_id = "foam"
	var k := MeshKit.new()
	k.box(p.size, Vector3.ZERO, Color("ffdf8f"), 0, 0.3)
	for i in 5:
		var a := i * TAU / 5.0
		k.ball(Vector3(0.42, 0.36, 0.42), Vector3(cos(a) * 0.55, p.size.y * (0.12 if i % 2 else -0.1), sin(a) * 0.55), Color("fff0c4").darkened(0.05 * (i % 3)), 12)
	p._build(k.commit())
	p.position = at + Vector3(0, p.size.y * 0.5, 0)
	_make_room(at, p.size.y, p.position)
	world.building.add_loose(p)
	_grow(p.mesh, p.size.y * 0.5)


## Swells up from its foot, a little too far, and back.
func _grow(mesh: MeshInstance3D, half: float) -> void:
	mesh.scale = Vector3(0.25, 0.05, 0.25)
	mesh.position.y = -half
	var t := mesh.create_tween().set_parallel()
	t.tween_property(mesh, "scale", Vector3.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(mesh, "position:y", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Whoever stands on the spot goes up if there is an up, and sideways if there is not.
func _make_room(foot: Vector3, height: float, block: Vector3) -> void:
	for w in world.everybody:
		var to := w.body_position() - foot
		if Vector2(to.x, to.z).length() > 1.35 or to.y < -1.2 or to.y > height + 0.6:
			continue
		if block != Vector3.INF and w.state == Worker.State.NORMAL:
			w.global_position.y = maxf(w.global_position.y, foot.y + height + 0.1)
			w.velocity.y = float(_d["lift"])
		else:
			to.y = 0.0
			w.knock((to.normalized() if to.length() > 0.05 else w.facing) * 5.5 + Vector3.UP * 3.5, 0.9)
	for b in world.building.loose:
		var to := b.global_position - foot
		if to.length() < 2.0 and b.mass < 1500.0 and not is_instance_valid(b.carrier):
			b.sleeping = false
			b.alert()
			b.linear_velocity += Vector3(to.x, 0.6, to.z).normalized() * 5.0 * minf(1.0, 220.0 / b.mass)
