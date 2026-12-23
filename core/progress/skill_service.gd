class_name SkillService
extends RefCounted
## XP, níveis e o efeito de cada habilidade. Sem nós; números em data/skills e
## config.progress.

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.progress").get("skills", {})


func max_level() -> int:
	return int(rules().get("max_level", 10))


## XP acumulado necessário para chegar ao nível (o nível n custa 60×n).
func total_for(level: int) -> float:
	return float(rules().get("xp_per_level", 60)) * level * (level + 1) / 2.0


func level_of(who: ResidentState, skill: String) -> int:
	var xp: float = who.skills.get(skill, 0.0)
	var level: int = 0
	while level < max_level() and xp >= total_for(level + 1) - 0.0001:
		level += 1
	return level


## 0..1 do caminho até o próximo nível (1 no máximo).
func progress(who: ResidentState, skill: String) -> float:
	var level: int = level_of(who, skill)
	if level >= max_level():
		return 1.0
	return (who.skills.get(skill, 0.0) - total_for(level)) / (total_for(level + 1) - total_for(level))


func add_xp(who: ResidentState, skill: String, amount: float) -> void:
	var before: int = level_of(who, skill)
	who.skills[skill] = WorldSim.exact(minf(who.skills.get(skill, 0.0) + amount, total_for(max_level())))
	var after: int = level_of(who, skill)
	if after > before:
		_world.notify("%s subiu para %s nível %d!" % [who.name, _world.library.skills[skill].display_name, after])
		_world.leveled_up.emit(who.uid, skill)
		if after == max_level():
			_world.legacy.score("skill10", skill)
			_world.diary.add("skill", "%s chegou ao nível %d de %s." % [who.name, after,
					_world.library.skills[skill].display_name], [who])


## Um minuto treinando.
func train(who: ResidentState, skill: String) -> void:
	var amount: float = float(rules().get("xp_per_minute", 1.0))
	for def: TraitDef in TraitRules.of(_world.library, who):
		amount *= float(def.xp.get(skill, 1.0))
	add_xp(who, skill, amount)
	var product: Dictionary = _world.library.skills[skill].product
	if not product.is_empty():
		_produce(who, skill, product)


func _produce(who: ResidentState, skill: String, product: Dictionary) -> void:
	var counter: String = str(product["counter"])
	var minutes_key: String = counter + "_minutes"
	who.counters[minutes_key] = who.counters.get(minutes_key, 0) + 1
	if who.counters[minutes_key] < int(product["minutes"]):
		return
	who.counters[minutes_key] = 0
	who.counters[counter] = who.counters.get(counter, 0) + 1
	var value: int = int(product["value_per_level"]) * maxi(level_of(who, skill), 1)
	_world.funds += value
	_world.notify(str(product["message"]) % [who.name, "ƒ %d" % value])


## Multiplicador dos ganhos de uma necessidade numa ação que treina `skill`.
func gain_factor(who: ResidentState, skill: String, need_id: String) -> float:
	var def: SkillDef = _world.library.skills.get(skill)
	if def == null or def.gain_need != need_id:
		return 1.0
	return 1.0 + def.gain_per_level * level_of(who, skill)


func decay_factor(who: ResidentState, need_id: String) -> float:
	var value: float = 1.0
	for def: SkillDef in _world.library.skills.values():
		if def.decay_need == need_id:
			value *= 1.0 - def.decay_per_level * level_of(who, def.id)
	return value


func acceptance(who: ResidentState) -> float:
	var value: float = 0.0
	for def: SkillDef in _world.library.skills.values():
		value += def.acceptance_per_level * level_of(who, def.id)
	return value
