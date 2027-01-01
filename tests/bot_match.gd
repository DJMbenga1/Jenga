extends SceneTree
## Two bots play complete matches through ordinary worker input, then ask for a rematch.
## godot [--headless --fixed-fps 60] --path . -s res://tests/bot_match.gd -- <matches> [output folder]

const MAX_TURNS := 30

var d: TestDriver
var worst_settle: float = 0.0


func _init() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[2]) if args.size() > 2 else 3)
	d = TestDriver.new(self)
	d.shots = args[1] if args.size() > 1 and args[1] != "-" else ""
	await d.boot()
	for i in int(args[0]):
		await play(i)
	quit()


func play(index: int) -> void:
	await d.begin(false)
	var game := d.main.game
	if d.shots == "":
		d.main.world.building.graph.synchronous = true
	var result := {}
	game.match_ended.connect(func(r: Dictionary) -> void: result.merge(r))
	var clock := 0.0
	while result.is_empty() and game.turn_index < MAX_TURNS:
		clock += await turn(index)
	print("match %d: %s after %d turns, about %.0f min of play | %s" % [index + 1,
			"no result" if result.is_empty() else "%s loses" % UiTheme.TEAM_NAMES[result["loser"]],
			game.turn_index + 1, clock / 60.0, result])
	await d.seconds(1.0)
	await d.shot("m%d_report" % index)


## One team's turn. Returns its length in seconds.
func turn(index: int) -> float:
	var game := d.main.game
	var world := d.main.world
	var number := game.turn_index
	var start := Engine.get_physics_frames()
	game.advance()
	await d.seconds(0.2)
	var level := randi() % 6
	var reached := -1
	if randf() < 0.6:
		reached = await d.climb_to(level)
	else:
		reached = await d.ride_to(level)
	if reached < 0:
		print("    could not get in, stopped at %s, %s, carrying %s" % [d.worker().global_position.snapped(Vector3.ONE * 0.01),
				Worker.State.keys()[d.worker().state], d.worker().carried])
		await d.shot("m%d_t%d_blocked" % [index, number])
	var spots := [Vector3(2.6, 0, 1.4), Vector3(-2.6, 0, 1.4), Vector3(2.2, 0, 5.4), Vector3(-2.2, 0, 5.4)]
	await d.walk_to(spots.pick_random(), 4.0)
	# Cautious crews support first, careless ones never do.
	if randf() < 0.45:
		for id: String in ["jack", "tower", "brace"]:
			d.worker().input.aim_valid = false
			await d.use(id)
			await d.walk_to(spots.pick_random(), 3.0)
	if randf() < 0.2:
		await swing_crane()
	elif randf() < 0.2:
		await drive_in()
	var explosives := ["bomb", "bomb", "barrel", "rocket", "gas", "thumper", "winch"]
	explosives.shuffle()
	for i in 3:
		if game.phase != MatchController.Phase.SABOTAGE or game.ledger.is_met():
			break
		d.worker().input.aim_valid = false
		d.worker().facing = [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK].pick_random()
		await d.use(explosives[i])
		if explosives[i] == "thumper":
			await d.seconds(3.0)
			d.worker().stop_engine()
		await d.walk_to(spots.pick_random(), 3.0)
	var guard := 0
	while game.phase == MatchController.Phase.SABOTAGE and not game.ledger.is_met() and guard < 14:
		guard += 1
		var key := nearest_target()
		if key == "":
			if not await d.walk_to(spots.pick_random(), 3.0):
				continue
		else:
			var m := world.building.graph.find(key)
			if d.gap_to(m) > 2.0:
				var there := (m.rest * (m.rest.affine_inverse() * d.worker().chest()).clamp(-m.size * 0.5, m.size * 0.5))
				await d.walk_to(there, 3.0, false, 1.3)
			if d.gap_to(m) < 2.3:
				await d.drill(key, 6.0)
	if index == 0 and number < 6:
		await d.shot("m0_t%d_inside" % number)
	game.advance()
	await d.walk_to(Vector3(-1.75, 0, 14.4), 4.0, true)
	var t := 0.0
	var settle_start := -1.0
	var waited := 0.0
	var points := ""
	while game.turn_index == number and game.phase != MatchController.Phase.OVER and t < 150.0:
		if game.phase == MatchController.Phase.SABOTAGE:
			game.time_left = 0.0
		points = "%4d/%d" % [game.ledger.turn_points(), game.ledger.quota]
		await d.seconds(0.1)
		t += 0.1
		if game.phase == MatchController.Phase.SETTLING:
			settle_start = t if settle_start < 0.0 else settle_start
			waited = t - settle_start
		if index == 0 and int(t * 10.0) % 60 == 30:
			await d.shot("m0_t%d_%02d" % [number, int(t)])
	worst_settle = maxf(worst_settle, waited)
	if game.misses[number % 2] > 0 and game.assistance.level > 0:
		points += " (%s)" % game.assistance.title()
	print("  turn %2d %s floor %d | %s points | standing %.2f strain %.2f duck %.2f | settled in %4.1f s, loose %d, awake %d" % [
			number + 1, UiTheme.TEAM_NAMES[number % 2], reached + 1, points,
			world.standing_share(), world.building.graph.max_strain(), world.duck_height_ratio(), waited,
			world.building.loose.size(), world.building.awake_count()])
	return (Engine.get_physics_frames() - start) / 60.0


## A few seconds at the controls, with about as much skill as a first-time player.
func swing_crane() -> void:
	var w := d.worker()
	var c := d.main.world.crane
	w.set_role("operator")
	w.teleport(WreckingCrane.CAB + Vector3(-2.0, 0.05, 0))
	await d.seconds(0.3)
	w.input.interact = true
	await d.seconds(0.6)
	var level := randf_range(5.0, 30.0)
	for i in 14 * 10:
		if w.state != Worker.State.OPERATING:
			return
		var to := Vector3(16.5 + 6.0 * signf(sin(i * 0.055)), 0, -3.0) - c.view.global_position
		to.y = 0.0
		w.input.move = to.limit_length(1.0)
		w.input.climb_down = c.ball.global_position.y > level + 1.0
		await d.seconds(0.1)
	w.input.move = Vector3.ZERO
	w.input.climb_down = false
	w.input.interact = true
	await d.seconds(0.4)
	w.teleport(Vector3(2.6, 0.05, 1.4))


## Through the front of the building with a vehicle, more or less.
func drive_in() -> void:
	var w := d.worker()
	var v: Vehicle = d.main.world.vehicles.pick_random()
	w.set_role("operator")
	w.teleport(v.global_position + Vector3(2.0 if v.tool_id == "forklift" else -1.7, 0.1, 0))
	await d.seconds(0.3)
	w.input.grab = true
	await d.seconds(0.6)
	for i in 80:
		if w.state != Worker.State.OPERATING:
			break
		w.input.drive = Vector2(0.1 * sin(i * 0.2), 1.0)
		w.input.use = v.tool_id != "forklift"
		await d.seconds(0.1)
	w.input.drive = Vector2.ZERO
	w.input.use = false
	w.input.grab = w.state == Worker.State.OPERATING
	await d.seconds(2.5)
	w.teleport(Vector3(2.6, 0.05, 1.4))


func nearest_target() -> String:
	return d.nearest(["partition", "bearing", "wall"], 9.0)
