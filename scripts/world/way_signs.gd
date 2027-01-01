class_name WaySigns
extends Node3D
## Shows the way up. Floats a sign over every ladder, lift, staircase and drainpipe that leads up from the storey
## the player stands on, and says which key to press once they are close enough to use it.
## A guide for one screen only: nothing in the game depends on it.

const LADDER := Color("ff8a5c")
const LIFT := Color("ffd23f")
const STAIRS := Color("8fe3b0")
const PIPE := Color("9fd6ff")
const FAR := 19.0

var world: GameWorld
## Off while the camera shows something other than the player.
var wanted: bool = true

## key -> Label3D
var _signs: Dictionary = {}
var _seen: Dictionary = {}
var _wait: float = 0.0


func setup(w: GameWorld) -> void:
	world = w


func _process(delta: float) -> void:
	_wait -= delta
	var bob := sin(Time.get_ticks_msec() * 0.005) * 0.1
	for l: Label3D in _signs.values():
		l.offset.y = bob / l.pixel_size
	if _wait > 0.0:
		return
	_wait = 0.1
	_seen.clear()
	var v := world.viewer
	if wanted and is_instance_valid(v) and v.controlled and v.state == Worker.State.NORMAL:
		_show_all(v)
	for key: String in _signs:
		(_signs[key] as Label3D).visible = _seen.has(key)


func _show_all(v: Worker) -> void:
	var p := v.global_position
	var b := world.building
	var height := b.blueprint.height
	if is_instance_valid(v.lift):
		_put("riding", p + Vector3(0, 2.6, 0), "[SPACE] UP    [CTRL] DOWN", LIFT, p, true)
		return
	var level := roundi((p.y - 0.3) / height)
	var ground := level * height
	var yard := level == 0 and not b.blueprint.footprint.has_point(Vector2(p.x, p.z))
	var pipe := {}
	for i in v.ladders.size():
		var l: Dictionary = v.ladders[i]
		var foot := Vector3(l["foot"].x, ground, l["foot"].z)
		if l.has("sections"):
			# Only the closest pipe, or the building would be covered in signs.
			if level == 0 and v._holds(l, 0.5) and (pipe.is_empty() or foot.distance_to(p) < (pipe["at"] as Vector3).distance_to(p)):
				pipe = {"at": foot, "near": v.can_climb(l)}
		elif l.has("team") and absf(l["foot"].y - ground) > 1.5:
			continue
		elif l.has("team") and l["team"] != v.team:
			_put("ladder%d" % i, foot + Vector3(0, 3.1, 0), "%s ONLY" % UiTheme.TEAM_NAMES[l["team"]], Color("b9ada0"), p, false)
		elif ground < float(l["top"]) - 1.0:
			var near := v.can_climb(l)
			_put("ladder%d" % i, foot + Vector3(0, 3.1, 0), "WALK INTO IT TO CLIMB" if near else ("CREW LADDER" if l.has("team") else "LADDER\nEVERY FLOOR"), LADDER, p, near)
	for i in world.routes.lines.size():
		var l: Dictionary = world.routes.lines[i]
		for end: String in ["a", "b"]:
			var at: Vector3 = l[end]
			if absf(at.y - p.y) > 2.0:
				continue
			var ours: bool = l["team"] == v.team
			var near := ours and at.distance_to(p) < 1.5
			_put("line%d%s" % [i, end], at + Vector3(0, 2.9, 0), "[SPACE] CLIP IN" if near else ("HARNESS LINE" if ours else "%s ONLY" % UiTheme.TEAM_NAMES[l["team"]]),
					PIPE if ours else Color("b9ada0"), p, near)
	if yard and not pipe.is_empty():
		_put("pipe", pipe["at"] + Vector3(0, 2.9, 0), "[SPACE] CLIMB" if pipe["near"] else "DRAINPIPE", PIPE, p, pipe["near"])
	for i in world.lifts.size():
		var l := world.lifts[i]
		if l.broken:
			continue
		var stop := l.stop_near(p.y)
		if absf(float(l.stops[stop]) - p.y) > 2.0 or not l.reachable(stop):
			continue
		var at := Vector3(l.global_position.x, float(l.stops[stop]) + 3.9, l.global_position.z)
		var title := "ELEVATOR" if l.kind == "elevator" else "GOODS HOIST"
		var here := absf(l.global_position.y - float(l.stops[stop])) < 0.2
		var near := l.in_call_range(p)
		var text := title
		if near:
			text = "%s\nSTEP IN" % title if here else ("%s\nON ITS WAY" % title if l.target_stop == stop else "[X] CALL %s" % title)
		_put("lift%d" % i, at, text, LIFT, p, near)
	if yard:
		_put("door", Vector3(-1.75, 4.6, 9.6), "STAIRS INSIDE", STAIRS, p, false)
	for m in b.graph.members:
		if m.kind == "stair" and m.level == level and m.is_intact() and not yard:
			_put("stairs", Vector3(-5.5, ground + 2.8, -6.2), "STAIRS UP", STAIRS, p, false)
			break


func _put(key: String, at: Vector3, text: String, color: Color, viewer: Vector3, near: bool) -> void:
	var gap := Vector2(at.x - viewer.x, at.z - viewer.z).length()
	if gap > FAR * 1.6:
		return
	var l: Label3D = _signs.get(key)
	if l == null:
		l = Label3D.new()
		l.font = UiTheme.display_font()
		l.outline_modulate = Color("241d24")
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.render_priority = 5
		l.outline_render_priority = 4
		l.line_spacing = -8.0
		add_child(l)
		_signs[key] = l
	_seen[key] = true
	l.global_position = at
	l.text = "%s\n▼" % text
	l.font_size = 64
	l.outline_size = 22
	l.pixel_size = 0.0105 if near else 0.0082
	l.modulate = Color(color, 1.0 if near else clampf(1.25 - gap / FAR, 0.45, 0.9))
	l.outline_modulate.a = l.modulate.a


## What is on display right now (tests).
func texts() -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in _seen:
		out.append((_signs[key] as Label3D).text)
	return out