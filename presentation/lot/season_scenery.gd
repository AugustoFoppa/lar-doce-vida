class_name SeasonScenery
extends RefCounted
## Enfeites que mostram a estação: árvores em volta do terreno, flores, folhas,
## neve e a decoração das datas especiais. Só visual.


static func create(lot: LotState, library: ContentLibrary, season: String, holiday: String) -> Node3D:
	var root := Node3D.new()
	root.name = "scenery"
	var data: Dictionary = library.configs["config.seasons"]["seasons"][season]
	var size := Vector2(lot.grid.size)
	var random := RandomNumberGenerator.new()
	random.seed = 77
	var spots: Array[Vector2] = []
	for i: int in 9:
		var x: float = i * size.x / 8.0
		spots.append(Vector2(x, -2.2 - random.randf() * 2.5))
		spots.append(Vector2(x * 1.3 - size.x * 0.15, size.y + 8.4 + random.randf() * 1.2))
	for i: int in 6:
		var y: float = i * size.y / 5.0
		spots.append(Vector2(-2.2 - random.randf() * 2.5, y))
		spots.append(Vector2(size.x + 2.2 + random.randf() * 2.5, y))
	# Segunda fileira, mais longe, para o horizonte não ficar pelado.
	for i: int in 22:
		var angle: float = i * TAU / 22.0 + 0.13
		var far := Vector2(cos(angle), sin(angle)) * Vector2(size.x * 0.5 + 15.0, size.y * 0.5 + 16.0) + size * 0.5
		if far.y < size.y - 0.5 or far.y > size.y + 9.0:
			spots.append(far)
	for i: int in spots.size():
		var tree: Node3D = _tree(season, data, i)
		tree.position = Vector3(spots[i].x, 0, spots[i].y)
		tree.scale = Vector3.ONE * random.randf_range(0.8, 1.15)
		tree.rotation.y = random.randf() * TAU
		root.add_child(tree)
	var rooms: RoomMap = RoomMap.compute(lot, library)
	var outdoor := func(point: Vector2) -> bool:
		var cell := Vector2i(floori(point.x), floori(point.y))
		return not lot.grid.in_bounds(cell) or (rooms.room_at(cell) == null and not lot.floors.has(cell))
	match season:
		"spring":
			for color: String in ["#f4a6b8", "#fff4e2", "#f2c14e", "#b59ad9"]:
				_scatter(root, random, size, outdoor, ShapeFactory.sphere(0.075, 0.09), Color(color), 80, 0.04)
		"summer":
			_scatter(root, random, size, outdoor, ShapeFactory.cylinder(0.0, 0.1, 0.18), Color("#5d9140"), 220, 0.07)
		"autumn":
			for color: String in ["#e07f2f", "#c8553d", "#e9b23c"]:
				_scatter(root, random, size, outdoor, ShapeFactory.cylinder(0.11, 0.11, 0.012), Color(color), 170, 0.012)
		"winter":
			_scatter(root, random, size, outdoor, ShapeFactory.sphere(0.32, 0.18), Color("#fbfdff"), 70, 0.0)
	if not holiday.is_empty():
		_holiday(root, holiday, size)
	return root


static func _scatter(root: Node3D, random: RandomNumberGenerator, size: Vector2, outdoor: Callable, mesh: Mesh,
		color: Color, count: int, height: float) -> void:
	var transforms: Array[Transform3D] = []
	for i: int in count:
		var point := Vector2(random.randf_range(-6.0, size.x + 6.0), random.randf_range(-6.0, size.y + 6.0))
		# Perto da casa o jardim é mais calmo: metade dos enfeites.
		var near: bool = Rect2(Vector2.ONE, size - Vector2.ONE * 2.0).has_point(point)
		if outdoor.call(point) and not (near and i % 2 == 0):
			var basis := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * random.randf_range(0.6, 1.2))
			transforms.append(Transform3D(basis, Vector3(point.x, height, point.y)))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i: int in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = ShapeFactory.material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


static func _part(parent: Node3D, mesh: Mesh, color: Color, at: Vector3, glow: float = 0.0) -> MeshInstance3D:
	var node := ShapeFactory.instance(mesh, color, at, glow)
	parent.add_child(node)
	return node


static func _tree(season: String, data: Dictionary, index: int) -> Node3D:
	var foliage := Color(str(data["foliage"]))
	if index % 3 == 0:
		var green := Color("#31603f") if season != "summer" else Color("#2c6036")
		var tree: Node3D = Props.create({"prop": "pine", "size": Vector3(1.8, 3.4, 1.8), "color": green, "seed": index})
		Props.merge(tree)
		if season == "winter":
			for i: int in 3:
				_part(tree, ShapeFactory.cylinder(0.0, 0.42 - i * 0.1, 0.4), Color("#f7f9fc"), Vector3(0, 1.45 + i * 0.75, 0))
		return tree
	if season == "winter":
		return _bare_tree()
	var shade: Color = foliage.lerp(Color("#e9b23c"), 0.5 if season == "autumn" and index % 2 == 0 else 0.0)
	var spec: Dictionary = {"prop": "tree", "size": Vector3(2.2, 3.1, 2.2), "color": shade, "seed": index % 4}
	if season == "spring" and index % 2 == 0:
		spec["color2"] = Color(str(data["blossom"]))
	var full: Node3D = Props.create(spec)
	Props.merge(full)
	return full


static func _bare_tree() -> Node3D:
	var tree := Node3D.new()
	_part(tree, ShapeFactory.cylinder(0.11, 0.17, 1.1), Color("#8a5a3c"), Vector3(0, 0.55, 0))
	# Galhos nus com um pouco de neve.
	for i: int in 4:
		var branch := _part(tree, ShapeFactory.cylinder(0.03, 0.07, 0.85), Color("#8a5a3c"), Vector3.ZERO)
		var angle: float = i * PI * 0.5 + 0.4
		branch.position = Vector3(cos(angle) * 0.22, 1.35, sin(angle) * 0.22)
		branch.rotation = Vector3(sin(angle) * 0.7, 0, -cos(angle) * 0.7)
		_part(tree, ShapeFactory.sphere(0.16, 0.14), Color("#f7f9fc"), Vector3(cos(angle) * 0.5, 1.7, sin(angle) * 0.5))
	return tree


## Na calçada da frente do terreno.
static func _holiday(root: Node3D, holiday: String, size: Vector2) -> void:
	var at := Vector3(size.x * 0.5, 0, size.y - 2.2)
	var group := Node3D.new()
	group.position = at
	root.add_child(group)
	match holiday:
		"flowers":
			for side: int in [-1, 1]:
				for i: int in 9:
					var angle: float = i * PI / 8.0
					_part(group, ShapeFactory.sphere(0.14), Color(["#f4a6b8", "#f2c14e", "#b59ad9"][i % 3]),
							Vector3(side * 2.0 + cos(angle) * 0.6, 0.6 + sin(angle) * 1.2, 0))
		"beach":
			for side: int in [-1, 1]:
				_part(group, ShapeFactory.cylinder(0.035, 0.035, 1.8), Color("#fff4e2"), Vector3(side * 2.4, 0.9, 0))
				_part(group, ShapeFactory.cylinder(0.05, 1.0, 0.4), Color("#e07a5f" if side < 0 else "#8ecae6"),
						Vector3(side * 2.4, 1.85, 0))
				_part(group, ShapeFactory.sphere(0.25), Color("#f2c14e"), Vector3(side * 1.5, 0.25, 0.2))
		"lanterns":
			for side: int in [-1, 1]:
				_part(group, ShapeFactory.cylinder(0.05, 0.05, 2.2), Color("#6f4e37"), Vector3(side * 3.2, 1.1, 0))
			for i: int in 9:
				var x: float = -3.2 + i * 0.8
				_part(group, ShapeFactory.sphere(0.17, 0.4), Color(["#e8913a", "#c8553d", "#f2c14e"][i % 3]),
						Vector3(x, 2.05 - sin(i * PI / 8.0) * 0.4, 0), 0.8)
		"junina":
			for side: int in [-1, 1]:
				_part(group, ShapeFactory.cylinder(0.05, 0.05, 2.5), Color("#8a5a3c"), Vector3(side * 3.6, 1.25, 0))
			for i: int in 17:
				var x: float = -3.4 + i * 0.425
				var y: float = 2.4 - sin(i * PI / 16.0) * 0.45
				var flag: MeshInstance3D = _part(group, ShapeFactory.cylinder(0.14, 0.0, 0.3),
						Color(["#c8553d", "#f2c14e", "#4f86c6", "#81b29a"][i % 4]), Vector3(x, y - 0.15, 0))
				flag.scale.z = 0.12
			# Fogueira de enfeite.
			for i: int in 4:
				var log_piece: MeshInstance3D = _part(group, ShapeFactory.cylinder(0.08, 0.08, 0.9), Color("#6f4e37"), Vector3(4.6, 0.1 + 0.07 * i, 0))
				log_piece.rotation = Vector3(PI * 0.5, i * PI * 0.25, 0)
			for i: int in 3:
				_part(group, ShapeFactory.cylinder(0.0, 0.26 - 0.07 * i, 0.6 + 0.2 * i), Color(["#e8913a", "#f2c14e", "#ffd23c"][i]),
						Vector3(4.6, 0.55 + 0.1 * i, 0), 1.0)
		"lights":
			group.position.x += 3.5
			for i: int in 3:
				_part(group, ShapeFactory.cylinder(0.0, 0.95 - i * 0.24, 0.85), Color("#2f7a4a"), Vector3(0, 0.7 + i * 0.55, 0))
			for i: int in 16:
				var height: float = 0.55 + i * 0.1
				var radius: float = maxf(0.75 - i * 0.043, 0.08)
				_part(group, ShapeFactory.sphere(0.07), Color(["#ffd23c", "#c8553d", "#8ecae6"][i % 3]),
						Vector3(cos(i * 2.2) * radius, height, sin(i * 2.2) * radius), 1.0)
			_part(group, ShapeFactory.sphere(0.14), Color("#ffd23c"), Vector3(0, 2.3, 0), 1.0)
			for i: int in 4:
				var angle: float = i * 1.5 + 0.5
				var box: Vector3 = Vector3(0.38, 0.28 + (i % 2) * 0.12, 0.38)
				var spot := Vector3(cos(angle) * 1.15, box.y * 0.5, sin(angle) * 0.8)
				_part(group, ShapeFactory.rounded_box(box, 0.04), Color(["#e07a5f", "#8ecae6", "#f4a6b8", "#81b29a"][i]), spot)
				_part(group, ShapeFactory.rounded_box(Vector3(0.08, box.y + 0.02, box.z + 0.02), 0.02), Color("#fff4e2"), spot)
