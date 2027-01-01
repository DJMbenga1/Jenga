extends SceneTree
## Plays with simulated key presses and mouse clicks: menus, movement, aiming, tools, pause, rematch.
## Must run headless, where the pointer follows simulated events instead of the real mouse. The headless
## window is tiny, so positions are converted from interface to window coordinates.
## godot --headless --fixed-fps 60 --path . -s res://tests/input_test.gd

var main: Main
var failed: int = 0
var passed: int = 0
var pointer := Vector2(800, 450)


func _init() -> void:
	_run()


func check(ok: bool, what: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func wait(s: float) -> void:
	for i in maxi(2, int(s * 60.0)):
		await physics_frame


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key(code, true)
	await wait(0.05)
	key(code, false)
	await wait(0.1)


func hold(code: Key, s: float) -> void:
	key(code, true)
	await wait(s)
	key(code, false)
	await wait(0.1)


func point(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.relative = at - pointer
	pointer = at
	Input.parse_input_event(e)
	await wait(0.05)


func click(at: Vector2, s := 0.06, button := MOUSE_BUTTON_LEFT) -> void:
	await point(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = root.get_final_transform() * at
		e.global_position = e.position
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
		Input.parse_input_event(e)
		await wait(s if down else 0.1)


func press(text: String) -> void:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			await click(b.get_global_transform_with_canvas() * (b.size * 0.5))
			await wait(0.2)
			return
	check(false, "button '%s' is on screen" % text)


func phase() -> String:
	return MatchController.Phase.keys()[main.game.phase]


func _run() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await wait(0.5)
	await press("CONTROLS")
	await press("BACK")
	await press("START MATCH")
	check(phase() == "PLANNING" and not main.menus.is_open(), "START MATCH begins planning")
	main.world.building.graph.synchronous = true
	main.world.protests.stay_away = true
	await tap(KEY_ENTER)
	check(phase() == "SABOTAGE", "Enter starts work early (%s)" % phase())

	var w := main.game.active_worker
	var from := w.global_position
	await hold(KEY_W, 0.6)
	var moved := w.global_position - from
	check(moved.dot(-main.camera.toward_camera()) > 1.0, "W walks up the screen (%s)" % moved.snapped(Vector3.ONE * 0.1))
	await tap(KEY_E)
	await wait(1.0)
	from = w.global_position
	await hold(KEY_W, 0.5)
	moved = w.global_position - from
	check(main.camera.quarter == 1 and moved.dot(-main.camera.toward_camera()) > 0.8, "E turns the view, and W follows it")
	await tap(KEY_Q)
	key(KEY_SPACE, true)
	await wait(0.12)
	check(w.global_position.y > 0.3, "Space jumps")
	key(KEY_SPACE, false)
	await wait(1.0)

	# Stand before a ground floor wall, point at it, set the jackhammer on it.
	w.teleport(Vector3(-7.0, 0.05, 10.4))
	await wait(1.5)
	var wall: MemberBody
	for m in main.world.building.graph.members:
		if m.level == 0 and m.kind == "wall" and absf(m.rest.origin.x - w.global_position.x) < 2.0 \
				and w.chest().distance_to(m.rest * (m.rest.affine_inverse() * w.chest()).clamp(-m.size * 0.5, m.size * 0.5)) < 2.0:
			wall = main.world.building.body_of(m.id)
	check(wall != null, "a wall is in reach")
	var spot := wall.member.rest.origin + Vector3(0, -2.0, 0.25)
	for box in MemberBody.shape_boxes(wall.member):
		if box["size"].x > 0.8 and box["size"].y > 1.0:
			spot = wall.member.rest * (box["offset"] as Vector3) + Vector3(0, 0, 0.25)
			# Below the flower boxes.
			spot.y = 0.5
			break
	# Some spot of it that nothing hangs in front of.
	for step in 24:
		var at := wall.member.rest * Vector3(wall.member.size.x * (-0.42 + 0.12 * (step % 8)), 0, 0.25)
		at.y = 0.6 + 0.7 * floorf(step / 8.0)
		if at.distance_to(w.global_position) > 2.6:
			continue
		spot = at
		await point(main.camera.unproject_position(spot))
		await wait(0.1)
		if main.player.target.get("body") == wall and main.player.target["in_reach"]:
			break
	check(main.player.target.get("body") == wall and main.player.target["in_reach"],
			"pointing names it (%s, %s)" % [main.player.target.get("label", "nothing"), main.player.target.get("value", 0)])
	var id := wall.member.id
	await tap(key_of(w, "drill"))
	await click(pointer)
	await wait(0.3)
	check(w.engine == "drill", "a click starts the jackhammer, which keeps running")
	for i in 60:
		if not main.world.building.graph.members[id].is_intact():
			break
		# The view follows whoever holds the tool, so the mouse has to follow the wall, as a player's would.
		await point(main.camera.unproject_position(wall.member.rest * Fracture.nearest_left(wall.member,
				wall.member.rest.affine_inverse() * w.chest())))
		if w.engine == "":
			await click(pointer)
		await wait(0.2)
	check(not main.world.building.graph.members[id].is_intact(), "it goes through the wall it is pointed at, without holding the button")
	check(main.game.ledger.progress() > 0, "and the quota moves (%d)" % main.game.ledger.progress())
	for i in 6:
		if w.engine != "":
			await click(pointer, 0.04)
	check(w.engine == "", "clicking fast switches it off")

	# Indoors, right behind a front wall, from both camera angles.
	var front := main.world.building.body_of(main.world.building.graph.find("L1/wall_east/0").id)
	w.teleport(Vector3(front.member.rest.origin.x - 1.1, 6.05, front.member.rest.origin.z))
	for steep in [true, false]:
		var angle := "from above" if steep else "from the usual angle"
		if main.steep_indoors != steep:
			await tap(KEY_F6)
		await wait(1.4)
		check(main.steep_indoors == steep and main.camera.steep == steep, "F6 changes the angle: " + angle)
		await point(main.camera.unproject_position(Vector3(front.member.rest.origin.x + 0.2, 7.0, w.global_position.z)))
		await wait(0.3)
		check(main.player.target.get("body") == front and main.player.target["in_reach"],
				"%s, pointing at the wall means the wall (%s)" % [angle, main.player.target.get("label", "nothing")])
		await point(main.camera.unproject_position(Vector3(5.5, 6.0, w.global_position.z - 1.0)))
		await wait(0.3)
		check(main.player.target.get("body") != null and main.player.target["body"] != front and w.input.aim_point.y < 11.5,
				"and pointing over it means the room (%s)" % main.player.target.get("label", "nothing"))
	await tap(KEY_F6)
	await wait(0.8)
	w.teleport(ToolRack.AT + Vector3(main.world.rack._place(1), 0.05, 1.4))
	await wait(0.4)
	await tap(KEY_F)
	await wait(0.1)
	check(main.player.tool_id == "bomb", "F at the long box takes the charge")
	await tap(key_of(w, "drill"))
	check(main.player.tool_id == "drill", "%d selects the jackhammer" % (key_of(w, "drill") - KEY_0))
	await tap(key_of(w, "bomb"))
	check(main.player.tool_id == "bomb", "%d selects the charge" % (key_of(w, "bomb") - KEY_0))
	w.teleport(Vector3(0, 0.05, 18))
	await wait(1.5)
	await point(main.camera.unproject_position(w.global_position + Vector3(0, 0, 1.2)))
	await click(pointer)
	check(main.world.live_bombs() == 1, "a click plants it")
	w.teleport(main.world.toolbox.stand_at("girder"))
	await wait(0.4)
	await tap(KEY_F)
	check(not w.has_tool("girder") or w.role == "fixer", "the fixer's box stays shut for others (%s)" % w.role)
	w.set_role("operator")
	w.teleport(main.world.toolbox.stand_at("ball"))
	await wait(0.4)
	await tap(KEY_F)
	check(w.has_tool("ball"), "F at the operator's box takes the bowling ball")
	await tap(KEY_1)
	await tap(KEY_5)
	w.teleport(Vector3(0, 0.05, 24))
	await wait(1.2)
	await point(main.camera.unproject_position(w.global_position + Vector3(-2.0, 0, 1.6)))
	var balls := int(main.game.equipment["ball"])
	await click(pointer)
	check(main.player.tool_id == "ball" and main.game.equipment["ball"] == balls - 1, "5 and a click throw the bowling ball (%s)" % main.player.tool_id)
	await tap(KEY_TAB)
	check(main.game.active_worker != w and main.game.active_worker.team == w.team, "Tab plays the next colleague")
	check(main.game.active_worker.role in Tuning.trades() and main.game.active_worker.has_tool(main.player.tool_id), "who has their own hands full (%s)" % main.player.tool_id)
	await tap(KEY_TAB)
	await tap(KEY_TAB)
	check(main.game.active_worker == w and main.player.tool_id == "ball", "after the whole crew it is the first one again, tool and all")

	var forklift := main.world.vehicles[0]
	w.teleport(forklift.global_position + Vector3(2.0, 0, 0))
	await wait(0.5)
	await tap(KEY_F)
	await wait(0.4)
	check(w.state == Worker.State.OPERATING and forklift.pilot == w, "F climbs into the forklift")
	var parked := forklift.global_position
	var charges := int(main.game.equipment["turbo"])
	await tap(KEY_1)
	check(int(main.game.equipment["turbo"]) == charges - 1 and forklift.turbo.is_on(), "1 fires the turbo from the seat")
	await hold(KEY_S, 1.5)
	check(forklift.global_position.distance_to(parked) > 0.8, "S drives it (%.1f m)" % forklift.global_position.distance_to(parked))
	await tap(KEY_F)
	await wait(0.6)
	check(forklift.pilot == null, "F jumps off")
	for i in 300:
		if w.state == Worker.State.NORMAL:
			break
		await physics_frame
	w.teleport(WreckingCrane.CAB + Vector3(-2.0, 0.05, 0))
	await wait(0.4)
	await tap(KEY_F)
	await wait(0.5)
	check(w.state == Worker.State.OPERATING, "F climbs into the crane")
	var drop := main.world.crane.ball.global_position.y
	await hold(KEY_C, 0.8)
	check(main.world.crane.ball.global_position.y < drop - 3.0, "C lowers the ball (%.0f m to %.0f m)" % [drop, main.world.crane.ball.global_position.y])
	var trolley := main.world.crane._trolley
	await hold(KEY_D, 1.2)
	check(main.world.crane._trolley.distance_to(trolley) > 1.0, "D drives the trolley")
	await tap(KEY_F)
	await wait(0.3)
	check(w.state == Worker.State.NORMAL, "F climbs out")

	await tap(KEY_V)
	check(main.camera.mode == IsoCamera.Mode.EXTERIOR, "V shows the whole building")
	await tap(KEY_V)
	var zoom := main.camera.zoom
	await click(pointer, 0.05, MOUSE_BUTTON_WHEEL_UP)
	check(main.camera.zoom < zoom, "the wheel zooms")
	await tap(KEY_F3)
	check(main.debug.visible, "F3 shows the strain view")
	await tap(KEY_F3)

	await tap(KEY_ESCAPE)
	var clock := main.game.time_left
	await wait(0.5)
	check(paused and is_equal_approx(clock, main.game.time_left), "Esc pauses the clock")
	await press("RESUME")
	check(not paused and not main.menus.is_open(), "RESUME continues")
	# Going home early is for those who have met their quota.
	if not main.game.ledger.is_met():
		await tap(KEY_ENTER)
		check(phase() == "SABOTAGE", "Enter does nothing before the quota is met")
		for i in [0, 1, 4, 5]:
			for level in [6, 5, 4, 3, 2]:
				var m := main.world.building.graph.find("L%d/wall_south/%d" % [level, i])
				if not main.game.ledger.is_met() and m.is_intact():
					main.world.building.damage_member(m.id, 99999.0, m.rest.origin)
	await wait(0.2)
	await tap(KEY_ENTER)
	check(phase() in ["EVACUATION", "DETONATION"], "Enter clocks out (%s)" % phase())
	var t := 0.0
	while main.game.turn_index == 0 and t < 90.0:
		await wait(0.5)
		t += 0.5
	check(main.game.team == 1 and phase() == "PLANNING", "the other team gets the controls")
	check(main.player.worker == main.game.active_worker and main.player.worker.team == 1, "and the keyboard drives its worker")

	for column in ["00", "01", "02", "10", "11", "12"]:
		var m := main.world.building.graph.find("L0/column/" + column)
		if m.is_intact():
			main.world.building.damage_member(m.id, 99999.0, m.rest.origin)
	t = 0.0
	while phase() != "OVER" and t < 90.0:
		await wait(0.5)
		t += 0.5
	check(phase() == "OVER", "collapse ends the match")
	await press("REMATCH")
	check(phase() == "PLANNING" and main.game.turn_index == 0, "REMATCH starts a new one")
	await tap(KEY_ESCAPE)
	await press("MAIN MENU")
	await press("SANDBOX")
	check(phase() == "SANDBOX", "SANDBOX opens from the main menu")
	var old := main.world
	await tap(KEY_R)
	await wait(0.3)
	check(main.world != old and phase() == "SANDBOX", "R rebuilds the sandbox")
	print("\n%d checks passed, %d failed" % [passed, failed])
	quit(failed)


## The number key a tool is on: the kit of the trade first, then what comes out of the boxes.
func key_of(w: Worker, id: String) -> Key:
	return (KEY_1 + w.tools().find(id)) as Key
