class_name ActionRunner
extends RefCounted
## Executa a fila: reserva o slot, anda, faz a ação, libera.
## Reservas não são guardadas à parte: são os slot_uid/slot_name das ações em curso.

const REPLY := "int.social.reply"

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func push(resident: ResidentState, interaction_id: String, target_uid: int, cell: Vector2i,
		source: SimAction.Source) -> SimAction:
	var action := SimAction.new()
	action.uid = _world.new_uid()
	action.interaction_id = interaction_id
	action.target_uid = target_uid
	action.cell = cell
	action.source = source
	resident.queue.append(action)
	resident.idle_minutes = 0
	return action


## Ação obrigatória (colapso): passa na frente e não pode ser cancelada.
func force(resident: ResidentState, interaction_id: String) -> void:
	var current: SimAction = resident.current()
	if current != null and current.phase != SimAction.Phase.QUEUED:
		_finish(resident, current, false)
	var action: SimAction = push(resident, interaction_id, 0, Vector2i.ZERO, SimAction.Source.FORCED)
	resident.queue.erase(action)
	resident.queue.push_front(action)


func cancel(resident: ResidentState, action_uid: int) -> bool:
	for action: SimAction in resident.queue:
		if action.uid == action_uid:
			if not _world.library.interactions[action.interaction_id].cancellable:
				return false
			_finish(resident, action, false)
			return true
	return false


## Encerra uma ação sem concluí-la.
func drop(resident: ResidentState, action: SimAction) -> void:
	if action in resident.queue:
		_finish(resident, action, false)


func drop_autonomous(resident: ResidentState) -> void:
	for action: SimAction in resident.queue.duplicate():
		if action.source == SimAction.Source.AUTO:
			_finish(resident, action, false)


func drop_restricted(resident: ResidentState, tags: Array[String]) -> void:
	for action: SimAction in resident.queue.duplicate():
		var def: InteractionDef = _world.library.interactions[action.interaction_id]
		if def.cancellable and not tags.any(func(tag: String) -> bool: return tag in def.tags):
			_finish(resident, action, false)


func advance(resident: ResidentState) -> void:
	var action: SimAction = resident.current()
	if action == null:
		return
	var def: InteractionDef = _world.library.interactions[action.interaction_id]
	if action.phase == SimAction.Phase.QUEUED or action.phase == SimAction.Phase.WAITING:
		if not _begin(resident, action, def):
			return
	if action.phase == SimAction.Phase.ROUTING:
		_walk(resident, action, def)
	elif action.phase == SimAction.Phase.PERFORMING:
		_perform(resident, action, def)


## Primeiro slot livre do objeto para a interação, ou "".
func free_slot(state: ObjectState, def: InteractionDef, resident_uid: int) -> String:
	var object_def: ObjectDef = _world.library.objects[state.def_id]
	var found: String = ""
	var best: int = 3
	for slot: String in def.slots:
		if object_def.slots.has(slot) and slot_owner(state.uid, slot, resident_uid) == 0:
			# Na cama: a própria, depois uma sem dono, por último a de outra pessoa.
			var owner: int = state.owners.get(slot, 0)
			var rank: int = 0 if owner == resident_uid else (1 if owner == 0 else 2)
			if rank < best:
				found = slot
				best = rank
	return found


## A cama passa a ser de quem deitou primeiro, se ele ainda não tiver uma.
func _claim_bed(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	var state: ObjectState = _world.lot.objects.get(action.slot_uid)
	if not def.asleep or state == null or resident.visit != "" or state.owners.has(action.slot_name) \
			or not "bed" in _world.library.objects[state.def_id].tags:
		return
	for other: ObjectState in _world.lot.objects.values():
		if resident.uid in other.owners.values():
			return
	state.owners[action.slot_name] = resident.uid


## uid de OUTRO morador que reservou o slot, ou 0.
func slot_owner(object_uid: int, slot: String, except_uid: int = 0) -> int:
	for other: ResidentState in _world.residents.values():
		if other.uid == except_uid:
			continue
		var action: SimAction = other.current()
		if action != null and action.slot_uid == object_uid and action.slot_name == slot:
			return other.uid
	return 0


## Célula para onde andar; (-1, -1) se não houver caminho.
func destination(resident: ResidentState, state: ObjectState, def: InteractionDef) -> Vector2i:
	var object_def: ObjectDef = _world.library.objects[state.def_id]
	var slot: String = free_slot(state, def, resident.uid)
	if slot.is_empty():
		slot = def.slots.filter(func(s: String) -> bool: return object_def.slots.has(s))[0]
	var grid: PathGrid = _world.path_grid
	var from: Vector2i = WorldSim.cell_of(resident.position)
	var local: Vector3 = object_def.slots[slot]["pos"]
	var world_pos: Vector3 = state.to_world(local)
	var slot_cell := WorldSim.cell_of(Vector2(world_pos.x, world_pos.z))
	if grid.is_walkable(slot_cell) and _sees_object(state, slot_cell) and not grid.find_path(from, slot_cell).is_empty():
		return slot_cell
	# Quem assiste em pé fica sempre na frente da tela.
	if not def.seat_search.is_empty():
		return _viewing_cell(resident, state, def, Vector2(world_pos.x, world_pos.z))
	# Slot em cima do móvel (cama, vaso): vai até a célula vizinha mais perto.
	var best := Vector2i(-1, -1)
	var best_length: float = INF
	for cell: Vector2i in grid.approach_cells(state):
		var path: Array[Vector2i] = grid.find_path(from, cell)
		if path.is_empty():
			continue
		var length: float = path.size() + Vector2(cell).distance_to(Vector2(slot_cell)) * 0.1
		if length < best_length:
			best = cell
			best_length = length
	return best


## Célula livre na frente do objeto, a mais próxima do lugar ideal; (-1, -1) se não houver.
func _viewing_cell(resident: ResidentState, focus: ObjectState, def: InteractionDef, ideal: Vector2) -> Vector2i:
	var radius: float = float(def.seat_search.get("radius", 3.0))
	var center := Vector2(focus.world_center().x, focus.world_center().z)
	var forward: Vector3 = Vector3.BACK.rotated(Vector3.UP, focus.rotation_radians())
	var front := Vector2(forward.x, forward.z)
	var taken: Array[Vector2i] = []
	for other: ResidentState in _world.residents.values():
		var action: SimAction = other.current()
		if other.uid != resident.uid and action != null and action.target_uid == focus.uid \
				and action.phase != SimAction.Phase.QUEUED:
			taken.append(WorldSim.cell_of(action.pose_position))
	var from: Vector2i = WorldSim.cell_of(resident.position)
	var best := Vector2i(-1, -1)
	var best_distance: float = INF
	var reach: int = ceili(radius) + 1
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var cell: Vector2i = WorldSim.cell_of(center) + Vector2i(dx, dy)
			var offset: Vector2 = WorldSim.cell_center(cell) - center
			var distance: float = WorldSim.cell_center(cell).distance_to(ideal)
			if distance >= best_distance or offset.length() > radius or offset.normalized().dot(front) < 0.7 \
					or cell in taken or not _world.path_grid.is_walkable(cell) or not _sees_object(focus, cell) \
					or _world.path_grid.find_path(from, cell).is_empty():
				continue
			best = cell
			best_distance = distance
	return best


## Não há parede entre a célula e o objeto.
func _sees_object(state: ObjectState, cell: Vector2i) -> bool:
	return LotGrid.footprint_cells(state.cell, state.footprint, state.rotation).any(
			func(body: Vector2i) -> bool: return _world.path_grid.sees(cell, body))


func _begin(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	if def.target == "resident":
		return _begin_talk(resident, action, def)
	if def.pair:
		return _begin_pair(resident, action, def)
	if def.target == "baby":
		return _begin_care(resident, action, def)
	if def.target == "pet":
		return _begin_pet(resident, action, def)
	if def.target == "food":
		return _begin_food(resident, action, def)
	var goal: Vector2i = action.cell
	if def.target == "self":
		goal = WorldSim.cell_of(resident.position)
		_set_pose(action, def, resident.position, 0.0, resident.facing)
	elif def.target == "object":
		var state: ObjectState = _world.lot.objects.get(action.target_uid)
		if state == null:
			_finish(resident, action, false)
			return false
		var slot: String = free_slot(state, def, resident.uid)
		var seat: Dictionary = {}
		if not def.seat_search.is_empty():
			seat = _find_seat(resident, state, def)
		if slot.is_empty() and seat.is_empty():
			# Jogador espera a vez (com limite); autônomo desiste.
			action.phase = SimAction.Phase.WAITING
			action.route_minutes += 1
			if action.source != SimAction.Source.PLAYER or action.route_minutes > _timeout():
				_give_up(resident, action, def, "está em uso")
			return false
		if seat.is_empty():
			goal = destination(resident, state, def)
			action.slot_uid = state.uid
			action.slot_name = slot
			_pose_at_slot(action, def.anim, state, slot, goal)
		else:
			var seat_state: ObjectState = seat["state"]
			goal = seat["cell"]
			action.slot_uid = seat_state.uid
			action.slot_name = seat["slot"]
			_pose_at_slot(action, StringName(str(def.seat_search.get("anim", "sit"))), seat_state, action.slot_name, goal)
	var path: Array[Vector2i] = []
	if def.target != "self" and goal.x >= 0:
		path = _world.path_grid.find_path(WorldSim.cell_of(resident.position), goal)
	if def.target != "self" and path.is_empty():
		_give_up(resident, action, def, "não tem caminho")
		return false
	_route(resident, action, path)
	return true


## Comida e louça: o lugar quem escolhe é o FoodService.
func _begin_food(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	var goal: Vector2i = _world.food.place(resident, action, def)
	if goal.x < 0:
		_give_up(resident, action, def, "não deu")
		return false
	_route(resident, action, _world.path_grid.find_path(WorldSim.cell_of(resident.position), goal))
	return true


func _route(resident: ResidentState, action: SimAction, path: Array[Vector2i]) -> void:
	action.path = PackedVector2Array()
	for i: int in path.size():
		# Pula o centro da célula atual se o próximo ponto é vizinho direto.
		if i > 0 or resident.position.distance_to(WorldSim.cell_center(path[0])) > 0.01:
			action.path.append(WorldSim.cell_center(path[i]))
	action.path_index = 0
	action.phase = SimAction.Phase.ROUTING


# --- Conversas ---------------------------------------------------------------
# Quem começa tem a ação "int.social.*"; o outro ganha "int.social.reply".
# Os dois andam até células vizinhas, esperam um ao outro e ficam de frente.

func _begin_talk(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	var other: ResidentState = _world.residents.get(action.target_uid)
	var social: SocialDef = _world.library.socials.get(def.id)
	if other == null or social == null or not _world.social.refusal(resident, other, social).is_empty():
		_give_up(resident, action, def, "não deu")
		return false
	if not _world.social.available(other):
		action.phase = SimAction.Phase.WAITING
		action.route_minutes += 1
		if action.source != SimAction.Source.PLAYER or action.route_minutes > _timeout():
			_give_up(resident, action, def, "%s está com outra coisa" % other.name)
		return false
	var spots: Array = _meeting_spots(resident, other)
	if spots.is_empty():
		_give_up(resident, action, def, "não tem caminho")
		return false
	var current: SimAction = other.current()
	if current != null and current.phase != SimAction.Phase.QUEUED:
		_finish(other, current, false)
	var reply: SimAction = push(other, REPLY, resident.uid, Vector2i.ZERO, SimAction.Source.AUTO)
	other.queue.erase(reply)
	other.queue.push_front(reply)
	reply.link_uid = action.uid
	action.link_uid = reply.uid
	_route(resident, action, spots[0])
	_route(other, reply, spots[1])
	return true


## Caminhos [de a, de b] até duas células vizinhas sem parede, perto do meio.
func _meeting_spots(a: ResidentState, b: ResidentState) -> Array:
	var grid: PathGrid = _world.path_grid
	var from_a: Vector2i = WorldSim.cell_of(a.position)
	var from_b: Vector2i = WorldSim.cell_of(b.position)
	var middle := Vector2i((Vector2(from_a + from_b) * 0.5).round())
	# Em andares diferentes, quem chama vai até o outro.
	if grid_level(from_a) != grid_level(from_b):
		middle = from_b
	var taken: Array[Vector2i] = []
	for other: ResidentState in _world.residents.values():
		if other.uid != a.uid and other.uid != b.uid and other.off_lot.is_empty():
			var action: SimAction = other.current()
			var at: Vector2 = other.position
			if action != null and not action.path.is_empty():
				at = action.path[action.path.size() - 1]
			taken.append(WorldSim.cell_of(at))
	for radius: int in 7:
		var best: Array = []
		var best_length: int = 1000000
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var first: Vector2i = middle + Vector2i(dx, dy)
				if first in taken or not grid.is_walkable(first):
					continue
				var path_a: Array[Vector2i] = grid.find_path(from_a, first)
				if path_a.is_empty():
					continue
				for step: Vector2i in PathGrid.DIRECTIONS:
					var second: Vector2i = first + step
					if second in taken or not grid.is_walkable(second) or grid.has_wall(first, second):
						continue
					var path_b: Array[Vector2i] = grid.find_path(from_b, second)
					if not path_b.is_empty() and path_a.size() + path_b.size() < best_length:
						best = [path_a, path_b]
						best_length = path_a.size() + path_b.size()
		if not best.is_empty():
			return best
	return []


func grid_level(cell: Vector2i) -> int:
	return _world.lot.grid.level_of(cell)


# --- Cama a dois ---------------------------------------------------------------

## Quem começa leva o par junto; os dois se deitam na cama de casal.
func _begin_pair(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	var bed: ObjectState = _world.lot.objects.get(action.target_uid)
	if bed == null or action.link_uid != 0 or not _world.life.try_refusal(resident, bed).is_empty():
		_give_up(resident, action, def, "não deu")
		return false
	var other: ResidentState = _world.residents[_world.relations.partner_of(resident.uid)]
	var current: SimAction = other.current()
	if current != null and current.phase != SimAction.Phase.QUEUED:
		_finish(other, current, false)
	var joined: SimAction = push(other, def.id, bed.uid, Vector2i.ZERO, SimAction.Source.AUTO)
	other.queue.erase(joined)
	other.queue.push_front(joined)
	action.partner_uid = other.uid
	joined.partner_uid = resident.uid
	action.link_uid = joined.uid
	joined.link_uid = action.uid
	for side: Array in [[resident, action, "sleep"], [other, joined, "sleep_2"]]:
		var who: ResidentState = side[0]
		var mine: SimAction = side[1]
		var goal: Vector2i = destination(who, bed, def)
		var path: Array[Vector2i] = []
		if goal.x >= 0:
			path = _world.path_grid.find_path(WorldSim.cell_of(who.position), goal)
		if path.is_empty():
			_give_up(resident, action, def, "não tem caminho")
			return false
		mine.slot_uid = bed.uid
		mine.slot_name = side[2]
		_pose_at_slot(mine, def.anim, bed, mine.slot_name, goal)
		_route(who, mine, path)
	return true


func _pair(resident: ResidentState, action: SimAction) -> void:
	var other_action: SimAction = linked(action)
	if other_action == null:
		_finish(resident, action, false)
		return
	# Só quem começou conta o tempo, depois que os dois chegaram.
	if action.uid > other_action.uid or other_action.phase != SimAction.Phase.PERFORMING:
		return
	action.elapsed += 1
	other_action.elapsed = action.elapsed
	if action.elapsed >= action.duration:
		_world.life.conceive(resident, _world.residents[action.partner_uid])
		_finish(resident, action, true)


# --- Bichinhos -------------------------------------------------------------------

func _begin_pet(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	var pet: PetState = _world.pets.pets.get(action.target_uid)
	var goal := Vector2i(-1, -1)
	if pet != null and _world.pets.refusal(resident, def, pet.uid).is_empty():
		goal = _world.pets.meeting_cell(resident, pet, def)
	if goal.x < 0:
		_give_up(resident, action, def, "não deu")
		return false
	_world.pets.hold(pet, resident.uid)
	_route(resident, action, _world.path_grid.find_path(WorldSim.cell_of(resident.position), goal))
	return true


# --- Bebê ------------------------------------------------------------------------

## Célula de onde se cuida do bebê; (-1, -1) se não houver caminho.
func care_cell(resident: ResidentState, baby: ResidentState) -> Vector2i:
	var grid: PathGrid = _world.path_grid
	var from: Vector2i = WorldSim.cell_of(resident.position)
	var spot: Vector2i = WorldSim.cell_of(baby.position)
	var cells: Array[Vector2i] = []
	var crib: ObjectState = _world.life.crib_of(baby.uid)
	if crib != null:
		cells = grid.approach_cells(crib)
	else:
		for step: Vector2i in PathGrid.DIRECTIONS:
			if grid.is_walkable(spot + step) and not grid.has_wall(spot, spot + step):
				cells.append(spot + step)
	var best := Vector2i(-1, -1)
	var best_length: int = 1000000
	for cell: Vector2i in cells:
		var path: Array[Vector2i] = grid.find_path(from, cell)
		if not path.is_empty() and path.size() < best_length:
			best = cell
			best_length = path.size()
	return best


func _begin_care(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	var baby: ResidentState = _world.residents.get(action.target_uid)
	var goal := Vector2i(-1, -1)
	if baby != null and baby.age == "baby":
		goal = care_cell(resident, baby)
	if goal.x < 0:
		_give_up(resident, action, def, "não deu")
		return false
	_route(resident, action, _world.path_grid.find_path(WorldSim.cell_of(resident.position), goal))
	return true


func _care(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	var baby: ResidentState = _world.residents.get(action.target_uid)
	if baby == null or baby.age != "baby":
		_finish(resident, action, false)
		return
	action.elapsed += 1
	for need_id: String in def.per_minute:
		_world.change_need(baby, need_id, def.per_minute[need_id])
	if action.elapsed >= action.duration or baby.needs[def.until_full] >= 99.999:
		_finish(resident, action, true)


## A ação do outro lado da conversa (ou do par), ou null.
func linked(action: SimAction) -> SimAction:
	var other: ResidentState = _world.residents.get(action.partner_uid if action.partner_uid != 0 else action.target_uid)
	if other != null:
		for entry: SimAction in other.queue:
			if entry.uid == action.link_uid:
				return entry
	return null


## Chegou ao ponto de encontro: começa quando os dois estiverem lá.
func _meet(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	var other_action: SimAction = linked(action)
	if other_action == null:
		_finish(resident, action, false)
		return
	if other_action.path_index < other_action.path.size():
		return
	var other: ResidentState = _world.residents[action.target_uid]
	var lead: SimAction = other_action if action.interaction_id == REPLY else action
	var reply: SimAction = action if action.interaction_id == REPLY else other_action
	var starter: ResidentState = other if action.interaction_id == REPLY else resident
	var listener: ResidentState = resident if action.interaction_id == REPLY else other
	var social: SocialDef = _world.library.socials[lead.interaction_id]
	lead.outcome = 1 if _world.rng.randf() < _world.social.chance(starter, listener, social) else -1
	reply.outcome = lead.outcome
	lead.topic = lead.interaction_id
	reply.topic = lead.interaction_id
	for side: Array in [[starter, lead, listener], [listener, reply, starter]]:
		var who: ResidentState = side[0]
		var mine: SimAction = side[1]
		var toward: Vector2 = (side[2] as ResidentState).position - who.position
		var facing: float = atan2(toward.x, toward.y) if toward.length() > 0.01 else who.facing
		mine.phase = SimAction.Phase.PERFORMING
		mine.elapsed = 0
		mine.duration = _world.library.interactions[lead.interaction_id].max_minutes
		_set_pose(mine, _world.library.interactions[mine.interaction_id], who.position, 0.0, facing)
		who.facing = mine.pose_facing
		_world.action_started.emit(who.uid, mine.interaction_id)


## Só quem começou conta o tempo; os ganhos valem para os dois.
func _talk(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	var other_action: SimAction = linked(action)
	if other_action == null:
		_finish(resident, action, false)
		return
	if def.id == REPLY:
		return
	var other: ResidentState = _world.residents[action.target_uid]
	var social: SocialDef = _world.library.socials[def.id]
	action.elapsed += 1
	other_action.elapsed = action.elapsed
	var factor: float = 1.0
	if action.outcome < 0:
		factor = float(_world.config("config.social").get("refusal_need_factor", 0.5))
	for need_id: String in def.per_minute:
		_world.change_need(resident, need_id, def.per_minute[need_id] * factor)
		_world.change_need(other, need_id, def.per_minute[need_id] * factor)
	if action.elapsed >= action.duration:
		_world.social.apply(resident, other, social, action.outcome > 0)
		_finish(resident, action, true)




func _walk(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	action.route_minutes += 1
	if action.route_minutes > _timeout():
		_give_up(resident, action, def, "demorou demais para chegar")
		return
	var budget: float = float(_world.config("config.sim").get("walk_meters_per_minute", 1.6))
	if resident.age == "elder":
		budget *= float(_world.life.rules().get("elder_walk_factor", 0.75))
	var full_budget: float = budget
	while budget > 0.0 and action.path_index < action.path.size():
		var next: Vector2 = action.path[action.path_index]
		var cell := WorldSim.cell_of(next)
		if not _world.path_grid.is_walkable(cell):
			# O lote mudou no caminho: refaz a rota.
			_release(action)
			action.phase = SimAction.Phase.QUEUED
			return
		var distance: float = resident.position.distance_to(next)
		# Escada: a subida (ou descida) leva um minuto inteiro.
		if _world.lot.grid.level_of_point(resident.position) != _world.lot.grid.level_of_point(next):
			if budget < full_budget - 0.001:
				break
			resident.facing = WorldSim.exact(atan2(next.x - resident.position.x, next.y - resident.position.y
					+ (1.0 if next.y < resident.position.y else -1.0) * _world.lot.grid.level_offset))
			resident.position = next
			resident.trail.append(next)
			action.path_index += 1
			break
		if distance > 0.001:
			resident.facing = WorldSim.exact(atan2(next.x - resident.position.x, next.y - resident.position.y))
		if distance <= budget:
			resident.position = next
			budget -= distance
			action.path_index += 1
		else:
			resident.position = resident.position.move_toward(next, budget)
			budget = 0.0
		resident.trail.append(resident.position)
	if action.path_index >= action.path.size():
		if def.target == "resident":
			_meet(resident, action, def)
		else:
			_arrive(resident, action, def)


func _arrive(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	if def.price > 0 and resident.visit == "":
		if _world.funds < def.price:
			_give_up(resident, action, def, "dinheiro insuficiente")
			return
		_world.funds -= def.price
	action.phase = SimAction.Phase.PERFORMING
	action.elapsed = 0
	action.duration = def.max_minutes
	if def.min_minutes < def.max_minutes:
		action.duration = _world.rng.randi_range(def.min_minutes, def.max_minutes)
	if def.target == "pet" and _world.pets.pets.has(action.target_uid):
		var at: Vector2 = _world.pets.pets[action.target_uid].position - resident.position
		_set_pose(action, def, resident.position, 0.0, atan2(at.x, at.y) if at.length() > 0.01 else resident.facing)
	elif def.target == "baby" and _world.residents.has(action.target_uid):
		var toward: Vector2 = _world.residents[action.target_uid].position - resident.position
		_set_pose(action, def, resident.position, 0.0, atan2(toward.x, toward.y))
	elif not def.target in ["object", "food"]:
		_set_pose(action, def, resident.position, 0.0, resident.facing)
	resident.facing = action.pose_facing
	resident.last_interaction = def.id
	if not _world.food.started(resident, action, def):
		_give_up(resident, action, def, "dinheiro insuficiente")
		return
	_claim_bed(resident, action, def)
	_world.apply_effects(resident, def.effects_on_start)
	_world.action_started.emit(resident.uid, def.id)
	if action.duration <= 0:
		_finish(resident, action, true)


func _perform(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	if def.target == "resident":
		_talk(resident, action, def)
		return
	if def.pair:
		_pair(resident, action)
		return
	if def.target == "baby":
		_care(resident, action, def)
		return
	if def.target == "pet" and not _world.pets.perform(resident, action, def):
		_finish(resident, action, false)
		return
	action.elapsed += 1
	if def.target == "food":
		_world.food.perform(resident, action, def)
	if action.elapsed > def.delay_minutes:
		var quality: float = 1.0
		var target: ObjectState = _world.lot.objects.get(action.target_uid)
		if target != null:
			quality = _world.library.objects[target.def_id].quality
		for need_id: String in def.per_minute:
			var rate: float = def.per_minute[need_id]
			if def.id == "int.weather.puddles" and resident.age == "child":
				rate *= float(_world.climate.rules().get("child_puddle_factor", 1.0))
			if rate > 0.0:
				var cell := Vector2i(resident.position.floor())
				rate *= quality * _world.skills.gain_factor(resident, def.skill, need_id) * TraitRules.gain_factor(
						_world.library, resident, need_id, _world.climate.is_outdoor(cell), _world.town.at_home())
			_world.change_need(resident, need_id, rate)
	if not def.skill.is_empty():
		_world.skills.train(resident, def.skill)
	var done: bool = action.elapsed >= action.duration
	var sleeping_through: bool = not def.sleep_through.is_empty() and InteractionDef.in_hours(
			_world.hour(), int(def.sleep_through["from"]), int(def.sleep_through["to"]))
	# Treino pedido pelo jogador não para só porque a diversão encheu.
	var training: bool = not def.skill.is_empty() and action.source == SimAction.Source.PLAYER \
			and def.per_minute.has("need.fun")
	if not def.until_full.is_empty() and not sleeping_through and not training:
		done = done or resident.needs[def.until_full] >= _world.library.needs[def.until_full].max_value - 0.001
	if not def.wake.is_empty():
		var hour: int = _world.hour()
		done = done or (hour >= int(def.wake["from_hour"]) and hour < int(def.wake["to_hour"])
				and action.elapsed >= int(def.wake.get("min_minutes", 0))
				and resident.needs[str(def.wake["need"])] >= float(def.wake["value"]))
	if done:
		_finish(resident, action, true)


func _finish(resident: ResidentState, action: SimAction, completed: bool) -> void:
	var def: InteractionDef = _world.library.interactions[action.interaction_id]
	if action.phase == SimAction.Phase.PERFORMING:
		_world.apply_effects(resident, def.effects_on_finish, not completed)
	resident.queue.erase(action)
	resident.idle_minutes = 0
	_world.action_finished.emit(resident.uid, def.id, completed)
	if completed and action.guest_uid != 0:
		_world.visitors.invite(action.guest_uid)
	if completed:
		_completed(resident, action, def)
	# Uma conversa acaba para os dois lados.
	if action.link_uid != 0:
		var other_action: SimAction = linked(action)
		if other_action != null:
			_finish(_world.residents[action.partner_uid if action.partner_uid != 0 else action.target_uid],
					other_action, completed)


## O que uma ação concluída deixa para a vida do morador.
func _completed(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	_world.wants.on_action(resident, def.id)
	var used: ObjectState = _world.lot.objects.get(action.target_uid)
	if def.toggles_light and used != null:
		used.lit = not used.lit
	if def.edits_look:
		_world.look_requested.emit(resident.uid)
	if def.changes_clothes:
		var clothes: Array = _world.config("config.creator").get("cloth_colors", [])
		if not clothes.is_empty():
			resident.appearance.top_color = Color(str(clothes[_world.rng.randi_range(0, clothes.size() - 1)]))
	_world.parties.on_action(resident, action, def)
	_world.food.completed(resident, action, def)
	_world.village.on_action(resident, action, def)
	if def.target == "pet":
		_world.pets.completed(resident, action, def)
	elif def.id == "int.weather.snowman":
		_world.climate.build_snowman(resident)
	elif def.id == "int.phone.pet":
		_world.pets.finish_adoption(action.topic)
	elif def.id == "int.mess.clean":
		_world.pets.clean(action.target_uid)
	elif def.id == Lifecycle.ADOPT:
		_world.life.adopt(resident)
	elif def.id in WorldSim.JOB_INTERACTIONS.values():
		_world.work.hire(resident, action.topic)
	elif def.id == str(_world.work.school().get("homework_interaction", "")):
		_world.work.homework_done(resident)


func _give_up(resident: ResidentState, action: SimAction, def: InteractionDef, why: String) -> void:
	if action.source == SimAction.Source.PLAYER:
		_world.notify("%s desistiu de \"%s\": %s." % [resident.name, def.display_name, why])
	_finish(resident, action, false)


func _release(action: SimAction) -> void:
	action.slot_uid = 0
	action.slot_name = ""


func _timeout() -> int:
	return int(_world.config("config.sim").get("route_timeout_minutes", 60))


func _set_pose(action: SimAction, def: InteractionDef, position: Vector2, height: float, facing: float) -> void:
	action.anim = def.anim
	action.pose_position = position
	action.pose_height = WorldSim.exact(height)
	action.pose_facing = WorldSim.exact(facing)


func _pose_at_slot(action: SimAction, anim: StringName, state: ObjectState, slot: String, goal: Vector2i) -> void:
	var data: Dictionary = _world.library.objects[state.def_id].slots[slot]
	var local: Vector3 = data["pos"]
	var at: Vector3 = state.to_world(local)
	action.anim = anim
	action.pose_position = Vector2(at.x, at.z)
	action.pose_height = WorldSim.exact(local.y)
	action.pose_facing = WorldSim.exact(wrapf(state.rotation_radians() + deg_to_rad(float(data["facing"])), -PI, PI))
	# Lugar de ficar em pé ocupado por outro móvel: usa de onde conseguiu chegar.
	var occupant: int = _world.lot.grid.occupant(WorldSim.cell_of(action.pose_position))
	if str(data.get("kind", "stand")) == "stand" and occupant != 0 and occupant != state.uid and goal.x >= 0:
		action.pose_position = WorldSim.cell_center(goal)
		var center: Vector3 = state.world_center()
		action.pose_facing = WorldSim.exact(atan2(center.x - action.pose_position.x, center.z - action.pose_position.y))


## Assento livre perto, na frente do objeto e virado para ele (ex.: sofá e TV).
func _find_seat(resident: ResidentState, focus: ObjectState, def: InteractionDef) -> Dictionary:
	var tag: String = str(def.seat_search.get("tag", "seat"))
	var radius: float = float(def.seat_search.get("radius", 3.0))
	var center: Vector3 = focus.world_center()
	var front: Vector3 = Vector3.BACK.rotated(Vector3.UP, focus.rotation_radians())  # +Z local
	var best: Dictionary = {}
	var best_distance: float = INF
	for state: ObjectState in _world.lot.objects.values():
		var object_def: ObjectDef = _world.library.objects[state.def_id]
		if not tag in object_def.tags:
			continue
		for slot: String in object_def.slots:
			if slot_owner(state.uid, slot, resident.uid) != 0:
				continue
			var local: Vector3 = object_def.slots[slot]["pos"]
			var at: Vector3 = state.to_world(local)
			var to_focus := Vector3(center.x - at.x, 0, center.z - at.z)
			var distance: float = to_focus.length()
			var facing: float = state.rotation_radians() + deg_to_rad(float(object_def.slots[slot]["facing"]))
			if distance > radius or distance >= best_distance or front.dot(-to_focus) <= 0.0 \
					or Vector3.BACK.rotated(Vector3.UP, facing).dot(to_focus.normalized()) < 0.7:
				continue
			if not _sees_object(focus, WorldSim.cell_of(Vector2(at.x, at.z))):
				continue
			var from: Vector2i = WorldSim.cell_of(resident.position)
			for cell: Vector2i in _world.path_grid.approach_cells(state):
				if not _world.path_grid.find_path(from, cell).is_empty():
					best = {"state": state, "slot": slot, "cell": cell}
					best_distance = distance
					break
	return best
