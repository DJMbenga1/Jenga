extends SceneTree
## Walks the building, turns the camera, uses every tool and plays out the first turn, saving
## screenshots on the way.
## godot --path . -s res://tests/play_tour.gd -- <output folder>


func _init() -> void:
	_run()


func _run() -> void:
	var d := TestDriver.new(self)
	d.shots = OS.get_cmdline_user_args()[0]
	await d.boot()
	await d.begin(false)
	var game := d.main.game
	var world := d.main.world
	game.advance()
	await d.seconds(0.4)
	game.time_left = 600.0
	print("entered building: %s" % (await d.climb_to(0) == 0))
	for level in range(1, 5):
		var up := await d.up_one()
		await d.seconds(0.6)
		print("reached storey %d: %s" % [level + 1, up])
		await d.shot("floor%d" % (level + 1))
	for turn in 3:
		d.main.camera.rotate_quarter(1)
		await d.seconds(0.9)
		await d.shot("turn%d" % (turn + 1))
	d.main.camera.rotate_quarter(1)
	await d.seconds(0.9)

	await d.walk_to(Vector3(1.2, 0, 0.0))
	var wall := ""
	var best := 2.2
	for m in world.building.graph.members:
		var gap := m.rest.origin.distance_to(d.worker().chest())
		if m.kind in ["partition", "bearing"] and m.level == 4 and m.is_intact() and gap < best:
			wall = m.key
			best = gap
	print("hammering '%s'" % wall)
	if wall != "":
		print("blows: %d, progress %d" % [await d.hammer(wall), game.ledger.progress()])
	await d.shot("tool_hammer")
	d.worker().facing = Vector3.LEFT
	d.worker().input.aim_valid = false
	await d.use("ball")
	await d.shot("tool_ball")
	await d.use("bomb")
	print("bombs placed: %d, equipment %s" % [world.live_bombs(), game.equipment])
	await d.shot("tool_bomb")
	d.main.debug.toggle()
	await d.seconds(0.5)
	await d.shot("debug")
	d.main.debug.toggle()

	game.time_left = 0.0
	await d.seconds(0.3)
	game.time_left = 0.0
	var last := -1
	var clock := 0.0
	while game.turn_index == 0 and game.phase != MatchController.Phase.OVER and clock < 90.0:
		await d.seconds(0.25)
		clock += 0.25
		if game.phase != last:
			last = game.phase
			print("%.1f s phase %s progress %d/%d" % [clock, MatchController.Phase.keys()[last],
					game.ledger.progress(), game.ledger.quota])
			await d.shot("phase_%s" % MatchController.Phase.keys()[last])
		if is_equal_approx(clock, 1.75):
			await d.shot("blast")
	print("after turn: team %d, phase %s, duck %.2f, standing %.2f" % [game.team,
			MatchController.Phase.keys()[game.phase], world.duck_height_ratio(), world.standing_share()])
	quit()
