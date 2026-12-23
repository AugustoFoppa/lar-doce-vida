class_name PaintedTextures
extends RefCounted
## Texturas "pintadas" desenhadas por código: grão de pincel e estampas de tecido.

static var _cache: Dictionary[String, ImageTexture] = {}


static func _noise(seed_value: int, frequency: float, size: int) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 3
	return noise.get_seamless_image(size, size)


## Manchas quase brancas: multiplicadas pela cor, dão textura de tinta.
static func grain() -> ImageTexture:
	if not _cache.has("grain"):
		var soft: Image = _noise(3, 0.018, 256)
		var streak: Image = _noise(9, 0.05, 256)
		var image := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
		for y: int in 256:
			for x: int in 256:
				var v: float = 0.94 + (soft.get_pixel(x, y).r - 0.5) * 0.22 + (streak.get_pixel(x, y / 5).r - 0.5) * 0.08
				v = clampf(v, 0.82, 1.0)
				image.set_pixel(x, y, Color(v, v, v))
		image.generate_mipmaps()
		_cache["grain"] = ImageTexture.create_from_image(image)
	return _cache["grain"]


## Estampa de 64 px que se repete: plaid, stripes, floral, denim, knit, dots, rug.
static func fabric(pattern: String, color: Color, second: Color) -> ImageTexture:
	var key: String = pattern + color.to_html() + second.to_html()
	if not _cache.has(key):
		var soft: Image = _noise(4, 0.06, 64)
		var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for y: int in 64:
			for x: int in 64:
				var c: Color = _weave(pattern, x, y, color, second)
				c = c.darkened(clampf((0.5 - soft.get_pixel(x, y).r) * 0.22, 0.0, 0.2))
				image.set_pixel(x, y, c)
		image.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


@warning_ignore_start("integer_division")
static func _weave(pattern: String, x: int, y: int, color: Color, second: Color) -> Color:
	var thread: float = 0.03 if (x + y) % 4 < 2 else 0.0
	match pattern:
		"plaid":
			var c: Color = color
			if x % 32 < 10:
				c = c.darkened(0.28)
			if y % 32 < 10:
				c = c.darkened(0.28)
			if x % 32 == 20 or y % 32 == 20:
				c = c.lerp(second, 0.6)
			return c.darkened(thread)
		"stripes":
			return second if y % 16 < 6 else color
		"ticking":
			return second if x % 16 < 6 else color.darkened(thread)
		"floral":
			for center: Vector2 in [Vector2(16, 16), Vector2(48, 48)]:
				var d: Vector2 = Vector2(x, y) - center
				if d.length() < 3.0:
					return Color("#f2b84b")
				if d.length() < 8.0 and cos(d.angle() * 5.0) > -0.2:
					return second
			for leaf: Vector2 in [Vector2(46, 14), Vector2(14, 46)]:
				var e: Vector2 = (Vector2(x, y) - leaf).rotated(0.7)
				if Vector2(e.x / 6.0, e.y / 3.0).length() < 1.0:
					return color.lerp(Color("#4f7a48"), 0.75)
			return color
		"denim":
			return color.lightened(0.09) if (x * 7 + y * 3) % 9 < 2 else color.darkened(0.05 if (x + y * 2) % 6 < 3 else 0.0)
		"knit":
			return color.darkened(0.11) if x % 6 < 2 else color.lightened(0.04 if (y + x % 6) % 5 < 2 else 0.0)
		"dots":
			return second if Vector2(x % 32 - 16, (y + (x / 32) * 16) % 32 - 16).length() < 4.5 else color
		"linen":
			return color.darkened(thread + (0.04 if (x * 13 + y * 29) % 11 == 0 else 0.0))
	return color
@warning_ignore_restore("integer_division")
