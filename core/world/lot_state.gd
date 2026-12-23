class_name LotState
extends RefCounted
## Estado de um lote: tamanho, pisos, paredes e objetos. Sem nós.
## Pisos e paredes são dados simples por enquanto; o M4 (construção) os evolui.

var uid: int = 1
var def_id: String
var name: String
var grid := LotGrid.new()
## célula -> id de piso (data/floors)
var floors: Dictionary[Vector2i, String] = {}
## aresta (ver LotEdges) -> {"a": pintura, "b": pintura}
var walls: Dictionary[Vector3i, Dictionary] = {}
## aresta com parede -> id de porta/janela (data/openings)
var openings: Dictionary[Vector3i, String] = {}
## aresta -> estilo de cerca (FENCES) ou "gate"
var fences: Dictionary[Vector3i, String] = {}
## Telhado automático sobre os cômodos do último andar.
var roof: Dictionary = {"type": "gable", "color": "clay"}
var objects: Dictionary[int, ObjectState] = {}
## Enfeites só visuais dos lotes prontos (ver presentation/objects/props.gd).
var decor: Array = []
## Muda quando algo que afeta caminhos muda (objetos, paredes).
var revision: int = 0

const POOL := "floor.pool"
const FENCES: Array[String] = ["fence", "fence_rustic", "fence_iron", "hedge"]


## Célula de piscina: não se anda nem se põe móvel.
func is_water(cell: Vector2i) -> bool:
	return floors.get(cell, "") == POOL


## Coloca um objeto; devolve null se não couber.
func place_object(def: ObjectDef, object_uid: int, cell: Vector2i, rotation: int = 0) -> ObjectState:
	var cells: Array[Vector2i] = LotGrid.footprint_cells(cell, def.footprint, rotation)
	var stairs: bool = "stairs" in def.tags
	if stairs:
		# O vão da escada também fica ocupado no andar de cima.
		for c: Vector2i in cells.duplicate():
			cells.append(grid.to_level(c, 1))
	if def.blocks:
		if not grid.can_place(cells):
			return null
	elif not cells.all(func(c: Vector2i) -> bool: return grid.in_bounds(c)):
		return null
	var state := ObjectState.new()
	state.uid = object_uid
	state.def_id = def.id
	state.cell = cell
	state.rotation = posmod(rotation, 4)
	state.footprint = def.footprint
	state.blocks = def.blocks
	state.stairs = stairs
	if def.blocks:
		grid.occupy(cells, object_uid)
	objects[object_uid] = state
	revision += 1
	return state


func remove_object(object_uid: int) -> bool:
	grid.release(object_uid)
	revision += 1
	return objects.erase(object_uid)


## Primeiro objeto (em ordem de colocação) com a definição dada, ou null.
func find_object(object_def_id: String) -> ObjectState:
	for state: ObjectState in objects.values():
		if state.def_id == object_def_id:
			return state
	return null


func to_dict() -> Dictionary:
	var object_list: Array = []
	for state: ObjectState in objects.values():
		object_list.append(state.to_dict())
	# Mesmo formato dos templates, em ordem fixa (salvar de novo dá o mesmo texto).
	var floor_list: Array = []
	var cells: Array = floors.keys()
	cells.sort()
	for cell: Vector2i in cells:
		floor_list.append({"rect": [cell.x, cell.y, 1, 1], "floor": floors[cell]})
	var wall_list: Array = []
	var opening_list: Array = []
	var edges: Array = walls.keys()
	edges.sort()
	for edge: Vector3i in edges:
		var end := Vector2i(edge.x + 1, edge.y) if edge.z == LotEdges.HORIZONTAL else Vector2i(edge.x, edge.y + 1)
		wall_list.append({"a": [edge.x, edge.y], "b": [end.x, end.y],
				"front": walls[edge][LotEdges.SIDE_A], "back": walls[edge][LotEdges.SIDE_B]})
		if openings.has(edge):
			opening_list.append({"edge": [edge.x, edge.y, edge.z], "def": openings[edge]})
	var fence_list: Array = []
	var fence_edges: Array = fences.keys()
	fence_edges.sort()
	for edge: Vector3i in fence_edges:
		fence_list.append({"edge": [edge.x, edge.y, edge.z], "def": fences[edge]})
	return {
		"fences": fence_list, "roof": roof.duplicate(),
		"uid": uid, "id": def_id, "name": name,
		"size": [grid.size.x, grid.size.y],
		"floors": floor_list,
		"walls": wall_list,
		"openings": opening_list,
		"objects": object_list,
		"decor": decor.duplicate(true),
	}


## Cria a parede da aresta, se ainda não houver.
func add_wall(edge: Vector3i, paint_a: String, paint_b: String) -> void:
	if not walls.has(edge):
		walls[edge] = {LotEdges.SIDE_A: paint_a, LotEdges.SIDE_B: paint_b}
		revision += 1


## Há algo construído no 1º andar?
func has_upper() -> bool:
	var first: int = grid.size.y + 1
	return floors.keys().any(func(c: Vector2i) -> bool: return c.y >= first) \
			or walls.keys().any(func(e: Vector3i) -> bool: return e.y >= first) \
			or objects.values().any(func(s: ObjectState) -> bool: return s.stairs or s.cell.y >= first)


## O 1º andar só existe sobre cômodo fechado: devolve o que ficaria no ar, ou "".
func upper_problem(library: ContentLibrary) -> String:
	if not has_upper():
		return ""
	var rooms: RoomMap = RoomMap.compute(self, library)
	var offset := Vector2i(0, grid.level_offset)
	var first: int = grid.size.y + 1
	for c: Vector2i in floors:
		if c.y >= first and not rooms.is_indoor(c - offset):
			return "O andar de cima precisa de um cômodo fechado embaixo"
	for edge: Vector3i in walls:
		if edge.y >= first and not rooms.is_indoor(LotEdges.cell_a(edge) - offset) \
				and not rooms.is_indoor(LotEdges.cell_b(edge) - offset):
			return "O andar de cima precisa de um cômodo fechado embaixo"
	for state: ObjectState in objects.values():
		if state.stairs:
			var top: Vector2i = state.stair_ends()[1] + offset
			if not floors.has(top):
				return "A escada ficaria sem onde chegar"
		elif state.cell.y >= first:
			for c: Vector2i in LotGrid.footprint_cells(state.cell, state.footprint, state.rotation):
				if not floors.has(c):
					return "Há um móvel no andar de cima"
	return ""


func remove_wall(edge: Vector3i) -> void:
	openings.erase(edge)
	if walls.erase(edge):
		revision += 1


## Constrói um lote a partir de um template (data/lots) ou de um save.
## Objetos sem "uid" recebem um de `next_uid`.
static func from_dict(data: Dictionary, library: ContentLibrary, next_uid: Callable, errors: Array[String]) -> LotState:
	var reader := DictReader.new(data, "lote %s" % data.get("id", "?"), errors)
	var lot := LotState.new()
	lot.uid = reader.integer("uid", 1)
	lot.def_id = reader.text("id")
	lot.name = reader.text("name")
	var size: Array[float] = reader.numbers("size", 2, [20.0, 15.0], true)
	lot.grid = LotGrid.new(Vector2i(int(size[0]), int(size[1])))
	lot._read_structure(reader, library, errors)
	lot.decor = reader.list("decor").duplicate(true)
	for entry: Variant in reader.list("objects"):
		if not entry is Dictionary:
			reader.fail("objeto inválido")
			continue
		var object_reader := DictReader.new(entry, reader.context, errors)
		var id: String = object_reader.text("def", "", true)
		var cell: Array[float] = object_reader.numbers("cell", 2, [0.0, 0.0], true)
		if not library.objects.has(id):
			reader.fail("objeto desconhecido '%s'" % id)
			continue
		var object_uid: int = object_reader.integer("uid")
		if object_uid == 0:
			object_uid = next_uid.call()
		var placed: ObjectState = lot.place_object(library.objects[id], object_uid,
				Vector2i(int(cell[0]), int(cell[1])), object_reader.integer("rot"))
		if placed == null:
			reader.fail("'%s' não cabe na célula %s" % [id, cell])
			continue
		placed.bought_day = object_reader.integer("day", -1)
		placed.color = maxi(object_reader.integer("color"), 0)
		placed.lit = object_reader.flag("lit", true)
		placed.label = object_reader.text("label")
		var owners: Dictionary = object_reader.dict("owners")
		for slot: String in owners:
			placed.owners[slot] = int(owners[slot])
	return lot


## Lotes prontos: cada cômodo ("room_paints") e a fachada ganham a sua cor. Os
## saves guardam a pintura face a face e não têm estas chaves.
func _paint_rooms(reader: DictReader, library: ContentLibrary) -> void:
	var rooms: Array = reader.list("room_paints")
	var facade: String = reader.text("facade")
	if rooms.is_empty() and facade.is_empty():
		return
	for edge: Vector3i in walls:
		var cell := Vector2i(edge.x, edge.y)
		var before: Vector2i = cell + (Vector2i(0, -1) if edge.z == LotEdges.HORIZONTAL else Vector2i(-1, 0))
		for side: String in [LotEdges.SIDE_A, LotEdges.SIDE_B]:
			var at: Vector2i = before if side == LotEdges.SIDE_A else cell
			var paint: String = facade
			for entry: Variant in rooms:
				var rect: Array = (entry as Dictionary)["rect"]
				if Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3])).has_point(at):
					paint = str((entry as Dictionary)["paint"])
					break
			if library.paints.has(paint):
				walls[edge][side] = paint


## Pisos, paredes (segmentos retos) e portas/janelas.
func _read_structure(reader: DictReader, library: ContentLibrary, errors: Array[String]) -> void:
	var build: Dictionary = library.configs.get("config.build", {})
	var default_paint: String = str(build.get("default_paint", ""))
	for entry: Variant in reader.list("floors"):
		var item := DictReader.new(entry as Dictionary if entry is Dictionary else {}, reader.context + " (floors)", errors)
		var rect: Array[float] = item.numbers("rect", 4, [0.0, 0.0, 0.0, 0.0], true)
		var id: String = item.text("floor", "", true)
		if not library.floors.has(id):
			item.fail("piso desconhecido '%s'" % id)
			continue
		for x: int in range(int(rect[0]), int(rect[0] + rect[2])):
			for y: int in range(int(rect[1]), int(rect[1] + rect[3])):
				if grid.in_bounds(Vector2i(x, y)):
					floors[Vector2i(x, y)] = id
	for entry: Variant in reader.list("walls"):
		var item := DictReader.new(entry as Dictionary if entry is Dictionary else {}, reader.context + " (walls)", errors)
		var a: Array[float] = item.numbers("a", 2, [0.0, 0.0], true)
		var b: Array[float] = item.numbers("b", 2, [0.0, 0.0], true)
		var front: String = item.text("front", default_paint)
		var back: String = item.text("back", default_paint)
		if not library.paints.has(front) or not library.paints.has(back):
			item.fail("pintura desconhecida")
			continue
		for edge: Vector3i in LotEdges.line(Vector2i(int(a[0]), int(a[1])), Vector2i(int(b[0]), int(b[1]))):
			if grid.edge_in_bounds(edge):
				add_wall(edge, front, back)
	_paint_rooms(reader, library)
	for entry: Variant in reader.list("fences"):
		var item := DictReader.new(entry as Dictionary if entry is Dictionary else {}, reader.context + " (fences)", errors)
		var data: Array[float] = item.numbers("edge", 3, [0.0, 0.0, 0.0], true)
		var edge := Vector3i(int(data[0]), int(data[1]), int(data[2]))
		var id: String = item.text("def", "fence")
		if grid.edge_in_bounds(edge) and (id in FENCES or id == "gate"):
			fences[edge] = id
	var saved_roof: Dictionary = reader.dict("roof")
	for key: String in saved_roof:
		roof[key] = str(saved_roof[key])
	for entry: Variant in reader.list("openings"):
		var item := DictReader.new(entry as Dictionary if entry is Dictionary else {}, reader.context + " (openings)", errors)
		var data: Array[float] = item.numbers("edge", 3, [0.0, 0.0, 0.0], true)
		var edge := Vector3i(int(data[0]), int(data[1]), int(data[2]))
		var id: String = item.text("def", "", true)
		if not library.openings.has(id) or not walls.has(edge):
			item.fail("porta/janela inválida em %s" % edge)
			continue
		openings[edge] = id
