class_name ScorePops
extends Node3D
## Price tags that jump out of whatever has just been destroyed. Things that go together within a moment
## are added up, and a long chain is counted.

signal chained(count: int, points: int)

const LIFE := 1.5
const MERGE_SECONDS := 0.35
const MERGE_DISTANCE := 4.5
const CHAIN_GAP := 1.6

var camera: Camera3D
var _tags: Array = []
var _chain: int = 0
var _chain_points: int = 0
var _chain_left: float = 0.0
## The chain has grown since the last frame. A storey is hundreds of parts, so what is written is only
## brought up to date once a frame.
var _grown: bool = false


func add(at: Vector3, value: int) -> void:
	if value <= 0:
		return
	_chain += 1
	_chain_points += value
	_chain_left = CHAIN_GAP
	_grown = true
	for t: Dictionary in _tags:
		if t["age"] < MERGE_SECONDS and (t["at"] as Vector3).distance_to(at) < MERGE_DISTANCE:
			t["value"] += value
			t["changed"] = true
			return
	if _tags.size() >= 12:
		return
	var l := Label3D.new()
	l.font = UiTheme.display_font()
	l.font_size = 72
	l.outline_size = 22
	l.outline_modulate = UiTheme.CHARCOAL
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 4
	l.outline_render_priority = 3
	add_child(l)
	var tag := {"node": l, "at": at, "age": 0.0, "value": value}
	_tags.append(tag)
	_label(tag)


func _label(t: Dictionary) -> void:
	var l: Label3D = t["node"]
	l.text = "+%d" % t["value"]
	l.modulate = UiTheme.PAPER if t["value"] < 100 else (UiTheme.YELLOW if t["value"] < 300 else UiTheme.ORANGE)


func _process(delta: float) -> void:
	if _grown and _chain >= 5:
		chained.emit(_chain, _chain_points)
	_grown = false
	_chain_left -= delta
	if _chain_left <= 0.0:
		_chain = 0
		_chain_points = 0
	var view := camera.size if is_instance_valid(camera) else 20.0
	for i in range(_tags.size() - 1, -1, -1):
		var t: Dictionary = _tags[i]
		t["age"] += delta
		var k: float = t["age"] / LIFE
		if t.get("changed", false):
			t["changed"] = false
			_label(t)
		var l: Label3D = t["node"]
		if k >= 1.0:
			l.queue_free()
			_tags.remove_at(i)
			continue
		var big := clampf(0.8 + float(t["value"]) / 500.0, 0.8, 1.7)
		var pop := 1.0 + 0.6 * sin(minf(k * 9.0, 1.0) * PI)
		l.pixel_size = view * 0.00058 * big * pop
		l.position = (t["at"] as Vector3) + Vector3(0, (1.0 - pow(1.0 - k, 3.0)) * view * 0.09, 0)
		l.modulate.a = 1.0 - smoothstep(0.65, 1.0, k)
		l.outline_modulate.a = l.modulate.a
