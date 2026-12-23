class_name ChallengeService
extends RefCounted
## Desafios com regras e etapas (data/challenges). Sem nós. Um jogo tem no
## máximo um; sem ele é jogo livre. Nunca há derrota: só medalha pelo tempo.

signal stage_completed(stage: int)
signal completed(challenge_id: String, medal: int)

const MEDALS: Array[String] = ["", "bronze", "prata", "ouro"]

var id: String = ""
var stage: int = 0
var start_day: int = 0
var medal: int = 0
var done: Array[String] = []  ## metas já cumpridas ("etapa:índice")
var counters: Dictionary[String, int] = {}
## Vendas de achados do dia: "uid|interação" -> quantas.
var sales: Dictionary = {}
var sales_day: int = -1
## Obra: paredes que não saem, foto do "antes" e a última vistoria.
var protected: Array[Vector3i] = []
var before: Dictionary = {}
var result: Dictionary = {}
var prize_given: bool = false

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func reset() -> void:
	id = ""
	stage = 0
	start_day = 0
	medal = 0
	done.clear()
	counters.clear()
	sales.clear()
	sales_day = -1
	protected.clear()
	before = {}
	result = {}
	prize_given = false


func data() -> Dictionary:
	return _world.library.challenges.get(id, {})


func active() -> bool:
	return not data().is_empty()


func kind() -> String:
	return str(data().get("kind", ""))


## Regra ligada pelo desafio, ou `fallback`.
func rule(key: String, fallback: Variant = null) -> Variant:
	return (data().get("rules", {}) as Dictionary).get(key, fallback)


func flag(key: String) -> bool:
	return bool(rule(key, false))


func economy(key: String, fallback: Variant) -> Variant:
	return (data().get("economy", {}) as Dictionary).get(key, fallback)


func stages() -> Array:
	return data().get("stages", [])


## Dia do desafio, contando o primeiro como 1.
func day_number() -> int:
	return _world.day() - start_day + 1


# --- Começo --------------------------------------------------------------------

## Motivo para a família não poder começar este desafio, ou "".
static func household_refusal(challenge: Dictionary, spec: Dictionary) -> String:
	var rules: Dictionary = (challenge.get("start", {}) as Dictionary).get("members", {})
	var members: Array = spec.get("members", [])
	if not rules.is_empty():
		if members.size() < int(rules.get("min", 1)) or members.size() > int(rules.get("max", 8)):
			return "Este desafio aceita de %d a %d pessoas." % [int(rules.get("min", 1)), int(rules.get("max", 8))]
		var ages: Array = rules.get("ages", [])
		if not ages.is_empty() and not members.all(func(m: Dictionary) -> bool: return str(m.get("age")) in ages):
			return "Neste desafio só entram jovens e adultos."
		var minimum: Dictionary = rules.get("at_least", {})
		for age: String in minimum:
			if members.filter(func(m: Dictionary) -> bool: return str(m.get("age")) == age).size() < int(minimum[age]):
				return str(rules.get("hint", "A família não combina com este desafio."))
	var max_pets: int = int((challenge.get("rules", {}) as Dictionary).get("max_pets", 99))
	if (spec.get("pets", []) as Array).size() > max_pets:
		return "Neste desafio cabe no máximo %d bichinho." % max_pets
	return ""


## Chamado depois que a família se mudou: fundos, kit e regras.
func start(challenge_id: String) -> void:
	reset()
	if not _world.library.challenges.has(challenge_id):
		return
	id = challenge_id
	start_day = _world.day()
	var setup: Dictionary = data().get("start", {})
	if setup.has("funds"):
		_world.funds = int(setup["funds"])
	for entry: Variant in setup.get("kit", []) as Array:
		var piece: Dictionary = entry
		var def: ObjectDef = _world.library.objects[str(piece["def"])]
		var cell := Vector2i(int(piece["cell"][0]), int(piece["cell"][1]))
		if _world.lot.place_object(def, _world.new_uid(), cell, int(piece.get("rot", 0))) == null:
			_world.place_near_family(def)
	_world.lot_changed([])
	if kind() == "build":
		_start_work()
	var aging: Variant = rule("aging")
	if aging != null:
		_world.life.aging = bool(aging)


## Obra: estraga o que o lote manda, protege as paredes de fora e guarda o "antes".
func _start_work() -> void:
	var template: Dictionary = _world.library.lots.get(_world.lot.def_id, {})
	for at: Variant in template.get("broken", []) as Array:
		var cell := Vector2i(int(at[0]), int(at[1]))
		for state: ObjectState in _world.lot.objects.values():
			if state.cell == cell:
				_world.village.broken[str(state.uid)] = true
	if flag("keep_outer_walls"):
		var rooms: RoomMap = _world.rooms()
		for edge: Vector3i in _world.lot.walls:
			if not rooms.is_indoor(LotEdges.cell_a(edge)) or not rooms.is_indoor(LotEdges.cell_b(edge)):
				protected.append(edge)
	before = _world.lot.to_dict()


## Conserta um aparelho pagando (só na obra). "" ou o motivo.
func fix(object_uid: int) -> String:
	var cost: int = int(rule("fix_cost", 0))
	if not _world.village.is_broken(object_uid):
		return "Não está quebrado"
	if _world.funds < cost:
		return "Dinheiro insuficiente"
	_world.funds -= cost
	_world.village.broken.erase(str(object_uid))
	_world.lot.revision += 1
	return ""


## "Entregar obra": vistoria, estrelas e (com 3 ou mais) o troféu.
func deliver() -> Dictionary:
	if kind() != "build":
		return {}
	result = Inspection.evaluate(_world, data())
	medal = maxi(medal, int(result["stars"]))
	if not prize_given and int(result["stars"]) >= int((data()["inspection"] as Dictionary).get("prize_stars", 3)):
		var object_id: String = str(((stages()[0] as Dictionary)["reward"] as Dictionary)["object"])
		if _world.place_near_family(_world.library.objects[object_id]) != 0:
			prize_given = true
			_world.lot_changed([])
	completed.emit(id, int(result["stars"]))
	return result


## "Desistir": vira jogo livre e mantém tudo.
func give_up() -> void:
	reset()


# --- Regras ----------------------------------------------------------------------

## Motivo para a regra do desafio impedir a ação, ou "".
func refusal(def: InteractionDef) -> String:
	if not active():
		return ""
	if flag("no_career") and def.id in WorldSim.JOB_INTERACTIONS.values():
		return "O desafio não deixa ter emprego"
	if flag("no_phone_food") and def.id == "int.phone.food":
		return "O desafio não deixa pedir comida"
	return ""


func babies_refusal() -> String:
	if active() and stage + 1 < int(rule("babies_from_stage", 0)):
		return "Só a partir da etapa %d do desafio" % int(rule("babies_from_stage", 0))
	return ""


func bills_suspended() -> bool:
	return active() and stage + 1 < int(rule("bills_from_stage", 0))


# --- Metas -----------------------------------------------------------------------

func add_counter(counter: String, amount: int = 1) -> void:
	if active():
		counters[counter] = int(counters.get(counter, 0)) + amount


## Soma do contador entre os moradores e o desafio.
func counter_total(counter: String) -> int:
	var total: int = int(counters.get(counter, 0))
	for who: ResidentState in _world.household_members():
		total += int(who.counters.get(counter, 0))
	return total


func tick() -> void:
	if active() and _world.minute % 10 == 0:
		check()


## Confere a etapa atual; paga a recompensa e avança enquanto der.
func check() -> void:
	while active() and kind() != "build" and stage < stages().size():
		var current: Dictionary = stages()[stage]
		var goals: Array = current.get("goals", [])
		var all: bool = true
		for i: int in goals.size():
			var key: String = "%d:%d" % [stage, i]
			if key in done:
				continue
			var progress: Vector2i = measure(goals[i] as Dictionary)
			if progress.x >= progress.y:
				done.append(key)
				_world.notify("Meta cumprida: %s." % str((goals[i] as Dictionary).get("text", "")))
			else:
				all = false
		if not all:
			return
		_reward(current)
		stage += 1
		stage_completed.emit(stage - 1)
		if medal == 0 and not stages().slice(stage).any(func(s: Dictionary) -> bool: return not bool(s.get("optional", false))):
			_finish()


func goal_done(stage_index: int, goal_index: int) -> bool:
	return "%d:%d" % [stage_index, goal_index] in done


func _reward(current: Dictionary) -> void:
	var reward: Dictionary = current.get("reward", {})
	var parts: Array[String] = []
	var money: int = int(reward.get("funds", 0))
	if money > 0:
		_world.funds += money
		parts.append("ƒ %d" % money)
	var object_id: String = str(reward.get("object", ""))
	if not object_id.is_empty():
		var def: ObjectDef = _world.library.objects[object_id]
		_world.place_near_family(def)
		_world.lot_changed([])
		parts.append(def.display_name)
	_world.notify("Etapa \"%s\" concluída!%s" % [current.get("name", ""),
			"" if parts.is_empty() else " Ganharam: " + ", ".join(parts) + "."])


func _finish() -> void:
	var rules: Dictionary = data().get("medals", {})
	var days: int = day_number()
	var gold: int = int(rules.get("gold_days", 0))
	medal = 3
	if gold > 0 and days > gold:
		medal = 2 if days <= int(rules.get("silver_days", 0)) else 1
	_world.notify("Desafio \"%s\" completo em %d dias: medalha de %s!" % [data().get("name", ""), days, MEDALS[medal]])
	completed.emit(id, medal)


## Vector2i(quanto já tem, quanto precisa).
func measure(goal: Dictionary) -> Vector2i:
	var home: LotState = _world.town.home_lot()
	match str(goal.get("type", "")):
		"own":
			var found: int = 0
			for state: ObjectState in home.objects.values():
				var def: ObjectDef = _world.library.objects[state.def_id]
				if def.category != "camp" and str(goal["interaction"]) in def.interactions:
					found += 1
			return Vector2i(found, int(goal.get("count", 1)))
		"rooms":
			return Vector2i(rooms_with_door(home), int(goal["count"]))
		"built_value":
			return Vector2i(built_value(home), int(goal["amount"]))
		"funds":
			return Vector2i(_world.funds, int(goal["amount"]))
		"skill":
			var best: int = 0
			for who: ResidentState in _world.household_members():
				for skill: String in _world.library.skills:
					if str(goal.get("skill", "")) in ["", skill]:
						best = maxi(best, _world.skills.level_of(who, skill))
			return Vector2i(best, int(goal["level"]))
		"counter":
			return Vector2i(counter_total(str(goal["counter"])), int(goal["count"]))
		"collection_items":
			var items: int = 0
			for collection: String in _world.library.collections:
				if str(goal.get("collection", "")) in ["", collection]:
					items += _world.village.found_of(collection).size()
			return Vector2i(items, int(goal["count"]))
		"collections_done":
			return Vector2i(_world.village.completed.size(), int(goal["count"]))
		"friends":
			return Vector2i(_friends(), int(goal["count"]))
		"parties":
			var total: int = 0
			for value: int in range(int(goal.get("medal", 1)), 4):
				total += int(counters.get("party_medal_%d" % value, 0))
			return Vector2i(total, int(goal.get("count", 1)))
		"grades":
			var pupils: Array = _world.household_members().filter(
					func(who: ResidentState) -> bool: return _world.work.is_student(who))
			var lowest: float = 100.0
			for who: ResidentState in pupils:
				lowest = minf(lowest, who.grade)
			return Vector2i(0 if pupils.is_empty() else int(lowest), int(goal["min"]))
		"pets":
			return Vector2i(_world.pets.pets.size(), int(goal["count"]))
	return Vector2i(0, 1)


## Cômodos fechados com pelo menos uma porta.
func rooms_with_door(lot: LotState) -> int:
	var map: RoomMap = RoomMap.compute(lot, _world.library)
	var with_door: Array = []
	for edge: Vector3i in lot.openings:
		if _world.library.openings[lot.openings[edge]].kind != "door":
			continue
		for cell: Vector2i in [LotEdges.cell_a(edge), LotEdges.cell_b(edge)]:
			var room: RoomMap.Room = map.room_at(cell)
			if room != null and not room in with_door:
				with_door.append(room)
	return with_door.size()


## Paredes, aberturas, pisos e móveis (sem terreno; o acampamento custa zero).
func built_value(lot: LotState) -> int:
	var template: Dictionary = _world.library.lots.get(lot.def_id, {})
	var land: int = int((template.get("neighborhood", {}) as Dictionary).get("land",
			_world.economy.rules().get("land_value", 0)))
	return _world.economy.build_value(lot) - land + _world.economy.furniture_value(lot)


func _friends() -> int:
	var needed: float = float((_world.config("config.social").get("badges", {}) as Dictionary).get("friend", 30))
	var members: Array[ResidentState] = _world.household_members()
	var total: int = 0
	for npc: ResidentState in _world.town.npcs():
		if members.any(func(who: ResidentState) -> bool: return _world.relations.friendship(who.uid, npc.uid) >= needed):
			total += 1
	return total


# --- Vendas de achados -------------------------------------------------------------

## Pesca e escavação rendem dinheiro só em desafios que ligam a venda.
func on_action(who: ResidentState, action: SimAction, def: InteractionDef) -> void:
	var table: Dictionary = economy("sales", {})
	if not table.has(def.id) or action.elapsed < int(economy("sale_min_minutes", 15)):
		return
	if sales_day != _world.day():
		sales_day = _world.day()
		sales.clear()
	var key: String = "%d|%s" % [who.uid, def.id]
	if int(sales.get(key, 0)) >= int(economy("sales_per_day", 3)):
		return
	sales[key] = int(sales.get(key, 0)) + 1
	var random := RandomNumberGenerator.new()
	random.seed = hash("sale:%d:%d:%s:%d" % [_world.world_seed, _world.minute, def.id, who.uid])
	var value: int = random.randi_range(int(table[def.id][0]), int(table[def.id][1]))
	_world.funds += value
	_world.notify("%s vendeu o que achou por ƒ %d." % [who.name, value])


# --- Save --------------------------------------------------------------------------

func to_dict() -> Dictionary:
	if id.is_empty():
		return {}
	return {"id": id, "stage": stage, "start_day": start_day, "done": done.duplicate(), "medal": medal,
			"counters": counters.duplicate(), "sales": sales.duplicate(), "sales_day": sales_day,
			"protected": protected.map(func(e: Vector3i) -> Array: return [e.x, e.y, e.z]), "before": before.duplicate(true),
			"result": result.duplicate(true), "prize_given": prize_given}


func load_dict(saved: Dictionary) -> void:
	reset()
	if not _world.library.challenges.has(str(saved.get("id", ""))):
		return
	id = str(saved["id"])
	stage = int(saved.get("stage", 0))
	start_day = int(saved.get("start_day", 0))
	medal = int(saved.get("medal", 0))
	for key: Variant in saved.get("done", []) as Array:
		done.append(str(key))
	for key: Variant in saved.get("counters", {}) as Dictionary:
		counters[str(key)] = int(saved["counters"][key])
	for key: Variant in saved.get("sales", {}) as Dictionary:
		sales[str(key)] = int(saved["sales"][key])
	sales_day = int(saved.get("sales_day", -1))
	for edge: Variant in saved.get("protected", []) as Array:
		protected.append(Vector3i(int(edge[0]), int(edge[1]), int(edge[2])))
	before = (saved.get("before", {}) as Dictionary).duplicate(true)
	result = (saved.get("result", {}) as Dictionary).duplicate(true)
	prize_given = bool(saved.get("prize_given", false))
