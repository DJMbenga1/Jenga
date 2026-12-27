class_name QuotaMeter
extends Control
## The demolition quota as a clipboard form with a hazard-striped bar and a rubber stamp.

var quota: int = 100
var shown: float = 0.0
var target: float = 0.0
var stamp: float = 0.0
var stamped: bool = false
var note: String = ""
var note_age: float = 9.0
var _bump: float = 0.0


func _init() -> void:
	custom_minimum_size = Vector2(430, 112)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reset(new_quota: int) -> void:
	quota = new_quota
	shown = 0.0
	target = 0.0
	stamped = false
	stamp = 0.0
	note_age = 9.0


func set_progress(value: int, label: String, points: int) -> void:
	target = value
	if points > 0:
		note = "%s  +%d" % [label, points]
		note_age = 0.0
		_bump = 1.0


func approve() -> void:
	stamped = true
	stamp = 0.0


func _process(delta: float) -> void:
	shown = lerpf(shown, target, 1.0 - exp(-7.0 * delta))
	note_age += delta
	_bump = maxf(0.0, _bump - delta * 5.0)
	if stamped:
		stamp = minf(1.0, stamp + delta * 5.5)
	queue_redraw()


func _draw() -> void:
	var f := UiTheme.display_font()
	var w := size.x
	draw_rect(Rect2(5, 14, w, 98), Color(0, 0, 0, 0.22))
	draw_rect(Rect2(0, 9, w, 98), UiTheme.PAPER)
	draw_rect(Rect2(0, 9, w, 98), UiTheme.CHARCOAL, false, 3.0)
	draw_rect(Rect2(w * 0.5 - 46, 0, 92, 17), UiTheme.CHARCOAL)
	draw_rect(Rect2(w * 0.5 - 30, 4, 60, 5), UiTheme.MUTED)
	draw_string(f, Vector2(18, 42), "DEMOLITION QUOTA", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiTheme.CHARCOAL)
	var count := "%d / %d" % [roundi(shown), quota]
	var s := 27 + int(_bump * 5.0)
	var cw := f.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	draw_string(f, Vector2(w - 18 - cw, 44), count, HORIZONTAL_ALIGNMENT_LEFT, -1, s,
			UiTheme.GREEN if target >= quota else UiTheme.CHARCOAL)
	var bar := Rect2(18, 54, w - 36, 20)
	draw_rect(bar, Color("dccfb5"))
	var fill := clampf(shown / maxf(1.0, quota), 0.0, 1.0) * bar.size.x
	if fill > 1.0:
		var color := UiTheme.GREEN if target >= quota else UiTheme.YELLOW
		draw_rect(Rect2(bar.position, Vector2(fill, bar.size.y)), color)
		var x := -20.0
		while x < fill:
			var pts := PackedVector2Array()
			for p: Vector2 in [Vector2(x, 20), Vector2(x + 10, 20), Vector2(x + 26, 0), Vector2(x + 16, 0)]:
				pts.append(bar.position + Vector2(clampf(p.x, 0.0, fill), p.y))
			if pts[1].x > pts[0].x + 0.5 and pts[2].x > pts[3].x + 0.5:
				draw_colored_polygon(pts, Color(UiTheme.CHARCOAL, 0.75 if target < quota else 0.2))
			x += 28.0
	draw_rect(bar, UiTheme.CHARCOAL, false, 2.0)
	if note_age < 2.6:
		draw_string(f, Vector2(18, 96), note, HORIZONTAL_ALIGNMENT_LEFT, w - 150, 17,
				Color(UiTheme.ORANGE, clampf(2.6 - note_age, 0.0, 1.0)))
	if stamped:
		var k := lerpf(2.4, 1.0, 1.0 - pow(1.0 - stamp, 3.0))
		draw_set_transform(Vector2(w - 92, 74), -0.16, Vector2(k, k))
		var tint := Color(UiTheme.GREEN, stamp)
		draw_rect(Rect2(-70, -19, 140, 38), Color(UiTheme.PAPER, stamp * 0.85))
		draw_rect(Rect2(-70, -19, 140, 38), tint, false, 4.0)
		draw_string(f, Vector2(-70, 10), "FULFILLED", HORIZONTAL_ALIGNMENT_CENTER, 140, 27, tint)
		draw_set_transform(Vector2.ZERO)
