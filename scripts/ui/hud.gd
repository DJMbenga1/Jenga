class_name Hud
extends CanvasLayer
## In-match interface: team plate, clock, quota form, equipment tags, duck monitor, announcements.

var game: MatchController
var player: PlayerController
var cutaway: Cutaway
var world: GameWorld
var sfx: Sfx

var _root: Control
var _plate: PanelContainer
var _team: Label
var _round: Label
var _phase: Label
var _clock: Label
var _meter: QuotaMeter
var _cards: Dictionary = {}
var _counts: Dictionary = {}
var _tag: PanelContainer
var _tag_label: Label
var _tag_value: Label
var _prompt: Label
var _floor: Label
var _banner: PanelContainer
var _banner_label: Label
var _banner_time: float = 0.0
var _duck_view: SubViewport
var _duck_cam: Camera3D
var _duck_status: Label
var _duck_panel: PanelContainer
var _turn_card: Control
var _turn_team: Label
var _turn_quota: Label
var _turn_hint: Label
var _power: ProgressBar
var _last_tick: int = -1
var _frame: int = 0


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_plate()
	_build_meter()
	_build_tools()
	_build_duck_monitor()
	_build_tag()
	_build_banner()
	_build_turn_card()


func bind(m: MatchController, p: PlayerController, c: Cutaway, w: GameWorld) -> void:
	game = m
	player = p
	cutaway = c
	world = w
	m.phase_changed.connect(_on_phase)
	m.turn_started.connect(_on_turn)
	m.progress_changed.connect(func(progress: int, _quota: int, label: String, value: int) -> void:
		_meter.set_progress(progress, label, value))
	m.quota_met.connect(func() -> void:
		_meter.approve()
		sfx.ui("stamp", 0.0))
	m.equipment_changed.connect(_on_equipment)
	m.announced.connect(announce)
	p.tool_selected.connect(func(_id: String) -> void:
		_refresh_cards()
		sfx.ui("click", -8.0))
	_duck_view.world_3d = w.get_world_3d()


func announce(text: String, urgent: bool) -> void:
	_banner_label.text = text
	_banner.add_theme_stylebox_override("panel", UiTheme.box(
			UiTheme.ALERT if urgent else UiTheme.CHARCOAL, 3, 0, UiTheme.CHARCOAL, 12))
	_banner_time = 4.2
	_banner.visible = true


# --- Building the panels ------------------------------------------------------------------------

func _panel(style: StyleBox) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_plate() -> void:
	_plate = _panel(UiTheme.box(UiTheme.TEAM_COLORS[0], 6, 3, UiTheme.CHARCOAL, 14))
	_plate.position = Vector2(22, 20)
	_root.add_child(_plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_plate.add_child(row)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -3)
	row.add_child(names)
	_round = UiTheme.label("ROUND 1", 17, Color(UiTheme.PAPER, 0.85))
	names.add_child(_round)
	_team = UiTheme.label("RED & SONS", 31, UiTheme.PAPER)
	names.add_child(_team)
	_phase = UiTheme.label("PLANNING", 17, Color(UiTheme.PAPER, 0.85))
	names.add_child(_phase)
	_clock = UiTheme.label("0:00", 58, UiTheme.PAPER)
	_clock.custom_minimum_size.x = 112
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_clock)


func _build_meter() -> void:
	_meter = QuotaMeter.new()
	_meter.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_meter.offset_left = -215
	_meter.offset_right = 215
	_meter.offset_top = 12
	_meter.offset_bottom = 124
	_root.add_child(_meter)


func _build_tools() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_bottom = -20
	row.offset_top = -20
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(row)
	var n := 1
	for id: String in Tuning.file("equipment")["order"]:
		var card := _panel(UiTheme.box(UiTheme.PAPER, 6, 3, UiTheme.CHARCOAL, 8))
		row.add_child(card)
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		card.add_child(box)
		var key := UiTheme.label(str(n), 18, UiTheme.MUTED)
		key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		box.add_child(key)
		box.add_child(ToolIcon.new(id))
		var count := UiTheme.label("", 30)
		count.custom_minimum_size.x = 26
		box.add_child(count)
		_cards[id] = card
		_counts[id] = count
		n += 1
	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	left.offset_left = 24
	left.offset_bottom = -22
	left.offset_top = -22
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(left)
	_floor = UiTheme.label("", 34, UiTheme.PAPER)
	_floor.add_theme_color_override("font_outline_color", UiTheme.CHARCOAL)
	_floor.add_theme_constant_override("outline_size", 9)
	left.add_child(_floor)
	_prompt = UiTheme.label("", 19, UiTheme.PAPER, false)
	_prompt.add_theme_color_override("font_outline_color", UiTheme.CHARCOAL)
	_prompt.add_theme_constant_override("outline_size", 7)
	left.add_child(_prompt)
	_power = ProgressBar.new()
	_power.custom_minimum_size = Vector2(120, 14)
	_power.max_value = 1.0
	_power.show_percentage = false
	_power.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power.add_theme_stylebox_override("background", UiTheme.box(UiTheme.PAPER, 2, 2, UiTheme.CHARCOAL, 0))
	_power.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.ORANGE, 2, 2, UiTheme.CHARCOAL, 0))
	_power.visible = false
	_root.add_child(_power)


func _build_duck_monitor() -> void:
	_duck_panel = _panel(UiTheme.box(UiTheme.CHARCOAL, 8, 3, UiTheme.CHARCOAL, 7))
	_duck_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_duck_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_duck_panel.offset_right = -22
	_duck_panel.offset_left = -22
	_duck_panel.offset_top = 20
	_root.add_child(_duck_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_duck_panel.add_child(box)
	_duck_view = SubViewport.new()
	_duck_view.size = Vector2i(208, 150)
	_duck_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_duck_view.msaa_3d = Viewport.MSAA_2X
	_duck_view.positional_shadow_atlas_size = 0
	_root.add_child(_duck_view)
	_duck_cam = Camera3D.new()
	_duck_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_duck_cam.size = 9.2
	_duck_cam.far = 90.0
	_duck_view.add_child(_duck_cam)
	var pic := TextureRect.new()
	pic.texture = _duck_view.get_texture()
	pic.custom_minimum_size = Vector2(208, 150)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	_duck_status = UiTheme.label("INSPECTOR: CALM", 18, UiTheme.PAPER)
	_duck_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_duck_status)


func _build_tag() -> void:
	_tag = _panel(UiTheme.box(UiTheme.YELLOW, 4, 2, UiTheme.CHARCOAL, 6))
	_tag.visible = false
	_root.add_child(_tag)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_tag.add_child(row)
	_tag_label = UiTheme.label("", 18)
	row.add_child(_tag_label)
	_tag_value = UiTheme.label("", 18, UiTheme.ALERT)
	row.add_child(_tag_value)


func _build_banner() -> void:
	_banner = _panel(UiTheme.box(UiTheme.CHARCOAL, 3, 0))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 140
	_banner.visible = false
	_root.add_child(_banner)
	_banner_label = UiTheme.label("", 23, UiTheme.PAPER)
	_banner.add_child(_banner_label)


func _build_turn_card() -> void:
	var card := _panel(UiTheme.box(UiTheme.PAPER, 8, 4, UiTheme.CHARCOAL, 22))
	card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.offset_left = -28
	card.offset_right = -28
	card.offset_top = -28
	card.offset_bottom = -28
	_root.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	box.add_child(UiTheme.label("WORK ORDER", 18, UiTheme.MUTED))
	_turn_team = UiTheme.label("", 44, UiTheme.TEAM_COLORS[0])
	box.add_child(_turn_team)
	_turn_quota = UiTheme.label("", 28)
	box.add_child(_turn_quota)
	_turn_hint = UiTheme.label("Pass the controls to the next crew.\nLoose objects cover at most 40% of a quota.\nPress Enter to begin early.", 18, UiTheme.CHARCOAL, false)
	box.add_child(_turn_hint)
	_turn_card = card


# --- Updates ------------------------------------------------------------------------------------

func _on_turn(team: int, round_index: int, quota: int, reduced: bool) -> void:
	_meter.reset(quota)
	_team.text = UiTheme.TEAM_NAMES[team]
	_round.text = "ROUND %d" % (round_index + 1)
	_plate.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.TEAM_COLORS[team], 6, 3, UiTheme.CHARCOAL, 14))
	_turn_team.text = "%s DEMOLITION" % UiTheme.TEAM_NAMES[team]
	_turn_team.add_theme_color_override("font_color", UiTheme.TEAM_COLORS[team])
	_turn_quota.text = "QUOTA %d%s" % [quota, "  (FINAL INSPECTION)" if reduced else ""]
	sfx.ui("paper", -6.0)


func _on_phase(p: MatchController.Phase) -> void:
	var P := MatchController.Phase
	_phase.text = {P.PLANNING: "PLANNING", P.SABOTAGE: "SABOTAGE", P.EVACUATION: "EVACUATE", P.DETONATION: "DETONATION",
			P.SETTLING: "SETTLING", P.ASSISTANCE: "CORPORATE ASSISTANCE", P.RESOLUTION: "INSPECTION PASSED",
			P.COLLAPSE: "CONTRACT TERMINATED", P.SANDBOX: "PRACTICE"}.get(p, "")
	_turn_card.visible = p == P.PLANNING
	_meter.visible = p != P.SANDBOX and p != P.OVER
	visible = p != P.OVER
	if p == P.SANDBOX:
		_team.text = "SANDBOX"
		_round.text = "UNSUPERVISED"


func _on_equipment(counts: Dictionary) -> void:
	for id: String in counts:
		(_counts[id] as Label).text = "" if counts[id] < 0 else str(counts[id])
	_refresh_cards()


func _refresh_cards() -> void:
	for id: String in _cards:
		var chosen := id == player.tool_id
		var empty: bool = game.equipment.get(id, 0) == 0
		var style := UiTheme.box(UiTheme.YELLOW if chosen else UiTheme.PAPER, 6, 5 if chosen else 3, UiTheme.CHARCOAL, 8)
		(_cards[id] as PanelContainer).add_theme_stylebox_override("panel", style)
		(_cards[id] as PanelContainer).modulate.a = 0.4 if empty else 1.0


func _process(delta: float) -> void:
	if game == null or not is_instance_valid(world):
		return
	_frame += 1
	_update_clock()
	_update_tag()
	_update_prompts()
	_banner_time -= delta
	if _banner_time <= 0.0:
		_banner.visible = false
	_update_duck()


func _update_clock() -> void:
	var timed := game.phase in [MatchController.Phase.PLANNING, MatchController.Phase.SABOTAGE, MatchController.Phase.EVACUATION]
	_clock.visible = timed
	if not timed:
		return
	var s := maxi(0, ceili(game.time_left))
	_clock.text = "%d:%02d" % [s / 60, s % 60]
	if s != _last_tick:
		_last_tick = s
		if s <= 10 and s > 0 and game.phase != MatchController.Phase.PLANNING:
			sfx.ui("beep", -8.0, 1.2 if s <= 3 else 1.0)
	_clock.add_theme_color_override("font_color", UiTheme.YELLOW if s <= 10 else UiTheme.PAPER)


func _update_tag() -> void:
	var charge := game.active_worker.throw_charge() if game.active_worker else -1.0
	_power.visible = charge >= 0.0
	if _power.visible:
		_power.value = charge
		_power.position = _root.get_local_mouse_position() + Vector2(-60, 26)
	var t := player.target
	_tag.visible = not t.is_empty() and game.can_act()
	if not _tag.visible:
		return
	_tag_label.text = t["label"]
	_tag_value.text = str(t["value"]) if t["value"] > 0 else ""
	_tag.modulate.a = 1.0 if t["in_reach"] else 0.55
	_tag.reset_size()
	var m := _root.get_local_mouse_position() + Vector2(22, 16)
	_tag.position = m.clamp(Vector2.ZERO, _root.size - _tag.size)


func _update_prompts() -> void:
	var w := game.active_worker
	if w == null or not game.can_act():
		_floor.text = ""
		_prompt.text = ""
		return
	_floor.text = ""
	if cutaway.level >= 0:
		_floor.text = "FLOOR %d   %d%% RATE" % [cutaway.level + 1, roundi(Tuning.height_factor(cutaway.level) * 100.0)]
	var lines := PackedStringArray()
	if w.state == Worker.State.TUMBLING:
		lines.append("Please remain calm.")
	elif w.state == Worker.State.CLIMBING:
		lines.append("[W] climb   [Ctrl] down   [Space] %s" % ("leap off" if w._ladder.has("sections") else "step off"))
	elif w.state == Worker.State.HANGING:
		lines.append("[W] pull up   [A][D] shuffle   [Ctrl] let go")
	elif is_instance_valid(w.carried):
		lines.append("[F] put down   [Hold click] throw")
		if w.carried.mass > Worker.lift_limit(w.carried):
			lines.append("Too heavy to lift alone. Your colleague can take the other end.")
	elif is_instance_valid(w.lift):
		lines.append("[Space] up   [Ctrl] down")
	else:
		var near := w.grab_candidate() if _frame % 6 == 0 else null
		if _frame % 6 != 0:
			lines = _prompt.text.split("\n", false)
		else:
			if near:
				lines.append("[F] %s %s" % ["pick up" if near.mass <= Worker.LIFT_LIMIT_KG else "drag", near.label.to_lower()])
			for l: Dictionary in w.ladders:
				if w.can_climb(l):
					lines.append("[Space] climb %s" % ("drainpipe" if l.has("sections") else "ladder"))
			var lift := world.lift_near(w)
			if lift != null and lift.reachable(lift.stop_near(w.global_position.y)):
				lines.append("[X] call the %s" % ("elevator" if lift.kind == "elevator" else "goods hoist"))
			if player.tool_id in ["jack", "brace"] and int(game.equipment.get(player.tool_id, 0)) != 0:
				var spot := world.support_spot(w, player.tool_id)
				lines.append(spot["why"] if spot.has("why") else "[Click] set up %s%s" % ["jack" if player.tool_id == "jack" else "prop",
						" on the %s" % (spot["base"] as PropBody).label.to_lower() if spot["base"] != null else ""])
			elif player.tool_id == "strap" and int(game.equipment.get("strap", 0)) != 0:
				lines.append("[Click] strap a column, beam, wall or floor")
			if game.phase == MatchController.Phase.SABOTAGE and (game.ledger.is_met() or world.live_bombs() > 0):
				lines.append("[Enter] clock out")
			if game.phase == MatchController.Phase.SANDBOX and world.live_bombs() > 0:
				lines.append("[G] detonate")
	_prompt.text = "\n".join(lines)


func _update_duck() -> void:
	var duck := world.duck
	var at := duck.global_position + Vector3(0, 2.5, 0)
	_duck_cam.global_position = at + Vector3(0.65, 0.42, 1.0).normalized() * 40.0
	_duck_cam.look_at(at)
	if _frame % 3 == 0:
		_duck_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var mood := "CALM"
	var color := UiTheme.PAPER
	if world.duck_is_loose():
		mood = "RELOCATING"
		color = UiTheme.ORANGE
	elif duck.worry > 0.7:
		mood = "DISTRESSED"
		color = UiTheme.ORANGE
	elif duck.worry > 0.25:
		mood = "CONCERNED"
		color = UiTheme.YELLOW
	_duck_status.text = "INSPECTOR: " + mood
	_duck_status.add_theme_color_override("font_color", color)
