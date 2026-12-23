class_name RoomMap
extends RefCounted
## Cômodos = áreas totalmente fechadas por paredes (portas e janelas contam como
## parede). O que se liga à borda do terreno é lado de fora.

class Room:
	var cells: Array[Vector2i] = []
	var ambience: int = 0  ## soma do enfeite dos objetos, com teto
	var has_window: bool = false
	var has_light: bool = false


var rooms: Array[Room] = []
var _by_cell: Dictionary[Vector2i, Room] = {}

const _STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]


static func compute(lot: LotState, library: ContentLibrary) -> RoomMap:
	var map := RoomMap.new()
	var seen: Dictionary[Vector2i, bool] = {}
	var cells: Array[Vector2i] = []
	for level: int in LotGrid.LEVELS:
		cells.append_array(lot.grid.cells(level))
	var border: Array[Vector2i] = []
	for cell: Vector2i in cells:
		for step: Vector2i in _STEPS:
			if not lot.grid.in_bounds(cell + step) and not lot.walls.has(LotEdges.between(cell, cell + step)):
				border.append(cell)
				break
	map._flood(lot, border, seen)
	for start: Vector2i in cells:
		if seen.has(start):
			continue
		var room := Room.new()
		room.cells = map._flood(lot, [start], seen)
		for cell: Vector2i in room.cells:
			map._by_cell[cell] = room
		map.rooms.append(room)
	map._furnish(lot, library)
	return map


## Cômodo da célula, ou null se for ao ar livre.
func room_at(cell: Vector2i) -> Room:
	return _by_cell.get(cell)


func is_indoor(cell: Vector2i) -> bool:
	return _by_cell.has(cell)


func _flood(lot: LotState, sources: Array[Vector2i], seen: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var pending: Array[Vector2i] = []
	for source: Vector2i in sources:
		if not seen.has(source):
			seen[source] = true
			pending.append(source)
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		found.append(cell)
		for step: Vector2i in _STEPS:
			var next: Vector2i = cell + step
			if lot.grid.in_bounds(next) and not seen.has(next) and not lot.walls.has(LotEdges.between(cell, next)):
				seen[next] = true
				pending.append(next)
	return found


func _furnish(lot: LotState, library: ContentLibrary) -> void:
	var build: Dictionary = library.configs.get("config.build", {})
	var limit: int = int(build.get("ambience_max", 10))
	for state: ObjectState in lot.objects.values():
		var room: Room = room_at(state.cell)
		if room == null:
			continue
		var def: ObjectDef = library.objects[state.def_id]
		room.ambience = mini(room.ambience + def.ambience, limit)
		room.has_light = room.has_light or "light" in def.tags
	for edge: Vector3i in lot.openings:
		var def: BuildDef = library.openings.get(lot.openings[edge])
		if def == null or def.kind != "window":
			continue
		for cell: Vector2i in [LotEdges.cell_a(edge), LotEdges.cell_b(edge)]:
			var room: Room = room_at(cell)
			if room != null:
				room.has_window = true
