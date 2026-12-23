class_name CharacterHead
extends RefCounted
## Cabeça: forma por anéis (queixo, maçãs, testa), rosto "pintado" em malhas
## coladas na superfície, cabelo em mechas e acessórios. Origem = centro.

const CHIN := 0.122
const TOP := 0.133
const EYE_X := 0.038
const EYE_Y := -0.006
const BROW_Y := 0.026
const MOUTH_Y := -0.064
## [y, meia largura, frente, trás]
const RINGS: Array = [
	[-0.122, 0.024, 0.062, -0.006], [-0.112, 0.041, 0.08, 0.016], [-0.094, 0.06, 0.089, 0.037],
	[-0.07, 0.075, 0.092, 0.056], [-0.042, 0.086, 0.095, 0.076], [-0.008, 0.092, 0.092, 0.096],
	[0.028, 0.096, 0.096, 0.106], [0.064, 0.093, 0.094, 0.107], [0.096, 0.08, 0.079, 0.093],
	[0.117, 0.058, 0.057, 0.07], [0.129, 0.032, 0.031, 0.04], [0.134, 0.004, 0.004, 0.004],
]


## [meia largura, frente, trás] na altura `y`.
static func section(y: float) -> Vector3:
	var last: int = RINGS.size() - 1
	for i: int in last:
		var a: Array = RINGS[i]
		var b: Array = RINGS[i + 1]
		if y <= b[0]:
			var t: float = clampf((y - a[0]) / (b[0] - a[0]), 0.0, 1.0)
			return Vector3(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t))
	return Vector3(RINGS[last][1], RINGS[last][2], RINGS[last][3])


## Ponto na superfície, no ângulo `a` (0 = frente) e altura `y`, afastado `lift`.
static func surface(a: float, y: float, lift: float = 0.0) -> Vector3:
	var s: Vector3 = section(y)
	var c: float = cos(a)
	return Vector3(sin(a) * (s.x + lift), y, c * ((s.y if c >= 0.0 else s.z) + lift))


static func front_z(x: float, y: float) -> float:
	var s: Vector3 = section(y)
	return s.y * sqrt(maxf(1.0 - pow(x / maxf(s.x, 0.001), 2.0), 0.02))


static func build(head: Node3D, a: CharacterAppearance, hair: Color, age: String, brows: Array[MeshInstance3D],
		eyes: Array[Node3D]) -> void:
	var skin: Material = ShapeFactory.person(a.skin_color, 0.0042)
	_painted_head(head, a)
	var ex: float = EYE_X * (1.0 + 0.17 * a.slider("eye_distance"))
	var ey: float = EYE_Y + 0.008 * a.slider("eye_height")
	var by: float = BROW_Y + 0.008 * a.slider("eye_height") + 0.0055 * a.slider("brows")
	var ear_size: float = 1.0 + 0.3 * a.slider("ears")
	for side: int in [-1, 1]:
		var ear: MeshInstance3D = _part(head, ShapeFactory.sphere(0.022, 0.052), skin, Vector3(side * 0.089, -0.012, -0.004))
		ear.scale = Vector3(0.55, 1.0, 0.85) * ear_size
		# Concha da orelha e o lóbulo.
		var hollow: MeshInstance3D = _part(head, ShapeFactory.sphere(0.012, 0.03),
				ShapeFactory.person(a.skin_color.darkened(0.16), 0.0), Vector3(side * (0.089 + 0.0105 * ear_size), -0.01, -0.001))
		hollow.scale = Vector3(0.3, 1.0, 0.75) * ear_size
		_part(head, ShapeFactory.sphere(0.0085), skin, Vector3(side * 0.09, -0.012 - 0.024 * ear_size, 0.0))
		var eye := Node3D.new()
		eye.position = Vector3(side * ex, ey, front_z(ex, ey))
		head.add_child(eye)
		_eye(eye, a, side, Vector2(side * ex, ey))
		eye.scale = Vector3.ONE * (1.14 + 0.2 * a.slider("eye_size"))
		eyes.append(eye)
		var bx: float = ex - EYE_X
		var pivot := Vector3(side * ex, by, front_z(ex, by))
		var arch: float = 0.004 + 0.002 * a.slider("brows")
		var brow: MeshInstance3D = _ribbon(head, [Vector2(side * (0.016 + bx), by - 0.002), Vector2(side * (0.034 + bx), by + arch),
				Vector2(side * (0.052 + bx), by + 0.002), Vector2(side * (0.062 + bx), by - 0.004)],
				[0.0042, 0.0052, 0.004, 0.0015], _brow_color(a, hair), 0.0028, pivot)
		brow.position = pivot
		brow.set_meta("base_y", by)
		brows.append(brow)
		if a.eyes == 1:
			# Sardas.
			for dot: Vector2 in [Vector2(0.03, -0.028), Vector2(0.042, -0.024), Vector2(0.038, -0.036), Vector2(0.054, -0.026)]:
				_disc(head, Vector2(side * dot.x, dot.y), Vector2(0.0022, 0.0022), a.skin_color.darkened(0.28), 0.0018)
		if age == "elder":
			for line: int in 2:
				_ribbon(head, [Vector2(side * 0.056, EYE_Y - line * 0.009), Vector2(side * 0.072, EYE_Y + 0.006 - line * 0.022)],
						[0.0012, 0.0003], a.skin_color.darkened(0.3), 0.0015)
	_nose(head, a)
	_marks(head, a)
	CharacterHair.build(head, a, hair)
	CharacterHair.accessory(head, a)


## Cabeça com a pele "pintada" nos vértices: maçãs coradas, sombra nos lados,
## sob o queixo, nas órbitas e embaixo do nariz e da boca (nada de máscara lisa).
static func _painted_head(head: Node3D, a: CharacterAppearance) -> void:
	var source: Array = _shaped(a)
	var rings: Array = []
	for i: int in source.size() - 1:
		for k: int in 4:
			var ring: Array = []
			for j: int in 4:
				ring.append(lerpf(float(source[i][j]), float(source[i + 1][j]), k / 4.0))
			rings.append(ring)
	rings.append(source[source.size() - 1])
	var arrays: Array = ShapeFactory.loft(rings, 48).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(points.size())
	var skin: Color = a.skin_color
	var shade: Color = skin.darkened(0.2).lerp(Color("#a8483c"), 0.14)
	var rose: Color = skin.lerp(Color("#e0525c"), 0.5)
	for i: int in points.size():
		var p: Vector3 = points[i]
		var color: Color = skin
		var s: Vector3 = section(p.y)
		var side: float = absf(p.x) / maxf(s.x, 0.01)
		color = color.lerp(shade, smoothstep(0.62, 1.0, side) * 0.55)
		color = color.lerp(shade, smoothstep(-0.088, -0.12, p.y) * 0.7)
		if p.z > 0.0:
			var x: float = absf(p.x)
			color = color.lerp(rose, _spot(x, p.y, 0.052, -0.035, 0.022, 0.017) * 0.55)
			color = color.lerp(shade, _spot(x, p.y, EYE_X, EYE_Y + 0.006, 0.024, 0.017) * 0.45)
			color = color.lerp(shade, _spot(x, p.y, 0.006, -0.05, 0.013, 0.008) * 0.45)
			color = color.lerp(shade, _spot(x, p.y, 0.0, -0.085, 0.02, 0.008) * 0.4)
			color = color.lerp(skin.lightened(0.07), _spot(x, p.y, 0.0, 0.055, 0.045, 0.028) * 0.5)
		colors[i] = color
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material: StandardMaterial3D = ShapeFactory.person(skin, 0.0042).duplicate()
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	material.roughness = 0.9
	_part(head, mesh, material)


static func _spot(x: float, y: float, cx: float, cy: float, rx: float, ry: float) -> float:
	return exp(-(pow((x - cx) / rx, 2.0) + pow((y - cy) / ry, 2.0)))


## Sobrancelha sempre visível: puxada para o castanho mesmo com cabelo claro.
static func _brow_color(a: CharacterAppearance, hair: Color) -> Color:
	var color: Color = hair.lerp(Color("#3a2418"), 0.6)
	if a.skin_color.get_luminance() < 0.4:
		color = color.darkened(0.45)
	return color


## Anéis da cabeça com o queixo mais curto ou mais longo.
static func _shaped(a: CharacterAppearance) -> Array:
	var rings: Array = RINGS.duplicate(true)
	var chin: float = a.slider("chin")
	for i: int in 3:
		rings[i][0] -= 0.013 * chin * [1.0, 0.8, 0.4][i]
		rings[i][1] *= 1.0 - 0.1 * chin
	return rings


## Sardas, vitiligo e pinta.
static func _marks(head: Node3D, a: CharacterAppearance) -> void:
	match a.skin_mark:
		"freckles":
			var color: Color = a.skin_color.darkened(0.3)
			for side: int in [-1, 1]:
				for dot: Vector2 in [Vector2(0.022, -0.026), Vector2(0.033, -0.033), Vector2(0.044, -0.023), Vector2(0.05, -0.035),
						Vector2(0.062, -0.028), Vector2(0.014, -0.019), Vector2(0.04, -0.043)]:
					_disc(head, Vector2(side * dot.x, dot.y), Vector2(0.0023, 0.0021), color, 0.0019)
		"vitiligo":
			var pale: Color = a.skin_color.lerp(Color("#fbe9df"), 0.72)
			# Manchas irregulares: cada uma é um punhado de elipses sobrepostas.
			var random := RandomNumberGenerator.new()
			random.seed = 11
			for spot: Vector2 in [Vector2(-0.05, 0.006), Vector2(0.018, 0.058), Vector2(0.022, -0.08), Vector2(0.055, -0.045)]:
				for i: int in 7:
					var at: Vector2 = spot + Vector2(random.randf_range(-0.012, 0.012), random.randf_range(-0.011, 0.011))
					_disc(head, at, Vector2(random.randf_range(0.005, 0.01), random.randf_range(0.004, 0.009)), Color(pale, 0.55),
							0.001 + i * 0.00003)
		"beauty_mark":
			_disc(head, Vector2(0.04, -0.052), Vector2(0.0033, 0.0033), Color("#3a2318"), 0.0022)


static func _eye(eye: Node3D, a: CharacterAppearance, side: int, at: Vector2) -> void:
	var origin: Vector3 = eye.position
	var tall: float = [0.0105, 0.012, 0.0085, 0.0108][a.eyes]
	var line: Color = a.skin_color.darkened(0.62)
	_disc(eye, at, Vector2(0.018, tall), Color("#f6efe8"), 0.0016, origin)
	_disc(eye, at + Vector2(-side * 0.001, -0.0008), Vector2(0.0098, minf(tall, 0.0102)), a.eye_color.darkened(0.35), 0.0022, origin)
	_disc(eye, at + Vector2(-side * 0.001, -0.0012), Vector2(0.0082, minf(tall, 0.0085)), a.eye_color.lightened(0.14), 0.0025, origin)
	_disc(eye, at + Vector2(-side * 0.001, -0.0008), Vector2(0.0048, 0.0052), Color("#120c0a"), 0.0031, origin)
	_disc(eye, at + Vector2(0.0028, 0.0034), Vector2(0.0025, 0.0025), Color.WHITE, 0.0038, origin)
	# Pálpebra de cima (com cílios) e risco de baixo.
	var lash: float = 0.0036 if a.eyes == 3 else 0.0026
	_ribbon(eye, [at + Vector2(-side * 0.019, -0.001), at + Vector2(-side * 0.009, tall * 0.85), at + Vector2(side * 0.004, tall * 1.02),
			at + Vector2(side * 0.015, tall * 0.65), at + Vector2(side * 0.023, 0.002 + (0.005 if a.eyes == 3 else 0.0))],
			[0.0009, lash * 0.8, lash, lash * 0.9, 0.0004], Color("#231815"), 0.0044, origin)
	_ribbon(eye, [at + Vector2(-side * 0.012, -tall * 0.9), at + Vector2(side * 0.002, -tall * 1.05), at + Vector2(side * 0.014, -tall * 0.6)],
			[0.0003, 0.0011, 0.0003], line, 0.0036, origin)
	_ribbon(eye, [at + Vector2(-side * 0.012, tall + 0.0045), at + Vector2(side * 0.004, tall + 0.0058), at + Vector2(side * 0.018, tall + 0.001)],
			[0.0003, 0.0009, 0.0003], a.skin_color.darkened(0.32), 0.0024, origin)


static func _nose(head: Node3D, a: CharacterAppearance) -> void:
	var size: float = 1.0 + 0.32 * a.slider("nose_size")
	var out: float = [0.014, 0.009, 0.018, 0.015][a.nose] * size
	var wide: float = [0.0095, 0.0075, 0.0085, 0.013][a.nose] * size
	var tip: float = -0.036 if a.nose != 2 else -0.042
	var color: Color = a.skin_color.lerp(Color("#d9756a"), 0.08)
	_part(head, ShapeFactory.tube(PackedVector3Array([Vector3(0, 0.006, front_z(0, 0.006) - 0.006),
			Vector3(0, -0.018, front_z(0, -0.018) - 0.001), Vector3(0, tip, front_z(0, tip) + out - wide * 0.55),
			Vector3(0, tip - 0.008, front_z(0, tip - 0.008) - 0.004)]),
			PackedFloat32Array([0.0035, 0.0055, wide, 0.004]), 0.85, Vector3(0, -0.02, 0), 10), ShapeFactory.person(color, 0.0))
	# Asas do nariz.
	var skin_tone: Material = ShapeFactory.person(color, 0.0)
	for side: int in [-1, 1]:
		var wing: MeshInstance3D = _part(head, ShapeFactory.sphere(wide * 0.62), skin_tone,
				Vector3(side * wide * 0.8, tip - 0.003, front_z(wide * 0.8, tip) + out * 0.18))
		wing.scale = Vector3(1.0, 0.75, 0.85)
	# Sombra das narinas, "desenhada".
	_ribbon(head, [Vector2(-wide * 0.9, tip - 0.007), Vector2(0, tip - 0.012), Vector2(wide * 0.9, tip - 0.007)],
			[0.0005, 0.0016, 0.0005], a.skin_color.darkened(0.33), 0.004)


static func mouth(node: Node3D, a: CharacterAppearance, mood: String) -> void:
	var lips: Color = a.skin_color.lerp(Color("#b8323f"), 0.7)
	if mood == "own":
		mood = ["small_smile", "smile", "full", "grin"][a.mouth]
	var base: float = MOUTH_Y + 0.008 * a.slider("mouth_height")
	var wider: float = 1.0 + 0.3 * a.slider("mouth_width")
	var curve: float = 0.0
	var half: float = 0.024
	var open: float = 0.0
	var thick: float = 0.0042
	match mood:
		"smile":
			curve = 0.008
		"small_smile":
			curve = 0.0035
		"full":
			curve = 0.002
			thick = 0.0058
		"frown":
			curve = -0.008
		"small":
			half = 0.012
		"grin":
			curve = 0.008
			half = 0.027
			open = 0.009
		"wavy":
			curve = 0.001
	half *= wider
	var top: Array = []
	var bottom: Array = []
	for i: int in 7:
		var t: float = (i - 3) / 3.0
		var y: float = base + curve * (t * t - 0.35) + (sin(t * PI * 1.5) * 0.0035 if mood == "wavy" else 0.0)
		top.append(Vector2(t * half, y))
		bottom.append(Vector2(t * half * 0.86, y - 0.0052 - open * (1.0 - t * t)))
	if open > 0.0:
		_ribbon(node, [Vector2(-half * 0.8, base), Vector2(0, base - 0.006), Vector2(half * 0.8, base)],
				[0.001, open * 0.75, 0.001], Color("#5a2228"), 0.0018)
		_ribbon(node, [Vector2(-half * 0.65, base - 0.0008), Vector2(0, base - 0.0035), Vector2(half * 0.65, base - 0.0008)],
				[0.0006, 0.0028, 0.0006], Color("#f8f1ea"), 0.0026)
	_ribbon(node, top, [0.0006, 0.0026, thick * 0.85, thick * 0.55, thick * 0.85, 0.0026, 0.0006], lips.darkened(0.14), 0.0034)
	_ribbon(node, bottom, [0.0003, 0.002, thick * 0.8, thick, thick * 0.8, 0.002, 0.0003], lips.lightened(0.1), 0.003)


## Elipse colada no rosto.
static func _disc(parent: Node3D, center: Vector2, radius: Vector2, color: Color, lift: float,
		origin: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	const SEGMENTS := 16
	const RINGS_N := 3
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: int in RINGS_N + 1:
		for s: int in SEGMENTS:
			var p: Vector2 = center + Vector2(cos(TAU * s / SEGMENTS) * radius.x, sin(TAU * s / SEGMENTS) * radius.y) * (float(r) / RINGS_N)
			tool.set_normal(Vector3(p.x * 5.0, 0, 1).normalized())
			tool.add_vertex(Vector3(p.x, p.y, front_z(p.x, p.y) + lift) - origin)
	for r: int in RINGS_N:
		for s: int in SEGMENTS:
			var a: int = r * SEGMENTS + s
			var b: int = r * SEGMENTS + (s + 1) % SEGMENTS
			for index: int in [a, a + SEGMENTS, b, b, a + SEGMENTS, b + SEGMENTS]:
				tool.add_index(index)
	return _flat(parent, tool.commit(), color)


## Traço de pincel colado no rosto: pontos (x, y) e a meia espessura de cada um.
## Com `pivot`, os vértices ficam relativos a ele (o nó gira em torno dele).
static func _ribbon(parent: Node3D, points: Array, widths: Array, color: Color, lift: float,
		pivot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = points.size()
	for i: int in count:
		var p: Vector2 = points[i]
		var along: Vector2 = (points[mini(i + 1, count - 1)] as Vector2) - (points[maxi(i - 1, 0)] as Vector2)
		var across: Vector2 = along.normalized().orthogonal()
		if across.y < 0.0:
			across = -across
		for side: float in [-1.0, 1.0]:
			var q: Vector2 = p + across * side * float(widths[i])
			tool.set_normal(Vector3(q.x * 5.0, 0, 1).normalized())
			tool.add_vertex(Vector3(q.x, q.y, front_z(q.x, q.y) + lift) - pivot)
	for i: int in count - 1:
		var a: int = i * 2
		for index: int in [a, a + 1, a + 2, a + 2, a + 1, a + 3]:
			tool.add_index(index)
	var node: MeshInstance3D = _flat(parent, tool.commit(), color)
	return node


static func _flat(parent: Node3D, mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material: StandardMaterial3D = ShapeFactory.person(color, 0.0).duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_energy_multiplier = 0.2
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
