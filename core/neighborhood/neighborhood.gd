class_name Neighborhood
extends RefCounted
## O bairro: todos os lotes, qual é a casa, onde a família está, viagens,
## mudança e a vida leve dos vizinhos. Sem nós; números em config.neighborhood.
##
## Os lotes são guardados por "vaga" (slot): o id do lote no mapa. Um template
## com o campo "slot" (ex.: a casa inicial) ocupa a vaga de outro.

const STAY := "home"  ## ResidentState.off_lot de quem ficou em casa

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()

var lots: Dictionary[String, LotState] = {}
var home_id: String = ""
var active_id: String = ""


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.neighborhood")


## Vagas do mapa, na ordem dos dados.
func slot_ids() -> Array[String]:
	var result: Array[String] = []
	for entry: Variant in rules().get("slots", []) as Array:
		result.append(str((entry as Dictionary)["lot"]))
	return result


func map_position(slot: String) -> Vector2:
	for entry: Variant in rules().get("slots", []) as Array:
		var data: Dictionary = entry
		if str(data["lot"]) == slot:
			var at: Array = data["map"]
			return Vector2(float(at[0]), float(at[1]))
	return Vector2.ZERO


func template(slot: String) -> Dictionary:
	return _world.library.lots.get(slot, {})


## "house", "empty", "npc" ou "community".
func kind(slot: String) -> String:
	return str((template(slot).get("neighborhood", {}) as Dictionary).get("type", "house"))


func at_home() -> bool:
	return active_id == home_id


func home_lot() -> LotState:
	return lots.get(home_id, _world.lot)


## Começa um bairro novo com a casa da família numa das vagas.
func setup(lot_id: String) -> void:
	lots.clear()
	home_id = str((_world.library.lots.get(lot_id, {}) as Dictionary).get("slot", lot_id))
	active_id = home_id
	lots[home_id] = _world.lot
	_fill_missing()


func _fill_missing() -> void:
	for slot: String in slot_ids():
		if not lots.has(slot):
			lots[slot] = _fresh(slot)


func _fresh(slot: String) -> LotState:
	var errors: Array[String] = []
	var lot: LotState = LotState.from_dict(template(slot), _world.library, _world.new_uid, errors)
	for message: String in errors:
		push_error("Neighborhood: " + message)
	return lot


# --- Vizinhos ------------------------------------------------------------------

## Completa os vizinhos fixos até `npc_count`, sorteados uma vez pela semente.
func create_npcs() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash("npcs:%d" % _world.world_seed)
	var taken: Array = _world.away.values().map(func(r: ResidentState) -> String: return r.name)
	taken.append_array(_world.residents.values().map(func(r: ResidentState) -> String: return r.name))
	var count: int = int(rules().get("npc_count", 8))
	while _world.away.size() < count:
		var data: Dictionary = Household.random_member(_world.library, random, "", taken)
		var who := ResidentState.new()
		who.uid = _world.new_uid()
		who.name = str(data["name"])
		taken.append(who.name)
		who.neighbor_id = "n.random%d" % who.uid
		who.age = str(data["age"])
		who.gender = str(data["gender"])
		who.appearance = CharacterAppearance.from_dict(data["appearance"] as Dictionary)
		for id: Variant in data["traits"] as Array:
			who.traits.append(str(id))
		for def: NeedDef in _world.library.sorted_needs():
			who.needs[def.id] = def.start_value
		_world.away[who.uid] = who


## Todos os vizinhos, onde quer que estejam, em ordem de uid.
func npcs() -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for who: ResidentState in _world.away.values():
		result.append(who)
	for who: ResidentState in _world.residents.values():
		if not who.neighbor_id.is_empty():
			result.append(who)
	result.sort_custom(func(a: ResidentState, b: ResidentState) -> bool: return a.uid < b.uid)
	return result


## Quem da família já conversou com o vizinho.
func is_known(npc: ResidentState) -> bool:
	return _world.household_members().any(func(who: ResidentState) -> bool:
			return _world.relations.friendship(who.uid, npc.uid) != 0.0 or _world.relations.romance(who.uid, npc.uid) != 0.0)


## Uma vez por dia, cada vizinho pode ter uma novidade.
func tick() -> void:
	_keep_stayers()
	return_if_nobody_left()
	return_if_late_or_worn_out()
	var story: Dictionary = rules().get("story", {})
	if _world.minute % SimClock.MINUTES_PER_DAY != int(story.get("hour", 12)) * 60:
		return
	var random := RandomNumberGenerator.new()
	for npc: ResidentState in npcs():
		random.seed = hash("story:%d:%d:%d" % [_world.world_seed, _world.day(), npc.uid])
		if random.randf() < float(story.get("chance", 0.1)):
			var news: String = _event(npc, random)
			if not news.is_empty() and is_known(npc):
				_world.notify(news)


## Aplica um acontecimento e devolve a notícia.
func _event(npc: ResidentState, random: RandomNumberGenerator) -> String:
	var careers: Array = _world.library.careers.keys()
	var choices: Array[String] = ["mood"]
	if npc.age in ["young", "adult"] and not careers.is_empty():
		choices.append("job" if npc.career.is_empty() else "promotion")
	if npc.age in ["young", "adult", "elder"] and _world.relations.partner_of(npc.uid) == 0:
		choices.append("date")
	match choices[random.randi_range(0, choices.size() - 1)]:
		"job":
			npc.career = careers[random.randi_range(0, careers.size() - 1)]
			npc.career_level = 1
			return "%s arrumou um emprego novo: %s!" % [npc.name, _world.work.title(npc)]
		"promotion":
			var career: CareerDef = _world.library.careers[npc.career]
			if npc.career_level < career.titles.size():
				npc.career_level += 1
				return "%s subiu de cargo: agora é %s." % [npc.name, _world.work.title(npc)]
		"date":
			var others: Array[ResidentState] = npcs().filter(func(other: ResidentState) -> bool:
					return other.uid != npc.uid and _world.social.romance_allowed(npc, other) \
							and _world.relations.partner_of(other.uid) == 0)
			if not others.is_empty():
				var other: ResidentState = others[random.randi_range(0, others.size() - 1)]
				_world.relations.set_bond(npc.uid, other.uid, "dating")
				return "Novidade no bairro: %s e %s estão namorando." % [npc.name, other.name]
	var moods: Array = (rules().get("story", {}) as Dictionary).get("mood_buffs", [])
	if moods.is_empty():
		return ""
	var index: int = random.randi_range(0, moods.size() - 1)
	var buff: BuffDef = _world.library.buffs[str(moods[index])]
	npc.buffs[buff.id] = buff.duration_min
	npc.emotion = BuffSystem.emotion_of(npc, _world.library)
	return "%s está %s hoje." % [npc.name, "com um sorriso de orelha a orelha" if index == 0 else "meio para baixo"]


## Quem ficou em casa se vira sozinho: necessidades num intervalo confortável.
func _keep_stayers() -> void:
	var limits: Array = rules().get("stay_need_range", [40, 90])
	for who: ResidentState in _world.household_members():
		if who.off_lot == STAY:
			for id: String in who.needs:
				who.needs[id] = clampf(who.needs[id], float(limits[0]), float(limits[1]))


# --- Viagens -------------------------------------------------------------------

## Passeio sem ninguém da família (trabalho, escola, ficou em casa): não há quem
## controlar, então a tela volta para casa. Também destrava saves antigos.
func return_if_nobody_left() -> void:
	if at_home() or _world.household_members().any(func(who: ResidentState) -> bool:
			return who.age != "baby" and who.off_lot.is_empty()):
		return
	if go_home().is_empty():
		_world.notify("Não sobrou ninguém no passeio: voltando para casa.")


## Passeio não vira acampamento: de noite, ou com alguém sem energia ou sem
## banho, a família volta sozinha (lá fora não há cama nem chuveiro).
func return_if_late_or_worn_out() -> void:
	var limits: Dictionary = rules().get("auto_return", {})
	if at_home() or limits.is_empty() or _world.parties.running() or _world.minute % 10 != 0:
		return
	var hour: int = _world.hour()
	var why: String = ""
	if InteractionDef.in_hours(hour, int(limits["from_hour"]), int(limits["to_hour"])):
		why = "Já é tarde"
	else:
		for who: ResidentState in _world.household_members():
			if who.age == "baby" or not who.off_lot.is_empty():
				continue
			for need_id: String in limits["needs_below"]:
				if who.needs[need_id] <= float(limits["needs_below"][need_id]):
					why = "%s precisa ir para casa" % who.name
	if not why.is_empty() and go_home().is_empty():
		_world.notify(why + ": a família voltou para casa.")


## Célula da entrada da casa (mesmo com a família em outro lote).
func home_entry() -> Vector2i:
	var size: Vector2i = home_lot().grid.size
	@warning_ignore("integer_division")
	return Vector2i(size.x / 2, size.y - 1)


## Moradores que podem sair agora (presentes onde a família está ou em casa).
func travelers_available() -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for who: ResidentState in _world.household_members():
		if who.age != "baby" and who.off_lot.is_empty() and who.leaving.is_empty():
			result.append(who)
	return result


## "" se a viagem é possível, senão o motivo.
func travel_refusal(uids: Array, slot: String) -> String:
	if not lots.has(slot):
		return "Lugar desconhecido"
	if slot == active_id:
		return "Vocês já estão aí"
	# Voltar para casa nunca é recusado: senão a família fica presa no passeio.
	if slot == home_id:
		return ""
	var available: Array = travelers_available().map(func(who: ResidentState) -> int: return who.uid)
	if uids.is_empty() or not uids.all(func(uid: Variant) -> bool: return uid in available):
		return "Escolha quem vai"
	if not uids.any(func(uid: int) -> bool: return _world.residents[uid].age != "child"):
		return "Criança não sai sozinha"
	return ""


## Leva a família (ou parte dela) para outro lote. Voltando para casa, todos
## os presentes vêm juntos.
func travel(uids: Array, slot: String) -> String:
	var reason: String = travel_refusal(uids, slot)
	if not reason.is_empty():
		return reason
	var going: Array = uids.duplicate()
	if not at_home():
		going = travelers_available().map(func(who: ResidentState) -> int: return who.uid)
	_send_guests_away()
	for who: ResidentState in _world.household_members():
		_drop_all(who)
		# Quem já estava saindo para o trabalho ou a escola segue o seu caminho.
		if not who.leaving.is_empty():
			who.off_lot = who.leaving
			who.leaving = ""
	if at_home():
		for who: ResidentState in _world.household_members():
			if who.off_lot.is_empty() and not who.uid in going:
				who.off_lot = STAY
	_enter(slot)
	if at_home():
		for who: ResidentState in _world.household_members():
			if who.off_lot == STAY:
				who.off_lot = ""
				going.erase(who.uid)
				_ensure_free(who)
	_arrive_at_entry(going)
	if at_home():
		for who: ResidentState in _world.household_members():
			if who.age == "baby":
				_world.life.seat_baby(who)
	else:
		_populate()
	return ""


func go_home() -> String:
	return travel(travelers_available().map(func(who: ResidentState) -> int: return who.uid), home_id)


func _enter(slot: String) -> void:
	active_id = slot
	_world.editor.clear_history()
	_world.set_lot(lots[slot])


func _drop_all(who: ResidentState) -> void:
	for action: SimAction in who.queue.duplicate():
		_world.runner.drop(who, action)
	who.queue.clear()
	who.idle_minutes = 0


func _send_guests_away() -> void:
	_world.visitors.invites.clear()
	_world.visitors.next_ring = -1
	for who: ResidentState in _world.residents.values():
		if not who.neighbor_id.is_empty():
			_drop_all(who)
			who.visit = ""
			_world.residents.erase(who.uid)
			_world.away[who.uid] = who


func _ensure_free(who: ResidentState) -> void:
	var cell: Vector2i = WorldSim.cell_of(who.position)
	if who.age != "baby" and not _world.path_grid.is_walkable(cell):
		who.position = WorldSim.cell_center(_world.path_grid.nearest_walkable(cell))
	who.trail = PackedVector2Array([who.position])


## Espalha quem chegou perto da entrada do lote.
func _arrive_at_entry(uids: Array) -> void:
	var entry: Vector2i = _world.visitors.entry()
	var cells: Array[Vector2i] = []
	for radius: int in 8:
		for dy: int in range(-radius, 1):
			for dx: int in range(-radius, radius + 1):
				var cell: Vector2i = entry + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == radius and _world.path_grid.is_walkable(cell):
					cells.append(cell)
		if cells.size() >= uids.size():
			break
	var index: int = 0
	for uid: int in uids:
		var who: ResidentState = _world.residents[uid]
		who.position = WorldSim.cell_center(cells[index % cells.size()] if not cells.is_empty() else entry)
		who.trail = PackedVector2Array([who.position])
		who.facing = PI
		index += 1


## Vizinhos presentes: os donos da casa, ou alguns passeando num lugar público.
func _populate() -> void:
	var here: Array[ResidentState] = []
	var data: Dictionary = template(active_id).get("neighborhood", {})
	match kind(active_id):
		"npc":
			for who: ResidentState in _world.away.values():
				if who.neighbor_id in (data.get("residents", []) as Array):
					here.append(who)
		"community":
			var pool: Array = _world.away.keys()
			pool.sort()
			var limits: Array = rules().get("community_npcs", [2, 5])
			var count: int = mini(_world.rng.randi_range(int(limits[0]), int(limits[1])), pool.size())
			# Primeiro quem tem este lugar na rotina desta hora.
			for uid: int in pool.duplicate():
				if here.size() < int(limits[1]) and _world.village.place_of(_world.away[uid], _world.hour()) == active_id:
					here.append(_world.away[uid])
					pool.erase(uid)
			for i: int in maxi(count - here.size(), 0):
				var uid: int = pool[_world.rng.randi_range(0, pool.size() - 1)]
				pool.erase(uid)
				here.append(_world.away[uid])
	var need_range: Array = rules().get("npc_need_range", [35, 75])
	for who: ResidentState in here:
		_world.away.erase(who.uid)
		_world.residents[who.uid] = who
		who.visit = ResidentState.VISIT_LOCAL
		who.queue.clear()
		who.idle_minutes = 0
		for id: String in who.needs:
			who.needs[id] = float(_world.rng.randi_range(int(need_range[0]), int(need_range[1])))
		who.needs["need.bladder"] = 90.0
		who.needs["need.energy"] = 90.0
		var cell: Vector2i = _random_cell()
		who.position = WorldSim.cell_center(cell)
		who.trail = PackedVector2Array([who.position])


## Uma célula livre perto do miolo do lote.
func _random_cell() -> Vector2i:
	var size: Vector2i = _world.lot.grid.size
	for attempt: int in 60:
		var cell := Vector2i(_world.rng.randi_range(size.x / 4, size.x * 3 / 4),
				_world.rng.randi_range(size.y / 4, size.y * 3 / 4))
		if _world.path_grid.is_walkable(cell) and not _world.path_grid.find_path(_world.visitors.entry(), cell).is_empty():
			return cell
	return _world.visitors.entry()


# --- Mudança -------------------------------------------------------------------

## Preço de um lote à venda.
func price(slot: String) -> int:
	return int(template(slot).get("price", 0))


func for_sale(slot: String) -> bool:
	return slot != home_id and kind(slot) in ["house", "empty"]


## Quanto a casa atual rende: terreno + obra + 80% dos móveis.
func sale_value() -> int:
	return _world.economy.build_value(home_lot()) \
			+ floori(_world.economy.furniture_value(home_lot()) * float(_world.config("config.build").get("used_refund_rate", 0.8)))


func move_refusal(slot: String) -> String:
	if _world.challenge.flag("no_move"):
		return "O desafio não deixa mudar de casa"
	if not for_sale(slot):
		return "Não está à venda"
	if not at_home():
		return "Voltem para casa antes"
	if _world.household_members().any(func(who: ResidentState) -> bool:
			return not who.off_lot.is_empty() or not who.leaving.is_empty()):
		return "Esperem todos voltarem"
	if _world.funds + sale_value() < price(slot):
		return "Dinheiro insuficiente"
	return ""


## Vende a casa atual e muda a família para outra.
func move(slot: String) -> String:
	var reason: String = move_refusal(slot)
	if not reason.is_empty():
		return reason
	var value: int = sale_value()
	_send_guests_away()
	for who: ResidentState in _world.household_members():
		_drop_all(who)
	var old: String = home_id
	_world.funds += value - price(slot)
	home_id = slot
	var keepsakes: Array[ObjectState] = []
	for state: ObjectState in _world.lot.objects.values():
		if "keepsake" in _world.library.objects[state.def_id].tags:
			keepsakes.append(state)
	_enter(slot)
	lots[old] = _fresh(old)
	var members: Array[ResidentState] = _world.household_members()
	var cells: Array[Vector2i] = Household.spawn_cells(_world, members.size())
	for i: int in members.size():
		members[i].position = WorldSim.cell_center(cells[i])
		members[i].trail = PackedVector2Array([members[i].position])
	for who: ResidentState in members:
		if who.age == "baby":
			_world.life.settle_baby(who)
	_world.pets.relocate()
	_world.pets.furnish()
	# Troféus e relíquias vão na mudança.
	for state: ObjectState in keepsakes:
		var uid: int = _world.place_near_family(_world.library.objects[state.def_id])
		if uid != 0:
			_world.lot.objects[uid].label = state.label
	if not keepsakes.is_empty():
		_world.lot_changed([])
	_world.notify("Casa nova! A antiga foi vendida por ƒ %d." % value)
	_world.diary.add("move", "A família se mudou para uma casa nova.", _world.household_members())
	return ""


# --- Save ------------------------------------------------------------------------

## Lotes que não são o atual (o atual é salvo pelo mundo).
func to_dict() -> Dictionary:
	var others: Dictionary = {}
	for slot: String in lots:
		if slot != active_id:
			others[slot] = lots[slot].to_dict()
	return {"home": home_id, "active": active_id, "lots": others}


## `data` vazio = save de antes do bairro: o lote carregado é a casa.
func load_dict(data: Dictionary, errors: Array[String]) -> Dictionary[String, LotState]:
	var loaded: Dictionary[String, LotState] = {}
	var others: Variant = data.get("lots", {})
	if not others is Dictionary:
		errors.append("bairro inválido")
		return loaded
	for slot: String in others as Dictionary:
		var entry: Variant = (others as Dictionary)[slot]
		if entry is Dictionary:
			loaded[slot] = LotState.from_dict(entry as Dictionary, _world.library, _world.new_uid, errors)
		else:
			errors.append("lote inválido")
	return loaded


func restore(data: Dictionary, others: Dictionary[String, LotState]) -> void:
	lots = others
	var fallback: String = str((template(_world.lot.def_id)).get("slot", _world.lot.def_id))
	home_id = str(data.get("home", fallback))
	active_id = str(data.get("active", home_id))
	lots[active_id] = _world.lot
	_fill_missing()
