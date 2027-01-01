class_name UiTheme
extends RefCounted
## Fonts, colours and boxes shared by the HUD: construction signage and company paperwork.

const YELLOW := Color("f7b52c")
const ORANGE := Color("ef6a2a")
const PAPER := Color("fbf3e0")
const CHARCOAL := Color("2b2730")
const MUTED := Color("7d7468")
const GREEN := Color("3f9b56")
const ALERT := Color("d8352a")
## The two companies, and those who want neither.
const TEAM_COLORS := [Color("e8502e"), Color("2b74c9"), Color("9a4fc4")]
const TEAM_NAMES := ["RED & SONS", "BLUE CHIP", "THE RESIDENTS"]

static var _display: Font
static var _body: Font


static func display_font() -> Font:
	if _display == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "DIN Condensed", "Roboto Condensed", "Arial Narrow", "sans-serif"])
		f.font_weight = 700
		f.font_stretch = 75
		f.multichannel_signed_distance_field = false
		_display = f
	return _display


static func body_font() -> Font:
	if _body == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto", "Arial", "sans-serif"])
		f.font_weight = 500
		_body = f
	return _body


static func box(color: Color, radius := 6, border := 0, border_color := CHARCOAL, pad := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_color
	s.set_content_margin_all(pad)
	return s


static func label(text: String, size: int, color := CHARCOAL, display := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display_font() if display else body_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
