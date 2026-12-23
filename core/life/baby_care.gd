class_name BabyCare
extends RefCounted
## Quem cuida dos bebês. Um adulto em casa atende cada necessidade baixa; sem
## adulto, uma babá segura as pontas. Sem nós.

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.lifecycle").get("baby", {})


func decay(baby: ResidentState) -> void:
	var table: Dictionary = rules()["decay_per_hour"]
	for need_id: String in table:
		_world.change_need(baby, need_id, -float(table[need_id]) / 60.0)


func is_crying(baby: ResidentState) -> bool:
	return (rules()["care"] as Dictionary).keys().any(
			func(id: String) -> bool: return baby.needs[id] < float(rules()["cry_below"]))


func tick() -> void:
	var care: Dictionary = rules()["care"]
	for baby: ResidentState in _world.household_members():
		if baby.age != "baby" or not baby.off_lot.is_empty():
			continue
		var carers: Array[ResidentState] = _carers()
		if carers.is_empty():
			_sitter(baby)
			continue
		for need_id: String in care:
			var value: float = baby.needs[need_id]
			if value >= float(rules()["care_below"]) or _attended(baby, str(care[need_id])):
				continue
			var critical: bool = value < float(rules()["critical_below"])
			if _world.autonomy_level == WorldSim.Autonomy.OFF and not critical:
				continue
			_assign(baby, str(care[need_id]), carers, critical)


func _carers() -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for who: ResidentState in _world.household_members():
		if who.age in (rules()["carer_ages"] as Array) and not _world.is_out(who):
			result.append(who)
	return result


func _sitter(baby: ResidentState) -> void:
	var floor_value: float = float(rules()["sitter_floor"])
	for need_id: String in rules()["care"] as Dictionary:
		baby.needs[need_id] = maxf(baby.needs[need_id], floor_value)


func _attended(baby: ResidentState, interaction_id: String) -> bool:
	return _world.residents.values().any(func(who: ResidentState) -> bool:
			return who.queue.any(func(a: SimAction) -> bool:
					return a.interaction_id == interaction_id and a.target_uid == baby.uid))


## Prefere quem está livre e perto; no aperto, acorda ou interrompe alguém.
func _assign(baby: ResidentState, interaction_id: String, carers: Array[ResidentState], critical: bool) -> void:
	var best: ResidentState = null
	var best_score: float = INF
	var reachable: bool = false
	for who: ResidentState in carers:
		if _world.runner.care_cell(who, baby).x < 0:
			continue
		reachable = true
		var action: SimAction = who.current()
		var score: float = _world.distance(who.position, baby.position)
		if action != null:
			var def: InteractionDef = _world.library.interactions[action.interaction_id]
			if not critical and (action.source != SimAction.Source.AUTO or def.asleep or def.target == "baby"):
				continue
			if not def.cancellable:
				score += 10000.0
			elif def.target == "baby":
				score += 500.0
			elif action.source == SimAction.Source.PLAYER:
				score += 1000.0
			else:
				score += 100.0 if def.asleep else 20.0
		if score < best_score:
			best = who
			best_score = score
	if not reachable:
		# Ninguém alcança o berço: a babá dá um jeito, e a casa é avisada.
		if critical:
			_world.notify("Ninguém consegue chegar até %s!" % baby.name)
			_sitter(baby)
		return
	if best == null or best_score >= 10000.0:
		return
	var current: SimAction = best.current()
	if current != null and current.source == SimAction.Source.AUTO:
		_world.runner.drop_autonomous(best)
		current = best.current()
	var urgent: bool = critical and current != null
	if urgent and current.phase != SimAction.Phase.QUEUED and _world.library.interactions[current.interaction_id].target != "baby":
		_world.runner.drop(best, current)
	var added: SimAction = _world.runner.push(best, interaction_id, baby.uid, Vector2i.ZERO, SimAction.Source.AUTO)
	if urgent:
		best.queue.erase(added)
		var front: SimAction = best.current()
		best.queue.insert(1 if front != null and front.phase != SimAction.Phase.QUEUED else 0, added)
