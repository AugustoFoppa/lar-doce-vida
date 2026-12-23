class_name Relationships
extends RefCounted
## Amizade, romance, vínculo (namoro/casamento) e parentesco. Só dados e contas
## sobre pares de moradores; as regras das conversas ficam em SocialService.

const PARENT := "parent"  ## a é mãe/pai de b
const SIBLING := "sibling"
const COUPLE := "couple"

## "menor:maior" -> {"f", "r", "bond", "last"}
var pairs: Dictionary[String, Dictionary] = {}
## {"type", "a", "b"}
var family: Array[Dictionary] = []


static func key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


func met(a: int, b: int) -> bool:
	return pairs.has(key(a, b))


func friendship(a: int, b: int) -> float:
	return float(_read(a, b).get("f", 0.0))


func romance(a: int, b: int) -> float:
	return float(_read(a, b).get("r", 0.0))


## "", "dating" ou "married".
func bond(a: int, b: int) -> String:
	return str(_read(a, b).get("bond", ""))


func _read(a: int, b: int) -> Dictionary:
	return pairs.get(key(a, b), {})


func _pair(a: int, b: int) -> Dictionary:
	var id: String = key(a, b)
	if not pairs.has(id):
		pairs[id] = {"f": 0.0, "r": 0.0, "bond": "", "last": 0}
	return pairs[id]


func change(a: int, b: int, friendship_delta: float, romance_delta: float, minute: int) -> void:
	var pair: Dictionary = _pair(a, b)
	pair["f"] = WorldSim.exact(clampf(float(pair["f"]) + friendship_delta, -100.0, 100.0))
	pair["r"] = WorldSim.exact(clampf(float(pair["r"]) + romance_delta, -100.0, 100.0))
	pair["last"] = minute


func set_bond(a: int, b: int, value: String) -> void:
	_pair(a, b)["bond"] = value


## Quem partiu não prende mais ninguém num namoro ou casamento.
func end_bonds(uid: int) -> void:
	for id: String in pairs:
		if id.get_slice(":", 0).to_int() == uid or id.get_slice(":", 1).to_int() == uid:
			pairs[id]["bond"] = ""


## Com quem está namorando ou casado, ou 0.
func partner_of(uid: int) -> int:
	for id: String in pairs:
		if str(pairs[id]["bond"]).is_empty():
			continue
		var a: int = id.get_slice(":", 0).to_int()
		var b: int = id.get_slice(":", 1).to_int()
		if a == uid or b == uid:
			return b if a == uid else a
	return 0


func add_family(type: String, a: int, b: int) -> void:
	family.append({"type": type, "a": a, "b": b})


## Parentes de sangue: têm um ancestral em comum (irmãos contam como um só),
## o que cobre pais, filhos, avós, netos, irmãos, tios e primos.
func are_relatives(a: int, b: int) -> bool:
	var mine: Dictionary = _line(a)
	return _line(b).keys().any(func(id: int) -> bool: return mine.has(id))


## O que `other` é de `uid`: "parent", "child", "sibling", "relative" ou "".
func kinship(uid: int, other: int) -> String:
	for link: Dictionary in family:
		var a: int = int(link["a"])
		var b: int = int(link["b"])
		if str(link["type"]) == PARENT:
			if a == other and b == uid:
				return "parent"
			if a == uid and b == other:
				return "child"
	if not are_relatives(uid, other):
		return ""
	return "sibling" if _group(uid) == _group(other) else "relative"


## Menor uid do grupo de irmãos.
func _group(uid: int) -> int:
	var members: Array[int] = [uid]
	var index: int = 0
	while index < members.size():
		for link: Dictionary in family:
			if str(link["type"]) != SIBLING:
				continue
			for pair: Array in [["a", "b"], ["b", "a"]]:
				if int(link[pair[0]]) == members[index] and not int(link[pair[1]]) in members:
					members.append(int(link[pair[1]]))
		index += 1
	return members.min()


## O grupo da pessoa e os dos seus ancestrais.
func _line(uid: int) -> Dictionary:
	var result: Dictionary = {}
	var pending: Array[int] = [_group(uid)]
	while not pending.is_empty():
		var group: int = pending.pop_back()
		if result.has(group):
			continue
		result[group] = true
		for link: Dictionary in family:
			if str(link["type"]) == PARENT and _group(int(link["b"])) == group:
				pending.append(_group(int(link["a"])))
	return result


## Um dia sem contato esfria a amizade e o romance, na direção do zero.
func decay_day(friendship_step: float, romance_step: float, minute: int) -> void:
	for pair: Dictionary in pairs.values():
		if minute - int(pair["last"]) < SimClock.MINUTES_PER_DAY:
			continue
		pair["f"] = WorldSim.exact(move_toward(float(pair["f"]), 0.0, friendship_step))
		pair["r"] = WorldSim.exact(move_toward(float(pair["r"]), 0.0, romance_step))


func to_dict() -> Dictionary:
	return {"pairs": pairs.duplicate(true), "family": family.duplicate(true)}


static func from_dict(data: Dictionary) -> Relationships:
	var result := Relationships.new()
	var saved: Dictionary = data.get("pairs", {}) if data.get("pairs", {}) is Dictionary else {}
	for id: String in saved:
		if saved[id] is Dictionary:
			var pair: Dictionary = saved[id]
			result.pairs[id] = {"f": float(pair.get("f", 0.0)), "r": float(pair.get("r", 0.0)),
					"bond": str(pair.get("bond", "")), "last": int(pair.get("last", 0))}
	for link: Variant in data.get("family", []) as Array:
		if link is Dictionary:
			var item: Dictionary = link
			result.add_family(str(item.get("type", "")), int(item.get("a", 0)), int(item.get("b", 0)))
	return result
