class_name PathGrid
extends RefCounted
## Caminhos sobre a grade do lote, sem navmesh. Objetos ocupam células; paredes
## bloqueiam ARESTAS entre células, menos onde há porta.

const DIRECTIONS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
## Só metade das diagonais: as ligações são de mão dupla.
const DIAGONALS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1)]

var doors: ContentLibrary
var _lot: LotState
var _revision: int = -1
var _astar := AStar2D.new()


## Precisa do conteúdo para saber quais aberturas são portas.
func _init(lot: LotState, content: ContentLibrary) -> void:
	_lot = lot
	doors = content


func refresh() -> void:
	if _revision == _lot.revision:
		return
	_revision = _lot.revision
	_astar.clear()
	for level: int in LotGrid.LEVELS:
		for cell: Vector2i in _lot.grid.cells(level):
			if _free(cell):
				_astar.add_point(_id(cell), Vector2(cell))
	for id: int in _astar.get_point_ids():
		var cell := Vector2i(_astar.get_point_position(id))
		for step: Vector2i in [DIRECTIONS[0], DIRECTIONS[1]]:
			if _open(cell, cell + step):
				_astar.connect_points(id, _id(cell + step))
		for step: Vector2i in DIAGONALS:
			# Diagonal só se os dois contornos estiverem livres (não corta quinas).
			var side_x := cell + Vector2i(step.x, 0)
			var side_y := cell + Vector2i(0, step.y)
			var end := cell + step
			# Nem raspando em batente de porta.
			if [[cell, side_x], [side_x, end], [cell, side_y], [side_y, end]].all(func(pair: Array) -> bool:
					return _open(pair[0], pair[1]) and not has_barrier(pair[0], pair[1])):
				_astar.connect_points(id, _id(end))
	# Escadas: do pé, no térreo, ao topo, no 1º andar.
	for state: ObjectState in _lot.objects.values():
		if not state.stairs:
			continue
		var ends: Array[Vector2i] = state.stair_ends()
		var bottom: Vector2i = ends[0]
		var top: Vector2i = _lot.grid.to_level(ends[1], 1)
		if _lot.grid.in_bounds(bottom) and _lot.grid.in_bounds(top) and _astar.has_point(_id(bottom)) \
				and _astar.has_point(_id(top)):
			_astar.connect_points(_id(bottom), _id(top))


func is_walkable(cell: Vector2i) -> bool:
	refresh()
	return _lot.grid.in_bounds(cell) and _free(cell)


## Livre para andar: sem móvel e, no 1º andar, com piso.
func _free(cell: Vector2i) -> bool:
	return _lot.grid.occupant(cell) == 0 and not _lot.is_water(cell) \
			and (_lot.grid.level_of(cell) == 0 or _lot.floors.has(cell))


## Parede ou cerca (mesmo com porta ou portão) entre duas células vizinhas?
func has_barrier(a: Vector2i, b: Vector2i) -> bool:
	var edge: Vector3i = LotEdges.between(a, b)
	return _lot.walls.has(edge) or _lot.fences.has(edge)


## Há parede (mesmo com porta) entre duas células vizinhas?
func has_wall(a: Vector2i, b: Vector2i) -> bool:
	return _lot.walls.has(LotEdges.between(a, b))


## A passagem entre duas células vizinhas está fechada (parede sem porta)?
func is_blocked(a: Vector2i, b: Vector2i) -> bool:
	if _lot.fences.get(LotEdges.between(a, b), "gate") != "gate":
		return true
	if not has_wall(a, b):
		return false
	var edge: Vector3i = LotEdges.between(a, b)
	if not _lot.openings.has(edge):
		return true
	var opening: BuildDef = doors.openings.get(_lot.openings[edge])
	return opening == null or opening.kind != "door"


## Dá para ver de uma célula a outra sem atravessar parede?
func sees(from: Vector2i, to: Vector2i) -> bool:
	var current: Vector2i = from
	while current != to:
		var delta: Vector2i = to - current
		var step := Vector2i(signi(delta.x), 0) if absi(delta.x) >= absi(delta.y) else Vector2i(0, signi(delta.y))
		if has_wall(current, current + step):
			return false
		current += step
	return true


## Lista de células de `from` até `to` (inclusive); vazia se não houver caminho.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	refresh()
	var result: Array[Vector2i] = []
	if not is_walkable(to):
		return result
	var start: Vector2i = from if is_walkable(from) else nearest_walkable(from)
	if not is_walkable(start):
		return result
	for id: int in _astar.get_id_path(_id(start), _id(to)):
		result.append(Vector2i(_astar.get_point_position(id)))
	return result


func nearest_walkable(cell: Vector2i) -> Vector2i:
	refresh()
	for radius: int in range(1, maxi(_lot.grid.size.x, _lot.grid.size.y)):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var found: Vector2i = cell + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == radius and is_walkable(found) \
						and _lot.grid.level_of(found) == _lot.grid.level_of(cell):
					return found
	return cell


## Células alcançáveis andando a partir de qualquer das origens.
## Sem origens, todas as células livres.
func reachable(sources: Array[Vector2i]) -> Dictionary[Vector2i, bool]:
	refresh()
	var result: Dictionary[Vector2i, bool] = {}
	var pending: Array[int] = []
	for source: Vector2i in sources:
		var cell: Vector2i = source if is_walkable(source) else nearest_walkable(source)
		if is_walkable(cell):
			pending.append(_id(cell))
			result[cell] = true
	if sources.is_empty():
		for id: int in _astar.get_point_ids():
			result[Vector2i(_astar.get_point_position(id))] = true
	while not pending.is_empty():
		var id: int = pending.pop_back()
		for next: int in _astar.get_point_connections(id):
			var cell := Vector2i(_astar.get_point_position(next))
			if not result.has(cell):
				result[cell] = true
				pending.append(next)
	return result


## Células livres encostadas no objeto, sem parede no meio.
func approach_cells(state: ObjectState) -> Array[Vector2i]:
	refresh()
	var result: Array[Vector2i] = []
	var body: Array[Vector2i] = LotGrid.footprint_cells(state.cell, state.footprint, state.rotation)
	for cell: Vector2i in body:
		for step: Vector2i in DIRECTIONS:
			var side: Vector2i = cell + step
			if not side in body and not side in result and is_walkable(side) and not has_barrier(cell, side):
				result.append(side)
	return result


func _open(a: Vector2i, b: Vector2i) -> bool:
	if not _lot.grid.in_bounds(a) or not _lot.grid.in_bounds(b) \
			or not _astar.has_point(_id(a)) or not _astar.has_point(_id(b)):
		return false
	return not is_blocked(a, b)


func _id(cell: Vector2i) -> int:
	return cell.y * _lot.grid.size.x + cell.x
