class_name LotView
extends Node3D
## Reflete um LotState: chão, pisos, grade, paredes baixas e objetos.

const GRID_COLOR := Color(1.0, 1.0, 1.0, 0.25)

var object_views: Dictionary[int, ObjectView] = {}
## O que está desenhado (para refazer quando o lote mudar).
var built_lot: LotState
var built_revision: int = -1


var wall_views: Dictionary[Vector3i, WallView] = {}
## Miniatura do mapa do bairro: sem o entorno nem a grade.
var maquette: bool = false
## Estação e data especial desenhadas (a cena preenche).
var season: String = "spring"
var holiday: String = ""

## Andar mostrado (0 ou 1) e se o telhado aparece (câmera longe).
var level: int = 0
var roof_visible: bool = false
## Força dos abajures e postes (0 = apagados).
var lamp_strength: float = 0.0
var lamps: Array[OmniLight3D] = []

var _walls_root: Node3D
var _upper_walls: Node3D
var _upper: Node3D
var _upper_grid: Node3D
var _grid: MeshInstance3D  ## grade do térreo: só nos modos de comprar e construir
var _roof: Node3D
var _lowered_key: String = ""
var _library: ContentLibrary
var _decor: Array = []  ## [aresta, nó] dos enfeites de parede


func build(lot: LotState, library: ContentLibrary) -> void:
	built_lot = lot
	built_revision = lot.revision
	_library = library
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	object_views.clear()
	wall_views.clear()
	lamps.clear()
	_lowered_key = ""
	var size := Vector2(lot.grid.size) * LotGrid.TILE_SIZE
	var look: Dictionary = library.configs["config.seasons"]["seasons"][season]
	_grid = null
	if maquette:
		_add_slab(Rect2(Vector2.ZERO, size), -0.06, 0.1, Color(str(look["grass"])))
	else:
		add_child(Surroundings.create(lot, library, look, season == "winter"))
		add_child(SeasonScenery.create(lot, library, season, holiday))
	_upper = Node3D.new()
	add_child(_upper)
	_add_floors(lot, library)
	if not maquette:
		_add_grid(lot.grid.size)
	_walls_root = Node3D.new()
	add_child(_walls_root)
	_upper_walls = Node3D.new()
	_upper.add_child(_upper_walls)
	for state: ObjectState in lot.objects.values():
		var view := ObjectView.create(library.objects[state.def_id], state,
				Color(str(look["foliage"])) if season in ["autumn", "winter"] else Color.TRANSPARENT)
		view.position = lot.grid.flat_to_view(view.position)
		(_upper if lot.grid.level_of(state.cell) == 1 else self as Node3D).add_child(view)
		object_views[state.uid] = view
		if "light" in library.objects[state.def_id].tags:
			_add_lamp(view, library.objects[state.def_id])
	_add_decor(lot)
	for edge: Vector3i in lot.fences:
		add_child(FenceView.create(edge, lot.fences[edge]))
	_add_upper_grid(lot, library)
	_roof = null
	set_view(level, roof_visible)


func set_lamps(strength: float) -> void:
	lamp_strength = strength
	var data: Dictionary = _lamp_data()
	var limit: int = int(data.get("max_active", 24))
	var order: Array[OmniLight3D] = lamps.filter(func(l: OmniLight3D) -> bool: return is_instance_valid(l))
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null and order.size() > limit:
		var from: Vector3 = camera.global_position
		order.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
			return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for i: int in order.size():
		var lamp: OmniLight3D = order[i]
		var state := lamp.get_meta(&"state", null) as ObjectState
		var on: bool = strength > 0.02 and i < limit and not bool(lamp.get_meta(&"off", false)) \
				and (state == null or state.lit)
		lamp.visible = on
		lamp.light_energy = strength * float(data.get("energy", 1.2))


func _lamp_data() -> Dictionary:
	return (_library.configs.get("config.art", {}) as Dictionary).get("lamp", {}) if _library != null else {}


## Uma luz quente no alto da peça mais alta.
func _add_lamp(view: ObjectView, def: ObjectDef) -> void:
	var top := Vector3.ZERO
	for part: Dictionary in def.parts:
		var at: Vector3 = part["pos"]
		if at.y > top.y:
			top = at
	var data: Dictionary = _lamp_data()
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(str(data.get("color", "#FFD9A0")))
	lamp.omni_range = float(data.get("range", 4.5)) * (1.0 if top.y < 2.0 else 1.4)
	lamp.omni_attenuation = 1.3
	lamp.position = top + Vector3(0, 0.15, 0.15)
	lamp.visible = lamp_strength > 0.02
	lamp.light_energy = lamp_strength * float(data.get("energy", 1.2))
	view.add_child(lamp)
	lamps.append(lamp)
	lamp.set_meta(&"state", built_lot.objects.get(view.uid))


## Escolhe o andar visível e liga o telhado.
func set_view(p_level: int, p_roof: bool) -> void:
	level = p_level
	roof_visible = p_roof
	if built_lot == null or _upper == null:
		return
	if _grid != null:
		_grid.visible = GameState.mode != GameState.Mode.LIVE
	_upper.visible = level == 1 or roof_visible
	_upper_grid.visible = level == 1 and not roof_visible and not maquette and GameState.mode != GameState.Mode.LIVE
	if roof_visible and _roof == null:
		_roof = RoofView.create(built_lot, _library)
		add_child(_roof)
	if _roof != null:
		_roof.visible = roof_visible


## Liga a animação dos objetos que alguém está usando.
func set_active_objects(uids: Dictionary[int, bool]) -> void:
	for uid: int in object_views:
		object_views[uid].set_active(uids.has(uid))


## Este objeto aparece na tela?
func is_shown(uid: int) -> bool:
	var view: ObjectView = object_views.get(uid)
	return view != null and view.visible and (view.get_parent() != _upper or _upper.visible)


func is_wall_shown(edge: Vector3i) -> bool:
	return wall_views.has(edge) and (built_lot.grid.level_of(Vector2i(edge.x, edge.y)) == 0 or _upper.visible)


## Enfeites do lote. Os presos a uma parede ("edge") somem quando ela é cortada.
func _add_decor(lot: LotState) -> void:
	_decor.clear()
	for entry: Variant in lot.decor:
		var data: Dictionary = entry
		var at: Array = data.get("pos", [0, 0, 0])
		var size: Array = data.get("size", [0.3, 0.3, 0.3])
		var spec: Dictionary = {"prop": data.get("prop", ""), "seed": int(data.get("seed", 1)),
				"size": Vector3(size[0], size[1], size[2]), "style": str(data.get("style", "linen")),
				"color": Color(str(data.get("color", "#a87a52"))), "color2": Color(str(data.get("color2", "#f1e6cf")))}
		var node := Node3D.new()
		MeshCache.fill("decor:%s" % var_to_str(spec), node, func() -> void:
			var made: Node3D = Props.create(spec)
			Props.merge(made)
			for child: Node in made.get_children():
				made.remove_child(child)
				node.add_child(child)
			made.free())
		var flat := Vector3(at[0], at[1], at[2])
		node.position = lot.grid.flat_to_view(flat)
		node.rotation.y = deg_to_rad(float(data.get("rot", 0.0)))
		(_upper if lot.grid.level_of_point(Vector2(flat.x, flat.z)) == 1 else self as Node3D).add_child(node)
		if data.has("edge"):
			var edge: Array = data["edge"]
			_decor.append([Vector3i(int(edge[0]), int(edge[1]), int(edge[2])), node])


## Onde dá para construir no 1º andar (em cima dos cômodos).
func _add_upper_grid(lot: LotState, library: ContentLibrary) -> void:
	_upper_grid = Node3D.new()
	_upper.add_child(_upper_grid)
	if maquette:
		return
	var rooms: RoomMap = RoomMap.compute(lot, library)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 0.94
	for cell: Vector2i in lot.grid.cells(0):
		if rooms.is_indoor(cell) and not lot.floors.has(lot.grid.to_level(cell, 1)):
			var node: MeshInstance3D = ShapeFactory.instance(plane, Color(1, 1, 1, 0.22),
					Vector3(cell.x + 0.5, LotGrid.FLOOR_HEIGHT, cell.y + 0.5))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_upper_grid.add_child(node)


## Redesenha as paredes se mudou quais devem ficar baixas.
## `lowered` = conjunto de arestas baixas.
func show_walls(lowered: Dictionary[Vector3i, bool]) -> void:
	var lot: LotState = built_lot
	var key: String = str(lowered.keys())
	if key == _lowered_key and not wall_views.is_empty():
		return
	_lowered_key = key
	for root: Node3D in [_walls_root, _upper_walls]:
		for child: Node in root.get_children():
			root.remove_child(child)
			child.queue_free()
	wall_views.clear()
	var rooms: RoomMap = RoomMap.compute(lot, _library)
	## vértice -> altura do pilar; só onde há canto, junção ou ponta
	var posts: Dictionary[Vector2i, float] = {}
	var directions: Dictionary[Vector2i, int] = {}  ## bit 1 = horizontal, bit 2 = vertical
	var touching: Dictionary[Vector2i, int] = {}
	for edge: Vector3i in lot.walls:
		var height: float = WallView.CUT_HEIGHT if lowered.has(edge) else WallView.FULL_HEIGHT
		var paints: Array[BuildDef] = [_library.paints[lot.walls[edge][LotEdges.SIDE_A]],
				_library.paints[lot.walls[edge][LotEdges.SIDE_B]]]
		var opening: BuildDef = _library.openings.get(lot.openings.get(edge, ""))
		var view := WallView.create(edge, height, paints, opening, _outdoor_sides(rooms, edge))
		view.position = lot.grid.flat_to_view(view.position)
		(_upper_walls if lot.grid.level_of(Vector2i(edge.x, edge.y)) == 1 else _walls_root).add_child(view)
		wall_views[edge] = view
		var start := Vector2i(edge.x, edge.y)
		var end: Vector2i = start + (Vector2i(1, 0) if edge.z == LotEdges.HORIZONTAL else Vector2i(0, 1))
		for vertex: Vector2i in [start, end]:
			posts[vertex] = maxf(posts.get(vertex, 0.0), height)
			directions[vertex] = directions.get(vertex, 0) | (1 << edge.z)
			touching[vertex] = touching.get(vertex, 0) + 1
	for vertex: Vector2i in posts:
		if touching[vertex] == 2 and directions[vertex] != 3:
			continue  # trecho reto: sem pilar
		var box := BoxMesh.new()
		box.size = Vector3(WallView.THICKNESS + 0.02, posts[vertex] + 0.035, WallView.THICKNESS + 0.02)
		var at: Vector3 = lot.grid.flat_to_view(Vector3(vertex.x, box.size.y * 0.5, vertex.y))
		(_upper_walls if vertex.y >= lot.grid.size.y + 1 else _walls_root).add_child(
				ShapeFactory.instance(box, WallView.CORE, at))
		var cap := BoxMesh.new()
		cap.size = Vector3(WallView.THICKNESS + 0.05, 0.045, WallView.THICKNESS + 0.05)
		(_upper_walls if vertex.y >= lot.grid.size.y + 1 else _walls_root).add_child(
				ShapeFactory.instance(cap, WallView.TRIM, at + Vector3(0, box.size.y * 0.5 + 0.012, 0)))
	for item: Array in _decor:
		(item[1] as Node3D).visible = lot.walls.has(item[0]) and not lowered.has(item[0])
	# Quadros somem junto com a parede que os segura.
	for uid: int in object_views:
		var state: ObjectState = lot.objects[uid]
		if _library.objects[state.def_id].on_wall:
			var behind: Vector2i = state.cell + LotEditor.behind(state.rotation)
			object_views[uid].visible = not lowered.has(LotEdges.between(state.cell, behind))


## [lado "a" é área aberta?, lado "b"?]
func _outdoor_sides(rooms: RoomMap, edge: Vector3i) -> Array[bool]:
	var cell := Vector2i(edge.x, edge.y)
	var before: Vector2i = cell + (Vector2i(0, -1) if edge.z == LotEdges.HORIZONTAL else Vector2i(-1, 0))
	return [not rooms.is_indoor(before), not rooms.is_indoor(cell)]


## Portas abrem quando alguém chega perto e fecham depois.
func update_doors(points: Array[Vector3], delta: float) -> void:
	for view: WallView in wall_views.values():
		if not view.has_door():
			continue
		var near: bool = false
		for point: Vector3 in points:
			if absf(point.y - view.position.y) < 1.5 \
					and Vector2(point.x - view.position.x, point.z - view.position.z).length() < 1.05:
				near = true
				break
		if near and not bool(view.get_meta(&"near", false)):
			AudioManager.play("door")
		view.set_meta(&"near", near)
		view.swing(near, delta)


func _add_floors(lot: LotState, library: ContentLibrary) -> void:
	var by_floor: Dictionary[String, Array] = {}
	var upper: Dictionary[String, Array] = {}
	for cell: Vector2i in lot.floors:
		var table: Dictionary[String, Array] = by_floor
		if lot.grid.level_of(cell) == 1:
			# O vão da escada não ganha piso.
			var occupant: ObjectState = lot.objects.get(lot.grid.occupant(cell))
			if occupant != null and occupant.stairs:
				continue
			table = upper
		if not table.has(lot.floors[cell]):
			table[lot.floors[cell]] = []
		table[lot.floors[cell]].append(cell)
	# Laje por baixo do piso do 1º andar.
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 0.18, 1.0)
	for id: String in upper:
		for cell: Vector2i in upper[id]:
			_upper.add_child(ShapeFactory.instance(slab, Color("#e4d6bd"),
					lot.grid.flat_to_view(Vector3(cell.x + 0.5, -0.095, cell.y + 0.5))))
		_add_floor_tiles(_upper, lot, library.floors[id], upper[id])
	for id: String in by_floor:
		_add_floor_tiles(self, lot, library.floors[id], by_floor[id])


func _add_floor_tiles(parent: Node3D, lot: LotState, def: BuildDef, cells: Array) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * LotGrid.TILE_SIZE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = plane
	multimesh.instance_count = cells.size()
	for i: int in cells.size():
		var cell: Vector2i = cells[i]
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY,
				lot.grid.flat_to_view(Vector3(cell.x + 0.5, 0.004, cell.y + 0.5))))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = SurfaceMaterials.of(def)
	parent.add_child(node)
	if def.pattern == "water":
		(node.material_override as StandardMaterial3D).roughness = 0.12
		_add_coping(parent, lot, cells)


## Borda de pedra em volta da piscina.
func _add_coping(parent: Node3D, lot: LotState, cells: Array) -> void:
	var stone := Color("#E9E1D0")
	for cell: Vector2i in cells:
		for step: Vector2i in PathGrid.DIRECTIONS:
			if lot.is_water(cell + step):
				continue
			var center := Vector3(cell.x + 0.5 + step.x * 0.5, 0.045, cell.y + 0.5 + step.y * 0.5)
			var size := Vector3(0.2, 0.09, 1.2) if step.x != 0 else Vector3(1.2, 0.09, 0.2)
			parent.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(size, 0.035), stone, center))
			# Azulejo mais escuro na parede de dentro, para dar fundo.
			var inner := Vector3(0.05, 0.012, 1.0) if step.x != 0 else Vector3(1.0, 0.012, 0.05)
			parent.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(inner, 0.004), Color("#2F7F9E"),
					center - Vector3(step.x, 0, step.y) * 0.125 + Vector3(0, -0.035, 0)))


func _add_slab(rect: Rect2, center_y: float, thickness: float, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, thickness, rect.size.y)
	var center: Vector2 = rect.get_center()
	add_child(ShapeFactory.instance(box, color, Vector3(center.x, center_y, center.y)))


func _add_grid(cells: Vector2i) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for x: int in cells.x + 1:
		mesh.surface_add_vertex(Vector3(x, 0.012, 0))
		mesh.surface_add_vertex(Vector3(x, 0.012, cells.y))
	for z: int in cells.y + 1:
		mesh.surface_add_vertex(Vector3(0, 0.012, z))
		mesh.surface_add_vertex(Vector3(cells.x, 0.012, z))
	mesh.surface_end()
	var material := StandardMaterial3D.new()
	material.albedo_color = GRID_COLOR
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_grid = node
