class_name Cutaway
extends RefCounted
## Quais paredes baixar para a câmera enxergar dentro (sem nós).

## Paredes vistas quase de lado não escondem nada.
const EDGE_ON := 0.25
const NEAR_DEPTH := 3.5
const NEAR_WIDTH := 2.0


## `view` = direção no chão, do ponto olhado para a câmera. `focus` = célula do
## morador selecionado, que nunca pode ficar escondido (ou (-1, -1)).
static func is_lowered(edge: Vector3i, view: Vector2, rooms: RoomMap, focus: Vector2i = Vector2i(-1, -1)) -> bool:
	var normal := Vector2(0, 1) if edge.z == LotEdges.HORIZONTAL else Vector2(1, 0)
	var facing: float = normal.dot(view.normalized())
	if absf(facing) >= EDGE_ON:
		var far: Vector2i = LotEdges.cell_a(edge) if facing > 0.0 else LotEdges.cell_b(edge)
		if rooms.is_indoor(far):
			return true
	if focus.x >= 0 and absf(facing) >= EDGE_ON:
		var delta: Vector2 = LotEdges.center(edge) - Vector2(focus.x + 0.5, focus.y + 0.5)
		var depth: float = delta.dot(view.normalized())
		if depth > 0.0 and depth < NEAR_DEPTH and absf(delta.cross(view.normalized())) < NEAR_WIDTH:
			return true
	return false
