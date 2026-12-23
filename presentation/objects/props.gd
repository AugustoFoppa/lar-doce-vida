class_name Props
extends RefCounted
## Peças decorativas montadas por código: livros, plantas, quadros, louça,
## almofadas, tapetes, luminárias, cortinas... Usadas nas "parts" dos móveis
## (data/objects) e na decoração dos lotes prontos ("decor" em data/lots).
##
## Todas nascem com a origem no apoio (chão, tampo ou centro, para as de parede)
## e a frente em +Z.

const BOOK_COLORS: Array[String] = ["#8a3b36", "#2f4668", "#56714a", "#c08a2e", "#e8dcc0", "#7c3a5c", "#3d6b6a",
		"#b5603c", "#4a3a33", "#9a9170", "#a8503f", "#5f7f96"]
const LEAF_GREENS: Array[String] = ["#3f6e3c", "#4e8a45", "#35603a", "#5c8f3f"]

static var _leaf_meshes: Dictionary[String, ArrayMesh] = {}
static var _pictures: Dictionary[int, StandardMaterial3D] = {}

var root := Node3D.new()
var random := RandomNumberGenerator.new()


## `spec`: {"prop", "size": Vector3, "color": Color, "color2": Color, "seed": int}.
static func create(spec: Dictionary) -> Node3D:
	var maker := Props.new()
	var name: String = str(spec.get("prop", ""))
	maker.random.seed = int(spec.get("seed", 1)) * 7919 + name.hash()
	var size: Vector3 = spec.get("size", Vector3(0.3, 0.3, 0.3))
	var color: Color = spec.get("color", Color("#a87a52"))
	var second: Color = spec.get("color2", Color("#f1e6cf"))
	match name:
		"books": maker.books(size)
		"book_stack": maker.book_stack(int(size.y / 0.035) + 1)
		"plant_fig": maker.plant_fig(size.y, color)
		"plant_monstera": maker.plant_monstera(size.y, color)
		"plant_palm": maker.plant_palm(size.y, color)
		"plant_snake": maker.plant_snake(size.y, color)
		"plant_fern": maker.plant_fern(size.y, color)
		"plant_trailing": maker.plant_trailing(size.y, color)
		"succulent": maker.succulent(color)
		"flowers": maker.flowers(size.y, color)
		"frame": maker.frame(Vector2(size.x, size.y), color, int(spec.get("seed", 1)))
		"gallery": maker.gallery(Vector2(size.x, size.y), color)
		"cushion": maker.cushion(size, color, str(spec.get("style", "plaid")), second)
		"soft": maker.soft(size, color, str(spec.get("style", "linen")), second)
		"turned": maker.turned_leg(size, color)
		"rug": maker.rug(Vector2(size.x, size.z), color, second)
		"mug": maker.mug(Vector3.ZERO, color)
		"plate": maker.plate(Vector3.ZERO, int(spec.get("seed", 1)))
		"teapot": maker.teapot(color)
		"candle": maker.candles()
		"paper": maker.paper()
		"cloth": maker.table_runner(size, color, second)
		"basket": maker.basket(size, color)
		"guitar": maker.guitar(color)
		"slippers": maker.slippers(color)
		"backpack": maker.backpack(color)
		"record_player": maker.record_player(color)
		"radio_box": maker.radio_box(size, color)
		"clock": maker.wall_clock(color)
		"shelf": maker.shelf(size.x)
		"floor_lamp": maker.floor_lamp(size.y, color)
		"table_lamp": maker.table_lamp(color)
		"pendant": maker.pendant(size.y, color)
		"string_lights": maker.string_lights(size.x, size.y)
		"curtain": maker.curtain(size, color, str(spec.get("style", "linen")), second)
		"jars": maker.jars(size.x)
		"vase": maker.vase(Vector3.ZERO, color, true)
		"tree": maker.tree(size, color, second)
		"pine": maker.pine(size.y, color)
		"bush": maker.bush(size.x, color)
		"flowerbed": maker.flowerbed(Vector2(size.x, size.z), color)
		"awning": maker.awning(size, color, second)
		"sandwich_board": maker.sandwich_board(color)
		"parasol": maker.parasol(color, second)
		_:
			push_warning("Props: peça desconhecida '%s'" % name)
	return maker.root


## Junta as malhas que usam o mesmo material (menos desenhos por quadro).
static func merge(node: Node3D, skip: Array[MeshInstance3D] = []) -> void:
	var groups: Dictionary[Material, SurfaceTool] = {}
	var shadows: Dictionary[Material, bool] = {}
	var done: Array[Node] = []
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.material_override == null or mesh in skip or mesh.is_in_group(&"contact_shadow") or mesh.has_meta(&"keep"):
			continue
		var at: Transform3D = mesh.transform
		var parent: Node = mesh.get_parent()
		while parent != node:
			at = (parent as Node3D).transform * at
			parent = parent.get_parent()
		var key: Material = mesh.material_override
		if not groups.has(key):
			groups[key] = SurfaceTool.new()
			shadows[key] = mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		groups[key].append_from(mesh.mesh, 0, at)
		done.append(mesh)
	for mesh: Node in done:
		mesh.get_parent().remove_child(mesh)
		mesh.free()
	for key: Material in groups:
		var merged := MeshInstance3D.new()
		merged.mesh = groups[key].commit()
		merged.material_override = key
		if not shadows[key]:
			merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(merged)


# --- blocos básicos ---

func add(mesh: Mesh, material: Material, at: Vector3 = Vector3.ZERO, turn: Vector3 = Vector3.ZERO,
		stretch: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	node.scale = stretch
	root.add_child(node)
	return node


func paint(color: Color, glow: float = 0.0) -> Material:
	return ShapeFactory.material(color, glow)


func box(size: Vector3, color: Color, at: Vector3, radius: float = 0.008, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return add(ShapeFactory.rounded_box(size, radius), paint(color), at, turn)


func cyl(top: float, bottom: float, height: float, color: Color, at: Vector3, turn: Vector3 = Vector3.ZERO,
		glow: float = 0.0) -> MeshInstance3D:
	return add(ShapeFactory.cylinder(top, bottom, height), paint(color, glow), at, turn)


func ball(radius: float, color: Color, at: Vector3, height: float = -1.0, glow: float = 0.0) -> MeshInstance3D:
	return add(ShapeFactory.sphere(radius, height), paint(color, glow), at)


func pipe(points: Array, radius: float, color: Color) -> void:
	var widths := PackedFloat32Array()
	for i: int in points.size():
		widths.append(radius)
	add(ShapeFactory.tube(PackedVector3Array(points), widths, 1.0, Vector3(0, -5, 0), 6), paint(color))


# --- livros e papel ---

func books(size: Vector3) -> void:
	var x: float = -size.x * 0.5
	while x < size.x * 0.5 - 0.02:
		var width: float = random.randf_range(0.022, 0.048)
		var tall: float = size.y * random.randf_range(0.68, 1.0)
		var color := Color(BOOK_COLORS[random.randi() % BOOK_COLORS.size()])
		if random.randf() < 0.07:
			# Um vão com um livro inclinado.
			box(Vector3(width, tall, size.z * 0.8), color, Vector3(x + tall * 0.22, tall * 0.46, 0), 0.004, Vector3(0, 0, 0.42))
			x += tall * 0.5
			continue
		box(Vector3(width - 0.003, tall, size.z * random.randf_range(0.8, 1.0)), color, Vector3(x + width * 0.5, tall * 0.5, 0), 0.006)
		box(Vector3(width - 0.001, 0.012, size.z * 0.78), color.lightened(0.45), Vector3(x + width * 0.5, tall * 0.78, 0.001 + size.z * 0.12), 0.002)
		x += width


func book_stack(count: int) -> void:
	var y: float = 0.0
	for i: int in count:
		var tall: float = random.randf_range(0.022, 0.04)
		var color := Color(BOOK_COLORS[random.randi() % BOOK_COLORS.size()])
		var turn := Vector3(0, random.randf_range(-0.35, 0.35), 0)
		box(Vector3(random.randf_range(0.16, 0.22), tall, random.randf_range(0.12, 0.15)), color, Vector3(0, y + tall * 0.5, 0), 0.004, turn)
		box(Vector3(0.155, tall - 0.012, 0.115), Color("#f3ecdb"), Vector3(0.012, y + tall * 0.5, 0.012), 0.002, turn)
		y += tall


func paper() -> void:
	box(Vector3(0.2, 0.004, 0.27), Color("#f1ead9"), Vector3(-0.1, 0.003, 0), 0.001, Vector3(0, 0.12, 0))
	box(Vector3(0.2, 0.004, 0.27), Color("#ece3cc"), Vector3(0.11, 0.004, 0.02), 0.001, Vector3(0, -0.08, 0))
	for i: int in 9:
		for page: int in 2:
			box(Vector3(0.14 if i % 4 else 0.08, 0.001, 0.008), Color("#6e655c"),
					Vector3(-0.1 + page * 0.21, 0.0065, -0.1 + i * 0.024), 0.0)


# --- plantas ---

## Folha curva de 1 m (ao longo de +Z), em dois tons, com nervura.
static func leaf_mesh(kind: String) -> ArrayMesh:
	if not _leaf_meshes.has(kind):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		const STEPS := 10
		for i: int in STEPS + 1:
			var t: float = float(i) / STEPS
			var half: float = 0.0
			match kind:
				"round":  # figueira-lira: larga na ponta
					half = sin(minf(t * 0.96 + 0.04, 1.0) * PI) * (0.25 + t * 0.2)
				"split":  # costela-de-adão: recortada
					half = sin(minf(t * 0.95 + 0.05, 1.0) * PI) * 0.5 * (0.55 if i in [3, 6, 8] else 1.0)
				_:  # comprida
					half = sin(minf(t * 0.93 + 0.07, 1.0) * PI) * 0.11
			var droop: float = -t * t * (0.55 if kind == "long" else 0.28)
			for x: float in [-half, 0.0, half]:
				tool.set_normal(Vector3(x * 0.6, 1.0, t * 0.4).normalized())
				tool.add_vertex(Vector3(x, droop + absf(x) * 0.22, t))
		for i: int in STEPS:
			for side: int in 2:
				var a: int = i * 3 + side
				for index: int in [a, a + 3, a + 1, a + 1, a + 3, a + 4]:
					tool.add_index(index)
		_leaf_meshes[kind] = tool.commit()
	return _leaf_meshes[kind]


static func leaf_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = ShapeFactory.material(color)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Folha saindo de `at` na direção `dir`.
func leaf(kind: String, at: Vector3, dir: Vector3, length: float, color: Color, roll: float = 0.0) -> void:
	var forward: Vector3 = dir.normalized()
	var side: Vector3 = Vector3.UP.cross(forward)
	side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
	var up: Vector3 = forward.cross(side).normalized()
	var basis := Basis(side, up, forward).rotated(forward, roll).scaled_local(Vector3.ONE * length)
	var node: MeshInstance3D = add(leaf_mesh(kind), leaf_material(color), at)
	node.transform = Transform3D(basis, at)
	if length > 0.12:
		pipe([at, at + basis * Vector3(0, 0.02, 0.45), at + basis * Vector3(0, -0.12 if kind == "long" else -0.04, 0.8)],
				length * 0.008, color.lightened(0.22))


func green() -> Color:
	return Color(LEAF_GREENS[random.randi() % LEAF_GREENS.size()])


func pot(radius: float, height: float, color: Color) -> void:
	add(ShapeFactory.loft([[0.0, radius * 0.7, radius * 0.7, radius * 0.7], [height * 0.9, radius, radius, radius],
			[height * 0.9, radius * 1.12, radius * 1.12, radius * 1.12], [height, radius * 1.12, radius * 1.12, radius * 1.12],
			[height, radius * 0.86, radius * 0.86, radius * 0.86], [height * 0.86, radius * 0.84, radius * 0.84, radius * 0.84]], 24),
			paint(color))
	cyl(radius * 0.84, radius * 0.84, 0.01, Color("#3d2c22"), Vector3(0, height * 0.88, 0))


func plant_fig(height: float, pot_color: Color) -> void:
	pot(0.17, 0.32, pot_color)
	pipe([Vector3(0, 0.28, 0), Vector3(0.02, height * 0.5, 0.01), Vector3(-0.02, height * 0.78, -0.01)], 0.022, Color("#6d4a32"))
	pipe([Vector3(0.015, height * 0.45, 0.01), Vector3(0.12, height * 0.68, 0.05)], 0.013, Color("#6d4a32"))
	for i: int in 34:
		var t: float = i / 34.0
		var a: float = i * 2.39996
		var at := Vector3(cos(a) * 0.05, lerpf(height * 0.42, height * 0.93, t), sin(a) * 0.05)
		var lift: float = lerpf(0.0, 1.1, t * t)
		leaf("round", at, Vector3(cos(a), lift, sin(a)), random.randf_range(0.2, 0.3), green(), random.randf_range(-0.5, 0.5))


func plant_monstera(height: float, pot_color: Color) -> void:
	pot(0.19, 0.3, pot_color)
	for i: int in 13:
		var a: float = i * 2.39996
		var reach: float = random.randf_range(0.1, 0.24)
		var top := Vector3(cos(a) * reach, random.randf_range(height * 0.45, height * 0.92), sin(a) * reach)
		pipe([Vector3(0, 0.27, 0), Vector3(top.x * 0.35, top.y * 0.75, top.z * 0.35), top], 0.008, Color("#4a6b36"))
		leaf("split", top, Vector3(cos(a), -0.12, sin(a)), random.randf_range(0.24, 0.34), green(), random.randf_range(-0.4, 0.4))


func plant_palm(height: float, pot_color: Color) -> void:
	pot(0.17, 0.34, pot_color)
	for stem: int in 3:
		var base := Vector3(cos(stem * 2.1) * 0.05, 0.3, sin(stem * 2.1) * 0.05)
		var top := Vector3(base.x * 2.4, height * (0.5 + stem * 0.16), base.z * 2.4)
		pipe([base, top], 0.016, Color("#8a9a58"))
		for i: int in 11:
			var a: float = i * 2.39996 + stem
			leaf("long", top, Vector3(cos(a), random.randf_range(0.15, 0.9), sin(a)), random.randf_range(0.32, 0.48), green())


func plant_snake(height: float, pot_color: Color) -> void:
	pot(0.13, 0.22, pot_color)
	for i: int in 10:
		var a: float = i * 2.39996
		leaf("long", Vector3(cos(a) * 0.05, 0.18, sin(a) * 0.05), Vector3(cos(a) * 0.3, 1.0, sin(a) * 0.3),
				height * random.randf_range(0.6, 0.95), Color("#5f8a48") if i % 3 else Color("#9aa85a"), a)


func plant_fern(height: float, pot_color: Color) -> void:
	pot(0.11, 0.16, pot_color)
	for i: int in 26:
		var a: float = i * 2.39996
		leaf("long", Vector3(0, 0.15, 0), Vector3(cos(a), random.randf_range(0.2, 1.4), sin(a)),
				height * random.randf_range(0.6, 1.0), green().lightened(0.08), random.randf_range(-0.3, 0.3))


## Planta pendente: o vaso na origem e os ramos descendo `height`.
func plant_trailing(height: float, pot_color: Color) -> void:
	pot(0.085, 0.12, pot_color)
	for i: int in 8:
		var a: float = lerpf(-0.6, PI + 0.6, i / 7.0)
		var out := Vector3(cos(a) * 0.1, 0, sin(a) * 0.1)
		var length: float = height * random.randf_range(0.45, 1.0)
		var points: Array = [Vector3(0, 0.11, 0), out + Vector3(0, 0.12, 0), out * 1.25 + Vector3(0, -length * 0.4, 0),
				out * 1.15 + Vector3(0, -length, 0)]
		pipe(points, 0.004, Color("#4f6b3a"))
		for k: int in 9:
			var t: float = k / 9.0
			var at: Vector3 = (points[1] as Vector3).lerp(points[2], t * 2.0) if t < 0.5 else (points[2] as Vector3).lerp(points[3], t * 2.0 - 1.0)
			leaf("round", at, out + Vector3(random.randf_range(-0.1, 0.1), random.randf_range(-0.05, 0.05), 0), 0.055, green())


func succulent(pot_color: Color) -> void:
	pot(0.05, 0.07, pot_color)
	for i: int in 14:
		var a: float = i * 2.39996
		leaf("round", Vector3(0, 0.065, 0), Vector3(cos(a), 0.3 + i * 0.09, sin(a)), 0.065 - i * 0.002, Color("#6f9a6a").lightened(i * 0.012))


func vase(at: Vector3, color: Color, bloom: bool) -> void:
	add(ShapeFactory.loft([[0.0, 0.035, 0.035, 0.035], [0.05, 0.06, 0.06, 0.06], [0.12, 0.03, 0.03, 0.03],
			[0.16, 0.038, 0.038, 0.038]], 18), paint(color), at)
	if not bloom:
		return
	for i: int in 7:
		var a: float = i * 2.39996
		var top: Vector3 = at + Vector3(cos(a) * 0.075, random.randf_range(0.24, 0.34), sin(a) * 0.075)
		pipe([at + Vector3(0, 0.14, 0), top], 0.003, Color("#4f7044"))
		var petal := Color(["#e07a7a", "#f2c14e", "#f4f1e8", "#b886c4"][i % 4])
		ball(0.028, petal, top, 0.035)
		ball(0.011, Color("#8a5a2b"), top + Vector3(0, 0.017, 0))
		leaf("long", at.lerp(top, 0.6), Vector3(cos(a + 1.0), 0.4, sin(a + 1.0)), 0.09, green())


func flowers(_height: float, color: Color) -> void:
	vase(Vector3.ZERO, color, true)


# --- parede ---

## Pinturas nossas, geradas: paisagem, abstrato, bicho e flor.
static func picture(seed_value: int) -> StandardMaterial3D:
	var key: int = posmod(seed_value, 12)
	if not _pictures.has(key):
		var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		var skies: Array[String] = ["#a8c9d8", "#e8c9a0", "#8fb0a0", "#d9a3a0"]
		var sky := Color(skies[key % 4])
		for y: int in 64:
			for x: int in 64:
				var c: Color = sky.lightened(y / 260.0)
				match key % 3:
					0:  # morros
						if y > 40 + sin(x * 0.11 + key) * 7.0:
							c = Color("#6f8f4e")
						if y > 50 + sin(x * 0.07 + key * 2) * 5.0:
							c = Color("#b0763f")
						if Vector2(x - 46, y - 16).length() < 8.0:
							c = Color("#f2d27a")
					1:  # gato ou cachorro
						var coat := Color(["#c8894f", "#4a3f3a", "#e8e0d0", "#8d8f96"][(key / 3) % 4])
						var head := Vector2(x - 32, y - 34)
						if head.length() < 17.0 or Vector2(absf(x - 32) - 12, y - 18).length() < 8.0 or Vector2((x - 32) * 0.7, y - 66).length() < 18.0:
							c = coat
						if Vector2(x - 32, y - 40).length() < 8.0:
							c = coat.lightened(0.3)
						if Vector2(absf(x - 32) - 7, y - 30).length() < 2.6 or Vector2(x - 32, y - 37).length() < 2.4:
							c = Color("#201a18")
					_:  # formas
						if Vector2(x - 22, y - 24).length() < 14.0:
							c = Color("#c4604a")
						if x > 30 and y > 34 and x + y < 104:
							c = Color("#2f4668")
						if absi(y - 52) < 4 and x < 46:
							c = Color("#d99a32")
				image.set_pixel(x, y, c.darkened(float((x * 7 + y * 13) % 9) / 90.0))
		image.generate_mipmaps()
		var material := StandardMaterial3D.new()
		material.albedo_texture = ImageTexture.create_from_image(image)
		material.roughness = 0.9
		_pictures[key] = material
	return _pictures[key]


## Quadro com a origem no centro, de costas em z = 0.
func frame(size: Vector2, color: Color, seed_value: int, at: Vector3 = Vector3.ZERO) -> void:
	const T := 0.028
	for side: int in [-1, 1]:
		box(Vector3(size.x, T, 0.03), color, at + Vector3(0, side * (size.y - T) * 0.5, 0.015), 0.008)
		box(Vector3(T, size.y, 0.031), color, at + Vector3(side * (size.x - T) * 0.5, 0, 0.0155), 0.008)
	box(Vector3(size.x - T, size.y - T, 0.012), Color("#f4eee0"), at + Vector3(0, 0, 0.006), 0.002)
	var quad := QuadMesh.new()
	quad.size = size - Vector2.ONE * (T * 2.0 + minf(size.x, size.y) * 0.14)
	add(quad, picture(seed_value), at + Vector3(0, 0, 0.0135))


## Grupo de quadros de tamanhos diferentes.
func gallery(size: Vector2, color: Color) -> void:
	var spots: Array = [[-0.27, 0.08, 0.36, 0.5], [0.12, 0.2, 0.3, 0.26], [0.1, -0.14, 0.26, 0.32], [0.38, 0.02, 0.2, 0.2],
			[-0.3, -0.34, 0.24, 0.18]]
	var colors: Array[Color] = [color, color.darkened(0.45), Color("#c9a35a"), Color("#e9ded0"), color]
	for i: int in spots.size():
		var s: Array = spots[i]
		frame(Vector2(s[2], s[3]) * size.x, colors[i], random.randi_range(0, 11), Vector3(s[0] * size.x, s[1] * size.x, 0))


func wall_clock(color: Color) -> void:
	cyl(0.17, 0.17, 0.035, color, Vector3(0, 0, 0.018), Vector3(PI * 0.5, 0, 0))
	cyl(0.14, 0.14, 0.01, Color("#f4eee0"), Vector3(0, 0, 0.038), Vector3(PI * 0.5, 0, 0))
	box(Vector3(0.012, 0.095, 0.006), Color("#2b2320"), Vector3(0, 0.045, 0.047), 0.002)
	box(Vector3(0.07, 0.012, 0.006), Color("#2b2320"), Vector3(0.03, 0, 0.047), 0.002)


## Prateleira com miudezas em cima (origem no meio da tábua, de costas em z = 0).
func shelf(width: float) -> void:
	box(Vector3(width, 0.035, 0.2), Color("#9c6238"), Vector3(0, 0, 0.1))
	for side: int in [-1, 1]:
		box(Vector3(0.025, 0.1, 0.15), Color("#6f4428"), Vector3(side * width * 0.4, -0.065, 0.08), 0.004)
	var x: float = -width * 0.5 + 0.09
	var kind: int = random.randi() % 5
	while x < width * 0.5 - 0.06:
		var sub := Props.new()
		sub.random.seed = random.randi()
		match kind % 5:
			0: sub.plant_trailing(0.45, Color("#c8714d"))
			1: sub.books(Vector3(0.18, 0.19, 0.13))
			2: sub.frame(Vector2(0.13, 0.17), Color("#c9a35a"), random.randi(), Vector3(0, 0.085, 0))
			3: sub.succulent(Color("#e8dcc4"))
			_: sub.vase(Vector3.ZERO, Color("#4f7fa8"), false)
		sub.root.position = Vector3(x, 0.018, 0.1)
		root.add_child(sub.root)
		kind += 1
		x += 0.23


func string_lights(width: float, sag: float) -> void:
	var count: int = maxi(int(width / 0.28), 3)
	var points: Array = []
	for i: int in count + 1:
		var t: float = float(i) / count
		var swag: float = fposmod(t * maxf(roundf(width / 1.6), 1.0), 1.0)
		var at := Vector3((t - 0.5) * width, -sin(swag * PI) * sag, 0.05)
		points.append(at)
		cyl(0.012, 0.012, 0.028, Color("#2f2a28"), at + Vector3(0, -0.02, 0))
		ball(0.026, Color("#ffdc9a"), at + Vector3(0, -0.052, 0), 0.065, 1.6)
	pipe(points, 0.004, Color("#2f2a28"))


## Cortina: varão e dois panos com pregas. `size` = [vão, altura, -]; origem no topo.
func curtain(size: Vector3, color: Color, style: String, second: Color) -> void:
	var material: Material = ShapeFactory.cloth(color, style, second, 3.0)
	pipe([Vector3(-size.x * 0.5 - 0.1, 0.02, 0.07), Vector3(size.x * 0.5 + 0.1, 0.02, 0.07)], 0.012, Color("#8a6a3a"))
	for side: int in [-1, 1]:
		ball(0.026, Color("#8a6a3a"), Vector3(side * (size.x * 0.5 + 0.11), 0.02, 0.07))
		var width: float = size.x * 0.17
		var x: float = side * (size.x * 0.5 - width * 0.55)
		add(ShapeFactory.loft([[-size.y, width, 0.05, 0.015, x + side * 0.02, 0.07], [-size.y * 0.62, width * 0.5, 0.032, 0.015, x + side * 0.05, 0.065],
				[-size.y * 0.3, width * 0.85, 0.036, 0.015, x + side * 0.01, 0.065], [0.0, width, 0.035, 0.015, x, 0.065]], 30, 7, 0.3), material)
		box(Vector3(width * 1.05, 0.03, 0.08), color.darkened(0.3), Vector3(x + side * 0.05, -size.y * 0.62, 0.066), 0.012)


# --- estofados e tecidos ---

## Volume estofado (assento, encosto, braço): caixa bem arredondada com estampa.
func soft(size: Vector3, color: Color, style: String, second: Color) -> void:
	var material: Material = ShapeFactory.cloth(color, style, second, 3.4)
	var radius: float = minf(size.x, minf(size.y, size.z)) * 0.42
	add(ShapeFactory.rounded_box(size, radius), material)
	# Vivo na beirada de cima.
	var line: Material = paint(color.darkened(0.28))
	for side: int in [-1, 1]:
		add(ShapeFactory.rounded_box(Vector3(size.x - radius, 0.012, 0.012), 0.005), line,
				Vector3(0, size.y * 0.5 - radius * 0.3, side * (size.z * 0.5 - radius * 0.3)))


## Almofada fofa de pé, com a origem no centro. `size` = largura, altura, espessura.
func cushion(size: Vector3, color: Color, style: String, second: Color) -> void:
	var rings: Array = []
	for i: int in 9:
		var t: float = i / 8.0
		var puff: float = pow(sin(clampf(t, 0.03, 0.97) * PI), 0.55)
		var pinch: float = 1.0 - 0.09 * sin(t * PI)
		rings.append([(t - 0.5) * size.y, size.x * 0.5 * pinch * (1.0 if i in [0, 8] else 1.04), size.z * 0.5 * puff, size.z * 0.5 * puff])
	add(ShapeFactory.loft(rings, 28), ShapeFactory.cloth(color, style, second, 5.0))


func turned_leg(size: Vector3, color: Color) -> void:
	var r: float = size.x * 0.5
	var h: float = size.y
	add(ShapeFactory.loft([[0.0, r * 0.55, r * 0.55, r * 0.55], [h * 0.12, r * 0.8, r * 0.8, r * 0.8], [h * 0.2, r * 0.55, r * 0.55, r * 0.55],
			[h * 0.75, r, r, r], [h * 0.82, r * 0.7, r * 0.7, r * 0.7], [h, r, r, r]], 14), paint(color))


func rug(size: Vector2, color: Color, second: Color) -> void:
	var bands: Array = [[1.0, color.darkened(0.25)], [0.95, second], [0.86, color], [0.72, second], [0.66, color.lightened(0.08)]]
	for i: int in bands.size():
		var shrink: float = (1.0 - float(bands[i][0])) * minf(size.x, size.y)
		add(ShapeFactory.rounded_box(Vector3(size.x - shrink, 0.012, size.y - shrink), 0.005),
				ShapeFactory.cloth(bands[i][1], "linen", Color.WHITE, 4.0), Vector3(0, 0.006 + i * 0.0012, 0))
	# Losangos no miolo e franjas nas pontas.
	var count: int = maxi(int(size.x / 0.45), 1)
	for i: int in count:
		for row: int in [-1, 0, 1]:
			var side: float = 0.11 if row == 0 else 0.07
			add(ShapeFactory.rounded_box(Vector3(side, 0.004, side), 0.0), paint(second if row == 0 else color.darkened(0.3)),
					Vector3((i + 0.5 - count * 0.5) * 0.4, 0.0155, row * size.y * 0.17), Vector3(0, PI * 0.25, 0))
	for x: int in int(size.x / 0.05):
		for side: int in [-1, 1]:
			box(Vector3(0.012, 0.006, 0.07), second, Vector3(-size.x * 0.5 + 0.025 + x * 0.05, 0.004, side * (size.y * 0.5 + 0.025)), 0.001)


func table_runner(size: Vector3, color: Color, second: Color) -> void:
	add(ShapeFactory.rounded_box(Vector3(size.x, 0.006, size.z), 0.002), ShapeFactory.cloth(color, "plaid", second, 5.0), Vector3(0, 0.003, 0))


# --- mesa e cozinha ---

func mug(at: Vector3, color: Color) -> void:
	add(ShapeFactory.loft([[0.0, 0.03, 0.03, 0.03], [0.015, 0.038, 0.038, 0.038], [0.085, 0.04, 0.04, 0.04]], 18), paint(color), at)
	cyl(0.033, 0.033, 0.006, Color("#6a4128"), at + Vector3(0, 0.084, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.017
	ring.outer_radius = 0.027
	add(ring, paint(color), at + Vector3(0.044, 0.045, 0), Vector3(PI * 0.5, 0, 0))


func plate(at: Vector3, seed_value: int) -> void:
	add(ShapeFactory.loft([[0.0, 0.07, 0.07, 0.07], [0.012, 0.11, 0.11, 0.11], [0.018, 0.118, 0.118, 0.118],
			[0.014, 0.085, 0.085, 0.085]], 24), paint(Color("#efe9dc")), at)
	match posmod(seed_value, 3):
		0:  # torrada e ovo
			box(Vector3(0.085, 0.022, 0.08), Color("#c98a44"), at + Vector3(-0.025, 0.028, 0), 0.01, Vector3(0, 0.3, 0))
			cyl(0.035, 0.042, 0.012, Color("#fbf6ea"), at + Vector3(0.045, 0.023, 0.02))
			ball(0.016, Color("#f0a825"), at + Vector3(0.045, 0.03, 0.02), 0.022)
		1:  # frutas
			ball(0.033, Color("#c0473c"), at + Vector3(-0.03, 0.045, 0.01))
			ball(0.031, Color("#e8913a"), at + Vector3(0.035, 0.043, 0.015))
			pipe([at + Vector3(-0.03, 0.03, -0.04), at + Vector3(0.015, 0.05, -0.052), at + Vector3(0.055, 0.035, -0.025)], 0.016, Color("#e8c23c"))
		_:  # fatia de bolo
			box(Vector3(0.09, 0.055, 0.065), Color("#e8c48a"), at + Vector3(0, 0.045, 0), 0.008)
			box(Vector3(0.094, 0.016, 0.069), Color("#d9707a"), at + Vector3(0, 0.078, 0), 0.006)
			ball(0.014, Color("#b8323c"), at + Vector3(0.02, 0.095, 0))


func teapot(color: Color) -> void:
	add(ShapeFactory.loft([[0.0, 0.045, 0.045, 0.045], [0.035, 0.08, 0.08, 0.08], [0.09, 0.072, 0.072, 0.072],
			[0.115, 0.035, 0.035, 0.035]], 20), paint(color))
	ball(0.014, color.darkened(0.2), Vector3(0, 0.127, 0))
	pipe([Vector3(0.06, 0.04, 0), Vector3(0.115, 0.08, 0), Vector3(0.13, 0.115, 0)], 0.012, color)
	pipe([Vector3(-0.065, 0.095, 0), Vector3(-0.125, 0.07, 0), Vector3(-0.07, 0.03, 0)], 0.009, color)


func candles() -> void:
	cyl(0.075, 0.075, 0.008, Color("#c9a35a"), Vector3(0, 0.004, 0))
	for i: int in 3:
		var at := Vector3(cos(i * 2.1) * 0.035, 0, sin(i * 2.1) * 0.035)
		var tall: float = 0.07 + i * 0.03
		cyl(0.017, 0.017, tall, Color("#f1e6cf"), at + Vector3(0, tall * 0.5, 0))
		ball(0.008, Color("#ffcf5a"), at + Vector3(0, tall + 0.015, 0), 0.03, 2.0)


func jars(width: float) -> void:
	var x: float = -width * 0.5
	var colors: Array[String] = ["#c98a44", "#8a9a58", "#e8dcc4", "#b5523b", "#d9b15a"]
	var i: int = random.randi() % 5
	while x < width * 0.5:
		var tall: float = random.randf_range(0.1, 0.19)
		cyl(0.045, 0.048, tall, Color(colors[i % 5]), Vector3(x, tall * 0.5, 0))
		cyl(0.035, 0.038, 0.025, Color("#7a5434"), Vector3(x, tall + 0.012, 0))
		x += 0.115
		i += 1


# --- objetos pessoais ---

func basket(size: Vector3, color: Color) -> void:
	var r: float = size.x * 0.5
	for i: int in 6:
		var y: float = size.y * (i + 0.5) / 6.0
		var wide: float = r * (0.82 + 0.18 * i / 5.0)
		var ring := TorusMesh.new()
		ring.inner_radius = wide - size.y / 10.0
		ring.outer_radius = wide + 0.004
		add(ring, paint(color.darkened(0.14 if i % 2 else 0.0)), Vector3(0, y, 0), Vector3.ZERO, Vector3(1, 1.4, 1))
	cyl(r * 0.82, r * 0.78, 0.03, color.darkened(0.2), Vector3(0, 0.015, 0))
	# Manta enrolada e novelo.
	pipe([Vector3(-r * 0.55, size.y * 0.95, 0), Vector3(0, size.y * 1.12, 0.02), Vector3(r * 0.55, size.y * 0.95, 0)], r * 0.3, Color("#8fa596"))
	ball(r * 0.34, Color("#d99a32"), Vector3(0.02, size.y * 1.05, r * 0.4))


func guitar(color: Color) -> void:
	var body := Props.new()
	for part: Array in [[0.0, 0.17], [0.2, 0.13]]:
		body.cyl(part[1], part[1], 0.09, color, Vector3(0, part[0] + 0.17, 0), Vector3(PI * 0.5, 0, 0))
		body.cyl(part[1] * 0.94, part[1] * 0.94, 0.006, color.lightened(0.25), Vector3(0, part[0] + 0.17, 0.047), Vector3(PI * 0.5, 0, 0))
	body.cyl(0.045, 0.045, 0.004, Color("#2a1c14"), Vector3(0, 0.31, 0.052), Vector3(PI * 0.5, 0, 0))
	body.box(Vector3(0.055, 0.46, 0.03), Color("#4a2f1e"), Vector3(0, 0.67, 0.035))
	body.box(Vector3(0.08, 0.13, 0.028), color.darkened(0.2), Vector3(0, 0.95, 0.03))
	for i: int in 4:
		body.box(Vector3(0.002, 0.72, 0.002), Color("#d9d2c0"), Vector3((i - 1.5) * 0.012, 0.53, 0.06), 0.0)
	body.root.rotation = Vector3(-0.16, 0, 0.05)
	root.add_child(body.root)


func slippers(color: Color) -> void:
	for side: int in [-1, 1]:
		var at := Vector3(side * 0.075, 0, side * 0.025)
		add(ShapeFactory.rounded_box(Vector3(0.1, 0.035, 0.24), 0.018), paint(color), at + Vector3(0, 0.018, 0), Vector3(0, side * 0.12, 0))
		add(ShapeFactory.sphere(0.056, 0.085), paint(color.lightened(0.12)), at + Vector3(0, 0.035, 0.055), Vector3(0, side * 0.12, 0))


func backpack(color: Color) -> void:
	add(ShapeFactory.loft([[0.0, 0.14, 0.08, 0.075], [0.08, 0.16, 0.095, 0.08], [0.27, 0.145, 0.085, 0.075], [0.37, 0.09, 0.05, 0.06],
			[0.4, 0.03, 0.02, 0.03]], 24), ShapeFactory.cloth(color, "linen", Color.WHITE, 5.0))
	add(ShapeFactory.rounded_box(Vector3(0.2, 0.14, 0.05), 0.024), paint(color.darkened(0.18)), Vector3(0, 0.11, 0.09))
	box(Vector3(0.14, 0.012, 0.008), Color("#d9b15a"), Vector3(0, 0.165, 0.118), 0.003)
	pipe([Vector3(-0.05, 0.37, 0), Vector3(0, 0.45, 0), Vector3(0.05, 0.37, 0)], 0.012, color.darkened(0.3))


func record_player(color: Color) -> void:
	box(Vector3(0.4, 0.09, 0.32), color, Vector3(0, 0.045, 0), 0.015)
	cyl(0.13, 0.13, 0.008, Color("#1d1a1c"), Vector3(-0.04, 0.095, 0))
	cyl(0.04, 0.04, 0.004, Color("#c4604a"), Vector3(-0.04, 0.101, 0))
	pipe([Vector3(0.15, 0.11, -0.1), Vector3(0.13, 0.115, 0.02), Vector3(0.06, 0.105, 0.07)], 0.006, Color("#c9d2d8"))
	box(Vector3(0.4, 0.3, 0.015), color.darkened(0.2), Vector3(0, 0.23, -0.17), 0.006, Vector3(-0.2, 0, 0))


func radio_box(size: Vector3, color: Color) -> void:
	box(size, color, Vector3(0, size.y * 0.5, 0), 0.03)
	cyl(size.y * 0.3, size.y * 0.3, 0.015, Color("#d9c9a8"), Vector3(-size.x * 0.2, size.y * 0.5, size.z * 0.5), Vector3(PI * 0.5, 0, 0))
	for i: int in 2:
		cyl(0.022, 0.022, 0.025, Color("#e9ded0"), Vector3(size.x * (0.15 + i * 0.2), size.y * 0.35, size.z * 0.5), Vector3(PI * 0.5, 0, 0))
	box(Vector3(size.x * 0.34, size.y * 0.24, 0.008), Color("#f2d27a"), Vector3(size.x * 0.24, size.y * 0.68, size.z * 0.5), 0.002)


# --- luminárias ---

## Cúpula de tecido plissado, acesa.
func shade(at: Vector3, radius: float, height: float, color: Color) -> void:
	add(ShapeFactory.loft([[0.0, radius, radius, radius], [height * 0.55, radius * 0.8, radius * 0.8, radius * 0.8],
			[height, radius * 0.42, radius * 0.42, radius * 0.42]], 48, 16, 0.035), ShapeFactory.material(color, 0.42), at)
	for y: float in [0.0, height]:
		var ring := TorusMesh.new()
		var r: float = radius if y == 0.0 else radius * 0.42
		ring.inner_radius = r - 0.012
		ring.outer_radius = r + 0.008
		add(ring, paint(Color("#9c6238")), at + Vector3(0, y, 0))


func floor_lamp(height: float, color: Color) -> void:
	cyl(0.13, 0.16, 0.03, Color("#8a6a3a"), Vector3(0, 0.015, 0))
	pipe([Vector3(0, 0.02, 0), Vector3(0, height - 0.15, 0)], 0.014, Color("#8a6a3a"))
	ball(0.03, Color("#8a6a3a"), Vector3(0, height * 0.55, 0))
	shade(Vector3(0, height - 0.27, 0), 0.22, 0.27, color)


func table_lamp(color: Color) -> void:
	add(ShapeFactory.loft([[0.0, 0.07, 0.07, 0.07], [0.03, 0.045, 0.045, 0.045], [0.12, 0.075, 0.075, 0.075],
			[0.2, 0.02, 0.02, 0.02], [0.26, 0.015, 0.015, 0.015]], 20), paint(Color("#4f7fa8")))
	shade(Vector3(0, 0.23, 0), 0.15, 0.17, color)


## Lustre: origem no teto, descendo `drop`.
func pendant(drop: float, color: Color) -> void:
	pipe([Vector3.ZERO, Vector3(0, -drop, 0)], 0.006, Color("#4a342e"))
	shade(Vector3(0, -drop - 0.2, 0), 0.27, 0.2, color)
	ball(0.06, Color("#ffe6b0"), Vector3(0, -drop - 0.17, 0), -1.0, 1.8)


# --- jardim e rua ---

static var _clumps: Dictionary[String, ArrayMesh] = {}


## Tufo de folhas soltas numa bola de raio 1 (compartilhado entre árvores).
static func clump_mesh(kind: int) -> ArrayMesh:
	var key: String = str(kind)
	if not _clumps.has(key):
		var random_leaves := RandomNumberGenerator.new()
		random_leaves.seed = 91 + kind
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in 110:
			var y: float = 1.0 - 2.0 * (i + 0.5) / 110.0
			var a: float = i * 2.39996
			var out := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
			var at: Vector3 = out * random_leaves.randf_range(0.62, 1.0)
			var forward: Vector3 = out.cross(Vector3(random_leaves.randf() - 0.5, 1.0, random_leaves.randf() - 0.5)).normalized()
			var normal: Vector3 = (out + Vector3(0, 0.6, 0)).normalized()
			var side: Vector3 = forward.cross(normal).normalized() * 0.16
			forward *= 0.27
			for p: Vector3 in [at - forward, at - side, at + forward, at - forward, at + forward, at + side]:
				tool.set_normal(out)
				tool.add_vertex(p)
		tool.index()
		_clumps[key] = tool.commit()
	return _clumps[key]


func clump(at: Vector3, radius: float, color: Color, stretch: float = 0.8) -> void:
	var core: MeshInstance3D = add(ShapeFactory.sphere(radius * 0.66), paint(color.darkened(0.22)), at, Vector3.ZERO,
			Vector3(1, stretch, 1))
	core.set_meta(&"keep", true)
	var leaves: MeshInstance3D = add(clump_mesh(random.randi() % 3), leaf_material(color), at,
			Vector3(0, random.randf() * TAU, 0), Vector3(radius, radius * stretch, radius))
	leaves.set_meta(&"keep", true)


## Árvore de copa cheia. `color2` pinta flores salpicadas (se diferente do padrão).
func tree(size: Vector3, color: Color, blossom: Color) -> void:
	var h: float = size.y
	var r: float = size.x * 0.5
	add(ShapeFactory.loft([[0.0, 0.2, 0.2, 0.2], [0.12, 0.13, 0.13, 0.13], [h * 0.3, 0.1, 0.1, 0.1], [h * 0.62, 0.05, 0.05, 0.05]], 12),
			paint(Color("#77503a")))
	for i: int in 3:
		var a: float = i * 2.1
		pipe([Vector3(0, h * 0.34, 0), Vector3(cos(a) * r * 0.5, h * 0.58, sin(a) * r * 0.5)], 0.04, Color("#77503a"))
	clump(Vector3(0, h * 0.72, 0), r * 0.8, color, 0.85)
	for i: int in 7:
		var a: float = i * 2.39996
		var at := Vector3(cos(a) * r * 0.62, h * (0.56 + 0.05 * (i % 4)), sin(a) * r * 0.62)
		clump(at, r * random.randf_range(0.45, 0.6), color.lightened(0.09) if i % 3 == 0 else color.darkened(0.07 * (i % 2)))
	clump(Vector3(r * 0.1, h * 0.94, -r * 0.1), r * 0.48, color.lightened(0.12))
	if not blossom.is_equal_approx(Color("#f1e6cf")):
		for i: int in 60:
			var y: float = 1.0 - 1.6 * (i + 0.5) / 60.0
			var a: float = i * 2.39996
			var out := Vector3(cos(a) * sqrt(maxf(1.0 - y * y, 0.0)), y, sin(a) * sqrt(maxf(1.0 - y * y, 0.0)))
			ball(0.045, blossom, Vector3(0, h * 0.72, 0) + out * Vector3(r * 1.02, r * 0.85, r * 1.02))


func pine(height: float, color: Color) -> void:
	cyl(0.09, 0.16, height * 0.3, Color("#77503a"), Vector3(0, height * 0.15, 0))
	for i: int in 5:
		var t: float = i / 5.0
		var radius: float = lerpf(height * 0.32, height * 0.1, t)
		var base: float = lerpf(height * 0.2, height * 0.78, t)
		add(ShapeFactory.loft([[base, radius, radius, radius], [base + height * 0.1, radius * 0.55, radius * 0.55, radius * 0.55],
				[base + height * 0.25, 0.015, 0.015, 0.015]], 32, 11, 0.13), paint(color.lightened(0.03 * i)))


func bush(width: float, color: Color) -> void:
	var r: float = width * 0.5
	clump(Vector3(0, r * 0.7, 0), r * 0.85, color)
	clump(Vector3(r * 0.55, r * 0.5, r * 0.2), r * 0.55, color.lightened(0.1))
	clump(Vector3(-r * 0.5, r * 0.5, -r * 0.15), r * 0.55, color.darkened(0.08))


func flowerbed(size: Vector2, color: Color) -> void:
	box(Vector3(size.x, 0.12, size.y), Color("#9a6a48"), Vector3(0, 0.06, 0), 0.03)
	box(Vector3(size.x - 0.1, 0.03, size.y - 0.1), Color("#4a342a"), Vector3(0, 0.125, 0), 0.01)
	var petals: Array[Color] = [color, Color("#f4f1e8"), Color("#e2a13c"), Color("#b45a8a")]
	for i: int in int(size.x * size.y * 34):
		var at := Vector3(random.randf_range(-0.42, 0.42) * size.x, 0.13, random.randf_range(-0.42, 0.42) * size.y)
		var tall: float = random.randf_range(0.08, 0.22)
		leaf("long", at, Vector3(random.randf() - 0.5, 1.4, random.randf() - 0.5), 0.16, green())
		leaf("round", at + Vector3(0, 0.03, 0), Vector3(random.randf() - 0.5, 0.3, random.randf() - 0.5), 0.09, green())
		if i % 3 != 2:
			ball(0.033, petals[(i * 7 + int(at.x * 10.0)) % 4], at + Vector3(0, tall, 0), 0.042)
			ball(0.012, Color("#7a4a20"), at + Vector3(0, tall + 0.022, 0))


## Toldo listrado: origem na parede, no alto; desce para a frente (+Z).
func awning(size: Vector3, color: Color, second: Color) -> void:
	var count: int = maxi(int(size.x / 0.22), 3)
	var width: float = size.x / count
	for i: int in count:
		var x: float = -size.x * 0.5 + (i + 0.5) * width
		var tone: Color = color if i % 2 == 0 else second
		box(Vector3(width, 0.03, size.z * 1.12), tone, Vector3(x, -size.y * 0.5, size.z * 0.5), 0.004,
				Vector3(atan2(size.y, size.z), 0, 0))
		box(Vector3(width, 0.13, 0.025), tone, Vector3(x, -size.y - 0.06, size.z), 0.01)
		cyl(width * 0.5, width * 0.5, 0.025, tone, Vector3(x, -size.y - 0.12, size.z), Vector3(PI * 0.5, 0, 0))


func sandwich_board(color: Color) -> void:
	for side: int in [-1, 1]:
		box(Vector3(0.5, 0.82, 0.035), color, Vector3(0, 0.4, side * 0.12), 0.012, Vector3(-side * 0.28, 0, 0))
		box(Vector3(0.4, 0.62, 0.01), Color("#33302e"), Vector3(0, 0.42, side * 0.142), 0.003, Vector3(-side * 0.28, 0, 0))
		for i: int in 5:
			box(Vector3(0.26 - (i % 3) * 0.05, 0.022, 0.004), Color("#efe9dc") if i else Color("#f2c14e"),
					Vector3(-0.01, 0.64 - i * 0.1, side * (0.085 + i * 0.028 + 0.01)), 0.002, Vector3(-side * 0.28, 0, 0))


func parasol(color: Color, second: Color) -> void:
	cyl(0.2, 0.24, 0.05, Color("#6a6460"), Vector3(0, 0.025, 0))
	pipe([Vector3.ZERO, Vector3(0, 2.25, 0)], 0.022, Color("#8a6a3a"))
	for i: int in 10:
		var a: float = TAU * i / 10.0
		var b: float = TAU * (i + 1) / 10.0
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var top := Vector3(0, 2.38, 0)
		var p := Vector3(sin(a) * 1.0, 2.02, cos(a) * 1.0)
		var q := Vector3(sin(b) * 1.0, 2.02, cos(b) * 1.0)
		for v: Vector3 in [top, q, p, p, q, q + Vector3(0, -0.11, 0), p, q + Vector3(0, -0.11, 0), p + Vector3(0, -0.11, 0)]:
			tool.add_vertex(v)
		tool.generate_normals()
		var material: StandardMaterial3D = ShapeFactory.material(color if i % 2 == 0 else second)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		tool.index()
		add(tool.commit(), material)
