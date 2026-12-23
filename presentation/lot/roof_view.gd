class_name RoofView
extends Node3D
## O telhado automático desenhado a partir de RoofShape.


static func create(lot: LotState, library: ContentLibrary) -> RoofView:
	var view := RoofView.new()
	var build: Dictionary = library.configs.get("config.build", {})
	var color := Color("#c8664a")
	for entry: Variant in build.get("roof_colors", []) as Array:
		if str((entry as Array)[0]) == str(lot.roof.get("color", "")):
			color = Color(str((entry as Array)[2]))
	var rooms: RoomMap = RoomMap.compute(lot, library)
	var levels: Array[Array] = RoofShape.covered_cells(lot, rooms)
	for level: int in levels.size():
		var cells: Array[Vector2i] = []
		cells.assign(levels[level])
		if not cells.is_empty():
			view._add(cells, str(lot.roof.get("type", "gable")), color, level, build)
	return view


func _add(cells: Array[Vector2i], type: String, color: Color, level: int, build: Dictionary) -> void:
	var base: float = WallView.FULL_HEIGHT + level * LotGrid.FLOOR_HEIGHT + 0.05
	var slope: float = float(build.get("roof_slope", 0.55))
	var max_height: float = float(build.get("roof_max_height", 2.2))
	var triangles: PackedVector3Array = RoofShape.triangles(cells, type, slope, max_height)
	_mesh(triangles, color, base)
	_tile(color)
	var kind: String = RoofShape.resolve(cells, type)
	var covered: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		covered[cell] = true
	# Empenas (triângulos das pontas) e beiral.
	var gables := PackedVector3Array()
	var eaves := PackedVector3Array()
	for piece: Array in RoofShape.boundary(cells):
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var top_a := Vector3(a.x, RoofShape.height(covered, a, kind, slope, max_height), a.y)
		var top_b := Vector3(b.x, RoofShape.height(covered, b, kind, slope, max_height), b.y)
		var low_a := Vector3(a.x, -0.14, a.y)
		var low_b := Vector3(b.x, -0.14, b.y)
		var target: PackedVector3Array = gables if maxf(top_a.y, top_b.y) > 0.2 else eaves
		target.append_array([low_a, top_a, top_b, low_a, top_b, low_b])
		if maxf(top_a.y, top_b.y) > 0.2:
			gables = target
		else:
			eaves = target
	_mesh(gables, Color("#efe4d2"), base)
	_mesh(eaves, color.darkened(0.25), base)


## Textura de telha nas águas (a última malha criada).
func _tile(color: Color) -> void:
	var node := get_child(get_child_count() - 1) as MeshInstance3D
	var material := node.material_override as StandardMaterial3D
	var def := BuildDef.new()
	def.id = "roof_tile"
	def.color = Color(0.92, 0.92, 0.92)
	def.color2 = Color(0.55, 0.55, 0.55)
	def.pattern = "brick"
	material.albedo_texture = SurfaceMaterials.of(def).albedo_texture
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.5


func _mesh(points: PackedVector3Array, color: Color, base: float) -> void:
	if points.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(0, points.size(), 3):
		var normal: Vector3 = (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		if normal.y < 0.0:
			normal = -normal
		# Cada água com um tom um pouco diferente, para o volume aparecer.
		var shade: float = 1.0 - 0.12 * absf(normal.x) + 0.04 * maxf(normal.z, 0.0)
		for k: int in 3:
			tool.set_color(Color(color.r * shade, color.g * shade, color.b * shade))
			tool.set_normal(normal)
			tool.add_vertex(points[i + k] + Vector3(0, base, 0))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	add_child(node)
