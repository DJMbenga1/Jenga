class_name ToolIcon
extends Control
## Hand-drawn equipment pictograms in the style of a safety manual.

var id: String = "drill"
var ink := UiTheme.CHARCOAL


func _init(tool_id := "drill") -> void:
	id = tool_id
	custom_minimum_size = Vector2(46, 46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	# A light plate, so that yellow machines stay visible on the yellow card of the chosen tool.
	draw_style_box(UiTheme.box(Color("fff2d6"), 9, 0, ink, 0), Rect2(c - Vector2(25, 25), Vector2(50, 50)))
	match id:
		"bomb":
			for i in 3:
				draw_rect(Rect2(c.x - 20 + i * 14, c.y - 13, 12, 30), UiTheme.ALERT)
			draw_rect(Rect2(c.x - 22, c.y - 5, 44, 5), ink)
			draw_rect(Rect2(c.x - 22, c.y + 8, 44, 5), ink)
			draw_circle(Vector2(c.x, c.y - 17), 5, UiTheme.YELLOW)
		"ball":
			draw_circle(c, 20, Color("6b3fa0"))
			draw_circle(c + Vector2(-5, -7), 3, ink)
			draw_circle(c + Vector2(4, -9), 3, ink)
			draw_circle(c + Vector2(1, -1), 3, ink)
			draw_arc(c, 15, 0.3, 1.5, 12, Color(1, 1, 1, 0.35), 3)
		"jack":
			draw_rect(Rect2(c.x - 16, c.y + 14, 32, 6), ink)
			draw_rect(Rect2(c.x - 9, c.y - 4, 18, 18), UiTheme.ALERT)
			draw_rect(Rect2(c.x - 5, c.y - 16, 10, 12), Color("aab4bb"))
			draw_rect(Rect2(c.x - 14, c.y - 21, 28, 5), ink)
		"brace":
			draw_rect(Rect2(c.x - 4, c.y - 17, 8, 34), Color("b9803f"))
			draw_rect(Rect2(c.x - 15, c.y - 21, 30, 5), ink)
			draw_rect(Rect2(c.x - 15, c.y + 16, 30, 5), ink)
		"drill":
			draw_set_transform(c, 0.45)
			draw_rect(Rect2(-16, -20, 32, 6), ink)
			draw_rect(Rect2(-7, -14, 14, 20), UiTheme.YELLOW)
			draw_rect(Rect2(-4, 6, 8, 7), ink)
			draw_colored_polygon([Vector2(-3, 13), Vector2(3, 13), Vector2(0, 24)], Color("8d9aa6"))
		"barrel":
			draw_rect(Rect2(c.x - 14, c.y - 19, 28, 38), UiTheme.ALERT)
			for y in [-19, -4, 14]:
				draw_rect(Rect2(c.x - 16, c.y + y, 32, 5), ink)
			draw_colored_polygon([c + Vector2(-6, 11), c + Vector2(6, 11), c + Vector2(0, 2)], UiTheme.YELLOW)
		"rocket":
			draw_set_transform(c, 0.78)
			draw_rect(Rect2(-6, -10, 12, 26), Color("fbf1dc"))
			draw_rect(Rect2(-6, -10, 12, 26), ink, false, 2.0)
			draw_colored_polygon([Vector2(-7, -10), Vector2(7, -10), Vector2(0, -23)], UiTheme.ALERT)
			draw_colored_polygon([Vector2(-6, 8), Vector2(-13, 19), Vector2(-6, 16)], UiTheme.ALERT)
			draw_colored_polygon([Vector2(6, 8), Vector2(13, 19), Vector2(6, 16)], UiTheme.ALERT)
			draw_colored_polygon([Vector2(-4, 16), Vector2(4, 16), Vector2(0, 25)], UiTheme.YELLOW)
		"tower":
			for x in [-14, 9]:
				draw_rect(Rect2(c.x + x, c.y - 20, 5, 40), UiTheme.ALERT)
			for y in [-20.0, -7.0, 6.0]:
				draw_line(c + Vector2(-11, y), c + Vector2(11, y + 13), ink, 2.5)
				draw_line(c + Vector2(11, y), c + Vector2(-11, y + 13), ink, 2.5)
			draw_rect(Rect2(c.x - 17, c.y - 22, 34, 4), ink)
			draw_rect(Rect2(c.x - 17, c.y + 18, 34, 4), ink)
		"saw":
			draw_circle(c + Vector2(9, 3), 14, Color("aab4bb"))
			for i in 10:
				var a := i * TAU / 10.0
				draw_circle(c + Vector2(9, 3) + Vector2(cos(a), sin(a)) * 14.5, 2.6, ink)
			draw_circle(c + Vector2(9, 3), 4, UiTheme.ALERT)
			draw_rect(Rect2(c.x - 21, c.y - 12, 19, 21), UiTheme.ALERT)
			draw_rect(Rect2(c.x - 18, c.y - 19, 14, 5), ink)
		"big":
			draw_circle(c + Vector2(0, 4), 18, ink)
			draw_rect(Rect2(c.x - 5, c.y - 19, 10, 7), Color("8d9aa6"))
			draw_line(c + Vector2(0, -18), c + Vector2(9, -23), Color("b9803f"), 3)
			draw_circle(c + Vector2(11, -22), 4, UiTheme.YELLOW)
			draw_arc(c + Vector2(0, 4), 12, 3.3, 4.6, 10, Color(1, 1, 1, 0.45), 3)
		"winch":
			draw_circle(c + Vector2(-9, 4), 12, ink)
			draw_circle(c + Vector2(-9, 4), 6, UiTheme.YELLOW)
			draw_line(c + Vector2(-9, -8), c + Vector2(13, -8), ink, 3)
			draw_arc(c + Vector2(13, 1), 7, -1.4, 2.4, 14, UiTheme.ALERT, 5)
		"thumper":
			draw_rect(Rect2(c.x - 10, c.y - 19, 20, 17), UiTheme.YELLOW)
			for y in [0, 5]:
				draw_rect(Rect2(c.x - 6, c.y + y - 1, 12, 3), ink)
			draw_rect(Rect2(c.x - 15, c.y + 9, 30, 6), ink)
			draw_line(c + Vector2(-20, 20), c + Vector2(-8, 18), UiTheme.ALERT, 3)
			draw_line(c + Vector2(20, 20), c + Vector2(8, 18), UiTheme.ALERT, 3)
		"gas":
			draw_set_transform(c, 0.6)
			draw_rect(Rect2(-9, -10, 18, 27), Color("4fa6d8"))
			draw_circle(Vector2(0, -10), 9, Color("4fa6d8"))
			draw_rect(Rect2(-9, -1, 18, 6), Color("fff2d6"))
			draw_rect(Rect2(-5, -24, 10, 5), UiTheme.ALERT)
			for x in [-5, 0, 5]:
				draw_line(Vector2(x, 19), Vector2(x * 1.6, 26), ink, 2)
		"cushion":
			draw_style_box(UiTheme.box(Color("2b9ac9"), 9, 2, ink, 0), Rect2(c.x - 21, c.y - 3, 42, 20))
			draw_rect(Rect2(c.x - 8, c.y + 5, 16, 4), Color("fff2d6"))
			draw_rect(Rect2(c.x - 2, c.y - 1, 4, 16), Color("fff2d6"))
			draw_polyline(PackedVector2Array([c + Vector2(-9, -20), c + Vector2(0, -8), c + Vector2(9, -20)]), UiTheme.ALERT, 4)
		"mender":
			var mint := Color("4fcf9c")
			draw_rect(Rect2(c.x - 20, c.y - 6, 22, 14), ink)
			draw_colored_polygon([c + Vector2(2, -8), c + Vector2(9, -13), c + Vector2(9, 15), c + Vector2(2, 10)], mint)
			draw_rect(Rect2(c.x - 14, c.y + 8, 6, 11), ink)
			draw_rect(Rect2(c.x + 13, c.y - 3, 10, 5), mint)
			draw_rect(Rect2(c.x + 15.5, c.y - 5.5, 5, 10), mint)
			draw_rect(Rect2(c.x - 14, c.y - 21, 12, 5), UiTheme.ALERT)
			draw_rect(Rect2(c.x - 10.5, c.y - 24.5, 5, 12), UiTheme.ALERT)
		"foam":
			var foam := Color("ffcf6a")
			draw_rect(Rect2(c.x - 17, c.y - 21, 34, 4), ink)
			draw_rect(Rect2(c.x - 17, c.y + 17, 34, 4), ink)
			for i in 4:
				draw_circle(c + Vector2(3.0 if i % 2 else -3.0, -12 + i * 8), 9.5, ink)
			for i in 4:
				draw_circle(c + Vector2(3.0 if i % 2 else -3.0, -12 + i * 8), 7.5, foam)
		"turbo":
			for x in [-12, 3]:
				draw_circle(c + Vector2(x + 5, -9), 5, Color("3f7fe0"))
				draw_rect(Rect2(c.x + x, c.y - 9, 10, 20), Color("3f7fe0"))
				draw_rect(Rect2(c.x + x, c.y - 2, 10, 4), Color("fff2d6"))
				draw_rect(Rect2(c.x + x + 2, c.y - 19, 6, 5), UiTheme.ALERT)
				draw_colored_polygon([c + Vector2(x + 1, 12), c + Vector2(x + 9, 12), c + Vector2(x + 5, 23)], UiTheme.ORANGE)
		"spill":
			draw_rect(Rect2(c.x - 16, c.y - 14, 20, 24), UiTheme.ALERT)
			draw_line(c + Vector2(-14, -12), c + Vector2(2, 8), ink, 2)
			draw_line(c + Vector2(2, -12), c + Vector2(-14, 8), ink, 2)
			draw_rect(Rect2(c.x - 13, c.y - 20, 13, 4), ink)
			draw_line(c + Vector2(4, -12), c + Vector2(13, -16), ink, 5)
			draw_circle(c + Vector2(15, -5), 3.5, Color("5b3c86"))
			draw_style_box(UiTheme.box(Color("5b3c86"), 5, 0, ink, 0), Rect2(c.x - 6, c.y + 13, 29, 8))
		"rebuild":
			draw_rect(Rect2(c.x - 15, c.y - 14, 30, 34), Color("e9dcc4"))
			draw_rect(Rect2(c.x - 15, c.y - 14, 30, 34), ink, false, 2.0)
			draw_rect(Rect2(c.x - 11, c.y - 20, 22, 7), ink)
			draw_rect(Rect2(c.x - 8, c.y - 4, 16, 18), UiTheme.ALERT)
			for y in [1, 7]:
				draw_rect(Rect2(c.x - 8, c.y + y, 16, 1.5), Color("fbf1dc"))
		"javelin":
			draw_set_transform(c, -0.75)
			draw_rect(Rect2(-13, -5, 26, 10), Color("6f8f4e"))
			draw_rect(Rect2(4, -5, 4, 10), UiTheme.YELLOW)
			draw_colored_polygon([Vector2(13, -5), Vector2(13, 5), Vector2(22, 0)], ink)
			for side in [-1.0, 1.0]:
				draw_colored_polygon([Vector2(-13, side * 5), Vector2(-20, side * 13), Vector2(-6, side * 5)], UiTheme.ALERT)
			draw_set_transform(Vector2.ZERO)
			draw_arc(c + Vector2(13, -13), 8, 0, TAU, 18, UiTheme.ALERT, 2.5)
		"bouncer":
			draw_circle(c + Vector2(3, -3), 16, Color("ff5fa2"))
			draw_arc(c + Vector2(3, -3), 10, 2.4, 5.0, 14, Color("fff2d6"), 5)
			draw_arc(c + Vector2(3, -3), 10, -0.6, 1.6, 14, Color("4fc3e0"), 5)
			draw_polyline(PackedVector2Array([c + Vector2(-22, 4), c + Vector2(-16, 20), c + Vector2(-7, 11), c + Vector2(0, 21), c + Vector2(8, 16)]), ink, 2.5)
		"ladder":
			for x in [-10, 6]:
				draw_rect(Rect2(c.x + x, c.y - 21, 4, 42), UiTheme.ALERT)
			for i in 5:
				draw_rect(Rect2(c.x - 7, c.y - 16 + i * 8, 14, 3), ink)
		"harness":
			draw_line(c + Vector2(-20, 13), c + Vector2(20, -15), ink, 3)
			for at in [Vector2(-20, 13), Vector2(20, -15)]:
				draw_circle(c + at, 4, UiTheme.YELLOW)
			draw_line(c + Vector2(0, -1), c + Vector2(0, 7), ink, 2)
			draw_circle(c + Vector2(0, 9), 4.5, Color("2b74c9"))
			draw_rect(Rect2(c.x - 4, c.y + 12, 8, 9), Color("2b74c9"))
		"girder":
			draw_rect(Rect2(c.x + 7, c.y - 21, 13, 42), Color("b9ada0"))
			draw_line(c + Vector2(-17, 18), c + Vector2(7, -14), ink, 10)
			draw_line(c + Vector2(-17, 18), c + Vector2(7, -14), UiTheme.ALERT, 6)
			draw_rect(Rect2(c.x - 23, c.y + 16, 14, 5), UiTheme.YELLOW)
		"strap":
			draw_rect(Rect2(c.x - 9, c.y - 21, 18, 42), Color("b9ada0"))
			for y in [-13, 0, 13]:
				draw_rect(Rect2(c.x - 13, c.y + y - 3, 26, 6), UiTheme.YELLOW)
				draw_rect(Rect2(c.x - 13, c.y + y - 3, 26, 6), ink, false, 1.5)
	draw_set_transform(Vector2.ZERO)
