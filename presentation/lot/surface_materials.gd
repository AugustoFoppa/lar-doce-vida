class_name SurfaceMaterials
extends RefCounted
## Materiais de piso e parede "pintados" por código. 1 textura = 2 m, aplicada
## pela posição no mundo (tábuas e estampas continuam de um trecho para outro).

const SIZE := 384  ## px (192 por metro)

static var _cache: Dictionary[String, StandardMaterial3D] = {}


static func of(def: BuildDef, _repeat: Vector2 = Vector2.ONE) -> StandardMaterial3D:
	if not _cache.has(def.id):
		var material := StandardMaterial3D.new()
		material.roughness = 0.82 if def.pattern in ["planks", "herringbone"] else 0.95
		material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		material.albedo_texture = texture(def)
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE * 0.5
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache[def.id] = material
	return _cache[def.id]


static func texture(def: BuildDef) -> ImageTexture:
	var painter := Painter.new()
	painter.def = def
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			image.set_pixel(x, y, painter.pixel(x, y))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Desenha uma estampa, com os ruídos preparados uma vez.
class Painter:
	var def: BuildDef
	var blotch: Image  ## manchas largas de tinta
	var grain: Image  ## veio/pincelada (esticado ao longo de x)

	func _init() -> void:
		var soft := FastNoiseLite.new()
		soft.seed = 21
		soft.frequency = 0.012
		soft.fractal_octaves = 3
		blotch = soft.get_seamless_image(SIZE, SIZE)
		var fine := FastNoiseLite.new()
		fine.seed = 8
		fine.frequency = 0.09
		fine.fractal_octaves = 2
		grain = fine.get_seamless_image(SIZE, SIZE)

	func pixel(x: int, y: int) -> Color:
		var color: Color = _pattern(x, y)
		var wash: float = blotch.get_pixel(x, y).r - 0.5
		var amount: float = 0.2 if def.pattern in ["plain", "speckle"] else 0.12
		return color.darkened(-wash * amount) if wash < 0.0 else color.lightened(wash * amount * 0.6)

	## Veio da madeira: ruído esticado 1:8 ao longo da tábua.
	func _wood(along: int, across: int, board: int) -> float:
		var h: int = hash(board)
		var v: float = grain.get_pixel(posmod(along / 8 + h % 97, SIZE), posmod(across + h % 331, SIZE)).r - 0.5
		var lines: float = -0.07 if absf(v) < 0.025 else 0.0
		return float(h % 1000) / 1000.0 * 0.18 - 0.09 + v * 0.2 + lines

	func _tone(color: Color, amount: float) -> Color:
		return color.lightened(amount) if amount > 0.0 else color.darkened(-amount)

	@warning_ignore_start("integer_division")
	func _pattern(x: int, y: int) -> Color:
		var base: Color = def.color
		var second: Color = def.color2
		match def.pattern:
			"planks":
				var row: int = y / 32
				var shift: int = hash(row * 17) % SIZE
				var board: int = posmod(x + shift, SIZE) / 192 + row * 7
				if y % 32 < 2 or posmod(x + shift, 192) < 2:
					return second.darkened(0.12)
				return _tone(base, _wood(x, y, board))
			"herringbone":
				const W := 16
				const N := 4
				var i: int = x / W
				var j: int = y / W
				var k: int = posmod(i - j, 2 * N)
				if k < N:
					# Tábua deitada.
					var id: int = posmod(j, SIZE / W) * 31 + posmod(floori(float(i - j - k) / (2 * N)), 3)
					if y % W < 2 or (k == 0 and x % W < 2):
						return second.darkened(0.1)
					return _tone(base, _wood(x, y, id))
				var id_v: int = posmod(i, SIZE / W) * 53 + posmod(floori(float(i - j - k) / (2 * N)), 3) + 7
				if x % W < 2 or (k == 2 * N - 1 and y % W < 2):
					return second.darkened(0.1)
				return _tone(base, _wood(y, x, id_v))
			"brick":
				var row: int = y / 16
				var u: int = posmod(x + (row % 2) * 24, SIZE)
				if y % 16 < 3 or u % 48 < 3:
					return second
				var roll: int = hash(Vector2i(u / 48, row))
				return _tone(base, float(roll % 100) / 100.0 * 0.24 - 0.12)
			"stripes":
				var u: int = x % 48
				if u < 14:
					return second
				return second.lerp(base, 0.4) if u == 20 or u == 42 else base
			"diamonds":
				var u := Vector2(x % 48 - 24, y % 64 - 32)
				var d: float = absf(u.x) / 16.0 + absf(u.y) / 24.0
				if d < 0.22 or absf(d - 0.85) < 0.08:
					return second
				var corner: float = (Vector2(24, 32) - u.abs()).length()
				return second if corner < 3.5 else base
			"dots":
				var row: int = y / 32
				var u := Vector2((x + (row % 2) * 24) % 48 - 24, y % 32 - 16)
				return second if u.length() < 4.5 else base
			"flowers":
				var row: int = y / 64
				var p := Vector2((x + (row % 2) * 32) % 64 - 32, y % 64 - 32)
				if p.length() < 3.5:
					return Color("#e8b554")
				if p.length() < 11.0 and cos(p.angle() * 5.0 + row) > -0.25:
					return second
				var leaf: Vector2 = (p - Vector2(15, 12)).rotated(0.6)
				if Vector2(leaf.x / 9.0, leaf.y / 4.0).length() < 1.0:
					return base.lerp(Color("#4f7044"), 0.7)
				leaf = (p + Vector2(14, 13)).rotated(0.6)
				return base.lerp(Color("#4f7044"), 0.55) if Vector2(leaf.x / 7.0, leaf.y / 3.0).length() < 1.0 else base
			"tiles":
				if x % 64 < 3 or y % 64 < 3:
					return second
				return _tone(base, float(hash(Vector2i(x / 64, y / 64)) % 100) / 100.0 * 0.12 - 0.06)
			"checker":
				var odd: bool = (x / 64 + y / 64) % 2 == 1
				if x % 64 < 2 or y % 64 < 2:
					return base.darkened(0.3)
				return _tone(second if odd else base, float(hash(Vector2i(x / 64, y / 64)) % 100) / 100.0 * 0.1 - 0.05)
			"cobble", "caquinho":
				return _cells(x, y, 32 if def.pattern == "cobble" else 16)
			"parquet":
				# Quadrados de 4 tacos, alternando o sentido.
				var q: Vector2i = Vector2i(x / 48, y / 48)
				var flat: bool = (q.x + q.y) % 2 == 0
				var lane: int = (y if flat else x) % 48 / 12
				if x % 48 < 2 or y % 48 < 2 or (y if flat else x) % 12 < 1:
					return second.darkened(0.08)
				var id: int = q.x * 71 + q.y * 13 + lane
				return _tone(base, _wood(x, y, id) if flat else _wood(y, x, id))
			"porcelain":
				if x % 96 < 2 or y % 96 < 2:
					return second
				var vein: float = grain.get_pixel(posmod(x / 3 + y / 5, SIZE), posmod(y / 2, SIZE)).r - 0.5
				return _tone(base, -0.07 if absf(vein) < 0.02 else vein * 0.05)
			"concrete":
				return _tone(base, (blotch.get_pixel(posmod(y * 2, SIZE), posmod(x * 2, SIZE)).r - 0.5) * 0.28
						+ (grain.get_pixel(x, y).r - 0.5) * 0.05)
			"deck":
				if x % 24 < 3:
					return second.darkened(0.2)
				var board: int = x / 24
				if posmod(y + hash(board * 5) % SIZE, 256) < 3 or (x % 24 == 12 and posmod(y + hash(board * 5) % SIZE, 256) < 14):
					return second
				return _tone(base, _wood(y, x, board))
			"gravel":
				return _cells(x, y, 12)
			"water":
				var wave: float = sin((x + sin(y * TAU / 96.0) * 14.0) * TAU / 128.0) + sin((y + x / 2) * TAU / 96.0)
				if x % 48 < 1 or y % 48 < 1:
					return base.lerp(second, 0.45)
				return base.lerp(second, clampf(wave * 0.3 - 0.1, 0.0, 0.65))
			"panel":
				if x % 32 < 3:
					return second
				if x % 32 == 3:
					return base.lightened(0.12)
				return _tone(base, _wood(y, x, x / 32) * 0.7)
			"mosaic":
				if x % 16 < 2 or y % 16 < 2:
					return second
				var roll: int = hash(Vector2i(x / 16, y / 16))
				return _tone(base, float(roll % 100) / 100.0 * 0.26 - 0.13)
			"pinstripes":
				var u: int = x % 24
				return second if u < 2 else (base.lerp(second, 0.35) if u == 6 else base)
			"leaves":
				var row: int = y / 48
				var p := Vector2((x + (row % 2) * 24) % 48 - 24, y % 48 - 24)
				for offset: Array in [[Vector2(-7, -6), 0.8], [Vector2(8, 3), -0.7], [Vector2(-3, 11), 0.2]]:
					var leaf: Vector2 = (p - (offset[0] as Vector2)).rotated(offset[1] as float)
					if Vector2(leaf.x / 10.0, leaf.y / 4.0).length() < 1.0:
						return second if absf(leaf.y) > 0.6 else second.lightened(0.18)
				return base
			"hydraulic":
				var q := Vector2(x % 96, y % 96) / 1.5
				var corner: float = Vector2(minf(q.x, 64.0 - q.x), minf(q.y, 64.0 - q.y)).length()
				if x % 96 < 2 or y % 96 < 2:
					return base.darkened(0.25)
				if absf(q.x - 32.0) + absf(q.y - 32.0) < 9.0:
					return Color("#C4604A")
				return second if corner < 24.0 and corner > 14.0 or corner < 6.0 else base
			"speckle":
				return base.lerp(second, 0.6) if hash(Vector2i(x / 3, y / 3)) % 7 < 2 else base
		return base
	@warning_ignore_restore("integer_division")

	## Cacos ou pedras: células irregulares com rejunte.
	func _cells(x: int, y: int, cell_size: int) -> Color:
		var p := Vector2(x, y)
		var best: float = INF
		var next: float = INF
		var pick: int = 0
		@warning_ignore("integer_division")
		var home := Vector2i(x / cell_size, y / cell_size)
		@warning_ignore("integer_division")
		var around: int = SIZE / cell_size
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var cell: Vector2i = home + Vector2i(dx, dy)
				var h: int = hash(Vector2i(posmod(cell.x, around), posmod(cell.y, around)))
				@warning_ignore("integer_division")
				var point: Vector2 = Vector2(cell * cell_size) + Vector2(h % (cell_size - 6), (h / 97) % (cell_size - 6)) + Vector2(3, 3)
				var d: float = p.distance_to(point)
				if d < best:
					next = best
					best = d
					pick = h
				elif d < next:
					next = d
		if next - best < 2.4:
			return def.color2
		@warning_ignore("integer_division")
		var roll: int = (pick / 169) % 20
		if def.pattern == "caquinho":
			if roll == 18:
				return def.color.lerp(Color("#CBA265"), 0.55)
			if roll == 19:
				return def.color.darkened(0.3)
		var round_edge: float = clampf((next - best - 2.4) / 7.0, 0.0, 1.0)
		var spread: float = 0.022 if def.pattern == "caquinho" else 0.045
		return _tone(def.color, (roll % 5) * spread - spread * 2.0 + (round_edge - 1.0) * 0.06)
