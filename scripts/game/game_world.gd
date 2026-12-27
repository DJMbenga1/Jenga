class_name GameWorld
extends Node3D
## One loaded demolition site: building, furniture, duck, crews and explosives.
## Offers actions and questions; the rules live in MatchController.

signal duck_squeaked(distress: float)

var building: Building
var duck: Duck
var effects: Effects
var workers: Array[Worker] = []
var bombs: Array[StickyBomb] = []
var ladders: Array = []
var site: Site
## Called as allow_tool.call(worker, tool_id) -> bool before equipment is used.
var allow_tool: Callable

var _duck_rest: float = 1.0
var _duck_member: StructuralMember


func build(sfx: Sfx, crew_size: int) -> void:
	site = Site.new()
	add_child(site)
	effects = Effects.new()
	effects.sfx = sfx
	add_child(effects)
	building = Building.new()
	add_child(building)
	building.setup(BuildingBlueprint.load_building("apartment"))
	effects.watch(building)
	Furnisher.furnish(building)
	_duck_member = building.graph.find("ROOF/duck_platform")
	duck = Duck.new()
	duck.position.y = 0.14
	building.body_of(_duck_member.id).mesh.add_child(duck)
	_duck_rest = duck.global_position.y
	duck.squeaked.connect(func(d: float) -> void:
		sfx.play("squeak", duck.global_position, lerpf(-15.0, -5.0, d), 1.0, 0.3)
		duck_squeaked.emit(d))
	for team in 2:
		for i in crew_size:
			var w := Worker.new()
			w.team = team
			w.index = i
			w.building = building
			w.ladders = site.ladders
			w.position = Site.team_spot(team, i)
			w.facing = Vector3.FORWARD
			w.use_tool = _use_tool
			add_child(w)
			workers.append(w)
			building.workers.append(w)
			_voice(w, sfx)


func _voice(w: Worker, sfx: Sfx) -> void:
	w.footstep.connect(func(at: Vector3) -> void: sfx.play("step", at, -15.0, 1.0, 0.08))
	w.swung.connect(func(at: Vector3) -> void: sfx.play("swing", at, -9.0))
	w.landed.connect(func(at: Vector3, speed: float) -> void:
		if speed > 3.0:
			sfx.play("thud", at, clampf(-20.0 + speed * 1.4, -16.0, -4.0), 1.2)
			if speed > 6.0:
				effects.puff(at, 5, 0.5, 0.4))
	w.knocked_down.connect(func(at: Vector3) -> void: sfx.play("knock", at + Vector3.UP, -3.0, 0.8))
	w.hammer_hit.connect(func(body: Node3D, at: Vector3) -> void:
		var mat := "wood"
		if body is MemberBody:
			mat = (body as MemberBody).member.material
		elif body is LooseBody:
			mat = (body as LooseBody).material_id
		sfx.play({"concrete": "hit_concrete", "brick": "hit_concrete", "steel": "hit_steel",
				"plaster": "hit_plaster", "glass": "hit_plaster"}.get(mat, "hit_wood"), at, -2.0, 1.0, 0.0)
		effects.chips(at, 7, Color("e0d3bd"))
		effects.puff(at, 3, 0.25, 0.35, Color("e9dcc4"), 0.5)
		effects.shake.emit(0.16))


# --- Equipment ----------------------------------------------------------------------------------

func _use_tool(w: Worker, id: String) -> bool:
	if allow_tool.is_valid() and not allow_tool.call(w, id):
		return false
	var used := false
	match id:
		"bomb":
			used = _place_bomb(w)
		"ball":
			used = _throw_ball(w)
	if used:
		w.visual.kick()
	return used


func _place_bomb(w: Worker) -> bool:
	var i := w.input
	var at := i.aim_point
	var normal := i.aim_normal
	var host := i.aim_body
	if not i.aim_valid or not is_instance_valid(host) or not w.in_reach(at, "bomb"):
		var q := PhysicsRayQueryParameters3D.create(w.chest(), w.chest() + w.facing * 1.8 + Vector3(0, -1.2, 0), Layers.SOLID)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return false
		at = hit["position"]
		normal = hit["normal"]
		host = hit["collider"]
	var b := StickyBomb.new()
	add_child(b)
	b.stick(host, at, normal)
	b.beeped.connect(func(p: Vector3) -> void: effects.sfx.play("beep", p, -10.0))
	bombs.append(b)
	effects.sfx.play("place", at, -4.0)
	return true


func _throw_ball(w: Worker) -> bool:
	var d := Tuning.equipment("ball")
	var ball := PropBody.bowling_ball()
	var at := w.chest() + w.facing * 0.95
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = float(d["radius"]) * 0.9
	q.shape = s
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = Layers.GROUND | Layers.MEMBER
	if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		ball.free()
		return false
	ball.position = at
	building.add_loose(ball)
	ball.linear_velocity = w.facing * float(d["throw_speed"]) + Vector3.UP * 0.8
	ball.angular_velocity = Vector3(w.facing.z, 0, -w.facing.x) * 14.0
	effects.sfx.play("thud", at, -2.0, 0.7)
	return true


func live_bombs() -> int:
	bombs = bombs.filter(func(b: StickyBomb) -> bool: return is_instance_valid(b) and not b.is_queued_for_deletion())
	return bombs.size()


func arm_bombs() -> void:
	for b in bombs:
		if is_instance_valid(b):
			b.armed = true


func detonate_next() -> bool:
	if live_bombs() == 0:
		return false
	var b: StickyBomb = bombs.pop_front()
	var d := Tuning.equipment("bomb")
	var at := b.global_position + b.global_basis.y * 0.1
	b.queue_free()
	building.explode(at, d["radius"], d["damage"], d["push"])
	return true


func bomb_center() -> Vector3:
	var sum := Vector3.ZERO
	for b in bombs:
		sum += b.global_position
	return sum / maxf(1.0, bombs.size())


## Paints the landing zone of the coming Corporate Assistance.
func mark_drop(at: Vector3, seconds: float) -> void:
	var kit := MeshKit.new()
	kit.cylinder(1.5, 0.05, Vector3.ZERO, Color("e8382f"), 0, 32)
	kit.cylinder(1.15, 0.06, Vector3(0, 0.01, 0), Color("fbf1dc"), 0, 32)
	kit.cylinder(0.75, 0.07, Vector3(0, 0.02, 0), Color("e8382f"), 0, 32)
	var ring := MeshInstance3D.new()
	ring.mesh = kit.commit()
	ring.position = at
	add_child(ring)
	var t := create_tween().set_loops(maxi(1, int(seconds / 0.5)))
	t.tween_property(ring, "scale", Vector3(1.18, 1, 1.18), 0.25).set_trans(Tween.TRANS_SINE)
	t.tween_property(ring, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_SINE)
	t.finished.connect(ring.queue_free)


## Corporate Assistance: an enormous weight, dropped from above the roof.
func drop_weight(at: Vector3) -> PropBody:
	var p := PropBody.new()
	p.item = "weight"
	p.name = "corporate_weight"
	p.size = Vector3(1.7, 1.7, 1.7)
	p.mass = Tuning.rules()["assistance_mass"]
	p.max_hp = 0.0
	p.label = "CORPORATE ASSISTANCE"
	p.material_id = "steel"
	var kit := MeshKit.new()
	var ink := Color("3a3540")
	kit.box(Vector3(1.7, 1.25, 1.7), Vector3(0, -0.22, 0), ink, 0, 0.14)
	kit.box(Vector3(1.72, 0.3, 1.72), Vector3(0, -0.5, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.05)
	kit.cylinder(0.72, 0.42, Vector3(0, 0.55, 0), ink, 0, 20, Basis(), 0.4)
	kit.cylinder(0.2, 0.3, Vector3(0, 0.8, 0), Color("f5b82e"), 0, 14)
	p._build(kit.commit())
	p.position = at
	building.add_loose(p)
	var tag := Label3D.new()
	tag.text = "16 T"
	tag.font = UiTheme.display_font()
	tag.font_size = 96
	tag.pixel_size = 0.006
	tag.outline_size = 0
	tag.modulate = Color("fbf1dc")
	for side in 4:
		var l := tag.duplicate() as Label3D
		l.rotation.y = side * PI * 0.5
		l.position = Basis(Vector3.UP, side * PI * 0.5) * Vector3(0, 0.08, 0.86)
		p.mesh.add_child(l)
	tag.free()
	return p


# --- The duck -----------------------------------------------------------------------------------

func duck_height_ratio() -> float:
	return duck.global_position.y / _duck_rest


func standing_share() -> float:
	var total := 0
	for m in building.graph.members:
		if m.host_id < 0:
			total += 1
	return building.graph.intact_count(true) / float(total)


## The structure has let go of the duck platform and it is on the move.
func duck_is_loose() -> bool:
	return not _duck_member.is_intact()


## Where the platform under the duck currently is, standing or falling.
func _duck_member_body_position() -> Vector3:
	return (duck.get_parent() as Node3D).global_position


func floors_standing() -> int:
	var seen := {}
	for m in building.graph.members:
		if m.is_intact() and m.kind == "slab":
			seen[m.level] = int(seen.get(m.level, 0)) + 1
	var n := 0
	for k in seen:
		if seen[k] >= 8:
			n += 1
	return n


func _physics_process(delta: float) -> void:
	if duck == null:
		return
	var strain := building.graph.max_strain()
	var want := smoothstep(0.8, 1.5, strain)
	if duck_is_loose() or building.has_major_motion():
		want = maxf(want, 0.75)
	duck.worry = lerpf(duck.worry, want, 1.0 - exp(-2.0 * delta))
