class_name LegacyService
extends RefCounted
## O legado: fundador, herdeiros, relíquias, livro da família e pontos.
## Ninguém sai do livro. Números em config.legacy. Sem nós.

const HEIR_AGES: Array[String] = ["teen", "young", "adult", "elder"]
const GROWN: Array[String] = ["young", "adult", "elder"]

var active: bool = false
var founder_uid: int = 0
var founder_name: String = ""
var heir_uid: int = 0  ## quem carrega a história nesta geração
var next_heir: int = 0  ## escolhido, esperando crescer
var generation: int = 1
## uid (texto) -> {uid, name, gender, appearance, age, traits, aspiration, parents, partner, born_day, generation, status}.
var book: Dictionary = {}
var used_relics: Array[String] = []
var points: int = 0
var scored: Array[String] = []
var relic_pending: bool = false
var postponed: bool = false
var certificate: bool = false  ## já entregue
var certificate_pending: bool = false

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.legacy")


func reset() -> void:
	active = false
	founder_uid = 0
	founder_name = ""
	heir_uid = 0
	next_heir = 0
	generation = 1
	book.clear()
	used_relics.clear()
	points = 0
	scored.clear()
	relic_pending = false
	postponed = false
	certificate = false
	certificate_pending = false


## Jovens e adultos da casa que podem fundar o legado.
func founders() -> Array[ResidentState]:
	return _world.household_members().filter(func(who: ResidentState) -> bool: return who.age in ["young", "adult"])


func start(uid: int) -> String:
	if active:
		return "O legado já começou"
	var founder: ResidentState = _world.residents.get(uid)
	if founder == null or not founder in founders():
		return "Escolham um jovem ou adulto da casa"
	active = true
	founder_uid = uid
	founder_name = founder.name
	heir_uid = uid
	_world.life.aging = true
	_record(founder, 1)
	sync()
	_world.diary.add("stage", "%s começou o legado da família." % founder.name, [founder])
	return ""


func tick() -> void:
	if active and _world.minute % 10 == 0:
		sync()
		if _world.town.at_home():
			var value: int = _world.town.sale_value()
			for limit: Variant in rules()["house_values"] as Array:
				if value > int(limit):
					score("house", str(int(limit)))


## Atualiza o livro e adianta o que estiver esperando.
func sync() -> void:
	if not active:
		return
	var waiting: Array[ResidentState] = []
	for who: ResidentState in _world.household_members():
		if book.has(str(who.uid)):
			_update(who)
		else:
			waiting.append(who)
	while not waiting.is_empty():
		var placed: bool = false
		for who: ResidentState in waiting.duplicate():
			var at: int = _generation_of(who.uid)
			if at != -1000:
				_record(who, at)
				waiting.erase(who)
				placed = true
		if not placed:
			_record(waiting.pop_front(), generation)
	_advance()


## Geração pelo parentesco com alguém do livro; -1000 se ainda não dá.
func _generation_of(uid: int) -> int:
	var family: Array[Dictionary] = _world.relations.family
	for link: Dictionary in family:
		if str(link["type"]) == Relationships.PARENT:
			if int(link["b"]) == uid and book.has(str(link["a"])):
				return int(book[str(link["a"])]["generation"]) + 1
			if int(link["a"]) == uid and book.has(str(link["b"])):
				return int(book[str(link["b"])]["generation"]) - 1
	var partner: int = _world.relations.partner_of(uid)
	if book.has(str(partner)):
		return int(book[str(partner)]["generation"])
	for link: Dictionary in family:
		if str(link["type"]) == Relationships.SIBLING:
			var other: int = int(link["b"]) if int(link["a"]) == uid else (int(link["a"]) if int(link["b"]) == uid else 0)
			if book.has(str(other)):
				return int(book[str(other)]["generation"])
	return -1000


func _record(who: ResidentState, at: int) -> void:
	book[str(who.uid)] = {"uid": who.uid, "born_day": _world.day(), "generation": at, "status": "home",
			"parents": [], "partner": 0}
	_update(who)


func _update(who: ResidentState) -> void:
	var entry: Dictionary = book[str(who.uid)]
	entry["name"] = who.name
	entry["gender"] = who.gender
	entry["age"] = who.age
	entry["appearance"] = who.appearance.to_dict()
	entry["traits"] = who.traits.duplicate()
	entry["aspiration"] = who.aspiration
	entry["status"] = "home"
	var parents: Array = entry["parents"]
	for link: Dictionary in _world.relations.family:
		if str(link["type"]) == Relationships.PARENT and int(link["b"]) == who.uid and not int(link["a"]) in parents:
			parents.append(int(link["a"]))
	var partner: int = _world.relations.partner_of(who.uid)
	if partner != 0:
		entry["partner"] = partner


## "moved" ou "memory". A entrada fica para sempre.
func mark(uid: int, status: String) -> void:
	if not active or not book.has(str(uid)):
		return
	var who: ResidentState = _world.residents.get(uid)
	if who != null:
		_update(who)
	book[str(uid)]["status"] = status


func entry(uid: int) -> Dictionary:
	return book.get(str(uid), {})


func children_of(uid: int) -> Array[int]:
	var result: Array[int] = []
	for key: String in book:
		if uid in (book[key]["parents"] as Array):
			result.append(int(book[key]["uid"]))
	return result


## Filhos do herdeiro atual que ainda moram na casa, de adolescente para cima.
func candidates() -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for uid: int in children_of(heir_uid):
		var who: ResidentState = _world.residents.get(uid)
		if who != null and who.age in HEIR_AGES:
			result.append(who)
	return result


## O que a tela precisa perguntar agora: "heir", "relic", "certificate" ou "".
func pending() -> String:
	if not active:
		return ""
	if relic_pending:
		return "relic"
	if certificate_pending:
		return "certificate"
	if next_heir == 0 and not postponed and candidates().any(
			func(who: ResidentState) -> bool: return who.age in GROWN):
		return "heir"
	return ""


func choose_heir(uid: int) -> String:
	if not candidates().any(func(who: ResidentState) -> bool: return who.uid == uid):
		return "Só um filho de quem conta a história, de adolescente para cima"
	next_heir = uid
	postponed = false
	_advance()
	return ""


func _advance() -> void:
	var who: ResidentState = _world.residents.get(next_heir)
	if next_heir != 0 and who == null:
		next_heir = 0
	if who == null or not who.age in GROWN:
		return
	var previous: int = heir_uid
	heir_uid = who.uid
	next_heir = 0
	postponed = false
	generation = maxi(generation + 1, int(entry(who.uid).get("generation", 1)))
	score("generation")
	_heir_bonus(who, previous)
	relic_pending = not relics_left().is_empty()
	_world.diary.add("stage", "%s agora conta a história: começa a %dª geração." % [who.name, generation], [who])
	if generation >= int(rules()["goal_generations"]) and not certificate:
		certificate = true
		certificate_pending = true
		_place(str(rules()["certificate_object"]), "")
		_world.diary.add("aspiration", "%d gerações! A família ganhou a Árvore da família." % generation, [who])


## +1 nível na habilidade mais alta dos pais (até o limite).
func _heir_bonus(who: ResidentState, previous: int) -> void:
	var best: String = ""
	var best_xp: float = 0.0
	var parents: Array = entry(who.uid).get("parents", []) as Array
	for uid: Variant in parents + [previous]:
		var parent: ResidentState = _world.person(int(uid))
		if parent == null:
			continue
		for skill: String in parent.skills:
			if parent.skills[skill] > best_xp:
				best = skill
				best_xp = parent.skills[skill]
	if best.is_empty():
		return
	var level: int = _world.skills.level_of(who, best)
	if level < int(rules()["heir_bonus_max_level"]):
		_world.skills.add_xp(who, best, _world.skills.total_for(level + 1) - float(who.skills.get(best, 0.0)))


func relics_left() -> Array[String]:
	var result: Array[String] = []
	for id: Variant in rules()["relics"] as Array:
		if not str(id) in used_relics:
			result.append(str(id))
	return result


func choose_relic(def_id: String) -> String:
	if not relic_pending or not def_id in relics_left():
		return "Relíquia indisponível"
	var label: String = "%s de %s" % [_world.library.objects[def_id].display_name, founder_name]
	if not _place(def_id, label):
		return "Não há espaço: liberem um cantinho perto da família"
	used_relics.append(def_id)
	relic_pending = false
	return ""


func _place(def_id: String, label: String) -> bool:
	var uid: int = _world.place_near_family(_world.library.objects[def_id])
	if uid == 0:
		return false
	_world.lot.objects[uid].label = label
	_world.lot_changed([])
	return true


## Irmãos jovens ou adultos podem seguir a vida fora de casa.
func move_out_refusal(uid: int) -> String:
	var who: ResidentState = _world.residents.get(uid)
	if not active or who == null:
		return "Não mora na casa"
	if uid == heir_uid or uid == next_heir:
		return "Quem conta a história fica"
	if not who.age in ["young", "adult"]:
		return "Só jovens e adultos"
	if not children_of(heir_uid).any(func(child: int) -> bool: return child == uid) and not _is_sibling(uid):
		return "Só irmãos de quem conta a história"
	if _world.relations.partner_of(uid) != 0 and _world.residents.has(_world.relations.partner_of(uid)):
		return "Tem um amor em casa"
	if not who.off_lot.is_empty() or not who.leaving.is_empty():
		return "Está fora de casa"
	return ""


func _is_sibling(uid: int) -> bool:
	return _world.relations.kinship(uid, heir_uid) == "sibling"


func move_out(uid: int) -> String:
	var reason: String = move_out_refusal(uid)
	if not reason.is_empty():
		return reason
	var who: ResidentState = _world.residents[uid]
	mark(uid, "moved")
	_world.remove_resident(who)
	_world.notify("%s foi morar na vila. A porta continua aberta!" % who.name)
	_world.diary.add("move", "%s foi morar na vila." % who.name, [who])
	return ""


## Feito que vale pontos. `detail` diferencia os que contam uma vez no legado.
func score(kind: String, detail: String = "") -> void:
	if not active:
		return
	var rule: Dictionary = (rules()["points"] as Dictionary).get(kind, {})
	if rule.is_empty():
		return
	var key: String = "%s:%s" % [kind, detail]
	if str(rule.get("once", "")) == "generation":
		key += ":%d" % generation
	if key in scored:
		return
	scored.append(key)
	points += int(rule["points"])


func to_dict() -> Dictionary:
	if not active:
		return {}
	return {"founder": founder_uid, "founder_name": founder_name, "heir": heir_uid, "next_heir": next_heir,
			"generation": generation, "family_book": book.duplicate(true), "used_relics": used_relics.duplicate(),
			"points": points, "scored": scored.duplicate(), "relic_pending": relic_pending, "postponed": postponed,
			"certificate": certificate, "certificate_pending": certificate_pending}


func load_dict(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		return
	active = true
	founder_uid = int(data.get("founder", 0))
	founder_name = str(data.get("founder_name", ""))
	heir_uid = int(data.get("heir", 0))
	next_heir = int(data.get("next_heir", 0))
	generation = int(data.get("generation", 1))
	points = int(data.get("points", 0))
	relic_pending = bool(data.get("relic_pending", false))
	postponed = bool(data.get("postponed", false))
	certificate = bool(data.get("certificate", false))
	certificate_pending = bool(data.get("certificate_pending", false))
	for id: Variant in data.get("used_relics", []) as Array:
		used_relics.append(str(id))
	for key: Variant in data.get("scored", []) as Array:
		scored.append(str(key))
	var saved: Dictionary = data.get("family_book", {})
	for key: Variant in saved:
		var item: Dictionary = (saved[key] as Dictionary).duplicate(true)
		for field: String in ["uid", "born_day", "generation", "partner"]:
			item[field] = int(item.get(field, 0))
		item["parents"] = (item.get("parents", []) as Array).map(func(v: Variant) -> int: return int(v))
		book[str(key)] = item
