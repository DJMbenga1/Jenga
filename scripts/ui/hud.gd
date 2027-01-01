class_name Hud
extends CanvasLayer
## In-match interface: team plate, clock, quota form, equipment tags, duck monitor, announcements.

## What to know about a tool before the click.
const HINTS := {
	"drill": "[Click] start the jackhammer. It takes three quick clicks to stop.",
	"saw": "[Click] start the saw. It pulls forward and takes four quick clicks to stop.",
	"thumper": "[Click] start the thumper. It breaks the floor you stand on.",
	"mender": "[Click] start the mending cannon. It repairs what it hits and pushes you away. Four quick clicks stop it.",
	"foam": "[Click] lob foam. Under a ceiling it sets as a pillar, anywhere else as a block.",
	"turbo": "Works from the seat of the crane or a vehicle.",
	"spill": "Works from the seat of the crane or a vehicle.",
	"bomb": "[Click] stick a charge. It goes off after five seconds.",
	"rocket": "[Click] fire. Mind what is behind you.",
	"big": "[Click] light it. You have eight seconds.",
	"gas": "[Click] open the valve and let go.",
	"winch": "[Click] hook something. One of you will move.",
	"ball": "[Click] throw. It throws back.",
	"strap": "[Click] strap a column, beam, wall or floor, then stand back.",
	"bouncer": "[Click] let it go, preferably at the building and not next to yourself.",
	"cushion": "[Click] inflate the airbag. It catches debris and people.",
}

var game: MatchController
var player: PlayerController
var cutaway: Cutaway
var world: GameWorld
var sfx: Sfx
## Off duty: whoever is being watched instead of one's own worker.
var watching: Worker

var _root: Control
var _plate: PanelContainer
var _team: Label
var _round: Label
var _phase: Label
var _clock: Label
var _meter: QuotaMeter
var _cards: Dictionary = {}
var _counts: Dictionary = {}
var _row: HBoxContainer
var _shown: Array = []
var _seated: bool = false
var _crew: VBoxContainer
var _alarm: Label
var _kit_name: Label
var _shelf: Control
var _tag: PanelContainer
var _tag_label: Label
var _tag_value: Label
var _prompt: Label
var _corner: VBoxContainer
var _floor: Label
var _plan: FloorPlan
var _banner: PanelContainer
var _banner_label: Label
var _banner_time: float = 0.0
var _chain: Label
var _chain_time: float = 0.0
## The last thing that scored, until the next frame shows it: [progress, label, value].
var _news: Array = []
var _duck_view: SubViewport
var _duck_cam: Camera3D
var _duck_status: Label
var _duck_panel: PanelContainer
var _turn_card: Control
var _turn_team: Label
var _turn_quota: Label
var _turn_hint: Label
var _turn_file: Label
var _power: ProgressBar
var _last_tick: int = -1
var _frame: int = 0


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_plate()
	_build_crew()
	_build_meter()
	_build_tools()
	_build_duck_monitor()
	_build_tag()
	_build_banner()
	_build_turn_card()
	_plan = FloorPlan.new()
	_plan.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_plan.offset_left = -FloorPlan.SIZE.x - 20
	_plan.offset_top = -FloorPlan.SIZE.y - 20
	_plan.offset_right = -20
	_plan.offset_bottom = -20
	_root.add_child(_plan)


func bind(m: MatchController, p: PlayerController, c: Cutaway, w: GameWorld) -> void:
	game = m
	player = p
	cutaway = c
	world = w
	m.phase_changed.connect(_on_phase)
	m.turn_started.connect(_on_turn)
	m.progress_changed.connect(func(progress: int, _quota: int, label: String, value: int) -> void:
		_news = [progress, label, value])
	m.quota_met.connect(func() -> void:
		if not _news.is_empty():
			_meter.set_progress(_news[0], _news[1], _news[2])
			_news = []
		_meter.approve()
		sfx.ui("stamp", 0.0))
	m.equipment_changed.connect(_on_equipment)
	m.announced.connect(announce)
	p.tool_selected.connect(func(_id: String) -> void:
		_refresh_cards()
		sfx.ui("click", -8.0))
	_duck_view.world_3d = w.get_world_3d()
	_plan.bind(w, c, p)
	w.pops.chained.connect(_on_chain)


func announce(text: String, urgent: bool) -> void:
	_banner_label.text = text
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_stylebox_override("panel", UiTheme.box(
			UiTheme.ALERT if urgent else UiTheme.CHARCOAL, 3, 0, UiTheme.CHARCOAL, 12))
	_banner_time = 4.2 if text.length() < 70 else 6.0
	_banner.visible = true


## A run of things breaking within moments of each other.
func _on_chain(count: int, points: int) -> void:
	_chain.text = "CHAIN x%d   +%d" % [count, points]
	_chain.add_theme_color_override("font_color", UiTheme.PAPER if count < 12 else (UiTheme.YELLOW if count < 30 else UiTheme.ORANGE))
	_chain.reset_size()
	_chain.pivot_offset = _chain.size * 0.5
	_chain.position.x = (_root.size.x - _chain.size.x) * 0.5
	_chain_time = 1.8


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
	var shelf := VBoxContainer.new()
	_shelf = shelf
	shelf.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	shelf.grow_horizontal = Control.GROW_DIRECTION_BOTH
	shelf.grow_vertical = Control.GROW_DIRECTION_BEGIN
	shelf.offset_bottom = -20
	shelf.offset_top = -20
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shelf)
	_kit_name = UiTheme.label("", 19, UiTheme.PAPER)
	_kit_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kit_name.add_theme_color_override("font_outline_color", UiTheme.CHARCOAL)
	_kit_name.add_theme_constant_override("outline_size", 7)
	shelf.add_child(_kit_name)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 10)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shelf.add_child(_row)
	_build_corner()
	_alarm = UiTheme.label("", 38, UiTheme.YELLOW)
	_alarm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alarm.add_theme_color_override("font_outline_color", UiTheme.CHARCOAL)
	_alarm.add_theme_constant_override("outline_size", 12)
	_alarm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_alarm)


## One card per tool of the crate the worker carries.
func _build_cards(tools: Array) -> void:
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	_cards.clear()
	_counts.clear()
	_shown = tools
	var n := 1
	for id: String in tools:
		if n > 1 and n == tools.size() - player.worker.pockets.size() + 1:
			# The kit on the left, what came out of the long box on the right.
			var gap := Control.new()
			gap.custom_minimum_size.x = 16
			_row.add_child(gap)
		var card := _panel(UiTheme.box(UiTheme.PAPER, 6, 3, UiTheme.CHARCOAL, 8))
		_row.add_child(card)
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


## Who is on this crew, what they carry, and who is being played.
func _build_crew() -> void:
	_crew = VBoxContainer.new()
	_crew.position = Vector2(24, 146)
	_crew.add_theme_constant_override("separation", 4)
	_crew.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_crew)


func _refresh_crew() -> void:
	var active := game.active_worker
	_crew.visible = active != null and (game.can_walk() or game.phase == MatchController.Phase.PLANNING)
	if not _crew.visible:
		return
	var n := 0
	for w in world.workers:
		if w.team != active.team:
			continue
		if _crew.get_child_count() <= n:
			var plate := _panel(UiTheme.box(UiTheme.PAPER, 4, 2, UiTheme.CHARCOAL, 5))
			plate.add_child(UiTheme.label("", 17))
			_crew.add_child(plate)
		var card := _crew.get_child(n) as PanelContainer
		var d := Tuning.role(w.role)
		var doing := ""
		if w.engine != "":
			doing = "   %s RUNNING" % Tuning.equipment(w.engine)["label"]
		elif w.is_down():
			doing = "   LYING DOWN"
		elif w.state == Worker.State.OPERATING:
			doing = "   AT THE CONTROLS"
		(card.get_child(0) as Label).text = "%d  %s   %s%s" % [w.index + 1, _name_of(w), d["label"], doing]
		card.add_theme_stylebox_override("panel", UiTheme.box(Color(d["color"]) if w == active else UiTheme.PAPER, 4, 3 if w == active else 1, UiTheme.CHARCOAL, 5))
		card.modulate.a = 1.0 if w == active else 0.75
		card.reset_size()
		n += 1


func _name_of(w: Worker) -> String:
	return w.called if w.called != "" else String(WorkerLook.BODIES[w.look.body]["name"])


## A running motor is the most important thing on the screen.
func _show_alarm(w: Worker) -> void:
	var on := w != null and w.engine != "" and game.can_act()
	_alarm.visible = on
	if not on:
		return
	var heat := w.engine_heat()
	_power.visible = true
	_power.value = heat
	_alarm.text = "%s\nCLICK FAST TO SWITCH IT OFF  %s" % [
			"IT IS ABOUT TO TEAR LOOSE" if heat > 0.7 else "%s RUNNING" % Tuning.equipment(w.engine)["label"],
			"I ".repeat(w.engine_clicks_left()).strip_edges()]
	_alarm.add_theme_color_override("font_color", UiTheme.YELLOW.lerp(UiTheme.ALERT, clampf(heat * 1.4 - 0.3, 0.0, 1.0)))
	_alarm.reset_size()
	var shake := Vector2(sin(_frame * 2.1), cos(_frame * 1.7)) * heat * 5.0
	_alarm.position = Vector2((_root.size.x - _alarm.size.x) * 0.5, _root.size.y * 0.66) + shake
	_power.position = Vector2((_root.size.x - _power.size.x) * 0.5, _root.size.y * 0.66 - 24.0)

func _build_corner() -> void:
	var left := VBoxContainer.new()
	_corner = left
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
	_chain = UiTheme.label("", 44, UiTheme.PAPER)
	_chain.add_theme_color_override("font_outline_color", UiTheme.CHARCOAL)
	_chain.add_theme_constant_override("outline_size", 14)
	_chain.position.y = 205
	_chain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chain.visible = false
	_root.add_child(_chain)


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
	_turn_file = UiTheme.label("", 20, UiTheme.MUTED)
	box.add_child(_turn_file)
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
	var missed: int = game.misses[team]
	_turn_file.text = "NO MISSED QUOTAS ON FILE" if missed == 0 else "MISSED QUOTAS ON FILE: %d\nNEXT TIME CORPORATE SENDS %s" % [missed, _threat(missed + 1)]
	_turn_file.add_theme_color_override("font_color", UiTheme.MUTED if missed == 0 else UiTheme.ALERT)
	var jobs := PackedStringArray()
	for w in world.workers:
		if w.team == team:
			jobs.append("%s: %s" % [_name_of(w), Tuning.role(w.role)["label"]])
	_turn_hint.text = "%s\n%s%s" % ["\n".join(jobs), "The precision laser is on site.\n" if world.laser.loaded else "",
			"Press Enter to begin early." if game.active_worker == null or game.active_worker.team == team or not game.shared
			else "You are off duty. Stay outside, or press Tab to watch them."]
	sfx.ui("paper", -6.0)


## What a team has coming at its `miss`-th missed quota.
static func _threat(miss: int) -> String:
	var titles := CorporateAssistance.kinds_at(miss).map(func(k: String) -> String:
		return CorporateAssistance.data()["kinds"][k]["title"])
	return "TWO OF ITS\nWORST AT ONCE" if miss > CorporateAssistance.highest_level() else "\nOR ".join(titles)


func _on_phase(p: MatchController.Phase) -> void:
	var P := MatchController.Phase
	_phase.text = {P.PLANNING: "PLANNING", P.SABOTAGE: "SABOTAGE", P.EVACUATION: "EVACUATE", P.DETONATION: "DETONATION",
			P.SETTLING: "SETTLING", P.ASSISTANCE: "CORPORATE ASSISTANCE: %s" % game.assistance.title(), P.RESOLUTION: "INSPECTION PASSED",
			P.COLLAPSE: "CONTRACT TERMINATED", P.SANDBOX: "PRACTICE"}.get(p, "")
	_turn_card.visible = p == P.PLANNING
	_plan.visible = p != P.PLANNING
	_meter.visible = p != P.SANDBOX and p != P.OVER
	visible = p != P.OVER
	if p == P.SANDBOX:
		_team.text = "SANDBOX"
		_round.text = "UNSUPERVISED"


func _on_equipment(counts: Dictionary) -> void:
	for id: String in _counts:
		(_counts[id] as Label).text = "" if counts[id] < 0 else amount_text(id, counts[id])
	_refresh_cards()


## "3", or "12s" for things that run on a clock.
static func amount_text(id: String, count: int) -> String:
	var d := Tuning.equipment(id)
	return "%ds" % ceili(count / float(d["per_second"])) if d.has("per_second") else str(count)


func _refresh_cards() -> void:
	if _shown != player.tools():
		_build_cards(player.tools())
		for id: String in _counts:
			var left := int(game.equipment.get(id, 0))
			(_counts[id] as Label).text = "" if left < 0 else amount_text(id, left)
	if player.tool_id == "" or not is_instance_valid(player.worker):
		return
	_kit_name.text = "%s:  %s" % [Tuning.role(player.worker.role)["label"], Tuning.equipment(player.tool_id)["label"]]
	# The laser has a seat but no engine.
	var engine := _seated and player.worker.machine != world.laser
	if _seated:
		var keys := PackedStringArray()
		for i in _shown.size():
			if engine and Tuning.equipment(_shown[i]).has("seat"):
				keys.append("[%d] %s" % [i + 1, Tuning.equipment(_shown[i])["label"]])
		_kit_name.text = "     ".join(keys)
	for id: String in _cards:
		var chosen := engine and Tuning.equipment(id).has("seat") if _seated else id == player.tool_id
		var empty: bool = game.equipment.get(id, 0) == 0
		var style := UiTheme.box(UiTheme.YELLOW if chosen else UiTheme.PAPER, 6, 5 if chosen else 3, UiTheme.CHARCOAL, 8)
		(_cards[id] as PanelContainer).add_theme_stylebox_override("panel", style)
		(_cards[id] as PanelContainer).modulate.a = 0.4 if empty or (_seated and not chosen) else 1.0

func _process(delta: float) -> void:
	if game == null or not is_instance_valid(world):
		return
	_frame += 1
	if not _news.is_empty():
		_meter.set_progress(_news[0], _news[1], _news[2])
		_news = []
	_update_clock()
	_update_tag()
	_update_prompts()
	_plan.worker = game.active_worker
	_show_alarm(game.active_worker)
	if _frame % 10 == 0:
		_refresh_crew()
	_banner_time -= delta
	if _banner_time <= 0.0:
		_banner.visible = false
	_chain_time -= delta
	_chain.visible = _chain_time > 0.0
	_chain.modulate.a = clampf(_chain_time * 2.5, 0.0, 1.0)
	_chain.scale = Vector2.ONE * (1.0 + 0.35 * maxf(0.0, _chain_time - 1.65) / 0.15)
	_update_duck()


func _update_clock() -> void:
	var timed := game.phase in [MatchController.Phase.PLANNING, MatchController.Phase.SABOTAGE, MatchController.Phase.EVACUATION,
			MatchController.Phase.SETTLING]
	_clock.visible = timed
	if not timed:
		return
	var s := maxi(0, ceili(game.time_left))
	_clock.text = "%d:%02d" % [s / 60, s % 60]
	if s != _last_tick:
		_last_tick = s
		if s <= 10 and s > 0 and game.can_act():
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
	_shelf.visible = game.can_act() or game.phase == MatchController.Phase.PLANNING and not (game.shared and w != null and w.team != game.team)
	if _seated != (w != null and w.state == Worker.State.OPERATING):
		_seated = not _seated
		_refresh_cards()
	# Clear of the equipment cards, however many there are.
	_corner.offset_bottom = -132.0 if _shelf.visible and _corner.get_combined_minimum_size().x + 40.0 > _shelf.position.x else -22.0
	_corner.offset_top = _corner.offset_bottom - _corner.get_combined_minimum_size().y
	if w == null or not game.can_act():
		_floor.text = ""
		_prompt.text = _off_duty(w) if w != null and game.shared and game.can_walk() else ""
		return
	_floor.text = ""
	if cutaway.level >= 0:
		_floor.text = "FLOOR %d   %d%% RATE" % [cutaway.level + 1, roundi(Tuning.height_factor(cutaway.level) * 100.0)]
	if world.plumbing.gas_at(w.chest()) > 0.04:
		_floor.text += "%sGAS %d%%" % ["   " if _floor.text != "" else "", ceili(world.plumbing.gas_at(w.chest()) * 100.0)]
	var lines := PackedStringArray()
	for id in w.mislaid:
		lines.append("A resident has your %s. Knock them over, or wait." % String(Tuning.equipment(id)["label"]).to_lower())
	if w.state == Worker.State.TUMBLING:
		lines.append("Please remain calm." if w.held_by == null else "%s is carrying you. [Space], repeatedly, to object." % _name_of(w.held_by))
	elif w.state == Worker.State.OPERATING:
		_describe_machine(w, lines)
	elif w.state == Worker.State.CLIMBING:
		lines.append("[W] up   [S] down   [Space] %s" % ("leap off" if w._ladder.has("sections") else "step off"))
		if w._ladder.has("team") and world.routes.way_in(w._ladder, roundf((w.global_position.y - 0.2) / 6.0) * 6.0).get("why", "") == "wall":
			lines.append("There is a wall here. A window or a hole would do.")
	elif w.state == Worker.State.RIDING:
		lines.append("[Space] let go")
	elif w.state == Worker.State.HANGING:
		lines.append("[W] pull up   [A][D] shuffle   [Ctrl] let go")
	elif is_instance_valid(w.held):
		lines.append("[F] put %s down   [Hold click] throw" % _name_of(w.held))
	elif is_instance_valid(w.carried):
		lines.append("[F] put down   [Hold click] throw")
		if w.carried.mass > Worker.lift_limit(w.carried):
			lines.append("Too heavy to lift alone. A colleague can take the other end.")
	elif is_instance_valid(w.lift):
		lines.append("[Space] one floor up   [Ctrl] one floor down")
	else:
		var near := w.grab_candidate() if _frame % 6 == 0 else null
		if _frame % 6 != 0:
			lines = _prompt.text.split("\n", false)
		else:
			if near:
				lines.append("[F] %s %s" % ["pick up" if near.mass <= Worker.LIFT_LIMIT_KG else "drag", near.label.to_lower()])
			elif w.colleague_near() != null:
				lines.append("[F] pick up %s" % _name_of(w.colleague_near()))
			for l: Dictionary in w.ladders:
				if l.has("team") and l["team"] != w.team:
					continue
				if w.can_climb(l):
					lines.append("[Space] climb the drainpipe" if l.has("sections") else "Walk into the ladder, or [Space], to climb it")
			var lift := world.lift_near(w)
			if lift != null and lift.reachable(lift.stop_near(w.global_position.y)):
				lines.append("[X] call the %s" % ("elevator" if lift.kind == "elevator" else "goods hoist"))
			var machine := world.machine_near(w)
			if machine != null:
				var what: String = String(Tuning.equipment(machine.tool_id)["label"]).to_lower()
				if is_instance_valid(machine.pilot) and machine.pilot is Protester:
					lines.append("[F] pull the resident out of the %s" % what)
				elif not Tuning.may_drive(w.role):
					lines.append("Only the operator may use the %s. [Tab] plays the next of your crew." % what)
				elif machine.is_busy():
					lines.append("The %s is occupied." % what)
				elif machine == world.laser and not world.laser.loaded:
					lines.append("The laser has fired its shot for this round.")
				elif int(game.equipment.get(machine.tool_id, 0)) == 0:
					lines.append("The %s is out of fuel until the next turn." % what)
				else:
					lines.append("[F] sit down at the %s" % what if machine == world.laser else "[F] climb into the %s" % what)
			var extra := world.tool_offered(w)
			if extra != "" and not Tuning.may_carry(w.role, extra) and not w.has_tool(extra):
				lines.append("Locked. This box is for the %s, and you are the %s this round." % [
						String(Tuning.role(Tuning.role_for(extra))["label"]).to_lower(), String(Tuning.role(w.role)["label"]).to_lower()])
			elif extra != "":
				var what := String(Tuning.equipment(extra)["label"]).to_lower()
				var back := w.pocket_for(extra)
				if w.has_tool(extra):
					lines.append("You are carrying the %s." % what)
				else:
					lines.append("[F] take the %s%s" % [what, "" if back == "" else " and put back the %s" % String(Tuning.equipment(back)["label"]).to_lower()])
			var line: String = HINTS.get(player.tool_id, "")
			if line != "" and int(game.equipment.get(player.tool_id, 0)) != 0:
				lines.append(line)
			if player.tool_id == "rebuild" and int(game.equipment.get("rebuild", 0)) != 0:
				var spot := world.section
				lines.append(spot["why"] if spot.has("why") else "[Click] put this section back up (%d missing)" % spot["lost"].size())
			if not w.line_near().is_empty():
				lines.append("[Space] clip in and ride the harness line")
			if player.tool_id == "javelin" and int(game.equipment.get("javelin", 0)) != 0:
				var trouble := world.javelin_trouble(w)
				lines.append(trouble if trouble != "" else "[Click] fire at this spot. Hold the button and it follows your pointer.")
			if player.tool_id in ["ladder", "harness", "girder"] and int(game.equipment.get(player.tool_id, 0)) != 0:
				lines.append(world.route["why"] if world.route.has("why") else {"ladder": "[Click] put up a ladder. Only your crew can climb it.",
						"harness": "[Click] run a harness line to there. Only your crew can ride it.",
						"girder": "[Click] prop up this side with %d giant beams. Once per match." % (world.route.get("beams", []) as Array).size()}[player.tool_id])
			if player.tool_id in ["jack", "brace", "tower"] and int(game.equipment.get(player.tool_id, 0)) != 0:
				var spot := world.support_spot(w, player.tool_id)
				lines.append(spot["why"] if spot.has("why") else "[Click] set up %s%s" % [{"jack": "jack", "brace": "prop", "tower": "shoring tower"}[player.tool_id],
						" on the %s" % (spot["base"] as PropBody).label.to_lower() if spot["base"] != null else ""])
			if game.phase == MatchController.Phase.SABOTAGE and game.ledger.is_met():
				lines.append("[Enter] clock out")
			if game.phase == MatchController.Phase.SANDBOX and world.live_bombs() > 0:
				lines.append("[G] detonate")
	_prompt.text = "\n".join(lines)


## What there is to do while the other company is at work.
func _off_duty(w: Worker) -> String:
	if is_instance_valid(watching):
		return "WATCHING %s\n[Tab] next" % _name_of(watching)
	if w.state == Worker.State.TUMBLING:
		return "Please remain calm." if w.held_by == null else "%s is carrying you. [Space], repeatedly, to object." % _name_of(w.held_by)
	var lines := PackedStringArray(["OFF DUTY. The danger zone is for %s." % UiTheme.TEAM_NAMES[game.team]])
	if is_instance_valid(w.held):
		lines.append("[F] put %s down   [Hold click] throw" % _name_of(w.held))
	else:
		var near := w.colleague_near()
		if near != null:
			lines.append("[F] pick up %s" % _name_of(near))
	lines.append("[Tab] watch them at work   [V] the whole building")
	return "\n".join(lines)


func _describe_machine(w: Worker, lines: PackedStringArray) -> void:
	var id: String = w.machine.tool_id
	var fuel := int(game.equipment.get(id, 0))
	var engine := "" if fuel < 0 else "   ENGINE %s" % amount_text(id, fuel)
	if id == "crane":
		var at := world.crane.ball.global_position
		var storey := "ROOF HEIGHT" if at.y > world.building.blueprint.roof_height() else "FLOOR %d" % (int(at.y / world.building.blueprint.height) + 1)
		_floor.text = "BALL AT %s%s" % [storey, engine]
		lines.append("[W][A][S][D] drive the trolley, and the ball swings after it   [Shift] gently")
		lines.append("[Space] raise   [Ctrl] lower   [Hold click] let it drop   [F] climb out")
	elif id == "laser":
		var laser := world.laser
		_floor.text = "LASER: %s" % ("FIRING" if laser.charge > 0.0 else ("ONE SHOT" if laser.loaded else "SPENT"))
		if laser.loaded:
			var through := PackedStringArray()
			var seen := {}
			for h: Dictionary in laser.line_up:
				var what: String = (h["member"] as StructuralMember).label()
				seen[what] = int(seen.get(what, 0)) + 1
			for what: String in seen:
				through.append(what if seen[what] == 1 else "%s x%d" % [what, seen[what]])
			lines.append("Goes through: %s" % (", ".join(through).to_lower() if not through.is_empty() else "nothing at all"))
			lines.append("[W][A][S][D] aim   [Shift] finely   [Click] fire, once per round   [F] get up")
		else:
			lines.append("[F] get up")
		return
	else:
		var v := w.machine as Vehicle
		_floor.text = "%s%s" % [Tuning.equipment(id)["label"], engine]
		lines.append("[W] forward   [S] brake, reverse   [A][D] steer   [Shift] too fast   [F] jump off")
		if id == "forklift":
			lines.append("[Space][Ctrl] forks up and down   [Click] %s" % ("fling the load" if is_instance_valid(v.load) else "pick up a load"))
		elif id == "excavator":
			var dig := v as Excavator
			_floor.text += "   BUCKET %.1f OF %d T" % [dig.haul / 1000.0, int(float(Tuning.equipment(id)["load"]) / 1000.0)]
			if dig.haul > 0.0 and dig.skip_near() != null:
				lines.append("[Hold click] tip it into the skip")
			elif dig.is_full():
				lines.append("The bucket is full. Raise it over one of the orange skips.")
			else:
				lines.append("[Hold click] scoop up debris and furniture   [Space][Ctrl] arm up and down")
		else:
			lines.append("[Hold click] drill   [Space][Ctrl] aim it up and down")
	if w.machine.turbo.is_spent():
		lines.append("The engine is getting its breath back.")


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
