class_name UiTheme
extends RefCounted
## Tema "casinha de boneca": painéis creme, contorno cacau, botão terracota.

const CREAM := Color("#fff4e2")
const COCOA := Color("#4a342e")
const TERRACOTTA := Color("#e07a5f")
const SAGE := Color("#81b29a")
const HONEY := Color("#f2cc8f")
const WINE := Color("#c8553d")
const SAND := Color("#efe1c9")
const GOOD := Color("#6fa86a")
const WARN := Color("#e0a92e")


static func create() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16
	theme.set_stylebox("panel", "PanelContainer", box(CREAM, 12, 2, 10))
	theme.set_color("font_color", "Label", COCOA)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", COCOA)
	theme.set_color("font_disabled_color", "Button", Color(COCOA, 0.5))
	theme.set_stylebox("normal", "Button", box(SAND, 10, 2, 6))
	theme.set_stylebox("hover", "Button", box(HONEY, 10, 2, 6))
	theme.set_stylebox("pressed", "Button", box(TERRACOTTA, 10, 2, 6))
	theme.set_stylebox("hover_pressed", "Button", box(TERRACOTTA, 10, 2, 6))
	theme.set_stylebox("disabled", "Button", box(Color("#d9d2c5"), 10, 2, 6))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_stylebox("normal", "LineEdit", box(Color("#fffaf0"), 8, 1, 6))
	theme.set_stylebox("focus", "LineEdit", StyleBoxEmpty.new())
	theme.set_color("font_color", "LineEdit", COCOA)
	theme.set_color("font_placeholder_color", "LineEdit", Color(COCOA, 0.55))
	theme.set_stylebox("background", "ProgressBar", box(Color("#e4d6bd"), 6, 1, 0))
	return theme


## Tema do HUD: mesmas cores, margens e bordas finas.
static func compact() -> Theme:
	var theme: Theme = create()
	theme.default_font_size = 13
	theme.set_stylebox("panel", "PanelContainer", box(Color(CREAM, 0.92), 8, 1, 6))
	for state: Array in [["normal", SAND], ["hover", HONEY], ["pressed", TERRACOTTA],
			["hover_pressed", TERRACOTTA], ["disabled", Color("#d9d2c5")]]:
		theme.set_stylebox(str(state[0]), "Button", box(state[1] as Color, 7, 1, 5))
	return theme


static func box(color: Color, radius: int = 12, border: int = 2, margin: int = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = COCOA
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin * 0.6
	style.content_margin_bottom = margin * 0.6
	if radius >= 8 and color.a > 0.5:
		style.shadow_color = Color(COCOA, 0.18)
		style.shadow_size = 3
		style.shadow_offset = Vector2(0, 3)
	return style


static func label(text: String, size: int = 16, color: Color = COCOA) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result


static func button(text: String) -> Button:
	var result := Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_NONE
	return result
