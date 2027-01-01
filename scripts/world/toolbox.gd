class_name Toolbox
extends Node3D
## The company boxes in the yard, one for each trade. Each opens only for whoever has that trade this round,
## and holds the special equipment that goes with it, one place per tool.

const AT := Vector3(7.0, 0, 14.0)
const SPACING := 2.75
const REACH := 1.7

var roles: Array[String] = []
var _arrow: MeshInstance3D
var _lids: Array[Node3D] = []


func _ready() -> void:
	position = AT
	roles.assign(Tuning.trades())
	var k := MeshKit.new()
	var body := StaticBody3D.new()
	body.collision_layer = Layers.GROUND | Layers.PICK
	body.collision_mask = 0
	add_child(body)
	var shell := MeshInstance3D.new()
	add_child(shell)
	var mat := WorkerVisual.toy_material(0, WorkerVisual.Show.PLAIN)
	for i in roles.size():
		var d := Tuning.role(roles[i])
		var color := Color(d["color"])
		var x := box_x(i)
		var wide := SPACING - 0.3
		k.box(Vector3(wide, 0.14, 1.9), Vector3(x, 0.1, 0), color.darkened(0.3), 0, 0.04)
		for z in [-0.88, 0.88]:
			k.box(Vector3(wide, 0.7, 0.14), Vector3(x, 0.44, z), color, 0, 0.05)
		for side in [-1.0, 1.0]:
			k.box(Vector3(0.14, 0.7, 1.9), Vector3(x + side * wide * 0.5, 0.44, 0), color, 0, 0.05)
			k.box(Vector3(0.24, 0.3, 0.08), Vector3(x + side * wide * 0.33, 0.62, 0.97), Color("d5dde2"), 0, 0.03)
		k.box(Vector3(wide - 0.2, 0.06, 1.65), Vector3(x, 0.62, 0), Color("c9a06a"), MeshKit.Pattern.BOARDS, 0.02)
		k.box(Vector3(wide, 0.1, 0.15), Vector3(x, 0.8, 0.88), Color.WHITE, MeshKit.Pattern.HAZARD, 0.02)
		# The lid stands open for its owner and lies shut for everybody else.
		var lid := Node3D.new()
		lid.position = Vector3(x, 0.84, -0.92)
		add_child(lid)
		_lids.append(lid)
		var top := MeshInstance3D.new()
		var lk := MeshKit.new()
		lk.box(Vector3(wide + 0.08, 0.12, 1.92), Vector3(0, 0, 0.94), color, 0, 0.05)
		lk.box(Vector3(wide - 0.2, 0.03, 1.6), Vector3(0, -0.07, 0.94), Site.INK, 0, 0.01)
		lk.box(Vector3(0.34, 0.26, 0.12), Vector3(0, -0.04, 1.93), Color("f5b82e"), 0, 0.03)
		top.mesh = lk.commit()
		lid.add_child(top)
		for text: Array in [[d["label"], 0.62, 58, color], [d["line"], 1.02, 22, Color("fff2d6")]]:
			var inside := _text(text[0], text[2], text[3])
			inside.position = Vector3(0, -0.1, 1.94 - float(text[1]))
			inside.rotation.x = PI * 0.5
			lid.add_child(inside)
		var above := _text("%s ONLY" % d["label"], 44, Site.INK)
		above.position = Vector3(0, 0.075, 1.0)
		above.rotation.x = -PI * 0.5
		lid.add_child(above)
		sign_on(self, d["label"], Vector3(x, 0.4, 0.97), 44, Site.INK, 0.0)
		var tools := Tuning.box_tools(roles[i])
		for n in tools.size():
			var m := MeshInstance3D.new()
			m.mesh = ToolArt.held(tools[n], mat)
			m.position = Vector3(x + _place(i, n), 1.0, 0.0)
			m.rotation = Vector3(-0.45, 0.4, 0.0)
			m.scale = Vector3.ONE * 0.85
			lid.set_meta("tools", lid.get_meta("tools", []) + [m])
			add_child(m)
		Elevator._add_box(body, [Vector3(wide + 0.1, 0.95, 1.9), Vector3(x, 0.47, 0)])
	shell.mesh = k.commit()
	_arrow = MeshInstance3D.new()
	_arrow.mesh = MeshKit.new().cylinder(0.02, 0.34, Vector3.ZERO, Color("ffcf3a"), 0, 4, Basis(), 0.2).commit()
	_arrow.visible = false
	add_child(_arrow)


static func _text(text: String, font: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text.to_upper()
	l.font = UiTheme.display_font()
	l.font_size = font
	l.pixel_size = 0.0066
	l.outline_size = 0
	l.modulate = color
	return l


static func sign_on(on: Node3D, text: String, at: Vector3, font: int, color: Color, lean: float) -> void:
	var l := _text(text, font, color)
	l.position = at
	l.rotation.x = lean
	on.add_child(l)


## Middle of a box, from the middle of all of them.
func box_x(i: int) -> float:
	return (i - (roles.size() - 1) * 0.5) * SPACING


## Place of the n-th tool in a box, from the middle of that box.
func _place(i: int, n: int) -> float:
	return (n - (Tuning.box_tools(roles[i]).size() - 1) * 0.5) * 0.78


## Where to stand in the yard to take a tool out of its box.
func stand_at(tool_id: String) -> Vector3:
	for i in roles.size():
		var n := Tuning.box_tools(roles[i]).find(tool_id)
		if n >= 0:
			return AT + Vector3(box_x(i) + _place(i, n), 0.05, 1.6)
	return Vector3.INF


## Whose box a worker stands at, or "".
func box_near(p: Vector3) -> String:
	var local := p - global_position
	if absf(local.y) > 1.2 or absf(local.z) > 0.95 + REACH:
		return ""
	var i := roundi(local.x / SPACING + (roles.size() - 1) * 0.5)
	return roles[i] if i >= 0 and i < roles.size() and absf(local.x - box_x(i)) < SPACING * 0.5 else ""


## The tool in that box a worker stands at, or "". Whether they may have it is another question.
func tool_near(p: Vector3) -> String:
	var role := box_near(p)
	if role == "":
		return ""
	var i := roles.find(role)
	var tools := Tuning.box_tools(role)
	var n := roundi((p.x - global_position.x - box_x(i)) / 0.78 + (tools.size() - 1) * 0.5)
	return tools[clampi(n, 0, tools.size() - 1)]


## Opens the box of the worker being played, and points an arrow at the tool F would take.
func show_for(role: String, tool_id: String, delta: float) -> void:
	for i in _lids.size():
		var open := roles[i] == role
		_lids[i].rotation.x = lerp_angle(_lids[i].rotation.x, -1.95 if open else 0.0, 1.0 - exp(-6.0 * delta))
		for m: MeshInstance3D in _lids[i].get_meta("tools", []):
			m.visible = open
	_arrow.visible = tool_id != ""
	if _arrow.visible:
		var at := to_local(stand_at(tool_id))
		_arrow.position = Vector3(at.x, 1.8 + sin(Time.get_ticks_msec() * 0.006) * 0.07, 0.1)
