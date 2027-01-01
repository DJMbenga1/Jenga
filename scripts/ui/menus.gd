class_name Menus
extends CanvasLayer
## Title, controls, pause and the end-of-match performance report.

signal match_requested()
signal sandbox_requested()
signal title_requested()
signal quit_requested()

const CONTROLS := [
	["W A S D", "Walk"], ["Shift", "Run"], ["Space", "Jump, climb a ledge or drainpipe"], ["Ladder", "Walk into it. W climbs, S climbs down, Space steps off"], ["Ctrl", "Let go, lower over an edge"],
	["Left mouse", "Use equipment. Motors need quick clicks to stop. Hold to wind up a throw"], ["Right mouse", "Quick toss"], ["F", "Pick up, drag, put down. Also colleagues. If it happens to you: Space, repeatedly"],
	["1 to 5", "Pick equipment. In a driver's seat: turbo and fuel leak"], ["F at the boxes", "Teal: company tools for everybody. The other three open only for the trade you have this round. Two tools at most"], ["Tab", "Play the next member of your crew. Off duty: watch the others at work"],
	["F at a machine", "Operators only. W forward, S reverse, A and D steer. Space and Ctrl raise and lower, click works it"],
	["X", "Call an elevator. Inside: Space up, Ctrl down"], ["T", "Send your colleagues away or back"], ["Q  E", "Turn the view"], ["Mouse wheel", "Zoom"],
	["V", "Look at the whole building"], ["F6", "Indoors: look down from above, or from the usual angle"], ["Enter", "Begin early or clock out"],
	["G  /  R", "Sandbox: detonate, rebuild"], ["F3", "Structural strain view"], ["Esc", "Pause"],
]

var net: NetSession
var _screen: Control
var _lobby: Control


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
	_button(box, "SEVERAL COMPUTERS", UiTheme.YELLOW, func() -> void: show_together(""))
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


## Between several computers nothing stops while this is open.
func show_site_menu(hosting: bool) -> void:
	var box := _sheet(Vector2(430, 0), Control.PRESET_CENTER, 0)
	box.add_child(UiTheme.label("SITE OFFICE", 42))
	box.add_child(UiTheme.label("Work continues while you are in here.", 18, UiTheme.CHARCOAL, false))
	_button(box, "BACK TO WORK", UiTheme.YELLOW, clear).grab_focus()
	_button(box, "CONTROLS", UiTheme.PAPER, func() -> void: show_controls(show_site_menu.bind(hosting)))
	if hosting:
		_button(box, "EVERYBODY BACK TO THE LOBBY", UiTheme.PAPER, net.return_to_lobby)
	_button(box, "CLOSE THE SITE" if hosting else "LEAVE THE SITE", UiTheme.PAPER, func() -> void: title_requested.emit())


# --- Several computers --------------------------------------------------------------------------

## Host or join. `trouble`: why the last attempt came to nothing.
func show_together(trouble := "") -> void:
	_lobby = null
	var box := _sheet(Vector2(560, 0), Control.PRESET_CENTER_LEFT, 70)
	_hazard(box).custom_minimum_size.y = 14
	box.add_child(UiTheme.label("SEVERAL COMPUTERS", 48))
	box.add_child(UiTheme.label("Two to eight players, each at their own computer.", 18, UiTheme.CHARCOAL, false))
	if trouble != "":
		var l := UiTheme.label(trouble, 19, UiTheme.ALERT, false)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	box.add_child(UiTheme.label("YOUR NAME", 18, UiTheme.MUTED))
	var called := _entry(box, net.my_name, NetSession.NAME_LENGTH)
	called.text_changed.connect(net.rename)
	_gap(box, 4)
	_button(box, "OPEN A SITE", UiTheme.YELLOW, func() -> void: net.host()).grab_focus()
	_gap(box, 4)
	box.add_child(UiTheme.label("INVITATION FROM SOMEBODY ELSE", 18, UiTheme.MUTED))
	var where := _entry(box, "", 80)
	where.placeholder_text = "192.168.1.20:%d/ABCDE" % NetSession.PORT
	var go := func() -> void:
		if net.join(where.text):
			_show_joining()
	where.text_submitted.connect(func(_t: String) -> void: go.call())
	_button(box, "JOIN", UiTheme.PAPER, go)
	_gap(box, 4)
	_button(box, "BACK", UiTheme.PAPER, func() -> void: title_requested.emit())


func _show_joining() -> void:
	var box := _sheet(Vector2(560, 0), Control.PRESET_CENTER_LEFT, 70)
	box.add_child(UiTheme.label("CALLING THE SITE", 42))
	_button(box, "CANCEL", UiTheme.PAPER, func() -> void:
		net.leave()
		show_together()).grab_focus()


## Who is on which side, what the host has decided, and who is ready.
func show_lobby() -> void:
	var box := _sheet(Vector2(640, 0), Control.PRESET_CENTER_LEFT, 70)
	_lobby = box
	if not net.lobby_changed.is_connected(_fill_lobby):
		net.lobby_changed.connect(_fill_lobby)
	_fill_lobby()


func _fill_lobby() -> void:
	if not is_instance_valid(_lobby) or _lobby.is_queued_for_deletion() or net.state != NetSession.State.LOBBY:
		return
	var box := _lobby
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	var hosting := net.is_host()
	var me: Dictionary = net.players.get(net.me(), {})
	_hazard(box).custom_minimum_size.y = 14
	box.add_child(UiTheme.label("SITE MEETING", 48))
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 16)
	box.add_child(sides)
	var crew := int(net.settings["crew"])
	for t in 2:
		var side := PanelContainer.new()
		side.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.TEAM_COLORS[t], 6, 3, UiTheme.CHARCOAL, 12))
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.add_child(side)
		var list := VBoxContainer.new()
		list.custom_minimum_size.x = 280
		side.add_child(list)
		list.add_child(UiTheme.label(UiTheme.TEAM_NAMES[t], 28, UiTheme.PAPER))
		var n := 0
		for peer: int in net.players:
			var p: Dictionary = net.players[peer]
			if p["team"] != t:
				continue
			list.add_child(UiTheme.label("%s   %s" % [p["name"], "HOST" if peer == 1 else ("READY" if p["ready"] else "NOT READY")], 21, UiTheme.PAPER))
			n += 1
		for i in crew - n:
			list.add_child(UiTheme.label("Colleague without a player", 19, Color(UiTheme.PAPER, 0.6), false))
	if not me.is_empty():
		var other: int = 1 - int(me["team"])
		var move := _button(box, "CHANGE TO %s" % UiTheme.TEAM_NAMES[other], UiTheme.PAPER, func() -> void: net.change_me({"team": other}))
		move.disabled = net.team_size(other) >= crew
	var rules := HBoxContainer.new()
	rules.add_theme_constant_override("separation", 10)
	box.add_child(rules)
	for r: Array in [["crew", "CREWS OF %d" % crew], ["shift", "SHIFTS: %s" % NetSession.SHIFTS[net.settings["shift"]][0]],
			["quota", "QUOTAS: %s" % NetSession.QUOTAS[net.settings["quota"]][0]]]:
		if hosting:
			_button(rules, r[1], UiTheme.PAPER, func() -> void: net.next_setting(r[0])).add_theme_font_size_override("font_size", 22)
		else:
			rules.add_child(UiTheme.label(r[1], 22, UiTheme.MUTED))
	if hosting:
		_gap(box, 2)
		box.add_child(UiTheme.label("INVITATION. Click to copy, then send it to your friends.", 18, UiTheme.MUTED))
		for text in net.invitations():
			var copy := _button(box, text, UiTheme.PAPER, func() -> void: DisplayServer.clipboard_set(text))
			copy.add_theme_font_size_override("font_size", 22)
		var note := UiTheme.label("This works for everybody in the same network. Friends elsewhere need your public address instead, and your router has to pass on UDP port %d to this computer." % net.port, 16, UiTheme.CHARCOAL, false)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(note)
		var why := net.waiting_for()
		var begin := _button(box, "BEGIN" if why == "" else why.to_upper(), UiTheme.YELLOW, func() -> void: net.start_match())
		begin.disabled = why != ""
		if why == "":
			begin.grab_focus()
	elif not me.is_empty():
		var is_ready: bool = me["ready"]
		_button(box, "READY. WAITING FOR THE HOST" if is_ready else "I AM READY", UiTheme.GREEN if is_ready else UiTheme.YELLOW,
				func() -> void: net.change_me({"ready": not is_ready})).grab_focus()
	_button(box, "CLOSE THE SITE" if hosting else "LEAVE", UiTheme.PAPER, func() -> void: title_requested.emit())


func _entry(box: Control, text: String, most: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.max_length = most
	e.add_theme_font_override("font", UiTheme.display_font())
	e.add_theme_font_size_override("font_size", 26)
	for state in ["font_color", "caret_color"]:
		e.add_theme_color_override(state, UiTheme.CHARCOAL)
	e.add_theme_color_override("font_placeholder_color", Color(UiTheme.MUTED, 0.6))
	e.add_theme_stylebox_override("normal", UiTheme.box(Color.WHITE, 6, 3, UiTheme.CHARCOAL, 8))
	e.add_theme_stylebox_override("focus", UiTheme.box(Color.TRANSPARENT, 6, 3, UiTheme.ORANGE, 8))
	box.add_child(e)
	return e


func show_report(r: Dictionary, together := false, hosting := true) -> void:
	var win: int = r["winner"]
	var box := _sheet(Vector2(610, 0), Control.PRESET_CENTER_RIGHT, -60)
	_hazard(box).custom_minimum_size.y = 14
	box.add_child(UiTheme.label("OFFICIAL PERFORMANCE REPORT", 20, UiTheme.MUTED))
	var head := UiTheme.label("%s WINS\nTHE CONTRACT" % UiTheme.TEAM_NAMES[win], 58, UiTheme.TEAM_COLORS[win])
	head.add_theme_constant_override("line_spacing", -14)
	box.add_child(head)
	box.add_child(UiTheme.label(("%s no longer had any personnel on site." if r.get("forfeit", false)
			else "%s was operating the building at the time of its collapse.") % UiTheme.TEAM_NAMES[r["loser"]], 18, UiTheme.CHARCOAL, false))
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
	if together and not hosting:
		box.add_child(UiTheme.label("The host decides whether there is a rematch.", 20, UiTheme.MUTED))
		_button(box, "LEAVE THE SITE", UiTheme.PAPER, func() -> void: title_requested.emit())
		return
	var again := _button(box, "REMATCH", UiTheme.YELLOW, func() -> void: match_requested.emit())
	again.add_theme_font_size_override("font_size", 46)
	again.grab_focus()
	if together:
		_button(box, "BACK TO THE LOBBY", UiTheme.PAPER, net.return_to_lobby)
	_button(box, "CLOSE THE SITE" if together else "MAIN MENU", UiTheme.PAPER, func() -> void: title_requested.emit())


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
