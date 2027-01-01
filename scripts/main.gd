class_name Main
extends Node
## Entry point: owns the camera, input, sound and menus, and loads a fresh GameWorld per match.

## Most pixels the 3D scene is drawn with, about 1600 x 1000.
const MAX_PIXELS := 1.6e6
## Workers per company.
const CREW := 3

var world: GameWorld
var game: MatchController
var camera: IsoCamera
var cutaway: Cutaway
var player: PlayerController
var hud: Hud
var menus: Menus
var debug: StructureDebug
var sfx: Sfx
var slow := SlowMotion.new()
var sandbox: bool = false
var _aiming: bool = false
var _quarter_before: int = 0
var wide_view: bool = false
## Indoors the camera looks down more. F6 keeps it at its usual angle instead.
var steep_indoors: bool = true
## Seconds until the camera may turn to another side of the building.
var _turn_wait: float = 0.0
var watch: DamageWatch
var net: NetSession
## Everybody plays at their own computer.
var shared: bool = false
## Off duty: the opponent being watched, or null for one's own worker.
var watching: Worker
var sender: WorldSender
var mirror: WorldMirror
var _slows: bool = true


func _ready() -> void:
	randomize()
	get_tree().root.size_changed.connect(_fit_resolution)
	_fit_resolution()
	net = NetSession.new()
	net.name = "Net"
	add_child(net)
	sfx = Sfx.new()
	add_child(sfx)
	camera = IsoCamera.new()
	add_child(camera)
	camera.make_current()
	add_child(slow)
	menus = Menus.new()
	add_child(menus)
	menus.match_requested.connect(start.bind(false))
	menus.sandbox_requested.connect(start.bind(true))
	menus.title_requested.connect(show_title)
	menus.quit_requested.connect(func() -> void: get_tree().quit())
	menus.net = net
	net.joined.connect(menus.show_lobby)
	net.failed.connect(menus.show_together)
	net.closed.connect(func(why: String) -> void:
		show_title()
		menus.show_together(why))
	net.load_requested.connect(_start_shared)
	net.everybody_in.connect(func() -> void: game.begin())
	net.seats_changed.connect(_take_seats)
	net.back_to_lobby.connect(func() -> void:
		_show_site()
		menus.show_lobby())
	net.note.connect(func(text: String) -> void:
		if shared and is_instance_valid(hud):
			hud.announce(text, false))
	net.asked.connect(_answer)
	show_title()


## Large windows render the scene smaller and scale it up. The interface keeps the full resolution.
func _fit_resolution() -> void:
	var view := get_tree().root
	var pixels := float(view.size.x * view.size.y)
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if pixels > MAX_PIXELS else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = clampf(sqrt(MAX_PIXELS / maxf(pixels, 1.0)), 0.4, 1.0)


func show_title() -> void:
	net.leave()
	_show_site()
	menus.show_title()


## The building from outside, behind the menus.
func _show_site() -> void:
	get_tree().paused = false
	_set_shared(false)
	_load_world()
	hud.visible = false
	camera.mode = IsoCamera.Mode.CINEMATIC
	camera.cinematic_focus = Vector3(-13.0, 24.0, 13.0)
	camera.cinematic_size = 66.0
	camera.jump_to_target()


func start(as_sandbox: bool) -> void:
	if shared:
		_rematch()
		return
	get_tree().paused = false
	sandbox = as_sandbox
	wide_view = false
	menus.clear()
	_load_world()
	game.start(world, sandbox)


func _set_shared(on: bool) -> void:
	if on and not shared:
		_slows = slow.enabled
		slow.enabled = false
	elif shared and not on:
		slow.enabled = _slows
	shared = on
	watching = null


## A match between several computers. Everybody builds the same world, and then the host tells them what becomes of it.
func _start_shared(config: Dictionary) -> void:
	get_tree().paused = false
	sandbox = false
	wide_view = false
	menus.clear()
	_set_shared(true)
	var s: Dictionary = config["settings"]
	_load_world(int(s["crew"]), int(config["seed"]))
	game.start_shared(world, NetSession.SHIFTS[s["shift"]][1], NetSession.QUOTAS[s["quota"]][1], net.is_client())
	if net.is_host():
		config["mark"] = WorldSender.mark_of(world)
		sender = WorldSender.new()
		add_child(sender)
		sender.setup(world, game, net)
	else:
		mirror = WorldMirror.new()
		add_child(mirror)
		mirror.setup(world, game, net)
	_take_seats()
	hud.announce("Waiting for all personnel to arrive.", false)


func _take_seats() -> void:
	if not shared or net.config.is_empty():
		return
	var own := net.my_seat()
	game.seat(net.config["names"], own)
	if own < 0:
		return
	if is_instance_valid(mirror):
		mirror.play(world.workers[own])
	_look_through(world.workers[own])
	_apply_view()


## Host: somebody wants something that concerns everybody.
func _answer(peer: int, what: String) -> void:
	var seat: int = net.players[peer]["seat"] if net.players.has(peer) else -1
	if not shared or seat < 0 or world.workers[seat].team != game.team:
		return
	match what:
		"advance":
			game.advance()
		"mates":
			game.toggle_mate()
		"switch":
			var next := game.free_seat(seat)
			if game.is_working() and next >= 0:
				net.reseat(peer, next)


func _rematch() -> void:
	if not net.is_host():
		return
	if net.team_size(0) == 0 or net.team_size(1) == 0:
		net.return_to_lobby()
	else:
		net.start_match()


func _load_world(crew := CREW, seed_ := randi()) -> void:
	var old: Array = [sender, mirror, watch, world, game, cutaway, player, hud, debug]
	for n: Variant in old:
		if is_instance_valid(n):
			remove_child(n)
			(n as Node).queue_free()
	sender = null
	mirror = null
	world = GameWorld.new()
	add_child(world)
	world.build(sfx, crew, seed_)
	world.effects.shake.connect(camera.shake)
	watch = DamageWatch.new()
	watch.setup(world.building)
	add_child(watch)
	camera.sun = world.site.sun
	world.pops.camera = camera
	slow.watch(world.building)
	game = MatchController.new()
	add_child(game)
	cutaway = Cutaway.new()
	cutaway.building = world.building
	cutaway.camera = camera
	add_child(cutaway)
	player = PlayerController.new()
	player.camera = camera
	player.cutaway = cutaway
	player.enabled = false
	add_child(player)
	hud = Hud.new()
	hud.sfx = sfx
	add_child(hud)
	hud.bind(game, player, cutaway, world)
	debug = StructureDebug.new()
	debug.world = world
	debug.player = player
	add_child(debug)
	game.phase_changed.connect(_on_phase)
	game.worker_changed.connect(_look_through)
	game.match_ended.connect(func(r: Dictionary) -> void:
		sfx.ui("stamp", 0.0)
		menus.show_report(r, shared, net.is_host()))


func _look_through(w: Worker) -> void:
	player.take(w)
	cutaway.viewer = w
	world.viewer = w
	camera.follow = w


func _on_phase(p: MatchController.Phase) -> void:
	_look_through(game.active_worker)
	watching = null
	player.enabled = game.can_walk() and not (shared and menus.is_open())
	match p:
		MatchController.Phase.PLANNING:
			wide_view = false
			watch.clear()
		MatchController.Phase.SABOTAGE:
			camera.hands_on = false
	_apply_view()


## Whoever the camera is with.
func subject() -> Worker:
	return watching if is_instance_valid(watching) else game.active_worker


## Off duty: from one's own worker to those of the other company at work, one after the other, and back.
func _watch_next() -> void:
	var others := world.workers.filter(func(w: Worker) -> bool: return w.team == game.team)
	var i := others.find(watching) + 1
	watching = others[i] if i < others.size() else null
	cutaway.viewer = subject()
	hud.watching = watching


func _apply_view() -> void:
	if game.can_walk() and not wide_view:
		camera.mode = IsoCamera.Mode.FOLLOW
		cutaway.enabled = true
	else:
		cutaway.enabled = false
		if game.phase in [MatchController.Phase.DETONATION, MatchController.Phase.SETTLING,
				MatchController.Phase.ASSISTANCE, MatchController.Phase.RESOLUTION, MatchController.Phase.COLLAPSE, MatchController.Phase.OVER]:
			camera.mode = IsoCamera.Mode.CINEMATIC
			camera.cinematic_size = 68.0
			camera.cinematic_focus = Vector3(0, 25.0, 0)
			camera.cinematic_quarter = -1
			_turn_wait = 0.0
			if game.phase == MatchController.Phase.ASSISTANCE:
				var frame := game.assistance.framing()
				camera.cinematic_size = frame.y
				camera.cinematic_focus = Vector3(0, frame.x, 0)
		else:
			camera.mode = IsoCamera.Mode.EXTERIOR


## When a turn is over, the camera turns to the worst of the damage and follows whatever still comes down.
func _direct(delta: float) -> void:
	_turn_wait -= delta
	var P := MatchController.Phase
	if not game.phase in [P.DETONATION, P.SETTLING, P.RESOLUTION, P.COLLAPSE]:
		return
	var look := watch.live()
	if look.is_empty() and game.phase == P.DETONATION and (world.live_bombs() > 0 or game.fuse != null):
		look = {"at": game.fuse if game.remote else world.bomb_center(), "size": 34.0}
	if look.is_empty() and game.phase != P.COLLAPSE:
		look = watch.worst()
	if look.is_empty():
		return
	var at: Vector3 = look["at"]
	camera.cinematic_focus = Vector3(at.x, maxf(at.y, 4.0), at.z)
	camera.cinematic_size = look["size"]
	if _turn_wait <= 0.0 and not camera.hands_on:
		# Which side to stand on is decided by the hole, not by every piece that falls out of it.
		var hole := watch.worst()
		var side: Vector3 = hole["at"] if not hole.is_empty() else at
		var out := Vector3(side.x / 12.0, 0, side.z / 9.0)
		var to := IsoCamera.quarter_facing(out, camera.cinematic_quarter if camera.cinematic_quarter >= 0 else camera.quarter)
		if to != camera.cinematic_quarter:
			camera.cinematic_quarter = to
			_turn_wait = 4.0


func _process(delta: float) -> void:
	if game and is_instance_valid(world):
		_direct(delta)
	if is_instance_valid(world) and game and game.active_worker:
		# At the controls of the crane, the ball and its distance to the walls are what matters, so the
		# building stays whole.
		var who := subject()
		var seated := who.state == Worker.State.OPERATING
		var driving := seated and who.machine == world.crane
		var aiming := seated and who.machine == world.laser
		if aiming != _aiming:
			_aiming = aiming
			if not aiming:
				camera.quarter = _quarter_before
			else:
				_quarter_before = camera.quarter
				# The desk faces the left side of the building, so that is the side to look at.
				camera.quarter = IsoCamera.quarter_facing(Vector3.LEFT * 2.0, camera.quarter)
		cutaway.enabled = game.can_walk() and not wide_view and not driving and not aiming
		world.signs.wanted = game.can_act() and not wide_view
		camera.follow = world.crane.view if driving else (world.laser.view if aiming else who)
		camera.least_size = 46.0 if driving else (30.0 if aiming else (21.0 if seated else 0.0))
		if shared:
			# The others do not wait while somebody is reading the menu.
			player.enabled = game.can_walk() and watching == null and not menus.is_open()
			hud.watching = watching
	camera.steep = steep_indoors and is_instance_valid(cutaway) and cutaway.is_open()
	if game and game.phase == MatchController.Phase.OVER:
		camera.cinematic_focus = Vector3(11.0, 13.0, 0).rotated(Vector3.UP, camera.quarter * PI * 0.5)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.is_echo():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_ESCAPE:
			_toggle_pause()
		KEY_ENTER, KEY_KP_ENTER:
			if menus.is_open():
				return
			if shared:
				net.ask("advance")
			else:
				game.advance()
		KEY_V:
			wide_view = not wide_view
			_apply_view()
		KEY_TAB:
			if menus.is_open():
				return
			if shared and game.can_act():
				net.ask("switch")
			elif shared and game.can_walk() and not wide_view:
				_watch_next()
			elif player.enabled:
				game.switch_worker()
		KEY_T:
			if shared:
				net.ask("mates")
			else:
				game.toggle_mate()
		KEY_F6:
			steep_indoors = not steep_indoors
			game.announced.emit("Inspection angle: from above." if steep_indoors else "Inspection angle: standard.", false)
		KEY_F3:
			if shared and net.is_client():
				hud.announce("Structural figures are only available at the host's office.", false)
			else:
				debug.toggle()
		KEY_G:
			if sandbox:
				while world.detonate_next():
					await get_tree().create_timer(0.35).timeout
		KEY_R:
			if sandbox and not menus.is_open():
				start(true)


func _toggle_pause() -> void:
	if game.phase == MatchController.Phase.IDLE or game.phase == MatchController.Phase.OVER:
		return
	if shared:
		if menus.is_open():
			menus.clear()
		else:
			menus.show_site_menu(net.is_host())
	elif get_tree().paused:
		_resume()
	else:
		get_tree().paused = true
		menus.show_pause(_resume)


func _resume() -> void:
	get_tree().paused = false
	menus.clear()
