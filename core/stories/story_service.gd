class_name StoryService
extends RefCounted
## Acontecimentos com escolhas (data/events). Às 17h há um sorteio com semente
## própria; o cartão espera a resposta. Nenhum resultado mata, separa ou apaga
## nada, e o dinheiro nunca fica negativo.

var frequency: String = "normal"
## {"id", "who", "neighbor", "neighbor_name"} ou vazio.
var pending: Dictionary = {}
var last_minute: int = -100000
## id -> dia em que aconteceu pela última vez.
var history: Dictionary = {}
var follow_ups: Array[Dictionary] = []

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.stories")


func reset() -> void:
	pending = {}
	last_minute = -100000
	history.clear()
	follow_ups.clear()


func tick() -> void:
	if _world.minute % SimClock.MINUTES_PER_DAY != int(rules()["hour"]) * 60:
		return
	var chance: float = float((rules()["frequencies"] as Dictionary).get(frequency, 0.0))
	if chance <= 0.0 or not pending.is_empty() or not _world.parties.party.is_empty() or not _world.town.at_home() \
			or _world.minute - last_minute < int(rules()["min_gap_hours"]) * 60:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("story:%d:%d" % [_world.world_seed, _world.day()])
	for i: int in follow_ups.size():
		var next: Dictionary = follow_ups[i]
		if int(next["day"]) <= _world.day():
			follow_ups.remove_at(i)
			_start(str(next["event"]), rng, int(next["who"]))
			return
	if rng.randf() >= chance:
		return
	var options: Array[String] = []
	var total: float = 0.0
	for id: String in _world.library.events:
		if available(id):
			options.append(id)
			total += float(_world.library.events[id].get("weight", 1.0))
	var roll: float = rng.randf() * total
	for id: String in options:
		roll -= float(_world.library.events[id].get("weight", 1.0))
		if roll <= 0.0:
			_start(id, rng, 0)
			return


## Condições e descanso de um evento sorteável.
func available(id: String) -> bool:
	var data: Dictionary = _world.library.events[id]
	if bool(data.get("follow", false)):
		return false
	if history.has(id):
		if bool(data.get("once", false)) or _world.day() - int(history[id]) < int(rules()["cooldown_days"]):
			return false
	if _world.day() < int(data.get("min_day", 0)) or _world.funds < int(data.get("min_funds", 0)):
		return false
	var seasons: Array = data.get("seasons", [])
	if not seasons.is_empty() and not _world.climate.season() in seasons:
		return false
	if bool(data.get("has_pet", false)) and _world.pets.pets.is_empty():
		return false
	if bool(data.get("has_child", false)) and not _world.household_members().any(
			func(who: ResidentState) -> bool: return who.age == "child"):
		return false
	var interaction: String = str(data.get("has_interaction", ""))
	if not interaction.is_empty() and not _world.lot.objects.values().any(func(state: ObjectState) -> bool:
			return interaction in _world.library.objects[state.def_id].interactions):
		return false
	if bool(data.get("needs_neighbor", false)) and _world.town.npcs().is_empty():
		return false
	return not _candidates(data).is_empty()


func _candidates(data: Dictionary) -> Array[ResidentState]:
	var ages: Array = data.get("ages", [])
	var skill: Dictionary = data.get("skill", {})
	return _world.household_members().filter(func(who: ResidentState) -> bool:
		if who.age == "baby" or not who.off_lot.is_empty() or not who.leaving.is_empty():
			return false
		if not ages.is_empty() and not who.age in ages:
			return false
		return skill.is_empty() or _world.skills.level_of(who, str(skill["id"])) >= int(skill["level"]))


func _start(id: String, rng: RandomNumberGenerator, preferred: int) -> void:
	if not _world.library.events.has(id):
		return
	var data: Dictionary = _world.library.events[id]
	var people: Array[ResidentState] = _candidates(data)
	if people.is_empty():
		return
	var who: ResidentState = people[rng.randi_range(0, people.size() - 1)]
	for other: ResidentState in people:
		if other.uid == preferred:
			who = other
	var npcs: Array[ResidentState] = _world.town.npcs()
	var npc: ResidentState = null if npcs.is_empty() else npcs[rng.randi_range(0, npcs.size() - 1)]
	pending = {"id": id, "who": who.uid, "neighbor": 0 if npc == null else npc.uid,
			"neighbor_name": "a vizinhança" if npc == null else npc.name}
	history[id] = _world.day()
	last_minute = _world.minute


func fill(text: String) -> String:
	var who: ResidentState = _world.person(int(pending.get("who", 0)))
	return text.replace("{nome}", "alguém" if who == null else who.name) \
			.replace("{vizinho}", str(pending.get("neighbor_name", "")))


func data() -> Dictionary:
	return _world.library.events.get(str(pending.get("id", "")), {})


## Motivo para a escolha estar indisponível, ou "".
func choice_refusal(index: int) -> String:
	var choices: Array = data().get("choices", [])
	if index < 0 or index >= choices.size():
		return "Escolha desconhecida"
	if _world.funds < int((choices[index] as Dictionary).get("cost", 0)):
		return "Dinheiro insuficiente"
	return ""


## Aplica a escolha e devolve o que aconteceu ("" se não deu).
func choose(index: int) -> String:
	if pending.is_empty() or not choice_refusal(index).is_empty():
		return ""
	var event: Dictionary = data()
	var choice: Dictionary = (event["choices"] as Array)[index]
	var who: ResidentState = _world.person(int(pending["who"]))
	_money(-int(choice.get("cost", 0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("outcome:%d:%d:%s:%d" % [_world.world_seed, last_minute, pending["id"], index])
	var outcome: Dictionary = _outcome(choice, who, rng)
	var text: String = fill(str(outcome.get("text", "")))
	for effect: Variant in outcome.get("effects", []) as Array:
		_apply(effect as Dictionary, who, rng)
	var next: Dictionary = outcome.get("follow_up", {})
	if not next.is_empty():
		follow_ups.append({"event": str(next["event"]), "day": _world.day() + int(next["days"]), "who": int(pending["who"])})
	_world.diary.add("event", "%s: %s" % [event["title"], text], [] if who == null else [who])
	pending = {}
	return text


func _outcome(choice: Dictionary, who: ResidentState, rng: RandomNumberGenerator) -> Dictionary:
	var all: Array = choice["outcomes"]
	# Quem tem a habilidade pedida fica com o resultado dela.
	for raw: Variant in all:
		var need: Dictionary = (raw as Dictionary).get("requires", {})
		if not need.is_empty() and who != null and _world.skills.level_of(who, str(need["skill"])) >= int(need["level"]):
			return raw
	var open: Array = all.filter(func(o: Variant) -> bool: return not (o as Dictionary).has("requires"))
	var roll: float = rng.randf()
	for raw: Variant in open:
		var outcome: Dictionary = raw
		if bool(outcome.get("rest", false)):
			return outcome
		var chance: float = float(outcome.get("chance", 1.0))
		var bonus: Dictionary = outcome.get("per_level", {})
		if not bonus.is_empty() and who != null:
			chance += float(bonus["value"]) * _world.skills.level_of(who, str(bonus["skill"]))
		roll -= chance
		if roll < 0.0:
			return outcome
	return open.back()


func _money(amount: int) -> void:
	var loss: int = -int(rules()["max_loss"])
	_world.funds = maxi(_world.funds + maxi(amount, loss), mini(_world.funds, 0))


func _apply(effect: Dictionary, who: ResidentState, rng: RandomNumberGenerator) -> void:
	var targets: Array[ResidentState] = []
	if bool(effect.get("all", false)):
		targets = _world.household_members()
	elif who != null:
		targets.append(who)
	match str(effect["type"]):
		"funds":
			_money(int(effect["amount"]))
		"need":
			var id: String = str(effect["need"])
			for target: ResidentState in targets:
				target.needs[id] = WorldSim.exact(clampf(target.needs[id] + float(effect["amount"]), 0.0,
						_world.library.needs[id].max_value))
		"buff":
			for target: ResidentState in targets:
				_world.apply_effects(target, [{"type": "add_buff", "buff": effect["buff"]}])
		"friendship":
			var neighbor: int = int(pending.get("neighbor", 0))
			if neighbor != 0 and who != null:
				_world.relations.change(who.uid, neighbor, float(effect["amount"]), 0.0, _world.minute)
		"xp":
			if who != null:
				_world.skills.add_xp(who, str(effect["skill"]), float(effect["amount"]))
		"collection_item":
			var missing: Array[Array] = []
			for id: String in _world.library.collections:
				if str(_world.library.collections[id].get("source", "")) == FoodService.COOK:
					continue
				for item: String in _world.village.items_of(id):
					if not item in _world.village.found_of(id):
						missing.append([id, item])
			if not missing.is_empty():
				var pick: Array = missing[rng.randi_range(0, missing.size() - 1)]
				_world.village.add(str(pick[0]), str(pick[1]))
		"diary":
			_world.diary.add("keepsake", fill(str(effect["text"])), [] if who == null else [who])


func to_dict() -> Dictionary:
	return {"pending": pending.duplicate(), "last_minute": last_minute, "history": history.duplicate(),
			"follow_ups": follow_ups.duplicate(true)}


func load_dict(saved: Dictionary) -> void:
	reset()
	last_minute = int(saved.get("last_minute", last_minute))
	var seen: Dictionary = saved.get("history", {})
	for id: Variant in seen:
		history[str(id)] = int(seen[id])
	for raw: Variant in saved.get("follow_ups", []) as Array:
		var next: Dictionary = raw
		follow_ups.append({"event": str(next.get("event", "")), "day": int(next.get("day", 0)), "who": int(next.get("who", 0))})
	var waiting: Dictionary = saved.get("pending", {})
	if _world.library.events.has(str(waiting.get("id", ""))):
		pending = {"id": str(waiting["id"]), "who": int(waiting.get("who", 0)),
				"neighbor": int(waiting.get("neighbor", 0)), "neighbor_name": str(waiting.get("neighbor_name", ""))}
