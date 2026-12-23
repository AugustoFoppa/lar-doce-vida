class_name Visitors
extends RefCounted
## Vizinhos: campainha, convite por telefone, visita e despedida. Sem nós.
## Fora do lote eles ficam em `WorldSim.away`.

signal doorbell_rang(resident_uid: int)

const WALK := "int.move.here"

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()
## {"uid", "at"}: convidados a caminho.
var invites: Array[Dictionary] = []
## Minuto da próxima campainha de hoje (-1 = hoje ninguém vem).
var next_ring: int = -1


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


## Cria os vizinhos (fora do lote) a partir de config.neighbors.
func create_neighbors() -> void:
	invites.clear()
	next_ring = -1
	for entry: Variant in _world.config("config.neighbors").get("list", []) as Array:
		var data: Dictionary = entry
		var who := ResidentState.new()
		who.uid = _world.new_uid()
		who.name = str(data.get("name", "?"))
		who.neighbor_id = str(data.get("id", ""))
		who.age = str(data.get("age", "adult"))
		who.gender = str(data.get("gender", "x"))
		who.appearance = CharacterAppearance.from_dict(data.get("appearance", {}) as Dictionary)
		for def: NeedDef in _world.library.sorted_needs():
			who.needs[def.id] = def.start_value
		_world.away[who.uid] = who


## Onde o visitante espera: do lado de fora da porta de entrada.
func porch() -> Vector2i:
	var rooms: RoomMap = _world.rooms()
	for edge: Vector3i in _world.lot.openings:
		var opening: BuildDef = _world.library.openings.get(_world.lot.openings[edge])
		if opening == null or opening.kind != "door" or edge.y > _world.lot.grid.size.y:
			continue
		var after := Vector2i(edge.x, edge.y)
		var before: Vector2i = after - (Vector2i(0, 1) if edge.z == LotEdges.HORIZONTAL else Vector2i(1, 0))
		for pair: Array in [[before, after], [after, before]]:
			var outside: Vector2i = pair[0]
			if rooms.room_at(outside) == null and rooms.room_at(pair[1] as Vector2i) != null \
					and _world.path_grid.is_walkable(outside):
				return outside
	return entry()


## Por onde se chega e se vai embora.
func entry() -> Vector2i:
	var size: Vector2i = _world.lot.grid.size
	@warning_ignore("integer_division")
	var cell := Vector2i(size.x / 2, size.y - 1)
	return cell if _world.path_grid.is_walkable(cell) else _world.path_grid.nearest_walkable(cell)


## O vizinho que está na porta esperando resposta, ou null.
func waiting() -> ResidentState:
	for who: ResidentState in _world.residents.values():
		if who.visit == ResidentState.VISIT_DOOR:
			return who
	return null


func tick() -> void:
	var config: Dictionary = _world.config("config.social")
	var minute: int = _world.minute
	# Campainha e convites só com a família em casa.
	if _world.town.at_home():
		_doorstep(config, minute)
	_countdown()


func _doorstep(config: Dictionary, minute: int) -> void:
	if minute % SimClock.MINUTES_PER_DAY == 0 or (next_ring < 0 and minute % SimClock.MINUTES_PER_DAY == 1):
		_plan_day(config)
	if next_ring >= 0 and minute >= next_ring:
		next_ring = -1
		# Ninguém toca a campainha no meio de uma festa.
		if not _world.parties.running():
			_ring(config)
	for invite: Dictionary in invites.duplicate():
		if minute >= int(invite["at"]):
			invites.erase(invite)
			var guest: ResidentState = arrive(int(invite["uid"]))
			if guest != null:
				_welcome(guest, config)


## Quem está de visita conta o tempo e vai embora.
func _countdown() -> void:
	for who: ResidentState in _world.residents.values():
		match who.visit:
			ResidentState.VISIT_DOOR, ResidentState.VISIT_INSIDE:
				who.visit_minutes -= 1
				if who.visit_minutes <= 0:
					leave(who.uid)
			ResidentState.VISIT_LEAVING:
				who.visit_minutes -= 1
				if who.queue.is_empty() or who.visit_minutes <= 0:
					_depart(who)


func _plan_day(config: Dictionary) -> void:
	next_ring = -1
	if _world.away.is_empty() or _world.rng.randf() >= float(config.get("visit_chance_per_day", 0.3)):
		return
	@warning_ignore("integer_division")
	var day_start: int = _world.minute / SimClock.MINUTES_PER_DAY * SimClock.MINUTES_PER_DAY
	next_ring = day_start + _world.rng.randi_range(int(config.get("visit_from_hour", 14)) * 60,
			int(config.get("visit_to_hour", 20)) * 60)


func _ring(config: Dictionary) -> void:
	if waiting() != null or _world.away.is_empty():
		return
	var ids: Array = _world.away.keys()
	var who: ResidentState = arrive(ids[_world.rng.randi_range(0, ids.size() - 1)])
	who.visit = ResidentState.VISIT_DOOR
	who.visit_minutes = int(config.get("door_wait_minutes", 60))
	_world.runner.push(who, WALK, 0, porch(), SimAction.Source.FORCED)
	_world.notify("Ding-dong! %s está na porta." % who.name)
	doorbell_rang.emit(who.uid)


## O jogador abre a porta (ou não).
func answer(accept: bool) -> void:
	var who: ResidentState = waiting()
	if who == null:
		return
	if accept:
		_welcome(who, _world.config("config.social"))
	else:
		leave(who.uid)


func _welcome(who: ResidentState, config: Dictionary) -> void:
	who.visit = ResidentState.VISIT_INSIDE
	who.visit_minutes = int(config.get("visit_minutes", 180))
	who.needs["need.social"] = 40.0
	who.needs["need.fun"] = 50.0
	drop_actions(who)
	_world.notify("%s entrou para uma visita." % who.name)


## Convite por telefone: chega daqui a pouco.
func invite(resident_uid: int) -> void:
	if not _world.away.has(resident_uid) or invites.any(func(i: Dictionary) -> bool: return int(i["uid"]) == resident_uid):
		return
	var delay: int = int(_world.config("config.social").get("invite_delay_minutes", 30))
	invites.append({"uid": resident_uid, "at": _world.minute + delay})
	_world.notify("%s aceitou o convite e já vem." % _world.away[resident_uid].name)


## Vai embora andando.
func leave(resident_uid: int) -> void:
	var who: ResidentState = _world.residents.get(resident_uid)
	if who == null or who.visit == "" or who.visit == ResidentState.VISIT_LEAVING:
		return
	drop_actions(who)
	who.visit = ResidentState.VISIT_LEAVING
	who.visit_minutes = 60
	_world.runner.push(who, WALK, 0, entry(), SimAction.Source.FORCED)


func drop_actions(who: ResidentState) -> void:
	for action: SimAction in who.queue.duplicate():
		_world.runner.drop(who, action)


func arrive(resident_uid: int) -> ResidentState:
	var who: ResidentState = _world.away.get(resident_uid)
	if who == null:
		return null
	_world.away.erase(resident_uid)
	_world.residents[resident_uid] = who
	who.position = WorldSim.cell_center(entry())
	who.trail = PackedVector2Array([who.position])
	who.queue.clear()
	return who


func _depart(who: ResidentState) -> void:
	drop_actions(who)
	who.visit = ""
	_world.residents.erase(who.uid)
	_world.away[who.uid] = who
