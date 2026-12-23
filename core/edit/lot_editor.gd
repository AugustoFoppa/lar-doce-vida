class_name LotEditor
extends RefCounted
## Todas as mudanças que o jogador faz no lote (comprar, mover, vender, construir),
## sem nós. Cada comando devolve "" ou o motivo da recusa e pode ser desfeito.
## O histórico vale só enquanto o tempo não anda (WorldSim.tick o apaga).

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()
## {"lot": Dictionary, "funds_delta": int}
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
## uid do último objeto comprado.
var last_uid: int = 0

const AWAY := "Só dá para mudar a sua casa"


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func clear_history() -> void:
	_undo.clear()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> String:
	return _step(_undo, _redo, "Nada para desfazer")


func redo() -> String:
	return _step(_redo, _undo, "Nada para refazer")


# --- Objetos -------------------------------------------------------------------

## Motivo para não poder pôr o objeto ali, ou "". `moving_uid` = objeto sendo movido.
func check_place(def_id: String, cell: Vector2i, rotation: int, moving_uid: int = 0) -> String:
	var def: ObjectDef = _world.library.objects.get(def_id)
	if def == null:
		return "Objeto desconhecido"
	if not _world.town.at_home():
		return AWAY
	if moving_uid == 0 and _world.funds < def.price:
		return "Dinheiro insuficiente"
	var cells: Array[Vector2i] = LotGrid.footprint_cells(cell, def.footprint, rotation)
	for c: Vector2i in cells:
		if not _world.lot.grid.in_bounds(c):
			return "Fora do terreno"
		if _world.lot.grid.level_of(c) == 1 and not _world.lot.floors.has(c):
			return "No andar de cima, ponha um piso antes"
		if _world.lot.is_water(c):
			return "Não dá para pôr na água"
	if "pool_ladder" in def.tags:
		var front: Vector2i = cell - behind(rotation)
		if not _world.lot.is_water(front):
			return "Encoste a escada na borda, virada para a piscina"
	if "stairs" in def.tags:
		var stair_reason: String = _check_stairs(def, cell, rotation)
		if not stair_reason.is_empty():
			return stair_reason
	var copy: LotState = _copy_lot()
	if moving_uid != 0:
		copy.remove_object(moving_uid)
	for other: ObjectState in copy.objects.values():
		var other_def: ObjectDef = _world.library.objects[other.def_id]
		# Pote, caminha etc. não podem ficar embaixo de um móvel (tapete pode).
		var covers: bool = (def.blocks and "keep_clear" in other_def.tags) \
				or (other_def.blocks and "keep_clear" in def.tags)
		if (other_def.layer() != def.layer() and not covers) or (def.on_wall and other.rotation != posmod(rotation, 4)):
			continue
		for c: Vector2i in LotGrid.footprint_cells(other.cell, other.footprint, other.rotation):
			if c in cells:
				return "Espaço ocupado"
	if def.blocks:
		for resident: ResidentState in _world.residents.values():
			if resident.age != "baby" and resident.off_lot.is_empty() and WorldSim.cell_of(resident.position) in cells:
				return "Tem alguém aí"
	var reason: String = _check_walls(copy, def, cells, rotation)
	if not reason.is_empty():
		return reason
	var before: Dictionary[int, bool] = _accessible(copy)
	var placed_uid: int = moving_uid if moving_uid != 0 else _world.next_uid
	var placed: ObjectState = copy.place_object(def, placed_uid, cell, rotation)
	if placed == null:
		return "Espaço ocupado"
	if placed.stairs:
		var top: Vector2i = copy.grid.to_level(placed.stair_ends()[1], 1)
		if not copy.floors.has(top):
			copy.floors[top] = str(_world.config("config.build").get("default_floor", ""))
			copy.revision += 1
	var after: Dictionary[int, bool] = _accessible(copy)
	if not after.get(placed_uid, false):
		return "Sem acesso para usar"
	for uid: int in before:
		if before[uid] and not after.get(uid, false):
			return "Bloquearia: " + _world.library.objects[copy.objects[uid].def_id].display_name
	return ""


## O pé precisa estar livre no térreo e o topo sobre um cômodo fechado.
func _check_stairs(def: ObjectDef, cell: Vector2i, rotation: int) -> String:
	var state := ObjectState.new()
	state.cell = cell
	state.rotation = posmod(rotation, 4)
	state.footprint = def.footprint
	var grid: LotGrid = _world.lot.grid
	if grid.level_of(cell) != 0:
		return "A escada começa no térreo"
	var ends: Array[Vector2i] = state.stair_ends()
	if not grid.in_bounds(ends[0]) or grid.level_of(ends[0]) != 0 or grid.occupant(ends[0]) != 0:
		return "O pé da escada precisa ficar livre"
	if not grid.in_bounds(ends[1]) or grid.level_of(ends[1]) != 0 or not _world.rooms().is_indoor(ends[1]):
		return "A escada precisa chegar em cima de um cômodo fechado"
	var top: Vector2i = grid.to_level(ends[1], 1)
	if grid.occupant(top) != 0:
		return "Tem um móvel onde a escada chega"
	var forward: Vector2i = state.front()
	for pair: Array in [[ends[0], ends[0] - forward], [top, top + forward]]:
		if _world.path_grid.has_barrier(pair[0] as Vector2i, pair[1] as Vector2i):
			return "Há uma parede no caminho da escada"
	return ""


func buy(def_id: String, cell: Vector2i, rotation: int, color: int = 0) -> String:
	var reason: String = check_place(def_id, cell, rotation)
	if not reason.is_empty():
		return reason
	var def: ObjectDef = _world.library.objects[def_id]
	if not def.unlock.is_empty() and not _world.unlocked(def.unlock):
		return "Liberado por quem realizar o sonho de vida %s" % _world.library.aspirations[def.unlock].display_name
	_remember(-def.price)
	last_uid = _world.new_uid()
	var state: ObjectState = _world.lot.place_object(def, last_uid, cell, rotation)
	state.bought_day = _world.day()
	state.color = color
	_add_stair_landing(state)
	_world.funds -= def.price
	_world.lot_changed([])
	_world.wants.on_buy()
	_world.challenge.check()
	return ""


## Cor nova no mesmo móvel, sem custo.
func recolor(uid: int, color: int) -> String:
	var state: ObjectState = _world.lot.objects.get(uid)
	if state == null:
		return "Objeto não existe"
	if not _world.town.at_home():
		return AWAY
	if state.color == color:
		return ""
	_remember(0)
	state.color = color
	_world.lot.revision += 1
	return ""


## O degrau de cima ganha um piso, se ainda não houver.
func _add_stair_landing(state: ObjectState) -> void:
	if state.stairs:
		var top: Vector2i = _world.lot.grid.to_level(state.stair_ends()[1], 1)
		if not _world.lot.floors.has(top):
			_world.lot.floors[top] = str(_world.config("config.build").get("default_floor", ""))


func _someone_upstairs() -> bool:
	return _world.residents.values().any(func(who: ResidentState) -> bool:
			return who.off_lot.is_empty() and _world.lot.grid.level_of_point(who.position) == 1)


func move(uid: int, cell: Vector2i, rotation: int) -> String:
	var state: ObjectState = _world.lot.objects.get(uid)
	if state == null:
		return "Objeto não existe"
	if _world.object_in_use(uid):
		return "Em uso"
	if state.cell == cell and state.rotation == posmod(rotation, 4):
		return ""
	if state.stairs and _someone_upstairs():
		return "Tem gente lá em cima"
	var reason: String = check_place(state.def_id, cell, rotation, uid)
	if not reason.is_empty():
		return reason
	_remember(0)
	var def: ObjectDef = _world.library.objects[state.def_id]
	var lit: bool = state.lit
	var day: int = state.bought_day
	var color: int = state.color
	_world.lot.remove_object(uid)
	var moved: ObjectState = _world.lot.place_object(def, uid, cell, rotation)
	moved.bought_day = day
	moved.color = color
	moved.lit = lit
	_add_stair_landing(moved)
	_world.lot_changed([uid])
	return ""


## 100% no dia da compra; depois (ou no que já veio na casa) o valor de usado.
func sell_value(uid: int) -> int:
	var state: ObjectState = _world.lot.objects.get(uid)
	if state == null:
		return 0
	var def: ObjectDef = _world.library.objects[state.def_id]
	# Entulho: tirar custa dinheiro.
	if "rubble" in def.tags:
		return -int(_world.challenge.rule("rubble_cost", 0))
	var price: int = def.price
	if state.bought_day == _world.day() or (state.bought_day >= 0 and _world.challenge.flag("full_refund")):
		return price
	return floori(price * float(_world.config("config.build").get("used_refund_rate", 0.8)))


func sell(uid: int) -> String:
	if not _world.lot.objects.has(uid):
		return "Objeto não existe"
	if not _world.town.at_home():
		return AWAY
	if "keepsake" in _world.library.objects[_world.lot.objects[uid].def_id].tags:
		return "É uma lembrança: dá para mover, mas não vender"
	if _world.object_in_use(uid):
		return "Em uso"
	if _world.lot.objects[uid].stairs and _someone_upstairs():
		return "Tem gente lá em cima"
	var value: int = sell_value(uid)
	if _world.funds + value < 0:
		return "Dinheiro insuficiente"
	_remember(value)
	_world.lot.remove_object(uid)
	_world.funds += value
	_world.lot_changed([uid])
	return ""


# --- Construção ----------------------------------------------------------------
# Cada comando devolve {"error": String, "cost": int}; com `preview` nada muda.
# Custo negativo = reembolso.

func build_walls(from: Vector2i, to: Vector2i, preview: bool = false) -> Dictionary:
	return _add_walls(LotEdges.line(from, to), [], "", preview)


## Cômodo pronto: contorno de paredes e piso dentro.
func build_room(from: Vector2i, to: Vector2i, floor_id: String, preview: bool = false) -> Dictionary:
	var cells: Array[Vector2i] = cells_between(from, to - Vector2i(signi(to.x - from.x), signi(to.y - from.y)))
	var edges: Array[Vector3i] = LotEdges.rectangle(from, to)
	if edges.is_empty():
		return _result("Arraste para formar um retângulo")
	return _add_walls(edges, cells, floor_id, preview)


## Planta de um cômodo pronto já girada: {"size", "objects", "openings"}.
func room_plan(room_id: String, origin: Vector2i, rotation: int) -> Dictionary:
	var data: Dictionary = _world.library.rooms[room_id]
	var size := Vector2i(int(data["size"][0]), int(data["size"][1]))
	var openings: Array[Array] = []
	for entry: Variant in data.get("openings", []) as Array:
		var item: Dictionary = entry
		var edge: Array = item["edge"]
		openings.append([Vector3i(int(edge[0]), int(edge[1]), int(edge[2])), str(item["def"])])
	var objects: Array[Array] = []
	for entry: Variant in data.get("objects", []) as Array:
		var item: Dictionary = entry
		objects.append([str(item["def"]), Vector2i(int(item["cell"][0]), int(item["cell"][1])), int(item.get("rot", 0))])
	# Varanda ("open"): só a parede do fundo.
	var walls: Array[Array] = []
	for edge: Vector3i in LotEdges.rectangle(Vector2i.ZERO, size):
		if not bool(data.get("open", false)) or (edge.z == LotEdges.HORIZONTAL and edge.y == 0):
			walls.append([edge])
	for turn: int in posmod(rotation, 4):
		var width: int = size.x
		for piece: Array in objects:
			var def: ObjectDef = _world.library.objects[piece[0]]
			var cell: Vector2i = piece[1]
			var area: Vector2i = LotGrid.rotated_size(def.footprint, piece[2])
			piece[1] = Vector2i(cell.y, width - cell.x - area.x)
			piece[2] = (int(piece[2]) + 1) % 4
		for piece: Array in openings + walls:
			var edge: Vector3i = piece[0]
			piece[0] = Vector3i(edge.y, width - edge.x - 1, LotEdges.VERTICAL) if edge.z == LotEdges.HORIZONTAL \
					else Vector3i(edge.y, width - edge.x, LotEdges.HORIZONTAL)
		size = Vector2i(size.y, size.x)
	for piece: Array in objects:
		piece[1] = (piece[1] as Vector2i) + origin
	for piece: Array in openings + walls:
		piece[0] = (piece[0] as Vector3i) + Vector3i(origin.x, origin.y, 0)
	var edges: Array[Vector3i] = []
	for piece: Array in walls:
		edges.append(piece[0])
	return {"size": size, "objects": objects, "openings": openings, "walls": edges}


## Preço do cômodo inteiro (soma menos o desconto), fora paredes que já existem.
func room_price(room_id: String) -> int:
	var data: Dictionary = _world.library.rooms[room_id]
	var size := Vector2i(int(data["size"][0]), int(data["size"][1]))
	var edges: int = size.x if bool(data.get("open", false)) else 2 * (size.x + size.y)
	var total: int = edges * wall_price() + size.x * size.y * _world.library.floors[str(data["floor"])].price \
			+ edges * _world.library.paints[str(data["paint"])].price
	for entry: Variant in data.get("objects", []) as Array:
		total += _world.library.objects[str((entry as Dictionary)["def"])].price
	for entry: Variant in data.get("openings", []) as Array:
		total += _world.library.openings[str((entry as Dictionary)["def"])].price
	return floori(total * (1.0 - float(_world.config("config.build").get("room_discount", 0.05))))


## Paredes, piso, pintura, portas, janelas e móveis de uma vez (um só desfazer).
func place_room(room_id: String, origin: Vector2i, rotation: int, preview: bool = false) -> Dictionary:
	if not _world.library.rooms.has(room_id):
		return _result("Cômodo desconhecido")
	if not _world.town.at_home():
		return _result(AWAY)
	var data: Dictionary = _world.library.rooms[room_id]
	var plan: Dictionary = room_plan(room_id, origin, rotation)
	var size: Vector2i = plan["size"]
	var cost: int = room_price(room_id)
	var lot: LotState = _world.lot
	var cells: Array[Vector2i] = cells_between(origin, origin + size - Vector2i.ONE)
	for c: Vector2i in cells:
		if not lot.grid.in_bounds(c) or lot.grid.level_of(c) != 0:
			return _result("Fora do terreno", cost)
		if lot.grid.occupant(c) != 0 or lot.is_water(c):
			return _result("Precisa de um espaço livre", cost)
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if c + step in cells and (lot.walls.has(LotEdges.between(c, c + step)) or lot.fences.has(LotEdges.between(c, c + step))):
				return _result("Tem uma parede no meio", cost)
	var border: Array[Vector3i] = plan["walls"]
	if border.any(func(e: Vector3i) -> bool: return not lot.grid.edge_in_bounds(e) or lot.fences.has(e)):
		return _result("Há uma cerca ou o fim do terreno aí", cost)
	if _world.residents.values().any(func(who: ResidentState) -> bool:
			return who.off_lot.is_empty() and WorldSim.cell_of(who.position) in cells):
		return _result("Tem alguém aí", cost)
	if cost > _world.funds:
		return _result("Dinheiro insuficiente", cost)
	var trial: LotState = _copy_lot()
	var problem: String = _build_room_into(trial, data, plan, cells, border)
	if problem.is_empty():
		problem = _access_problem(lot, trial)
	if problem.is_empty():
		problem = _area_problem(trial)
	if not problem.is_empty() or preview:
		return _result(problem, cost)
	_remember(-cost)
	_build_room_into(_world.lot, data, plan, cells, border)
	_world.next_uid += (plan["objects"] as Array).size()
	_world.funds -= cost
	_world.lot_changed([])
	_world.wants.on_buy()
	_world.challenge.check()
	return _result("", cost)


func _build_room_into(lot: LotState, data: Dictionary, plan: Dictionary, cells: Array[Vector2i],
		border: Array[Vector3i]) -> String:
	var paint_id: String = str(data["paint"])
	var outside: String = str(_world.config("config.build").get("default_paint", ""))
	var inside: Dictionary[Vector2i, bool] = {}
	for c: Vector2i in cells:
		inside[c] = true
		lot.floors[c] = str(data["floor"])
	for edge: Vector3i in border:
		lot.add_wall(edge, outside, outside)
		lot.walls[edge][LotEdges.SIDE_A if inside.has(LotEdges.cell_a(edge)) else LotEdges.SIDE_B] = paint_id
	for piece: Array in plan["openings"] as Array:
		var edge: Vector3i = piece[0]
		if _world.library.openings[piece[1]].kind == "door":
			for side: Vector2i in [LotEdges.cell_a(edge), LotEdges.cell_b(edge)]:
				if not lot.grid.in_bounds(side) or (not inside.has(side) and (lot.grid.occupant(side) != 0 or lot.is_water(side))):
					return "A porta ficaria bloqueada"
		if lot.openings.has(edge):
			continue
		lot.openings[edge] = piece[1]
	var next: int = _world.next_uid
	for piece: Array in plan["objects"] as Array:
		var state: ObjectState = lot.place_object(_world.library.objects[piece[0]], next, piece[1], piece[2])
		if state == null:
			return "Não cabe"
		state.bought_day = _world.day()
		next += 1
	lot.revision += 1
	return ""


## Casinha com área máxima.
func _area_problem(trial: LotState) -> String:
	var limit: int = int(_world.challenge.rule("max_area", 0))
	if limit <= 0:
		return ""
	var area: int = Inspection.indoor_cells(RoomMap.compute(trial, _world.library))
	return "" if area <= limit else "A casinha cabe em no máximo %d quadradinhos (ficaria com %d)" % [limit, area]


## Algo que dava para usar (ou que acabou de ser posto) ficou sem acesso?
func _access_problem(before_lot: LotState, after_lot: LotState) -> String:
	var before: Dictionary[int, bool] = _accessible(before_lot)
	var after: Dictionary[int, bool] = _accessible(after_lot)
	for uid: int in after:
		if not after[uid] and before.get(uid, true):
			return "Sem acesso: " + _world.library.objects[after_lot.objects[uid].def_id].display_name
	return ""


## Marreta: derruba paredes (com o que houver nelas).
func erase_walls(edges: Array[Vector3i], preview: bool = false) -> Dictionary:
	var lot: LotState = _world.lot
	var found: Array[Vector3i] = []
	var cost: int = 0
	var posts: Array[Vector3i] = []
	for edge: Vector3i in edges:
		if lot.fences.has(edge):
			posts.append(edge)
			cost -= _refund(_fence_price(lot.fences[edge]))
		if not lot.walls.has(edge):
			continue
		if edge in _world.challenge.protected:
			return _result("As paredes de fora do casarão ficam")
		if _leaning_on(edge):
			return _result("Há um objeto apoiado nessa parede")
		found.append(edge)
		cost -= _refund(wall_price())
		if lot.openings.has(edge):
			cost -= _refund(_world.library.openings[lot.openings[edge]].price)
	if found.is_empty() and posts.is_empty():
		return _result("Não há parede aí")
	return _apply(cost, preview, func() -> void:
		for edge: Vector3i in posts:
			_world.lot.fences.erase(edge)
			_world.lot.revision += 1
		for edge: Vector3i in found:
			_world.lot.remove_wall(edge))


# --- Cercas e telhado ----------------------------------------------------------

func build_fence(from: Vector2i, to: Vector2i, preview: bool = false, style: String = "fence") -> Dictionary:
	var lot: LotState = _world.lot
	var added: Array[Vector3i] = []
	for edge: Vector3i in LotEdges.line(from, to):
		if not lot.grid.edge_in_bounds(edge):
			return _result("Fora do terreno")
		if edge.y > lot.grid.size.y:
			return _result("Cercas ficam no térreo")
		if lot.walls.has(edge) or lot.fences.has(edge):
			continue
		var first: int = lot.grid.occupant(LotEdges.cell_a(edge))
		if first != 0 and first == lot.grid.occupant(LotEdges.cell_b(edge)):
			return _result("Tem um móvel no caminho")
		added.append(edge)
	if added.is_empty():
		return _result("Arraste para desenhar")
	return _apply(added.size() * _fence_price(style), preview, func() -> void:
		for edge: Vector3i in added:
			_world.lot.fences[edge] = style
		_world.lot.revision += 1)


## Troca um trecho de cerca por um portão.
func add_gate(edge: Vector3i, preview: bool = false) -> Dictionary:
	var old: String = _world.lot.fences.get(edge, "gate")
	if old == "gate":
		return _result("Coloque o portão numa cerca")
	return _apply(_fence_price("gate") - _refund(_fence_price(old)), preview, func() -> void:
		_world.lot.fences[edge] = "gate")


func set_roof(type: String, color: String, preview: bool = false) -> Dictionary:
	if _world.lot.roof["type"] == type and _world.lot.roof["color"] == color:
		return _result("Já está assim")
	return _apply(0, preview, func() -> void:
		_world.lot.roof = {"type": type, "color": color})


func _fence_price(id: String) -> int:
	var build: Dictionary = _world.config("config.build")
	if id == "gate":
		return int(build.get("gate_price", 60))
	return int((build.get("fence_prices", {}) as Dictionary).get(id, build.get("fence_price", 10)))


func add_opening(edge: Vector3i, opening_id: String, preview: bool = false) -> Dictionary:
	var lot: LotState = _world.lot
	var def: BuildDef = _world.library.openings.get(opening_id)
	if def == null or not lot.walls.has(edge):
		return _result("Coloque numa parede")
	if lot.openings.get(edge, "") == opening_id:
		return _result("Já está aí")
	if _leaning_on(edge):
		return _result("Há um objeto apoiado nessa parede")
	if def.kind == "door":
		for cell: Vector2i in [LotEdges.cell_a(edge), LotEdges.cell_b(edge)]:
			if not lot.grid.in_bounds(cell):
				return _result("A porta daria para fora do terreno")
			if lot.grid.occupant(cell) != 0:
				return _result("Tem um móvel na frente")
	var cost: int = def.price
	if lot.openings.has(edge):
		cost -= _refund(_world.library.openings[lot.openings[edge]].price)
	return _apply(cost, preview, func() -> void:
		_world.lot.openings[edge] = opening_id)


func remove_opening(edge: Vector3i, preview: bool = false) -> Dictionary:
	if not _world.lot.openings.has(edge):
		return _result("Não há porta nem janela aí")
	var cost: int = -_refund(_world.library.openings[_world.lot.openings[edge]].price)
	return _apply(cost, preview, func() -> void:
		_world.lot.openings.erase(edge))


## floor_id "" remove o piso.
func set_floor(cells: Array[Vector2i], floor_id: String, preview: bool = false) -> Dictionary:
	var changed: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if _world.lot.grid.in_bounds(cell) and _world.lot.floors.get(cell, "") != floor_id:
			changed.append(cell)
	if changed.is_empty():
		return _result("Nada muda aí")
	if floor_id.is_empty() and _world.residents.values().any(func(who: ResidentState) -> bool:
			return who.off_lot.is_empty() and _world.lot.grid.level_of_point(who.position) == 1 \
					and WorldSim.cell_of(who.position) in changed):
		return _result("Tem alguém aí")
	if floor_id == LotState.POOL:
		var water_reason: String = _check_pool(changed)
		if not water_reason.is_empty():
			return _result(water_reason)
	elif changed.any(func(c: Vector2i) -> bool: return _world.lot.is_water(c) and _has_ladder_to(c)):
		return _result("Tire a escada da piscina antes")
	var cost: int = _floor_cost(changed, floor_id)
	return _apply(cost, preview, func() -> void:
		_put_floor(changed, floor_id))


## Piscina: só no térreo, a céu aberto, em blocos de 2×2 ou mais, sem nada dentro.
func _check_pool(cells: Array[Vector2i]) -> String:
	var lot: LotState = _world.lot
	var water: Dictionary[Vector2i, bool] = {}
	for c: Vector2i in cells:
		water[c] = true
	for c: Vector2i in cells:
		if lot.grid.level_of(c) != 0:
			return "Piscina só no térreo"
		if lot.grid.occupant(c) != 0:
			return "Tem um móvel aí"
		if _world.rooms().is_indoor(c):
			return "Piscina fica do lado de fora"
		if _world.residents.values().any(func(who: ResidentState) -> bool:
				return who.off_lot.is_empty() and WorldSim.cell_of(who.position) == c):
			return "Tem alguém aí"
		for step: Vector2i in PathGrid.DIRECTIONS:
			var edge: Vector3i = LotEdges.between(c, c + step)
			if (water.has(c + step) or lot.is_water(c + step)) and (lot.walls.has(edge) or lot.fences.has(edge)):
				return "Há uma parede ou cerca no meio"
		var square: bool = false
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
			var full: bool = true
			for offset: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var at: Vector2i = c + corner + offset
				full = full and (water.has(at) or lot.is_water(at))
			square = square or full
		if not square:
			return "A piscina precisa de pelo menos 2 × 2"
	return ""


func _has_ladder_to(cell: Vector2i) -> bool:
	return _world.lot.objects.values().any(func(s: ObjectState) -> bool:
			return "pool_ladder" in _world.library.objects[s.def_id].tags and s.cell - behind(s.rotation) == cell)


## faces = [[aresta, "a" ou "b"], ...]
func paint(faces: Array[Array], paint_id: String, preview: bool = false) -> Dictionary:
	var def: BuildDef = _world.library.paints.get(paint_id)
	var changed: Array[Array] = []
	for face: Array in faces:
		var edge: Vector3i = face[0]
		if _world.lot.walls.has(edge) and _world.lot.walls[edge][face[1]] != paint_id:
			changed.append(face)
	if def == null or changed.is_empty():
		return _result("Nada para pintar aí")
	return _apply(def.price * changed.size(), preview, func() -> void:
		for face: Array in changed:
			_world.lot.walls[face[0]][face[1]] = paint_id)


## Faces de parede voltadas para dentro do cômodo da célula.
func room_faces(cell: Vector2i) -> Array[Array]:
	var result: Array[Array] = []
	var room: RoomMap.Room = _world.rooms().room_at(cell)
	if room == null:
		return result
	for c: Vector2i in room.cells:
		for step: Vector2i in PathGrid.DIRECTIONS:
			var edge: Vector3i = LotEdges.between(c, c + step)
			if _world.lot.walls.has(edge):
				result.append([edge, LotEdges.SIDE_A if LotEdges.cell_a(edge) == c else LotEdges.SIDE_B])
	return result


func wall_price() -> int:
	return int(_world.config("config.build").get("wall_price", 30))


## Célula atrás de um objeto com essa rotação (a frente é +Z).
static func behind(rotation: int) -> Vector2i:
	var front: Vector3 = Vector3.BACK.rotated(Vector3.UP, posmod(rotation, 4) * PI * 0.5)
	return Vector2i(-roundi(front.x), -roundi(front.z))


## Todas as células do retângulo com esses dois cantos (inclusive).
static func cells_between(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for x: int in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		for y: int in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
			result.append(Vector2i(x, y))
	return result


func _add_walls(edges: Array[Vector3i], cells: Array[Vector2i], floor_id: String, preview: bool) -> Dictionary:
	var lot: LotState = _world.lot
	var added: Array[Vector3i] = []
	for edge: Vector3i in edges:
		if not lot.grid.edge_in_bounds(edge):
			return _result("Fora do terreno")
		if lot.fences.has(edge):
			return _result("Há uma cerca aí")
		if lot.walls.has(edge):
			continue
		if lot.is_water(LotEdges.cell_a(edge)) and lot.is_water(LotEdges.cell_b(edge)):
			return _result("Tem uma piscina no caminho")
		var first: int = lot.grid.occupant(LotEdges.cell_a(edge))
		if first != 0 and first == lot.grid.occupant(LotEdges.cell_b(edge)):
			return _result("Tem um móvel no caminho")
		added.append(edge)
	if floor_id != LotState.POOL and cells.any(func(c: Vector2i) -> bool: return lot.is_water(c)):
		return _result("Tem uma piscina no caminho")
	if floor_id == LotState.POOL:
		return _result("Desenhe a piscina com a ferramenta Piso")
	var floored: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if lot.grid.in_bounds(cell) and lot.floors.get(cell, "") != floor_id:
			floored.append(cell)
	if added.is_empty() and floored.is_empty():
		return _result("Arraste para desenhar")
	var cost: int = added.size() * wall_price() + _floor_cost(floored, floor_id)
	var paint_id: String = str(_world.config("config.build").get("default_paint", ""))
	return _apply(cost, preview, func() -> void:
		for edge: Vector3i in added:
			_world.lot.add_wall(edge, paint_id, paint_id)
		_put_floor(floored, floor_id))


func _floor_cost(cells: Array[Vector2i], floor_id: String) -> int:
	var cost: int = 0
	for cell: Vector2i in cells:
		if _world.lot.floors.has(cell):
			cost -= _refund(_world.library.floors[_world.lot.floors[cell]].price)
		if not floor_id.is_empty():
			cost += _world.library.floors[floor_id].price
	return cost


func _put_floor(cells: Array[Vector2i], floor_id: String) -> void:
	if not cells.is_empty():
		_world.lot.revision += 1
	for cell: Vector2i in cells:
		if floor_id.is_empty():
			_world.lot.floors.erase(cell)
		else:
			_world.lot.floors[cell] = floor_id


func _refund(price: int) -> int:
	if _world.challenge.flag("full_refund"):
		return price
	return floori(price * float(_world.config("config.build").get("demolish_refund_rate", 0.8)))


## Algum quadro está pendurado nessa aresta?
func _leaning_on(edge: Vector3i) -> bool:
	for state: ObjectState in _world.lot.objects.values():
		if not _world.library.objects[state.def_id].on_wall:
			continue
		for cell: Vector2i in LotGrid.footprint_cells(state.cell, state.footprint, state.rotation):
			if LotEdges.between(cell, cell + behind(state.rotation)) == edge:
				return true
	return false


func _result(error: String, cost: int = 0) -> Dictionary:
	return {"error": error, "cost": cost}


func _apply(cost: int, preview: bool, change: Callable) -> Dictionary:
	if not _world.town.at_home():
		return _result(AWAY, cost)
	if cost > _world.funds:
		return _result("Dinheiro insuficiente", cost)
	# Ensaia numa cópia: nada do 1º andar pode ficar no ar.
	var real: LotState = _world.lot
	var trial: LotState = _copy_lot()
	_world.lot = trial
	change.call()
	var problem: String = trial.upper_problem(_world.library)
	_world.lot = real
	if problem.is_empty():
		problem = _area_problem(trial)
	if not problem.is_empty():
		return _result(problem, cost)
	if preview:
		return _result("", cost)
	_remember(-cost)
	change.call()
	_world.funds -= cost
	_world.lot_changed([])
	_world.challenge.check()
	return _result("", cost)


# --- Interno -----------------------------------------------------------------

## Paredes não podem atravessar o objeto; quadros precisam de parede atrás.
func _check_walls(copy: LotState, def: ObjectDef, cells: Array[Vector2i], rotation: int) -> String:
	if def.on_wall:
		for c: Vector2i in cells:
			var edge: Vector3i = LotEdges.between(c, c + behind(rotation))
			if not copy.walls.has(edge) or copy.openings.has(edge):
				return "Precisa de uma parede atrás"
		return ""
	if not def.blocks:
		return ""
	var grid := PathGrid.new(copy, _world.library)
	for c: Vector2i in cells:
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if c + step in cells and grid.has_wall(c, c + step):
				return "Tem uma parede no meio"
	return ""


## uid -> dá para alguém chegar e usar? Objetos sem uso contam como acessíveis.
func _accessible(lot: LotState) -> Dictionary[int, bool]:
	var grid := PathGrid.new(lot, _world.library)
	var sources: Array[Vector2i] = []
	for resident: ResidentState in _world.residents.values():
		if resident.age != "baby":
			sources.append(WorldSim.cell_of(resident.position))
	# Obra sem moradores: chega-se pelo portão.
	if sources.is_empty():
		sources.append(_world.visitors.entry())
	var reach: Dictionary[Vector2i, bool] = grid.reachable(sources)
	var result: Dictionary[int, bool] = {}
	for state: ObjectState in lot.objects.values():
		result[state.uid] = _can_use(grid, reach, state)
	return result


## Algum dos usos do objeto tem um lugar livre e alcançável?
func _can_use(grid: PathGrid, reach: Dictionary[Vector2i, bool], state: ObjectState) -> bool:
	var def: ObjectDef = _world.library.objects[state.def_id]
	if def.interactions.all(func(id: String) -> bool: return _world.library.interactions[id].optional_access):
		return true
	for id: String in def.interactions:
		var interaction: InteractionDef = _world.library.interactions[id]
		for slot: String in interaction.slots:
			if not def.slots.has(slot):
				continue
			var data: Dictionary = def.slots[slot]
			# Sentar/deitar (e a TV, vista de um assento): basta chegar ao lado.
			if str(data["kind"]) != "stand" or not interaction.seat_search.is_empty():
				if grid.approach_cells(state).any(func(c: Vector2i) -> bool: return reach.has(c)):
					return true
				continue
			var at: Vector3 = state.to_world(data["pos"])
			var cell := WorldSim.cell_of(Vector2(at.x, at.z))
			if cell in LotGrid.footprint_cells(state.cell, state.footprint, state.rotation):
				if grid.approach_cells(state).any(func(c: Vector2i) -> bool: return reach.has(c)):
					return true
			elif reach.has(cell) and _clear_line(grid, state, cell):
				return true
	return false


## Sem parede entre o ponto de uso e o objeto.
func _clear_line(grid: PathGrid, state: ObjectState, cell: Vector2i) -> bool:
	var body: Array[Vector2i] = LotGrid.footprint_cells(state.cell, state.footprint, state.rotation)
	var front: Vector3 = Vector3.BACK.rotated(Vector3.UP, state.rotation_radians())
	var back := Vector2i(-roundi(front.x), -roundi(front.z))
	var current: Vector2i = cell
	for i: int in 4:
		if current in body:
			return true
		if grid.has_wall(current, current + back):
			return false
		current += back
	return true


func _copy_lot() -> LotState:
	var errors: Array[String] = []
	return LotState.from_dict(_world.lot.to_dict(), _world.library, _world.new_uid, errors)


## Guarda o estado anterior para desfazer. `funds_delta` = quanto o comando muda o caixa.
func _remember(funds_delta: int) -> void:
	_undo.append({"lot": _world.lot.to_dict(), "funds_delta": funds_delta})
	_redo.clear()
	if _undo.size() > int(_world.config("config.build").get("undo_limit", 50)):
		_undo.pop_front()


func _step(from: Array[Dictionary], to: Array[Dictionary], empty_message: String) -> String:
	if from.is_empty():
		return empty_message
	var entry: Dictionary = from.pop_back()
	var delta: int = entry["funds_delta"]
	if _world.funds - delta < 0:
		from.append(entry)
		return "Dinheiro insuficiente"
	to.append({"lot": _world.lot.to_dict(), "funds_delta": -delta})
	_world.funds -= delta
	_world.restore_lot(entry["lot"] as Dictionary)
	return ""
