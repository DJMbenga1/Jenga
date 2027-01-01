class_name Protests
extends Node
## The people who are against it: who they are, where they may go, and what they have nailed shut. What each of them is
## up to is their own business (Protester).

## "shove", "window", "stairs", "block", "steal", "return", "hijack", "eject"
signal acted(what: String, who: Protester, whom: Worker)

## The company they are in the way of, or -1 while nobody is at work.
var duty: int = -1:
	get:
		return -1 if stay_away else duty
## For tests that are about something else.
var stay_away: bool = false:
	set(on):
		stay_away = on
		for p in people:
			p.start_over()
var people: Array[Protester] = []
var world: GameWorld
var data: Dictionary = Tuning.file("protesters")
## Seconds until somebody has the idea again.
var no_theft: float = 8.0
var no_hijack: float = 15.0
var no_nails: float = 6.0

var _maps: Dictionary = {}
var _posts: Dictionary = {}
## {"body", "wall": member id, "at"}
var _barricades: Array[Dictionary] = []
var _warm: int = 0


func setup(w: GameWorld, crew_seed: int) -> void:
	world = w
	var floors: Array = data["floors"]
	var total := 0
	for n: Variant in floors:
		total += int(n)
	var looks := WorkerLook.roster(crew_seed + 77, total)
	for level in mini(floors.size(), w.building.blueprint.storeys):
		if int(floors[level]) == 0:
			continue
		_find_posts(level)
		for i in int(floors[level]):
			var p := Protester.new()
			p.protests = self
			p.level = level
			p.look = looks[people.size()]
			p.index = people.size()
			p.position = home(level, i)
			p.facing = Vector3.BACK
			p.building = w.building
			w.add_child(p)
			people.append(p)
	w.building.component_lost.connect(func(_l: String, _v: int, _s: bool, at: Vector3, _k: String) -> void:
		for m: FloorMap in _maps.values():
			m.stir(at, 2.5))


## Where they gather in the morning.
func home(level: int, i: int) -> Vector3:
	if stay_away:
		return Vector3(-19.5, 0.05, -11.5 + i * 1.5)
	return Vector3(-1.2 + 2.4 * (i % 2), level * world.building.blueprint.height + 0.05, 1.0 - 1.6 * (i / 2))


func map_of(level: int) -> FloorMap:
	return _maps.get(level)


## Doors, and the stairs up. {"at", "out": through the door, "wall": member id or -1}
func _find_posts(level: int) -> void:
	var out: Array = []
	for m in world.building.graph.members:
		if m.level == level and m.style.get("opening", "") == "door":
			out.append({"at": m.rest.origin - Vector3(0, m.size.y * 0.5, 0), "out": m.rest.basis.z, "wall": m.id})
	_posts[level] = out


func next_turn() -> void:
	for b in _barricades:
		if is_instance_valid(b["body"]) and (b["body"] as LooseBody).building != null:
			world.building.remove_loose(b["body"])
	_barricades.clear()
	no_theft = 8.0
	no_hijack = 15.0
	no_nails = 6.0
	for w in world.workers:
		w.mislaid.clear()
	for p in people:
		p.start_over()
	for m: FloorMap in _maps.values():
		m.stir(Vector3(0, m.level * world.building.blueprint.height, 5), 18.0)


func _physics_process(delta: float) -> void:
	if world.puppet or people.is_empty():
		return
	if _maps.is_empty():
		# (Not before everything stands where it stands.)
		_warm += 1
		if _warm < 3:
			return
		for p in people:
			if not _maps.has(p.level):
				var m := FloorMap.new()
				m.setup(world, p.level)
				_maps[p.level] = m
		return
	for m: FloorMap in _maps.values():
		# (Nobody needs it in a hurry while they stay at home.)
		m.refresh(220 if _warm < 30 else (6 if duty >= 0 else 3))
	_warm += 1
	no_theft -= delta
	no_hijack -= delta
	no_nails -= delta
	for b: Dictionary in _barricades.duplicate():
		if not is_instance_valid(b["body"]) or (b["body"] as LooseBody).building == null:
			_barricades.erase(b)
			for m: FloorMap in _maps.values():
				m.stir(b["at"], 2.0)
		elif (b["body"] as LooseBody).freeze and not world.building.graph.members[b["wall"]].is_intact():
			# What it was nailed to has gone.
			(b["body"] as LooseBody).freeze = false
			(b["body"] as LooseBody).sleeping = false


# --- Whom, and where ----------------------------------------------------------------------------

## Whoever is at work and within their reach, preferring people over colleagues without anybody in them.
func victim_for(p: Protester) -> Worker:
	var best: Worker
	var least := INF
	for w in world.workers:
		if w.team != duty or w.visitor or not on_floor(w, p.level):
			continue
		var gap := w.body_position().distance_to(p.global_position)
		if not (w.played or w.controlled):
			gap = gap * 2.0 + 8.0
		if gap < least:
			least = gap
			best = w
	return best


func on_floor(w: Worker, level: int) -> bool:
	var m := map_of(level)
	var y := w.body_position().y - level * world.building.blueprint.height
	var p := w.body_position()
	return m != null and y > -1.0 and y < 4.6 and world.building.blueprint.footprint.grow(float(data["follow"])).has_point(Vector2(p.x, p.z))


## A doorway worth standing in: near those at work, but not under their noses. {} if there is none.
func post_for(p: Protester, whom: Worker) -> Dictionary:
	var from := whom.body_position() if whom != null else p.global_position
	var open: Array = []
	for post: Dictionary in _posts[p.level]:
		if not world.building.graph.members[post["wall"]].is_intact() or _barricades.any(func(b: Dictionary) -> bool: return b["wall"] == post["wall"]) \
				or people.any(func(o: Protester) -> bool: return o != p and o.post == post):
			continue
		var gap := (post["at"] as Vector3).distance_to(from)
		open.append([absf(gap - 5.0) + randf() * 3.0, post])
	var up := map_of(p.level).on_stairs(1.6) if map_of(p.level) != null else Vector3.INF
	if up != Vector3.INF and not people.any(func(o: Protester) -> bool: return o != p and o.post.get("wall", 0) == -1):
		# Whoever is upstairs has to come down again.
		open.append([randf() * (4.0 if whom == null else 9.0), {"at": up, "out": Vector3.ZERO, "wall": -1}])
	open.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return open[0][1] if not open.is_empty() else {}


func may_nail() -> bool:
	return no_nails <= 0.0 and _barricades.size() < int(data["most_barricades"])


## A vehicle nobody would miss for the next half minute.
func car_for(p: Protester) -> Vehicle:
	var best: Vehicle
	for v in world.vehicles:
		if v.global_basis.y.y < 0.6 or not map_of(0) or not map_of(0).holds(v.global_position) or v.global_position.y > 2.5:
			continue
		if v.is_busy() and (v.pilot is Protester or v.pilot.team != duty or absf(v.speed()) > 2.5):
			continue
		if best == null or v.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = v
	return best


# --- Wood ---------------------------------------------------------------------------------------

func nail_up(post: Dictionary) -> void:
	var at: Vector3 = post["at"]
	var out: Vector3 = post["out"]
	var b := PropBody.new()
	b.item = "barricade"
	b.name = "barricade"
	b.label = "BARRICADE"
	b.size = Vector3(2.15, 2.0, 0.2)
	b.mass = 70.0
	b.max_hp = float(data["barricade_hp"])
	b.hp = b.max_hp
	b.material_id = "wood"
	b.traits = {"spill": []}
	var kit := MeshKit.new()
	var woods := [Color("c08a50"), Color("a87440"), Color("d09c60"), Color("b27d48")]
	for i in 4:
		var tilt := Basis(Vector3.BACK, [0.05, -0.09, 0.07, -0.04][i])
		var y := -0.8 + i * 0.52
		kit.box(Vector3(2.35, 0.3, 0.07), Vector3(0, y, 0.05 * (1 - 2 * (i % 2))), woods[i], MeshKit.Pattern.GRAIN, 0.02, tilt)
		for side in [-1.0, 1.0]:
			kit.cylinder(0.03, 0.18, Vector3(side * 1.02, y, 0), Color("59616b"), MeshKit.Pattern.PLAIN, 8, Basis(Vector3.RIGHT, PI * 0.5))
	kit.box(Vector3(0.95, 0.5, 0.04), Vector3(0.1, 0.2, 0.15), Color("fbf1dc"), 0, 0.02, Basis(Vector3.BACK, 0.12))
	kit.box(Vector3(0.95, 0.5, 0.04), Vector3(-0.1, 0.2, -0.15), Color("fbf1dc"), 0, 0.02, Basis(Vector3.BACK, 0.12))
	b._build(kit.commit())
	b.position = at + Vector3(0, 1.02, 0)
	b.basis = Basis(Vector3.UP, atan2(out.x, out.z))
	b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	b.freeze = true
	for side in [0.0, PI]:
		var text := Label3D.new()
		text.text = "CLOSED"
		text.font = UiTheme.display_font()
		text.font_size = 64
		text.pixel_size = 0.0052
		text.outline_size = 0
		text.modulate = Color("d8352a")
		text.basis = Basis(Vector3.UP, side) * Basis(Vector3.BACK, 0.12 if side == 0.0 else -0.12)
		text.position = Vector3(0.1 if side == 0.0 else -0.1, 0.2, 0.18 if side == 0.0 else -0.18)
		b.mesh.add_child(text)
	world.building.add_loose(b)
	no_nails = float(data["nail_again"])
	_barricades.append({"body": b, "wall": post["wall"], "at": at})
	world.effects.sfx.play("hit_wood", at + Vector3.UP, 0.0, 0.8, 0.1)
	world.effects.chips(at + Vector3.UP, 6, Color("d09c60"))
	for m: FloorMap in _maps.values():
		m.stir(at, 1.5)