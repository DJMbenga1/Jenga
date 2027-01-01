extends SceneTree
## Automated tests: the fifteen structural cases from the design document, then rules and match flow
## in the real game scene. Exit code is the number of failed checks.
## godot --headless --fixed-fps 60 --path . -s res://tests/run_tests.gd [-- filter]

var d: TestDriver
var passed: int = 0
var failed: int = 0
var filter: String = ""
var about_residents: bool = false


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
			p08_hanging, p09_ragdoll, p10_hands_and_help, p11_throwing, p12_body_weight, p13_colleague, p14_assistance,
			q01_view, q02_crane_cab, q03_crane_power, q04_crane_leaving, q05_drill, q06_barrels, q07_rocket,
			q08_mortar, q09_rebuild, q10_tower, q11_assistance_kinds, q12_assistance_levels,
			r01_crew, r02_toolbox, r03_swap, r04_winch, r05_thumper, r06_gas_and_big, r07_cushion, r08_recoil,
			r09_forklift, r10_digger, r11_vehicle_rules, r12_crane_guides, r13_shocks, r14_supports_let_go,
			t01_fuse, t02_no_steering_while_down, t03_forward_is_forward, t04_settling_limit, t05_camera_finds_damage, t06_ways_up,
			u01_debris_hits, u02_materials, u03_shelter, u04_contents, u05_extinguisher, u06_surge, u07_leaning_and_bracing, u08_swaying,
			u09_never_solves_loose_parts, u10_comes_all_the_way_down,
			v01_kits, v02_long_box, v03_operators_only, v04_mending, v05_section, v06_foam, v07_turbo, v08_gasoline,
			v09_loose_ball, v10_ball_target, v11_crane_turbo, w01_blueprint, w02_blueprint_place,
			x01_trades, x02_boxes, x03_javelin, x04_bouncy_ball, x05_ladder, x06_harness, x07_steel_beams, x08_excavator, x09_laser,
			y01_tiles, y02_overhang, y03_heap_on_a_floor, y04_clumps, y05_next_door, y06_punched_through, y07_mended_tiles, y08_shared_work,
			z01_pipes, z02_gas, z03_fire_and_water, z04_water_and_people,
			a01_residents, a02_pushing, a03_running_into_them, a04_doorway, a05_borrowing, a06_borrowing_a_vehicle, a07_next_turn, a08_no_wake]:
		if filter == "" or test.get_method().contains(filter):
			print("\n" + test.get_method())
			about_residents = test.get_method().begins_with("a0")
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
	d.main.world.protests.stay_away = not about_residents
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
	# At the foot of the wall, away from its window, which would count for itself.
	w.building.damage_member(m.id, m.max_hp * 0.2, m.rest * Vector3(-m.size.x * 0.45, -m.size.y * 0.45, 0))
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
	check(game.ledger.turn_points() == 0 and game.equipment["bomb"] == Tuning.equipment("bomb")["count"], "fresh quota and equipment")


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
	var took := await d.drill(target)
	check(took > 0.0, "the jackhammer breaks %s in %.1f s" % [target, took])
	await d.seconds(0.6)
	d.worker().input.aim_valid = false
	d.worker().facing = Vector3.BACK
	await d.use("bomb")
	check(w.live_bombs() == 1 and game.equipment["bomb"] == Tuning.equipment("bomb")["count"] - 1, "planting a charge uses one up")
	d.worker().facing = Vector3.LEFT
	await d.use("ball")
	check(game.equipment["ball"] == Tuning.equipment("ball")["count"] - 1, "bowling ball is thrown and used up")
	for i in 3:
		# (Rubble from the wall may have knocked them over.)
		for k in 300:
			if d.worker().state == Worker.State.NORMAL and game.can_act():
				break
			await physics_frame
		await d.use("ball")
		await d.seconds(0.4)
	var balls := 0
	for b in w.building.loose:
		if b is PropBody and b.item == "ball":
			balls += 1
	check(balls <= Tuning.equipment("ball")["count"] and game.equipment["ball"] == 0, "no more balls than the crate holds (%d on site)" % balls)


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
	check(await d.drill("L3/wall_west/2") > 0.0, "the wall beside it can be broken from there")
	await d.seconds(1.5)
	for i in 3:
		if await d.walk_to(Vector3(-9.4, 0, 3.4), 3.0):
			break
		worker.input.jump = true  # Over the bricks that fell this way.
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
	check(not g.has_overload(), "without breaking the floor it holds up (strain %.2f)" % g.max_strain())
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
	d.main.game.dismiss_mates()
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
	d.main.game.dismiss_mates()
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
	w.collect_company_property()
	check(w.building.loose.filter(func(b: LooseBody) -> bool: return b.company).is_empty(), "and all of it is collected")


func p07_drainpipe() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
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
	d.main.game.dismiss_mates()
	var worker := d.worker()
	# A floor without its outer wall ends in an open edge.
	var wall := w.building.graph.find("L1/wall_south/2")
	w.building.damage_member(wall.id, 9999.0, wall.rest.origin, Vector3(0, 0, 9))
	await d.seconds(2.0)
	# Its bricks and window may lie or stand right there, and so may the sofa.
	for body: LooseBody in w.building.loose.duplicate():
		if not body is Vehicle:
			w.building.remove_loose(body)
	worker.teleport(Vector3(wall.rest.origin.x, 6.1, 8.9))
	await d.seconds(0.3)
	worker.input.climb_down = true
	worker.input.move = Vector3.BACK
	await d.seconds(0.4)
	worker.input.climb_down = false
	worker.input.move = Vector3.ZERO
	await d.seconds(0.5)
	check(worker.state == Worker.State.HANGING, "climbing down over an edge ends hanging from it (%s at %s)" % [
			Worker.State.keys()[worker.state], worker.global_position.snapped(Vector3.ONE * 0.1)])
	var x := worker.global_position.x
	worker.input.move = Vector3.RIGHT
	await d.seconds(0.6)
	check(worker.state == Worker.State.HANGING and worker.global_position.x > x + 0.5, "hand over hand along the edge")
	worker.input.move = Vector3.FORWARD
	await d.seconds(1.2)
	worker.input.move = Vector3.ZERO
	check(worker.state == Worker.State.NORMAL and absf(worker.global_position.y - 6.0) < 0.2, "and back up (y %.1f)" % worker.global_position.y)
	check(w.building.graph.failures_total == 0, "without breaking anything")


func p09_ragdoll() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var worker := d.worker()
	worker.teleport(Vector3(0, 0.05, 17.0))
	await d.seconds(0.2)
	worker.knock(Vector3(4.0, 5.0, 0), 1.0)
	await d.seconds(0.3)
	var doll := worker.ragdoll()
	check(doll != null and doll.parts.size() == 11, "a hit turns the worker into a ragdoll")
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
	d.main.game.dismiss_mates()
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
	d.main.game.dismiss_mates()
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

# --- More destruction, more support --------------------------------------------------------------

func q01_view() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var worker := d.worker()
	var cut := d.main.cutaway
	var bp := w.building.blueprint
	var above := w.workers[1]
	above.teleport(Vector3(-7.0, 24.05, 4.0))
	worker.teleport(Vector3(2.6, 12.05, 1.4))
	await d.seconds(2.0)
	var tops := 2 * bp.height + bp.height - bp.slab_t - bp.beam_d
	var wrong := ""
	for m in w.building.graph.members:
		var mesh := w.building.body_of(m.id).mesh
		var left_out := not mesh.visible or mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if m.kind in ["slab", "beam"] and left_out != (m.rest.origin.y > tops):
			wrong = m.key
		if m.kind in ["wall", "partition", "column"] and m.level <= 2 and left_out:
			wrong = m.key
	check(wrong == "", "the roof is off floor 3 with everything above it, and nothing else is %s" % wrong)
	check(cut.is_visible_at(Vector3(2.6, tops, 1.4)) and not cut.is_visible_at(Vector3(2.6, tops + 0.2, 1.4)), "the walls keep their full height")
	check(worker.visual.visible and not above.visual.visible, "somebody two floors up went with their floor")
	check(absf(rad_to_deg(d.main.camera._pitch) - 58.0) < 1.0, "the camera looks down more")
	var before := cut._cut
	var moved := 0.0
	for x in [6.0, 0.0, -6.0]:
		worker.teleport(Vector3(x, 12.05, 3.0))
		for i in 20:
			await d.seconds(0.05)
			moved = maxf(moved, absf(cut._cut - before))
	check(moved == 0.0, "nothing changes from room to room")
	d.main.steep_indoors = false
	await d.seconds(1.5)
	check(absf(rad_to_deg(d.main.camera._pitch) - 38.0) < 1.0 and cut.is_open(), "or stays at its usual angle, with the roof off all the same")
	d.main.steep_indoors = true
	worker.teleport(Vector3(0, 0.05, 20.0))
	await d.seconds(2.5)
	var missing := 0
	for m in w.building.graph.members:
		missing += int(m.is_intact() and w.building.body_of(m.id).mesh.has_meta("shadow"))
	check(missing == 0 and not cut._is_cut and above.visual.visible, "outside, the whole building is back")
	var plain := 0
	for o in w.workers:
		for skin: MeshInstance3D in o.visual._skins:
			plain += int(skin.material_overlay != WorkerVisual.silhouette(o.team))
	check(plain == 0, "everybody shows through walls in the colour of their company")
func board_crane(w: GameWorld) -> Worker:
	var worker := d.worker()
	d.main.game.dismiss_mates()
	worker.set_role("operator")
	worker.teleport(WreckingCrane.CAB + Vector3(-2.0, 0.05, 0))
	await d.seconds(0.3)
	worker.input.interact = true
	await d.seconds(0.6)
	return worker


func q02_crane_cab() -> void:
	var w := await load_game(false)
	d.main.game.advance()
	await d.seconds(0.2)
	var worker := await board_crane(w)
	check(worker.state == Worker.State.OPERATING and w.crane.pilot == worker, "a worker climbs into the cab")
	check(w.crane.ball.mass >= 50000.0, "the ball is big (%d t)" % roundi(w.crane.ball.mass / 1000.0))
	var from := w.crane.view.global_position
	worker.input.move = Vector3.LEFT
	await d.seconds(0.5)
	var early := w.crane.view.global_position.distance_to(from)
	await d.seconds(1.5)
	check(early < 1.0 and w.crane.view.global_position.distance_to(from) > 5.0, "it is slow to get going (%.1f m, then %.1f m)" % [
			early, w.crane.view.global_position.distance_to(from)])
	worker.input.move = Vector3.ZERO
	var before := w.crane.ball.global_position
	await d.seconds(1.2)
	check(w.crane.ball.global_position.distance_to(before) > 1.0, "and the ball swings on after the controls are released")
	check(d.main.game.equipment["crane"] < Tuning.equipment("crane")["count"], "the engine uses up its time (%d left)" % d.main.game.equipment["crane"])
	worker.input.interact = true
	await d.seconds(0.3)
	check(worker.state == Worker.State.NORMAL and w.crane.pilot == null, "and the worker climbs out again")


## Sends the ball against the east side at `speed`. Returns the value destroyed.
func strike(speed: float) -> Array:
	var w := await load_game(true)
	await board_crane(w)
	var c := w.crane
	var value := w.building.graph.standing_value()
	c._trolley = Vector3(12.0 + 2.2 + 1.5, 0, -4.0)
	c._speed = Vector3.ZERO
	c._rope = WreckingCrane.TALL - 9.0
	c.ball.global_position = Vector3(c._trolley.x, 9.0, -4.0)
	c.ball.linear_velocity = Vector3(-speed, 0, 0)
	await d.seconds(2.0)
	d.worker().input.interact = true
	await settle(w, 50.0)
	return [value - w.building.graph.standing_value(), w]


func q03_crane_power() -> void:
	var nick: Array = await strike(5.0)
	check(nick[0] < 700 and nick[1].duck_height_ratio() > 0.95, "a gentle touch only nicks the building (%d)" % nick[0])
	var hit: Array = await strike(13.0)
	check(hit[0] > 500 and hit[0] > nick[0] * 2, "a full swing goes right in (%d)" % hit[0])


func q04_crane_leaving() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	var worker := await board_crane(w)
	worker.input.move = Vector3.LEFT
	await d.seconds(2.0)
	var t := await finish_turn()
	check(game.turn_index == 1 and worker.state != Worker.State.OPERATING, "the turn ends although somebody was still in the cab (%.0f s)" % t)
	check(w.crane.pilot == null and w.building.incoming == 0, "the crane is free for the next team")
	await d.seconds(12.0)
	check(w.crane.ball.global_position.x > 20.0 and w.crane.ball.collision_mask == 0, "and parks beside the site (%s)" % w.crane.ball.global_position.snapped(Vector3.ONE))


func q05_drill() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	var m := w.building.graph.find("L0/column/11")
	var worker := d.worker()
	worker.teleport(Vector3(m.rest.origin.x, 0.05, m.rest.origin.z + 1.4))
	await d.seconds(0.3)
	var took := await d.drill("L0/column/11")
	check(took > 0.8, "the jackhammer eats through a column in %.1f s" % took)
	check(game.equipment["drill"] == -1, "and never runs dry")
	worker.teleport(Vector3(0, 0.05, 18))
	await d.use("drill")
	if worker.engine != "drill":
		print("  (state %d, tool %s, at %s, phase %d, %.0f s left)" % [worker.state, worker.input.tool_id, worker.global_position, game.phase, game.time_left])
	check(worker.engine == "drill", "it keeps running after the button is let go")
	var from := worker.global_position
	await d.seconds(1.0)
	check(worker.global_position.distance_to(from) > 0.4, "and drags its operator about (%.1f m)" % worker.global_position.distance_to(from))
	await d.click(1)
	check(worker.engine == "drill", "one click does not stop it")
	await d.click(4)
	check(worker.engine == "", "a few quick ones do")
	await d.seconds(0.6)
	await d.use("saw")
	await d.seconds(7.5)
	check(worker.engine == "" and w.building.loose.any(func(b: LooseBody) -> bool: return b is RunawayTool), "left alone, a saw throws its operator and runs off")
	check(int(game.equipment["saw"]) < int(Tuning.equipment("saw")["count"]), "using up running time (%d left)" % game.equipment["saw"])
	await d.seconds(13.0)
	check(w.building.incoming == 0, "and calms down in the end")

func q06_barrels() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var blasts := [0]
	w.building.exploded.connect(func(_a: Vector3, _r: float) -> void: blasts[0] += 1)
	var barrels: Array[PropBody] = []
	for i in 3:
		var p := PropBody.barrel()
		p.position = Vector3(-6.0 + i * 3.0, p.size.y * 0.5 + 0.05, 18.0)
		w.building.add_loose(p)
		barrels.append(p)
	d.worker().teleport(Vector3(10, 0.05, 24))
	await d.seconds(3.0)
	check(blasts[0] == 0, "barrels left alone do nothing")
	w.building.damage_loose(barrels[0], 9999.0, barrels[0].global_position)
	await d.seconds(2.0)
	check(blasts[0] == 3, "one barrel sets off the next (%d explosions)" % blasts[0])
	check(w.building.incoming == 0, "and nothing stays pending")


func q07_rocket() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var worker := d.worker()
	worker.teleport(Vector3(-4, 0.05, 20))
	await d.seconds(0.3)
	var m := w.building.graph.find("L3/wall_south/1")
	var i := worker.input
	i.aim_valid = true
	i.aim_body = w.building.body_of(m.id)
	i.aim_point = m.rest.origin
	i.aim_normal = Vector3.BACK
	var before := w.building.graph.standing_value()
	await d.use("rocket")
	await d.seconds(2.5)
	check(before - w.building.graph.standing_value() > 100, "a rocket from the yard opens floor 4 (%d)" % (before - w.building.graph.standing_value()))
	check(w.building.incoming == 0, "and is gone afterwards")
	i.aim_point = worker.global_position + Vector3(0, 50, 5)
	await d.use("rocket")
	await d.seconds(9.0)
	check(w.building.incoming == 0, "one fired at the sky does not hold up the turn")


func q08_mortar() -> void:
	var w := await load_game(true)
	var m := w.building.graph.find("L0/column/11")
	w.building.damage_member(m.id, m.max_hp * 0.8, m.rest.origin)
	var worker := d.worker()
	worker.teleport(Vector3(m.rest.origin.x, 0.05, m.rest.origin.z + 1.5))
	await d.seconds(0.2)
	w.building.graph.solve_now()
	var strain := m.strain
	d.aim(w.building.body_of(m.id), worker.chest())
	await d.use("mender")
	for k in 240:
		if is_equal_approx(m.hp, m.max_hp):
			break
		d.aim(w.building.body_of(m.id), worker.chest())
		await physics_frame
	worker.stop_engine()
	w.building.graph.solve_now()
	check(is_equal_approx(m.hp, m.max_hp) and m.strain < strain, "the mending cannon makes a cracked column whole (strain %.2f to %.2f)" % [strain, m.strain])
	check(not w.building.repair_member(w.building.graph.find("L5/column/00").id), "a sound column needs none")


func q09_rebuild() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var g := w.building.graph
	var gone := g.find("L0/column/11")
	g.solve_now()
	var sound := g.max_strain()
	w.building.damage_member(gone.id, 99999.0, gone.rest.origin)
	g.solve_now()
	var hurt := g.max_strain()
	var worker := d.worker()
	worker.teleport(Vector3(gone.rest.origin.x, 0.05, gone.rest.origin.z + 1.6))
	worker.facing = Vector3.FORWARD
	await d.seconds(0.5)
	worker.input.aim_valid = false
	var spot := w.section_spot(worker)
	check(gone.id in spot.get("lost", []), "a lost column can be replaced (%s)" % spot.get("why", "yes"))
	await d.use("rebuild")
	await d.seconds(2.0)
	g.solve_now()
	check(gone.replaced_by >= 0 and g.members[gone.replaced_by].is_intact(), "a bag of building puts it back")
	check(g.max_strain() < hurt and g.max_strain() < sound + 0.25, "and it carries (strain %.2f, %.2f without, %.2f before)" % [g.max_strain(), hurt, sound])
	var points := d.main.game.ledger.turn_points()
	var fresh := g.members[gone.replaced_by]
	w.building.damage_member(fresh.id, 99999.0, fresh.rest.origin)
	check(d.main.game.ledger.turn_points() == points, "tearing it down again scores nothing")
	await d.seconds(0.5)


func q10_tower() -> void:
	var w := await load_game(true)
	var worker := d.worker()
	var g := w.building.graph
	worker.teleport(Vector3(-2.0, 0.05, 0.9))
	worker.facing = Vector3.BACK
	await d.seconds(0.4)
	var spot := w.support_spot(worker, "tower")
	check(not spot.has("why"), "there is room for a shoring tower (%s)" % spot.get("why", "yes"))
	await d.use("tower")
	var tower := g.members[-1]
	await d.seconds(2.0)
	check(tower.kind == "tower" and tower.is_intact(), "it stands")
	var jack := w.building.add_support("jack", spot["floor"], spot["ceiling"], (spot["foot"] as Vector3) + Vector3(1.6, 0, 0), spot["height"], null).member
	check(tower.max_hp > jack.max_hp, "and takes more than a jack (%d against %d hp)" % [tower.max_hp, jack.max_hp])


func q11_assistance_kinds() -> void:
	for kind: String in CorporateAssistance.data()["kinds"]:
		var w := await load_game(false)
		var game := d.main.game
		game.misses[0] = int(CorporateAssistance.data()["kinds"][kind]["level"]) - 1
		game.assistance.forced = kind
		game.advance()
		await d.seconds(0.2)
		var t := await finish_turn(150.0)
		check(game.turn_index == 1 and game.ledger.totals[0] > 50, "%s: %d points of damage, on to the next team after %.0f s" % [
				kind, game.ledger.totals[0], t])
		check(w.duck_height_ratio() > 0.45 and w.building.incoming == 0 and w.building.loose.all(func(b: LooseBody) -> bool: return not b.company),
				"  an intact building survives it and corporate takes its things home")


func q12_assistance_levels() -> void:
	var known := {}
	for miss in range(1, 5):
		var kinds := CorporateAssistance.kinds_at(miss)
		check(not kinds.is_empty() and kinds.all(func(k: String) -> bool: return not known.has(k)), "miss %d brings something new: %s" % [miss, ", ".join(kinds)])
		for k in kinds:
			known[k] = true
	check(known.size() == CorporateAssistance.data()["kinds"].size(), "every kind has its turn")
	var w := await load_game(false)
	var a := d.main.game.assistance
	var line := a.prepare(w, 6, 0)
	check(a.kinds.size() == 2 and a._growth > 1.0, "after that two arrive together, and larger (%s, x%.2f)" % [a.title(), a._growth])
	check(line.length() > 20, "announced as: %s" % line.replace("\n", " "))
	await d.seconds(0.2)


# --- Crews, crates, unruly tools and vehicles ----------------------------------------------------

func r01_crew() -> void:
	var w := await load_game(true)
	check(w.workers.size() == 6, "three workers per company")
	var bodies := {}
	for x in w.workers:
		bodies[x.look.body] = x.look.kg()
	check(bodies.size() == 6, "all with different bodies: %s" % ", ".join(bodies.keys()))
	var a := WorkerLook.roster(41, 6)
	var b := WorkerLook.roster(41, 6)
	var c := WorkerLook.roster(42, 6)
	var names := func(l: Array[WorkerLook]) -> String: return ",".join(l.map(func(x: WorkerLook) -> String: return x.body))
	check(names.call(a) == names.call(b) and names.call(a) != names.call(c), "the same seed gives the same crew, another seed another one")
	# Every body has to survive being thrown, and get up again.
	d.main.game.dismiss_mates()
	var worst := 0.0
	for id: String in WorkerLook.BODIES:
		var x := Worker.new()
		x.look = WorkerLook.new()
		x.look.body = id
		x.building = w.building
		x.position = Vector3(-2, 0.05, 20)
		w.add_child(x)
		await d.seconds(0.2)
		x.knock(Vector3(5, 7, 1), 1.0)
		for k in 60:
			await physics_frame
			if x.ragdoll() != null:
				for part: String in x.ragdoll().parts:
					worst = maxf(worst, (x.ragdoll().parts[part] as Node3D).global_position.distance_to(x.ragdoll().torso.global_position))
		await d.seconds(5.0)
		if x.state != Worker.State.NORMAL or not x.is_on_floor():
			check(false, "%s gets up again" % id)
		x.queue_free()
	check(worst < 1.9, "all eight bodies stay in one piece when thrown (%.2f m at most) and get up" % worst)


func r02_toolbox() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	check(x.role in Tuning.trades() and x.has_tool("drill"), "everybody turns up with a trade and a jackhammer (%s)" % x.role)
	x.set_role("fixer")
	var had := w.building.loose.size()
	x.input.tool_id = "big"
	x.input.use = true
	await d.seconds(0.2)
	x.input.use = false
	check(x.role == "fixer" and w.building.loose.size() == had, "a fixer cannot use a demolisher's bomb")
	var seen := {}
	for tool_id: String in Tuning.shared_tools():
		seen[tool_id] = true
	for id in w.toolbox.roles:
		for tool_id: String in Tuning.role_tools(id) + Tuning.box_tools(id):
			seen[tool_id] = true
			if not Tuning.file("equipment")["tools"].has(tool_id) or not tool_id in ToolArt.IDS:
				check(false, "%s exists" % tool_id)
	check(seen.size() == ToolArt.IDS.size(), "every tool is in a kit or in a box (%d)" % seen.size())


func r03_swap() -> void:
	var w := await load_game(true)
	var first := d.worker()
	first.set_role("fixer")
	d.main.game.switch_worker()
	await d.seconds(0.2)
	var second := d.worker()
	check(second != first and second.team == first.team and second.controlled and not first.controlled, "Tab plays the next member of the crew")
	check(d.main.camera.follow == second and w.viewer == second and d.main.player.worker == second, "and everything looks through them")
	d.main.game.switch_worker()
	d.main.game.switch_worker()
	check(d.worker() == first and first.role == "fixer", "after three it is the first again, trade and all")


func r04_winch() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	var g := w.building.graph
	var m := g.find("L0/wall_south/1")
	x.teleport(Vector3(m.rest.origin.x, 0.05, m.rest.origin.z + 6.0))
	await d.seconds(0.3)
	d.aim(w.building.body_of(m.id), x.chest())
	await d.use("winch")
	var t := 0.0
	while m.is_intact() and t < 5.0:
		await d.seconds(0.1)
		t += 0.1
	check(not m.is_intact(), "the winch tears out a wall from 6 m away in %.1f s" % t)
	await d.seconds(2.0)
	check(w.building.incoming == 0, "and lets go")
	var sofa := _place_prop(w, "chair", Vector3(-8, 0, 20))
	x.teleport(Vector3(0, 0.05, 20))
	await d.seconds(0.4)
	var from := sofa.global_position
	d.aim(sofa, x.chest())
	await d.use("winch")
	await d.seconds(1.5)
	check(not is_instance_valid(sofa) or sofa.building == null or sofa.global_position.distance_to(from) > 3.0, "furniture comes flying")


func r05_thumper() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(2.6, 6.05, 1.4))
	await d.seconds(0.3)
	var before := w.building.graph.standing_value()
	await d.use("thumper")
	await d.seconds(5.0)
	x.stop_engine()
	await d.seconds(2.0)
	check(w.building.graph.standing_value() < before, "the thumper breaks the floor under its operator (%d)" % (before - w.building.graph.standing_value()))
	check(x.body_position().y < 5.0, "who goes down with it (%.1f m)" % x.body_position().y)


func r06_gas_and_big() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var blasts := [0]
	w.building.exploded.connect(func(_a: Vector3, _r: float) -> void: blasts[0] += 1)
	var x := d.worker()
	# Clear of the parked vehicles.
	x.teleport(Vector3(0, 0.05, 20))
	await d.seconds(0.3)
	d.aim(w.building.body_of(w.building.graph.find("L0/wall_south/2").id), x.chest())
	await d.use("gas")
	var gas: LiveProp
	for b in w.building.loose:
		if b is LiveProp:
			gas = b
	var from := gas.global_position
	var far := 0.0
	for k in 330:
		await physics_frame
		if is_instance_valid(gas) and gas.building != null:
			far = maxf(far, gas.global_position.distance_to(from))
	check(far > 4.0, "a loose cylinder goes places (%.1f m)" % far)
	# (An extinguisher it has knocked off its wall may still be under way.)
	check(blasts[0] == 1 and (not is_instance_valid(gas) or gas.building == null), "and explodes (%d)" % blasts[0])
	x.teleport(Vector3(5.0, 0.05, 11.2))
	x.facing = Vector3.FORWARD
	x.input.aim_valid = false
	await d.seconds(0.3)
	var before := w.building.graph.standing_value()
	await d.use("big")
	x.teleport(Vector3(0, 0.05, 31))
	await d.seconds(5.0)
	check(blasts[0] == 1, "the big one takes its time")
	await d.seconds(7.0)
	check(before - w.building.graph.standing_value() > 1200, "and then takes a corner of the building (%d)" % (before - w.building.graph.standing_value()))


func r07_cushion() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(-4, 0.05, 20))
	x.facing = Vector3.RIGHT
	x.input.aim_valid = false
	await d.seconds(0.3)
	await d.use("cushion")
	var c: AirCushion
	for b in w.building.loose:
		if b is AirCushion:
			c = b
	check(c != null, "the airbag inflates")
	if c == null:
		return
	await d.seconds(0.6)
	x.teleport(c.global_position + Vector3(0, 9.0, 0))
	var down := false
	var top := 0.0
	var hit := false
	for k in 200:
		await physics_frame
		down = down or x.is_down()
		hit = hit or x.velocity.y > 1.0
		if hit:
			top = maxf(top, x.global_position.y)
	check(not down and top > 3.0, "it catches a fall from 9 m and throws the worker back up to %.1f m" % top)
	# A falling component on the bag does less to what is underneath.
	for i in 14:
		if is_instance_valid(c) and c.building != null:
			c.absorb(c.global_position, 300.0, Vector3.DOWN * 9.0)
	await d.seconds(0.5)
	check(not is_instance_valid(c) or c.building == null, "too much of that and it goes off")


func r08_recoil() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(-4, 0.05, 20))
	x.facing = Vector3.FORWARD
	await d.seconds(0.3)
	d.aim(w.building.body_of(w.building.graph.find("L3/wall_south/1").id), x.chest())
	d.equip("rocket")
	x.input.use = true
	await d.frames(3)
	x.input.use = false
	check(x.is_down(), "a rocket launcher throws both ways")
	await d.seconds(6.0)
	var m := w.building.graph.find("L0/column/11")
	x.teleport(Vector3(m.rest.origin.x, 0.05, m.rest.origin.z + 1.2))
	await d.seconds(0.3)
	d.aim(w.building.body_of(m.id), x.chest())
	await d.use("strap")
	check(not x.is_down(), "a strap waits a second")
	await d.seconds(0.9)
	check(x.is_down(), "and then the loose end finds whoever did not step back")


func _board(w: GameWorld, id: String) -> Vehicle:
	d.main.game.dismiss_mates()
	var v: Vehicle
	for each in w.vehicles:
		if each.tool_id == id:
			v = each
	d.worker().set_role("operator")
	d.worker().teleport(v.global_position + Vector3(2.0 if id == "forklift" else -1.7, 0.0, 0))
	await d.seconds(0.4)
	d.worker().input.grab = true
	await d.seconds(0.4)
	return v


func r09_forklift() -> void:
	var w := await load_game(true)
	await d.seconds(1.5)
	var rested := w.vehicles[0].sleeping and w.vehicles[1].sleeping
	check(rested, "parked vehicles are asleep")
	var v := await _board(w, "forklift")
	var x := d.worker()
	check(x.state == Worker.State.OPERATING and v.pilot == x, "F climbs into the forklift")
	var from := v.global_position
	x.input.drive = Vector2(0, -1)
	await d.seconds(2.5)
	x.input.drive = Vector2.ZERO
	check(v.global_position.distance_to(from) > 3.0 and v.global_basis.y.y > 0.8, "it drives %.1f m and stays on its wheels" % v.global_position.distance_to(from))
	var rolling := v.linear_velocity.length()
	await d.seconds(0.2)
	check(v.linear_velocity.length() > 0.5 or rolling < 1.0, "and does not stop on the spot")
	await d.seconds(3.0)
	var sofa := _place_prop(w, "sofa", v.tip() + v.heading() * 0.6 - Vector3(0, v.tip().y, 0))
	await d.seconds(0.4)
	await d.click(1)
	check(v.load == sofa, "the forks pick up a sofa")
	x.input.jump_held = true
	await d.seconds(2.0)
	x.input.jump_held = false
	check(is_instance_valid(sofa) and sofa.global_position.y > 2.0, "and lift it (%.1f m)" % sofa.global_position.y)
	await d.click(1)
	await d.seconds(0.2)
	check(v.load == null, "until it is flung off")
	x.input.grab = true
	await d.seconds(0.5)
	check(x.state == Worker.State.NORMAL and v.pilot == null, "F jumps off")


func r10_digger() -> void:
	var w := await load_game(true)
	var v := await _board(w, "digger")
	var x := d.worker()
	check(x.state == Worker.State.OPERATING, "F climbs into the drill tractor")
	var before := w.building.graph.standing_value()
	x.input.use = true
	x.input.drive = Vector2(0, 1)
	await d.seconds(6.0)
	var gained := before - w.building.graph.standing_value()
	check(gained > 60 and v.global_position.z < 6.0, "it drills its way into the building (%d, now %.0f m inside)" % [gained, 9.0 - v.global_position.z])
	x.input.use = false
	x.input.drive = Vector2.ZERO
	await d.frames(5)
	check(v.spin > 0.3 or x.state != Worker.State.OPERATING, "the drill runs on after the button is let go")
	await d.seconds(4.0)
	check(v.spin <= 0.0, "for a while")


func r11_vehicle_rules() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	# (Until nothing comes down on the driver any more.)
	await d.seconds(8.0)
	var v := await _board(w, "forklift")
	var x := d.worker()
	var fuel := int(game.equipment["forklift"])
	await d.seconds(2.0)
	var spent := fuel - int(game.equipment["forklift"])
	check(spent > 15 and spent < 24, "the engine burns fuel (%d in 2 s, %s)" % [spent, "at the wheel" if v.pilot == x else "thrown out"])
	x.input.drive = Vector2(0, 1)
	x.input.run = true
	await d.seconds(4.0)
	x.input.drive = Vector2.ZERO
	var t := await finish_turn()
	check(game.turn_index == 1, "a turn ends with the forklift wherever it is (%.0f s)" % t)
	check(v.global_position.distance_to(Vector3(-5.6, v.global_position.y, 14.4)) < 0.6 and v.pilot == null, "and the next team finds it parked")


func r12_crane_guides() -> void:
	var w := await load_game(true)
	await board_crane(w)
	var c := w.crane
	d.worker().input.climb_down = true
	await d.seconds(4.0)
	d.worker().input.climb_down = false
	await d.seconds(1.0)
	var rect := w.building.blueprint.footprint
	var at := c.ball.global_position
	var flat := Vector2(maxf(0.0, absf(at.x) - rect.end.x), maxf(0.0, absf(at.z) - rect.end.y)).length()
	# Balconies and the hoist mast stick out a little.
	check(c.clearance() < flat - 1.7 and c.clearance() > flat - 7.0, "it knows the distance to the wall (%.1f m, footprint %.1f m)" % [c.clearance(), flat - 2.2])
	check(c._mark.visible and c._path.size() > 3 and not c._target.visible, "hanging still, there is a ring below it and no target")
	d.worker().input.move = Vector3.LEFT
	await d.seconds(0.8)
	c._process(0.016)
	check(c._target.visible and c._reading.visible, "on its way to a wall, there is one")
	d.worker().input.move = Vector3.ZERO
	check(not d.main.cutaway.enabled, "and the building stays whole while swinging")
	c._process(0.016)
	var lag := c.ball.mesh.global_position.distance_to(c.ball.global_position)
	check(lag < 0.8, "the drawn ball is where the ball is (%.2f m)" % lag)
	d.worker().input.grab = true
	await d.seconds(0.4)
	c._process(0.016)
	check(not c._reading.visible and not c._mark.visible, "nobody at the controls, no guides")


func r13_shocks() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(2.4, 0.05, 1.4))
	x.input.aim_valid = false
	for dir in [Vector3.BACK, Vector3.RIGHT]:
		x.facing = dir
		await d.use("bomb")
	check(w.live_bombs() == 2, "two charges are set")
	x.teleport(Vector3(0, 0.05, 28))
	await d.seconds(1.0)
	check(w.live_bombs() == 2, "and stay calm")
	w.building.explode(w.bombs[0].global_position + Vector3(0.5, 0.5, 0), 1.0, 1.0, 1.0)
	await d.seconds(1.5)
	check(w.live_bombs() == 0, "until something goes off next to them")


func r14_supports_let_go() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(2.6, 0.05, 1.4))
	x.facing = Vector3.BACK
	x.input.aim_valid = false
	await d.seconds(0.3)
	await d.use("jack")
	var jack := w.building.graph.members[-1]
	check(jack.kind == "jack" and jack.is_intact(), "a jack stands")
	w.building.damage_member(jack.id, 9999.0, jack.rest.origin)
	await d.seconds(0.1)
	check(w.building.loose.any(func(b: LooseBody) -> bool: return b.name.begins_with("piston")), "when it fails it leaves at speed")
	check(x.is_down(), "and takes whoever stood next to it along")

## A charge goes off by itself, five seconds after it was planted.
func t01_fuse() -> void:
	var w := await load_game(false)
	d.main.game.advance()
	await d.seconds(0.2)
	var x := d.worker()
	x.teleport(Vector3(0, 0.05, 14.0))
	x.input.aim_valid = false
	await d.use("bomb")
	check(w.live_bombs() == 1, "a charge is planted")
	x.teleport(Vector3(0, 0.05, 28))
	await d.seconds(3.6)
	check(w.live_bombs() == 1, "and waits")
	await d.seconds(1.2)
	check(w.live_bombs() == 0 and d.main.game.phase == MatchController.Phase.SABOTAGE, "then goes off in the middle of the turn")


func t02_no_steering_while_down() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	var ends: Array[float] = []
	for push: Vector3 in [Vector3.ZERO, Vector3.RIGHT]:
		x.teleport(Vector3(0, 0.05, 18.0))
		await d.seconds(0.4)
		x.knock(Vector3(0, 3.0, 0), 1.6)
		await d.seconds(0.8)
		var from := x.body_position()
		x.input.move = push
		x.input.jump = true
		var furthest := 0.0
		while x.state == Worker.State.TUMBLING or x.state == Worker.State.RISING:
			furthest = maxf(furthest, x.body_position().x - from.x)
			await d.frames(1)
		x.input.move = Vector3.ZERO
		ends.append(furthest)
		await d.seconds(0.5)
	check(absf(ends[1] - ends[0]) < 0.6 and ends[1] < 0.9, "keys do nothing for a worker lying down (%.2f m, %.2f m without)" % [ends[1], ends[0]])
	check(w != null and x.state == Worker.State.NORMAL, "who then gets up")


## W goes where the nose points, whatever the camera shows.
func t03_forward_is_forward() -> void:
	var w := await load_game(true)
	var v := await _board(w, "forklift")
	var x := d.worker()
	for q in 4:
		v.global_transform = Transform3D(Basis(Vector3.UP, q * PI * 0.5), Vector3(0, Vehicle.ride_height(), 20.0))
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		v._last = Vector3.ZERO
		await d.seconds(0.3)
		d.main.camera.quarter = q * 3
		var ahead := v.heading()
		var from := v.global_position
		x.input.drive = Vector2(0, 1)
		var slowest := 9.0
		for i in 60:
			await d.frames(1)
			slowest = minf(slowest, v.speed())
		x.input.drive = Vector2.ZERO
		check(slowest > -0.2 and (v.global_position - from).dot(ahead) > 1.5, "forward goes forward, facing %d (%.1f m)" % [q * 90, (v.global_position - from).dot(ahead)])
	v.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-10, Vehicle.ride_height(), 20.0))
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v._last = Vector3.ZERO
	var start := v.heading()
	x.input.drive = Vector2(1, 1)
	await d.seconds(0.8)
	var turned := start.signed_angle_to(v.heading(), Vector3.UP)
	check(turned < -0.4, "D steers to the right (%.0f degrees)" % rad_to_deg(turned))
	x.input.drive = Vector2.ZERO


## However bad the damage, the next crew is up half a minute after the last one stopped.
func t04_settling_limit() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	for key in ["L1/column/00", "L2/column/00", "L3/column/00", "L1/column/01"]:
		var m := w.building.graph.find(key)
		if m != null and m.is_intact():
			remove_member(w, key)
	var settling := 0.0
	var turn := game.turn_index
	var t := 0.0
	while game.turn_index == turn and game.phase != MatchController.Phase.OVER and t < 90.0:
		if game.can_act():
			game.time_left = 0.0
		if game.phase == MatchController.Phase.SETTLING:
			settling += 0.1
		await d.seconds(0.1)
		t += 0.1
	check(settling > 1.0 and settling < 31.0, "settling took %.1f s" % settling)
	check(game.phase == MatchController.Phase.PLANNING or game.phase == MatchController.Phase.OVER, "and then the match went on")
	# Something that never comes to rest must not hold it up either.
	w = await load_game(false)
	game = d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	w.building.incoming += 1
	settling = 0.0
	t = 0.0
	while game.turn_index == 0 and t < 90.0:
		if game.can_act():
			game.time_left = 0.0
		if game.phase == MatchController.Phase.SETTLING:
			settling += 0.1
		await d.seconds(0.1)
		t += 0.1
	check(game.turn_index == 1 and settling > 28.0 and settling < 31.5, "with something still moving the limit ends it (%.1f s)" % settling)


## The camera turns to the side where the damage is.
func t05_camera_finds_damage() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	d.main.watch.clear()
	for i in 4:
		remove_member(w, "L4/wall_north/%d" % i)
	while game.phase != MatchController.Phase.SETTLING:
		if game.can_act():
			game.time_left = 0.0
		await d.seconds(0.1)
	await d.seconds(4.0)
	var c := d.main.camera
	check(c.mode == IsoCamera.Mode.CINEMATIC and c.cinematic_focus.z < -3.0 and absf(c.cinematic_focus.y - 27.0) < 7.0, "it looks at the hole (%s)" % c.cinematic_focus.snapped(Vector3.ONE))
	check(c.global_basis.z.z < 0.0, "from the side the hole is on")
	await finish_turn()
	game.advance()
	await d.seconds(0.2)
	check(c.mode == IsoCamera.Mode.FOLLOW, "and goes back to the worker")


func t06_ways_up() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(-14.0, 0.05, 11.0))
	await d.seconds(0.4)
	var all := " ".join(w.signs.texts())
	check(all.contains("LADDER") and all.contains("HOIST") or all.contains("ELEVATOR"), "the ways up are signposted (%s)" % all.replace("\n", " "))
	var l: Dictionary = x.ladders[0]
	x.teleport((l["foot"] as Vector3) + (l["out"] as Vector3) * 1.6 + Vector3(0, 0.05, 0))
	await d.seconds(0.2)
	x.input.move = -(l["out"] as Vector3)
	x.input.drive = Vector2(0, 1)
	await d.seconds(3.0)
	check(x.state == Worker.State.CLIMBING and x.global_position.y > 4.0, "walking into the ladder climbs it (%.1f m)" % x.global_position.y)
	var high := x.global_position.y
	x.input.drive = Vector2(0, -1)
	await d.seconds(0.5)
	check(x.global_position.y < high - 1.0, "and S climbs back down")
	x.input.move = Vector3.ZERO
	x.input.drive = Vector2.ZERO


## Debris in flight is a projectile: it breaks windows, hurts walls and people, and is harmless once it lies still.
func u01_debris_hits() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var b := w.building
	var wall: StructuralMember = b.graph.find("L0/wall_s/0") if b.graph.find("L0/wall_s/0") else null
	for m in b.graph.members:
		if wall == null and m.kind == "wall" and m.level == 0 and m.material == "brick" and absf(m.rest.origin.z) > 8.0 and m.boxes.is_empty():
			wall = m
	if wall == null:
		for m in b.graph.members:
			if m.kind == "wall" and m.level == 0 and absf(m.rest.origin.z) > 8.0:
				wall = m
				break
	var before := wall.hp
	var out := Vector3(0, 0, signf(wall.rest.origin.z))
	var target: Vector3 = wall.rest * (wall.boxes[0]["offset"] if not wall.boxes.is_empty() else Vector3.ZERO)
	var chunk := RubbleBody.shard("concrete", Vector3.ONE * 0.7, 260.0, Color.GRAY)
	chunk.position = target + out * 2.5
	b.throw_debris(chunk, -out * 18.0)
	b.add_loose(chunk)
	check(chunk.flying and chunk.max_contacts_reported > 0, "a fast chunk counts as a projectile")
	await d.seconds(0.6)
	check(wall.hp < before - 3.0, "a chunk of concrete damages the wall it hits (%.0f to %.0f)" % [before, wall.hp])
	await d.seconds(2.5)
	check(not is_instance_valid(chunk) or not chunk.flying, "and is scenery again once it lies still")
	var x := d.worker()
	x.teleport(Vector3(0, 0.05, 24))
	await d.seconds(0.3)
	var hit := RubbleBody.shard("brick", Vector3.ONE * 0.5, 90.0, Color.RED)
	hit.position = x.chest() + Vector3(3.0, 0.2, 0)
	b.throw_debris(hit, Vector3(-14, 0.5, 0))
	b.add_loose(hit)
	await d.seconds(0.4)
	check(x.is_down(), "it also takes people off their feet")


func u02_materials() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	d.worker().teleport(Vector3(0, 0.05, 30))
	var b := w.building
	var rise := {}
	var bodies := {}
	var spot := -9.0
	for id: String in ["beanbag", "fridge", "crate", "statue"]:
		var p := PropBody.create(id)
		p.max_hp = 100000.0
		p.hp = p.max_hp
		p.position = Vector3(spot, 3.0 + p.size.y * 0.5, 22.0)
		spot += 4.0
		b.add_loose(p)
		bodies[id] = p
		rise[id] = 0.0
	var down := {}
	for i in 120:
		await physics_frame
		for id: String in bodies:
			var low: float = bodies[id].global_position.y - bodies[id].size.y * 0.5
			if low < 0.12:
				down[id] = true
			elif down.has(id):
				rise[id] = maxf(rise[id], low)
	check(rise["beanbag"] > 1.0 and rise["statue"] < 0.35, "a bean bag bounces, a stone bust does not (%.1f m, %.1f m)" % [rise["beanbag"], rise["statue"]])
	var hurt := {}
	for id: String in ["sofa", "fridge"]:
		var wall: StructuralMember = null
		for m in b.graph.members:
			if m.kind == "wall" and m.level == 0 and m.is_intact() and m.hp == m.max_hp and m.rest.origin.z > 8.0:
				wall = m
				break
		var p := PropBody.create(id)
		p.position = Vector3(wall.rest.origin.x, p.size.y * 0.5 + 0.6, wall.rest.origin.z + 3.0)
		b.add_loose(p)
		p.linear_velocity = Vector3(0, 1, -13)
		await d.seconds(0.5)
		hurt[id] = wall.max_hp - wall.hp
		wall.hp = wall.max_hp - 0.01
	check(hurt["fridge"] > hurt["sofa"] * 3.0, "a refrigerator hurts a wall far more than a sofa (%.1f, %.1f)" % [hurt["fridge"], hurt["sofa"]])
	var vase := PropBody.create("vase")
	var sofa := PropBody.create("sofa")
	vase.position = Vector3(-4, 3.5, 24)
	sofa.position = Vector3(4, 3.5, 24)
	b.add_loose(vase)
	b.add_loose(sofa)
	await d.seconds(1.2)
	check(not is_instance_valid(vase) and is_instance_valid(sofa), "dropped from the same height, the vase shatters and the sofa does not")


func u03_shelter() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var b := w.building
	await d.seconds(0.2)
	var wall: StructuralMember = null
	for m in b.graph.members:
		if m.kind == "wall" and m.level == 1 and m.boxes.is_empty() and m.hosted_ids.size() < 3:
			wall = m
			break
	var out := wall.rest.basis.z
	var from := wall.rest.origin - out * 2.0
	var to := wall.rest.origin + out * 1.6
	check(b._sheltered(from, to, null), "a standing wall is in the way of a blast")
	b.damage_member(wall.id, 9999.0, wall.rest.origin)
	check(not b._sheltered(from, to, null), "a wall that is gone is not")

func u04_contents() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var b := w.building
	var gushed := []
	b.gushed.connect(func(_at: Vector3, kind: String) -> void: gushed.append(kind))
	var before := b.loose.size()
	var p := PropBody.create("vending")
	p.position = Vector3(0, 2.0, 24)
	b.add_loose(p)
	b.break_prop(p)
	var cans := b.loose.filter(func(l: LooseBody) -> bool: return l.label == "can")
	check(cans.size() == 9, "a vending machine is full of cans (%d)" % cans.size())
	check(b.loose.size() > before + 9 and gushed == ["sparks"], "and leaves pieces of itself")
	var total: int = d.main.game.ledger.total if "total" in d.main.game.ledger else 0
	check(total >= 0 and b.loose.all(func(l: LooseBody) -> bool: return not l is RubbleBody or l.value == 0), "none of it is worth points")
	for i in 40:
		var more := PropBody.create("bookshelf")
		more.position = Vector3(randf_range(-9, 9), 3.0, randf_range(16, 30))
		b.add_loose(more)
		b.break_prop(more)
	check(b.loose.size() <= int(Tuning.sim("max_spill_bodies")) + 1, "clutter has a limit (%d)" % b.loose.size())
	var x := d.worker()
	for l in b.loose.duplicate():
		if l is RubbleBody:
			b.remove_loose(l)
	var can := RubbleBody.content("can")
	can.position = Vector3(3.0, 0.1, 27)
	b.add_loose(can)
	x.teleport(Vector3(0, 0.05, 27))
	await d.seconds(0.3)
	x.input.move = Vector3.RIGHT
	await d.seconds(1.3)
	check(not x.is_down(), "walking over a can is fine")
	can.linear_velocity = Vector3.ZERO
	can.global_position = Vector3(x.global_position.x - 5.0, 0.1, 27)
	x.input.move = Vector3.LEFT
	x.input.run = true
	var fell := false
	for i in 90:
		await physics_frame
		fell = fell or x.is_down()
	x.input.move = Vector3.ZERO
	x.input.run = false
	check(fell, "running over it is not")


func u05_extinguisher() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	d.worker().teleport(Vector3(0, 0.05, 30))
	var b := w.building
	var found: StructuralMember = null
	for m in b.graph.members:
		if m.kind == "fixture" and m.style["item"] == "extinguisher":
			found = m
			break
	check(found != null, "there is a fire extinguisher on some wall")
	if found == null:
		return
	b.damage_member(found.id, 999.0, found.rest.origin)
	var jet: LooseBody = null
	for l in b.loose:
		if l is LiveProp:
			jet = l
	check(jet != null and b.incoming == 1, "damaged, it leaves the wall on its own")
	var fastest := 0.0
	for i in 240:
		await physics_frame
		if is_instance_valid(jet) and jet.building != null:
			fastest = maxf(fastest, jet.linear_velocity.length())
	check(fastest > 5.0, "at speed (%.0f m/s)" % fastest)
	check(not is_instance_valid(jet) and b.incoming == 0, "and runs out before anyone has to wait for it")


## Load that arrives all at once shakes the frame harder than the same load at rest.
func u06_surge() -> void:
	var g := BuildingBlueprint.load_building("apartment").graph
	g.synchronous = true
	g.solve_now()
	check(g.joints.all(func(k: StructuralJoint) -> bool: return k.surge == 0.0), "nothing surges in a building at rest")
	g.remove(g.find("L0/column/11").id, StructuralMember.State.DESTROYED)
	g.solve_now()
	var j: StructuralJoint = g.joints[0]
	for k in g.joints:
		if not k.broken and k.surge > j.surge:
			j = k
	check(j.surge > 0.05 and j.utilisation > j.steady, "losing a column jolts its neighbours (%.2f on top of %.2f)" % [j.surge, j.steady])
	for i in 80:
		g._calm(0.05)
	check(j.surge == 0.0 and absf(j.utilisation - j.steady) < 0.001, "and the jolt dies away")

## Weight above a leaning column pushes it further over; without beams it buckles sooner.
func u07_leaning_and_bracing() -> void:
	var g := BuildingBlueprint.load_building("apartment").graph
	g.synchronous = true
	g.solve_now()
	check(g.members.all(func(m: StructuralMember) -> bool: return m.lean == Vector3.ZERO and m.bracing == 1.0), "the finished building neither leans nor lacks bracing")
	var c := g.find("L0/column/11")
	c.lean = Vector3(0, 0, 0.03)
	var over := g._overturning(c)
	check(over.z > 0.0 and absf(over.x) < over.z * 0.5, "a leaning column is pushed the way it leans (%.0f kNm)" % over.z)
	c.lean = Vector3.ZERO
	var base: StructuralJoint = null
	for jid in c.joint_ids:
		if g.joints[jid].type == "column_base" and g.joints[jid].b == c.id:
			base = g.joints[jid]
	for jid in c.joint_ids:
		var j := g.joints[jid]
		if j.type == "column_beam" and absf(j.axis.x) > 0.7:
			j.broken = true
	g._mark_topology()
	g.solve_now()
	check(is_equal_approx(c.bracing, 0.8), "a column that lost its beams one way is weaker (%.2f)" % c.bracing)
	for jid in c.joint_ids:
		var j := g.joints[jid]
		if j.type == "column_beam":
			j.broken = true
	g._mark_topology()
	g.solve_now()
	check(is_equal_approx(c.bracing, 0.52) and base.steady > 0.0, "and weaker still with none left (%.2f)" % c.bracing)


func u08_swaying() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var b := w.building
	await d.seconds(0.5)
	check(b.sway.length() < 0.001, "a building at rest stands still")
	b.explode(Vector3(-8, 38.0, 4.4), 5.0, 640.0, 16.0)
	var most := 0.0
	for i in 60:
		await physics_frame
		most = maxf(most, b.sway.length())
	check(most > 0.05 and most <= 0.33, "a charge near the top makes it swing (%.2f m)" % most)
	await d.seconds(9.0)
	check(b.sway.length() < 0.02, "and it comes to rest")


## A solve takes several ticks. Whatever is cut off at any moment of it must not end up in the
## equations: a piece that hangs on nothing has endless forces, and those bring everything down.
func u09_never_solves_loose_parts() -> void:
	var stray := 0
	var error := 0.0
	var worst := 0.0
	var stands := 0
	for moment in 8:
		var g := platform()
		var post := g.add_member("post", "column", "concrete", 1, Vector3(0.5, 3, 0.5), Transform3D(Basis(), Vector3(1, 5.2, 0)))
		var lid := g.add_member("lid", "slab", "concrete", 2, Vector3(1.5, 0.4, 1.5), Transform3D(Basis(), Vector3(1.4, 6.9, 0)))
		var foot := g.connect_members(g.find("top").id, post.id, "column_base", Vector3(1, 3.7, 0), Vector3.UP)
		g.connect_members(post.id, lid.id, "column_base", Vector3(1, 6.7, 0), Vector3.UP)
		g.solve_now()
		g.synchronous = false
		g._dirty = true
		while g._stage == StructureGraph.Stage.IDLE:
			g.tick(1.0 / 60.0)
		for k in moment:
			g.tick(1.0 / 60.0)
		foot.broken = true
		g._mark_topology()
		for k in 60:
			g.tick(1.0 / 60.0)
			OS.delay_msec(1)
			if g._stage == StructureGraph.Stage.SOLVING and g._job_version == g._topology_version:
				for id in g._job_nodes:
					stray += int(not g.members[id].is_intact())
			error = maxf(error, g.last_residual)
			worst = maxf(worst, g.max_strain())
		stands += int(g.find("top").is_intact() and not lid.is_intact())
		g.shutdown()
	check(stray == 0 and error < 0.01, "loose parts are never solved (%d, error %.4f)" % [stray, error])
	check(stands == 8 and worst < 1.0, "and what they stood on does not notice (%d of 8, strain %.2f)" % [stands, worst])


## With the solver at its real pace, as in a match. Jammed pieces have to go on breaking even though
## there are as many loose things as allowed.
func u10_comes_all_the_way_down() -> void:
	var w := await load_game()
	w.building.graph.synchronous = false
	for key in ["L0/column/00", "L0/column/01", "L0/column/02", "L0/column/10", "L0/column/11", "L0/column/12"]:
		remove_member(w, key)
	var t := 0.0
	while w.duck_height_ratio() > 0.45 and t < 35.0:
		await d.seconds(0.5)
		t += 0.5
	check(w.duck_height_ratio() < 0.45, "nothing stays jammed halfway (%.0f s, duck at %.2f)" % [t, w.duck_height_ratio()])
	var limit := int(Tuning.sim("max_loose_bodies"))
	check(w.building.loose.size() < limit + 60, "and the loose things stay within bounds (%d of %d)" % [w.building.loose.size(), limit])
	w.building.graph.synchronous = true


# --- Trades, company tools and the loose ball ----------------------------------------------------

func v01_kits() -> void:
	check(Tuning.role_tools("demolisher") == ["saw", "rocket", "big"], "demolishers get the saw, the rocket launcher and the big one")
	check(Tuning.role_tools("fixer") == ["mender", "rebuild", "foam"], "fixers the mending cannon, the building in a bag and foam")
	check(Tuning.role_tools("operator") == ["turbo", "spill", "thumper"], "operators turbo, leaking fuel and the thumper")
	check(Tuning.may_drive("operator") and not Tuning.may_drive("demolisher") and not Tuning.may_drive("fixer") and not Tuning.may_drive(""), "and only they drive")
	check("drill" in Tuning.shared_tools() and Tuning.shared_tools().size() >= 9, "%d tools are for everybody" % Tuning.shared_tools().size())
	await process_frame


func v02_long_box() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.set_role("fixer")
	var tools: Array = w.rack.tools
	for id: String in ["bomb", "gas", "jack"]:
		x.teleport(ToolRack.AT + Vector3(w.rack._place(tools.find(id)), 0.05, 1.4))
		await d.seconds(0.3)
		x.input.grab = true
		await d.seconds(0.2)
		check(x.has_tool(id), "F takes the %s out of the long box" % id)
	check(x.pockets.size() == 2 and x.has_tool("mender"), "two at a time, besides the kit (%s)" % ", ".join(x.tools()))
	x.set_role("demolisher")
	check(x.has_tool("jack") and x.has_tool("saw") and not x.has_tool("mender"), "they stay when the trade changes")


func v03_operators_only() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	for id: String in ["", "demolisher", "fixer", "operator"]:
		x.set_role(id)
		var inside := []
		for m: Node3D in w.vehicles + [w.crane, w.laser]:
			var at: Vector3 = WreckingCrane.CAB + Vector3(-2.0, 0.05, 0) if m == w.crane else w.laser.step_off() if m == w.laser else m.global_position + Vector3(2.0 if m == w.vehicles[0] else -1.7, 0, 0)
			x.teleport(at)
			await d.seconds(0.4)
			x.input.grab = true
			await d.seconds(0.2)
			inside.append(x.state == Worker.State.OPERATING)
			x.stop_operating()
			await d.seconds(0.2)
		check(inside.size() == 5 and inside.all(func(on: bool) -> bool: return on == (id == "operator")), "%s: forklift, tractor, excavator, crane, laser %s" % [id if id != "" else "no trade", inside])


func v04_mending() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var g := w.building.graph
	var x := d.worker()
	var wall := g.find("L0/wall_south/1")
	# (A wall that gets a hole loses its own window, so the cracked one is upstairs.)
	var pane := g.find("L1/wall_south/1/window")
	w.building.damage_member(wall.id, wall.max_hp * 0.4, wall.rest * Vector3(wall.size.x * 0.45, wall.size.y * 0.3, 0))
	var holes := wall.gone
	pane.hp = pane.max_hp * 0.4
	x.teleport(Vector3(wall.rest.origin.x, 0.05, 15.5))
	var sofa := _place_prop(w, "sofa", Vector3(wall.rest.origin.x, 0.1, 10.6))
	await d.seconds(0.5)
	sofa.hp = sofa.max_hp * 0.3
	d.equip("mender")
	var from := x.global_position
	var drift := 0.0
	x.input.use = true
	await d.frames(3)
	x.input.use = false
	var t := 0.0
	while t < 22.0 and (wall.hp < wall.max_hp or pane.hp < pane.max_hp or sofa.hp < sofa.max_hp):
		d.aim(sofa if sofa.hp < sofa.max_hp else w.building.body_of(wall.id if wall.hp < wall.max_hp else g.find("L1/wall_south/1").id), x.chest())
		if x.state == Worker.State.NORMAL:
			x.input.use = x.engine == ""
		drift = maxf(drift, x.global_position.distance_to(from))
		await d.frames(1)
		t += 1.0 / 60.0
	x.input.use = false
	x.stop_engine()
	check(holes != 0 and wall.hp >= wall.max_hp and wall.gone == 0, "the cannon closes the holes in a wall from the yard (%.1f s)" % t)
	check(pane.is_intact() and pane.hp >= pane.max_hp, "mends the cracked window above it as well")
	check(sofa.hp >= sofa.max_hp, "and the furniture")
	check(drift > 1.0, "while it pushes its operator about (%.1f m)" % drift)


func v05_section() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var g := w.building.graph
	var x := d.worker()
	w.building.explode(Vector3(9.0, 2.5, 7.0), 4.0, 900.0, 10.0)
	await d.seconds(4.0)
	x.set_role("fixer")
	x.teleport(Vector3(9.0, 0.05, 11.5))
	await d.seconds(0.3)
	while x.state != Worker.State.NORMAL:
		await d.seconds(0.1)
	x.facing = Vector3.FORWARD
	x.input.aim_valid = false
	var spot := w.section_spot(x)
	var lost: Array = spot.get("lost", [])
	check(lost.size() >= 5, "a blast leaves %d components missing (%s)" % [lost.size(), spot.get("why", "within reach")])
	var bag := int(d.main.game.equipment["rebuild"])
	await d.use("rebuild")
	await d.seconds(5.0)
	var back := lost.filter(func(id: int) -> bool: return g.members[id].replaced_by >= 0).size()
	check(back >= lost.size() * 0.8, "one bag puts back %d of %d" % [back, lost.size()])
	check(bag == -1 or int(d.main.game.equipment["rebuild"]) == bag - 1, "for one bag")
	await d.seconds(4.0)
	check(w.building.incoming == 0 and lost.filter(func(id: int) -> bool: return g.standing_at(id) >= 0).size() >= back * 0.8, "and it stands")


func v06_foam() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var g := w.building.graph
	var x := d.worker()
	x.set_role("fixer")
	x.teleport(Vector3(-2.0, 0.05, 0.9))
	await d.seconds(0.3)
	x.input.aim_valid = true
	x.input.aim_body = null
	x.input.aim_point = Vector3(-2.0, 0.0, 4.0)
	x.input.aim_normal = Vector3.UP
	await d.use("foam")
	await d.seconds(1.0)
	var post := g.members[-1]
	check(post.kind == "foam" and post.is_intact() and post.size.y > 3.0, "under a ceiling foam sets as a pillar (%s, %.1f m)" % [post.kind, post.size.y])
	var n := w.building.loose.size()
	x.teleport(Vector3(0, 0.05, 24))
	await d.seconds(0.3)
	x.input.aim_point = Vector3(4, 0.0, 24)
	await d.use("foam")
	await d.seconds(2.0)
	var block: PropBody
	for b in w.building.loose:
		if b is PropBody and (b as PropBody).item == "foam":
			block = b
	check(block != null and w.building.loose.size() == n + 1, "in the open it becomes a block")
	x.teleport(Vector3(-6, 0.05, 24))
	await d.seconds(0.3)
	x.input.aim_point = Vector3(-6, 0.0, 24.4)
	var top := 0.0
	d.equip("foam")
	x.input.use = true
	await d.frames(2)
	x.input.use = false
	for i in 90:
		await physics_frame
		top = maxf(top, x.body_position().y)
	check(top > 2.0, "and throws whoever stands on the spot into the air (%.1f m)" % top)
	check(w.building.incoming == 0, "nothing is left flying")


func v07_turbo() -> void:
	var w := await load_game(true)
	var v := await _board(w, "forklift")
	var x := d.worker()
	v.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-37, Vehicle.ride_height(), 29.0))
	v.linear_velocity = Vector3.ZERO
	v._last = Vector3.ZERO
	x.input.drive = Vector2(0, 1)
	await d.seconds(1.6)
	var normal := v.speed()
	x.input.trigger = "turbo"
	var fast := 0.0
	for i in 150:
		await physics_frame
		fast = maxf(fast, v.speed())
	await d.seconds(2.2)
	var slow := v.speed()
	check(fast > normal * 1.7, "turbo makes the forklift much faster (%.1f to %.1f m/s)" % [normal, fast])
	check(slow < normal * 0.7 and v.turbo.is_spent(), "and then slower than before (%.1f m/s)" % slow)
	check(not v.turbo.fire(), "until the engine has recovered")
	x.input.drive = Vector2.ZERO


func v08_gasoline() -> void:
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.2)
	fulfil(w)
	var v := await _board(w, "forklift")
	var x := d.worker()
	v.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-20, Vehicle.ride_height(), 29.0))
	v.linear_velocity = Vector3.ZERO
	v._last = Vector3.ZERO
	var cans := int(game.equipment["spill"])
	x.input.drive = Vector2(0, 1)
	x.input.trigger = "spill"
	await d.seconds(4.5)
	x.input.drive = Vector2.ZERO
	check(w.slicks.puddles.size() >= 5 and int(game.equipment["spill"]) == cans - 1, "a leaking tank leaves a trail of %d puddles" % w.slicks.puddles.size())
	x.stop_operating()
	var spot: Vector3 = w.slicks.puddles[2]["at"]
	for team in 2:
		var who := w.workers[team * 3 + 1]
		who.teleport(spot + Vector3(0, 0.05, 0))
		await d.seconds(0.4)
		check(not who.is_down(), "team %d can stand in it" % (team + 1))
		who.input.move = Vector3.BACK
		var fell := false
		for i in 40:
			await physics_frame
			who.input.move = Vector3.BACK
			fell = fell or who.is_down()
		who.input.move = Vector3.ZERO
		check(fell, "but not walk through it")
		if not fell:
			print("    (%s at %s, puddle at %s, state %d, footing %.2f, speed %.1f)" % [who.look.body, who.global_position, spot, who.state, who._footing, who.velocity.length()])
	var t := await finish_turn()
	check(game.turn_index == 1 and w.slicks.puddles.size() >= 5, "it is still there for the other team (%.0f s)" % t)
	w.building.explode(spot, 1.0, 1.0, 1.0)
	await d.seconds(3.0)
	check(w.slicks.puddles.size() < 3, "until an explosion sets all of it off (%d left)" % w.slicks.puddles.size())


## The ball is a weight on a cable: it lags, overtakes, and nothing but the cable and the levers moves it up or down.
func v09_loose_ball() -> void:
	var w := await load_game(true)
	var x := await board_crane(w)
	var c := w.crane
	x.input.climb_down = true
	await d.seconds(3.6)
	x.input.climb_down = false
	await d.seconds(1.0)
	var rope := c._rope
	var still := c.ball.global_position.y
	await d.seconds(3.0)
	check(absf(c.ball.global_position.y - still) < 0.02, "left alone it hangs still")
	x.input.move = Vector3(0, 0, -1)
	await d.seconds(1.0)
	var lag := c._trolley.z - c.ball.global_position.z
	check(lag < -3.0, "the ball lags behind the trolley (%.1f m)" % -lag)
	await d.seconds(0.5)
	x.input.move = Vector3.ZERO
	var wide := [0.0, 0.0]
	var worst := 0.0
	for i in 2400:
		await physics_frame
		var gap := c.ball.global_position - c._trolley
		if i < 600 or i >= 1800:
			wide[int(i >= 1800)] = maxf(wide[int(i >= 1800)], Vector2(gap.x, gap.z).length())
		worst = maxf(worst, c.ball.global_position.distance_to(c._trolley + Vector3(0, WreckingCrane.TALL, 0)) - rope)
	check(wide[0] > 8.0 and wide[1] > wide[0] * 0.95, "swings on by itself and loses nothing in 40 s (%.1f m, %.1f m)" % wide)
	check(worst < 0.1 and is_equal_approx(rope, c._rope), "on a cable that keeps its length (%.3f m at most)" % worst)


## The blue target says where and when, seconds before it happens.
func v10_ball_target() -> void:
	for gentle: bool in [false, true]:
		var w := await load_game(true)
		var x := await board_crane(w)
		var c := w.crane
		x.input.climb_down = true
		await d.seconds(3.6)
		x.input.climb_down = false
		await d.seconds(1.0)
		var hits := []
		c.smashed.connect(func(at: Vector3, speed: float, _left: float) -> void: hits.append([Engine.get_physics_frames(), at, speed]))
		var early := []
		var was := 0.0
		x.input.run = gentle
		for i in 600:
			x.input.move = Vector3.LEFT
			await physics_frame
			if early.is_empty() and not c.impact.is_empty() and float(c.impact["seconds"]) < 2.0:
				early = [Engine.get_physics_frames(), c.impact["seconds"], c.impact["at"]]
				was = c.ball.linear_velocity.length()
			if not hits.is_empty():
				break
		check(not hits.is_empty() and not early.is_empty(), "the ball arrives")
		if hits.is_empty() or early.is_empty():
			continue
		var took: float = (hits[0][0] - early[0]) / 60.0
		var off := absf((hits[0][1] as Vector3).distance_to(early[2]) - c._radius)
		check(absf(took - float(early[1])) < 0.15 and off < 0.5, "the target was right %.1f s ahead (%.2f s, %.2f m off)" % [took, absf(took - float(early[1])), off])
		check(hits[0][2] > was + 1.0, "and the ball speeds up into the wall instead of slowing down (%.1f to %.1f m/s)" % [was, hits[0][2]])


func v11_crane_turbo() -> void:
	var fast := []
	for burst: bool in [false, true]:
		var w := await load_game(true)
		var x := await board_crane(w)
		var c := w.crane
		x.input.climb_down = true
		await d.seconds(3.0)
		x.input.climb_down = false
		await d.seconds(0.5)
		x.input.move = Vector3(0, 0, -1)
		if burst:
			x.input.trigger = "turbo"
		var top := 0.0
		for i in 150:
			await physics_frame
			top = maxf(top, c._speed.length())
		fast.append(top)
		if burst:
			await d.seconds(1.8)
			check(c._speed.length() < 6.0, "and then crawls (%.1f m/s)" % c._speed.length())
	check(fast[1] > fast[0] * 1.3, "turbo makes the trolley faster (%.1f to %.1f m/s)" % fast)


## The blueprint says what the building says.
func w01_blueprint() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var g := w.building.graph
	var x := d.worker()
	var plan := d.main.hud._plan
	x.teleport(Vector3(2.6, 12.05, 1.4))
	await d.seconds(0.6)
	check(plan.level == 2 and plan._title.text == "FLOOR 3 OF 8", "it shows the floor the worker is on (%s)" % plan._title.text)
	var ids := plan._members()
	var wrong := ids.filter(func(id: int) -> bool: return plan.condition(id) != FloorPlan.Condition.STANDING).size()
	check(ids.size() > 40 and wrong == 0, "all %d components of it, all standing" % ids.size())
	var before := plan._seen
	var wall := g.find("L2/wall_south/3")
	var column := g.find("L2/column/00")
	var slab := g.find("L2/slab/01")
	w.building.damage_member(wall.id, wall.max_hp * 0.5, wall.rest.origin)
	w.building.damage_member(slab.id, slab.max_hp * 0.4, slab.rest.origin)
	w.building.damage_member(column.id, 99999.0, column.rest.origin)
	await d.seconds(0.4)
	check(plan.condition(wall.id) == FloorPlan.Condition.DAMAGED and plan.condition(slab.id) == FloorPlan.Condition.DAMAGED, "what is cracked shows as damaged")
	check(plan.condition(column.id) == FloorPlan.Condition.DESTROYED and plan._seen != before, "what is gone shows as destroyed, at once")
	var fits := true
	for m in [wall, slab]:
		for k in Fracture.of(m)["cells"].size():
			if Fracture.of(m)["cells"][k]["area"] > 0.4 and Fracture.cell_at(m, Fracture.of(m)["cells"][k]["center"]) != k:
				fits = false
	check(fits, "holes are drawn where they are")
	w.building.rebuild_member(column.id)
	await d.seconds(0.3)
	check(plan.condition(column.id) == FloorPlan.Condition.STANDING, "and what is put back stands again")


func w02_blueprint_place() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	var plan := d.main.hud._plan
	for place: Array in [["on the ground floor", Vector3(2.6, 0.05, 1.4), 0], ["on floor 6", Vector3(2.6, 30.05, 1.4), 5], ["on the roof", Vector3(-6, 48.1, 4), 8], ["in the yard", Vector3(0, 0.05, 16), 0]]:
		x.teleport(place[1])
		await d.seconds(0.6)
		check(plan.level == place[2], "%s: sheet %d (%s, %s)" % [place[0], plan.level + 1, plan._title.text, plan._where.text])
	var eye := d.main.camera
	for q in 4:
		eye.quarter = q
		await d.seconds(1.5)
		# Away from the camera is up and to the left on the sheet, whichever way it stands.
		var away := -Vector3(eye.global_basis.z.x, 0, eye.global_basis.z.z).normalized()
		var on_sheet := (plan.at(away) - plan.at(Vector3.ZERO)).normalized()
		check(on_sheet.dot(Vector2(-1, -1).normalized()) > 0.95, "the sheet lies the way the camera looks, turn %d" % q)
	eye.quarter = 0
	x.set_role("operator")
	x.teleport(WreckingCrane.CAB + Vector3(-2.0, 0.05, 0))
	await d.seconds(0.3)
	x.input.interact = true
	await d.seconds(0.4)
	x.input.climb_down = true
	await d.seconds(3.6)
	x.input.climb_down = false
	await d.seconds(0.5)
	check(plan.level == int(w.crane.ball.global_position.y / 6.0) and plan._where.text == "height of the ball", "in the crane it follows the ball (%s)" % plan._title.text)


# --- A trade per round, its own box, and what lies in it ------------------------------------------

func x01_trades() -> void:
	var w := await load_game(false)
	var game := d.main.game
	var before := {}
	for team in 2:
		var crew := w.workers.filter(func(x: Worker) -> bool: return x.team == team)
		var trades := crew.map(func(x: Worker) -> String: return x.role)
		check(trades.size() == 3 and Tuning.trades().all(func(t: String) -> bool: return t in trades), "team %d has one of each: %s" % [team + 1, ", ".join(trades)])
	for x in w.workers:
		before[x] = x.role
	d.worker().pocket(Tuning.box_tools(d.worker().role)[0])
	var held: Worker = d.worker()
	game.turn_index += 2
	game._begin_turn()
	await d.seconds(0.2)
	check(w.workers.all(func(x: Worker) -> bool: return x.role != before[x]), "next round everybody has another trade")
	check(held.pockets.all(func(t: String) -> bool: return Tuning.may_carry(held.role, t)), "and nothing left out of the old box (%s)" % ", ".join(held.pockets))


func x02_boxes() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	for role: String in Tuning.trades():
		x.set_role(role)
		var got := []
		for id: String in Tuning.box_tools("demolisher") + Tuning.box_tools("operator") + Tuning.box_tools("fixer"):
			x.pockets.clear()
			x.teleport(w.toolbox.stand_at(id))
			await d.seconds(0.25)
			x.input.grab = true
			await d.seconds(0.15)
			if x.has_tool(id):
				got.append(id)
		check(got == Tuning.box_tools(role), "the %s gets %s out of the boxes and nothing else" % [role, ", ".join(got)])
	check(x.role == "fixer", "and a box no longer changes anybody's trade")


func x03_javelin() -> void:
	for side: String in ["L4/wall_south/1", "L5/wall_north/1"]:
		var w := await load_game(true)
		d.main.game.dismiss_mates()
		d.main.game.equipment["javelin"] = 1
		var x := d.worker()
		var g := w.building.graph
		var m := g.find(side)
		var out := Vector3(0, 0, signf(m.rest.origin.z))
		x.teleport(Vector3(3.0, 0.05, 17.0))
		await d.seconds(0.3)
		d.equip("javelin")
		x.input.aim_valid = true
		x.input.aim_body = w.building.body_of(m.id)
		x.input.aim_point = m.rest.origin + out * m.size.z * 0.5
		x.input.aim_normal = out
		var aimed := x.input.aim_point
		var hit := [Vector3.INF]
		var connect_it := func(n: Node) -> void:
			if n is GuidedMissile:
				(n as GuidedMissile).struck.connect(func(at: Vector3) -> void: hit[0] = at)
		w.child_entered_tree.connect(connect_it)
		await d.use("javelin")
		var t := 0.5
		while hit[0] == Vector3.INF and t < 16.0:
			await d.seconds(0.1)
			t += 0.1
		check((hit[0] as Vector3).distance_to(aimed) < 1.2, "%s: it comes down %.2f m from the point after %.1f s" % [side, (hit[0] as Vector3).distance_to(aimed), t])
		await d.seconds(0.5)
		check(not m.is_intact() and w.building.incoming == 0, "and takes the wall with it")
		check(d.main.game.equipment["javelin"] == 0, "there is only the one")
	var w := d.main.world
	d.main.game.equipment["javelin"] = 1
	d.worker().teleport(Vector3(0, 0.05, 0))
	await d.seconds(0.3)
	await d.use("javelin")
	check(d.main.game.equipment["javelin"] == 1 and w.javelin_trouble(d.worker()) != "", "it cannot be fired indoors")


func x04_bouncy_ball() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	x.teleport(Vector3(0, 0.05, 16.0))
	x.facing = Vector3.FORWARD
	await d.seconds(0.3)
	d.equip("bouncer")
	x.input.aim_valid = true
	x.input.aim_point = Vector3(3, 3, 9)
	var lost := [0]
	w.building.component_lost.connect(func(_l: String, _v: int, _s: bool, _a: Vector3, _k: String) -> void: lost[0] += 1)
	await d.use("bouncer")
	var ball: BouncyBall
	for b in w.building.loose:
		if b is BouncyBall:
			ball = b
	check(ball != null and ball.size.x > 2.0, "a ball %.1f m across is on its way" % (ball.size.x if ball else 0.0))
	if ball == null:
		return
	var slowest := 99.0
	var bounces := 0
	var t := 0.0
	while is_instance_valid(ball) and t < 14.0:
		await physics_frame
		t += 1.0 / 60.0
		if is_instance_valid(ball) and t > 1.0:
			slowest = minf(slowest, ball.linear_velocity.length())
			bounces = ball.bounces
	check(bounces >= 8, "it bounces %d times and never slows down (%.1f m/s at least)" % [bounces, slowest])
	check(lost[0] >= 2, "breaks %d components on the way" % lost[0])
	check(t < 12.5 and w.building.incoming == 0, "and is out of air after %.1f s" % t)


func x05_ladder() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	var g := w.building.graph
	var wall := g.find("L0/wall_south/1")
	x.teleport(Vector3(wall.rest.origin.x + 0.9, 0.05, 10.9))
	x.facing = Vector3.FORWARD
	await d.seconds(0.3)
	d.equip("ladder")
	x.input.aim_valid = false
	var ladders := w.ladders.size()
	await d.use("ladder")
	check(w.ladders.size() == ladders + 1, "the fixer leans a ladder against the front (%s)" % w.routes.ladder_spot(x).get("why", "fine"))
	if w.ladders.size() == ladders:
		return
	var l: Dictionary = w.ladders[-1]
	check(absf(float(l["top"]) - 12.0) < 0.1, "it reaches the third floor (%.1f m)" % float(l["top"]))
	var other := w.workers[3]
	other.teleport((l["foot"] as Vector3) + Vector3(0, 0.05, 0.3))
	await d.seconds(0.2)
	check(not other.can_climb(l), "nobody of the other company can climb it")
	other.teleport(Site.team_spot(1, 0))
	x.teleport(Vector3(0, 0.05, 18.0))
	remove_member(w, "L1/wall_south/1")
	await d.seconds(2.0)
	# (What is left of the wall would trip them up.)
	for b: LooseBody in w.building.loose.duplicate():
		if b is RubbleBody:
			w.building.loose.erase(b)
			(b as RubbleBody).retire()
		elif b is ClusterBody:
			w.building.remove_loose(b)  # Its window would fall on them.
	x.teleport((l["foot"] as Vector3) + Vector3(0, 0.05, 0.3))
	await d.seconds(0.2)
	x.input.jump = true
	await d.frames(3)
	check(x.state == Worker.State.CLIMBING, "their own crew can")
	x.input.drive = Vector2(0, 1)
	for i in 300:
		await physics_frame
		if x.global_position.y > 6.1:
			break
	x.input.drive = Vector2.ZERO
	x.input.jump = true
	await d.seconds(1.2)
	check(x.state == Worker.State.NORMAL and absf(x.global_position.y - 6.0) < 0.6 and x.global_position.z < 9.0, "and gets off through the hole on the second floor %s, %s" % [x.global_position.snapped(Vector3.ONE * 0.1), Worker.State.keys()[x.state]])
	for id: int in l["hosts"]:
		w.building.damage_member(id, 99999.0, g.members[id].rest.origin)
	await d.seconds(0.6)
	check(not l in w.ladders, "it comes down with the floor it leads to")


func x06_harness() -> void:
	var w := await load_game(true)
	d.main.game.dismiss_mates()
	var x := d.worker()
	var g := w.building.graph
	remove_member(w, "L1/wall_south/2")
	await d.seconds(2.0)
	var slab: MemberBody
	# (Clear of the forklift, which riders would run into.)
	var at := Vector3(g.find("L1/wall_south/2").rest.origin.x, 6.0, 7.0)
	var hit := w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 1, 0), at - Vector3(0, 1, 0), Layers.MEMBER))
	if not hit.is_empty():
		slab = hit["collider"]
	x.teleport(Vector3(at.x, 0.05, 17.5))
	await d.seconds(0.3)
	d.equip("harness")
	x.input.aim_valid = true
	x.input.aim_body = slab
	x.input.aim_point = hit["position"]
	x.input.aim_normal = Vector3.UP
	var spot := w.routes.line_spot(x)
	await d.use("harness")
	check(w.routes.lines.size() == 1, "the fixer runs a line from the yard to the second floor (%s)" % spot.get("why", "fine"))
	if w.routes.lines.is_empty():
		return
	var other := w.workers[3]
	other.teleport(x.global_position + Vector3(0.8, 0, 0))
	await d.seconds(0.2)
	check(other.line_near().is_empty() and not x.line_near().is_empty(), "only their own crew can clip in")
	other.teleport(Site.team_spot(1, 0))
	x.input.jump = true
	var t := 0.0
	var rode := false
	while t < 6.0:
		await physics_frame
		t += 1.0 / 60.0
		rode = rode or x.state == Worker.State.RIDING
		if rode and x.state == Worker.State.NORMAL:
			break
	await d.seconds(0.4)
	check(rode and absf(x.global_position.y - 6.0) < 0.5, "and is up there %.1f s later %s" % [t, x.global_position.snapped(Vector3.ONE * 0.1)])
	x.input.jump = true
	await d.seconds(0.2)
	t = 0.0
	while t < 6.0 and x.state == Worker.State.RIDING:
		await physics_frame
		t += 1.0 / 60.0
	await d.seconds(0.4)
	check(x.global_position.y < 0.5, "it works the other way as well %s" % x.global_position.snapped(Vector3.ONE * 0.1))


func x07_steel_beams() -> void:
	var stood := []
	for with in [false, true]:
		var w := await load_game(true)
		d.main.game.dismiss_mates()
		var x := d.worker()
		x.teleport(Vector3(0, 0.05, 15.0))
		await d.seconds(0.4)
		if with:
			await d.use("girder")
			check(w.building.graph.members.filter(func(m: StructuralMember) -> bool: return m.kind == "girder").size() == 3, "one use sets up three beams")
			check(w.building.graph.max_strain() < 1.0, "which overload nothing (%.2f)" % w.building.graph.max_strain())
		for i in 4:
			remove_member(w, "L0/column/%d2" % i)
		await d.seconds(6.0)
		stood.append(w.standing_share())
	check(stood[0] < 0.3 and stood[1] > 0.9, "with the front columns gone %.0f%% stands without them and %.0f%% with them" % [stood[0] * 100, stood[1] * 100])
	var w := await load_game(false)
	var game := d.main.game
	game.advance()
	await d.seconds(0.3)
	d.worker().teleport(Vector3(0, 0.05, 15.0))
	await d.seconds(0.3)
	await d.use("girder")
	check(game.equipment["girder"] == 0, "a match has one set")
	game.turn_index += 2
	game._begin_turn()
	check(game.equipment["girder"] == 0 and game.equipment["ladder"] > 0, "and next round there is no other")
	game.turn_index += 1
	game._begin_turn()
	check(game.team == 1 and game.equipment["girder"] == 1, "the other company still has its own")
	check(w.building.graph.members.any(func(m: StructuralMember) -> bool: return m.kind == "girder" and m.is_intact()), "the beams stay where they are")


func x08_excavator() -> void:
	var w := await load_game(true)
	var game := d.main.game
	var v := await _board(w, "excavator") as Excavator
	var x := d.worker()
	check(x.state == Worker.State.OPERATING and v != null, "the operator gets into the excavator")
	v.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-4.0, Vehicle.ride_height(), 18.0))
	v.linear_velocity = Vector3.ZERO
	v._last = Vector3.ZERO
	await d.seconds(0.6)
	for i in 6:
		_place_prop(w, "sofa" if i % 2 else "table" if Tuning.file("furniture")["items"].has("table") else "sofa", v.tip() + Vector3((i % 3 - 1) * 0.9, 0.8 + i * 0.5, 0))
	var before := w.building.loose.size()
	var points := game.ledger.progress()
	x.input.use = true
	await d.seconds(2.0)
	x.input.use = false
	check(w.building.loose.size() <= before - 5 and v.haul > 0.0, "the bucket takes %d of 6 things (%.0f kg)" % [before - w.building.loose.size(), v.haul])
	check(game.ledger.progress() == points, "nobody scores for clearing up")
	var heavy := w.building.graph.find("L0/wall_south/1")
	var hp := heavy.hp
	v.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(heavy.rest.origin.x, Vehicle.ride_height(), 13.2))
	v.linear_velocity = Vector3.ZERO
	v._last = Vector3.ZERO
	x.input.use = true
	await d.seconds(1.5)
	x.input.use = false
	check(heavy.hp == hp and v._far < 3.9, "at a wall the arm folds up instead of breaking it (%.1f m)" % v._far)
	var skip := w.skips[0]
	v.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), skip.global_position + Vector3(4.7, Vehicle.ride_height(), 0))
	v.linear_velocity = Vector3.ZERO
	v._last = Vector3.ZERO
	x.input.jump_held = true
	await d.seconds(0.7)
	x.input.jump_held = false
	await d.seconds(0.3)
	var had := v.haul
	x.input.use = true
	await d.seconds(2.5)
	x.input.use = false
	check(v.haul == 0.0 and absf(skip.kg - had) < 1.0, "over the skip it empties the bucket (%.0f kg)" % skip.kg)


func x09_laser() -> void:
	var w := await load_game(false)
	var game := d.main.game
	var g := w.building.graph
	check(w.laser.loaded and w.laser.global_position.x < -12.0, "the laser stands on the left from the first round")
	check(game.laser_due(0), "it is there every round for now")
	var rules := Tuning.rules()
	rules["laser_quota_multiple"] = 3
	game._earned = [2.9, 3.2]
	check(not game.laser_due(0) and game.laser_due(1), "with the rule switched on it takes more than three times the quota")
	rules["laser_quota_multiple"] = 0
	game.advance()
	await d.seconds(0.3)
	var x := d.worker()
	x.set_role("operator")
	x.teleport(w.laser.step_off())
	await d.seconds(0.4)
	x.input.grab = true
	await d.seconds(0.4)
	check(x.state == Worker.State.OPERATING and x.machine == w.laser, "the operator sits down at it")
	var column := g.find("L2/column/01")
	for i in 400:
		var to := column.rest.origin - w.laser.target
		if Vector2(to.y, to.z).length() < 0.12:
			break
		x.input.drive = Vector2(clampf(to.z, -1, 1), clampf(to.y, -1, 1))
		x.input.run = Vector2(to.y, to.z).length() < 1.0
		await physics_frame
	x.input.drive = Vector2.ZERO
	await d.seconds(0.3)
	var lined := w.laser.line_up.map(func(h: Dictionary) -> String: return (h["member"] as StructuralMember).key)
	check(column.key in lined and lined.size() >= 3, "it lists what it will go through (%d)" % lined.size())
	x.input.use = true
	await d.frames(4)
	x.input.use = false
	check(column.is_intact() and w.laser.charge > 0.0, "it takes its time")
	await d.seconds(1.7)
	check(not column.is_intact(), "and then cuts the column aimed at")
	var hurt := lined.filter(func(key: String) -> bool: return g.find(key).hp < g.find(key).max_hp).size()
	check(hurt == lined.size(), "and everything behind it, out the other side (%d of %d)" % [hurt, lined.size()])
	check(w.standing_share() > 0.9, "but nothing beside it (%.0f%% standing)" % (w.standing_share() * 100.0))
	var share := w.standing_share()
	x.input.use = true
	await d.seconds(2.0)
	x.input.use = false
	check(not w.laser.loaded and w.laser.charge <= 0.0 and w.standing_share() >= share - 0.05, "there is no second shot")
	game.turn_index += 1
	game._begin_turn()
	check(w.laser.loaded and not w.laser.is_busy(), "until the next round")


# --- Inside a component ---------------------------------------------------------------------------

## A wall without door or window, high enough up that nothing lies in front of it.
func plain_wall(w: GameWorld, level := 1) -> StructuralMember:
	for m in w.building.graph.members:
		if m.kind == "wall" and m.level == level and m.is_intact() and m.style.get("opening", "") == "":
			return m
	return null


func y01_tiles() -> void:
	var w := await load_game()
	var most := 0
	var fewest := 99
	for m in w.building.graph.members:
		if Fracture.applies(m):
			var n: int = Fracture.of(m)["cells"].size()
			most = maxi(most, n)
			if PanelLoad.applies(m):
				fewest = mini(fewest, n)
	check(fewest >= 30 and most <= Fracture.MAX_CELLS, "walls and floors have %d to %d tiles" % [fewest, most])
	var wall := plain_wall(w)
	var at := wall.rest.origin
	w.building.damage_member(wall.id, wall.max_hp * 0.02, at)
	check(wall.gone == 0 and not wall.wear.is_empty(), "a light blow only cracks it")
	for i in 5:
		w.building.damage_member(wall.id, wall.max_hp * 0.02, at)
	var hit := Fracture.cell_at(wall, Vector2.ZERO)
	check(wall.gone >> hit & 1 == 1, "more of them in the same place make a hole there")
	var cracked := 0
	for k in wall.wear.size():
		cracked += int(wall.wear[k] > 0.05 and wall.wear[k] < 1.0)
	check(cracked >= 2 and cracked < wall.wear.size() / 2, "with cracks around it, but not everywhere (%d tiles)" % cracked)
	var pic := Fracture.picture(wall)
	check((pic[hit >> 4] >> ((hit & 15) * 2)) & 3 == 3, "and the picture leaves out the same tile")


func y02_overhang() -> void:
	var w := await load_game()
	var wall := plain_wall(w)
	var worst := 0.0
	for m in w.building.graph.members:
		if PanelLoad.applies(m):
			for s in PanelLoad.strain(m, PackedFloat32Array()):
				worst = maxf(worst, s)
	check(worst < 0.8, "no undamaged panel comes near its limit (%.2f)" % worst)
	# Everything but the top row and one column of tiles hanging from it.
	var nx: int = Fracture.of(wall)["nx"]
	var ny: int = Fracture.of(wall)["ny"]
	wall.wear.resize(nx * ny)
	for k in nx * ny:
		if k / nx < ny - 1 and k % nx != nx / 2:
			wall.gone |= 1 << k
			wall.wear[k] = 1.0
	for i in nx:
		wall.gone |= 1 << i
		wall.wear[i] = 1.0
	var had := Fracture.lost_share(wall)
	var body: MemberBody = w.building.bodies[wall.id]
	w.building._after_loss(wall, body, wall.rest.origin)
	check(w.building.has_major_motion(), "while it gives way the match waits")
	await d.seconds(0.1)
	var early := Fracture.lost_share(wall)
	await d.seconds(4.0)
	var late := Fracture.lost_share(wall) if wall.is_intact() else 1.0
	check(early < late and late > had, "bricks hanging from a thread come down one after the other (%.2f, %.2f, %.2f)" % [had, early, late])
	check(not w.building._fraying.has(wall.id), "and then it is quiet")
	var slab := w.building.graph.find("L3/slab/01")
	w.building.damage_member(slab.id, slab.max_hp * 0.3, slab.rest.origin)
	var hole := Fracture.lost_share(slab)
	await d.seconds(2.0)
	check(slab.is_intact() and Fracture.lost_share(slab) < hole + 0.1 and hole > 0.05, "a floor held all round keeps standing around its hole (%.2f, %.2f)" % [hole, Fracture.lost_share(slab)])


func y03_heap_on_a_floor() -> void:
	var w := await load_game()
	var slab := w.building.graph.find("L3/slab/01")
	var lying := PackedFloat32Array()
	lying.resize(Fracture.of(slab)["cells"].size())
	var spot := Fracture.cell_at(slab, Vector2(0.3, 0.2))
	lying[spot] = 40.0
	check(PanelLoad.give(slab, lying, 0.1)["worst"] < 1.0, "four tonnes in one place are what a floor is made for")
	lying[spot] = 900.0
	var fell := 0
	for i in 30:
		var now := PanelLoad.give(slab, lying, 0.1)
		for k: int in now["fell"]:
			lying[k] = 0.0
			fell += 1
		if not now["changed"]:
			break
	check(fell >= 1 and slab.gone >> spot & 1 == 1, "ninety tonnes break through where they lie (%d tiles)" % fell)
	check(Fracture.lost_share(slab) < 0.5, "and leave the rest of the floor (%.2f gone)" % Fracture.lost_share(slab))


func y04_clumps() -> void:
	var w := await load_game()
	var wall := plain_wall(w)
	var cells := PackedInt32Array(range(Fracture.of(wall)["cells"].size()))
	var clumps := Fracture.clumps(wall, cells, 4)
	var sum := 0
	var most := 0
	for c in clumps:
		sum += c.size()
		most = maxi(most, c.size())
	check(sum == cells.size() and most == 4 and clumps.size() < cells.size() / 2, "bricks fall in lumps (%d tiles, %d lumps)" % [sum, clumps.size()])
	var b := w.building
	var had := b.loose.filter(func(l: LooseBody) -> bool: return l is RubbleBody).size()
	var lump := RubbleBody.from_cells(wall, clumps[0])
	lump.transform = Transform3D(Basis(), Vector3(-9.0, 9.0, 20.0))
	b.add_loose(lump)
	await d.seconds(0.6)
	check(is_instance_valid(lump) and lump.cells.size() == clumps[0].size(), "which hold together in the air")
	await d.seconds(2.5)
	var pieces := b.loose.filter(func(l: LooseBody) -> bool: return l is RubbleBody).size() - had
	check(not is_instance_valid(lump) and pieces >= 2, "and break up where they land (%d pieces)" % pieces)


func y05_next_door() -> void:
	var w := await load_game()
	var g := w.building.graph
	var wall := plain_wall(w)
	var foot := wall.rest * Vector3(0, -wall.size.y * 0.5, 0)
	var sound := g.members.map(func(m: StructuralMember) -> float: return m.hp)
	w.building.damage_member(wall.id, 30.0, foot)
	var kinds := {}
	for m in g.members:
		if m.hp < sound[m.id] and m != wall and m.host_id < 0:
			kinds[m.kind] = int(kinds.get(m.kind, 0)) + 1
	check(kinds.has("slab") and not kinds.has("column"), "a hard blow at the foot of a wall is felt by the floor beside it, not by columns (%s)" % kinds)
	var other := plain_wall(w, 3)
	var before := g.members.map(func(m: StructuralMember) -> float: return m.hp)
	w.building.damage_member(other.id, 30.0, other.rest.origin)
	var touched := 0
	for m in g.members:
		touched += int(m.hp < before[m.id] and m.host_id < 0)
	check(touched == 1, "one in the middle of a wall stays there (%d)" % touched)


func y06_punched_through() -> void:
	var w := await load_game()
	var b := w.building
	var wall := plain_wall(w)
	var out := wall.rest.basis.z.normalized()
	if out.dot(wall.rest.origin) < 0.0:
		out = -out
	var stone := RubbleBody.from_cells(plain_wall(w, 2), PackedInt32Array([16]))
	stone.mass = 900.0
	stone.brittle = false
	stone.transform = Transform3D(Basis(), wall.rest.origin + out * 2.5)
	b.add_loose(stone)
	b.throw_debris(stone, -out * 24.0)
	var least := 24.0
	for i in 30:
		await physics_frame
		if is_instance_valid(stone) and (stone.position - wall.rest.origin).dot(out) < -0.8:
			least = -stone.linear_velocity.dot(out)
			break
	check(least < 23.0 and least > 1.0, "something fast goes through a wall and loses speed (24 to %.1f m/s)" % least)
	check(wall.is_intact() and wall.gone != 0 and Fracture.lost_share(wall) < 0.45, "and leaves a hole of its own size (%.2f of the wall)" % Fracture.lost_share(wall))


func y07_mended_tiles() -> void:
	var w := await load_game()
	var b := w.building
	var wall := plain_wall(w)
	var body: MemberBody = b.bodies[wall.id]
	var whole := body.get_shape_owners().size()
	b.damage_member(wall.id, wall.max_hp * 0.4, wall.rest.origin)
	await d.seconds(2.0)
	var holes := Fracture.lost_share(wall)
	check(holes > 0.1 and body.get_shape_owners().size() > whole, "collision follows the tiles (%d shapes)" % body.get_shape_owners().size())
	var steps := 0
	while (wall.gone != 0 or wall.hp < wall.max_hp) and steps < 60:
		b.mend_member(wall.id, wall.max_hp * 0.05, wall.rest.origin)
		steps += 1
	check(wall.gone == 0 and wall.wear.is_empty() and steps > 3, "mending closes it bit by bit (%d steps)" % steps)
	check(body.get_shape_owners().size() == whole, "and the wall is one piece again")


func y08_shared_work() -> void:
	var w := await load_game()
	var meshes := {}
	var chunks := 0
	for m in w.building.graph.members:
		if Fracture.applies(m):
			for k in Fracture.of(m)["cells"].size():
				if float(Fracture.of(m)["cells"][k]["body"]) >= RubbleBody.LEAST_CELL:
					chunks += 1
					meshes[Fracture._mesh_key(m, Fracture._families[Fracture.of(m)["family"]], k)] = true
	check(chunks > 10000 and meshes.size() < 1500, "%d possible chunks share %d shapes" % [chunks, meshes.size()])
	for key in ["L0/column/00", "L0/column/01", "L0/column/02", "L0/column/10", "L0/column/11", "L0/column/12"]:
		remove_member(w, key)
	var most := 0
	var waited := false
	for i in 900:
		await physics_frame
		most = maxi(most, w.building.loose.size())
		waited = waited or not w.building._letting_go.is_empty()
		if w.standing_share() < 0.2 and w.building._letting_go.is_empty():
			break
	await d.seconds(1.0)
	check(waited and w.building._letting_go.is_empty(), "a falling wing lets go over several ticks, completely")
	check(w.standing_share() < 0.2, "and all of it comes down (%.2f)" % w.standing_share())
	var orphans := 0
	for c in w.building.get_children():
		orphans += int(c is MeshInstance3D and c.position.y > 1.0)
	check(orphans == 0, "nothing is left hanging in the air (%d)" % orphans)

# --- Water and gas --------------------------------------------------------------------------------

func pipe_index(w: GameWorld, key: String) -> int:
	for i in w.plumbing._sections.size():
		if w.building.graph.members[w.plumbing._sections[i]["id"]].key == key:
			return i
	return -1


func z01_pipes() -> void:
	var w := await load_game()
	var p := w.plumbing
	check(p._sections.size() > 60 and p._sections.all(func(s: Dictionary) -> bool: return w.building.graph.members[s["id"]].host_id >= 0),
			"%d sections of pipe hang on walls and columns" % p._sections.size())
	await d.seconds(1.0)
	check(p.leaks.is_empty() and p.puddles.is_empty(), "nothing leaks in a sound building")
	var tap := pipe_index(w, "L0/water_pipe/tap_n0")
	d.main.game.active_worker.teleport(Vector3(0, 0.05, 20.0))
	w.building.damage_member(p._sections[tap]["id"], 14.0, Vector3.ZERO)
	await d.seconds(0.6)
	check(p.leaks.has(tap) and p.leaks[tap]["share"] < 1.0, "a dented pipe seeps")
	remove_member(w, "L0/water_pipe/tap_n0")
	await d.seconds(0.6)
	check(p.leaks.has(tap) and p.leaks[tap]["share"] == 1.0, "a broken one runs")
	await d.seconds(4.0)
	check(p.puddles.size() == 1 and p.puddles[0]["r"] > 1.0 and absf((p.puddles[0]["at"] as Vector3).y) < 0.2, "and leaves a puddle of %.1f m on the floor" % (p.puddles[0]["r"] if not p.puddles.is_empty() else 0.0))
	remove_member(w, "L0/water_pipe/riser_w")
	await d.seconds(0.6)
	check(not p.leaks.has(tap) and p.leaks.has(pipe_index(w, "L0/water_pipe/riser_w")), "with the main gone it comes out there, and everything above is dry")
	remove_member(w, "L1/water_pipe/run_n0")
	await d.seconds(0.6)
	check(p.leaks.size() == 1, "a pipe without water breaks quietly")
	p.next_turn()
	await d.seconds(0.8)
	check(p.leaks.is_empty() and p.puddles.is_empty(), "somebody closes the valve between two turns")


func z02_gas() -> void:
	var bangs := []
	for wait: float in [0.7, 9.0]:
		var w := await load_game()
		var p := w.plumbing
		d.main.game.active_worker.teleport(Vector3(0, 0.05, 20.0))
		var seen := [0, 0.0]
		w.building.exploded.connect(func(_at: Vector3, r: float) -> void:
			seen[0] += 1
			seen[1] = maxf(seen[1], r))
		remove_member(w, "L0/gas_pipe/tap_s5")
		await d.seconds(wait)
		var room := p.room_of(Vector3(8, 1, 4))
		var much := p.gas[room]
		var before := w.building.graph.intact_count()
		w.effects.sparks(Vector3(10.0, 1.0, 3.0), 5)
		await d.seconds(1.0)
		# (A big bang takes the pipe that fed this leak along. Then it burns further back.)
		check(p.leaks.values().any(func(l: Dictionary) -> bool: return l["burning"]), "a spark in the room lights the leak (%.0f%% gas)" % (much * 100.0))
		bangs.append([much, seen[0], seen[1], before - w.building.graph.intact_count()])
	check(bangs[0][1] == 0, "a little gas only flashes")
	check(bangs[1][1] > 0, "a room full of it goes off (radius %.1f m, %d components lost)" % [bangs[1][2], bangs[1][3]])


func z03_fire_and_water() -> void:
	var w := await load_game()
	var p := w.plumbing
	d.main.game.active_worker.teleport(Vector3(0, 0.05, 20.0))
	var tap := pipe_index(w, "L0/gas_pipe/tap_s5")
	remove_member(w, "L0/gas_pipe/tap_s5")
	await d.seconds(0.4)
	w.effects.fire(p.jet_of(tap)[0], 3, 0.5, 0.5)
	await d.seconds(0.3)
	var x := d.main.game.active_worker
	x.teleport(Vector3((p.jet_of(tap)[0] as Vector3).x - 0.3, 0.05, 1.6))
	x._footing = 0.0
	var fell := false
	for i in 40:
		await physics_frame
		fell = fell or x.is_down()
	check(fell, "whoever stands in burning gas leaves")
	# A water jet next to it.
	var water := pipe_index(w, "L0/water_pipe/tap_s4")
	(p._sections[water] as Dictionary)["from"] = (p._sections[tap]["from"] as Vector3) + Vector3(-1.2, 0, 0.4)
	(p._sections[water] as Dictionary)["to"] = (p._sections[tap]["from"] as Vector3) + Vector3(1.0, 0, 0.4)
	(p._sections[tap] as Dictionary)["from"].z = 3.0  # (Away from the wall, so that it still stands by then.)
	(p._sections[water] as Dictionary)["from"].z = 3.4
	(p._sections[water] as Dictionary)["to"].z = 3.4
	remove_member(w, "L0/water_pipe/tap_s4")
	await d.seconds(4.2)
	check(p.leaks.has(tap) and not p.leaks[tap]["burning"], "water puts it out, and the gas goes on leaking")
	p.leaks.erase(water)
	p._shut[water] = 1.0
	(p._sections[tap] as Dictionary)["from"].z = 0.23
	var wall := w.building.graph.find("L0/partition_z0/5")
	var hp := wall.hp
	w.effects.fire(p.jet_of(tap)[0], 3, 0.5, 0.5)
	await d.seconds(3.5)
	check(wall.hp < hp - 5.0 or not wall.is_intact(), "burning gas eats the wall behind it (%.0f of %.0f)" % [wall.hp, hp])
	check(p.leaks.values().any(func(l: Dictionary) -> bool: return l["burning"]), "and burns on when that takes the next pipe down")

func z04_water_and_people() -> void:
	var w := await load_game()
	var p := w.plumbing
	d.main.game.dismiss_mates()
	var x := d.worker()
	p._wet(-99, Vector3(0, 1, 15.0), 3.0, 60.0)
	await d.seconds(6.0)
	var falls := [0, 0]
	for run in 2:
		for i in 6:
			x.teleport(Vector3(-2.6, 0.05, 15.0))
			x._footing = 0.0
			x.input.move = Vector3.RIGHT
			x.input.run = run == 1
			for k in 70:
				await physics_frame
				if x.is_down():
					falls[run] += 1
					break
	x.input.move = Vector3.ZERO
	check(falls[0] == 0 and falls[1] >= 2, "walking through water is safe, running is not (%d and %d of 6 fell)" % falls)
	x.teleport(Vector3(0.5, 0.05, 15.0))
	x._footing = 0.0
	await d.seconds(0.2)
	w.effects.sparks(Vector3(1.0, 0.3, 15.0), 5)
	await d.frames(3)
	check(x.is_down(), "a live cable in the water finds everybody")

# --- Residents ------------------------------------------------------------------------------------

func residents(w: GameWorld) -> Array[Protester]:
	d.main.game.dismiss_mates()
	await d.seconds(1.0)
	for p in w.protests.people:
		p.set_physics_process(false)
		p.teleport(Vector3(-20.0 - p.index * 1.5, 0.05, 10.0))
	return w.protests.people


func put(p: Protester, at: Vector3, towards: Vector3) -> void:
	p.teleport(at)
	p.facing = (towards - at).slide(Vector3.UP).normalized()


func a01_residents() -> void:
	var w := await load_game(false)
	var people := w.protests.people
	check(people.size() == 2 and people.all(func(p: Protester) -> bool: return p.level == 0), "two residents live on the first floor")
	check(w.workers.size() + 2 == w.everybody.size() and not w.workers.any(func(x: Worker) -> bool: return x is Protester), "they belong to neither crew")
	var at := people[0].global_position
	await d.seconds(2.0)
	check(w.protests.duty < 0 and people[0].global_position.distance_to(at) < 0.5, "they wait until somebody starts work")
	d.main.game.advance()
	await d.seconds(4.0)
	check(w.protests.duty == 0 and people.any(func(p: Protester) -> bool: return p.global_position.distance_to(at) > 1.0), "and then they are about")
	check(w.protests.map_of(0).path(Vector3(0, 0, 12), Vector3(8, 0, 5)).size() > 10, "they find their way through the doors")


func a02_pushing() -> void:
	var w := await load_game()
	var p: Protester = (await residents(w))[0]
	var x := d.worker()
	var g := w.building.graph
	# Through a window. (Not everybody lands on the same side of the same table.)
	var outside := 0
	var glass := ["L0/wall_north/4/window", "L0/wall_west/3/window", "L0/wall_north/1/window", "L0/wall_east/3/window"]
	for key: String in glass:
		var m := g.find(key)
		x.teleport(w.protests.map_of(0).spot((m.rest.origin - m.rest.basis.z * 2.0) * Vector3(1, 0, 1)) + Vector3(0, 0.05, 0))
		x._footing = 0.0
		await d.seconds(0.3)
		put(p, x.global_position - m.rest.basis.z * 0.9, x.global_position)
		if p.window_for(x).is_empty():
			print("    no window from ", x.global_position)
		p.push(x)
		await d.seconds(1.5)
		var r := w.building.blueprint.footprint
		if not r.has_point(Vector2(x.body_position().x, x.body_position().z)):
			outside += 1
		await d.seconds(2.5)
	check(outside == 4, "whoever stands by a window leaves through it, whatever their build (%s, %d of 4)" % [x.look.body, outside])
	# Down the stairs.
	var up := w.protests.map_of(0).on_stairs(2.4)
	x.teleport(up + Vector3(0, 0.05, 0))
	x._footing = 0.0
	await d.seconds(0.3)
	put(p, up + Vector3(0.9, 0.5, 0), up)
	var high := x.global_position.y
	check(p.drop_for(x).x < -0.6, "they know which way is down")
	p.push(x)
	await d.seconds(2.5)
	check(x.global_position.y < high - 1.0, "and whoever stands on the stairs goes there (%.1f to %.1f m)" % [high, x.global_position.y])
	# In the open.
	x.teleport(Vector3(0, 0.05, 14.0))
	x._footing = 0.0
	await d.seconds(0.3)
	put(p, Vector3(0, 0.05, 13.1), x.global_position)
	var before := x.global_position
	p.push(x)
	await d.seconds(0.8)
	check(x.body_position().distance_to(before) > 1.0, "elsewhere it is a step back, or three (%.1f m)" % x.body_position().distance_to(before))
	check(not p._may_push(x), "after that they leave them alone for a moment")


func a03_running_into_them() -> void:
	var w := await load_game()
	var p: Protester = (await residents(w))[0]
	var x := d.worker()
	x.teleport(Vector3(-3.0, 0.05, 17.5))
	put(p, Vector3(0, 0.05, 17.5), x.global_position)
	await d.seconds(0.2)
	x.input.move = Vector3.RIGHT
	await d.seconds(1.2)
	check(x.global_position.x < -0.4 and p.state == Worker.State.NORMAL, "one cannot walk through a resident (%.1f)" % x.global_position.x)
	x.teleport(Vector3(-3.5, 0.05, 17.5))
	x.input.move = Vector3.RIGHT
	x.input.run = true
	await d.seconds(0.9)
	check(p.is_down(), "running into one works")
	x.input.move = Vector3.ZERO
	x.input.run = false


func a04_doorway() -> void:
	var w := await load_game()
	var p: Protester = (await residents(w))[0]
	var x := d.worker()
	x.teleport(Vector3(1.7, 0.05, 16.0))
	var before := w.building.loose.size()
	var door := w.building.graph.find("L0/wall_south/3")
	p.set_physics_process(true)
	put(p, Vector3(1.7, 0.05, 6.5), x.global_position)
	w.protests.no_nails = 0.0
	p.take_up(Protester.Job.BLOCK, 12.0)
	for post: Dictionary in w.protests._posts[0]:
		if post["wall"] == door.id:
			p.post = post
	await d.seconds(3.0)
	check(p.gesture in [Worker.Gesture.BLOCK, Worker.Gesture.HAMMER], "a resident stands in the doorway")
	await d.seconds(4.5)
	check(w.building.loose.size() == before + 1 and not w.protests._barricades.is_empty(), "and then nails it up")
	if w.protests._barricades.is_empty():
		return
	p.set_physics_process(false)
	p.teleport(Vector3(-20, 0.05, 10))
	var wood: LooseBody = w.protests._barricades[0]["body"]
	x.teleport(Vector3(1.7, 0.05, 13.5))
	x.input.move = Vector3.FORWARD
	await d.seconds(2.0)
	check(x.global_position.z > 9.0, "nobody walks through that")
	x.input.run = true
	var tries := 0
	while is_instance_valid(wood) and wood.building != null and tries < 6:
		x.teleport(Vector3(1.7, 0.05, 13.0))
		await d.seconds(0.9)
		tries += 1
	check(tries in [2, 3, 4], "it takes a few runs at it (%d)" % tries)
	x.input = WorkerInput.new()
	# The next one falls with the wall.
	w.protests.nail_up(w.protests._posts[0].filter(func(e: Dictionary) -> bool: return e["wall"] == door.id)[0])
	wood = w.protests._barricades[-1]["body"]
	remove_member(w, "L0/wall_south/3")
	await d.seconds(0.5)
	check(not is_instance_valid(wood) or wood.building == null or not wood.freeze, "and it comes down with its wall")


func a05_borrowing() -> void:
	var w := await load_game()
	var p: Protester = (await residents(w))[0]
	var x := d.worker()
	x.teleport(Vector3(0, 0.05, 11.0))
	var id: String = x.tools()[0]
	d.equip(id)
	await d.seconds(0.2)
	put(p, Vector3(0, 0.05, 8.0), x.global_position)
	p.set_physics_process(true)
	p.whom = x
	p.take_up(Protester.Job.STEAL, 8.0)
	await d.seconds(1.5)
	check(p.loot == id and not x.has_tool(id) and not id in x.tools(), "a resident walks off with the %s" % id)
	check(p.held_tool() == id and not p._sign.visible, "and holds it instead of the sign")
	await d.seconds(2.0)
	check(p.global_position.distance_to(x.global_position) > 5.0, "a good distance away (%.0f m)" % p.global_position.distance_to(x.global_position))
	p.knock(Vector3.UP * 4.0, 1.0)
	check(x.has_tool(id) and p.loot == "", "until somebody knocks them over")
	p.take(x, id)
	p._loot_left = 0.5
	await d.seconds(0.8)
	check(x.has_tool(id), "or they lose interest")


func a06_borrowing_a_vehicle() -> void:
	var w := await load_game()
	var p: Protester = (await residents(w))[0]
	var x := d.worker()
	x.teleport(Vector3(0, 0.05, -14.0))
	var v := w.vehicles[0]
	var was := v.global_position
	p.set_physics_process(true)
	put(p, was + Vector3(4, -0.7, 0), was)
	p.take_up(Protester.Job.HIJACK, 45.0)
	p._car = v
	await d.seconds(2.0)
	check(v.pilot == p, "a resident gets into the %s" % v.tool_id)
	await d.seconds(14.0)
	check(v.global_position.distance_to(was) > 20.0, "and it ends up %.0f m away" % v.global_position.distance_to(was))
	for i in 600:
		await physics_frame
		if v.pilot == null:
			break
	check(v.pilot == null, "where they leave it")
	# With somebody in the seat.
	v.send_home()
	await d.seconds(0.5)
	x.set_role("operator")
	x.teleport(v.step_off())
	await d.seconds(0.3)
	check(v.board(x), "an operator takes the seat")
	put(p, was + Vector3(4, -0.7, 0), was)
	await d.seconds(0.1)
	p.take_up(Protester.Job.HIJACK, 45.0)
	p._car = v
	await d.seconds(2.6)
	check(v.pilot == p and x.state != Worker.State.OPERATING, "and is helped out of it")
	x.teleport(v.global_position + v.global_basis.x * 1.8 - Vector3(0, 0.6, 0))
	x.set_role("fixer")
	await physics_frame
	x.input.grab = true
	await d.frames(4)
	check(v.pilot == null and p.is_down(), "anybody can pull a resident out again")


func a07_next_turn() -> void:
	var w := await load_game()
	var people := await residents(w)
	var x := d.worker()
	people[0].take(x, x.tools()[0])
	w.protests.nail_up(w.protests._posts[0][0])
	var n := w.building.loose.size()
	w.protests.next_turn()
	check(x.mislaid.is_empty() and people[0].loot == "", "between turns everything goes back to its owner")
	check(w.building.loose.size() == n - 1 and w.protests._barricades.is_empty(), "and the doors are open again")
	check(people[0].global_position.distance_to(w.protests.home(0, 0)) < 2.0, "and the residents are at home")

func a08_no_wake() -> void:
	# Whoever is moved from one place to another must not take the furniture along.
	var w := await load_game()
	var people := await residents(w)
	var table: LooseBody = null
	for b in w.building.loose:
		if "table" in b.name and b.global_position.y < 3.0 and (table == null or b.mass > table.mass):
			table = b
	check(table != null, "there is a table downstairs")
	if table == null:
		return
	var worst := 0.0
	for who: Worker in [people[0], d.worker()]:
		var from := table.global_position
		who.teleport(from * Vector3(1, 0, 1) + Vector3(0.35, 0.05, 0))
		await d.frames(2)
		who.teleport(Vector3(from.x, 0.05, 20.0))
		for i in 30:
			await physics_frame
			worst = maxf(worst, table.linear_velocity.length())
	check(worst < 6.0, "it stays where it is when somebody leaves in a hurry (%.0f m/s)" % worst)
