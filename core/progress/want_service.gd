class_name WantService
extends RefCounted
## Desejos curtos e metas de aspiração. Sem nós; dados em data/wants,
## data/aspirations e config.progress.

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.progress").get("wants", {})


func tick() -> void:
	var block: int = _world.minute / (int(rules()["change_hours"]) * 60)
	var check: bool = _world.minute % int(_world.config("config.progress").get("aspiration_check_minutes", 10)) == 0
	for who: ResidentState in _world.residents.values():
		if who.visit != "" or who.age == "baby":
			continue
		if who.want_block != block:
			who.want_block = block
			_roll(who)
		if check:
			check_aspiration(who)


## Sorteio próprio (semente, pessoa, período): não mexe no RNG da simulação.
func _roll(who: ResidentState) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash([_world.world_seed, who.uid, who.want_block])
	var pool: Array[String] = []
	for id: String in _world.library.wants:
		if _possible(who, _world.library.wants[id]):
			pool.append(id)
	who.wants.clear()
	for i: int in mini(int(rules()["slots"]) + TraitRules.extra_wants(_world.library, who), pool.size()):
		var id: String = pool[random.randi_range(0, pool.size() - 1)]
		pool.erase(id)
		who.wants.append({"id": id, "done": false})


func _possible(who: ResidentState, want: Dictionary) -> bool:
	if want.has("ages") and not who.age in (want["ages"] as Array):
		return false
	if bool(want.get("buy", false)):
		return true
	for value: Variant in want.get("interactions", []) as Array:
		var id: String = str(value)
		if _world.library.socials.has(id):
			if _world.residents.size() > 1:
				return true
			continue
		for state: ObjectState in _world.lot.objects.values():
			if id in _world.library.objects[state.def_id].interactions:
				return true
	return false


func on_action(who: ResidentState, interaction_id: String) -> void:
	for want: Dictionary in who.wants:
		var data: Dictionary = _world.library.wants.get(want["id"], {})
		if not want["done"] and interaction_id in (data.get("interactions", []) as Array):
			_fulfil(who, want, data)


func on_buy() -> void:
	for who: ResidentState in _world.residents.values():
		for want: Dictionary in who.wants:
			var data: Dictionary = _world.library.wants.get(want["id"], {})
			if not want["done"] and bool(data.get("buy", false)):
				_fulfil(who, want, data)


func _fulfil(who: ResidentState, want: Dictionary, data: Dictionary) -> void:
	want["done"] = true
	var settings: Dictionary = rules()
	var step: int = int(settings["reward_every"])
	var before: int = who.points / step
	who.points += int(settings["points"])
	_world.notify("%s realizou um desejo: %s (+%d)." % [who.name, str(data.get("text", "")).to_lower(), int(settings["points"])])
	if who.points / step == before:
		return
	for reward: Dictionary in settings["rewards"]:
		if not str(reward["id"]) in who.rewards:
			who.rewards.append(str(reward["id"]))
			_world.notify("%s ganhou a recompensa %s!" % [who.name, reward["name"]])
			return
	_world.funds += int(settings["extra_reward_money"])
	_world.notify("%s ganhou um prêmio de ƒ %d!" % [who.name, int(settings["extra_reward_money"])])


func reward_factor(who: ResidentState, need_id: String) -> float:
	var value: float = 1.0
	for reward: Dictionary in rules().get("rewards", []) as Array:
		if str(reward["id"]) in who.rewards:
			value *= float((reward["decay"] as Dictionary).get(need_id, 1.0))
	return value


func goals_of(who: ResidentState) -> Array[Dictionary]:
	var def: TraitDef = _world.library.aspirations.get(who.aspiration)
	var none: Array[Dictionary] = []
	return def.goals if def != null else none


func check_aspiration(who: ResidentState) -> void:
	var goals: Array[Dictionary] = goals_of(who)
	for i: int in goals.size():
		if i in who.goals_done or not _met(who, goals[i]):
			continue
		who.goals_done.append(i)
		_world.notify("%s cumpriu uma meta: %s." % [who.name, goals[i]["text"]])
		if who.goals_done.size() == goals.size():
			var money: int = int(_world.config("config.progress").get("aspiration_reward", 1000))
			_world.funds += money
			_world.notify("%s realizou a aspiração %s! (+ƒ %d)" % [who.name,
					_world.library.aspirations[who.aspiration].display_name, money])
			_world.legacy.score("aspiration", who.aspiration)
			_world.diary.add("aspiration", "%s realizou a aspiração %s." % [who.name,
					_world.library.aspirations[who.aspiration].display_name], [who])


func _met(who: ResidentState, goal: Dictionary) -> bool:
	match str(goal.get("type", "")):
		"skill":
			return _world.skills.level_of(who, str(goal["skill"])) >= int(goal["level"])
		"career_level":
			return not who.career.is_empty() and who.career_level >= int(goal["level"])
		"counter":
			return who.counters.get(str(goal["counter"]), 0) >= int(goal["count"])
		"funds":
			return _world.funds >= int(goal["amount"])
		"home_objects":
			return _world.town.home_lot().objects.size() >= int(goal["count"])
		"home_value":
			var home: LotState = _world.town.home_lot()
			return _world.economy.build_value(home) + _world.economy.furniture_value(home) >= int(goal["amount"])
		"friend", "bond":
			var badges: Dictionary = _world.config("config.social").get("badges", {})
			for other: ResidentState in _world.residents.values() + _world.away.values():
				if other.uid == who.uid:
					continue
				if goal["type"] == "friend" and _world.relations.friendship(who.uid, other.uid) >= float(badges.get("friend", 30)):
					return true
				if goal["type"] == "bond" and _world.relations.bond(who.uid, other.uid) in (goal["bonds"] as Array):
					return true
	return false
