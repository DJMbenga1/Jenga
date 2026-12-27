extends SceneTree
## Automated tests: the fifteen structural cases from the design document, then rules and match flow
## in the real game scene. Exit code is the number of failed checks.
## godot --headless --fixed-fps 60 --path . -s res://tests/run_tests.gd [-- filter]

var d: TestDriver
var passed: int = 0
var failed: int = 0
var filter: String = ""


func _init() -> void:
	_run()


func _run() -> void:
	seed(7)
	var args := OS.get_cmdline_user_args()
	filter = args[0] if args.size() > 0 else ""
	d = TestDriver.new(self)
	await process_frame
	for test: Callable in [s01_four_columns, s02_one_column_removed, s03_neighbours_removed, s04_unsupported,
			s05_cantilever, s06_bridge, s07_heavy_object, s08_local_failure, s09_progressive_collapse,
			s10_temporary_support, s11_many_players, s12_intact_is_stable, s13_duck_section, s14_settling,
			s15_debris_does_not_stall, m01_quota_table, m02_ledger, m03_credit_once, m04_turns,
			m05_missed_quota, m06_loss_and_rematch, m07_sandbox, m08_tools, m09_grab_and_carry, m10_early_finish, m11_scaffold,
			p01_height_value, p02_jack, p03_brace_and_furniture, p04_straps, p05_elevator, p06_goods_hoist, p07_drainpipe,
			p08_hanging, p09_ragdoll, p10_hands_and_help, p11_throwing, p12_body_weight, p13_colleague, p14_assistance]:
		if filter == "" or test.get_method().contains(filter):
			print("\n" + test.get_method())
			await test.call()
	print("\n%d checks passed, %d failed" % [passed, failed])
	if is_instance_valid(d.main):
		d.main.free()
	quit(mini(failed, 100))


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


# --- Small structures on the bare graph -----------------------------------------------------------

## A thick concrete platform on four columns, optionally with a post under its middle.
func platform(post := false) -> StructureGraph:
	var g := StructureGraph.new()
	g.synchronous = true
	var top := g.add_member("top", "slab", "concrete", 1, Vector3(4.4, 0.7, 4.4), Transform3D(Basis(), Vector3(0, 3.35, 0)))
	var spots := {"a": Vector3(-2, 0, -2), "b": Vector3(2, 0, -2), "c": Vector3(2, 0, 2), "d": Vector3(-2, 0, 2)}
	if post:
		spots["post"] = Vector3.ZERO
	for key: String in spots:
		var at: Vector3 = spots[key]
		var c := g.add_member(key, "column", "concrete", 0, Vector3(0.5, 3, 0.5), Transform3D(Basis(), at + Vector3(0, 1.5, 0)))
		g.connect_members(StructuralJoint.GROUND, c.id, "column_base", at, Vector3.UP)
		g.connect_members(c.id, top.id, "column_base", at + Vector3(0, 3, 0), Vector3.UP)
	g.solve_now()
	return g


func beam(length: float, both_ends: bool) -> StructureGraph:
	var g := StructureGraph.new()
	g.synchronous = true
	var b := g.add_member("beam", "beam", "concrete", 1, Vector3(length, 0.5, 0.4), Transform3D(Basis(), Vector3(length * 0.5, 3, 0)))
	g.connect_members(StructuralJoint.GROUND, b.id, "column_beam", Vector3(0, 3, 0), Vector3.RIGHT)
	if both_ends:
		g.connect_members(StructuralJoint.GROUND, b.id, "column_beam", Vector3(length, 3, 0), Vector3.LEFT)
	g.solve_now()
	return g


func run_graph(g: StructureGraph, seconds: float) -> void:
	for i in int(seconds * 20.0):
		g.tick(0.05)


func reaction(g: StructureGraph, key: String) -> float:
	return -g.joints[g.find(key).joint_ids[0]].axial


func s01_four_columns() -> void:
	var g := platform()
	run_graph(g, 10.0)
	var weight := 0.0
	var carried := 0.0
	for m in g.members:
		weight += m.mass * 9.81 / 1000.0
	for key in ["a", "b", "c", "d"]:
		carried += reaction(g, key)
	check(g.intact_count() == 5 and g.failures_total == 0, "platform on four columns stands")
	check(absf(carried - weight) < weight * 0.02, "columns carry the whole weight (%.0f of %.0f kN)" % [carried, weight])
	check(absf(reaction(g, "a") - reaction(g, "c")) < weight * 0.01, "load is shared evenly")


func s02_one_column_removed() -> void:
	var g := platform()
	var before := reaction(g, "b")
	var strain := g.max_strain()
	g.remove(g.find("a").id, StructuralMember.State.DESTROYED)
	g.solve_now()
	check(reaction(g, "b") > before * 1.2, "neighbour takes over load (%.0f to %.0f kN)" % [before, reaction(g, "b")])
	check(g.max_strain() > strain * 1.3, "strain rises (%.2f to %.2f)" % [strain, g.max_strain()])
	check(g.find("top").is_intact(), "platform is not deleted just because a column is gone")


func s03_neighbours_removed() -> void:
	var g := platform()
	g.remove(g.find("a").id, StructuralMember.State.DESTROYED)
	g.remove(g.find("b").id, StructuralMember.State.DESTROYED)
	g.solve_now()
	check(g.max_strain() > 1.0, "two remaining columns are overloaded (strain %.2f)" % g.max_strain())
	check(g.find("top").is_intact(), "failure takes time instead of being instant")
	run_graph(g, 20.0)
	check(not g.find("top").is_intact(), "platform comes down")


func s04_unsupported() -> void:
	var g := platform()
	for key in ["a", "b", "c", "d"]:
		g.remove(g.find(key).id, StructuralMember.State.DESTROYED)
	g.tick(0.02)
	check(not g.find("top").is_intact(), "platform without support is released at once")


func s05_cantilever() -> void:
	var short := beam(2.5, false)
	run_graph(short, 10.0)
	check(short.find("beam").is_intact(), "short cantilever holds (strain %.2f)" % short.max_strain())
	var long := beam(11.0, false)
	check(long.max_strain() > short.max_strain() * 4.0, "leverage grows faster than length (strain %.2f)" % long.max_strain())
	run_graph(long, 20.0)
	check(not long.find("beam").is_intact(), "long cantilever breaks off at its root")


func s06_bridge() -> void:
	var g := beam(11.0, true)
	run_graph(g, 10.0)
	check(g.find("beam").is_intact(), "bridge held at both ends stands (strain %.2f)" % g.max_strain())
	g.joints[1].broken = true
	g._mark_topology()
	run_graph(g, 20.0)
	check(not g.find("beam").is_intact(), "the same bridge falls once one end is cut")


func s10_temporary_support() -> void:
	var g := platform(true)
	for key in ["a", "b"]:
		g.remove(g.find(key).id, StructuralMember.State.DESTROYED)
	run_graph(g, 15.0)
	check(g.find("top").is_intact(), "a post under the middle keeps the platform up (strain %.2f)" % g.max_strain())
	g.remove(g.find("post").id, StructuralMember.State.DESTROYED)
	run_graph(g, 20.0)
	check(not g.find("top").is_intact(), "taking the post away brings it down")


# --- The apartment in the real scene --------------------------------------------------------------

func load_game(sandbox := true) -> GameWorld:
	if not is_instance_valid(d.main):
		await d.boot()
	await d.begin(sandbox)
	d.main.world.building.graph.synchronous = true
	return d.main.world


func remove_member(w: GameWorld, key: String) -> void:
	var m := w.building.graph.find(key)
	w.building.damage_member(m.id, 99999.0, m.rest.origin)


## Removes facade walls from the top down until the quota is met.
func fulfil(w: GameWorld) -> void:
	for level in range(w.building.blueprint.storeys - 1, 0, -1):
		for i in [0, 1, 4, 5]:
			if d.main.game.ledger.is_met():
				return
			remove_member(w, "L%d/wall_south/%d" % [level, i])


## Runs until the structure has been calm for two seconds. Returns the time that took, or -1.
func settle(w: GameWorld, limit: float) -> float:
	var calm := 0.0
	var t := 0.0
	while t < limit:
		await d.seconds(0.25)
		t += 0.25
		calm = calm + 0.25 if w.building.graph.is_settled() and not w.building.has_major_motion() else 0.0
		if calm >= 2.0:
			return t
	return -1.0


func s07_heavy_object() -> void:
	var results := []
	for hurt in [0.0, 0.9]:
		var w := await load_game()
		var m := w.building.graph.find("L3/slab/01")
		w.building.damage_member(m.id, m.max_hp * hurt, m.rest.origin)
		await d.seconds(0.5)
		var p := w.drop_weight(m.rest.origin + Vector3(0, 2.8, 0))
		p.mass = 7000.0
		p.crushing = false
		await d.seconds(3.0)
		results.append(m.is_intact())
	check(results[0], "sound floor survives a 7000 kg weight dropped on it")
	check(not results[1], "the same weight goes through a floor with 10% of its strength left")


func s08_local_failure() -> void:
	var w := await load_game()
	for key in ["L3/column/00", "L3/wall_north/0", "L3/wall_west/0", "L2/wall_west/0", "L4/wall_west/0", "L4/column/00"]:
		if w.building.graph.find(key):
			remove_member(w, key)
	var before := w.standing_share()
	var t := await settle(w, 45.0)
	check(t > 0.0, "building settles again (%.1f s)" % t)
	check(w.standing_share() > 0.6, "damage stays local (%.0f%% standing, %.0f%% right after)" % [
			w.standing_share() * 100.0, before * 100.0])
	check(w.duck_height_ratio() > 0.9, "duck stays up (%.2f)" % w.duck_height_ratio())


func s09_progressive_collapse() -> void:
	var w := await load_game()
	for key in ["L0/column/00", "L0/column/01", "L0/column/02", "L0/column/10", "L0/column/11", "L0/column/12"]:
		remove_member(w, key)
	var first := w.standing_share()
	check(first > 0.9, "nothing scripted: the building still stands right after the hit")
	var t := 0.0
	while w.duck_height_ratio() > 0.45 and t < 60.0:
		await d.seconds(0.5)
		t += 0.5
	check(w.building.graph.failures_total > 10, "failures cascade (%d)" % w.building.graph.failures_total)
	check(w.duck_height_ratio() < 0.45, "the duck comes down after %.1f s" % t)


func s11_many_players() -> void:
	var w := await load_game()
	var m := w.building.graph.find("L2/slab/21")
	for i in 4:
		w.workers[i].teleport(Vector3(-1.8 + i * 1.2, 12.05, 0.6))
	await d.seconds(3.0)
	var load := 0.0
	for x in w.building.graph.members:
		if x.level == 2 and x.kind in ["slab", "beam"]:
			load += -x.live_force.y
	check(load > 4 * 95 * 9.81 / 1000.0 * 0.9, "four workers weigh on the floor (%.1f kN with furniture)" % load)
	check(m.is_intact() and w.building.graph.failures_total == 0, "and the floor holds")


func s12_intact_is_stable() -> void:
	var w := await load_game()
	var lost := [0]
	w.building.component_lost.connect(func(_a: String, _b: int, _c: bool, _d: Vector3, _e: String) -> void: lost[0] += 1)
	await d.seconds(60.0)
	check(lost[0] == 0, "60 s without input: nothing breaks (%d lost)" % lost[0])
	check(w.building.graph.failures_total == 0 and w.duck_height_ratio() > 0.98, "no overload (strain %.2f)" % w.building.graph.max_strain())
	check(w.building.awake_count() < 8, "furniture is at rest (%d awake)" % w.building.awake_count())


func s13_duck_section() -> void:
	var w := await load_game()
	var g := w.building.graph
	var under := g.find("ROOF/duck_platform").rest.origin
	for m in g.members:
		var gap := Vector2(m.rest.origin.x - under.x, m.rest.origin.z - under.z).length()
		if m.level == 8 and m.kind in ["slab", "beam"] and gap < 5.2 and m.is_intact():
			w.building.damage_member(m.id, 99999.0, m.rest.origin)
	await d.seconds(4.0)
	check(w.duck_is_loose(), "platform is released when its roof section goes")
	check(w.duck_height_ratio() < 0.95, "duck falls with it (height %.2f)" % w.duck_height_ratio())
	check(w.duck.global_position.distance_to(w._duck_member_body_position()) < 3.0, "duck is still sitting on its platform")
	check(w.duck_height_ratio() > 0.45, "one storey down is not the end of the match")


func s14_settling() -> void:
	var w := await load_game()
	for key in ["L4/column/02", "L4/wall_south/0", "L4/wall_west/1"]:
		if w.building.graph.find(key):
			remove_member(w, key)
	w.building.explode(Vector3(-8, 26.0, 5.0), 3.6, 400.0, 9.0)
	var t := await settle(w, 45.0)
	check(t > 0.0 and t < 30.0, "partial collapse comes to rest (%.1f s)" % t)


func s15_debris_does_not_stall() -> void:
	var w := await load_game()
	var m := w.building.graph.find("L0/wall_south/0")
	var bits: Array[RubbleBody] = []
	for i in 12:
		var r := RubbleBody.create(m, Vector3(0.5, 0.4, 0.4), Color.WHITE)
		r.position = Vector3(-8 + i * 0.8, 0.5, 17)
		w.building.add_loose(r)
		bits.append(r)
	await d.frames(5)
	var calm := true
	for i in 60:
		for r in bits:
			r.apply_central_impulse(Vector3(randf() - 0.5, 0.4, randf() - 0.5) * r.mass * 1.5)
		await d.frames(3)
		calm = calm and not w.building.has_major_motion() and w.building.graph.is_settled()
	check(calm, "twelve bouncing bricks never count as structural movement")


# --- Rules ---------------------------------------------------------------------------------------

func m01_quota_table() -> void:
	var early := DemolitionLedger.quota_for(0, 50000)
	var later := DemolitionLedger.quota_for(4, 50000)
	var far := DemolitionLedger.quota_for(9, 50000)
	var ruin := DemolitionLedger.quota_for(6, 300)
	check(early["quota"] < later["quota"] and later["quota"] < far["quota"], "quotas escalate (%d, %d, %d)" % [
			early["quota"], later["quota"], far["quota"]])
	check(ruin["reduced"] and ruin["quota"] < 300, "quota never exceeds what is left standing (%d of 300)" % ruin["quota"])


func m02_ledger() -> void:
	var l := DemolitionLedger.new()
	l.begin_turn(100)
	l.record(0, 500, false)
	check(l.progress() == 40 and not l.is_met(), "furniture alone fills at most 40% of a quota")
	l.record(0, 60, true)
	check(l.is_met(), "structure completes it")
	l.begin_turn(150)
	check(l.progress() == 0 and l.totals[0] == 560, "progress resets each turn, totals stay")


func m03_credit_once() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	var m := w.building.graph.find("L4/wall_south/0")
	w.building.damage_member(m.id, m.max_hp * 0.5, m.rest.origin)
	check(game.ledger.turn_points() == 0, "damage without destruction scores nothing")
	w.building.damage_member(m.id, 99999.0, m.rest.origin)
	var once := game.ledger.structural_points
	w.building.damage_member(m.id, 99999.0, m.rest.origin)
	w.building._credit(m, m.rest.origin)
	check(once == m.value and game.ledger.structural_points == once, "a wall scores its value exactly once (%d)" % once)
	check(game.ledger.totals[0] >= once and game.ledger.totals[1] == 0, "the active team gets the credit")


## Skips the waiting parts of a turn and runs until the next team is up or the match ends.
func finish_turn(limit := 120.0) -> float:
	var game := d.main.game
	var turn := game.turn_index
	var t := 0.0
	while game.turn_index == turn and game.phase != MatchController.Phase.OVER and t < limit:
		if game.phase in [MatchController.Phase.PLANNING, MatchController.Phase.SABOTAGE, MatchController.Phase.EVACUATION]:
			game.time_left = 0.0
		await d.seconds(0.1)
		t += 0.1
	return t


func m04_turns() -> void:
	var w := await load_game(false)
	var game := d.main.game
	var red := game.active_worker
	check(game.team == 0 and game.phase == MatchController.Phase.PLANNING, "red plans first")
	game.advance()
	await d.seconds(0.2)
	check(game.phase == MatchController.Phase.SABOTAGE and red.controlled, "planning leads into sabotage")
	fulfil(w)
	var standing := w.building.graph.intact_count()
	var t := await finish_turn()
	check(game.team == 1 and game.phase == MatchController.Phase.PLANNING, "blue takes over after %.0f s" % t)
	check(game.active_worker.team == 1 and not red.controlled, "control moved to a blue worker")
	check(game.world == w and w.building.graph.intact_count() <= standing, "on the same damaged building")
	check(game.ledger.turn_points() == 0 and game.equipment["bomb"] == 2, "fresh quota and equipment")


func m05_missed_quota() -> void:
	var w := await load_game(false)
	var game := d.main.game
	var phases := {}
	game.phase_changed.connect(func(p: MatchController.Phase) -> void: phases[p] = true)
	game.advance()
	await d.seconds(0.2)
	game.advance()
	await d.seconds(0.1)
	check(game.phase == MatchController.Phase.SABOTAGE, "cannot clock out with nothing done")
	var t := await finish_turn()
	check(phases.has(MatchController.Phase.ASSISTANCE), "missed quota calls corporate assistance")
	check(game.ledger.totals[0] > 0, "its damage counts for the team that missed (%d points)" % game.ledger.totals[0])
	check(game.turn_index == 1 or game.phase == MatchController.Phase.OVER, "the match goes on (%.0f s)" % t)
	check(w.duck_height_ratio() > 0.9, "assistance alone does not end an intact building")


func m06_loss_and_rematch() -> void:
	var w := await load_game(false)
	var game := d.main.game
	fulfil(w)
	await finish_turn()
	check(game.team == 1, "blue is operating the building")
	game.advance()
	await d.seconds(0.2)
	var result := {}
	game.match_ended.connect(func(r: Dictionary) -> void: result.merge(r))
	for key in ["L0/column/00", "L0/column/01", "L0/column/02", "L0/column/10", "L0/column/11", "L0/column/12"]:
		remove_member(w, key)
	var t := 0.0
	while result.is_empty() and t < 90.0:
		await d.seconds(0.5)
		t += 0.5
	check(not result.is_empty() and result["loser"] == 1 and result["winner"] == 0, "blue loses, red wins (%.0f s)" % t)
	check(d.main.menus.is_open(), "the report is on screen")
	var old := w
	d.main.menus.match_requested.emit()
	d.take_over()
	await d.seconds(0.5)
	var fresh := d.main.world
	check(fresh != old and d.main.game.phase == MatchController.Phase.PLANNING, "rematch starts straight away")
	check(fresh.standing_share() == 1.0 and d.main.game.ledger.totals == [0, 0], "with an intact building and a clean ledger")


func m07_sandbox() -> void:
	var w := await load_game(true)
	var game := d.main.game
	check(game.phase == MatchController.Phase.SANDBOX and game.can_act(), "sandbox starts without planning")
	d.worker().teleport(Vector3(0, 0.05, 13.0))
	for i in 3:
		d.worker().input.aim_valid = false
		d.worker().facing = Vector3.FORWARD.rotated(Vector3.UP, i * 0.5)
		await d.use("bomb")
	check(w.live_bombs() == 3 and game.equipment["bomb"] == -1, "charges are unlimited (%d placed)" % w.live_bombs())
	w.arm_bombs()
	while w.detonate_next():
		await d.seconds(0.3)
	check(w.live_bombs() == 0, "and go off on demand")
	for key in ["L0/column/00", "L0/column/01", "L0/column/02", "L0/column/10", "L0/column/11", "L0/column/12"]:
		if w.building.graph.find(key).is_intact():
			remove_member(w, key)
	await d.seconds(25.0)
	check(game.phase == MatchController.Phase.SANDBOX, "a collapse does not end practice")


func m08_tools() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	check(await d.climb_to(0) == 0, "worker walks in through the front door")
	await d.walk_to(Vector3(2.4, 0, 1.4))
	var target := d.nearest(["partition", "bearing"])
	var blows := await d.hammer(target)
	check(blows > 0, "hammer breaks %s in %d blows" % [target, blows])
	await d.seconds(0.6)
	d.worker().input.aim_valid = false
	d.worker().facing = Vector3.BACK
	await d.use("bomb")
	check(w.live_bombs() == 1 and game.equipment["bomb"] == 1, "planting a charge uses one up")
	d.worker().facing = Vector3.LEFT
	await d.use("ball")
	check(game.equipment["ball"] == 0, "bowling ball is thrown and used up")
	await d.use("ball")
	var balls := 0
	for b in w.building.loose:
		if b is PropBody and b.item == "ball":
			balls += 1
	check(balls == 1, "no second ball (%d on site)" % balls)


func m09_grab_and_carry() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var light: PropBody
	var fridge: PropBody
	for b in w.building.loose:
		if b is PropBody and b.mass < 30.0 and light == null and b.global_position.y < 2.0:
			light = b
		if b is PropBody and b.item == "fridge" and fridge == null:
			fridge = b
	for pair in [[light, "light object"], [fridge, "refrigerator"]]:
		var p: PropBody = pair[0]
		p.global_position = Vector3(0, p.size.y * 0.5 + 0.05, 18.0)
		p.linear_velocity = Vector3.ZERO
		worker.teleport(Vector3(0, 0.05, 18.0 + p.size.z * 0.5 + 0.6))
		worker.facing = Vector3.FORWARD
		await d.seconds(0.4)
		worker.input.grab = true
		await d.seconds(0.4)
		check(worker.carried == p, "%s (%d kg) can be grabbed" % [pair[1], int(p.mass)])
		await d.walk_to(Vector3(5, 0, 21), 12.0)
		check(p.global_position.distance_to(worker.global_position) < 3.4 and p.global_position.x > 2.0,
				"and moved (now at x %.1f)" % p.global_position.x)
		worker.input.grab = true
		await d.seconds(0.2)
		check(worker.carried == null, "and put down")
	check(w.building.graph.failures_total == 0, "moving furniture scores and breaks nothing")


func m11_scaffold() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var l: Dictionary = worker.ladders[0]
	for goal in [6.0, 18.0]:
		worker.teleport(l["foot"] + (l["out"] as Vector3) * 0.5 + Vector3(0, 0.05, 0))
		await d.seconds(0.3)
		worker.input.jump = true
		await d.seconds(0.2)
		var t := 0.0
		while worker.global_position.y < goal + 0.15 and t < 14.0:
			worker.input.move = -(l["out"] as Vector3)
			await d.frames(6)
			t += 0.1
		worker.input.move = Vector3.ZERO
		worker.input.jump = true
		await d.seconds(1.0)
		var p := worker.global_position
		check(absf(p.y - goal) < 0.3 and worker.state == Worker.State.NORMAL,
				"scaffold ladder reaches floor %d without the stairs (stands at %s)" % [int(goal / 6.0) + 1, p.snapped(Vector3.ONE * 0.1)])
	# From the platform, the way in is through the wall.
	var before := worker.global_position
	await d.walk_to(Vector3(-13.6, 0, 3.4), 3.0)
	check(await d.hammer("L3/wall_west/2") > 0, "the wall beside it can be broken from there")
	await d.seconds(1.5)
	await d.walk_to(Vector3(-9.4, 0, 3.4), 5.0)
	check(w.building.blueprint.footprint.has_point(Vector2(worker.global_position.x, worker.global_position.z)),
			"and leads inside (from %s to %s)" % [before.snapped(Vector3.ONE * 0.1), worker.global_position.snapped(Vector3.ONE * 0.1)])


func m10_early_finish() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	check(game.ledger.is_met(), "quota met (%d of %d)" % [game.ledger.progress(), game.ledger.quota])
	game.advance()
	await d.seconds(0.1)
	check(game.phase == MatchController.Phase.EVACUATION, "team can clock out early")


# --- Milestone 2 ---------------------------------------------------------------------------------

func p01_height_value() -> void:
	var w := await load_game(true)
	var g := w.building.graph
	check(w.building.blueprint.storeys == 8 and is_equal_approx(w.building.blueprint.roof_height(), 48.0),
			"eight storeys, %.0f m to the roof" % w.building.blueprint.roof_height())
	var values := PackedInt32Array()
	for level in 8:
		values.append(g.find("L%d/wall_south/0" % level).value)
	var falling := true
	for i in 7:
		falling = falling and values[i + 1] < values[i]
	check(falling, "the same wall is worth less on every higher floor %s" % values)
	var low := 0
	var high := 0
	for b in w.building.loose:
		if b is PropBody and b.item == "bathtub":
			if b.global_position.y < 12.0:
				low = b.value
			elif b.global_position.y > 36.0:
				high = b.value
	check(low > high and high > 0, "so is furniture (bathtub %d low, %d high)" % [low, high])


func p02_jack() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var g := w.building.graph
	worker.teleport(Vector3(-2.0, 0.05, 0.9))
	worker.facing = Vector3.BACK
	await d.seconds(0.4)
	var spot := w.support_spot(worker, "jack")
	check(not spot.has("why"), "there is room for a jack (%s)" % spot.get("why", "%.1f m" % spot.get("height", 0.0)))
	var count := g.members.size()
	await d.use("jack")
	check(g.members.size() == count + 1, "a jack goes up between floor and ceiling")
	var jack := g.members[-1]
	var points := d.main.game.ledger.turn_points()
	await d.seconds(2.0)
	var push := 0.0
	for jid in jack.joint_ids:
		push = maxf(push, -g.joints[jid].axial)
	check(jack.is_intact() and push > 100.0, "and takes load (%.0f kN)" % push)
	w.building.damage_member(jack.id, 9999.0, jack.rest.origin)
	check(d.main.game.ledger.turn_points() == points, "destroying your own jack scores nothing")
	# A lost column, and a jack in its place.
	var gone := g.find("L0/column/11")
	w.building.damage_member(gone.id, 99999.0, gone.rest.origin)
	g.solve_now()
	var before := g.max_strain()
	worker.teleport(Vector3(gone.rest.origin.x + 1.4, 0.05, gone.rest.origin.z + 1.4))
	worker.facing = Vector3(-1, 0, -1).normalized()
	await d.seconds(0.1)
	var under := w.support_spot(worker, "jack")
	check(under.get("ceiling", -1) == g.find("L1/column/11").id, "a jack snaps under a column that lost its footing (%s)" % under.get("why", "yes"))
	await d.use("jack")
	g.solve_now()
	check(g.max_strain() < before * 0.75, "and takes over its load (strain %.2f to %.2f)" % [before, g.max_strain()])


func p03_brace_and_furniture() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var g := w.building.graph
	var table := PropBody.create("table")
	table.position = Vector3(0.4, table.size.y * 0.5 + 0.02, -2.2)
	w.building.add_loose(table)
	await d.seconds(1.0)
	worker.teleport(table.global_position + Vector3(-table.size.x * 0.5 - 0.6, -table.size.y * 0.5 + 0.05, 0))
	worker.facing = Vector3.RIGHT
	await d.seconds(0.3)
	worker.input.aim_valid = true
	worker.input.aim_body = table
	worker.input.aim_point = table.global_position + Vector3(-0.5, table.size.y * 0.5, 0)
	var spot := w.support_spot(worker, "brace")
	check(spot.get("base") == table, "a prop can stand on a table (%s)" % spot.get("why", "yes"))
	await d.use("brace")
	var brace := g.members[-1]
	check(brace.kind == "brace" and brace.is_intact() and table.freeze, "furniture becomes part of the support")
	w.building.damage_loose(table, 9999.0, table.global_position)
	await d.seconds(0.6)
	check(not brace.is_intact(), "and when the table goes, so does the prop")


func p04_straps() -> void:
	var w := await load_game(true)
	var g := w.building.graph
	var m := g.find("L0/column/11")
	w.building.damage_member(m.id, m.max_hp * 0.7, m.rest.origin)
	g.solve_now()
	var before := m.strain
	var worker := d.worker()
	worker.teleport(Vector3(m.rest.origin.x, 0.05, m.rest.origin.z + 1.5))
	await d.seconds(0.2)
	d.aim(w.building.body_of(m.id), worker.chest())
	await d.use("strap")
	g.solve_now()
	check(m.reinforced and m.hp > 100.0, "straps repair a cracked column")
	check(m.strain < before * 0.8, "and make it stronger (strain %.2f to %.2f)" % [before, m.strain])
	check(not w.building.reinforce_member(m.id, 1.6), "but only once")


func _car(w: GameWorld, kind: String) -> Elevator:
	for l in w.lifts:
		if l.kind == kind:
			return l
	return null


func p05_elevator() -> void:
	var w := await load_game(true)
	d.main.game.mate.dismiss()
	var worker := d.worker()
	var car := _car(w, "elevator")
	var inside := car.global_position - car.out * 3.0
	car.go_to(3)
	await d.seconds(6.0)
	check(absf(car.global_position.y - 18.0) < 0.05, "the car drives to floor 4")
	worker.teleport(Vector3(inside.x, 0.05, inside.z))
	await d.seconds(0.3)
	worker.input.interact = true
	await d.seconds(6.0)
	check(absf(car.global_position.y) < 0.05, "the call button brings it down")
	await d.walk_to(Vector3(car.global_position.x, 0, car.global_position.z), 4.0)
	check(worker.lift == car, "the worker steps in (at %s)" % worker.global_position.snapped(Vector3.ONE * 0.1))
	for i in 4:
		worker.input.jump = true
		await d.seconds(0.1)
	await d.seconds(7.0)
	check(absf(worker.global_position.y - 24.0) < 0.3 and worker.state == Worker.State.NORMAL, "and rides to floor 5 (y %.1f)" % worker.global_position.y)
	await d.walk_to(Vector3(inside.x - 1.0, 0, inside.z), 5.0)
	check(worker.global_position.x < 11.0 and worker.global_position.y > 23.5, "and walks out into the building (%s)" % worker.global_position.snapped(Vector3.ONE * 0.1))
	var cut := w.building.graph.members[car.masts[2]]
	w.building.damage_member(cut.id, 9999.0, cut.rest.origin)
	check(not car.go_to(0) and car.reachable(6), "without a mast section it cannot pass, but still serves the floors above")
	worker.teleport(Vector3(0, 0.05, 16.0))
	var under := w.building.graph.members[car.masts[4]]
	w.building.damage_member(under.id, 9999.0, under.rest.origin)
	await d.seconds(0.5)
	check(car.broken, "a car whose own mast is destroyed falls")


func p06_goods_hoist() -> void:
	var w := await load_game(true)
	d.main.game.mate.dismiss()
	var worker := d.worker()
	var car := _car(w, "hoist")
	worker.teleport(car.global_position + Vector3(0, 0.05, 0))
	await d.seconds(0.3)
	for i in 8:
		worker.input.jump = true
		await d.seconds(0.1)
	await d.seconds(17.0)
	check(absf(worker.global_position.y - 48.0) < 0.3, "the goods hoist reaches the roof (y %.1f)" % worker.global_position.y)
	await d.walk_to(Vector3(car.global_position.x, 0, 6.0), 4.0)
	check(worker.global_position.z < 8.0 and worker.global_position.y > 47.5, "and there is a gap in the parapet (%s)" % worker.global_position.snapped(Vector3.ONE * 0.1))
	check(car.masts.is_empty(), "it does not depend on the building")
	worker.teleport(Vector3(0, 0.05, 15.6))
	check(await d.ride_to(3) == 3, "from the yard through the gate, up and in at floor 4 (%s)" % worker.global_position.snapped(Vector3.ONE * 0.1))


func p14_assistance() -> void:
	var w := await load_game(true)
	var first := w.drop_spot(0)
	check(is_equal_approx(roundf(first.y), 48.0), "corporate assistance aims at the roof (%s)" % first.snapped(Vector3.ONE * 0.1))
	var gone := 0
	for m in w.building.graph.members:
		if m.kind == "slab" and m.level == 8 and Vector2(m.rest.origin.x - first.x, m.rest.origin.z - first.z).length() < 0.1:
			w.building.damage_member(m.id, 9999.0, m.rest.origin)
			gone += 1
	check(gone == 1 and w.drop_spot(0).distance_to(first) > 1.0, "and never at a hole it already made")
	var worth: Array[int] = []
	for i in 3:
		var at := w.drop_spot(1)
		w.mark_drop(at, 1.0)
		var before := w.building.graph.standing_value()
		w.drop_weight(Vector3(at.x, 82.0, at.z), 4.0)
		await d.seconds(6.0)
		worth.append(before - w.building.graph.standing_value())
	check(worth.min() > 100, "every weight does damage %s" % [worth])
	check(w.building.loose.filter(func(b: LooseBody) -> bool: return b.crushing).size() == 1, "and the old one is collected")


func p07_drainpipe() -> void:
	var w := await load_game(true)
	d.main.game.mate.dismiss()
	var worker := d.worker()
	var pipe: Dictionary = {}
	for l: Dictionary in w.ladders:
		if l.has("sections") and (l["out"] as Vector3).z > 0.0:
			pipe = l
	worker.teleport((pipe["foot"] as Vector3) + (pipe["out"] as Vector3) * 0.4 + Vector3(0, 0.05, 0))
	await d.seconds(0.3)
	worker.input.jump = true
	await d.seconds(0.2)
	check(worker.state == Worker.State.CLIMBING, "workers can climb a drainpipe")
	var t := 0.0
	while worker.global_position.y < 9.0 and t < 8.0:
		worker.input.move = -(pipe["out"] as Vector3)
		await d.seconds(0.1)
		t += 0.1
	check(worker.global_position.y > 8.5, "up along the facade (y %.1f)" % worker.global_position.y)
	worker.input.move = Vector3.ZERO
	var column := w.building.graph.members[(pipe["sections"] as PackedInt32Array)[1]]
	w.building.damage_member(column.id, 9999.0, column.rest.origin)
	await d.seconds(0.4)
	check(worker.state != Worker.State.CLIMBING, "a section knocked off the wall drops its climber")
	await d.seconds(4.0)
	check(worker.global_position.y < 2.0, "all the way (y %.1f)" % worker.global_position.y)


func p08_hanging() -> void:
	var w := await load_game(true)
	d.main.game.mate.dismiss()
	var worker := d.worker()
	# The scaffold platform has an open edge towards the building.
	worker.teleport(Vector3(-13.4, 6.1, 1.8))
	await d.seconds(0.3)
	worker.input.climb_down = true
	worker.input.move = Vector3.RIGHT
	await d.seconds(0.4)
	worker.input.climb_down = false
	worker.input.move = Vector3.ZERO
	await d.seconds(0.5)
	check(worker.state == Worker.State.HANGING, "climbing down over an edge ends hanging from it (%s at %s)" % [
			Worker.State.keys()[worker.state], worker.global_position.snapped(Vector3.ONE * 0.1)])
	var z := worker.global_position.z
	worker.input.move = Vector3.FORWARD
	await d.seconds(0.6)
	check(worker.state == Worker.State.HANGING and worker.global_position.z < z - 0.5, "hand over hand along the edge")
	worker.input.move = Vector3.LEFT
	await d.seconds(1.2)
	worker.input.move = Vector3.ZERO
	check(worker.state == Worker.State.NORMAL and absf(worker.global_position.y - 6.0) < 0.2, "and back up (y %.1f)" % worker.global_position.y)
	check(w.building.graph.failures_total == 0, "without breaking anything")


func p09_ragdoll() -> void:
	var w := await load_game(true)
	d.main.game.mate.dismiss()
	var worker := d.worker()
	worker.teleport(Vector3(0, 0.05, 17.0))
	await d.seconds(0.2)
	worker.knock(Vector3(4.0, 5.0, 0), 1.0)
	await d.seconds(0.3)
	var doll := worker.ragdoll()
	check(doll != null and doll.parts.size() == 6, "a hit turns the worker into a ragdoll")
	var spread := 0.0
	for id: String in doll.parts:
		spread = maxf(spread, (doll.parts[id] as Node3D).global_position.distance_to(doll.torso.global_position))
	check(spread < 1.3, "whose parts stay attached (%.2f m)" % spread)
	await d.seconds(6.0)
	check(worker.state == Worker.State.NORMAL and worker.is_on_floor(), "and who gets back up (%s)" % Worker.State.keys()[worker.state])
	worker.teleport(Vector3(0, 9.0, 17.0))
	await d.seconds(1.3)
	check(worker.is_down(), "falling from the second floor hurts")
	await d.seconds(8.0)
	check(worker.state == Worker.State.NORMAL, "but not for long")


func _place_prop(w: GameWorld, id: String, at: Vector3) -> PropBody:
	var p := PropBody.create(id)
	p.position = at + Vector3(0, p.size.y * 0.5 + 0.03, 0)
	w.building.add_loose(p)
	return p


func p10_hands_and_help() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var sofa := _place_prop(w, "sofa", Vector3(6, 0, 18))
	worker.teleport(Vector3(6, 0.05, 18 + sofa.size.z * 0.5 + 0.6))
	worker.facing = Vector3.FORWARD
	d.main.game.mate.dismiss()
	await d.seconds(0.5)
	worker.input.grab = true
	await d.seconds(1.0)
	check(worker.carried == sofa and sofa.mass > Worker.lift_limit(sofa) and sofa.global_position.y < sofa.size.y * 0.6,
			"a sofa (%d kg) is too heavy for one worker to lift" % sofa.mass)
	d.main.game.mate.call_over(worker)
	await d.seconds(5.0)
	check(sofa.helpers.size() == 1, "the colleague takes the other end")
	check(sofa.global_position.y > sofa.size.y * 0.5 + 0.2, "together they lift it (%.2f m off the ground)" % (sofa.global_position.y - sofa.size.y * 0.5))
	var from := sofa.global_position
	await d.walk_to(Vector3(-3, 0, 19), 10.0)
	check(sofa.helpers.size() == 1 and sofa.global_position.distance_to(from) > 4.0, "and carry it %.1f m" % sofa.global_position.distance_to(from))
	worker.input.grab = true
	await d.seconds(0.5)
	check(worker.carried == null and sofa.helpers.is_empty() and sofa.carrier == null, "both let go together")


func p11_throwing() -> void:
	var w := await load_game(true)
	d.main.game.mate.dismiss()
	var worker := d.worker()
	var reach := []
	for hold in [0.05, 1.0]:
		var chair := _place_prop(w, "chair", Vector3(-6, 0, 18))
		worker.teleport(Vector3(-6 - chair.size.x * 0.5 - 0.5, 0.05, 18))
		worker.facing = Vector3.RIGHT
		worker.input.aim_valid = false
		await d.seconds(0.4)
		worker.input.grab = true
		await d.seconds(0.6)
		worker.input.use = true
		await d.seconds(hold)
		worker.input.use = false
		await d.seconds(2.5)
		reach.append(chair.global_position.x + 6.0 if is_instance_valid(chair) else 99.0)
		if is_instance_valid(chair) and chair.building:
			w.building.remove_loose(chair)
	check(reach[0] > 0.8 and reach[1] > reach[0] * 1.5, "holding the button longer throws farther (%.1f m, then %.1f m)" % reach)


func p12_body_weight() -> void:
	var w := await load_game(true)
	check(w.workers[0].weight_kg() != w.workers[1].weight_kg(), "workers differ in weight (%d and %d kg)" % [
			w.workers[0].weight_kg(), w.workers[1].weight_kg()])
	var g := w.building.graph
	var m := g.find("L2/slab/21")
	w.building.damage_member(m.id, m.max_hp * 0.82, m.rest.origin)
	g.solve_now()
	var before := m.creep
	var strain := m.strain
	w.building.jolt(m, 60.0)
	check(m.creep > before if strain > 0.85 else is_equal_approx(m.creep, before), "a hard landing hurts a floor near its limit (strain %.2f)" % strain)
	var sound := g.find("L1/slab/01")
	w.building.jolt(sound, 60.0)
	check(sound.creep == 0.0, "a sound floor does not care")


func p13_colleague() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var mate := d.main.game.mate.worker
	check(mate != null and mate.team == worker.team and not mate.controlled, "the colleague is on site")
	await d.climb_to(1)
	await d.seconds(5.0)
	var gap := mate.global_position.distance_to(worker.global_position)
	check(gap < 5.0, "and follows up the stairs (%.1f m behind)" % gap)
	d.main.game.toggle_mate()
	await d.walk_to(Vector3(-2, 0, 5), 4.0)
	check(not d.main.game.mate.following, "until sent on a break")
