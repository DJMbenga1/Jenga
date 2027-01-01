class_name Arsenal
extends Node3D
## What the unruly part of the equipment does. GameWorld keeps the reliable tools, this keeps the ones that
## recoil, run off, or go off.

var world: GameWorld
var _beats: Dictionary = {}
var _due: Array = []


func setup(w: GameWorld) -> void:
	world = w
	world.building.support_lost.connect(_on_support_lost)
	world.building.exploded.connect(func(at: Vector3, radius: float) -> void: _shock(at, radius * 1.25))
	world.building.impact.connect(func(at: Vector3, energy: float, _m: String) -> void:
		if energy > 45.0:
			_shock(at, 2.2))


func _sound(id: String, at: Vector3, db: float, pitch := 1.0, gap := 0.05) -> void:
	world.effects.sfx.play(id, at, db, pitch, gap)


func _later(seconds: float, what: Callable) -> void:
	_due.append([seconds, what])


func _physics_process(delta: float) -> void:
	for i in range(_due.size() - 1, -1, -1):
		_due[i][0] -= delta
		if _due[i][0] <= 0.0:
			var what: Callable = _due.pop_at(i)[1]
			if what.is_valid():
				what.call()


# --- Motors -------------------------------------------------------------------------------------

## One tenth of a second of whatever motor is running.
func run(w: Worker, id: String) -> bool:
	match id:
		"drill", "saw":
			_bite(w, id)
		"thumper":
			_thump(w)
		"mender":
			_mend(w)
	return true


func _bite(w: Worker, id: String) -> void:
	var d := Tuning.equipment(id)
	var hit := w.tool_target(w.engine_dir, d["reach"])
	var at := w.chest() + w.engine_dir * 1.2
	if id == "saw":
		_sound("saw", at, -9.0, 1.0 if hit.is_empty() else 0.82, 0.09)
	else:
		_sound("motor" if hit.is_empty() else "hit_concrete", at, -9.0, 1.7 if hit.is_empty() else 1.5, 0.09)
	world.effects.shake.emit(0.03 if hit.is_empty() else 0.07)
	if hit.is_empty():
		return
	at = hit["position"]
	world.effects.chips(at, 5 if id == "saw" else 3, Color("ffcf6a") if id == "saw" else Color("e0d3bd"))
	if id == "saw":
		world.effects.flared.emit(at, false)
	var b := world.building
	if hit["collider"] is MemberBody:
		b.damage_member((hit["collider"] as MemberBody).member.id, d["damage"], at, w.engine_dir * float(d["push"]))
	elif hit["collider"] is LooseBody:
		b.damage_loose(hit["collider"], d["damage"], at, w.engine_dir * minf((hit["collider"] as LooseBody).mass, 200.0) * 0.6)
	for other in world.everybody:
		if other != w and other.body_position().distance_to(at) < 0.9:
			other.knock(w.engine_dir * 6.0 + Vector3.UP * 4.0, 1.4)


## Six beats a second and a half: the floor goes first, then whoever stands on it.
func _thump(w: Worker) -> void:
	var d := Tuning.equipment("thumper")
	var n := int(_beats.get(w, 0)) + 1
	_beats[w] = n
	if n % int(d["beat"]) != 0:
		return
	var at := w.global_position
	var radius := float(d["radius"])
	_sound("thud", at, 1.0, 0.7)
	world.effects.puff(at, 10, radius * 0.5, 0.6)
	world.effects.shake.emit(0.3)
	var b := world.building
	for m in b.graph.members:
		if not m.is_intact() or m.kind in ["platform", "pipe", "mast"] or not b.bodies.has(m.id):
			continue
		var local := m.rest.affine_inverse() * at
		var gap := local.distance_to(local.clamp(-m.size * 0.5, m.size * 0.5))
		if gap < radius:
			var share := 1.0 if gap < 0.6 else 0.45 * (1.0 - gap / radius)
			b.damage_member(m.id, float(d["damage"]) * share, at, Vector3.DOWN * 2.0)
	for l in b.loose:
		var to := l.global_position - at
		if to.length() < radius * 1.5 and l.mass < 3000.0:
			l.sleeping = false
			l.linear_velocity += (to.normalized() * 1.6 + Vector3.UP * 3.0) * minf(1.0, 260.0 / l.mass)
	for other in world.everybody:
		if other != w and other.state == Worker.State.NORMAL and other.global_position.distance_to(at) < radius:
			other.velocity += Vector3.UP * 5.5


## A jet of something the label calls restorative. Everything near where it lands gets better: components, their
## windows and doors, furniture. Whoever stands in it is thrown over, and whoever lies in it gets up.
func _mend(w: Worker) -> void:
	var d := Tuning.equipment("mender")
	var reach := float(d["reach"])
	var from := w.visual.grip()
	var hit := w.tool_target(w.engine_dir, reach)
	var at: Vector3 = hit["position"] if not hit.is_empty() else w.chest() + w.engine_dir * reach
	var dir := (at - from).normalized()
	var far := from.distance_to(at)
	_sound("hiss", from, -9.0, 1.3, 0.12)
	world.effects.beam(from + dir * 0.7, dir, far)
	for other in world.everybody:
		var to := other.body_position() + Vector3(0, 0.6, 0) - from
		if other == w or to.length() > far + 0.8 or to.normalized().dot(dir) < 0.93:
			continue
		if other.is_down():
			other.revive()
		elif other.steady():
			other.knock(dir * 6.5 + Vector3.UP * 3.5, 1.2)
	var b := world.building
	var radius := float(d["radius"])
	var better := 0
	for m in b.graph.members:
		if not m.is_intact() or m.rest.origin.distance_squared_to(at) > 120.0:
			continue
		var local := m.rest.affine_inverse() * at
		var gap := local.distance_to(local.clamp(-m.size * 0.5, m.size * 0.5))
		if gap < radius and b.mend_member(m.id, float(d["mend"]) * (1.0 - 0.6 * gap / radius), at):
			better += 1
	for l in b.loose:
		if l is ClusterBody or l.max_hp <= 0.0 or l.hp >= l.max_hp or Worker._nearest_point(l, at).distance_to(at) > radius:
			continue
		l.hp = minf(l.max_hp, l.hp + float(d["mend"]))
		better += 1
	if not hit.is_empty() and hit["collider"] is LooseBody:
		var l := hit["collider"] as LooseBody
		l.sleeping = false
		l.apply_central_impulse(dir * minf(l.mass, 300.0) * 0.6)
	if better > 0:
		world.effects.mending(at, radius)
		_sound("ding", at, -14.0, 1.3 + randf() * 0.5, 0.25)

## The motor is still running. Nobody is holding it.
func run_off(id: String, team: int, at: Vector3, dir: Vector3) -> void:
	var t := RunawayTool.make(id, team, dir)
	t.position = at
	t.rattled.connect(func(p: Vector3) -> void:
		_sound("motor", p, -8.0, 1.8, 0.12)
		world.effects.chips(p, 2, Color("ffcf6a")))
	world.building.add_loose(t)


# --- Things that are let go of ------------------------------------------------------------------

func _room(at: Vector3, box: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = box
	q.shape = s
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = Layers.GROUND | Layers.MEMBER | Layers.LIFT
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Somewhere next to the worker with room for a box: ahead if possible, or else beside or behind them.
## Vector3.INF if there is none.
func spot_near(w: Worker, box: Vector3) -> Vector3:
	for turn: float in [0.0, 0.8, -0.8, 1.6, -1.6, PI]:
		var at := w.global_position + w.facing.rotated(Vector3.UP, turn) * (0.5 + box.x * 0.55) + Vector3(0, box.y * 0.5 + 0.1, 0)
		if _room(at, box * 0.9):
			return at
	return Vector3.INF


func place_live(w: Worker, id: String) -> bool:
	var p := LiveProp.make(id)
	var at := spot_near(w, p.size)
	if at == Vector3.INF:
		p.free()
		return false
	p.position = at
	if id == "gas":
		# Pointing roughly where it was meant to go.
		var up := w.facing
		if w.input.aim_valid and w.input.aim_point.distance_to(at) > 1.0:
			up = (w.input.aim_point - at).normalized()
		p.basis = Basis(Quaternion(Vector3.UP, up)) if up.y > -0.98 else Basis(Vector3.RIGHT, PI)
	p.hissing.connect(func(x: Vector3) -> void:
		_sound("hiss", x, -6.0, 1.0, 0.1)
		world.effects.puff(x, 3, 0.3, 0.6, Color("eef6fa"), 0.8))
	p.ticking.connect(func(x: Vector3, left: float) -> void: _sound("beep", x, -5.0, 0.8 if left > 3.0 else 1.3))
	world.building.add_loose(p)
	_sound("hit_steel", at, -10.0, 0.7)
	return true


func place_cushion(w: Worker) -> bool:
	var c := AirCushion.make()
	var i := w.input
	var at := w.global_position + w.facing * 2.3
	if i.aim_valid and w.in_reach(i.aim_point, "cushion") and i.aim_normal.y > 0.8:
		at = i.aim_point
	at.y += c.size.y * 0.5 + 0.06
	if not _room(at, c.size * 0.85):
		c.free()
		return false
	c.position = at
	c.bounced.connect(func(p: Vector3, strength: float) -> void: _sound("boing", p, clampf(-16.0 + strength, -14.0, -3.0), 1.2 - minf(strength, 12.0) * 0.04, 0.08))
	c.popped.connect(func(p: Vector3) -> void:
		world.building.queue_blast(p, {"radius": 2.5, "damage": 4.0, "push": 14.0}, 0.02))
	world.building.add_loose(c)
	_sound("hiss", at, -4.0, 1.4)
	for other in world.everybody:
		var to := other.global_position - at
		if absf(to.x) < c.size.x * 0.6 and absf(to.z) < c.size.z * 0.6 and absf(to.y) < 1.5:
			other.global_position.y = maxf(other.global_position.y, at.y + c.size.y * 0.5 + 0.05)
			other.velocity = Vector3(other.velocity.x, 10.0, other.velocity.z)
	return true


func fire_winch(w: Worker) -> bool:
	var i := w.input
	if not i.aim_valid or not is_instance_valid(i.aim_body) or not w.in_reach(i.aim_point, "winch"):
		return false
	if not (i.aim_body is MemberBody or i.aim_body is LooseBody):
		return false
	var line := WinchLine.new()
	add_child(line)
	line.hook(w, i.aim_body, i.aim_point)
	line.strained.connect(func(at: Vector3) -> void:
		_sound("motor", w.global_position, -9.0, 1.3, 0.3)
		_sound("creak", at, -9.0, 1.2, 0.5))
	line.snapped.connect(func(at: Vector3) -> void: _sound("crack", at, -2.0, 1.4))
	_sound("swing", w.global_position, -3.0, 1.5)
	_sound("hit_steel", i.aim_point, -6.0, 1.4)
	return true


# --- Recoil -------------------------------------------------------------------------------------

func recoil(w: Worker, id: String) -> void:
	match id:
		"rocket":
			var back := -(w.input.aim_point - w.chest()).normalized() if w.input.aim_valid else -w.facing
			w.knock(Vector3(back.x, 0, back.z) * 6.5 + Vector3.UP * 3.2, 0.9)
		"ball":
			w.knock(-w.facing * 4.5 + Vector3.UP * 2.0, 0.8)
		"brace", "foam":
			w.velocity += -w.facing * 5.5 + Vector3.UP * 1.5
		"tower":
			_shove(w.global_position + w.facing * 1.25, 2.6, 5.5)
		"strap":
			_whip(w)
		"rebuild":
			# It unfolds from the size of a bag to the size of an apartment. Whoever stands there does not.
			_shove(w.global_position + w.facing * 1.25, 2.4, 6.0)


## Something springs open: people and furniture leave.
func _shove(at: Vector3, radius: float, power: float) -> void:
	for other in world.everybody:
		var to := other.body_position() - at
		to.y = 0.0
		if to.length() < radius and absf(other.global_position.y - at.y) < 3.6:
			other.knock(to.normalized() * power + Vector3.UP * 3.0, 0.9)
	for b in world.building.loose:
		var to := b.global_position - at
		if to.length() < radius and b.mass < 1500.0:
			b.sleeping = false
			b.linear_velocity += to.normalized() * power * minf(1.0, 200.0 / b.mass)


## The ratchet is under tension for a second. Standing back is advised.
func _whip(w: Worker) -> void:
	var d := Tuning.equipment("strap")
	var at := w.input.aim_point
	var out := (w.chest() - at).normalized()
	_sound("ratchet", at, -4.0, 1.2)
	_later(d["whip"], func() -> void:
		_sound("swing", at, 1.0, 1.6)
		_sound("crack", at, -5.0, 1.6)
		world.effects.chips(at, 6, Color("f5b82e"))
		for other in world.everybody:
			if other.chest().distance_to(at) < float(d["whip_reach"]):
				other.knock(out * 7.0 + Vector3.UP * 3.5, 1.2))


## Supports that are asked too much do not go quietly.
func _on_support_lost(kind: String, at: Vector3) -> void:
	if kind == "jack":
		var p := PropBody.new()
		p.item = "piston"
		p.name = "piston"
		p.label = "FORMER JACK"
		p.size = Vector3(0.45, 1.1, 0.45)
		p.mass = 240.0
		p.max_hp = 0.0
		p.material_id = "steel"
		p._build(MeshKit.new().cylinder(0.2, 0.6, Vector3(0, -0.2, 0), Color("e8502e"), 0, 14)
				.cylinder(0.11, 0.6, Vector3(0, 0.25, 0), Color("d5dde2"), 0, 12).commit())
		p.position = at
		var a := randf() * TAU
		p.linear_velocity = Vector3(cos(a) * 17.0, 3.0, sin(a) * 17.0)
		p.angular_velocity = Vector3(9, 4, 7)
		world.building.add_loose(p)
		_sound("hit_steel", at, 0.0, 0.7)
	_shove(at, 2.6, 6.0)


## Adhesive charges are only as calm as their surroundings.
func _shock(at: Vector3, radius: float) -> void:
	for b in world.bombs:
		if is_instance_valid(b) and b.global_position.distance_to(at) < radius:
			b.fuse = minf(b.fuse, randf_range(0.12, 0.3))
