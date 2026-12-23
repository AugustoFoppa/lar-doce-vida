class_name LotGrid
extends RefCounted
## Grade própria do lote: tiles de 1 m, origem no canto (0, 0).
## célula x -> mundo +X, célula y -> mundo +Z.

const TILE_SIZE := 1.0

## Altura visual entre os andares (m) e número de andares.
const FLOOR_HEIGHT := 2.9
const LEVELS := 2
const GAP := 2  ## linhas mortas entre os andares na grade plana

## Tamanho do terreno. O 1º andar é a mesma planta deslocada em +level_offset
## no eixo y da grade: assim caminhos, cômodos e edição valem para os dois.
var size: Vector2i
var level_offset: int:
	get:
		return size.y + GAP
var _occupied: Dictionary[Vector2i, int] = {}


func _init(p_size: Vector2i = Vector2i(20, 15)) -> void:
	size = p_size


func in_bounds(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= size.x:
		return false
	return (cell.y >= 0 and cell.y < size.y) or (cell.y >= level_offset and cell.y < level_offset + size.y)


## 0 = térreo, 1 = primeiro andar.
func level_of(cell: Vector2i) -> int:
	return 1 if cell.y >= size.y + 1 else 0


## Mesma posição (x, z) no outro andar.
func to_level(cell: Vector2i, level: int) -> Vector2i:
	return cell + Vector2i(0, (level - level_of(cell)) * level_offset)


func level_of_point(point: Vector2) -> int:
	return 1 if point.y >= size.y + 1.0 else 0


## Células de um andar.
func cells(level: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y: int in size.y:
		for x: int in size.x:
			result.append(Vector2i(x, y + level * level_offset))
	return result


## Ponto da grade plana -> mundo 3D (o 1º andar fica em cima do térreo).
func flat_to_view(point: Vector3) -> Vector3:
	if point.z >= size.y + 1.0:
		return Vector3(point.x, point.y + FLOOR_HEIGHT, point.z - level_offset)
	return point


func view_to_flat(point: Vector3, level: int) -> Vector3:
	return Vector3(point.x, point.y - level * FLOOR_HEIGHT, point.z + level * level_offset)


func edge_in_bounds(edge: Vector3i) -> bool:
	if LotEdges.in_bounds(edge, size):
		return true
	var down := Vector3i(edge.x, edge.y - level_offset, edge.z)
	return LotEdges.in_bounds(down, size)


func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0.0, cell.y + 0.5) * Vector3(TILE_SIZE, 1.0, TILE_SIZE)


func world_to_cell(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / TILE_SIZE), floori(position.z / TILE_SIZE))


## Tamanho ocupado depois de girar `rotation` quartos de volta.
static func rotated_size(footprint: Vector2i, rotation: int) -> Vector2i:
	if posmod(rotation, 2) == 1:
		return Vector2i(footprint.y, footprint.x)
	return footprint


## Células ocupadas; `cell` é o canto de menor x/y.
static func footprint_cells(cell: Vector2i, footprint: Vector2i, rotation: int) -> Array[Vector2i]:
	var area: Vector2i = rotated_size(footprint, rotation)
	var cells: Array[Vector2i] = []
	for x: int in area.x:
		for y: int in area.y:
			cells.append(cell + Vector2i(x, y))
	return cells


func can_place(cells: Array[Vector2i]) -> bool:
	for cell: Vector2i in cells:
		if not in_bounds(cell) or _occupied.has(cell):
			return false
	return true


func occupy(cells: Array[Vector2i], uid: int) -> void:
	for cell: Vector2i in cells:
		_occupied[cell] = uid


func release(uid: int) -> void:
	for cell: Vector2i in _occupied.keys():
		if _occupied[cell] == uid:
			_occupied.erase(cell)


## uid do objeto na célula, ou 0.
func occupant(cell: Vector2i) -> int:
	return _occupied.get(cell, 0)
