class_name ObjectState
extends RefCounted
## Instância de um objeto colocado no lote.

var uid: int
var def_id: String
var cell: Vector2i
var rotation: int  ## quartos de volta (0..3); 0 = frente para +Z
var footprint: Vector2i
var blocks: bool = true
var stairs: bool = false  ## liga o térreo ao 1º andar
var color: int = 0  ## variação de cor (0 = original)
var lit: bool = true  ## luz acesa (abajures e lustres)
var bought_day: int = -1  ## dia da compra; -1 = veio com a casa
var label: String = ""  ## nome próprio (relíquias)
## Cama: nome do slot -> uid do dono.
var owners: Dictionary[String, int] = {}


## Para onde a frente aponta, na grade.
func front() -> Vector2i:
	return [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)][posmod(rotation, 4)]


## Escada: [célula do pé, célula do topo (ainda no térreo)].
func stair_ends() -> Array[Vector2i]:
	var forward: Vector2i = front()
	var body: Array[Vector2i] = LotGrid.footprint_cells(cell, footprint, rotation)
	var low: Vector2i = body[0]
	var high: Vector2i = body[0]
	for c: Vector2i in body:
		if Vector2(c - low).dot(Vector2(forward)) > 0.0:
			low = c
		if Vector2(c - high).dot(Vector2(forward)) < 0.0:
			high = c
	return [low + forward, high - forward]


func world_center() -> Vector3:
	var area: Vector2i = LotGrid.rotated_size(footprint, rotation)
	return Vector3(cell.x + area.x * 0.5, 0.0, cell.y + area.y * 0.5) * LotGrid.TILE_SIZE


func rotation_radians() -> float:
	return rotation * PI * 0.5


## Posição de mundo de um ponto local do objeto (ex.: slot de uso).
func to_world(local: Vector3) -> Vector3:
	return world_center() + local.rotated(Vector3.UP, rotation_radians())


func to_dict() -> Dictionary:
	return {"uid": uid, "def": def_id, "cell": [cell.x, cell.y], "rot": rotation, "day": bought_day,
			"owners": owners.duplicate(), "color": color, "lit": lit, "label": label}
