class_name IconFactory
extends RefCounted
## Ícones dos balões de conversa, desenhados por código (sem arquivos).

const SIZE := 72
const COCOA := Color("#4a342e")

static var _cache: Dictionary[String, ImageTexture] = {}


## Balão branco com o ícone dentro.
static func balloon(icon: String) -> ImageTexture:
	if not _cache.has(icon):
		var image := Image.create_empty(SIZE * 2, SIZE * 2, false, Image.FORMAT_RGBA8)
		for px: int in SIZE * 2:
			for py: int in SIZE * 2:
				var color := Color(0, 0, 0, 0)
				for sample: int in 4:
					@warning_ignore("integer_division")
					var p := Vector2(px + 0.25 + 0.5 * (sample % 2), py + 0.25 + 0.5 * (sample / 2)) / SIZE - Vector2.ONE
					color += _bubble_at(icon, p) / 4.0
				if color.a > 0.001:
					image.set_pixel(px, py, Color(color.r / color.a, color.g / color.a, color.b / color.a, color.a))
		_cache[icon] = ImageTexture.create_from_image(image)
	return _cache[icon]


## Cor (com alfa pré-multiplicado) no ponto p, de -1 a 1, y para baixo.
static func _bubble_at(icon: String, p: Vector2) -> Color:
	var body := Vector2(p.x / 0.94, (p.y + 0.14) / 0.78)
	var shape: float = pow(absf(body.x), 3.0) + pow(absf(body.y), 3.0)
	var tail: bool = p.y > 0.5 and p.y < 0.96 and absf(p.x + 0.2 - (p.y - 0.5) * 0.3) < (0.96 - p.y) * 0.45
	if shape > 1.0 and not tail:
		return Color(0, 0, 0, 0)
	var edge: bool = (shape > 0.82 and not tail) or (tail and absf(p.x + 0.2 - (p.y - 0.5) * 0.3) > (0.96 - p.y) * 0.45 - 0.06)
	if edge:
		return COCOA
	var inside: Color = _icon_at(icon, (p - Vector2(0, -0.14)) / 0.58)
	return inside if inside.a > 0.0 else Color("#fffaf0")


static var _plain: Dictionary[String, ImageTexture] = {}


## Ícone de interface (sem balão), com contorno cacau.
static func icon(id: String, size: int = 24) -> ImageTexture:
	var key: String = "%s:%d" % [id, size]
	if not _plain.has(key):
		var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
		for px: int in size:
			for py: int in size:
				var color := Color(0, 0, 0, 0)
				for sample: int in 9:
					@warning_ignore("integer_division")
					var p := (Vector2(px + (sample % 3 + 0.5) / 3.0, py + (sample / 3 + 0.5) / 3.0) / size * 2.0 - Vector2.ONE) * 1.12
					var inside: Color = _icon_at(id, p)
					if inside.a <= 0.0:
						# Contorno: perto de um ponto pintado.
						for k: int in 8:
							if _icon_at(id, p + Vector2.from_angle(TAU * k / 8.0) * 0.15).a > 0.0:
								inside = COCOA
								break
					color += Color(inside.r * inside.a, inside.g * inside.a, inside.b * inside.a, inside.a) / 9.0
				if color.a > 0.001:
					image.set_pixel(px, py, Color(color.r / color.a, color.g / color.a, color.b / color.a, color.a))
		_plain[key] = ImageTexture.create_from_image(image)
	return _plain[key]


static func _box(p: Vector2, center: Vector2, half: Vector2) -> bool:
	return absf(p.x - center.x) <= half.x and absf(p.y - center.y) <= half.y


static func _heart(p: Vector2) -> bool:
	var x: float = p.x * 1.25
	var y: float = -p.y * 1.25 + 0.12
	var k: float = y - sqrt(absf(x)) * 0.72
	return x * x + k * k <= 1.0


static func _star(p: Vector2, radius: float) -> bool:
	var angle: float = fposmod(atan2(p.x, -p.y), TAU / 5.0) - TAU / 10.0
	var local := Vector2(cos(angle), absf(sin(angle))) * p.length()
	var tip := Vector2(cos(TAU / 10.0), sin(TAU / 10.0)) * radius
	var inner := Vector2(radius * 0.45, 0.0)
	return (tip - inner).cross(local - inner) <= 0.0 if local.length() > 0.001 else true


static func _ring_shape(p: Vector2, center: Vector2, radius: float, thickness: float) -> bool:
	return absf(p.distance_to(center) - radius) <= thickness


static func _icon_at(icon: String, p: Vector2) -> Color:
	var none := Color(0, 0, 0, 0)
	match icon:
		"heart":
			return Color("#e25a7a") if _heart(p) else none
		"hug":
			if _heart((p - Vector2(0.3, 0.15)) / 0.62):
				return Color("#f08aa0")
			return Color("#e07a5f") if _heart((p - Vector2(-0.35, -0.2)) / 0.62) else none
		"star":
			return Color("#f2b63c") if _star(p, 1.0) else none
		"laugh", "wink", "smile":
			if p.length() > 0.95:
				return none
			if p.y > 0.12 and p.distance_to(Vector2(0, 0.12)) < (0.55 if icon == "laugh" else 0.45):
				if icon == "laugh" or p.distance_to(Vector2(0, -0.08)) > 0.45:
					return COCOA
			for side: float in [-1.0, 1.0]:
				var eye := Vector2(side * 0.34, -0.22)
				var closed: bool = icon == "laugh" or (icon == "wink" and side > 0.0)
				if closed and absf(p.distance_to(eye + Vector2(0, 0.1)) - 0.18) < 0.07 and p.y < eye.y + 0.05:
					return COCOA
				if not closed and p.distance_to(eye) < 0.14:
					return COCOA
			return Color("#ffd45c")
		"storm":
			if absf(p.x - (0.14 - (p.y - 0.15) * 0.45) - (0.18 if p.y > 0.45 else 0.0)) < 0.13 and p.y > 0.15 and p.y < 0.98:
				return Color("#f2b63c")
			for blob: Vector3 in [Vector3(-0.45, -0.1, 0.38), Vector3(0.05, -0.35, 0.5), Vector3(0.5, -0.08, 0.36), Vector3(0.0, -0.02, 0.4)]:
				if p.distance_to(Vector2(blob.x, blob.y)) < blob.z:
					return Color("#6f7a94")
			return none
		"flower":
			if p.length() < 0.27:
				return Color("#f2b63c")
			for i: int in 5:
				var angle: float = TAU * i / 5.0 - PI * 0.5
				if p.distance_to(Vector2(cos(angle), sin(angle)) * 0.52) < 0.36:
					return Color("#e2668a")
			return none
		"ring":
			if absf(p.x) * 1.2 + absf(p.y + 0.6) < 0.34:
				return Color("#5bb8e8")
			return Color("#e0a92e") if _ring_shape(p, Vector2(0, 0.2), 0.55, 0.14) else none
		"whisper":
			for i: int in 3:
				if _ring_shape(p, Vector2(-0.75, 0.0), 0.5 + i * 0.42, 0.09) and p.x > -0.55 and absf(p.y) < 0.3 + i * 0.22:
					return Color("#7a5ba6")
			return Color("#7a5ba6") if p.distance_to(Vector2(-0.7, 0.0)) < 0.2 else none
		"house":
			if p.y < 0.0 and p.y > -0.85 and absf(p.x) < (p.y + 0.85) * 1.05:
				return Color("#c8553d")
			if _box(p, Vector2(0, 0.45), Vector2(0.62, 0.45)):
				return Color("#7a5238") if _box(p, Vector2(0, 0.6), Vector2(0.17, 0.3)) else Color("#f2cc8f")
			return none
		"cart":
			if p.y > -0.4 and p.y < 0.3 and p.x > -0.55 + p.y * 0.3 and p.x < 0.8 - p.y * 0.3:
				return Color("#81b29a")
			if _box(p, Vector2(-0.7, -0.55), Vector2(0.2, 0.09)):
				return Color("#81b29a")
			return Color("#4a342e") if p.distance_to(Vector2(-0.3, 0.65)) < 0.18 or p.distance_to(Vector2(0.45, 0.65)) < 0.18 else none
		"brick":
			if absf(p.x) > 0.85 or absf(p.y) > 0.62:
				return none
			var row: int = int(floorf((p.y + 0.62) / 0.42))
			var gap: bool = fposmod(p.y + 0.62, 0.42) < 0.08 or fposmod(p.x + (0.42 if row == 1 else 0.0), 0.85) < 0.08
			return Color("#f4f1ea") if gap else Color("#e07a5f")
		"menu":
			for y: float in [-0.5, 0.0, 0.5]:
				if _box(p, Vector2(0, y), Vector2(0.75, 0.12)):
					return COCOA
			return none
		"help":
			if p.length() > 0.95:
				return none
			if (_ring_shape(p, Vector2(0, -0.25), 0.3, 0.13) and (p.y < -0.2 or p.x > 0.0)) or _box(p, Vector2(0, 0.17), Vector2(0.11, 0.18)) \
					or p.distance_to(Vector2(0, 0.58)) < 0.14:
				return COCOA
			return Color("#8ecae6")
		"talk":
			if p.distance_to(Vector2(0, -0.1)) < 0.75 or (p.y > 0.4 and p.y < 0.9 and p.x > -0.55 and p.x < -0.1 - (p.y - 0.4) * 0.7):
				return Color("#8ecae6")
			return none
		"bag":
			if _box(p, Vector2(0, 0.25), Vector2(0.62, 0.55)):
				return Color("#e9b44c")
			return Color("#7a5238") if _ring_shape(p, Vector2(0, -0.32), 0.3, 0.09) and p.y < -0.3 else none
		"cross":
			if absf(p.x - p.y) < 0.2 and p.length() < 0.8 or absf(p.x + p.y) < 0.2 and p.length() < 0.8:
				return Color("#c8553d")
			return none
		"note":
			if p.distance_to(Vector2(-0.3, 0.5)) < 0.3 or _box(p, Vector2(-0.07, -0.05), Vector2(0.08, 0.6)) \
					or _box(p, Vector2(0.2, -0.55), Vector2(0.35, 0.14)):
				return Color("#9a84c4")
			return none
		"book":
			if _box(p, Vector2(0, 0), Vector2(0.75, 0.6)):
				return Color("#f4f1ea") if absf(p.x) < 0.62 and absf(p.y) < 0.46 and absf(p.x) > 0.06 else Color("#6f9bd1")
			return none
		"need.hunger":
			# maçã com cabinho e folha
			if absf(p.x - 0.04) < 0.06 and p.y < -0.45 and p.y > -0.85:
				return COCOA
			if Vector2((p.x - 0.28) * 1.0, (p.y + 0.68) * 1.9).length() < 0.24:
				return Color("#5aa469")
			for side: float in [-0.22, 0.22]:
				if p.distance_to(Vector2(side, 0.12)) < 0.52:
					return Color("#d9574c")
			return none
		"need.energy":
			# lua
			if p.length() < 0.8 and p.distance_to(Vector2(0.38, -0.25)) > 0.62:
				return Color("#e0a92e")
			return none
		"need.bladder":
			# vaso sanitário
			if absf(p.x + 0.4) < 0.2 and p.y > -0.8 and p.y < 0.1:
				return Color("#8a6bb0")
			if p.y > -0.05 and p.y < 0.45 and absf(p.x - 0.05) < 0.62 - p.y * 0.55:
				return Color("#8a6bb0")
			return Color("#8a6bb0") if absf(p.x) < 0.3 and p.y >= 0.45 and p.y < 0.85 else none
		"need.hygiene":
			# gota
			var drop: bool = p.distance_to(Vector2(0, 0.25)) < 0.52 \
					or (p.y < 0.1 and p.y > -0.85 and absf(p.x) < (p.y + 0.85) * 0.5)
			return Color("#4aa7d9") if drop else none
		"need.fun":
			# bola de praia
			if p.length() > 0.82:
				return none
			return Color("#e2668a") if int(floorf(fposmod(atan2(p.y, p.x), TAU) / (TAU / 6.0))) % 2 == 0 else Color("#f2b63c")
		"need.social":
			# duas cabecinhas
			for side: float in [-0.42, 0.42]:
				var at := Vector2(side, -0.2 if side < 0.0 else -0.05)
				if p.distance_to(at) < 0.3 or (p.y > at.y + 0.3 and p.distance_to(at + Vector2(0, 0.75)) < 0.45):
					return Color("#5aa469") if side < 0.0 else Color("#3f8f7b")
			return none
		_:
			for i: int in 3:
				if p.distance_to(Vector2((i - 1) * 0.6, 0.0)) < 0.21:
					return Color("#3f8f7b")
			return none
