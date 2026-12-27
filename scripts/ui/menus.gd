class_name Menus
extends CanvasLayer
## Title, controls, pause and the end-of-match performance report.

signal match_requested()
signal sandbox_requested()
signal title_requested()
signal quit_requested()

const CONTROLS := [
	["W A S D", "Walk"], ["Shift", "Run"], ["Space", "Jump, climb a ledge, ladder or drainpipe"], ["Ctrl", "Climb down, let go, lower over an edge"],
	["Left mouse", "Use equipment. Hold to wind up a throw"], ["Right mouse", "Quick toss"], ["F", "Pick up, drag, put down"],
	["1  2  3", "Hammer, sticky charge, bowling ball"], ["4  5  6", "Jack, timber prop, steel straps"],
	["X", "Call an elevator. Inside: Space up, Ctrl down"], ["T", "Send your colleague away or back"], ["Q  E", "Turn the view"], ["Mouse wheel", "Zoom"],
	["V", "Look at the whole building"], ["Enter", "Begin early or clock out"],
	["G  /  R", "Sandbox: detonate, rebuild"], ["F3", "Structural strain view"], ["Esc", "Pause"],
]

var _screen: Control


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS


func clear() -> void:
	if _screen:
		_screen.queue_free()
		_screen = null


func is_open() -> bool:
	return _screen != null


func show_title() -> void:
	var box := _sheet(Vector2(470, 0), Control.PRESET_CENTER_LEFT, 70)
	var strip := _hazard(box)
	strip.custom_minimum_size.y = 18
	var title := UiTheme.label("LOAD\nBEARING\nIDIOTS", 92)
	title.add_theme_constant_override("line_spacing", -26)
	box.add_child(title)
	box.add_child(UiTheme.label("Two demolition companies. One building.\nWhoever brings it down loses the contract.", 20, UiTheme.CHARCOAL, false))
	_gap(box, 10)
	_button(box, "START MATCH", UiTheme.YELLOW, func() -> void: match_requested.emit()).grab_focus()
	_button(box, "SANDBOX", UiTheme.PAPER, func() -> void: sandbox_requested.emit())
	_button(box, "CONTROLS", UiTheme.PAPER, func() -> void: show_controls(show_title))
	_button(box, "QUIT", UiTheme.PAPER, func() -> void: quit_requested.emit())


func show_controls(back: Callable) -> void:
	var box := _sheet(Vector2(560, 0), Control.PRESET_CENTER_LEFT, 70)
	box.add_child(UiTheme.label("OPERATING PROCEDURE", 40))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 7)
	box.add_child(grid)
	for c in CONTROLS:
		grid.add_child(UiTheme.label(c[0], 20, UiTheme.ORANGE))
		grid.add_child(UiTheme.label(c[1], 19, UiTheme.CHARCOAL, false))
	_gap(box, 8)
	_button(box, "BACK", UiTheme.YELLOW, back).grab_focus()


func show_pause(resume: Callable) -> void:
	var box := _sheet(Vector2(430, 0), Control.PRESET_CENTER, 0)
	box.add_child(UiTheme.label("WORK SUSPENDED", 42))
	_button(box, "RESUME", UiTheme.YELLOW, resume).grab_focus()
	_button(box, "CONTROLS", UiTheme.PAPER, func() -> void: show_controls(show_pause.bind(resume)))
	_button(box, "START OVER", UiTheme.PAPER, func() -> void: match_requested.emit())
	_button(box, "MAIN MENU", UiTheme.PAPER, func() -> void: title_requested.emit())


func show_report(r: Dictionary) -> void:
	var win: int = r["winner"]
	var box := _sheet(Vector2(610, 0), Control.PRESET_CENTER_RIGHT, -60)
	_hazard(box).custom_minimum_size.y = 14
	box.add_child(UiTheme.label("OFFICIAL PERFORMANCE REPORT", 20, UiTheme.MUTED))
	var head := UiTheme.label("%s WINS\nTHE CONTRACT" % UiTheme.TEAM_NAMES[win], 58, UiTheme.TEAM_COLORS[win])
	head.add_theme_constant_override("line_spacing", -14)
	box.add_child(head)
	box.add_child(UiTheme.label("%s was operating the building at the time of its collapse." % UiTheme.TEAM_NAMES[r["loser"]], 18, UiTheme.CHARCOAL, false))
	_gap(box, 4)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 5)
	box.add_child(grid)
	var rows := [
		["", UiTheme.TEAM_NAMES[0], UiTheme.TEAM_NAMES[1]],
		["Approved demolition", str(r["totals"][0]), str(r["totals"][1])],
		["Components destroyed", str(r["components"][0]), str(r["components"][1])],
		["Household items lost", str(r["furniture"][0]), str(r["furniture"][1])],
	]
	for i in rows.size():
		for c in 3:
			var color: Color = UiTheme.CHARCOAL if c == 0 else UiTheme.TEAM_COLORS[c - 1]
			grid.add_child(UiTheme.label(rows[i][c], 20, color, c > 0 or i == 0))
	_gap(box, 4)
	var closest: Dictionary = r["closest"]
	var facts := PackedStringArray([
		"Turns survived: %d" % (int(r["turns"]) - 1),
		"Busiest turn: %s, %d points" % [UiTheme.TEAM_NAMES[r["biggest_turn"]["team"]], r["biggest_turn"]["points"]],
		"Unapproved demolition: %d points, by %s" % [r["unapproved"], UiTheme.TEAM_NAMES[r["loser"]]],
		"Floors remaining: %d of %d" % [r["floors"], r["storeys"]],
		"Final inspector elevation: %.1f m" % maxf(0.0, r["duck_height"]),
	])
	if closest["round"] > 0:
		facts.append("Closest surviving turn: %s, round %d" % [UiTheme.TEAM_NAMES[closest["team"]], closest["round"]])
	box.add_child(UiTheme.label("\n".join(facts), 18, UiTheme.CHARCOAL, false))
	_gap(box, 8)
	var again := _button(box, "REMATCH", UiTheme.YELLOW, func() -> void: match_requested.emit())
	again.add_theme_font_size_override("font_size", 46)
	again.grab_focus()
	_button(box, "MAIN MENU", UiTheme.PAPER, func() -> void: title_requested.emit())


# --- Pieces -------------------------------------------------------------------------------------

func _sheet(min_size: Vector2, preset: Control.LayoutPreset, shift: float) -> VBoxContainer:
	clear()
	_screen = Control.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	var paper := PanelContainer.new()
	var style := UiTheme.box(UiTheme.PAPER, 8, 4, UiTheme.CHARCOAL, 28)
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 1
	style.shadow_offset = Vector2(9, 9)
	paper.add_theme_stylebox_override("panel", style)
	paper.custom_minimum_size = min_size
	_screen.add_child(paper)
	paper.set_anchors_and_offsets_preset(preset)
	paper.grow_vertical = Control.GROW_DIRECTION_BOTH
	paper.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset == Control.PRESET_CENTER_LEFT:
		paper.grow_horizontal = Control.GROW_DIRECTION_END
	elif preset == Control.PRESET_CENTER_RIGHT:
		paper.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	paper.offset_left += shift
	paper.offset_right += shift
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	paper.add_child(box)
	return box


func _gap(box: Control, height: float) -> void:
	var g := Control.new()
	g.custom_minimum_size.y = height
	box.add_child(g)


func _hazard(box: Control) -> Control:
	var c := Control.new()
	c.clip_contents = true
	box.add_child(c)
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(Vector2.ZERO, c.size), UiTheme.YELLOW)
		var x := -c.size.y
		while x < c.size.x:
			c.draw_colored_polygon(PackedVector2Array([Vector2(x, c.size.y), Vector2(x + 16, c.size.y),
					Vector2(x + 16 + c.size.y, 0), Vector2(x + c.size.y, 0)]), UiTheme.CHARCOAL)
			x += 36.0)
	return c


func _button(box: Control, text: String, color: Color, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", UiTheme.display_font())
	b.add_theme_font_size_override("font_size", 30)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, UiTheme.CHARCOAL)
	b.add_theme_stylebox_override("normal", UiTheme.box(color, 6, 3))
	b.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.ORANGE, 6, 3))
	b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.ORANGE.darkened(0.15), 6, 3))
	var focus := UiTheme.box(Color.TRANSPARENT, 8, 3, UiTheme.ORANGE)
	focus.set_expand_margin_all(4)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(action)
	box.add_child(b)
	return b
