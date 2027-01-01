class_name GameWorld
extends Node3D
## One loaded demolition site: building, furniture, duck, crews and explosives.
## Offers actions and questions; the rules live in MatchController.

signal duck_squeaked(distress: float)

var building: Building
var duck: Duck
var effects: Effects
var workers: Array[Worker] = []
## The two crews and whoever else is about.
var everybody: Array[Worker] = []
var bombs: Array[StickyBomb] = []
var ladders: Array = []
var site: Site
var lifts: Array[Elevator] = []
var crane: WreckingCrane
var vehicles: Array[Vehicle] = []
var laser: LaserStation
var skips: Array[DebrisSkip] = []
var routes: TeamRoutes
var toolbox: Toolbox
var rack: ToolRack
var slicks: Slicks
var plumbing: Plumbing
var protests: Protests
## What a building in a bag would put back, for the viewer: see section_spot(). Looked up a few times a second.
var section: Dictionary = {"why": ""}
## Where the ladder, line or beams in hand would go, or {"why"}. For the viewer.
var route: Dictionary = {"why": ""}
var _route_for: String = ""
var signs: WaySigns
var arsenal := Arsenal.new()
var pops := ScorePops.new()
## The worker the player is looking through. Only previews depend on it.
var viewer: Worker
## Somebody else simulates this world and WorldMirror shows it here. Only what the viewer is offered is worked out here.
var puppet: bool = false
## Called as allow_tool.call(worker, tool_id) -> bool before equipment is used.
var allow_tool: Callable

## Where the excavator can empty its bucket.
const SKIPS := [Vector3(-20.3, 0, 12.6), Vector3(16.4, 0, 9.4)]

var _duck_rest: float = 1.0
var _nerves: float = 0.0
var _section_wait: int = 0
var _leaks: Dictionary = {}
var _flames: float = 0.0
var _ghost: MeshInstance3D
var _arc: MultiMeshInstance3D
var _duck_member: StructuralMember


## `crew_seed` decides who turns up: the same seed gives the same bodies everywhere.
func build(sfx: Sfx, crew_size: int, crew_seed := 0) -> void:
	site = Site.new()
	add_child(site)
	effects = Effects.new()
	effects.sfx = sfx
	add_child(effects)
	building = Building.new()
	add_child(building)
	building.setup(BuildingBlueprint.load_building("apartment"))
	effects.watch(building)
	add_child(pops)
	building.component_lost.connect(func(_l: String, value: int, _s: bool, at: Vector3, _k: String) -> void: pops.add(at, value))
	Furnisher.furnish(building)
	_duck_member = building.graph.find("ROOF/duck_platform")
	duck = Duck.new()
	duck.position.y = 0.14 * building.graph.length_scale
	duck.scale = Vector3.ONE * building.graph.length_scale
	building.body_of(_duck_member.id).mesh.add_child(duck)
	_duck_rest = duck.global_position.y
	# (Every computer has an inspector with a will of its own.)
	duck.squeaked.connect(effects.within(func(d: float) -> void:
		sfx.play("squeak", duck.global_position, lerpf(-15.0, -5.0, d), 1.0, 0.3)
		duck_squeaked.emit(d)))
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
	add_child(arsenal)
	arsenal.setup(self)
	toolbox = Toolbox.new()
	add_child(toolbox)
	rack = ToolRack.new()
	add_child(rack)
	slicks = Slicks.new()
	add_child(slicks)
	slicks.setup(self)
	plumbing = Plumbing.new()
	plumbing.setup(self)
	add_child(plumbing)
	routes = TeamRoutes.new()
	routes.setup(self)
	add_child(routes)
	for at in SKIPS:
		var skip := DebrisSkip.new()
		skip.position = at
		add_child(skip)
		skips.append(skip)
	laser = LaserStation.new()
	laser.setup(building)
	add_child(laser)
	laser.charging.connect(func(at: Vector3) -> void:
		sfx.play("hiss", at, 2.0, 0.55, 0.1)
		sfx.play("alarm", at, -8.0, 1.7, 0.1))
	laser.fired.connect(_on_laser)
	var looks := WorkerLook.roster(crew_seed, crew_size * 2)
	for team in 2:
		for i in crew_size:
			var w := Worker.new()
			w.look = looks[team * crew_size + i]
			w.team = team
			w.index = i
			w.building = building
			w.ladders = ladders
			w.routes = routes
			w.position = Site.team_spot(team, i)
			w.facing = Vector3.FORWARD
			w.use_tool = _use_tool
			add_child(w)
			workers.append(w)
			everybody.append(w)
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
	crane = WreckingCrane.new()
	crane.setup(building)
	add_child(crane)
	crane.running.connect(func(at: Vector3) -> void: sfx.play("motor", at, -9.0, 0.6, 0.2))
	crane.rushed.connect(func(at: Vector3, speed: float) -> void: sfx.play("swing", at, clampf(speed * 0.8 - 14.0, -8.0, 2.0), 0.42, 0.5))
	crane.smashed.connect(func(at: Vector3, speed: float, _left: float) -> void:
		var hard := clampf(speed / 18.0, 0.2, 1.0)
		sfx.play("thud", at, lerpf(-4.0, 4.0, hard), 0.45, 0.06)
		sfx.play("collapse", at, lerpf(-14.0, -3.0, hard), 1.5, 0.5)
		effects.puff(at, int(14 * hard) + 4, 2.4, 1.6)
		effects.shake.emit(0.25 + 0.45 * hard))
	for spot in [["forklift", Vector3(-5.6, 0, 14.4)], ["digger", Vector3(-9.6, 0, 14.4)], ["excavator", Vector3(-13.6, 0, 14.4)]]:
		var v := Vehicle.make(spot[0])
		v.park(spot[1], PI)
		building.add_loose(v)
		vehicles.append(v)
		v.slippery = slicks.covers.bind(0.4)
		v.running.connect(func(at: Vector3) -> void: sfx.play("motor", at, -11.0, 0.85 + absf(v.speed()) * 0.06, 0.2))
		v.reversing.connect(func(at: Vector3) -> void: sfx.play("beep", at, -9.0, 1.2, 0.4))
		v.drilling.connect(func(at: Vector3) -> void:
			sfx.play("saw", at, -8.0, 0.55, 0.12)
			effects.chips(at, 3, Color("e0d3bd"))
			effects.shake.emit(0.05))
		v.crashed.connect(func(at: Vector3, _s: float) -> void: sfx.play("hit_steel", at, 0.0, 0.6))
		if v is Excavator:
			var dig := v as Excavator
			dig.skips = skips
			dig.scooped.connect(func(at: Vector3, kg: float) -> void:
				sfx.play("debris" if kg > 60.0 else "hit_concrete", at, clampf(-16.0 + kg * 0.006, -14.0, -2.0), 1.1, 0.08)
				effects.puff(at, 4, 0.7, 0.6))
			dig.bit.connect(func(at: Vector3) -> void:
				sfx.play("hit_steel", at, -5.0, 0.7, 0.12)
				effects.chips(at, 5, Color("e0d3bd")))
			dig.tipped.connect(func(at: Vector3) -> void:
				sfx.play("debris", at, -3.0, 0.8, 0.12)
				effects.chips(at, 7, Color("b9ada0"))
				effects.puff(at, 3, 1.0, 0.9))
	building.loose_blast.connect(func(at: Vector3) -> void: sfx.play("beep", at, -2.0, 1.6))
	protests = Protests.new()
	protests.setup(self, crew_seed)
	add_child(protests)
	for p in protests.people:
		p.building = building
		everybody.append(p)
		building.workers.append(p)
		_voice(p, sfx)
	signs = WaySigns.new()
	signs.setup(self)
	add_child(signs)
	_build_previews()


func _voice(w: Worker, sfx: Sfx) -> void:
	w.footstep.connect(func(at: Vector3) -> void: sfx.play("step", at, -15.0, 1.0, 0.08))
	w.landed.connect(func(at: Vector3, speed: float) -> void:
		if speed > 3.0:
			sfx.play("thud", at, clampf(-20.0 + speed * 1.4, -16.0, -4.0), 1.2)
			if speed > 6.0:
				effects.puff(at, 5, 0.5, 0.4))
	w.threw.connect(func(at: Vector3, strength: float) -> void: sfx.play("swing", at, -4.0, lerpf(1.0, 0.75, strength)))
	w.grabbed.connect(func(b: LooseBody) -> void: sfx.play("knock", b.global_position, -12.0, 0.9))
	w.seized.connect(func(at: Vector3) -> void: sfx.play("squeak", at, -6.0, 0.55, 0.2))
	w.slipped.connect(func(at: Vector3) -> void: sfx.play("boing", at, -6.0, 1.6))
	w.got_up.connect(func(at: Vector3) -> void: effects.puff(at, 4, 0.4, 0.3))
	w.knocked_down.connect(func(at: Vector3) -> void: sfx.play("knock", at + Vector3.UP, -3.0, 0.8))
	w.engine_started.connect(func(_id: String) -> void: sfx.play("engine", w.global_position, -5.0, 1.0))
	w.engine_coughed.connect(func(at: Vector3) -> void: sfx.play("click", at, 0.0, 0.6))
	w.engine_stopped.connect(func(at: Vector3) -> void: sfx.play("engine", at, -10.0, 0.6))
	w.lost_tool.connect(func(id: String, at: Vector3, dir: Vector3) -> void: arsenal.run_off(id, w.team, at, dir))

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
		"jack", "brace", "tower":
			used = _set_support(w, id)
		"drill", "saw", "thumper", "mender":
			# The first pull of the cord only starts it.
			return arsenal.run(w, id) if w.engine == id else true
		"crane", "forklift", "digger", "excavator", "laser":
			return true  # Engine time: the machine does the rest.
		"turbo", "spill":
			return _machine_tool(w, id)
		"foam":
			used = _fire_foam(w)
		"gas", "big":
			used = arsenal.place_live(w, id)
		"cushion":
			used = arsenal.place_cushion(w)
		"winch":
			used = arsenal.fire_winch(w)
		"barrel":
			used = _place_barrel(w)
		"rocket":
			used = _fire_rocket(w)
		"rebuild":
			used = _rebuild(w)
		"strap":
			used = _strap(w)
		"javelin":
			used = _fire_javelin(w)
		"bouncer":
			used = _throw_bouncer(w)
		"ladder":
			used = routes.place_ladder(w)
		"harness":
			used = routes.place_line(w)
		"girder":
			used = SteelBeams.set_up(self, w)
	if used:
		w.visual.kick()
		arsenal.recoil(w, id)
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


func _place_barrel(w: Worker) -> bool:
	var p := PropBody.barrel()
	var at: Vector3 = arsenal.spot_near(w, p.size)
	if at == Vector3.INF:
		p.free()
		return false
	p.position = at
	building.add_loose(p)
	effects.sfx.play("hit_steel", at, -10.0, 0.8)
	return true


func _fire_rocket(w: Worker) -> bool:
	var d := Tuning.equipment("rocket")
	var from := w.chest() + w.facing * 0.7 + Vector3(0, 0.2, 0)
	var dir := (w.input.aim_point - from).normalized() if w.input.aim_valid else w.facing
	shoot(Projectile.rocket_mesh(), from, dir * float(d["speed"]), d).wobble = float(d["wobble"])
	effects.puff(w.chest() - w.facing * 0.9, 8, 0.6, 0.7)
	effects.sfx.play("swing", from, 2.0, 0.6)
	return true


## Why the javelin will not go off, or "".
func javelin_trouble(w: Worker) -> String:
	if building.blueprint.footprint.has_point(Vector2(w.global_position.x, w.global_position.z)) and w.global_position.y < building.blueprint.roof_height() - 0.6:
		return "It climbs first. Take it outside."
	if not w.input.aim_valid or not w.input.aim_body is MemberBody:
		return "Point at a spot on the outside of the building."
	return ""


func _fire_javelin(w: Worker) -> bool:
	if javelin_trouble(w) != "":
		return false
	var from := w.chest() + w.facing * 0.5 + Vector3(0, 0.9, 0)
	var m := GuidedMissile.new()
	m.building = building
	m.effects = effects
	m.send(w, from, w.input.aim_point, w.input.aim_normal)
	add_child(m)
	effects.puff(w.chest() - w.facing * 0.7, 14, 0.9, 1.0)
	effects.sfx.play("swing", from, 4.0, 0.45)
	effects.sfx.play("hiss", from, 0.0, 0.7, 0.1)
	return true


func _throw_bouncer(w: Worker) -> bool:
	var d := Tuning.equipment("bouncer")
	var r := float(d["radius"])
	var at := w.global_position + w.facing * (r + 0.7) + Vector3(0, r + 0.25, 0)
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r * 0.9
	q.shape = s
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = Layers.GROUND | Layers.MEMBER
	if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		return false
	var b := BouncyBall.make()
	b.position = at
	building.add_loose(b)
	var to := (w.input.aim_point - at).normalized() if w.input.aim_valid and at.distance_to(w.input.aim_point) > 1.0 else w.facing
	b.linear_velocity = to * float(d["throw_speed"]) + Vector3.UP * 2.0
	b.bounced.connect(func(p: Vector3) -> void:
		effects.sfx.play("boing", p, 1.0, randf_range(0.55, 0.75), 0.05)
		effects.sfx.play("thud", p, -2.0, 0.6, 0.05)
		effects.puff(p, 6, 1.0, 0.7)
		effects.shake.emit(0.12))
	b.burst.connect(func(p: Vector3) -> void:
		effects.sfx.play("hiss", p, 0.0, 1.4)
		effects.chips(p, 18, Color("ff5fa2"), 7.0)
		effects.puff(p, 10, 1.4, 0.9, Color("ffd0e4")))
	effects.sfx.play("boing", at, 0.0, 0.6)
	return true


func _on_laser(from: Vector3, _to: Vector3, hits: Array) -> void:
	effects.sfx.play("saw", from, 6.0, 2.3, 0.05)
	effects.sfx.play("explosion", from, -4.0, 2.0, 0.05)
	effects.shake.emit(0.6)
	for at: Vector3 in hits:
		effects.sparks(at, 14, 9.0)
		effects.puff(at, 5, 0.6, 0.7)
	if not hits.is_empty():
		effects.sfx.play("hit_steel", hits[0], 2.0, 0.5)


## Sends something that explodes on contact on its way.
func shoot(mesh: Mesh, from: Vector3, velocity: Vector3, blast: Dictionary, spin := Vector3.ZERO, smoke := 0.7) -> Projectile:
	var p := Projectile.new()
	p.building = building
	p.effects = effects
	p.blast = blast
	p.spin = spin
	p.smoke = smoke
	p.launch(mesh, from, velocity)
	add_child(p)
	return p


# --- Holding the building up --------------------------------------------------------------------

## Where a jack or prop would stand: {"foot", "height", "floor", "ceiling", "base"}, or {"why": text}.
func support_spot(w: Worker, _kind: String) -> Dictionary:
	var at := w.global_position + w.facing * 1.25
	var i := w.input
	if i.aim_valid and Vector2(i.aim_point.x - at.x, i.aim_point.z - at.z).length() < 1.9:
		at = Vector3(i.aim_point.x, at.y, i.aim_point.z)
	return spot_between(at)


## The same for a given place. `at` is on the floor.
func spot_between(at: Vector3, tall := 7.5) -> Dictionary:
	var space := get_world_3d().direct_space_state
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
		if base.max_hp <= 0.0 or base.is_fixed() or base.linear_velocity.length() > 0.3 or is_instance_valid(base.carrier):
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
	var up := PhysicsRayQueryParameters3D.create(foot + Vector3(0, 0.05, 0), foot + Vector3(0, tall, 0), Layers.SOLID)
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
	var room := float(Tuning.equipment(kind)["width"]) * 0.65 + 0.46
	if gap.length() < room:
		w.global_position += (gap.normalized() if gap.length() > 0.01 else -w.facing) * (room + 0.03 - gap.length())
	effects.sfx.play("hit_wood" if kind == "brace" else "ratchet", body.global_position, -3.0)
	effects.puff((spot["foot"] as Vector3) + Vector3(0, spot["height"], 0), 5, 0.5, 0.35)
	return true


func _strap(w: Worker) -> bool:
	var i := w.input
	if not i.aim_valid or not i.aim_body is MemberBody or not w.in_reach(i.aim_point, "strap"):
		return false
	return building.reinforce_member((i.aim_body as MemberBody).member.id, Tuning.equipment("strap")["factor"])


## The section a building in a bag would put back: everything lost or cracked around the lost component pointed
## at, or the closest one. {"center": Vector3, "lost": [ids], "hurt": [ids]}, or {"why": text}.
func section_spot(w: Worker) -> Dictionary:
	var g := building.graph
	var d := Tuning.equipment("rebuild")
	var reach := float(d["reach"])
	var from := w.chest()
	var towards := w.input.aim_point if w.input.aim_valid and w.in_reach(w.input.aim_point, "rebuild") else from + w.facing
	var best := INF
	var seed_: StructuralMember
	var why := "Nothing is missing here."
	for m in g.members:
		if m.replaced_by >= 0 or not m.kind in Building.REBUILDABLE or m.rest.origin.distance_squared_to(from) > 144.0:
			continue
		if m.is_intact() and m.damage_ratio() < 0.2:
			continue
		var inverse := m.rest.affine_inverse()
		var half := m.size * 0.5
		var local := inverse * from
		if local.distance_to(local.clamp(-half, half)) > reach:
			continue
		if not m.is_intact() and not g.can_rebuild(m.id):
			why = "There is nothing left to fasten it to."
			continue
		local = inverse * towards
		var score := local.distance_to(local.clamp(-half, half)) + (0.0 if m.kind in ["column", "bearing"] else 0.5) + (4.0 if m.is_intact() else 0.0)
		if score < best:
			best = score
			seed_ = m
	if seed_ == null:
		return {"why": why}
	var center := seed_.rest.origin
	var out := {"center": center, "lost": [], "hurt": []}
	for m in g.members:
		if m.replaced_by >= 0 or m.temporary or absf(m.rest.origin.y - center.y) > float(d["height"]):
			continue
		var half := m.size * 0.5
		var local := m.rest.affine_inverse() * center
		var gap := m.rest.basis * (local - local.clamp(-half, half))
		if Vector2(gap.x, gap.z).length() > float(d["radius"]):
			continue
		if m.is_intact():
			out["hurt"].append(m.id)
		elif m.kind in Building.REBUILDABLE:
			out["lost"].append(m.id)
	return out


func _rebuild(w: Worker) -> bool:
	var spot := section_spot(w)
	if spot.has("why"):
		return false
	var u := Unfolding.new()
	u.world = self
	u.section = spot
	add_child(u)
	return true


func _fire_foam(w: Worker) -> bool:
	var d := Tuning.equipment("foam")
	var from := w.chest() + w.facing * 0.6 + Vector3(0, 0.25, 0)
	var f := FoamBlob.new()
	f.world = self
	f.position = from
	f.velocity = lob(from, w.input.aim_point if w.input.aim_valid else from + w.facing * 5.0, float(d["throw_speed"]), float(d["gravity"]))
	add_child(f)
	effects.sfx.play("swing", from, -2.0, 0.7)
	effects.puff(from, 4, 0.3, 0.4, Color("fff0c4"))
	return true


## The flat one of the two arcs that lead from `from` to `to`, or as far as it goes.
static func lob(from: Vector3, to: Vector3, speed: float, gravity: float) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var far := maxf(flat.length(), 0.05)
	var under := pow(speed, 4) - gravity * (gravity * far * far + 2.0 * (to.y - from.y) * speed * speed)
	var angle := atan((speed * speed - sqrt(under)) / (gravity * far)) if under > 0.0 else PI * 0.25
	return flat / far * speed * cos(angle) + Vector3.UP * speed * sin(angle)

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
	elif viewer.input.tool_id == "rebuild" and not viewer.is_carrying():
		_section_wait -= 1
		if _section_wait <= 0:
			_section_wait = 12
			section = section_spot(viewer)
		if not section.has("why"):
			var box := AABB(section["center"], Vector3.ZERO)
			for id: int in section["lost"]:
				var m := building.graph.members[id]
				box = box.merge(m.rest * AABB(-m.size * 0.5, m.size))
			(_ghost.mesh as BoxMesh).size = box.size + Vector3.ONE * 0.1
			_ghost.global_transform = Transform3D(Basis(), box.get_center())
			_ghost.visible = true
	elif viewer.input.tool_id == "foam" and viewer.input.aim_valid and not viewer.is_carrying():
		var d := Tuning.equipment("foam")
		var from := viewer.chest() + viewer.facing * 0.6 + Vector3(0, 0.25, 0)
		var v := lob(from, viewer.input.aim_point, float(d["throw_speed"]), float(d["gravity"]))
		var flat := Vector2(v.x, v.z).length()
		var long := Vector2(viewer.input.aim_point.x - from.x, viewer.input.aim_point.z - from.z).length() / maxf(flat, 0.1)
		for i in 16:
			var t := i / 15.0 * long
			_arc.multimesh.set_instance_transform(i, Transform3D(Basis(), from + v * t + Vector3(0, -0.5 * float(d["gravity"]) * t * t, 0)))
		_arc.visible = true
	elif viewer.input.tool_id in ["jack", "brace", "tower"] and not viewer.is_carrying():
		var spot := support_spot(viewer, viewer.input.tool_id)
		if not spot.has("why"):
			var width: float = Tuning.equipment(viewer.input.tool_id)["width"]
			(_ghost.mesh as BoxMesh).size = Vector3(width, spot["height"], width)
			_ghost.global_transform = Transform3D(Basis(), (spot["foot"] as Vector3) + Vector3(0, float(spot["height"]) * 0.5, 0))
			_ghost.visible = true


	elif viewer.input.tool_id in ["ladder", "harness", "girder"] and not viewer.is_carrying() and viewer.input.aim_valid:
		_section_wait -= 1
		if _section_wait <= 0 or _route_for != viewer.input.tool_id:
			_section_wait = 5
			_route_for = viewer.input.tool_id
			route = routes.ladder_spot(viewer) if _route_for == "ladder" else (routes.line_spot(viewer) if _route_for == "harness" else SteelBeams.spot(self, viewer))
		if route.has("why"):
			return
		var ends: Array = []
		if route.has("beams"):
			for beam: Dictionary in route["beams"]:
				ends.append([beam["foot"], beam["head"]])
		elif route.has("top"):
			var foot: Vector3 = route["foot"]
			(_ghost.mesh as BoxMesh).size = Vector3(0.7, float(route["top"]) - foot.y + 1.0, 0.7)
			_ghost.global_transform = Transform3D(Basis(), foot + Vector3(0, (float(route["top"]) - foot.y + 1.0) * 0.5, 0))
			_ghost.visible = true
		else:
			for i in route["path"].size() - 1:
				ends.append([route["path"][i] + Vector3(0, 1.9, 0), route["path"][i + 1] + Vector3(0, 1.9, 0)])
		if not ends.is_empty():
			var each := 16 / ends.size()
			for i in 16:
				var e: Array = ends[mini(i / each, ends.size() - 1)]
				_arc.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * (2.6 if route.has("beams") else 1.3)),
						(e[0] as Vector3).lerp(e[1], float(i % each) / maxf(1.0, each - 1.0))))
			_arc.visible = true


func live_bombs() -> int:
	bombs = bombs.filter(func(b: StickyBomb) -> bool: return is_instance_valid(b) and not b.is_queued_for_deletion())
	return bombs.size()


## Sets the next one off without waiting for its fuse.
func detonate_next() -> bool:
	if live_bombs() == 0:
		return false
	_blow(bombs.pop_front())
	return true


func _blow(b: StickyBomb) -> void:
	var d := Tuning.equipment("bomb")
	var at := b.global_position + b.global_basis.y * 0.1
	b.queue_free()
	building.explode(at, d["radius"], d["damage"], d["push"])


func bomb_center() -> Vector3:
	var sum := Vector3.ZERO
	for b in bombs:
		sum += b.global_position
	return sum / maxf(1.0, bombs.size())


## Paints the landing zone of the coming Corporate Assistance.
func mark_drop(at: Vector3, seconds: float, size := 1.0) -> void:
	var kit := MeshKit.new()
	kit.cylinder(3.0, 0.08, Vector3.ZERO, Color("e8382f"), 0, 32)
	kit.cylinder(2.3, 0.09, Vector3(0, 0.02, 0), Color("fbf1dc"), 0, 32)
	kit.cylinder(1.5, 0.1, Vector3(0, 0.04, 0), Color("e8382f"), 0, 32)
	var ring := MeshInstance3D.new()
	ring.mesh = kit.commit()
	ring.position = at
	var holder := Node3D.new()
	holder.scale = Vector3(size, 1, size)
	add_child(holder)
	holder.add_child(ring)
	var t := create_tween().set_loops(maxi(1, int(seconds / 0.5)))
	t.tween_property(ring, "scale", Vector3(1.18, 1, 1.18), 0.25).set_trans(Tween.TRANS_SINE)
	t.tween_property(ring, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_SINE)
	t.finished.connect(holder.queue_free)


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


func send_vehicles_home() -> void:
	for v in vehicles:
		v.send_home()


## Company property goes back. Left on the wreck it would weigh on the next team and shield the building.
func collect_company_property() -> void:
	for b: LooseBody in building.loose.duplicate():
		if b.company:
			effects.puff(b.global_position, 12, 2.4, 1.5)
			building.remove_loose(b)


## Corporate Assistance at its simplest: an enormous weight, dropped from above the roof.
func drop_weight(at: Vector3, growth := 1.0) -> PropBody:
	var p := PropBody.new()
	p.item = "weight"
	p.name = "corporate_weight"
	p.size = Vector3(3.4, 3.4, 3.4)
	p.mass = float(CorporateAssistance.data()["kinds"]["weight"]["mass"]) * growth
	p.company = true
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
	p.report(16)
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
	if puppet:
		_show_previews()
		_show_offers(delta)
		return
	for w in workers:
		if w.visitor:
			continue
		if (w.input.interact or w.input.grab) and not w.is_carrying() and w.state == Worker.State.NORMAL and w.engine == "":
			if _board(w) or _take_tool(w):
				w.input.interact = false
				w.input.grab = false
		if w.input.interact:
			call_lift(w)
	for b: StickyBomb in bombs.duplicate():
		if is_instance_valid(b):
			b.fuse -= delta
			if b.fuse < 0.0:
				bombs.erase(b)
				_blow(b)
	_show_previews()
	_show_offers(delta)
	_run_machines(delta)
	_nerves -= delta
	if _nerves <= 0.0:
		_nerves = 0.2
		_spread_fear()
	var strain := building.graph.recent_strain()
	var want := smoothstep(0.8, 1.5, strain)
	if duck_is_loose() or building.has_major_motion():
		want = maxf(want, 0.75)
	duck.worry = lerpf(duck.worry, want, 1.0 - exp(-2.0 * delta))


## Lights up what the viewer could take out of the boxes.
func _show_offers(delta: float) -> void:
	var looking := is_instance_valid(viewer) and viewer.controlled and viewer.state == Worker.State.NORMAL
	var mine := toolbox.tool_near(viewer.global_position) if looking else ""
	toolbox.show_for(viewer.role if is_instance_valid(viewer) else "", mine if mine != "" and not viewer.has_tool(mine) and Tuning.may_carry(viewer.role, mine) else "", delta)
	var there := rack.tool_near(viewer.global_position) if looking else ""
	rack.point_at("" if there != "" and viewer.has_tool(there) else there)


## The machine within reach that has a free seat, or null.
func machine_near(w: Worker) -> Node3D:
	var best: Node3D
	for m: Node3D in [crane, laser] + vehicles:
		if m.in_reach(w) and (best == null or m.global_position.distance_to(w.global_position) < best.global_position.distance_to(w.global_position)):
			best = m
	return best


func _board(w: Worker) -> bool:
	var m := machine_near(w)
	if m != null and is_instance_valid(m.pilot) and m.pilot is Protester:
		# Out with them. That does not take a driving licence.
		m.pilot.knock((w.global_position - m.global_position).slide(Vector3.UP).normalized() * 4.5 + Vector3.UP * 4.5, 1.8)
		return true
	if m == null or (allow_tool.is_valid() and not allow_tool.call(w, m.tool_id)) or not m.board(w):
		return false
	effects.sfx.play("engine", w.global_position, -3.0, 0.8)
	return true


## The tool a worker stands at, in the long box or in one of the locked ones, or "".
func tool_offered(w: Worker) -> String:
	var id := rack.tool_near(w.global_position)
	return id if id != "" else toolbox.tool_near(w.global_position)


## A tool out of the long box or out of the box of their own trade. With both pockets full, one goes back.
func _take_tool(w: Worker) -> bool:
	var id := tool_offered(w)
	if id == "" or w.has_tool(id):
		return false
	if not Tuning.may_carry(w.role, id):
		effects.sfx.play("click", w.global_position, 0.0, 0.7)  # Locked.
		return true
	w.pocket(id)
	effects.sfx.play("place", w.global_position, -3.0, 1.1)
	effects.chips(w.chest(), 5, Color("2f8f9d"))
	return true


# --- What operators do to their machines ----------------------------------------------------------

func _machine_tool(w: Worker, id: String) -> bool:
	if w.state != Worker.State.OPERATING:
		return false
	var m := w.machine
	if m == laser:
		return false  # It has no engine, and it stays dry.
	if id == "turbo":
		if not m.turbo.fire():
			return false
		effects.sfx.play("engine", m.seat(), 3.0, 1.5)
		effects.shake.emit(0.35)
	else:
		if m.leak > 0.0:
			return false
		m.leak = Tuning.equipment("spill")["seconds"]
		_leaks.erase(m)
		effects.sfx.play("hit_steel", m.seat(), -4.0, 0.8)
	return true


func _run_machines(delta: float) -> void:
	_flames -= delta
	var puff_now := _flames <= 0.0
	if puff_now:
		_flames = 0.07
	for m: Node3D in [crane] + vehicles:
		var body: PropBody = crane.ball if m == crane else m
		if puff_now and (m.turbo.is_on() or m.turbo.is_spent()):
			var back := body.linear_velocity.normalized() * -1.0 if m == crane else -body.global_basis.z
			var from := body.global_position + (back * crane.ball.size.x * 0.5 if m == crane else back * 1.5 + Vector3(0, 0.2, 0))
			if m.turbo.is_on():
				effects.exhaust(from, back)
				effects.sfx.play("engine", from, -8.0, 1.7, 0.25)
			elif randf() < 0.3:
				effects.puff(from, 2, 0.3, 0.6, Color("5b534f"))
		if m.leak <= 0.0:
			continue
		m.leak -= delta
		var out := body.global_position + (Vector3(0, -crane.ball.size.y * 0.5, 0) if m == crane else body.global_basis * Vector3(0, 0, -1.7))
		var last: Vector3 = _leaks.get(m, Vector3.INF)
		if last == Vector3.INF or last.distance_to(out) > float(Tuning.equipment("spill")["every"]):
			_leaks[m] = out
			slicks.pour(out, [body.get_rid()])


## Workers notice what happens around them: strained components close by and things coming down.
func _spread_fear() -> void:
	var falling: Array[Vector3] = []
	for b in building.loose:
		if not b.sleeping and b.mass > 60.0 and not is_instance_valid(b.carrier) and b.linear_velocity.y < -2.5:
			falling.append(b.global_position)
	var shaky := building.graph.members.filter(func(m: StructuralMember) -> bool: return m.is_intact() and m.strain > 0.95)
	for w in everybody:
		var here := w.body_position()
		var want := 0.0
		for m: StructuralMember in shaky:
			want = maxf(want, 0.75 * clampf(1.6 - m.rest.origin.distance_to(here) / 9.0, 0.0, 1.0))
		for p in falling:
			want = maxf(want, clampf(1.7 - p.distance_to(here) / 11.0, 0.0, 1.0))
		for b in bombs:
			if is_instance_valid(b):
				want = maxf(want, clampf(1.8 - b.global_position.distance_to(here) / 8.0, 0.0, 1.0))
		w.fear = lerpf(w.fear, want, 0.5 if want > w.fear else 0.12)
