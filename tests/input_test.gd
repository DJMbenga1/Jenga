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

	# Stand before a ground floor wall, point at it, hammer it.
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
			spot.y = 1.2
			break
	await point(main.camera.unproject_position(spot))
	await wait(0.1)
	check(main.player.target.get("body") == wall and main.player.target["in_reach"],
			"pointing names it (%s, %s)" % [main.player.target.get("label", "nothing"), main.player.target.get("value", 0)])
	var id := wall.member.id
	await click(pointer, 3.0)
	check(not main.world.building.graph.members[id].is_intact(), "holding the mouse button hammers it down")
	check(main.game.ledger.progress() > 0, "and the quota moves (%d)" % main.game.ledger.progress())

	await wait(0.6)
	await tap(KEY_2)
	check(main.player.tool_id == "bomb", "2 selects the charge")
	await point(main.camera.unproject_position(w.global_position + Vector3(0, 0, 1.2)))
	await click(pointer)
	check(main.world.live_bombs() == 1, "a click plants it")
	await wait(0.6)
	await tap(KEY_3)
	await point(main.camera.unproject_position(w.global_position + Vector3(-2.0, 0, 1.6)))
	await click(pointer)
	check(main.game.equipment["ball"] == 0, "3 and a click throw the bowling ball")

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
