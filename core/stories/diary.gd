class_name Diary
extends RefCounted
## Diário da família: {day, season, kind, text, people[], milestone, photo?}.
## Os marcos ficam para sempre; as entradas comuns mais antigas saem primeiro.

const MILESTONES: Array[String] = ["birth", "adoption", "marriage", "stage", "aspiration", "challenge", "farewell", "move"]

var entries: Array[Dictionary] = []

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func reset() -> void:
	entries.clear()


## `people`: moradores ou nomes.
func add(kind: String, text: String, people: Array = []) -> Dictionary:
	var names: Array = people.map(func(who: Variant) -> String:
			return (who as ResidentState).name if who is ResidentState else str(who))
	var entry: Dictionary = {"day": _world.day(), "season": _world.climate.season(), "kind": kind, "text": text,
			"people": names, "milestone": kind in MILESTONES}
	entries.append(entry)
	_trim()
	return entry


func people() -> Array[String]:
	var result: Array[String] = []
	for entry: Dictionary in entries:
		for who: Variant in entry["people"] as Array:
			if not str(who) in result:
				result.append(str(who))
	return result


## Mais novas primeiro; `who` vazio traz tudo.
func of(who: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i: int in range(entries.size() - 1, -1, -1):
		if who.is_empty() or who in (entries[i]["people"] as Array):
			result.append(entries[i])
	return result


func _trim() -> void:
	var limit: int = int(_world.config("config.stories").get("diary_limit", 500))
	while entries.size() > limit:
		var index: int = 0
		for i: int in entries.size():
			if not bool(entries[i]["milestone"]):
				index = i
				break
		entries.remove_at(index)


func to_dict() -> Array:
	return entries.duplicate(true)


func load_dict(data: Array) -> void:
	reset()
	for raw: Variant in data:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		entry["day"] = int(entry.get("day", 0))
		entry["season"] = str(entry.get("season", ""))
		entry["kind"] = str(entry.get("kind", ""))
		entry["text"] = str(entry.get("text", ""))
		entry["people"] = entry.get("people", []) as Array
		entry["milestone"] = bool(entry.get("milestone", false))
		entries.append(entry)
