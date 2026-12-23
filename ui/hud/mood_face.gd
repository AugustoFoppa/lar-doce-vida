class_name MoodFace
extends Control
## Retrato simples: pele e cabelo do morador, boca conforme o humor, fundo da emoção.

var appearance := CharacterAppearance.new()
var tone: String = "neutral"
var background := Color("#d9d2c5")
var age: String = "adult"
var _settled: bool = false


func _init(size_px: float = 76.0) -> void:
	custom_minimum_size = Vector2(size_px, size_px)


func refresh(p_appearance: CharacterAppearance, p_tone: String, p_background: Color) -> void:
	if appearance == p_appearance and tone == p_tone and background == p_background:
		return
	appearance = p_appearance
	tone = p_tone
	background = p_background
	_settled = false
	queue_redraw()


func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	var c: Vector2 = size * 0.5
	draw_circle(c, r, background, true, -1.0, true)
	# Retrato de verdade (o boneco 3D); sem janela, o desenho simples.
	var picture: Texture2D = PortraitStudio.portrait(self, appearance, age, tone)
	if picture != null:
		draw_texture_rect(picture, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)
		draw_circle(c, r - 1.0, background.darkened(0.15), false, 3.0, true)
		draw_circle(c, r, UiTheme.COCOA, false, 1.5, true)
		# A textura fica pronta no quadro seguinte.
		if not _settled:
			_settled = true
			get_tree().create_timer(0.2).timeout.connect(queue_redraw)
		return
	draw_circle(c, r, UiTheme.COCOA, false, 2.0, true)
	var head: Vector2 = c + Vector2(0, r * 0.1)
	var hair: Color = appearance.hair_color
	match appearance.hair_style:
		"bald":
			pass
		"afro":
			draw_circle(head + Vector2(0, -r * 0.2), r * 0.76, hair, true, -1.0, true)
		"long", "braid", "bob", "wavy", "curly_long", "box_braids", "dreads", "long_bob", "bangs":
			var drop: float = r * (0.45 if appearance.hair_style == "bob" else 0.68)
			draw_rect(Rect2(head + Vector2(-r * 0.64, -r * 0.14), Vector2(r * 1.28, drop)), hair)
			draw_circle(head + Vector2(0, -r * 0.14), r * 0.64, hair, true, -1.0, true)
		"bun", "double_bun":
			draw_circle(head + Vector2(0, -r * 0.72), r * 0.24, hair, true, -1.0, true)
			draw_circle(head + Vector2(0, -r * 0.14), r * 0.64, hair, true, -1.0, true)
		"pigtails", "ponytail", "high_pony":
			for side: float in [-1.0, 1.0]:
				if side > 0.0 or appearance.hair_style == "pigtails":
					draw_circle(head + Vector2(side * r * 0.64, r * 0.05), r * 0.24, hair, true, -1.0, true)
			draw_circle(head + Vector2(0, -r * 0.14), r * 0.64, hair, true, -1.0, true)
		_:
			draw_circle(head + Vector2(0, -r * 0.14), r * 0.64, hair, true, -1.0, true)
	draw_circle(head + Vector2(0, r * 0.05), r * 0.54, appearance.skin_color, true, -1.0, true)
	for side: float in [-1.0, 1.0]:
		draw_circle(head + Vector2(side * r * 0.2, -r * 0.02), r * 0.125, Color("#f7f1ea"), true, -1.0, true)
		draw_circle(head + Vector2(side * r * 0.2, -r * 0.02), r * 0.075, appearance.eye_color, true, -1.0, true)
	if appearance.accessory in ["glasses", "sunglasses"]:
		for side: float in [-1.0, 1.0]:
			draw_circle(head + Vector2(side * r * 0.2, -r * 0.02), r * 0.15, UiTheme.COCOA, false, 1.5, true)
	var mouth: Vector2 = head + Vector2(0, r * 0.25)
	var ink: Color = UiTheme.COCOA if appearance.skin_color.get_luminance() > 0.4 else Color("#f2b8ac")
	match tone:
		"good":
			draw_arc(mouth - Vector2(0, r * 0.08), r * 0.18, 0.4, PI - 0.4, 12, ink, 2.5, true)
		"bad":
			draw_arc(mouth + Vector2(0, r * 0.13), r * 0.18, PI + 0.5, TAU - 0.5, 12, ink, 2.5, true)
		_:
			draw_line(mouth - Vector2(r * 0.13, 0), mouth + Vector2(r * 0.13, 0), ink, 2.5, true)
