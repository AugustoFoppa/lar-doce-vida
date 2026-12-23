class_name PhotoOverlay
extends Control
## Moldura (entra na foto) ou grade de terços (só na tela).

var frame: int = 0  ## 0 sem, 1 instantânea, 2 flores
var caption: String = ""
var grid: bool = false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if grid:
		for i: int in [1, 2]:
			draw_line(Vector2(size.x * i / 3.0, 0), Vector2(size.x * i / 3.0, size.y), Color(1, 1, 1, 0.55), 1.0)
			draw_line(Vector2(0, size.y * i / 3.0), Vector2(size.x, size.y * i / 3.0), Color(1, 1, 1, 0.55), 1.0)
	match frame:
		1:
			_instant()
		2:
			_flowers()


func _instant() -> void:
	var side: float = size.y * 0.035
	var bottom: float = size.y * 0.13
	var paper := Color("#fbf6ea")
	draw_rect(Rect2(0, 0, size.x, side), paper)
	draw_rect(Rect2(0, size.y - bottom, size.x, bottom), paper)
	draw_rect(Rect2(0, 0, side, size.y), paper)
	draw_rect(Rect2(size.x - side, 0, side, size.y), paper)
	if caption.is_empty():
		return
	var font: Font = get_theme_default_font()
	var letters: int = int(bottom * 0.45)
	draw_string(font, Vector2(0, size.y - bottom * 0.5 + letters * 0.35), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x,
			letters, UiTheme.COCOA)


func _flowers() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var colors: Array[Color] = [Color("#e8a0a8"), Color("#f2cc5c"), Color("#f4a6b8"), Color("#8ecae6"), Color("#fbf6ea")]
	var unit: float = size.y * 0.018
	var count: int = 130
	for i: int in count:
		var along: float = random.randf()
		var depth: float = random.randf() * random.randf() * unit * 3.0
		var at: Vector2 = [Vector2(along * size.x, depth), Vector2(along * size.x, size.y - depth),
				Vector2(depth, along * size.y), Vector2(size.x - depth, along * size.y)][i % 4]
		var radius: float = unit * random.randf_range(0.45, 0.9)
		draw_circle(at + Vector2(radius, radius) * 0.8, radius * 0.75, Color("#6b8f55"))
		var color: Color = colors[random.randi_range(0, colors.size() - 1)]
		for petal: int in 5:
			draw_circle(at + Vector2.from_angle(petal * TAU / 5.0) * radius * 0.62, radius * 0.52, color)
		draw_circle(at, radius * 0.36, Color("#d99a32"))
