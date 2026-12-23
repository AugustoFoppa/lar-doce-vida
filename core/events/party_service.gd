class_name PartyService
extends RefCounted
## Festas e eventos: convite, chegada, metas, medalha e recompensa. Sem nós;
## números em config.parties. Só há um evento marcado por vez.

signal ended(result: Dictionary)

## {} sem evento. Campos: id, host, guests, venue, start, end, running,
## arrivals {uid em texto: minuto}, progress [lista de quem contou, por meta],
## temp [uids dos objetos montados], slot (onde foram montados).
var party: Dictionary = {}
## Último resultado: {"id", "name", "medal" 0..3, "met", "minute"}.
var last: Dictionary = {}

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.parties")


func reset() -> void:
	party = {}
	last = {}


func event(id: String) -> Dictionary:
	for entry: Variant in rules()["events"] as Array:
		if str((entry as Dictionary)["id"]) == id:
			return entry
	return {}


func running() -> bool:
	return bool(party.get("running", false))


func is_guest(uid: int) -> bool:
	return running() and uid in (party["guests"] as Array)


## Anfitrião, convidados e quem mais da família estiver por perto.
func is_participant(who: ResidentState) -> bool:
	return running() and (who.uid in (party["guests"] as Array) or (who.visit == "" and who.neighbor_id.is_empty()))


# --- Marcar --------------------------------------------------------------------

## Quem pode ser convidado: vizinhos e gente da casa (menos o anfitrião e bebês).
func invitable(host_uid: int) -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for who: ResidentState in _world.household_members() + _world.town.npcs():
		if who.uid != host_uid and who.age != "baby":
			result.append(who)
	return result


## Chance de o convidado aceitar (quem mora junto sempre vai).
func accept_chance(host_uid: int, guest: ResidentState) -> float:
	if guest.neighbor_id.is_empty() or _world.relations.partner_of(host_uid) == guest.uid:
		return 1.0
	return clampf(float(rules()["accept_base"]) + _world.relations.friendship(host_uid, guest.uid) / 200.0, 0.0, 1.0)


## "" se dá para marcar, senão o motivo.
func refusal(event_id: String, host_uid: int, guests: Array, venue: String) -> String:
	var data: Dictionary = event(event_id)
	if data.is_empty():
		return "Evento desconhecido"
	if not party.is_empty():
		return "Já há um evento marcado"
	var host: ResidentState = _world.residents.get(host_uid)
	if host == null or not host.neighbor_id.is_empty() or host.visit != "":
		return "Escolha quem organiza"
	if not _world.town.at_home():
		return "Organize de casa"
	if not host.age in (data["host_ages"] as Array):
		return "Não é para essa idade"
	if not venue in (data["venues"] as Array):
		return "Esse evento não cabe nesse lugar"
	if _world.funds < int(data["cost"]):
		return "Dinheiro insuficiente"
	var limit: int = int(data.get("max_guests", rules()["max_guests"]))
	if guests.is_empty():
		return "Convide alguém"
	if guests.size() > limit:
		return "No máximo %d convidado(s)" % limit
	var known: Array = invitable(host_uid).map(func(who: ResidentState) -> int: return who.uid)
	if not guests.all(func(uid: Variant) -> bool: return uid in known):
		return "Convidado inválido"
	if bool(data.get("romantic", false)) and not _world.social.romance_allowed(host, _world.person(guests[0])):
		return "Romance não é possível"
	if data.has("needs_partner"):
		var partner: int = _world.relations.partner_of(host_uid)
		if partner == 0 or _world.relations.bond(host_uid, partner) != str(data["needs_partner"]):
			return "Precisa estar namorando"
		if not partner in guests:
			return "Convide o seu par"
	return ""


## Marca o evento (e cobra). Devolve "" ou o motivo de não dar.
func organize(event_id: String, host_uid: int, guests: Array, delay_minutes: int = 0, venue: String = "home") -> String:
	var reason: String = refusal(event_id, host_uid, guests, venue)
	if not reason.is_empty():
		return reason
	var data: Dictionary = event(event_id)
	var coming: Array = []
	for uid: int in guests:
		var guest: ResidentState = _world.person(uid)
		if _world.rng.randf() < accept_chance(host_uid, guest):
			coming.append(uid)
		else:
			_world.notify("%s não vai poder ir." % guest.name)
	if coming.is_empty():
		return "Ninguém pôde ir"
	_world.funds -= int(data["cost"])
	var progress: Array = []
	for goal: Variant in data["goals"] as Array:
		progress.append([])
	party = {"id": event_id, "host": host_uid, "guests": coming, "venue": venue,
			"start": _world.minute + maxi(delay_minutes, 0), "end": 0, "running": false,
			"arrivals": {}, "progress": progress, "temp": [], "slot": ""}
	if delay_minutes > 0:
		_world.notify("Evento na agenda: %s! %d convidado(s) confirmaram." % [data["name"], coming.size()])
	else:
		_start()
	return ""


# --- Andamento -----------------------------------------------------------------

func tick() -> void:
	if party.is_empty():
		return
	if not running():
		if _world.minute >= int(party["start"]):
			_start()
		return
	# Quem vai embora do lugar da festa encerra a festa.
	if _world.town.active_id != str(party["slot"]):
		finish()
		return
	for key: String in (party["arrivals"] as Dictionary).keys():
		if _world.minute >= int(party["arrivals"][key]):
			(party["arrivals"] as Dictionary).erase(key)
			_arrive(key.to_int())
	if _world.minute >= int(party["end"]):
		finish()


func _start() -> void:
	var data: Dictionary = event(str(party["id"]))
	var host: ResidentState = _world.residents.get(int(party["host"]))
	# Espera o anfitrião voltar do trabalho ou da escola.
	if host == null or _world.is_out(host):
		if host == null or _world.minute > int(party["start"]) + int(rules()["start_wait_limit"]):
			_world.funds += int(data["cost"])
			_world.notify("O evento foi cancelado e o dinheiro devolvido.")
			party = {}
		return
	var slot: String = _world.town.home_id if str(party["venue"]) == "home" else str(party["venue"])
	if slot != _world.town.active_id:
		var going: Array = _world.town.travelers_available().map(func(who: ResidentState) -> int: return who.uid)
		var why: String = _world.town.travel(going, slot)
		if not why.is_empty():
			slot = _world.town.active_id
	party["slot"] = slot
	party["running"] = true
	party["start"] = _world.minute
	party["end"] = _world.minute + int(data["hours"]) * 60
	_set_up(data)
	var arrivals: Dictionary = {}
	for uid: int in party["guests"]:
		var guest: ResidentState = _world.person(uid)
		if guest == null:
			continue
		if not guest.neighbor_id.is_empty():
			arrivals[str(uid)] = _world.minute + _world.rng.randi_range(5, int(rules()["arrive_within"]) - 15)
	party["arrivals"] = arrivals
	_world.notify("%s começou!" % data["name"])


func _arrive(uid: int) -> void:
	var guest: ResidentState = _world.residents.get(uid)
	if guest == null:
		guest = _world.visitors.arrive(uid)
	if guest == null:
		return
	_world.visitors.drop_actions(guest)
	guest.visit = ResidentState.VISIT_INSIDE
	guest.visit_minutes = int(party["end"]) - _world.minute
	for need: String in guest.needs:
		guest.needs[need] = maxf(guest.needs[need], 70.0)
	guest.needs["need.social"] = 40.0
	guest.needs["need.fun"] = 45.0
	guest.needs["need.hunger"] = 55.0
	var spot: Vector2i = _spot_near(_center(), uid)
	_world.runner.push(guest, str(_world.config("config.sim").get("move_interaction", "")), 0, spot,
			SimAction.Source.AUTO)
	_world.notify("%s chegou à festa." % guest.name)


## Onde a festa acontece: perto da mesa, do bolo ou do anfitrião.
func _center() -> Vector2i:
	for uid: int in party.get("temp", []):
		var state: ObjectState = _world.lot.objects.get(uid)
		if state != null:
			return state.cell
	var host: ResidentState = _world.residents.get(int(party.get("host", 0)))
	return WorldSim.cell_of(host.position) if host != null else _world.visitors.entry()


func _spot_near(center: Vector2i, seed_value: int) -> Vector2i:
	var cells: Array[Vector2i] = []
	for dy: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var cell: Vector2i = center + Vector2i(dx, dy)
			if absi(dx) + absi(dy) >= 2 and _world.path_grid.is_walkable(cell) \
					and not _world.path_grid.find_path(_world.visitors.entry(), cell).is_empty():
				cells.append(cell)
	return cells[(seed_value * 7) % cells.size()] if not cells.is_empty() else _world.visitors.entry()


## Monta os enfeites que o custo do evento já cobre.
func _set_up(data: Dictionary) -> void:
	var from: Vector2i = _center()
	var temp: Array = []
	for def_id: String in data["props"]:
		if def_id == "obj.radio" and _world.lot.find_object(def_id) != null:
			continue
		var uid: int = _put(def_id, from)
		if uid != 0:
			temp.append(uid)
	party["temp"] = temp
	_world.lot_changed([])


## Coloca num vão livre (com folga em volta, para não trancar ninguém).
func _put(def_id: String, from: Vector2i) -> int:
	var def: ObjectDef = _world.library.objects[def_id]
	var rooms: RoomMap = _world.rooms()
	for radius: int in range(1, 14):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var cell: Vector2i = from + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != radius or not _open_around(cell, def.footprint, rooms):
					continue
				var state: ObjectState = _world.lot.place_object(def, _world.new_uid(), cell, 0)
				if state != null:
					_world.path_grid.refresh()
					return state.uid
	return 0


func _open_around(cell: Vector2i, footprint: Vector2i, rooms: RoomMap) -> bool:
	var room: RoomMap.Room = rooms.room_at(cell)
	for y: int in range(-1, footprint.y + 1):
		for x: int in range(-1, footprint.x + 1):
			var at: Vector2i = cell + Vector2i(x, y)
			if not _world.lot.grid.in_bounds(at) or not _world.path_grid.is_walkable(at) or rooms.room_at(at) != room \
					or _world.lot.objects.values().any(func(s: ObjectState) -> bool: return s.cell == at):
				return false
	return not _world.residents.values().any(func(who: ResidentState) -> bool:
			return WorldSim.cell_of(who.position) == cell)


func _take_down() -> void:
	var slot: String = str(party.get("slot", ""))
	var lot: LotState = _world.lot if slot == _world.town.active_id else _world.town.lots.get(slot)
	if lot == null:
		return
	var removed: Array = []
	for uid: int in party.get("temp", []):
		if lot.objects.has(uid):
			lot.remove_object(uid)
			removed.append(uid)
	if lot == _world.lot and not removed.is_empty():
		_world.lot_changed(removed)


# --- Metas -----------------------------------------------------------------------

## Chamado quando uma ação termina bem.
func on_action(who: ResidentState, action: SimAction, def: InteractionDef) -> void:
	if not running() or not is_participant(who) or def.id == ActionRunner.REPLY:
		return
	var social: bool = def.target == "resident"
	if social:
		var other: ResidentState = _world.residents.get(action.target_uid)
		if other == null or not is_participant(other) or action.outcome < 0:
			return
	var goals: Array = event(str(party["id"]))["goals"]
	for index: int in goals.size():
		var goal: Dictionary = goals[index]
		var actions: Array = goal["actions"]
		if not def.id in actions and not (social and "@social" in actions):
			continue
		var by: String = str(goal.get("by", ""))
		if (by == "host" and who.uid != int(party["host"])) or (by == "guests" and not is_guest(who.uid)):
			continue
		var list: Array = party["progress"][index]
		if list.size() >= int(goal["count"]) or (bool(goal.get("distinct", false)) and who.uid in list):
			continue
		list.append(who.uid)
		if list.size() == int(goal["count"]):
			_world.notify("Meta cumprida: %s!" % goal["text"])
	if def.id == "int.party.vows":
		_marry()


func _marry() -> void:
	var host: int = int(party["host"])
	var partner: int = _world.relations.partner_of(host)
	if partner == 0 or _world.relations.bond(host, partner) == "married":
		return
	_world.relations.set_bond(host, partner, "married")
	_world.notify("%s e %s se casaram! Viva!" % [_world.person(host).name, _world.person(partner).name])
	_world.legacy.score("marriage")
	_world.diary.add("marriage", "%s e %s se casaram!" % [_world.person(host).name, _world.person(partner).name],
			[_world.person(host), _world.person(partner)])


func is_met(index: int) -> bool:
	var goal: Dictionary = event(str(party["id"]))["goals"][index]
	return (party["progress"][index] as Array).size() >= int(goal["count"])


func met_count() -> int:
	var total: int = 0
	if not party.is_empty():
		for index: int in (party["progress"] as Array).size():
			total += 1 if is_met(index) else 0
	return total


## O que o participante faria pelas metas que faltam (para a autonomia).
func wishes(who: ResidentState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_participant(who) or who.age == "baby":
		return result
	var host: bool = who.uid == int(party["host"])
	var score: float = float(rules()["goal_advertisement"]) * (float(rules()["host_factor"]) if host else 1.0)
	var goals: Array = event(str(party["id"]))["goals"]
	for index: int in goals.size():
		var goal: Dictionary = goals[index]
		var by: String = str(goal.get("by", ""))
		var list: Array = party["progress"][index]
		if is_met(index) or (by == "host" and not host) or (by == "guests" and not is_guest(who.uid)) \
				or (bool(goal.get("distinct", false)) and who.uid in list):
			continue
		for id: String in goal["actions"]:
			var choice: Dictionary = _wish(who, id)
			if not choice.is_empty():
				choice["score"] = score
				result.append(choice)
				break
	return result


func _wish(who: ResidentState, id: String) -> Dictionary:
	if id == "@social" or _world.library.socials.has(id):
		var host: int = int(party["host"])
		var others: Array[ResidentState] = []
		for other: ResidentState in _world.residents.values():
			if other.uid == who.uid or not is_participant(other) or not _world.social.available(other):
				continue
			# No encontro, a conversa é entre os dois.
			if bool(event(str(party["id"])).get("romantic", false)) and not (who.uid == host or other.uid == host):
				continue
			if id != "@social" and not _world.social.refusal(who, other, _world.library.socials[id]).is_empty():
				continue
			others.append(other)
		if others.is_empty():
			return {}
		var target: ResidentState = others[_world.rng.randi_range(0, others.size() - 1)]
		var social: String = _world.social.pick(who, target) if id == "@social" else id
		return {} if social.is_empty() else {"id": social, "target": target.uid}
	if id == "int.party.vows" and who.uid != int(party["host"]) and who.uid != _world.relations.partner_of(int(party["host"])):
		return {}
	var def: InteractionDef = _world.library.interactions[id]
	for state: ObjectState in _world.lot.objects.values():
		if id in _world.library.objects[state.def_id].interactions and _world.refusal(who, def, state.uid).is_empty():
			return {"id": id, "target": state.uid}
	return {}


# --- Fim -----------------------------------------------------------------------

## Encerra, dá a medalha e a recompensa e manda as visitas para casa.
func finish() -> void:
	if not running():
		return
	var data: Dictionary = event(str(party["id"]))
	var met: int = met_count()
	var host: ResidentState = _world.residents.get(int(party["host"]))
	var family: Array[ResidentState] = _world.household_members()
	match met:
		3:
			_reward(data.get("gold", {}), host, family)
		2:
			_reward(data.get("silver", {}), host, family)
		1:
			for who: ResidentState in family:
				_buff(who, str(rules()["nice_buff"]))
		_:
			for who: ResidentState in family:
				_buff(who, str(rules()["flop_buff"]))
	last = {"id": party["id"], "name": data["name"], "medal": met, "met": met, "minute": _world.minute}
	_world.notify("%s terminou: %s (%d de 3 metas)." % [data["name"], rules()["medals"][met], met])
	for uid: int in party["guests"]:
		var guest: ResidentState = _world.residents.get(uid)
		if guest != null and not guest.neighbor_id.is_empty():
			_world.visitors.leave(uid)
	_take_down()
	party = {}
	ended.emit(last)


func _buff(who: ResidentState, id: String, factor: float = 1.0) -> void:
	_world.apply_effects(who, [{"type": "add_buff", "buff": id}])
	who.buffs[id] = int(_world.library.buffs[id].duration_min * factor)


func _reward(reward: Dictionary, host: ResidentState, family: Array[ResidentState]) -> void:
	_world.funds += int(reward.get("funds", 0))
	if reward.has("buff"):
		for who: ResidentState in family:
			_buff(who, str(reward["buff"]), float(reward.get("buff_factor", 1.0)))
	if host == null:
		return
	for uid: int in party["guests"]:
		var guest: ResidentState = _world.person(uid)
		if guest == null:
			continue
		var romance: float = float(reward.get("romance", 0.0)) if _world.social.romance_allowed(host, guest) else 0.0
		_world.relations.change(host.uid, uid, float(reward.get("friendship", 0.0)), romance, _world.minute)
	# Amizade "com todos": os convidados também entre a família.
	if reward.has("friendship"):
		for who: ResidentState in family:
			for uid: int in party["guests"]:
				if who.uid != host.uid and who.uid != uid:
					_world.relations.change(who.uid, uid, float(reward["friendship"]), 0.0, _world.minute)
	var xp: Dictionary = reward.get("xp", {})
	for skill: String in xp:
		_world.skills.add_xp(host, skill, float(xp[skill]))
	host.points += int(reward.get("points", 0))
	if bool(reward.get("memory", false)):
		_put(str(rules()["memory_object"]), WorldSim.cell_of(host.position))
		_world.lot_changed([])


# --- Save ------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"party": party.duplicate(true), "last": last.duplicate()}


func load_dict(data: Dictionary) -> void:
	reset()
	var saved_last: Dictionary = data.get("last", {})
	if not saved_last.is_empty():
		last = {"id": str(saved_last.get("id", "")), "name": str(saved_last.get("name", "")),
				"medal": int(saved_last.get("medal", 0)), "met": int(saved_last.get("met", 0)),
				"minute": int(saved_last.get("minute", 0))}
	var saved: Dictionary = data.get("party", {})
	var spec: Dictionary = event(str(saved.get("id", "")))
	if spec.is_empty():
		return
	var ints := func(list: Array) -> Array: return list.map(func(v: Variant) -> int: return int(v))
	var arrivals: Dictionary = {}
	for key: String in saved.get("arrivals", {}) as Dictionary:
		arrivals[key] = int(saved["arrivals"][key])
	var progress: Array = []
	for i: int in (spec["goals"] as Array).size():
		var list: Array = saved.get("progress", [])
		progress.append(ints.call(list[i] if i < list.size() else []))
	party = {"id": str(saved["id"]), "host": int(saved.get("host", 0)), "guests": ints.call(saved.get("guests", [])),
			"venue": str(saved.get("venue", "home")), "start": int(saved.get("start", 0)), "end": int(saved.get("end", 0)),
			"running": bool(saved.get("running", false)), "arrivals": arrivals, "progress": progress,
			"temp": ints.call(saved.get("temp", [])), "slot": str(saved.get("slot", ""))}


# --- Calendário ------------------------------------------------------------------

## Aniversários da família e datas especiais dos próximos `days` dias, em ordem.
func calendar(days: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var today: int = _world.day()
	if _world.life.aging:
		for who: ResidentState in _world.household_members():
			var left: int = _world.life.days_left(who)
			if left <= days and who.age != "elder":
				result.append({"in": left, "text": "Aniversário de %s" % who.name})
	for offset: int in days + 1:
		var holiday: Dictionary = _world.climate.holiday(today + offset)
		if not holiday.is_empty() and not result.any(func(e: Dictionary) -> bool: return e["text"] == holiday["name"]):
			result.append({"in": offset, "text": str(holiday["name"])})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["in"]) < int(b["in"]))
	return result
