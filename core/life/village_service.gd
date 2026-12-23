class_name VillageService
extends RefCounted
## A vida da vila: coleções, coisas que quebram, telefonemas dos vizinhos,
## rotina de cada um, gorjeta, colheita e feira de sábado. Sem nós; números em
## config.village e data/collections. Sorteios próprios (não mexem no RNG da
## simulação).

const FIX := "int.fix"

signal collected(collection_id: String, item: String)

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()

## coleção -> itens já encontrados pela família
var found: Dictionary = {}
var completed: Array[String] = []
## uid (texto) dos objetos quebrados
var broken: Dictionary = {}
var _harvested: Dictionary = {}  ## canteiro -> dia da última colheita
var _rolls: int = 0


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.village")


func reset() -> void:
	found.clear()
	completed.clear()
	broken.clear()
	_harvested.clear()
	_rolls = 0


func _random(key: String) -> RandomNumberGenerator:
	var random := RandomNumberGenerator.new()
	random.seed = hash("%s:%d:%d" % [key, _world.world_seed, _world.minute])
	return random


# --- Coleções --------------------------------------------------------------------

## Nomes dos itens de uma coleção (a de receitas vem do caderno de receitas).
func items_of(id: String) -> Array:
	var data: Dictionary = _world.library.collections.get(id, {})
	var items: Array = data.get("items", [])
	if items.is_empty() and not data.is_empty():
		return _world.library.recipes.values().map(func(r: RecipeDef) -> String: return r.display_name)
	return items


func found_of(id: String) -> Array:
	return found.get(id, [])


## Guarda um item; completar a coleção paga o prêmio e libera o objeto.
func add(id: String, item: String) -> bool:
	if not _world.library.collections.has(id) or item in found_of(id) or not item in items_of(id):
		return false
	var list: Array = found_of(id).duplicate()
	list.append(item)
	found[id] = list
	var data: Dictionary = _world.library.collections[id]
	_world.notify("%s: %s (%d de %d)" % [data["name"], item, list.size(), items_of(id).size()])
	collected.emit(id, item)
	if list.size() >= items_of(id).size() and not id in completed:
		completed.append(id)
		_world.funds += int(data.get("prize", 500))
		var reward: ObjectDef = _world.library.objects.get(str(data.get("reward", "")))
		_world.legacy.score("collection", id)
		_world.diary.add("collection", "A família completou a coleção \"%s\"." % data["name"], _world.household_members())
		_world.notify("Coleção \"%s\" completa! ƒ %d e um prêmio novo na loja: %s." % [data["name"],
				int(data.get("prize", 500)), "" if reward == null else reward.display_name])
	return true


func _search(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	for id: String in _world.library.collections:
		var data: Dictionary = _world.library.collections[id]
		if str(data.get("source", "")) != def.id:
			continue
		if def.id == FoodService.COOK:
			var recipe: RecipeDef = _world.library.recipes.get(action.topic)
			if recipe != null:
				add(id, recipe.display_name)
			continue
		_rolls += 1
		var random: RandomNumberGenerator = _random("find:%d:%d" % [resident.uid, _rolls])
		if random.randf() >= float(data.get("chance", 0.3)):
			continue
		var missing: Array = items_of(id).filter(func(item: String) -> bool: return not item in found_of(id))
		if not missing.is_empty():
			add(id, str(missing[random.randi_range(0, missing.size() - 1)]))


# --- Ao terminar uma ação --------------------------------------------------------

func on_action(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	if def.id == FIX:
		if broken.erase(str(action.target_uid)):
			_world.notify("%s consertou!" % resident.name)
		return
	if resident.visit != "" or not resident.neighbor_id.is_empty():
		return
	_search(resident, action, def)
	_world.challenge.on_action(resident, action, def)
	var target: ObjectState = _world.lot.objects.get(action.target_uid)
	if def.id == "int.music.play" and _world.town.kind(_world.town.active_id) == "community":
		var tip: int = int(rules().get("tip_per_level", 10)) * maxi(_world.skills.level_of(resident, "skill.music"), 1)
		_world.funds += tip
		_world.notify("%s ganhou ƒ %d de gorjeta." % [resident.name, tip])
	if def.id == "int.garden" and target != null and target.def_id in (rules().get("harvest_objects", []) as Array) \
			and _harvested.get(str(target.uid), -1) != _world.day() \
			and _harvested.values().count(_world.day()) < int(_world.challenge.economy("harvest_beds", 999)):
		_harvested[str(target.uid)] = _world.day()
		var value: int = int(_world.challenge.economy("harvest_per_level", rules().get("harvest_per_level", 5))) \
				* maxi(_world.skills.level_of(resident, "skill.gardening"), 1)
		_world.funds += value
		resident.counters["harvests"] = resident.counters.get("harvests", 0) + 1
		_world.notify("%s colheu e vendeu por ƒ %d." % [resident.name, value])


# --- Quebras, telefone -----------------------------------------------------------

func is_broken(object_uid: int) -> bool:
	return broken.has(str(object_uid))


func tick() -> void:
	var minute: int = _world.minute % SimClock.MINUTES_PER_DAY
	if minute == int(rules().get("break_hour", 6)) * 60:
		_wear()
	var call: Dictionary = rules().get("call", {})
	if minute == int(call.get("hour", 19)) * 60:
		_phone(call)


## Cada eletrodoméstico pode quebrar (só em casa).
func _wear() -> void:
	if not _world.town.at_home():
		return
	var chance: float = float(rules().get("break_chance", 0.02))
	for state: ObjectState in _world.lot.objects.values():
		if state.def_id in (rules().get("breakable", []) as Array) and not is_broken(state.uid) \
				and _random("break:%d" % state.uid).randf() < chance:
			broken[str(state.uid)] = true
			_world.notify("%s quebrou. Clique para consertar." % _world.library.objects[state.def_id].display_name)


## Um vizinho conhecido liga para conversar.
func _phone(call: Dictionary) -> void:
	var random: RandomNumberGenerator = _random("call")
	if not _world.town.at_home() or random.randf() >= float(call.get("chance", 0.35)):
		return
	var known: Array = _world.away.values().filter(func(npc: ResidentState) -> bool: return _world.town.is_known(npc))
	var members: Array = _world.household_members().filter(func(who: ResidentState) -> bool:
			return who.age != "baby" and who.off_lot.is_empty())
	if known.is_empty() or members.is_empty():
		return
	var npc: ResidentState = known[random.randi_range(0, known.size() - 1)]
	var who: ResidentState = members[random.randi_range(0, members.size() - 1)]
	_world.relations.change(who.uid, npc.uid, float(call.get("friendship", 3)), 0.0, _world.minute)
	_world.change_need(who, "need.social", float(call.get("social", 8)))
	_world.notify("%s ligou para conversar com %s." % [npc.name, who.name])


# --- Rotina dos vizinhos ---------------------------------------------------------

## Onde o vizinho costuma estar agora: "home", "work" ou o id de um lugar.
func place_of(npc: ResidentState, hour: int) -> String:
	var routines: Array = rules().get("routines", [])
	if routines.is_empty():
		return "home"
	var place: String = "home"
	for step: Variant in routines[npc.uid % routines.size()] as Array:
		if hour >= int((step as Array)[0]):
			place = str((step as Array)[1])
	if place == "work" and npc.career.is_empty():
		return "lot.park" if npc.age in ["young", "adult", "elder"] else "lot.library"
	return place


func place_name(place: String) -> String:
	return str((rules().get("place_names", {}) as Dictionary).get(place, place))


# --- Feira -----------------------------------------------------------------------

func is_market_day() -> bool:
	return _world.day() % 7 == int(rules().get("market_weekday", 5))


func price_factor() -> float:
	return float(rules().get("market_factor", 0.7)) if is_market_day() else 1.0


# --- Save ------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"found": found.duplicate(true), "completed": completed.duplicate(), "broken": broken.duplicate(),
			"harvested": _harvested.duplicate(), "rolls": _rolls}


func load_dict(data: Dictionary) -> void:
	reset()
	var saved: Variant = data.get("found", {})
	if saved is Dictionary:
		found = (saved as Dictionary).duplicate(true)
	for id: Variant in data.get("completed", []) as Array:
		completed.append(str(id))
	broken = (data.get("broken", {}) as Dictionary).duplicate()
	for key: Variant in (data.get("harvested", {}) as Dictionary):
		_harvested[str(key)] = int((data["harvested"] as Dictionary)[key])
	_rolls = int(data.get("rolls", 0))
