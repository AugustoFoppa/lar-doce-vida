class_name LotEdges
extends RefCounted
## Arestas da grade. Uma aresta é Vector3i(x, y, dir): dir 0 vai do vértice (x, y)
## para (x+1, y); dir 1, do vértice (x, y) para (x, y+1). O lado "a" é a célula de
## menor coordenada (norte/oeste) e o lado "b" a outra (sul/leste).

const HORIZONTAL := 0
const VERTICAL := 1
const SIDE_A := "a"
const SIDE_B := "b"


static func cell_a(edge: Vector3i) -> Vector2i:
	return Vector2i(edge.x, edge.y - 1) if edge.z == HORIZONTAL else Vector2i(edge.x - 1, edge.y)


static func cell_b(edge: Vector3i) -> Vector2i:
	return Vector2i(edge.x, edge.y)


## Aresta entre duas células vizinhas (não diagonais).
static func between(first: Vector2i, second: Vector2i) -> Vector3i:
	var high := Vector2i(maxi(first.x, second.x), maxi(first.y, second.y))
	return Vector3i(high.x, high.y, HORIZONTAL if first.x == second.x else VERTICAL)


static func in_bounds(edge: Vector3i, size: Vector2i) -> bool:
	if edge.x < 0 or edge.y < 0 or edge.z < 0 or edge.z > 1:
		return false
	if edge.z == HORIZONTAL:
		return edge.x < size.x and edge.y <= size.y
	return edge.x <= size.x and edge.y < size.y


## Arestas no segmento reto entre dois vértices; o eixo mais longo vence.
static func line(from: Vector2i, to: Vector2i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	if absi(to.x - from.x) >= absi(to.y - from.y):
		for x: int in range(mini(from.x, to.x), maxi(from.x, to.x)):
			result.append(Vector3i(x, from.y, HORIZONTAL))
	else:
		for y: int in range(mini(from.y, to.y), maxi(from.y, to.y)):
			result.append(Vector3i(from.x, y, VERTICAL))
	return result


## Contorno do retângulo entre dois vértices.
static func rectangle(from: Vector2i, to: Vector2i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	if from.x == to.x or from.y == to.y:
		return result
	result.append_array(line(from, Vector2i(to.x, from.y)))
	result.append_array(line(Vector2i(from.x, to.y), to))
	result.append_array(line(from, Vector2i(from.x, to.y)))
	result.append_array(line(Vector2i(to.x, from.y), to))
	return result


## Centro da aresta no plano do chão (x, z).
static func center(edge: Vector3i) -> Vector2:
	return Vector2(edge.x + 0.5, edge.y) if edge.z == HORIZONTAL else Vector2(edge.x, edge.y + 0.5)


## Aresta mais próxima de um ponto do chão.
static func nearest(point: Vector2) -> Vector3i:
	var x: int = floori(point.x)
	var y: int = floori(point.y)
	var fx: float = point.x - x
	var fy: float = point.y - y
	var options: Array[Array] = [
		[fy, Vector3i(x, y, HORIZONTAL)], [1.0 - fy, Vector3i(x, y + 1, HORIZONTAL)],
		[fx, Vector3i(x, y, VERTICAL)], [1.0 - fx, Vector3i(x + 1, y, VERTICAL)],
	]
	var best: Array = options[0]
	for option: Array in options:
		if float(option[0]) < float(best[0]):
			best = option
	return best[1]
