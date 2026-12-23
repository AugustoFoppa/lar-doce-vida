class_name BuffSystem
extends RefCounted
## Buffs e emoção dominante.


## `around` = {"ambience": int, "dark": bool} do lugar onde o morador está.
static func update(resident: ResidentState, library: ContentLibrary, around: Dictionary = {}) -> void:
	for id: String in library.buffs:
		var def: BuffDef = library.buffs[id]
		if TraitRules.suppresses(library, resident, id):
			resident.buffs.erase(id)
		elif not def.condition.is_empty():
			if _holds(def.condition, resident, around):
				resident.buffs[id] = -1
			else:
				resident.buffs.erase(id)
		elif resident.buffs.has(id):
			resident.buffs[id] -= 1
			if resident.buffs[id] <= 0:
				resident.buffs.erase(id)
	resident.emotion = emotion_of(resident, library)


static func _holds(condition: Dictionary, resident: ResidentState, around: Dictionary) -> bool:
	if condition.has("around"):
		return bool(around.get(str(condition["around"]), false))
	if condition.has("trait"):
		return str(condition["trait"]) in resident.traits
	if condition.has("ambience_at_least"):
		return int(around.get("ambience", 0)) >= int(condition["ambience_at_least"])
	if condition.has("dark"):
		return bool(around.get("dark", false))
	return resident.needs.get(str(condition.get("need", "")), 100.0) < float(condition.get("below", 0.0))


## Maior soma de pesos; sem nenhuma, Feliz se a média for alta, senão Neutro.
static func emotion_of(resident: ResidentState, library: ContentLibrary) -> String:
	var totals: Dictionary[String, int] = {}
	for id: String in resident.buffs:
		var def: BuffDef = library.buffs.get(id)
		if def != null:
			totals[def.emotion] = totals.get(def.emotion, 0) + def.weight
	var best: String = ""
	var best_weight: int = 0
	# Empate: vence a emoção do buff listado primeiro nos dados.
	for id: String in library.buffs:
		var emotion: String = library.buffs[id].emotion
		if totals.get(emotion, 0) > best_weight:
			best = emotion
			best_weight = totals[emotion]
	if best_weight >= 1:
		return best
	var config: Dictionary = library.configs.get("config.mood", {})
	if average_need(resident) >= float(config.get("happy_average", 70.0)):
		return str(config.get("happy", "happy"))
	return str(config.get("neutral", "neutral"))


static func average_need(resident: ResidentState) -> float:
	if resident.needs.is_empty():
		return 0.0
	var total: float = 0.0
	for value: float in resident.needs.values():
		total += value
	return total / resident.needs.size()
