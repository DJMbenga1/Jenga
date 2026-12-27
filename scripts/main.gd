class_name Main
extends Node
## Entry point: owns the camera, input, sound and menus, and loads a fresh GameWorld per match.

## Most pixels the 3D scene is drawn with, about 1600 x 1000.
const MAX_PIXELS := 1.6e6

var world: GameWorld
var game: MatchController
var camera: IsoCamera
var cutaway: Cutaway
var player: PlayerController
var hud: Hud
var menus: Menus
var debug: StructureDebug
var sfx: Sfx
var sandbox: bool = false
var wide_view: bool = false


func _ready() -> void:
	randomize()
	get_tree().root.size_changed.connect(_fit_resolution)
	_fit_resolution()
	sfx = Sfx.new()
	add_child(sfx)
	camera = IsoCamera.new()
	camera.cull_mask = 0xFFFFF & ~Cutaway.HIDDEN_LAYER
	add_child(camera)
	camera.make_current()
	menus = Menus.new()
	add_child(menus)
	menus.match_requested.connect(start.bind(false))
	menus.sandbox_requested.connect(start.bind(true))
	menus.title_requested.connect(show_title)
	menus.quit_requested.connect(func() -> void: get_tree().quit())
	show_title()


## Large windows render the scene smaller and scale it up. The interface keeps the full resolution.
func _fit_resolution() -> void:
	var view := get_tree().root
	var pixels := float(view.size.x * view.size.y)
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if pixels > MAX_PIXELS else Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = clampf(sqrt(MAX_PIXELS / maxf(pixels, 1.0)), 0.4, 1.0)


func show_title() -> void:
	get_tree().paused = false
	_load_world()
	hud.visible = false
	camera.mode = IsoCamera.Mode.CINEMATIC
	camera.cinematic_focus = Vector3(-13.0, 24.0, 13.0)
	camera.cinematic_size = 66.0
	camera.jump_to_target()
	menus.show_title()


func start(as_sandbox: bool) -> void:
	get_tree().paused = false
	sandbox = as_sandbox
	wide_view = false
	menus.clear()
	_load_world()
	game.start(world, sandbox)


func _load_world() -> void:
	for n: Node in [world, game, cutaway, player, hud, debug]:
		if is_instance_valid(n):
			remove_child(n)
			n.queue_free()
	world = GameWorld.new()
	add_child(world)
	world.build(sfx, 2)
	world.effects.shake.connect(camera.shake)
	camera.sun = world.site.sun
	game = MatchController.new()
	add_child(game)
	cutaway = Cutaway.new()
	cutaway.building = world.building
	cutaway.lifts = world.lifts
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
	game.match_ended.connect(func(r: Dictionary) -> void:
		sfx.ui("stamp", 0.0)
		menus.show_report(r))


func _on_phase(p: MatchController.Phase) -> void:
	player.worker = game.active_worker
	cutaway.viewer = game.active_worker
	world.viewer = game.active_worker
	camera.follow = game.active_worker
	player.enabled = game.can_act()
	match p:
		MatchController.Phase.PLANNING:
			wide_view = false
			player.select_tool("hammer")
	_apply_view()


func _apply_view() -> void:
	if game.can_act() and not wide_view:
		camera.mode = IsoCamera.Mode.FOLLOW
		cutaway.enabled = true
	else:
		cutaway.enabled = false
		if game.phase in [MatchController.Phase.DETONATION, MatchController.Phase.SETTLING,
				MatchController.Phase.ASSISTANCE, MatchController.Phase.COLLAPSE, MatchController.Phase.OVER]:
			camera.mode = IsoCamera.Mode.CINEMATIC
			camera.cinematic_size = 68.0
			camera.cinematic_focus = Vector3(0, 25.0, 0)
			if game.phase == MatchController.Phase.DETONATION and world.live_bombs() > 0:
				var c := world.bomb_center()
				camera.cinematic_size = 50.0
				camera.cinematic_focus = Vector3(c.x * 0.35, clampf(c.y, 14.0, 34.0), c.z * 0.35)
			elif game.phase == MatchController.Phase.ASSISTANCE:
				camera.cinematic_size = 76.0
				camera.cinematic_focus = Vector3(0, 28.0, 0)
		else:
			camera.mode = IsoCamera.Mode.EXTERIOR


func _process(_delta: float) -> void:
	if game and game.phase == MatchController.Phase.OVER:
		camera.cinematic_focus = Vector3(11.0, 13.0, 0).rotated(Vector3.UP, camera.quarter * PI * 0.5)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.is_echo():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_ESCAPE:
			_toggle_pause()
		KEY_ENTER, KEY_KP_ENTER:
			if not menus.is_open():
				game.advance()
		KEY_V:
			wide_view = not wide_view
			_apply_view()
		KEY_T:
			game.toggle_mate()
		KEY_F3:
			debug.toggle()
		KEY_G:
			if sandbox:
				world.arm_bombs()
				while world.detonate_next():
					await get_tree().create_timer(0.35).timeout
		KEY_R:
			if sandbox and not menus.is_open():
				start(true)


func _toggle_pause() -> void:
	if game.phase == MatchController.Phase.IDLE or game.phase == MatchController.Phase.OVER:
		return
	if get_tree().paused:
		_resume()
	else:
		get_tree().paused = true
		menus.show_pause(_resume)


func _resume() -> void:
	get_tree().paused = false
	menus.clear()
