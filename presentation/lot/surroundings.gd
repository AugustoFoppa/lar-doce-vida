class_name Surroundings
extends RefCounted
## Chão com grama viva e o entorno do lote: calçada, rua, cerca viva, árvores,
## arbustos, postes e as casas vizinhas. Só visual.

const HOUSE_WALLS: Array[String] = ["#F2BD9A", "#A9D3E6", "#F2CC8F", "#A8C9B4", "#EEB4BD", "#EDE3CF"]
const HOUSE_ROOFS: Array[String] = ["#C8714D", "#4F749C", "#8E3B46", "#5E8B62", "#57575F"]

static var _grounds: Dictionary[String, StandardMaterial3D] = {}


## Material de grama com manchas suaves (ruído), sem emendas nem grade.
static func ground_material(base: Color, dark: Color) -> StandardMaterial3D:
	var key: String = base.to_html() + dark.to_html()
	if not _grounds.has(key):
		var noise := FastNoiseLite.new()
		noise.seed = 11
		noise.frequency = 0.022
		noise.fractal_octaves = 3
		var fine := FastNoiseLite.new()
		fine.seed = 5
		fine.frequency = 0.3
		var source: Image = noise.get_seamless_image(256, 256)
		var grain: Image = fine.get_seamless_image(256, 256)
		var light: Color = base.lightened(0.07)
		var image := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
		for y: int in 256:
			for x: int in 256:
				var v: float = source.get_pixel(x, y).r
				var color: Color = base.lerp(dark, smoothstep(0.52, 0.7, v))
				color = color.lerp(light, smoothstep(0.45, 0.28, v))
				color = color.darkened((grain.get_pixel(x, y).r - 0.5) * 0.09)
				image.set_pixel(x, y, color)
		image.generate_mipmaps()
		var material := StandardMaterial3D.new()
		material.albedo_texture = ImageTexture.create_from_image(image)
		material.roughness = 1.0
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE / 14.0
		_grounds[key] = material
	return _grounds[key]


static func create(lot: LotState, library: ContentLibrary, look: Dictionary, winter: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "surroundings"
	var size := Vector2(lot.grid.size)
	var ground := PlaneMesh.new()
	ground.size = Vector2(300, 300)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = ground
	floor_node.material_override = ground_material(Color(str(look["grass"])), Color(str(look["grass_alt"])))
	floor_node.position = Vector3(size.x * 0.5, -0.012, size.y * 0.5)
	root.add_child(floor_node)
	var random := RandomNumberGenerator.new()
	random.seed = 1207
	_street(root, size, winter)
	_tufts(root, lot, library, random, Color(str(look["grass_alt"])).darkened(0.08))
	var foliage := Color(str(look["foliage"]))
	_hedge(root, size, foliage.darkened(0.12), random)
	_bushes(root, size, foliage, random)
	_hills(root, size, winter)
	_houses(root, size, random, winter)
	return root


static func _box(root: Node3D, size: Vector3, color: Color, at: Vector3, radius: float = 0.0, glow: float = 0.0) -> MeshInstance3D:
	var node: MeshInstance3D = ShapeFactory.instance(ShapeFactory.rounded_box(size, radius), color, at, glow)
	root.add_child(node)
	return node


static func _paint(def_color: String, second: String, pattern: String, key: String) -> StandardMaterial3D:
	var def := BuildDef.new()
	def.id = key + def_color
	def.color = Color(def_color)
	def.color2 = Color(second)
	def.pattern = pattern
	return SurfaceMaterials.of(def)


static func _street(root: Node3D, size: Vector2, winter: bool) -> void:
	var walk := Color("#C4B49A") if not winter else Color("#E6E9EE")
	var middle: float = size.x * 0.5
	var cobble: StandardMaterial3D = _paint("#" + walk.to_html(false), "#8E8272", "cobble", "walk")
	for z: float in [size.y + 1.0, size.y + 7.0]:
		_box(root, Vector3(300, 0.06, 1.5), walk, Vector3(middle, 0.0, z)).material_override = cobble
	_box(root, Vector3(300, 0.02, 4.5), Color("#6C6872"), Vector3(middle, -0.002, size.y + 4.0))
	for z: float in [size.y + 1.8, size.y + 6.2]:
		_box(root, Vector3(300, 0.1, 0.16), walk.lightened(0.18), Vector3(middle, 0.02, z))
	for i: int in range(-24, 25):
		_box(root, Vector3(1.1, 0.012, 0.14), Color("#D9B36A"), Vector3(middle + i * 2.6, 0.014, size.y + 4.0))
	for x: float in [-5.0, size.x * 0.5 - 5.5, size.x + 5.0]:
		var at := Vector3(x, 0, size.y + 1.5)
		root.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.05, 0.07, 2.6), Color("#3f4a48"), at + Vector3(0, 1.3, 0)))
		_box(root, Vector3(0.3, 0.08, 0.3), Color("#3f4a48"), at + Vector3(0, 2.62, 0), 0.03)
		root.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.12), Color("#FFE6AD"), at + Vector3(0, 2.48, 0), 0.6))


## Capim alto em tufos e florzinhas, só onde não há piso.
static func _tufts(root: Node3D, lot: LotState, library: ContentLibrary, random: RandomNumberGenerator, color: Color) -> void:
	var size := Vector2(lot.grid.size)
	var rooms: RoomMap = RoomMap.compute(lot, library)
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 9:
		var a: float = i * 2.39996
		var base := Vector3(cos(a), 0, sin(a)) * 0.07
		var side := Vector3(-sin(a), 0, cos(a)) * 0.018
		var tip: Vector3 = base * 2.3 + Vector3(0, 0.13 + (i % 3) * 0.05, 0)
		for p: Vector3 in [base - side, base + side, tip]:
			blades.set_normal(Vector3.UP)
			blades.add_vertex(p)
	var tuft: ArrayMesh = blades.commit()
	var dark: Array[Transform3D] = []
	var light: Array[Transform3D] = []
	var bloom: Array[Array] = [[], [], []]
	for i: int in 3400:
		var point := Vector2(random.randf_range(-13.0, size.x + 13.0), random.randf_range(-13.0, size.y + 0.1))
		var cell := Vector2i(floori(point.x), floori(point.y))
		if lot.grid.in_bounds(cell) and (rooms.is_indoor(cell) or lot.floors.has(cell)):
			continue
		var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(0.6, 1.35))
		(dark if i % 3 else light).append(Transform3D(basis, Vector3(point.x, 0, point.y)))
		if i % 17 == 0:
			for k: int in 4:
				var at := Vector3(point.x + random.randf_range(-0.22, 0.22), random.randf_range(0.09, 0.2),
						point.y + random.randf_range(-0.2, 0.2))
				(bloom[i % 3] as Array).append(Transform3D(Basis.IDENTITY, at))
	for pair: Array in [[dark, color.lightened(0.04)], [light, color.lightened(0.2)]]:
		var list: Array[Transform3D] = []
		list.assign(pair[0])
		_multimesh(root, tuft, pair[1], list, false)
		var last := root.get_child(root.get_child_count() - 1) as MultiMeshInstance3D
		var material: StandardMaterial3D = ShapeFactory.material(pair[1])
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		last.material_override = material
	for i: int in 3:
		var list: Array[Transform3D] = []
		list.assign(bloom[i])
		_multimesh(root, ShapeFactory.sphere(0.035, 0.04), [Color("#f4f1e8"), Color("#e2a13c"), Color("#c8607a")][i], list, false)


static func _multimesh(root: Node3D, mesh: Mesh, color: Color, transforms: Array[Transform3D], shadows: bool) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i: int in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = ShapeFactory.material(color)
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


## Cerca viva aparada no fundo e nos lados do terreno.
static func _hedge(root: Node3D, size: Vector2, color: Color, random: RandomNumberGenerator) -> void:
	var runs: Array[Rect2] = [Rect2(Vector2(-0.8, -0.8), Vector2(size.x + 1.6, 0.42)),
		Rect2(Vector2(-0.8, -0.38), Vector2(0.42, size.y + 0.2)), Rect2(Vector2(size.x + 0.38, -0.38), Vector2(0.42, size.y + 0.2))]
	var leaves: Array[Transform3D] = []
	for run: Rect2 in runs:
		var along_x: bool = run.size.x > run.size.y
		var length: float = run.size.x if along_x else run.size.y
		var pieces: int = ceili(length / 2.4)
		for i: int in pieces:
			var part: float = length / pieces
			var center: Vector2 = run.position + (Vector2((i + 0.5) * part, run.size.y * 0.5) if along_x
					else Vector2(run.size.x * 0.5, (i + 0.5) * part))
			var box_size := Vector3(part - 0.04, 0.5, 0.42) if along_x else Vector3(0.42, 0.5, part - 0.04)
			_box(root, box_size, color.darkened(0.04 * (i % 2)), Vector3(center.x, 0.24, center.y), 0.18)
			for leaf: int in 7:
				var offset: float = random.randf_range(-part * 0.45, part * 0.45)
				var at := Vector3(center.x + (offset if along_x else random.randf_range(-0.12, 0.12)), 0.46,
						center.y + (random.randf_range(-0.12, 0.12) if along_x else offset))
				leaves.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * random.randf_range(0.7, 1.2)), at))
	_multimesh(root, ShapeFactory.sphere(0.1, 0.15), color.lightened(0.1), leaves, false)


static func _bushes(root: Node3D, size: Vector2, color: Color, random: RandomNumberGenerator) -> void:
	for i: int in 46:
		var point := Vector2(random.randf_range(-15.0, size.x + 15.0), random.randf_range(-15.0, size.y))
		if Rect2(Vector2(-1.6, -1.6), size + Vector2(3.2, 3.2)).has_point(point):
			continue
		var bush: Node3D = Props.create({"prop": "bush", "size": Vector3.ONE * random.randf_range(0.8, 1.5),
				"color": color, "seed": i % 3})
		Props.merge(bush)
		bush.position = Vector3(point.x, 0, point.y)
		root.add_child(bush)


## Morros distantes, azulados pela neblina.
static func _hills(root: Node3D, size: Vector2, winter: bool) -> void:
	var centre := Vector3(size.x * 0.5, 0, size.y * 0.5)
	for i: int in 14:
		var a: float = TAU * i / 14.0 + 0.2
		var far: float = 66.0 + (i * 17) % 22
		var tone := Color("#6f9a74") if i % 2 else Color("#7ea58a")
		var hill: MeshInstance3D = ShapeFactory.instance(ShapeFactory.sphere(1.0, 2.0),
				Color("#dfe6ee") if winter else tone, centre + Vector3(cos(a) * far, -1.5, sin(a) * far))
		hill.scale = Vector3(22.0 + (i * 7) % 12, 7.0 + (i * 5) % 8, 22.0 + (i * 3) % 10)
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(hill)


static func _houses(root: Node3D, size: Vector2, random: RandomNumberGenerator, winter: bool) -> void:
	var spots: Array[Vector3] = [
		Vector3(-3.0, 0, -10.0), Vector3(size.x * 0.5 + 1.0, 0, -11.0), Vector3(size.x + 8.0, 0, -9.0),
		Vector3(-11.0, PI * 0.5, size.y * 0.45), Vector3(size.x + 11.0, -PI * 0.5, size.y * 0.4),
		Vector3(0.0, PI, size.y + 12.5), Vector3(size.x, PI, size.y + 12.5),
	]
	for i: int in spots.size():
		var house: Node3D = _house(i, random.randf_range(4.8, 6.4), random.randf_range(3.0, 4.2), winter)
		house.position = Vector3(spots[i].x, 0, spots[i].z)
		house.rotation.y = spots[i].y
		root.add_child(house)


## Sobradinho com telha, chaminé, venezianas, floreiras e, às vezes, toldo.
static func _house(index: int, width: float, tall: float, winter: bool) -> Node3D:
	var house := Node3D.new()
	var wall: String = ["#C98A5E", "#7FA0B4", "#D9AE62", "#8FA583", "#C47F78", "#D9C7A0"][(index * 5 + 1) % 6]
	var roof_color: String = ["#B9693A", "#4F6478", "#8A3A34", "#5E7A55", "#6A5A5A"][(index * 3) % 5]
	if winter:
		roof_color = "#DCE3EA"
	var shutter := Color(["#2F4668", "#72885A", "#8A3A34"][index % 3])
	var trim := Color("#F1E9DA")
	var bricks: bool = index % 3 == 2
	_box(house, Vector3(width, tall, 4.0), Color(wall), Vector3(0, tall * 0.5, 0), 0.04).material_override = \
			_paint(wall, "#CDB8A0" if bricks else wall, "brick" if bricks else "plain", "house")
	_box(house, Vector3(width + 0.12, 0.35, 4.12), Color("#9a8a74"), Vector3(0, 0.17, 0), 0.03).material_override = \
			_paint("#A8977E", "#6E6254", "cobble", "base")
	_box(house, Vector3(width + 0.14, 0.12, 4.14), trim, Vector3(0, tall, 0), 0.02)
	# Telhado de duas águas, com empena na parede.
	var rise: float = 1.7
	var gable := PrismMesh.new()
	gable.size = Vector3(4.0, rise - 0.1, width - 0.02)
	var front: MeshInstance3D = ShapeFactory.instance(gable, Color(wall), Vector3(0, tall + (rise - 0.1) * 0.5, 0))
	front.rotation.y = PI * 0.5
	house.add_child(front)
	var tiles: StandardMaterial3D = _paint(roof_color, "#" + Color(roof_color).darkened(0.35).to_html(false), "brick", "roof")
	var slope: float = Vector2(2.35, rise).length()
	for side: float in [-1.0, 1.0]:
		var slab := _box(house, Vector3(width + 0.5, 0.12, slope), Color(roof_color), Vector3(0, tall + rise * 0.5, side * 1.13), 0.02)
		slab.rotation.x = side * atan2(rise, 2.35)
		slab.material_override = tiles
	_box(house, Vector3(width + 0.52, 0.13, 0.2), Color(roof_color).darkened(0.25), Vector3(0, tall + rise + 0.02, 0), 0.05)
	_box(house, Vector3(0.45, 1.3, 0.45), Color("#98584C"), Vector3(width * 0.28, tall + rise, -0.5), 0.03).material_override = \
			_paint("#98584C", "#CDB8A0", "brick", "chimney")
	_box(house, Vector3(0.56, 0.12, 0.56), Color("#C9B59A"), Vector3(width * 0.28, tall + rise + 0.68, -0.5), 0.02)
	# Porta com moldura, degrau e, às vezes, toldo listrado.
	_box(house, Vector3(1.14, 2.02, 0.08), trim, Vector3(0, 1.0, 2.0), 0.03)
	_box(house, Vector3(0.9, 1.86, 0.1), shutter, Vector3(0, 0.93, 2.02), 0.03)
	for y: float in [0.55, 1.35]:
		_box(house, Vector3(0.6, 0.55, 0.04), shutter.lightened(0.12), Vector3(0, y, 2.08), 0.02)
	_box(house, Vector3(1.4, 0.14, 0.45), Color("#C4B49A"), Vector3(0, 0.07, 2.25), 0.03)
	if index % 2 == 0:
		var awning: Node3D = Props.create({"prop": "awning", "size": Vector3(1.6, 0.35, 0.7), "color": shutter, "color2": trim})
		Props.merge(awning)
		awning.position = Vector3(0, 2.5, 2.02)
		house.add_child(awning)
	var levels: Array[float] = [1.45]
	if tall > 3.4:
		levels.append(2.95)
	for y: float in levels:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * width * 0.31, y, 2.0)
			_box(house, Vector3(0.96, 1.08, 0.06), trim, at, 0.02)
			var pane: MeshInstance3D = _box(house, Vector3(0.8, 0.92, 0.07), Color("#6f98a4"), at + Vector3(0, 0, 0.012))
			pane.material_override = WallView.house_window_material()
			_box(house, Vector3(0.05, 0.92, 0.03), trim, at + Vector3(0, 0, 0.055))
			_box(house, Vector3(0.8, 0.05, 0.03), trim, at + Vector3(0, 0.12, 0.055))
			_box(house, Vector3(1.08, 0.09, 0.18), trim, at + Vector3(0, -0.57, 0.06), 0.02)
			for flap: float in [-1.0, 1.0]:
				_box(house, Vector3(0.3, 1.04, 0.06), shutter, at + Vector3(flap * 0.66, 0, 0.02), 0.015)
				for slat: int in 6:
					_box(house, Vector3(0.22, 0.035, 0.03), shutter.darkened(0.2), at + Vector3(flap * 0.66, -0.38 + slat * 0.15, 0.055))
			if y < 2.0:
				var box_of_flowers: Node3D = Props.create({"prop": "flowerbed", "size": Vector3(0.9, 0.2, 0.22),
						"color": Color("#c9453c"), "seed": index * 3 + int(side)})
				Props.merge(box_of_flowers)
				box_of_flowers.position = at + Vector3(0, -0.66, 0.17)
				house.add_child(box_of_flowers)
	return house
