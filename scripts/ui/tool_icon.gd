class_name ToolIcon
extends Control
## Hand-drawn equipment pictograms in the style of a safety manual.

var id: String = "hammer"
var ink := UiTheme.CHARCOAL


func _init(tool_id := "hammer") -> void:
	id = tool_id
	custom_minimum_size = Vector2(46, 46)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	match id:
		"hammer":
			draw_set_transform(c, -0.7)
			draw_rect(Rect2(-3.5, -12, 7, 34), Color("b9803f"))
			draw_rect(Rect2(-17, -21, 34, 14), ink)
			draw_rect(Rect2(9, -21, 5, 14), UiTheme.YELLOW)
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
		"strap":
			draw_rect(Rect2(c.x - 9, c.y - 21, 18, 42), Color("b9ada0"))
			for y in [-13, 0, 13]:
				draw_rect(Rect2(c.x - 13, c.y + y - 3, 26, 6), UiTheme.YELLOW)
				draw_rect(Rect2(c.x - 13, c.y + y - 3, 26, 6), ink, false, 1.5)
	draw_set_transform(Vector2.ZERO)
