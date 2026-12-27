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
var lifts: Array[Elevator] = []
## The worker the player is looking through. Only previews depend on it.
var viewer: Worker
## Called as allow_tool.call(worker, tool_id) -> bool before equipment is used.
var allow_tool: Callable

var _duck_rest: float = 1.0
var _nerves: float = 0.0
var _ghost: MeshInstance3D
var _arc: MultiMeshInstance3D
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
	duck.position.y = 0.14 * building.graph.length_scale
	duck.scale = Vector3.ONE * building.graph.length_scale
	building.body_of(_duck_member.id).mesh.add_child(duck)
	_duck_rest = duck.global_position.y
	duck.squeaked.connect(func(d: float) -> void:
		sfx.play("squeak", duck.global_position, lerpf(-15.0, -5.0, d), 1.0, 0.3)
		duck_squeaked.emit(d))
	building.impact.connect(func(at: Vector3, energy: float, _m: String) -> void:
		if energy > 4.0:
			duck.notice(at, energy))
	building.exploded.connect(func(at: Vector3, _r: float) -> void: duck.notice(at, 400.0))
	building.reinforced.connect(func(at: Vector3) -> void:
		sfx.play("hit_steel", at, -6.0, 1.3)
		effects.chips(at, 8, Color("f5b82e")))
	ladders.append_array(site.ladders)
	for p: Dictionary in building.blueprint.pipes:
		ladders.append({"foot": p["foot"], "top": p["top"], "out": p["out"], "sections": p["sections"],
				"step": building.blueprint.height})
	for team in 2:
		for i in crew_size:
			var w := Worker.new()
			w.team = team
			w.index = i
			w.building = building
			w.ladders = ladders
			w.position = Site.team_spot(team, i)
			w.facing = Vector3.FORWARD
			w.use_tool = _use_tool
			add_child(w)
			workers.append(w)
			building.workers.append(w)
			_voice(w, sfx)
	for d: Dictionary in building.blueprint.lifts:
		var l := Elevator.new()
		l.setup(d, building, workers)
		add_child(l)
		if l.kind == "hoist":
			l.build_tower(self)
		lifts.append(l)
		l.chimed.connect(func(at: Vector3) -> void: sfx.play("ding", at, -8.0, 1.0 if l.kind == "elevator" else 0.7, 0.2))
		l.running.connect(func(at: Vector3) -> void: sfx.play("motor", at, -17.0, 1.0 if l.kind == "elevator" else 0.8, 0.2))
		l.fell.connect(func(at: Vector3) -> void: sfx.play("groan", at, 0.0, 1.3))
	_build_previews()


func _voice(w: Worker, sfx: Sfx) -> void:
	w.footstep.connect(func(at: Vector3) -> void: sfx.play("step", at, -15.0, 1.0, 0.08))
	w.swung.connect(func(at: Vector3) -> void: sfx.play("swing", at, -9.0))
	w.landed.connect(func(at: Vector3, speed: float) -> void:
		if speed > 3.0:
			sfx.play("thud", at, clampf(-20.0 + speed * 1.4, -16.0, -4.0), 1.2)
			if speed > 6.0:
				effects.puff(at, 5, 0.5, 0.4))
	w.threw.connect(func(at: Vector3, strength: float) -> void: sfx.play("swing", at, -4.0, lerpf(1.0, 0.75, strength)))
	w.grabbed.connect(func(b: LooseBody) -> void: sfx.play("knock", b.global_position, -12.0, 0.9))
	w.got_up.connect(func(at: Vector3) -> void: effects.puff(at, 4, 0.4, 0.3))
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
		"jack", "brace":
			used = _set_support(w, id)
		"strap":
			used = _strap(w)
	if used:
		w.visual.kick()
	return used


func _place_bomb(w: Worker) -> bool:
	var i := w.input
	var at := i.aim_point
	var normal := i.aim_normal
	var host := i.aim_body
	if not i.aim_valid or not is_instance_valid(host) or not w.in_reach(at, "bomb"):
		var q := PhysicsRayQueryParameters3D.create(w.chest(), w.chest() + w.facing * 2.2 + Vector3(0, -1.4, 0), Layers.SOLID)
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
	var radius := float(d["radius"])
	var at := w.global_position + w.facing * (radius + 0.5) + Vector3(0, radius + 0.2, 0)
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


# --- Holding the building up --------------------------------------------------------------------

## Where a jack or prop would stand: {"foot", "height", "floor", "ceiling", "base"}, or {"why": text}.
func support_spot(w: Worker, _kind: String) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var at := w.global_position + w.facing * 1.25
	var i := w.input
	if i.aim_valid and Vector2(i.aim_point.x - at.x, i.aim_point.z - at.z).length() < 1.9:
		at = Vector3(i.aim_point.x, at.y, i.aim_point.z)
	var stub := _hanging_column(at)
	if stub != null:
		at = Vector3(stub.rest.origin.x, at.y, stub.rest.origin.z)
	# Start above furniture, so a prop can be set up on a wardrobe or table.
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 2.6, 0), at - Vector3(0, 0.8, 0), Layers.SOLID)
	var floor_hit := space.intersect_ray(q)
	if floor_hit.is_empty() or floor_hit["normal"].y < 0.8:
		return {"why": "Nothing to stand it on."}
	var foot: Vector3 = floor_hit["position"]
	var under: Object = floor_hit["collider"]
	var base: PropBody = null
	if under is PropBody:
		base = under
		if base.max_hp <= 0.0 or base.freeze or base.linear_velocity.length() > 0.3 or is_instance_valid(base.carrier):
			return {"why": "It has to stand still first."}
		var below := PhysicsRayQueryParameters3D.create(foot, foot - Vector3(0, 5.0, 0), Layers.GROUND | Layers.MEMBER)
		var under_hit := space.intersect_ray(below)
		if under_hit.is_empty():
			return {"why": "Nothing to stand it on."}
		under = under_hit["collider"]
	var floor_id := StructuralJoint.GROUND
	if under is MemberBody:
		var m := (under as MemberBody).member
		floor_id = m.id if m.host_id < 0 else m.host_id
	elif not (under is StaticBody3D):
		return {"why": "That will not carry anything."}
	if stub != null and stub.id != floor_id:
		var gap := stub.rest.origin.y - stub.size.y * 0.5 - foot.y
		if gap > 1.0:
			return {"foot": foot, "height": gap, "floor": floor_id, "ceiling": stub.id, "base": base}
	var up := PhysicsRayQueryParameters3D.create(foot + Vector3(0, 0.05, 0), foot + Vector3(0, 7.5, 0), Layers.SOLID)
	if base != null:
		up.exclude = [base.get_rid()]
	var top := space.intersect_ray(up)
	if top.is_empty() or not top["collider"] is MemberBody:
		return {"why": "There is no ceiling here to hold up."}
	var above := (top["collider"] as MemberBody).member
	var height: float = top["position"].y - foot.y
	if above.host_id >= 0 or above.id == floor_id or above.vertical or above.kind == "stair" or height < 1.0:
		return {"why": "That will not hold still."}
	return {"foot": foot, "height": height, "floor": floor_id, "ceiling": above.id, "base": base}


## The column above `at` that has lost whatever stood under it, if there is one close by. Supports
## snap to it, because that is where they do the most good.
func _hanging_column(at: Vector3) -> StructuralMember:
	for m in building.graph.members:
		if m.kind != "column" or m.level == 0 or not m.is_intact():
			continue
		var bottom := m.rest.origin.y - m.size.y * 0.5
		if bottom < at.y + 1.0 or bottom > at.y + 7.5 or Vector2(m.rest.origin.x - at.x, m.rest.origin.z - at.z).length() > 1.7:
			continue
		var carried := false
		for jid in m.joint_ids:
			var j := building.graph.joints[jid]
			var id := j.other(m.id)
			if not j.broken and id >= 0 and building.graph.members[id].vertical and building.graph.members[id].rest.origin.y < bottom:
				carried = true
		if not carried:
			return m
	return null


func _set_support(w: Worker, kind: String) -> bool:
	var spot := support_spot(w, kind)
	if spot.has("why"):
		return false
	var body := building.add_support(kind, spot["floor"], spot["ceiling"], spot["foot"], spot["height"], spot["base"])
	# Whoever set it up steps back out of the way.
	var gap := w.global_position - (spot["foot"] as Vector3)
	gap.y = 0.0
	if gap.length() < 0.75:
		w.global_position += (gap.normalized() if gap.length() > 0.01 else -w.facing) * (0.78 - gap.length())
	effects.sfx.play("ratchet" if kind == "jack" else "hit_wood", body.global_position, -3.0)
	effects.puff((spot["foot"] as Vector3) + Vector3(0, spot["height"], 0), 5, 0.5, 0.35)
	return true


func _strap(w: Worker) -> bool:
	var i := w.input
	if not i.aim_valid or not i.aim_body is MemberBody or not w.in_reach(i.aim_point, "strap"):
		return false
	return building.reinforce_member((i.aim_body as MemberBody).member.id, Tuning.equipment("strap")["factor"])


## A worker presses the call button next to an elevator shaft.
func call_lift(w: Worker) -> bool:
	for l in lifts:
		if l.in_call_range(w.global_position):
			return l.go_to(l.stop_near(w.global_position.y))
	return false


func lift_near(w: Worker) -> Elevator:
	for l in lifts:
		if l.in_call_range(w.global_position):
			return l
	return null


# --- Previews -----------------------------------------------------------------------------------

func _build_previews() -> void:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(1.0, 0.8, 0.2, 0.45)
	var box := BoxMesh.new()
	box.material = glow
	_ghost = MeshInstance3D.new()
	_ghost.mesh = box
	_ghost.visible = false
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	var dot := SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 8
	dot.rings = 4
	dot.material = glow
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = dot
	many.instance_count = 16
	_arc = MultiMeshInstance3D.new()
	_arc.multimesh = many
	_arc.visible = false
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arc)


func _show_previews() -> void:
	_ghost.visible = false
	_arc.visible = false
	if not is_instance_valid(viewer) or not viewer.controlled or viewer.state != Worker.State.NORMAL:
		return
	if viewer.throw_charge() >= 0.0 and is_instance_valid(viewer.carried):
		var v := viewer.throw_velocity(viewer.throw_charge())
		var from := viewer.carried.global_position
		for i in 16:
			var t := i * 0.07
			_arc.multimesh.set_instance_transform(i, Transform3D(Basis(), from + v * t + Vector3(0, -4.9 * t * t, 0)))
		_arc.visible = true
	elif viewer.input.tool_id in ["jack", "brace"] and not viewer.is_carrying():
		var spot := support_spot(viewer, viewer.input.tool_id)
		if not spot.has("why"):
			var width: float = Tuning.equipment(viewer.input.tool_id)["width"]
			(_ghost.mesh as BoxMesh).size = Vector3(width, spot["height"], width)
			_ghost.global_position = (spot["foot"] as Vector3) + Vector3(0, float(spot["height"]) * 0.5, 0)
			_ghost.visible = true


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
	_collect_weights()
	var kit := MeshKit.new()
	kit.cylinder(3.0, 0.08, Vector3.ZERO, Color("e8382f"), 0, 32)
	kit.cylinder(2.3, 0.09, Vector3(0, 0.02, 0), Color("fbf1dc"), 0, 32)
	kit.cylinder(1.5, 0.1, Vector3(0, 0.04, 0), Color("e8382f"), 0, 32)
	var ring := MeshInstance3D.new()
	ring.mesh = kit.commit()
	ring.position = at
	add_child(ring)
	var t := create_tween().set_loops(maxi(1, int(seconds / 0.5)))
	t.tween_property(ring, "scale", Vector3(1.18, 1, 1.18), 0.25).set_trans(Tween.TRANS_SINE)
	t.tween_property(ring, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_SINE)
	t.finished.connect(ring.queue_free)


## Where Corporate Assistance lands: on whatever roof is left, away from the inspector. With no roof
## left, on the highest floor.
func drop_spot(turn: int) -> Vector3:
	var top := 0
	var spots: Array[Vector3] = []
	for m in building.graph.members:
		if m.kind != "slab" or not m.is_intact() or m.level < top:
			continue
		if Vector2(m.rest.origin.x, m.rest.origin.z).length() < 4.5:
			continue
		if m.level > top:
			top = m.level
			spots.clear()
		spots.append(m.rest.origin + Vector3(0, m.size.y * 0.5, 0))
	return Vector3.ZERO if spots.is_empty() else spots[(turn * 7 + 3) % spots.size()]


## The last weight is company property and goes back. Left on the wreck it would shield it from the next.
func _collect_weights() -> void:
	for b: LooseBody in building.loose.duplicate():
		if b.crushing:
			effects.puff(b.global_position, 12, 2.4, 1.5)
			building.remove_loose(b)


## Corporate Assistance: an enormous weight, dropped from above the roof. It grows every round.
func drop_weight(at: Vector3, growth := 1.0) -> PropBody:
	var p := PropBody.new()
	p.item = "weight"
	p.name = "corporate_weight"
	p.size = Vector3(3.4, 3.4, 3.4)
	p.mass = Tuning.rules()["assistance_mass"] * growth
	p.max_hp = 0.0
	p.label = "CORPORATE ASSISTANCE"
	p.material_id = "steel"
	var kit := MeshKit.new()
	var ink := Color("3a3540")
	kit.box(Vector3(1.7, 1.25, 1.7), Vector3(0, -0.22, 0), ink, 0, 0.14)
	kit.box(Vector3(1.72, 0.3, 1.72), Vector3(0, -0.5, 0), Color.WHITE, MeshKit.Pattern.HAZARD, 0.05)
	kit.cylinder(0.72, 0.42, Vector3(0, 0.55, 0), ink, 0, 20, Basis(), 0.4)
	kit.cylinder(0.2, 0.3, Vector3(0, 0.8, 0), Color("f5b82e"), 0, 14)
	p._build(kit.enlarge(2.0).commit())
	p.position = at
	p.collision_layer = Layers.WEIGHT | Layers.PICK
	p.collision_mask = Layers.ALL_BODIES & ~Layers.RUBBLE
	p.crushing = true
	p.max_contacts_reported = 16
	building.add_loose(p)
	var tag := Label3D.new()
	tag.text = "%d T" % roundi(p.mass / 1000.0)
	tag.font = UiTheme.display_font()
	tag.font_size = 96
	tag.pixel_size = 0.012
	tag.outline_size = 0
	tag.modulate = Color("fbf1dc")
	for side in 4:
		var l := tag.duplicate() as Label3D
		l.rotation.y = side * PI * 0.5
		l.position = Basis(Vector3.UP, side * PI * 0.5) * Vector3(0, 0.16, 1.73)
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
	for w in workers:
		if w.input.interact:
			call_lift(w)
	_show_previews()
	_nerves -= delta
	if _nerves <= 0.0:
		_nerves = 0.2
		_spread_fear()
	var strain := building.graph.max_strain()
	var want := smoothstep(0.8, 1.5, strain)
	if duck_is_loose() or building.has_major_motion():
		want = maxf(want, 0.75)
	duck.worry = lerpf(duck.worry, want, 1.0 - exp(-2.0 * delta))


## Workers notice what happens around them: strained components close by and things coming down.
func _spread_fear() -> void:
	var falling: Array[Vector3] = []
	for b in building.loose:
		if not b.sleeping and b.mass > 60.0 and not is_instance_valid(b.carrier) and b.linear_velocity.y < -2.5:
			falling.append(b.global_position)
	var shaky := building.graph.members.filter(func(m: StructuralMember) -> bool: return m.is_intact() and m.strain > 0.95)
	for w in workers:
		var here := w.body_position()
		var want := 0.0
		for m: StructuralMember in shaky:
			want = maxf(want, 0.75 * clampf(1.6 - m.rest.origin.distance_to(here) / 9.0, 0.0, 1.0))
		for p in falling:
			want = maxf(want, clampf(1.7 - p.distance_to(here) / 11.0, 0.0, 1.0))
		for b in bombs:
			if is_instance_valid(b) and b.armed:
				want = maxf(want, clampf(1.8 - b.global_position.distance_to(here) / 8.0, 0.0, 1.0))
		w.fear = lerpf(w.fear, want, 0.5 if want > w.fear else 0.12)
