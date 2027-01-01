extends SceneTree
## Several copies of the real game on one computer, connected to each other. This one hosts and tells the others
## through files what their players do, then compares what they see with what is here.
## godot --headless --path . -s res://tests/net_test.gd [-- lag=80 jitter=30 loss=0.03 only=walk,collapse]
## (Without --fixed-fps: the network runs on real time.)

const PORT := 24991

var main: Main
var passed: int = 0
var failed: int = 0
var lag: float = 0.0
var jitter: float = 0.0
var loss: float = 0.0
var only: PackedStringArray = []
var folder: String = ""
## Folder for pictures. The clients then have a window, off the screen.
var shots: String = ""

## The host's end: number of orders given to each client, and their processes.
var _orders: Dictionary = {}
var _pids: Dictionary = {}

## A client's end.
var _me: String = ""
var _done: int = 0
var _walk_to: Variant = null
var _walk_left: int = 0
var _hold: int = 0
var _hold_input: Dictionary = {}
var _seen: Array = []
var _watch_left: int = 0
var _notes: Array = []


func _init() -> void:
	Engine.max_fps = 60
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		match a.get_slice("=", 0):
			"lag":
				lag = v.to_float()
			"jitter":
				jitter = v.to_float()
			"loss":
				loss = v.to_float()
			"shots":
				shots = v
			"only":
				only = v.split(",")
			"client":
				_me = v
			"folder":
				folder = v
	if _me != "":
		_run_client()
	else:
		_run_host()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func seconds(s: float) -> void:
	var until := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < until:
		await physics_frame


func boot() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await frames(5)
	main.net.only_here = true
	main.net.lag = lag * 0.5
	main.net.jitter = jitter
	main.net.loss = loss


# --- What a computer sees -----------------------------------------------------------------------

func look() -> Dictionary:
	var out := {"state": main.net.state, "seat": main.net.my_seat(), "screen": main.menus.is_open(), "shared": main.shared, "notes": _notes.duplicate()}
	out["players"] = main.net.players.duplicate(true)
	if not main.shared:
		return out
	var g := main.game
	out.merge({"phase": g.phase, "team": g.team, "turn": g.turn_index, "quota": g.ledger.quota, "progress": g.ledger.progress(),
			"left": g.time_left, "equipment": g.equipment, "can_act": g.can_act(), "can_walk": g.can_walk(), "misses": g.misses})
	var states := PackedByteArray()
	var hp := PackedFloat32Array()
	var gone := PackedInt64Array()
	var pictures: Array = []
	for m in main.world.building.graph.members:
		states.append(m.state)
		hp.append(m.hp)
		gone.append(m.gone)
		pictures.append(Fracture.picture(m) if m.gone != 0 else Vector4i.ZERO)
	out["states"] = states
	out["hp"] = hp
	out["gone"] = gone
	out["pictures"] = pictures
	var sag := {}
	for id: int in main.world.building.bodies:
		sag[id] = (main.world.building.bodies[id] as MemberBody).global_position
	out["bodies"] = sag
	var loose := {}
	var points := {}
	for b in main.world.building.loose:
		loose[b.net_id] = b.global_position
		if b is ClusterBody:
			for id in (b as ClusterBody).member_ids:
				points[id] = ((b as ClusterBody).meshes[id] as Node3D).global_position
	out["loose"] = loose
	out["pieces"] = points
	var people: Array = []
	for w in main.world.workers:
		people.append({"at": w.body_position(), "state": w.state, "role": w.role, "pockets": Array(w.pockets), "engine": w.engine, "held": main.world.workers.find(w.held),
				"carried": w.carried.net_id if is_instance_valid(w.carried) else 0, "helping": w.helping.net_id if is_instance_valid(w.helping) else 0,
				"visitor": w.visitor, "played": w.played, "called": w.called, "machine": w.state == Worker.State.OPERATING and is_instance_valid(w.machine)})
	out["people"] = people
	var residents: Array = []
	for w in main.world.protests.people:
		residents.append({"at": w.body_position(), "state": w.state, "gesture": w.gesture, "tool": w.held_tool(), "called": w.called, "machine": w.state == Worker.State.OPERATING and is_instance_valid(w.machine)})
	out["residents"] = residents
	out["mislaid"] = main.world.workers.map(func(w: Worker) -> Array: return Array(w.mislaid))
	var leaks := {}
	for i: int in main.world.plumbing.leaks:
		leaks[i] = main.world.plumbing.leaks[i]["burning"]
	out["leaks"] = leaks
	out["puddles"] = main.world.plumbing.puddles.size()
	out["gas"] = main.world.plumbing.gas.duplicate()
	out["lifts"] = main.world.lifts.map(func(l: Elevator) -> float: return l.global_position.y)
	out["ways"] = [main.world.ladders.filter(func(l: Dictionary) -> bool: return l.has("team")).size(), main.world.routes.lines.size()]
	out["duck"] = main.world.duck.global_position
	if is_instance_valid(main.mirror):
		out["ready"] = main.mirror.ready_
		out["off"] = main.mirror.off
		out["late"] = main.mirror.late
		out["things"] = main.mirror._things.size()
	if is_instance_valid(main.sender):
		out["things"] = main.sender._extras.size()
		out["cost"] = main.sender.cost
	return out


# --- A client -----------------------------------------------------------------------------------

func _run_client() -> void:
	await boot()
	main.net.failed.connect(func(why: String) -> void: _notes.append("failed: " + why))
	main.net.closed.connect(func(why: String) -> void: _notes.append("closed: " + why))
	main.net.note.connect(func(text: String) -> void: _notes.append("note: " + text))
	var idle := Time.get_ticks_msec()
	while true:
		await physics_frame
		_act()
		var path := "%s/%s_%d.order" % [folder, _me, _done + 1]
		if FileAccess.file_exists(path) and not FileAccess.get_file_as_bytes(path).is_empty():
			_done += 1
			idle = Time.get_ticks_msec()
			var order: Array = bytes_to_var(FileAccess.get_file_as_bytes(path))
			if order[0] == "quit":
				main.net.leave()
				await frames(10)
				quit()
				return
			if order[0] == "shot":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(order[1])
			var answer: Variant = _obey(order)
			_write("%s/%s_%d.answer" % [folder, _me, _done], [answer])
		elif Time.get_ticks_msec() - idle > 180000:
			quit(1)
			return


static func _write(path: String, what: Variant) -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_buffer(var_to_bytes(what))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func _obey(o: Array) -> Variant:
	match o[0]:
		"look":
			return look()
		"join":
			main.net.my_name = o[2]
			return main.net.join(o[1])
		"me":
			main.net.change_me(o[1])
		"ask":
			main.net.ask(o[1])
		"leave":
			main.show_title()
		"walk":
			_walk_to = o[1]
			_walk_left = int(o[2] * 60.0)
		"hold":
			# Input for so many ticks: {"use": true, "aim": component id or -number of a loose body, ...}
			_hold_input = o[1]
			_hold = o[2]
		"watch":
			_seen = []
			_watch_left = o[1]
		"seen":
			return _seen
		"key":
			var e := InputEventKey.new()
			e.physical_keycode = o[1]
			e.pressed = true
			main._unhandled_key_input(e)
			return main.world.workers.find(main.watching) if is_instance_valid(main.watching) else -1
		"camera":
			return [main.world.workers.find(main.camera.follow), main.camera.mode, main.cutaway.enabled]
	return true


## What the player at this computer does in this tick. The keyboard has no say.
func _act() -> void:
	if not main.shared or not is_instance_valid(main.mirror) or not is_instance_valid(main.mirror.mine):
		return
	main.player.set_physics_process(false)
	main.player.set_process(false)
	var w := main.mirror.mine
	var i := w.input
	i.move = Vector3.ZERO
	i.use = false
	i.drive = Vector2.ZERO
	if _walk_to != null:
		var to: Vector3 = _walk_to - w.global_position
		to.y = 0.0
		_walk_left -= 1
		if to.length() < 0.25 or _walk_left <= 0:
			_walk_to = null
		else:
			i.move = to.normalized() * clampf(to.length() * 2.0, 0.35, 1.0)
	if _hold > 0:
		_hold -= 1
		for k: String in _hold_input:
			if k == "aim":
				var id: int = _hold_input[k]
				var body: Node3D = main.world.building.bodies.get(id) if id >= 0 else main.mirror.loose.get(-id)
				if is_instance_valid(body):
					i.aim_body = body
					i.aim_point = body.global_position
					i.aim_normal = (w.chest() - i.aim_point).normalized()
					i.aim_valid = true
			elif k == "press":
				if _hold % 12 == 0:
					i.set(_hold_input[k], true)
			else:
				i.set(k, _hold_input[k])
	if _watch_left > 0:
		_watch_left -= 1
		_seen.append(main.world.workers.map(func(v: Worker) -> Vector3: return v.global_position))


# --- The host -----------------------------------------------------------------------------------

func check(ok: bool, what: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])


func wants(what: String) -> bool:
	return only.is_empty() and what != "assistance" or what in only


func spawn(who: String) -> void:
	_orders[who] = 0
	var args: Array = (["--headless"] if shots == "" else ["--position", "6000,6000", "--resolution", "1600x900"]) + ["--path", ProjectSettings.globalize_path("res://"), "-s", "res://tests/net_test.gd",
			"--log-file", "%s/%s.log" % [folder, who], "--", "client=" + who, "folder=" + folder, "lag=%f" % lag, "jitter=%f" % jitter, "loss=%f" % loss]
	_pids[who] = OS.create_process(OS.get_executable_path(), args)


func order(who: String, what: Array, patience := 25.0) -> Variant:
	_orders[who] += 1
	_write("%s/%s_%d.order" % [folder, who, _orders[who]], what)
	var path := "%s/%s_%d.answer" % [folder, who, _orders[who]]
	var until := Time.get_ticks_msec() + patience * 1000.0
	while not FileAccess.file_exists(path):
		if Time.get_ticks_msec() > until:
			print("  (no answer from %s to %s)" % [who, what[0]])
			return null
		await physics_frame
	var bytes := PackedByteArray()
	while bytes.is_empty():
		bytes = FileAccess.get_file_as_bytes(path)
		await physics_frame
	return (bytes_to_var(bytes) as Array)[0]


func shot(who: String, title: String) -> void:
	if shots != "":
		await order(who, ["shot", "%s/%s_%s.png" % [shots, title, who]])


func until(what: Callable, patience := 20.0) -> bool:
	var end := Time.get_ticks_msec() + patience * 1000.0
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await physics_frame
	return false


## Waits until a client sees something. `what` gets what it sees.
func until_seen(who: String, what: Callable, patience := 20.0) -> bool:
	var end := Time.get_ticks_msec() + patience * 1000.0
	while Time.get_ticks_msec() < end:
		var seen: Variant = await order(who, ["look"])
		if seen is Dictionary and what.call(seen):
			return true
		await seconds(0.25)
	return false


## Until nothing moves any more here, and the last news has got through.
func calm(patience := 45.0) -> void:
	var b := main.world.building
	await until(func() -> bool: return b.graph.is_settled() and b.loose.all(func(l: LooseBody) -> bool: return l.sleeping or l.linear_velocity.length() < 0.05), patience)
	await seconds(1.5 + lag * 0.004)


func compare(who: String, when: String) -> void:
	var here := look()
	var there: Variant = await order(who, ["look"])
	# The others are up to 0.3 s behind, and a heap may still be moving. What differs four times in a row is wrong.
	for attempt in 3:
		if not there is Dictionary or not there.has("loose"):
			break
		var off := {}
		for id: int in here["loose"]:
			if not there["loose"].has(id):
				off[id] = "missing"
			elif (here["loose"][id] as Vector3).distance_to(there["loose"][id]) > 0.12:
				var b: LooseBody = main.sender.loose.get(id)
				off[id] = "%.2f m" % (here["loose"][id] as Vector3).distance_to(there["loose"][id])
				if is_instance_valid(b):
					off[id] += " %s, asleep %s, left %d, here %s, last said %s, there %s" % [b.get_script().resource_path.get_file(), b.sleeping, b.net_left,
							here["loose"][id], b.net_place, there["loose"][id]]
		for id: int in there["loose"]:
			if not here["loose"].has(id):
				off[id] = "too many"
		if off.is_empty():
			break
		var awake := 0
		for b in main.world.building.loose:
			awake += int(not b.sleeping)
		print("    (%s, %s, try %d, %d awake: %s)" % [when, who, attempt, awake, off])
		await seconds(1.5)
		here = look()
		there = await order(who, ["look"])
	if not there is Dictionary or not there.has("states"):
		check(false, "%s, %s: sees the building" % [when, who])
		return
	var states_a: PackedByteArray = here["states"]
	var states_b: PackedByteArray = there["states"]
	var wrong := 0
	for i in mini(states_a.size(), states_b.size()):
		wrong += int(states_a[i] != states_b[i])
	var lost := 0
	for s in states_a:
		lost += int(s != 0)
	check(states_a.size() == states_b.size() and wrong == 0, "%s, %s: the same %d components stand (%d gone, %d differ)" % [when, who, states_a.size() - lost, lost, wrong])
	var holes := 0
	for i in mini(states_a.size(), states_b.size()):
		if states_a[i] != 2:
			holes += int(here["gone"][i] != there["gone"][i])
	check(holes == 0, "%s, %s: the same holes in them (%d differ)" % [when, who, holes])
	var missing := 0
	var far := 0
	var worst := 0.0
	for id: int in here["loose"]:
		if not there["loose"].has(id):
			missing += 1
			continue
		var gap := (here["loose"][id] as Vector3).distance_to(there["loose"][id])
		worst = maxf(worst, gap)
		far += int(gap > 0.12)
	var extra := 0
	for id: int in there["loose"]:
		extra += int(not here["loose"].has(id))
	check(missing + extra <= 2, "%s, %s: the same %d loose things (%d missing, %d too many)" % [when, who, here["loose"].size(), missing, extra])
	check(far <= maxi(2, here["loose"].size() / 100), "%s, %s: in the same places (%d of them off, worst %.2f m)" % [when, who, far, worst])
	var askew := 0
	for id: int in here["pieces"]:
		askew += int(not there["pieces"].has(id) or (here["pieces"][id] as Vector3).distance_to(there["pieces"][id]) > 0.3)
	check(askew <= here["pieces"].size() / 50, "%s, %s: %d fallen components where they lie here (%d are not)" % [when, who, here["pieces"].size(), askew])
	var sagged := 0
	var deepest := 0.0
	# Sagging eases in over 0.6 s, and is seen later elsewhere. What still differs after that is wrong.
	for attempt in 4:
		sagged = 0
		deepest = 0.0
		for id: int in here["bodies"]:
			if there["bodies"].has(id):
				var apart := (here["bodies"][id] as Vector3).distance_to(there["bodies"][id])
				if apart > 0.06:
					sagged += 1
					var m := main.world.building.graph.members[id]
					var b: MemberBody = main.world.building.bodies.get(id)
					print("    (try %d: %s %d, %.2f m, hosted by %d, host at %s, there %s, blend %.2f, rest %s)" % [attempt, m.key, id, apart, m.host_id,
							here["bodies"][id], there["bodies"][id], b._blend if b != null else -1.0, m.rest.origin])
				deepest = maxf(deepest, apart)
		if sagged == 0:
			break
		await seconds(1.5)
		here = look()
		there = await order(who, ["look"])
	check(sagged == 0, "%s, %s: the standing ones sag alike (%d do not, by %.2f m at most)" % [when, who, sagged, deepest])
	check(here["phase"] == there["phase"] and here["team"] == there["team"] and here["progress"] == there["progress"] and here["quota"] == there["quota"],
			"%s, %s: same phase, team, quota and progress (%d of %d)" % [when, who, there["progress"], there["quota"]])


func _run_host() -> void:
	folder = ProjectSettings.globalize_path("user://net_test")
	DirAccess.make_dir_recursive_absolute(folder)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + "/" + f)
	await boot()
	print("Several computers. Delay there and back %d ms, up to %d ms uneven, %d%% lost" % [lag, jitter, roundi(loss * 100.0)])
	spawn("anna")
	spawn("bert")
	await _scenario()
	for who: String in _pids:
		if OS.is_process_running(_pids[who]):
			_orders[who] += 1
			_write("%s/%s_%d.order" % [folder, who, _orders[who]], ["quit"])
	await seconds(2.0)
	for who: String in _pids:
		if OS.is_process_running(_pids[who]):
			OS.kill(_pids[who])
	for who: String in _pids:
		var said := FileAccess.get_file_as_string("%s/%s.log" % [folder, who])
		var trouble := Array(said.split("\n")).filter(func(l: String) -> bool: return "SCRIPT ERROR" in l or "Parse Error" in l)
		check(trouble.is_empty(), "%s ran without script errors (%d)" % [who, trouble.size()])
		for l: String in trouble.slice(0, 5):
			print("      " + l)
	print("NET: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func hero() -> Worker:
	return main.world.workers[main.net.my_seat()]


func _scenario() -> void:
	var net := main.net
	# --- The lobby
	check(net.host(PORT), "a site can be opened")
	check(net.is_host() and net.state == NetSession.State.LOBBY and main.menus.is_open(), "and the host is in the lobby")
	var where := "127.0.0.1:%d/%s" % [PORT, net.code]
	await order("anna", ["join", "127.0.0.1:%d/XXXXX" % PORT, "Anna"], 60.0)
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["state"] == 0 and d["notes"].any(func(n: String) -> bool: return "code" in n)), "the wrong code is turned away")
	check(net.players.size() == 1, "and does not take a place")
	await order("anna", ["join", where, "Anna"])
	await order("bert", ["join", where, "Anna"], 60.0)
	check(await until(func() -> bool: return net.players.size() == 3), "two players get in")
	if net.players.size() < 3:
		return
	var peers := {}
	for p: int in net.players:
		peers[net.players[p]["name"]] = p
	check(peers.has("Anna") and peers.has("Anna 2"), "two of the same name can be told apart")
	check(net.team_size(0) == 2 and net.team_size(1) == 1 or net.team_size(1) == 2, "they are spread over the companies")
	check(net.waiting_for() != "" and not net.start_match(), "nothing starts before everybody is ready")
	net.next_setting("crew")
	while int(net.settings["crew"]) != 2:
		net.next_setting("crew")
	net.next_setting("shift")
	# Anna plays for Blue Chip, Bert with the host.
	await seconds(0.6)
	await shot("anna", "1_lobby")
	await order("anna", ["me", {"team": 1, "ready": true}])
	await order("bert", ["me", {"team": 0, "ready": true}])
	await until(func() -> bool: return net.waiting_for() == "" and net.team_size(0) == 2)
	check(net.team_size(0) == 2 and net.team_size(1) == 1, "players choose their company")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["players"].size() == 3), "everybody sees the same list")
	# --- Starting
	check(net.start_match(4711), "the host begins")
	main.player.set_physics_process(false)
	main.world.protests.stay_away = true
	check(await until(func() -> bool: return main.game.phase == MatchController.Phase.PLANNING, 60.0), "all have built the site and the first turn begins")
	check(net.players.values().all(func(p: Dictionary) -> bool: return p["loaded"]), "all three have built the same one")
	for who: String in ["anna", "bert"]:
		check(await until_seen(who, func(d: Dictionary) -> bool: return d.get("phase", 0) == MatchController.Phase.PLANNING), "%s sees the planning phase" % who)
	await seconds(1.0)
	main.game.time_left = 90.0
	for who: String in ["anna", "bert"]:
		await compare(who, "at the start")
	var a: Dictionary = await order("anna", ["look"])
	var b: Dictionary = await order("bert", ["look"])
	check(a["people"][a["seat"]]["visitor"] and not b["people"][b["seat"]]["visitor"], "the company off duty only watches")
	check(a["can_walk"] and not a["can_act"], "but may walk about")
	check(a["people"][b["seat"]]["called"] == "Anna 2" and a["people"][3]["called"] == "", "names are known")
	await shot("anna", "2_planning")
	await shot("bert", "2_planning")
	# --- Off duty
	await order("anna", ["walk", Vector3(4.0, 0, 3.0), 6.0])
	await seconds(6.5)
	var f := main.world.building.blueprint.footprint.grow(1.3)
	var at := main.world.workers[a["seat"]].global_position
	check(not f.has_point(Vector2(at.x, at.z)) and at.distance_to(Site.team_spot(1, 0)) > 4.0, "a visitor walks up to the building and stays out (%.1f, %.1f)" % [at.x, at.z])
	a = await order("anna", ["look"])
	check((a["people"][a["seat"]]["at"] as Vector3).distance_to(main.world.workers[a["seat"]].body_position()) < 0.25, "and is in the same place on both computers")
	var watched: int = await order("anna", ["key", KEY_TAB])
	var cam: Array = await order("anna", ["camera"])
	await seconds(0.2)
	cam = await order("anna", ["camera"])
	await seconds(0.8)
	await shot("anna", "3_watching")
	check(watched == 0 and cam[0] == 0, "Tab follows somebody at work")
	await order("anna", ["key", KEY_TAB])
	await order("anna", ["key", KEY_TAB])
	await seconds(0.2)
	cam = await order("anna", ["camera"])
	check(cam[0] == a["seat"], "and comes back to oneself")
	# --- Moving
	await order("anna", ["ask", "advance"])
	await seconds(0.4 + lag * 0.003)
	check(main.game.phase == MatchController.Phase.PLANNING, "those off duty cannot begin the shift")
	await order("bert", ["ask", "advance"])
	check(await until(func() -> bool: return main.game.phase == MatchController.Phase.SABOTAGE, 6.0), "a player of the crew can")
	main.player.set_physics_process(false)
	main.player.set_process(false)
	await seconds(0.5)
	var bert: Worker = main.world.workers[b["seat"]]
	await order("bert", ["watch", 300])
	await order("anna", ["watch", 300])
	await order("bert", ["walk", Vector3(-1.75, 0, 12.4), 4.0])
	await seconds(2.0)
	await order("bert", ["walk", Vector3(-1.75, 0, 7.0), 4.0])
	await seconds(3.2)
	check(bert.global_position.distance_to(Vector3(-1.75, 0.0, 7.0)) < 0.8, "Bert walks into the building (%.1f, %.1f)" % [bert.global_position.x, bert.global_position.z])
	b = await order("bert", ["look"])
	check((b["people"][b["seat"]]["at"] as Vector3).distance_to(bert.body_position()) < 0.2, "and stands where the host has him")
	await seconds(0.5)
	await shot("bert", "4_inside")
	await shot("anna", "4_off_duty")
	for who: String in ["bert", "anna"]:
		var seen: Array = await order(who, ["seen"])
		var step := 0.0
		var back := 0
		for n in range(1, seen.size()):
			var d: Vector3 = seen[n][b["seat"]] - seen[n - 1][b["seat"]]
			step = maxf(step, Vector2(d.x, d.z).length())
			if n > 1:
				var before: Vector3 = seen[n - 1][b["seat"]] - seen[n - 2][b["seat"]]
				back += int(d.length() > 0.03 and before.length() > 0.03 and d.normalized().dot(before.normalized()) < -0.3)
		check(step < 0.35 and back < 4, "%s sees him walk smoothly (longest step %.2f m, %d jerks back)" % [who, step, back])
	if wants("pipes"):
		await _pipes()
	if wants("residents"):
		await _residents(b["seat"])
	# --- Tools
	if wants("tools"):
		await _tools(b["seat"])
	if wants("people"):
		await _people(b["seat"])
	if wants("turns"):
		await _turns()
	if wants("assistance"):
		await _assistance()
	if wants("collapse"):
		await _collapse()
	if wants("late"):
		await _come_and_go(where)
	if wants("end"):
		await _end(where)


## Water and gas, a flame, and a puddle, seen from elsewhere.
func _pipes() -> void:
	var p := main.world.plumbing
	var g := main.world.building.graph
	var index := {}
	for key: String in ["L0/water_pipe/tap_n0", "L0/gas_pipe/tap_s5"]:
		var m := g.find(key)
		for i in p._sections.size():
			if p._sections[i]["id"] == m.id:
				index[key] = i
		main.world.building.damage_member(m.id, m.hp + 1.0, Vector3.ZERO)
	var gas: int = index["L0/gas_pipe/tap_s5"]
	check(await until(func() -> bool: return p.leaks.size() == 2, 3.0), "two pipes break")
	for who: String in ["anna", "bert"]:
		check(await until_seen(who, func(d: Dictionary) -> bool: return d["leaks"].size() == 2 and d["leaks"].has(gas) and not d["leaks"][gas], 5.0), "%s sees both leaks" % who)
	main.world.effects.sparks(p.jet_of(gas)[0], 4)
	check(await until(func() -> bool: return p.leaks.has(gas) and p.leaks[gas]["burning"], 3.0), "a spark lights the gas")
	for who: String in ["anna", "bert"]:
		check(await until_seen(who, func(d: Dictionary) -> bool: return d["leaks"].get(gas, false), 5.0), "%s sees it burn" % who)
		check(await until_seen(who, func(d: Dictionary) -> bool: return d["puddles"] == p.puddles.size() and d["puddles"] > 0, 5.0), "%s sees the puddle" % who)
	await shot("bert", "4_pipes")
	p.next_turn()
	for who: String in ["anna", "bert"]:
		check(await until_seen(who, func(d: Dictionary) -> bool: return d["leaks"].is_empty() and d["puddles"] == 0, 5.0), "and the valves shut for %s" % who)
	await calm(15.0)


## The residents are run by the host. Everybody has to see them, and to be bothered by them.
func _residents(seat: int) -> void:
	var w := main.world
	var x := w.workers[seat]
	var p := w.protests.people[0]
	w.protests.stay_away = false
	for r in w.protests.people:
		r.set_physics_process(false)
		r.teleport(Vector3(-20.0 - r.index, 0.05, 10.0))
	x.teleport(Vector3(0, 0.05, 15.0))
	p.teleport(Vector3(0, 0.05, 14.1))
	p.facing = Vector3.BACK
	p.gesture = Worker.Gesture.WIND
	for who: String in ["anna", "bert"]:
		check(await until_seen(who, func(d: Dictionary) -> bool: return d["residents"].size() == 2 and d["residents"][0]["gesture"] == Worker.Gesture.WIND and (d["residents"][0]["at"] as Vector3).distance_to(p.body_position()) < 0.3, 6.0), "%s sees a resident draw back" % who)
	await shot("bert", "4_resident")
	var from := x.global_position
	p.push(x)
	await seconds(1.2 + lag * 0.003)
	var b: Dictionary = await order("bert", ["look"])
	check(x.body_position().distance_to(from) > 1.0, "the shove moves Bert (%.1f m)" % x.body_position().distance_to(from))
	await until(func() -> bool: return x.state == Worker.State.NORMAL, 8.0)
	await seconds(0.8 + lag * 0.003)
	b = await order("bert", ["look"])
	check((b["people"][seat]["at"] as Vector3).distance_to(x.body_position()) < 0.3, "also on his own computer (%s, %s)" % [b["people"][seat]["at"], x.body_position()])
	var had := x.pockets.duplicate()
	if x.tools().is_empty():
		x.set_role("demolisher")
	var id: String = x.tools()[0]
	p.take(x, id)
	check(await until_seen("bert", func(d: Dictionary) -> bool: return id in d["mislaid"][seat], 6.0), "Bert is told that his %s is gone" % id)
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["residents"][0]["tool"] == id, 6.0), "Anna sees who has it")
	p._give_back(true)
	check(await until_seen("bert", func(d: Dictionary) -> bool: return d["mislaid"][seat].is_empty(), 6.0), "and he gets it back")
	check(had == x.pockets, "with his pockets as they were")
	var before := main.sender._extras.size() + w.building.loose.size()
	w.protests.nail_up(w.protests._posts[0][0])
	var board: LooseBody = w.protests._barricades[-1]["body"]
	await seconds(0.3)
	var board_id := board.net_id
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["loose"].has(board_id), 6.0), "a closed doorway is closed for everybody (%d things)" % before)
	var v := w.vehicles[0]
	p.teleport(v.step_off())
	check(v.board(p), "a resident takes the forklift")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["residents"][0]["machine"], 6.0), "and Anna sees them at the wheel")
	for r in w.protests.people:
		r.set_physics_process(true)
	w.protests.next_turn()
	w.protests.stay_away = true
	v.send_home()
	check(await until_seen("anna", func(d: Dictionary) -> bool: return not d["loose"].has(board_id) and not d["residents"][0]["machine"], 6.0), "afterwards all of that is cleared away")
	x.teleport(Vector3(-1.75, 0.05, 7.0))
	await seconds(1.0 + lag * 0.003)


func _tools(seat: int) -> void:
	var w := main.world.workers[seat]
	# A charge on the nearest wall, by somebody at another computer.
	w.set_role(Tuning.role_for("bomb"))
	w.pocket("bomb")
	await seconds(0.6 + lag * 0.003)
	var b: Dictionary = await order("bert", ["look"])
	check("bomb" in b["people"][seat]["pockets"], "what somebody carries is known everywhere")
	var g := main.world.building.graph
	var id := -1
	var near := 2.6
	for m in g.members:
		if m.is_intact() and m.kind in ["wall", "bearing", "partition", "column"] and main.world.building.bodies.has(m.id):
			var local := m.rest.affine_inverse() * w.chest()
			var gap := local.distance_to(local.clamp(-m.size * 0.5, m.size * 0.5))
			if gap < near and w.in_reach(m.rest.origin, "bomb"):
				near = gap
				id = m.id
	if id < 0:
		# Nothing with its middle in reach: walk on to a column.
		for m in g.members:
			if m.is_intact() and m.kind == "column" and m.level == 0 and (id < 0 or m.rest.origin.distance_to(w.global_position) < g.members[id].rest.origin.distance_to(w.global_position)):
				id = m.id
		var c := g.members[id].rest.origin
		await order("bert", ["walk", c + (w.global_position - c).slide(Vector3.UP).normalized() * 1.1, 4.0])
		await seconds(3.0)
	var stock := int(main.game.equipment["bomb"])
	var before := look()
	await order("bert", ["hold", {"use": true, "aim": id, "tool_id": "bomb"}, 4])
	check(await until(func() -> bool: return main.world.live_bombs() > 0, 3.0), "Bert plants a charge")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return int(d["equipment"].get("bomb", 0)) == stock - 1, 4.0), "it is taken off the shared stock")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["things"] > 0, 4.0), "and everybody sees it")
	await order("bert", ["walk", Vector3(-1.75, 0, 14.0), 5.0])
	await until(func() -> bool: return main.world.live_bombs() == 0, 8.0)
	await seconds(2.0)
	await calm(20.0)
	var after := look()
	var fell := 0
	for i in before["states"].size():
		fell += int(before["states"][i] != after["states"][i] or before["gone"][i] != after["gone"][i])
	check(fell > 0, "it goes off (%d components hit)" % fell)
	for who: String in ["anna", "bert"]:
		await compare(who, "after the charge")


func _people(seat: int) -> void:
	# Two of the same crew in the yard.
	var w := main.world.workers[seat]
	hero().teleport(Vector3(4.0, 0.05, 16.0))
	w.teleport(Vector3(4.0, 0.05, 17.0))
	w.facing = Vector3.FORWARD
	await seconds(0.8 + lag * 0.003)
	await order("bert", ["hold", {"press": "grab"}, 1])
	check(await until(func() -> bool: return w.held == hero(), 3.0), "Bert picks up the host")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["people"][seat]["held"] == main.net.my_seat(), 4.0), "Anna sees it")
	await seconds(1.0)
	await shot("bert", "5_carrying")
	await shot("anna", "5_carrying")
	var gap := hero().body_position().distance_to(w.global_position)
	check(hero().state == Worker.State.TUMBLING and gap < 2.0, "the host hangs from his hands (%.1f m)" % gap)
	var there: Dictionary = await order("anna", ["look"])
	check((there["people"][main.net.my_seat()]["at"] as Vector3).distance_to(hero().body_position()) < 0.5, "also where Anna is")
	for i in 6:
		hero().input.jump = true
		await seconds(0.15)
	check(w.held == null, "wriggling free works")
	await until(func() -> bool: return hero().state == Worker.State.NORMAL and w.state == Worker.State.NORMAL, 6.0)
	await seconds(1.7)
	# The host throws Bert.
	hero().teleport(Vector3(0, 0.05, 19.0))
	w.teleport(Vector3(0, 0.05, 18.1))
	hero().facing = Vector3.FORWARD
	await seconds(0.3)
	hero().input.grab = true
	check(await until(func() -> bool: return hero().held == w, 2.0), "the host picks up Bert")
	await seconds(0.8)
	var from := w.body_position()
	hero().input.aim_valid = false
	hero().facing = Vector3.BACK
	hero().input.throw = true
	await seconds(1.2)
	check(w.held_by == null and w.body_position().distance_to(from) > 1.5, "and throws him %.1f m" % w.body_position().distance_to(from))
	await until(func() -> bool: return w.state == Worker.State.NORMAL, 8.0)
	await seconds(1.0 + lag * 0.003)
	var b: Dictionary = await order("bert", ["look"])
	check((b["people"][seat]["at"] as Vector3).distance_to(w.body_position()) < 0.3, "after which Bert is where the host has him")
	# Something heavy, together.
	var load: PropBody
	for l in main.world.building.loose:
		if load == null and l is PropBody and (l as PropBody).recipe.size() > 1 and l.mass > Worker.LIFT_LIMIT_KG and l.mass < Worker.DRAG_LIMIT_KG:
			load = l
	if load != null:
		# Another one of those, in the yard.
		load = PropBody.create(load.item)
		load.position = Vector3(-4.0, 0.8, 19.0)
		main.world.building.add_loose(load)
		await seconds(1.5)
		hero().teleport(load.global_position + Vector3(-1.3, 0.05 - load.global_position.y, 0))
		w.teleport(load.global_position + Vector3(1.3, 0.05 - load.global_position.y, 0))
		hero().facing = Vector3.RIGHT
		w.facing = Vector3.LEFT
		await seconds(0.5 + lag * 0.003)
		hero().grab(load)
		await seconds(0.2)
		print("  (load %s by %s, host %s %s, Bert %s %s)" % [load.global_position, load.carrier, hero().global_position, hero().state, w.global_position, w.state])
		for attempt in 3:
			if w.helping == load:
				break
			await order("bert", ["walk", load.global_position + Vector3(0.9, 0, 0), 0.4])
			await seconds(0.5 + lag * 0.003)
			await order("bert", ["hold", {"press": "grab"}, 1])
			await until(func() -> bool: return w.helping == load, 1.0)
		if w.helping != load:
			print("  (state %s, facing %s, load %s from him, carried by %s, he would take %s)" % [w.state, w.facing, load.global_position - w.global_position, load.carrier, w.grab_candidate()])
		check(w.helping == load, "Bert takes the other end of the %s (%d kg)" % [load.label.to_lower(), load.mass])
		check(await until_seen("anna", func(d: Dictionary) -> bool: return d["people"][seat]["helping"] == load.net_id and d["people"][main.net.my_seat()]["carried"] == load.net_id, 4.0), "Anna sees both carry it")
		hero().drop()
		await seconds(0.5)
	# In a machine.
	w.set_role(Tuning.role_for("forklift") if Tuning.role_for("forklift") != "" else "operator")
	for r: String in Tuning.trades():
		if Tuning.may_drive(r):
			w.set_role(r)
	var car: Vehicle = main.world.vehicles[0]
	w.teleport(car.global_position + car.global_basis.x * 1.9 + Vector3(0, 0.3, 0))
	await seconds(0.6 + lag * 0.003)
	await order("bert", ["hold", {"press": "grab"}, 1])
	check(await until(func() -> bool: return w.state == Worker.State.OPERATING, 3.0), "Bert climbs into the %s" % Tuning.equipment(car.tool_id)["label"])
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["people"][seat]["machine"], 4.0), "Anna sees him at the wheel")
	if w.machine is Vehicle and w.machine != car:
		print("  (it was the %s next to it)" % Tuning.equipment(w.machine.tool_id)["label"])
		car = w.machine
	var start := car.global_position
	await shot("bert", "6_driving")
	await order("bert", ["hold", {"drive": Vector2(0, 1)}, 60])
	await seconds(1.6)
	if car.global_position.distance_to(start) <= 0.6:
		print("  (state %s, drive %s, fuel %s, speed %s, phase %s)" % [w.state, w.input.drive, main.game.equipment.get(car.tool_id), car.linear_velocity, main.game.phase])
	check(car.global_position.distance_to(start) > 0.6, "and drives it (%.1f m)" % car.global_position.distance_to(start))
	await seconds(1.0 + lag * 0.003)
	there = await order("anna", ["look"])
	print("  (%.2f m apart, at %.2f m/s)" % [(there["loose"][car.net_id] as Vector3).distance_to(car.global_position), car.linear_velocity.length()])
	check((there["loose"][car.net_id] as Vector3).distance_to(car.global_position) < 0.25 + car.linear_velocity.length() * 0.6, "it stands in the same place for Anna")
	await order("bert", ["hold", {"press": "grab"}, 1])
	await until(func() -> bool: return w.state == Worker.State.NORMAL, 3.0)
	check(w.state == Worker.State.NORMAL, "and gets out again")
	# An elevator.
	var lift: Elevator = main.world.lifts[0]
	var floor_was := lift.global_position.y
	lift.go_to(3)
	await seconds(1.5)
	there = await order("anna", ["look"])
	check(lift.global_position.y > floor_was + 0.5 and absf(float(there["lifts"][0]) - lift.global_position.y) < 0.8 + (lag + 150.0) * 0.006, "the elevator moves for everybody")
	# Playing somebody else of the same crew is not possible: both are taken.
	await order("bert", ["ask", "switch"])
	await seconds(0.5)
	check(main.net.players.values().filter(func(p: Dictionary) -> bool: return p["seat"] == seat).size() == 1, "nobody can take over a colleague who is played")


## The shift ends, and the other company takes over.
func _turns() -> void:
	var P := MatchController.Phase
	var g := main.game
	for w in main.world.workers:
		if w.team == 0:
			w.teleport(Vector3(-16.0 + w.index * 1.5, 0.05, 20.0))
	g._on_component_lost("TEST", g.ledger.quota, true, Vector3.ZERO, "wall")
	await seconds(0.3)
	await order("bert", ["ask", "advance"])
	check(await until(func() -> bool: return g.phase == P.SETTLING or g.phase == P.DETONATION, 8.0), "with everybody out and the quota met, the shift can end")
	check(await until(func() -> bool: return g.phase == P.PLANNING and g.team == 1, 50.0), "the building stands, and the other company is next")
	g.time_left = 60.0
	await seconds(1.0 + lag * 0.003)
	var a: Dictionary = await order("anna", ["look"])
	var b: Dictionary = await order("bert", ["look"])
	check(a["phase"] == P.PLANNING and a["team"] == 1 and not a["people"][a["seat"]]["visitor"], "Anna is on duty")
	check(b["people"][b["seat"]]["visitor"] and hero().visitor and not g.can_act() and g.can_walk(), "the host and Bert only watch")
	await order("anna", ["ask", "advance"])
	check(await until(func() -> bool: return g.phase == P.SABOTAGE, 5.0), "she begins the shift")
	await seconds(0.8 + lag * 0.003)
	a = await order("anna", ["look"])
	check(a["can_act"], "and can work")
	check(not g._allow_tool(hero(), "drill") and not main.world.workers[b["seat"]].played == false, "the others cannot")
	var seat: int = a["seat"]
	await order("anna", ["ask", "switch"])
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d["seat"] != seat and d["seat"] >= 2, 5.0), "she can play her other worker, whom nobody plays")
	await order("anna", ["walk", Vector3(6.0, 0, 17.0), 3.0])
	await seconds(3.3 + lag * 0.003)
	a = await order("anna", ["look"])
	var w := main.world.workers[a["seat"]]
	check(w.global_position.distance_to(Vector3(6.0, 0.0, 17.0)) < 0.8 and (a["people"][a["seat"]]["at"] as Vector3).distance_to(w.body_position()) < 0.3, "and walks with them")
	var mate := main.world.workers[seat]
	check(await until(func() -> bool: return mate.global_position.distance_to(w.global_position) < 4.5, 6.0), "the first one follows now")
	await order("anna", ["ask", "switch"])
	check(await until(func() -> bool: return main.net.players.values().any(func(p: Dictionary) -> bool: return p["seat"] == seat), 5.0), "and back again")
	await compare("anna", "in the second turn")


## Everything Corporate can send, seen from elsewhere.
func _assistance() -> void:
	var P := MatchController.Phase
	var g := main.game
	for kind: String in CorporateAssistance.data()["kinds"]:
		if g.phase == P.OVER or g.phase == P.COLLAPSE:
			print("  (the building did not live to see %s)" % kind)
			return
		await until(func() -> bool: return g.phase == P.PLANNING or g.phase == P.SABOTAGE or g.phase == P.OVER, 70.0)
		if g.phase == P.OVER:
			return
		g.assistance.forced = kind
		if g.phase == P.PLANNING:
			g.time_left = 0.0
			await until(func() -> bool: return g.phase == P.SABOTAGE, 15.0)
		for w in main.world.workers:
			w.teleport(Vector3(-18.0 + main.world.workers.find(w) * 1.4, 0.05, 21.0))
		g.time_left = 0.0
		if not await until(func() -> bool: return g.phase == P.ASSISTANCE or g.phase == P.COLLAPSE, 60.0):
			check(false, "%s arrives" % kind)
			continue
		await seconds(1.0)
		var seen: Dictionary = await order("anna", ["look"])
		check(seen["phase"] == g.phase, "%s is announced on both computers" % kind)
		await until(func() -> bool: return g.phase != P.ASSISTANCE, 40.0)
		await until(func() -> bool: return g.phase != P.SETTLING, 40.0)
		if g.phase == P.RESOLUTION:
			g.time_left = 9.0
		await calm(7.0)
		await compare("anna", "after " + kind)


## The top of one side goes at once.
func _collapse() -> void:
	for w in main.world.workers:
		if w.team == 0:
			w.teleport(Vector3(-16.0 + w.index, 0.05, 20.0))
	var b := main.world.building
	var n := 0
	for m in b.graph.members:
		if m.is_intact() and m.kind == "column" and m.level == 5 and m.rest.origin.x > 6.0:
			b.damage_member(m.id, 1e6, m.rest.origin, Vector3(0.0, 0, 0.0))
			n += 1
	b.explode(Vector3(9.0, 33.0, 4.0), 6.0, 900.0, 9.0)
	print("  (%d columns taken out)" % n)
	var laps := {}
	print("  (parts of a message while nothing much happens: %s, %.1f ms)" % [main.sender.laps, main.sender.cost])
	for i in 180:
		await physics_frame
		for k: String in main.sender.laps:
			laps[k] = maxi(int(laps.get(k, 0)), int(main.sender.laps[k]))
	await shot("anna", "7_collapse")
	print("  (longest parts of a message, in microseconds: %s)" % laps)
	print("  (sent so far by kind, bytes: %s)" % main.net.sent)
	var there: Dictionary = await order("anna", ["look"])
	var here := look()
	var gone := 0
	var wrong := 0
	for i in mini(here["states"].size(), there["states"].size()):
		gone += int(here["states"][i] != 0)
		wrong += int(here["states"][i] != there["states"][i])
	print("  (in the middle of it: %d components down, %d not yet at Anna's, shown %.0f ms late, %d loose, %.1f ms a message)" % [gone, wrong, there["late"], here["loose"].size(), here["cost"]])
	check(gone > 40, "a large part comes down (%d components)" % gone)
	await calm()
	for who: String in ["anna", "bert"]:
		await compare(who, "after the collapse")
		await shot(who, "8_after")
	var duck: Vector3 = (await order("anna", ["look"]))["duck"]
	check(duck.distance_to(main.world.duck.global_position) < 0.4, "the inspector sits in the same spot (%.1f m up)" % main.world.duck.global_position.y)


func _come_and_go(where: String) -> void:
	var anna := -1
	for p: int in main.net.players:
		if main.net.players[p]["name"] == "Anna":
			anna = main.net.players[p]["seat"]
	# Leaving and coming back.
	await order("anna", ["leave"])
	check(await until(func() -> bool: return main.net.players.size() == 2, 12.0), "Anna leaves")
	check(not main.world.workers[anna].played, "her worker is on their own")
	await order("anna", ["join", where, "Anna"])
	check(await until(func() -> bool: return main.net.players.size() == 3, 12.0), "and comes back in the middle of the match")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d.get("ready", false), 30.0), "her computer catches up")
	var a: Dictionary = await order("anna", ["look"])
	check(a["seat"] == anna, "she gets her own worker back")
	await seconds(1.5)
	await compare("anna", "after coming back")
	# Somebody new.
	spawn("cleo")
	await order("cleo", ["join", where, "Cleo"], 60.0)
	check(await until(func() -> bool: return main.net.players.size() == 4, 45.0), "somebody new joins the running match")
	check(await until_seen("cleo", func(d: Dictionary) -> bool: return d.get("ready", false), 30.0), "and sees it")
	await seconds(1.5)
	await compare("cleo", "having come late")
	# A computer that just stops.
	await seconds(0.5)
	OS.kill(_pids["cleo"])
	await seconds(0.3)
	var since := Time.get_ticks_msec()
	var noticed := await until(func() -> bool: return main.net.players.size() <= 3, 60.0)
	check(noticed and main.net.players.size() == 3 and Time.get_ticks_msec() - since < 14000, "one that crashes is noticed (after %.0f s)" % ((Time.get_ticks_msec() - since) / 1000.0))
	if main.net.players.size() != 3:
		var line := main.net.multiplayer.multiplayer_peer as ENetMultiplayerPeer
		for p in main.net.multiplayer.get_peers():
			var e := line.get_peer(p)
			print("  (still there: %d %s state %d, round trip %d, running %s)" % [p, main.net.players.get(p, {}).get("name", "?"), e.get_state(),
					e.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME), OS.is_process_running(_pids["cleo"])])
	await seconds(1.0)
	check(main.game.phase != MatchController.Phase.OVER, "and the match goes on")
	a = await order("bert", ["look"])
	check(a["players"].size() == 3, "the others hear of it")


func _end(where: String) -> void:
	# The building comes down for good.
	var begun := Time.get_ticks_msec()
	var ticks := Engine.get_physics_frames()
	var P := MatchController.Phase
	if main.game.phase != P.OVER:
		for m in main.world.building.graph.members:
			if m.is_intact() and m.kind == "column" and m.level <= 2:
				main.world.building.damage_member(m.id, 1e6, m.rest.origin)
	var over := await until(func() -> bool: return main.game.phase == P.OVER, 150.0)
	check(over, "the match ends")
	if not over:
		print("  (phase %s, %.0f s left, inspector at %.1f m, ratio %.2f, strain %.2f, %d components stand, %d leaks, gas %s)" % [
				P.keys()[main.game.phase], main.game.time_left, main.world.duck.global_position.y, main.world.duck_height_ratio(),
				main.world.building.graph.max_strain(), main.world.building.graph.members.filter(func(m) -> bool: return m.is_intact()).size(),
				main.world.plumbing.leaks.size(), main.game.is_working()])
	print("  (it took %.0f s, %d ticks)" % [(Time.get_ticks_msec() - begun) * 0.001, Engine.get_physics_frames() - ticks])
	for who: String in ["anna", "bert"]:
		check(await until_seen(who, func(d: Dictionary) -> bool: return d.get("phase", 0) == P.OVER and d["screen"], 8.0), "%s reads the report" % who)
	await shot("anna", "9_report")
	await calm(20.0)
	await seconds(NetSession.SILENCE_SECONDS * 2.0 + 3.0)
	check(main.net.players.size() == 3, "nobody is thrown out for reading the report slowly")
	for who: String in ["anna", "bert"]:
		await compare(who, "in ruins")
	var old := main.world.building.graph.members.size()
	main.start(false)
	main.player.set_physics_process(false)
	check(await until(func() -> bool: return main.game.phase == P.PLANNING, 60.0), "a rematch begins")
	check(main.world.building.graph.members.size() <= old, "with a new building")
	check(await until_seen("anna", func(d: Dictionary) -> bool: return d.get("phase", 0) == P.PLANNING and not d["screen"], 20.0), "for everybody")
	await seconds(1.0)
	await compare("anna", "in the rematch")
	main.net.return_to_lobby()
	check(await until_seen("bert", func(d: Dictionary) -> bool: return d["state"] == NetSession.State.LOBBY and not d["shared"] and d["screen"], 15.0), "the host takes everybody back to the lobby")
	await order("anna", ["me", {"ready": true}])
	await order("bert", ["me", {"ready": true}])
	await until(func() -> bool: return main.net.waiting_for() == "", 5.0)
	check(main.net.start_match(99), "and can begin again from there")
	await until(func() -> bool: return main.game.phase == P.PLANNING, 60.0)
	# A company without anybody.
	await order("anna", ["leave"])
	await until(func() -> bool: return main.net.players.size() == 2, 12.0)
	check(await until(func() -> bool: return main.game.phase == P.OVER, 45.0), "a company nobody plays for loses after a while")
	check(main.game._result.get("forfeit", false) and main.game._result["loser"] == 1, "and the report says why")
	# The host goes.
	main.show_title()
	check(await until_seen("bert", func(d: Dictionary) -> bool: return d["state"] == 0 and d["screen"] and d["notes"].any(func(n: String) -> bool: return n.begins_with("closed")), 15.0), "when the host leaves, the others are told and get back to the menu")
	main.start(true)
	await seconds(0.5)
	check(main.game.phase == P.SANDBOX and not main.shared, "afterwards the game can be played alone as before")
