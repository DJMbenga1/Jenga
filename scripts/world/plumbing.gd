class_name Plumbing
extends Node3D
## Water and gas. The pipes are ordinary components of the building (BuildingBlueprint.plumbing). This works out what
## comes out of them once they are damaged: whatever is still fed from below runs out where the next section is
## missing. Nothing here is arranged beforehand, it follows from which pipes stand.
##
## Water throws people over, makes floors slippery and puts out flames. Gas collects in the rooms. Any flame or
## spark lights it, and a room that has filled up goes off all at once.

## The first leak of a kind in a turn, a flame, or a room going up: "water", "gas", "fire", "bang".
signal noticed(what: String, at: Vector3)

## Seconds between two looks at the pipes.
const LOOK := 0.25
const ROOMS := ["NW", "NC", "NE", "SW", "SC", "SE"]

var world: GameWorld
## Index of a section -> {"share", "left" seconds, "burning"}. What comes out of it comes out at jet_of().
var leaks: Dictionary = {}
## {"key", "at", "r", "most", "left" seconds until it starts to dry, "host", "node"}
var puddles: Array[Dictionary] = []
## Share of each room that is gas: storey * 6 + place in ROOMS.
var gas := PackedFloat32Array()

var _d: Dictionary = Tuning.file("plumbing")
var _sections: Array = []
## Which sections are fed and whole.
var _live := PackedByteArray()
## Section -> what was wrong with it when somebody closed the valve.
var _shut: Dictionary = {}
var _wait: float = 0.0
var _clock: int = 0
## Things hot enough to light a leak that starts now: [position, radius, seconds left].
var _embers: Array = []
var _told: Dictionary = {}
var _next: int = 1
## Walls, windows and ceilings of each room, and what share of them is missing.
var _shell: Dictionary = {}
var _open: Dictionary = {}
## What can be seen of each leak: section -> {"kind", "node"}.
var _shown: Dictionary = {}
var _haze: float = 0.0
var _hum: float = 0.0
static var _mesh: ArrayMesh


func setup(w: GameWorld) -> void:
	world = w
	_sections = w.building.blueprint.plumbing
	_live.resize(_sections.size())
	_live.fill(1)
	gas.resize(w.building.blueprint.storeys * ROOMS.size())
	_find_shells()
	w.effects.flared.connect(_on_flare)
	w.building.exploded.connect(_on_exploded)
	w.building.gushed.connect(func(at: Vector3, kind: String) -> void:
		if kind == "water" and not world.puppet:
			_wet(-_next, at, 1.7, 6.0))


# --- Where things are ---------------------------------------------------------------------------

## Number of the room a place is in, or -1 outside.
func room_of(p: Vector3) -> int:
	var bp := world.building.blueprint
	var level := floori((p.y + 0.1) / bp.height)
	if level < 0 or level >= bp.storeys or not bp.footprint.has_point(Vector2(p.x, p.z)):
		return -1
	return level * ROOMS.size() + (3 if p.z >= 0.0 else 0) + (0 if p.x < bp.xs[1] else (2 if p.x > bp.xs[2] else 1))


## How much gas there is at a place, 0..1.
func gas_at(p: Vector3) -> float:
	var r := room_of(p)
	return gas[r] if r >= 0 else 0.0


## Where a leak comes out and which way: [position, direction].
func jet_of(i: int) -> Array:
	var s: Dictionary = _sections[i]
	var from: Vector3 = s["from"]
	var along := ((s["to"] as Vector3) - from).normalized()
	if float(leaks.get(i, {}).get("share", 1.0)) < 1.0:
		return [from.lerp(s["to"], 0.55), ((s["out"] as Vector3) + Vector3.UP * 0.15).normalized()]
	return [from + along * 0.05, (along + (s["out"] as Vector3) * (0.9 if absf(along.y) < 0.5 else 0.45)).normalized()]


func is_gas(i: int) -> bool:
	return _sections[i]["gas"]


## Whether somebody walks through water here.
func is_wet(p: Vector3) -> bool:
	for w in puddles:
		var to: Vector3 = p - w["at"]
		if absf(to.y) < 0.6 and Vector2(to.x, to.z).length() < float(w["r"]):
			return true
	return false


func _find_shells() -> void:
	var bp := world.building.blueprint
	for m in bp.graph.members:
		var at := m.rest.origin
		if m.kind in ["wall", "window"]:
			at -= m.rest.basis.z * 1.0
		elif m.kind == "slab":
			at.y -= 1.5  # The ceiling of the room below.
		else:
			continue
		var r := room_of(at)
		if r >= 0:
			(_shell.get_or_add(r, []) as Array).append([m, m.size[m.size.max_axis_index()] if m.kind != "window" else 1.5])


## What share of a room's outer walls, windows and ceiling is gone.
func _openness(r: int) -> float:
	var all := 0.01
	var lost := 0.0
	for e: Array in _shell.get(r, []):
		all += e[1]
		if not (e[0] as StructuralMember).is_intact():
			lost += e[1]
	return lost / all


# --- What comes out -----------------------------------------------------------------------------

## Everybody has gone home, and somebody has turned everything off. What is broken stays off.
func next_turn() -> void:
	leaks.clear()
	_embers.clear()
	_told.clear()
	gas.fill(0.0)
	for p: Dictionary in puddles.duplicate():
		_dry(p)
	for i in _sections.size():
		var wrong := _wrong_with(i)
		if wrong > 0.0:
			_shut[i] = wrong
	_show()


## 1 for a section that is gone, less for one that is only damaged, 0 for a sound one.
func _wrong_with(i: int) -> float:
	var m := world.building.graph.members[_sections[i]["id"]]
	if not m.is_intact():
		return 1.0
	return float(_d["seep"]) if m.damage_ratio() > float(_d["seep_from"]) else 0.0


func _physics_process(delta: float) -> void:
	_push_people()
	_wait -= delta
	if _wait <= 0.0:
		_wait += LOOK
		_clock += 1
		_look()
		_flow(LOOK)
		_burn()
		_show()
	_spread_water(delta)


func _process(delta: float) -> void:
	_sound_and_haze(delta)


func _look() -> void:
	var counts := [0, 0]
	for i: int in leaks:
		counts[int(is_gas(i))] += 1
	for i in _sections.size():
		var parent: int = _sections[i]["parent"]
		var fed := parent < 0 or _live[parent] == 1
		var wrong := _wrong_with(i)
		_live[i] = int(fed and wrong < 1.0)
		if wrong == 0.0:
			_shut.erase(i)
		if not fed or wrong == 0.0 or _shut.get(i, 0.0) >= wrong:
			leaks.erase(i)
		elif not leaks.has(i):
			var kind := int(is_gas(i))
			if counts[kind] < int(_d["most"]):
				counts[kind] += 1
				_spring(i, wrong)
		else:
			leaks[i]["share"] = wrong


func _spring(i: int, share: float) -> void:
	var kind := "gas" if is_gas(i) else "water"
	leaks[i] = {"share": share, "left": float(_d[kind]["seconds"]), "burning": false}
	var at: Vector3 = jet_of(i)[0]
	world.effects.sfx.play("hiss" if is_gas(i) else "splash", at, -3.0, 0.8, 0.1)
	_tell(kind, at)
	if is_gas(i):
		# A flame whose supply has gone burns on where the gas comes out now.
		for other: int in leaks:
			if leaks[other]["burning"] and (jet_of(other)[0] as Vector3).distance_to(at) < 9.0:
				_light(i)
				return
		for e: Array in _embers:
			if (e[0] as Vector3).distance_to(at) < e[1]:
				_light(i)
				return


func _tell(what: String, at: Vector3) -> void:
	if not _told.has(what):
		_told[what] = true
		noticed.emit(what, at)


func _flow(delta: float) -> void:
	for i in range(_embers.size() - 1, -1, -1):
		_embers[i][2] -= delta
		if _embers[i][2] <= 0.0:
			_embers.remove_at(i)
	var g: Dictionary = _d["gas"]
	for i: int in leaks.keys():
		var l: Dictionary = leaks[i]
		l["left"] -= delta
		if l["left"] <= 0.0:
			_shut[i] = l["share"]
			leaks.erase(i)
			continue
		var jet := jet_of(i)
		if is_gas(i):
			var r := room_of((jet[0] as Vector3) + jet[1] * 0.6)
			if not l["burning"] and r >= 0:
				gas[r] = minf(1.0, gas[r] + float(g["fill"]) * float(l["share"]) * delta)
		elif _clock % 2 == 0:
			_wet(i, (jet[0] as Vector3) + (jet[1] as Vector3) * 1.3, float(_d["water"]["puddle"]) * (0.5 + 0.5 * float(l["share"])), 4.0)
	_drift(g, delta)


## Gas goes next door, up through holes in the ceiling, and out where there is no wall.
func _drift(g: Dictionary, delta: float) -> void:
	for r in gas.size():
		if gas[r] < 0.001:
			gas[r] = 0.0
			continue
		if _clock % 4 == 0 or not _open.has(r):
			_open[r] = _openness(r)
		gas[r] *= 1.0 - (float(g["leave"]) + float(g["leave_open"]) * float(_open[r])) * delta
		var place := r % 6
		var next := PackedInt32Array([r + 3 if place < 3 else r - 3])
		if place % 3 > 0:
			next.append(r - 1)
		if place % 3 < 2:
			next.append(r + 1)
		for n in next:
			if gas[n] < gas[r]:
				var some := (gas[r] - gas[n]) * float(g["drift"]) * delta
				gas[r] -= some
				gas[n] += some


# --- Fire ---------------------------------------------------------------------------------------

func _on_exploded(at: Vector3, radius: float) -> void:
	if world.puppet:
		return
	# About every second pipe that a blast tears open catches fire on the spot.
	if randf() < 0.5:
		_embers.append([at, radius * 1.3, 0.8])
	for i: int in leaks.keys():
		if leaks.has(i) and is_gas(i) and (jet_of(i)[0] as Vector3).distance_to(at) < radius * 1.3:
			_light(i)
	for r in gas.size():
		if gas[r] > 0.03 and _middle_of(r).distance_to(at) < radius + 3.5:
			_go_off(r, at)


func _on_flare(at: Vector3, electric: bool) -> void:
	if world.puppet:
		return
	if electric and is_wet(at):
		_shock(at)
	for i: int in leaks.keys():
		if leaks.has(i) and is_gas(i) and not leaks[i]["burning"]:
			var jet := jet_of(i)
			if ((jet[0] as Vector3) + jet[1] * 0.8).distance_to(at) < 2.0:
				_light(i)
	var r := room_of(at)
	if r >= 0 and gas[r] > 0.03:
		_go_off(r, at)


func _light(i: int) -> void:
	var l: Dictionary = leaks[i]
	if l["burning"]:
		return
	l["burning"] = true
	l["lit"] = 0.0
	l["left"] = minf(l["left"], float(_d["gas"]["burn_seconds"]))
	var at: Vector3 = jet_of(i)[0]
	world.effects.sfx.play("explosion", at, -13.0, 1.8, 0.1)
	_tell("fire", at)
	_show()
	var r := room_of(at)
	if r >= 0 and gas[r] > 0.03:
		_go_off(r, at)


func _middle_of(r: int) -> Vector3:
	var bp := world.building.blueprint
	var c := bp.room_rect(ROOMS[r % 6]).get_center()
	return Vector3(c.x, (r / 6) * bp.height + 1.9, c.y)


## All the gas in a room burns at once. A little is a flash, a lot takes the walls with it.
func _go_off(r: int, at: Vector3) -> void:
	var much := gas[r]
	gas[r] = 0.0
	var from := at.lerp(_middle_of(r), 0.6)
	for i: int in leaks.keys():
		if leaks.has(i) and is_gas(i) and room_of(jet_of(i)[0]) == r:
			_light(i)
	var least := float(_d["gas"]["least"])
	if much < least:
		world.effects.fire(from, 8, 2.6, 1.2)
		for w in world.everybody:
			if w.state == Worker.State.NORMAL and room_of(w.global_position) == r:
				w.knock((w.global_position - from).slide(Vector3.UP).normalized() * 3.0 + Vector3.UP * 5.0, 1.0)
		return
	var f := clampf((much - least) / (0.9 - least), 0.0, 1.0)
	var bang := {}
	for key: String in ["radius", "damage", "push"]:
		bang[key] = lerpf(_d["bang"][key][0], _d["bang"][key][1], f)
	world.building.blast_soon(from, bang, 0.08)
	_tell("bang", from)


## Burning gas eats what is made of wood and plaster, and everything that can explode sooner or later does.
func _burn() -> void:
	var b := world.building
	var share: Dictionary = _d["gas"]["burn"]
	var long := float(_d["gas"]["flame"])
	for i: int in leaks.keys():
		if not leaks.has(i) or not leaks[i]["burning"]:
			continue
		var jet := jet_of(i)
		var from: Vector3 = jet[0]
		var tip: Vector3 = from + jet[1] * long * (0.5 + 0.5 * float(leaks[i]["share"]))
		leaks[i]["lit"] = float(leaks[i].get("lit", 0.0)) + LOOK
		if leaks[i]["lit"] > float(_d["gas"]["stubborn"]) and _put_out(from, tip):
			leaks[i]["burning"] = false
			leaks[i]["left"] = float(_d["gas"]["seconds"]) * 0.5
			world.effects.puff(from.lerp(tip, 0.4), 12, 1.0, 1.0, Color("f4fbff"), 1.6)
			world.effects.sfx.play("hiss", from, 0.0, 0.8, 0.1)
			continue
		if _clock % 2 == 0:
			world.effects.flared.emit(from.lerp(tip, 0.5), false)
			world.slicks.light_near(tip, 1.0)
		if leaks[i].get("near_for") != tip:
			leaks[i]["near_for"] = tip
			leaks[i]["near"] = _within_reach(from, tip)
		for m: StructuralMember in leaks[i]["near"]:
			if not m.is_intact():
				continue
			for part: float in [0.25, 0.6, 1.0]:
				var hot := from.lerp(tip, part)
				var local := m.rest.affine_inverse() * hot
				if local.distance_to(local.clamp(-m.size * 0.5, m.size * 0.5)) < 0.8:
					b.damage_member(m.id, float(share.get(m.material, share["other"])) * LOOK, hot, jet[1] as Vector3)
					break
		for l: LooseBody in b.loose.duplicate():
			if is_instance_valid(l) and l.global_position.distance_squared_to(tip) < 36.0 and l.max_hp > 0.0 and not l is ClusterBody and _gap_to(l.global_position, from, tip) < 0.7 + Worker._half_size(l).length() * 0.5:
				b.damage_loose(l, float(share.get(l.material_id, share["other"])) * LOOK, tip)
		for w in world.everybody:
			if w.steady() and _gap_to(w.chest(), from, tip) < 0.85:
				w.knock((jet[1] as Vector3).slide(Vector3.UP).normalized() * float(_d["gas"]["kick"]) + Vector3.UP * 6.0, 1.2)


## Everything a flame could possibly lick at. Components stay where they are, so once is enough.
func _within_reach(from: Vector3, tip: Vector3) -> Array[StructuralMember]:
	var out: Array[StructuralMember] = []
	for m in world.building.graph.members:
		if m.rest.origin.distance_squared_to(tip) > 60.0 or m.kind in ["water_pipe", "gas_pipe", "platform"]:
			continue
		for part: float in [0.25, 0.6, 1.0]:
			var local := m.rest.affine_inverse() * from.lerp(tip, part)
			if local.distance_to(local.clamp(-m.size * 0.5, m.size * 0.5)) < 0.8:
				out.append(m)
				break
	return out


func _put_out(from: Vector3, tip: Vector3) -> bool:
	for i: int in leaks:
		if is_gas(i):
			continue
		var jet := jet_of(i)
		for part: float in [0.1, 0.5]:
			if _gap_to(from.lerp(tip, part), jet[0], jet[0] + jet[1] * 3.0) < 1.7:
				return true
	return false


static func _gap_to(p: Vector3, a: Vector3, b: Vector3) -> float:
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)


# --- Water --------------------------------------------------------------------------------------

func _push_people() -> void:
	var d: Dictionary = _d["water"]
	for i: int in leaks:
		if is_gas(i):
			continue
		var jet := jet_of(i)
		var from: Vector3 = jet[0]
		var dir: Vector3 = jet[1]
		var reach := float(d["reach"]) * float(leaks[i]["share"])
		for w in world.everybody:
			var to := w.chest() - from
			if to.length() < reach and to.length() > 0.1 and to.normalized().dot(dir) > 0.82:
				w.tug += dir.slide(Vector3.UP) * float(d["push"]) * (1.0 - to.length() / reach * 0.6)


## Water on the floor below a place, which spreads to `most` metres and is left alone for `seconds` after the last drop.
func _wet(key: int, from: Vector3, most: float, seconds: float) -> void:
	if key < 0:
		_next += 1
	for p in puddles:
		if p["key"] == key:
			p["left"] = seconds
			if is_instance_valid(p["host"]):
				return
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0.1, 0), from - Vector3(0, 60, 0), Layers.GROUND | Layers.MEMBER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7 or hit["collider"] is MemberBody and not (hit["collider"] as MemberBody).member.kind in ["slab", "balcony", "stair"]:
		return
	if puddles.size() >= int(_d["water"]["most_puddles"]):
		_dry(puddles[0])
	puddles.append({"key": key, "at": hit["position"], "r": 0.3, "most": most, "left": seconds, "host": hit["collider"], "node": _lay(hit["position"], 0.3)})


func _spread_water(delta: float) -> void:
	var d: Dictionary = _d["water"]
	for p: Dictionary in puddles.duplicate():
		var host: Variant = p["host"]
		if not is_instance_valid(host) or (host is MemberBody and not (host as MemberBody).member.is_intact()):
			_dry(p)
			continue
		p["left"] -= delta
		if p["left"] > 0.0:
			p["r"] = move_toward(p["r"], p["most"], float(d["spread"]) * delta * (3.0 if float(p["r"]) < 1.2 else 1.0))
		else:
			p["r"] -= float(d["dry"]) * delta
			if p["r"] < 0.3:
				_dry(p)
				continue
		_size(p)
	if puddles.is_empty():
		return
	for w in world.everybody:
		if Vector2(w.velocity.x, w.velocity.z).length() > 5.0 and w.steady() and randf() < float(d["slip"]) * delta and is_wet(w.global_position):
			w.slide_out()


## A live cable in a puddle finds everybody who stands in it.
func _shock(at: Vector3) -> void:
	for p in puddles:
		var gap: Vector3 = at - p["at"]
		if absf(gap.y) > 1.5 or Vector2(gap.x, gap.z).length() > float(p["r"]) + 0.4:
			continue
		for w in world.everybody:
			var to: Vector3 = w.global_position - p["at"]
			if w.steady() and absf(to.y) < 0.6 and Vector2(to.x, to.z).length() < float(p["r"]):
				w.knock(Vector3(randf_range(-2, 2), 7.0, randf_range(-2, 2)), 1.3)
				world.effects.sfx.play("knock", w.global_position, -4.0, 2.4, 0.1)


func _dry(p: Dictionary) -> void:
	puddles.erase(p)
	(p["node"] as Node3D).queue_free()


func _lay(at: Vector3, r: float) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = _shape()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	n.global_position = at + Vector3(0, 0.02 + (puddles.size() % 5) * 0.004, 0)
	n.rotation.y = at.x * 7.0 + at.z * 3.0
	n.scale = Vector3(r, 1, r)
	return n


func _size(p: Dictionary) -> void:
	(p["node"] as Node3D).scale = Vector3(p["r"], 1, p["r"])


static func _shape() -> ArrayMesh:
	if _mesh == null:
		var k := MeshKit.new()
		for ring in [[1.0, "3f9fc4"], [0.84, "5cb9d8"], [0.6, "7fd0e6"]]:
			var size: float = ring[0]
			for i in 4:
				var a := i * TAU / 4.0 + size * 5.0
				k.cylinder(size * 0.72, 0.01, Vector3(cos(a) * size * 0.27, 0.006 * (1.0 - size), sin(a) * size * 0.27), Color(ring[1]), 0, 24)
		var wet := StandardMaterial3D.new()
		wet.vertex_color_use_as_albedo = true
		wet.vertex_color_is_srgb = true
		wet.roughness = 0.08
		wet.metallic_specular = 0.8
		wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wet.albedo_color = Color(1, 1, 1, 0.72)
		_mesh = k.commit(wet)
	return _mesh


# --- What can be seen and heard. The same on every computer. ------------------------------------

func _show() -> void:
	for i: int in _shown.keys():
		if not leaks.has(i) or _shown[i]["kind"] != _look_of(i):
			var old: Node3D = _shown[i]["node"]
			_shown.erase(i)
			for c in old.get_children():
				if c is CPUParticles3D:
					(c as CPUParticles3D).emitting = false
				else:
					c.queue_free()
			get_tree().create_timer(1.3).timeout.connect(old.queue_free)
	for i: int in leaks:
		if _shown.has(i):
			continue
		var kind := _look_of(i)
		var jet := jet_of(i)
		var n := Node3D.new()
		add_child(n)
		var dir: Vector3 = jet[1]
		n.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)) if dir.y > -0.99 else Basis(Vector3.RIGHT, PI), jet[0])
		n.add_child(world.effects.jet(kind, leaks[i]["share"]))
		if kind == "flame":
			var light := OmniLight3D.new()
			light.light_color = Color("ff9a48")
			light.light_energy = 3.0
			light.omni_range = 7.0
			light.position = Vector3(0, 1.1, 0)
			n.add_child(light)
		_shown[i] = {"kind": kind, "node": n}


func _look_of(i: int) -> String:
	return "water" if not is_gas(i) else ("flame" if leaks[i]["burning"] else "gas")


func _sound_and_haze(delta: float) -> void:
	_hum -= delta
	var fx := world.effects
	if _hum <= 0.0 and not leaks.is_empty():
		_hum = 0.42
		fx.inside += 1
		for i: int in leaks:
			var kind := _look_of(i)
			var at: Vector3 = jet_of(i)[0]
			fx.sfx.play("hiss", at, {"water": -15.0, "gas": -12.0, "flame": -9.0}[kind] - (6.0 if leaks[i]["share"] < 1.0 else 0.0),
					{"water": 0.75, "gas": 1.5, "flame": 0.5}[kind], 0.1)
			if kind == "water" and randf() < 0.3:
				fx.sfx.play("splash", at, -17.0, 1.2, 0.4)
		fx.inside -= 1
	_haze -= delta
	if _haze > 0.0:
		return
	_haze = 0.3
	fx.inside += 1
	for r in gas.size():
		if gas[r] < 0.05:
			continue
		var rect := world.building.blueprint.room_rect(ROOMS[r % 6]).grow(-1.0)
		var y := (r / 6) * world.building.blueprint.height
		var p := Vector3(randf_range(rect.position.x, rect.end.x), y + randf_range(0.5, 2.6), randf_range(rect.position.y, rect.end.y))
		fx.puff(p, 2 + int(gas[r] * 4.0), 1.8, 0.7 + gas[r], Color(0.78, 0.86, 0.4, 0.5), 1.8)
	fx.inside -= 1


# --- Over the network ---------------------------------------------------------------------------

func net_state() -> Array:
	var out := PackedInt32Array()
	for i: int in leaks:
		out.append(i * 4 + int(leaks[i]["burning"]) + (2 if leaks[i]["share"] < 1.0 else 0))
	var keys := PackedInt32Array()
	var at := PackedVector3Array()
	var r := PackedFloat32Array()
	for p in puddles:
		keys.append(p["key"])
		at.append(p["at"])
		r.append(snappedf(p["r"], 0.1))
	var much := PackedByteArray()
	if gas.count(0.0) < gas.size():
		for g in gas:
			much.append(int(ceilf(g * 20.0)))
	return [out, keys, at, r, much]


func net_apply(s: Array) -> void:
	leaks.clear()
	for n: int in s[0]:
		leaks[n / 4] = {"share": float(_d["seep"]) if n & 2 else 1.0, "burning": bool(n & 1), "left": 1.0}
	_show()
	for p: Dictionary in puddles.duplicate():
		if not p["key"] in s[1]:
			_dry(p)
	for i in (s[1] as PackedInt32Array).size():
		var here := {}
		for p in puddles:
			if p["key"] == s[1][i]:
				here = p
		if here.is_empty():
			here = {"key": s[1][i], "at": s[2][i], "r": s[3][i], "node": _lay(s[2][i], s[3][i])}
			puddles.append(here)
		here["r"] = move_toward(here["r"], s[3][i], 0.02)
		_size(here)
	for i in gas.size():
		gas[i] = s[4][i] / 20.0 if not (s[4] as PackedByteArray).is_empty() else 0.0


func become_puppet() -> void:
	set_physics_process(false)