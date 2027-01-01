class_name ToolRack
extends Node3D
## The long box next to the three locked ones: company tools for anybody, whatever their trade. One place per tool.

const AT := Vector3(16.6, 0, 14.0)
const SPACING := 0.86
const REACH := 1.7

var tools: Array = Tuning.shared_tools()
var _arrow: MeshInstance3D


func _ready() -> void:
	position = AT
	var k := MeshKit.new()
	var teal := Color("2f8f9d")
	var wide := SPACING * tools.size() + 0.4
	k.box(Vector3(wide, 0.14, 1.5), Vector3(0, 0.1, 0), teal.darkened(0.25), 0, 0.04)
	k.box(Vector3(wide, 0.6, 0.12), Vector3(0, 0.42, 0.7), teal, 0, 0.05)
	k.box(Vector3(wide, 0.1, 0.13), Vector3(0, 0.74, 0.7), Color.WHITE, MeshKit.Pattern.HAZARD, 0.02)
	k.box(Vector3(wide - 0.1, 0.06, 1.3), Vector3(0, 0.55, 0), Color("c9a06a"), MeshKit.Pattern.BOARDS, 0.02)
	k.box(Vector3(wide, 1.95, 0.12), Vector3(0, 1.0, -0.72), teal, 0, 0.05)
	for x in [-1.0, 1.0]:
		k.box(Vector3(0.12, 1.0, 1.5), Vector3(x * wide * 0.5, 0.5, 0), teal, 0, 0.05)
	k.box(Vector3(wide * 0.62, 0.62, 0.1), Vector3(0, 2.3, -0.72), Site.INK, 0, 0.05)
	var mat := WorkerVisual.toy_material(0, WorkerVisual.Show.PLAIN)
	for i in tools.size():
		var x := _place(i)
		k.box(Vector3(0.05, 0.3, 1.2), Vector3(x + SPACING * 0.5, 0.68, 0), teal.darkened(0.15), 0, 0.01)
		var m := MeshInstance3D.new()
		m.mesh = ToolArt.held(tools[i], mat)
		m.position = Vector3(x + 0.05, 1.02, -0.12)
		m.rotation = Vector3(-0.45, 0.35, 0.0)
		m.scale = Vector3.ONE * 0.85
		add_child(m)
		Toolbox.sign_on(self, _short(Tuning.equipment(tools[i])["label"]), Vector3(x, 0.4, 0.78), 19, Color("fff2d6"), 0.0)
	Toolbox.sign_on(self, "COMPANY TOOLS", Vector3(0, 2.38, -0.65), 52, Color("fff2d6"), 0.0)
	Toolbox.sign_on(self, "For everybody. Two each, please.", Vector3(0, 2.1, -0.65), 24, Color("ffcf3a"), 0.0)
	var shell := MeshInstance3D.new()
	shell.mesh = k.commit()
	add_child(shell)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.GROUND | Layers.PICK
	body.collision_mask = 0
	add_child(body)
	Elevator._add_box(body, [Vector3(wide + 0.1, 0.9, 1.5), Vector3(0, 0.45, 0)])
	Elevator._add_box(body, [Vector3(wide, 2.6, 0.14), Vector3(0, 1.3, -0.72)])
	_arrow = MeshInstance3D.new()
	_arrow.mesh = MeshKit.new().cylinder(0.02, 0.34, Vector3.ZERO, Color("ffcf3a"), 0, 4, Basis(), 0.2).commit()
	_arrow.visible = false
	add_child(_arrow)


## The last two words, one below the other, so that they fit.
static func _short(label: String) -> String:
	var words := label.split(" ")
	return "\n".join(words.slice(maxi(0, words.size() - 2)))


func _place(i: int) -> float:
	return (i - (tools.size() - 1) * 0.5) * SPACING


## The tool a worker stands at, or "".
func tool_near(p: Vector3) -> String:
	var local := p - global_position
	if absf(local.y) > 1.2 or local.z < -0.3 or local.z > 0.75 + REACH:
		return ""
	var i := roundi(local.x / SPACING + (tools.size() - 1) * 0.5)
	return tools[i] if i >= 0 and i < tools.size() else ""


## An arrow over the tool that F would take.
func point_at(id: String) -> void:
	_arrow.visible = id != ""
	if _arrow.visible:
		_arrow.position = Vector3(_place(tools.find(id)), 1.75 + sin(Time.get_ticks_msec() * 0.006) * 0.07, 0.1)
