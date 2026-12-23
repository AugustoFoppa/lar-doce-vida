class_name RoofShape
extends RefCounted
## Geometria do telhado sobre um conjunto de células (sem nós). O telhado é um
## campo de alturas sobre meias células: a altura só depende do vértice, então
## não há como ficar buraco, em retângulo, L ou qualquer outro formato.

const STEP := 0.5


## Triângulos (3 pontos cada) com y = altura acima do topo das paredes.
static func triangles(cells: Array[Vector2i], type: String, slope: float, max_height: float) -> PackedVector3Array:
	var covered: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		covered[cell] = true
	var kind: String = resolve(cells, type)
	var result := PackedVector3Array()
	for cell: Vector2i in cells:
		for i: int in 2:
			for j: int in 2:
				var corner := Vector2(cell) + Vector2(i, j) * STEP
				var quad: Array[Vector3] = []
				for offset: Vector2 in [Vector2(0, 0), Vector2(STEP, 0), Vector2(STEP, STEP), Vector2(0, STEP)]:
					var at: Vector2 = corner + offset
					quad.append(Vector3(at.x, height(covered, at, kind, slope, max_height), at.y))
				# A diagonal segue o vinco do telhado: passa pelo canto diferente
				# (espigão e rincão); senão, liga as alturas parecidas.
				var order: Array[int] = [0, 1, 2, 0, 2, 3]
				var odd: int = _odd_corner(quad)
				if odd == 1 or odd == 3 or (odd < 0 and absf(quad[1].y - quad[3].y) < absf(quad[0].y - quad[2].y)):
					order = [0, 1, 3, 1, 2, 3]
				for k: int in order:
					result.append(quad[k])
	return result


## Índice do único canto com altura diferente dos outros três, ou -1.
static func _odd_corner(quad: Array[Vector3]) -> int:
	for i: int in 4:
		var others: Array[float] = []
		for k: int in 4:
			if k != i:
				others.append(quad[k].y)
		if is_equal_approx(others[0], others[1]) and is_equal_approx(others[1], others[2]) \
				and not is_equal_approx(quad[i].y, others[0]):
			return i
	return -1


## Duas águas: a cumeeira corre pelo lado comprido do conjunto.
static func resolve(cells: Array[Vector2i], type: String) -> String:
	if type != "gable" or cells.is_empty():
		return type
	var area := Rect2i(cells[0], Vector2i.ONE)
	for cell: Vector2i in cells:
		area = area.expand(cell).expand(cell + Vector2i.ONE)
	return "gable_z" if area.size.x >= area.size.y else "gable_x"


static func height(covered: Dictionary[Vector2i, bool], at: Vector2, type: String, slope: float, max_height: float) -> float:
	if type == "flat":
		return 0.14
	var distance: float
	if type == "hip":
		distance = _distance_to_edge(covered, at)
	else:
		var run: Vector2 = _run(covered, at, Vector2(0, 1) if type == "gable_z" else Vector2(1, 0))
		distance = minf(run.x, run.y)
	return minf(distance * slope, max_height)


## O ponto está dentro da área coberta (ou na borda dela)?
static func _inside(covered: Dictionary[Vector2i, bool], at: Vector2) -> bool:
	for dx: float in [-0.01, 0.01]:
		for dy: float in [-0.01, 0.01]:
			if not covered.has(Vector2i(floori(at.x + dx), floori(at.y + dy))):
				return false
	return true


## Quanto dá para andar para cada lado, num eixo, sem sair do telhado.
static func _run(covered: Dictionary[Vector2i, bool], at: Vector2, axis: Vector2) -> Vector2:
	var result := Vector2.ZERO
	for side: int in 2:
		var direction: Vector2 = axis * (1.0 if side == 0 else -1.0)
		var distance: float = 0.0
		while distance < 40.0 and _inside(covered, at) and _covers_step(covered, at + direction * distance, direction):
			distance += STEP
		result[side] = distance
	return result


static func _covers_step(covered: Dictionary[Vector2i, bool], from: Vector2, direction: Vector2) -> bool:
	var next: Vector2 = from + direction * (STEP * 0.5)
	var side := Vector2(absf(direction.y), absf(direction.x)) * 0.01
	return covered.has(Vector2i(floori(next.x + side.x), floori(next.y + side.y))) \
			or covered.has(Vector2i(floori(next.x - side.x), floori(next.y - side.y)))


## Distância (em quadrado) até a borda da área.
static func _distance_to_edge(covered: Dictionary[Vector2i, bool], at: Vector2) -> float:
	for ring: int in range(0, 40):
		var reach: float = (ring + 1) * STEP
		for dx: float in [-reach + 0.01, 0.0, reach - 0.01]:
			for dy: float in [-reach + 0.01, 0.0, reach - 0.01]:
				if not covered.has(Vector2i(floori(at.x + dx), floori(at.y + dy))):
					return ring * STEP
	return 20.0


## Trechos da borda (pares de pontos no plano), para fechar as empenas.
static func boundary(cells: Array[Vector2i]) -> Array[Array]:
	var covered: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		covered[cell] = true
	var result: Array[Array] = []
	for cell: Vector2i in cells:
		var o := Vector2(cell)
		for side: Array in [[Vector2i(0, -1), o, o + Vector2(1, 0)], [Vector2i(1, 0), o + Vector2(1, 0), o + Vector2(1, 1)],
				[Vector2i(0, 1), o + Vector2(1, 1), o + Vector2(0, 1)], [Vector2i(-1, 0), o + Vector2(0, 1), o]]:
			if not covered.has(cell + (side[0] as Vector2i)):
				var a: Vector2 = side[1]
				var b: Vector2 = side[2]
				result.append([a, a.lerp(b, 0.5)])
				result.append([a.lerp(b, 0.5), b])
	return result


## Células que levam telhado em cada andar (as do 1º já em posição de térreo).
static func covered_cells(lot: LotState, rooms: RoomMap) -> Array[Array]:
	var ground: Array[Vector2i] = []
	var upper: Array[Vector2i] = []
	var offset := Vector2i(0, lot.grid.level_offset)
	for cell: Vector2i in lot.grid.cells(0):
		if rooms.is_indoor(cell + offset):
			upper.append(cell)
		elif rooms.is_indoor(cell) and not lot.floors.has(cell + offset):
			ground.append(cell)
	return [ground, upper]
