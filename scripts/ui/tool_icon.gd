class_name ToolIcon
extends Control
## Hand-drawn equipment pictograms in the style of a safety manual.

var id: String = "hammer"
var ink := UiTheme.CHARCOAL


func _init(tool_id := "hammer") -> void:
	id = tool_id
	custom_minimum_size = Vector2(52, 46)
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
	draw_set_transform(Vector2.ZERO)
