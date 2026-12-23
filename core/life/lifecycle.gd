class_name Lifecycle
extends RefCounted
## Idades, aniversários, gravidez, adoção, genética e a despedida por velhice.
## Sem nós; números em config.lifecycle.

const ADOPT := "int.phone.adopt"

var aging: bool = true
var duration: float = 1.0  ## multiplica os dias de cada fase
var death: bool = false
## Quem partiu: {"name", "appearance"}.
var memorial: Array[Dictionary] = []
## {"index", "until"} enquanto um fantasminha visita.
var ghost: Dictionary = {}

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.lifecycle")


func reset() -> void:
	var defaults: Dictionary = rules().get("defaults", {})
	aging = bool(defaults.get("aging", true))
	duration = float(defaults.get("duration", 1.0))
	death = bool(defaults.get("death", false))
	memorial.clear()
	ghost = {}


func stage_length(age: String) -> int:
	return maxi(ceili(float((rules()["stage_days"] as Dictionary)[age]) * duration), 1)


## Aniversários que faltam para a próxima fase.
func days_left(who: ResidentState) -> int:
	return maxi(stage_length(who.age) - who.age_days, 0)


## Moradores mais bebês a caminho.
func household_size() -> int:
	var total: int = 0
	for who: ResidentState in _world.household_members():
		total += 2 if who.pregnant_until > 0 else 1
	return total


func is_full() -> bool:
	return household_size() >= int(rules()["max_household"])


func tick() -> void:
	var minute_of_day: int = _world.minute % SimClock.MINUTES_PER_DAY
	for who: ResidentState in _world.household_members():
		if who.pregnant_until > 0 and _world.minute >= who.pregnant_until and who.off_lot.is_empty() \
				and _world.town.at_home():
			_birth(who)
	if aging and minute_of_day == int(rules()["birthday_hour"]) * 60:
		for who: ResidentState in _world.household_members():
			_birthday(who)
	if _world.town.at_home():
		_haunt(minute_of_day)
	for who: ResidentState in _world.household_members():
		if who.age == "baby" and who.off_lot.is_empty():
			seat_baby(who)


func _birthday(who: ResidentState) -> void:
	who.age_days += 1
	if who.age_days < stage_length(who.age):
		return
	if who.age == ResidentState.AGES.back():
		if death and _can_leave(who):
			_farewell(who)
		return
	grow_up(who)


## Passa para a próxima fase da vida.
func grow_up(who: ResidentState) -> void:
	who.age = ResidentState.AGES[ResidentState.AGES.find(who.age) + 1]
	who.age_days = 0
	who.party_until = _world.minute + int(rules()["party_minutes"])
	var names: Dictionary = {"child": "já é uma criança", "teen": "virou adolescente", "young": "é jovem adulto",
			"adult": "é adulto", "elder": "chegou à melhor idade"}
	_world.diary.add("stage", "%s fez aniversário e %s." % [who.name, names[who.age]], [who])
	_world.notify("Feliz aniversário! %s %s." % [who.name, names[who.age]])
	if _world.parties.party.is_empty():
		_world.notify("Que tal uma festa? Use o botão Eventos ou o telefone.")
	match who.age:
		"child":
			_release_crib(who)
			var cell: Vector2i = WorldSim.cell_of(who.position)
			if who.off_lot.is_empty() and not _world.path_grid.is_walkable(cell):
				who.position = WorldSim.cell_center(_world.path_grid.nearest_walkable(cell))
				who.trail = PackedVector2Array([who.position])
			_random_trait(who)
		"young":
			if who.aspiration.is_empty() and not _world.library.aspirations.is_empty():
				var ids: Array = _world.library.aspirations.keys()
				who.aspiration = ids[_world.rng.randi_range(0, ids.size() - 1)]
		"elder":
			if not who.career.is_empty():
				who.retired = true
				_world.notify("%s se aposentou e vai receber ƒ %d por dia útil." % [who.name, _world.work.pension(who)])


func _random_trait(who: ResidentState) -> void:
	var ids: Array = _world.library.traits.keys()
	for attempt: int in 20:
		var id: String = ids[_world.rng.randi_range(0, ids.size() - 1)]
		if Household.can_add_trait(_world.library, who.traits, who.age, id):
			who.traits.append(id)
			return


# --- Bebês ---------------------------------------------------------------------

## Motivo para o casal não poder tentar ter um bebê na cama, ou "".
func try_refusal(who: ResidentState, bed: ObjectState) -> String:
	var partner: ResidentState = _world.residents.get(_world.relations.partner_of(who.uid))
	if partner == null or partner.visit != "":
		return "Precisa namorar ou casar"
	if not _world.challenge.babies_refusal().is_empty():
		return _world.challenge.babies_refusal()
	var ages: Array = rules()["parent_ages"]
	if not who.age in ages or not partner.age in ages or not _world.social.romance_allowed(who, partner):
		return "Só entre adultos"
	if _world.relations.romance(who.uid, partner.uid) < float(rules()["try_romance_at_least"]):
		return "Precisam de mais romance"
	if who.pregnant_until > 0 or partner.pregnant_until > 0:
		return "Já tem bebê a caminho"
	if is_full():
		return "Família cheia"
	if not _world.social.available(partner):
		return "%s não pode agora" % partner.name
	for slot: String in ["sleep", "sleep_2"]:
		if not _world.library.objects[bed.def_id].slots.has(slot):
			return "Precisa de cama de casal"
		if _world.runner.slot_owner(bed.uid, slot, who.uid) not in [0, partner.uid]:
			return "Cama ocupada"
	return ""


## Fim do momento a dois: talvez venha um bebê.
func conceive(a: ResidentState, b: ResidentState) -> void:
	if is_full() or a.pregnant_until > 0 or b.pregnant_until > 0:
		return
	if _world.rng.randf() >= float(rules()["try_chance"]):
		_world.notify("Não foi desta vez para %s e %s." % [a.name, b.name])
		return
	var carrier: ResidentState = b if a.gender != "f" and b.gender == "f" else a
	var other: ResidentState = a if carrier == b else b
	carrier.pregnant_until = _world.minute + int(rules()["pregnancy_days"]) * SimClock.MINUTES_PER_DAY
	carrier.other_parent = other.uid
	_world.notify("Boa notícia: %s e %s vão ter um bebê!" % [carrier.name, other.name])


func _birth(carrier: ResidentState) -> void:
	var other: ResidentState = _world.person(carrier.other_parent)
	carrier.pregnant_until = 0
	carrier.other_parent = 0
	var parents: Array[ResidentState] = [carrier]
	if other != null:
		parents.append(other)
	var look: Dictionary = mix(_world.library, _world.rng, carrier.appearance,
			other.appearance if other != null else carrier.appearance)
	var baby: ResidentState = _add_baby(parents, look)
	# Um traço dos pais pode passar adiante.
	var inherited: Array = []
	for parent: ResidentState in parents:
		inherited.append_array(parent.traits)
	if not inherited.is_empty() and _world.rng.randf() < 0.5:
		var id: String = inherited[_world.rng.randi_range(0, inherited.size() - 1)]
		if Household.can_add_trait(_world.library, baby.traits, "child", id):
			baby.traits.append(id)
	_world.notify("Nasceu %s! Parabéns, família!" % baby.name)
	_world.diary.add("birth", "Nasceu %s!" % baby.name, [baby] + parents)


## Motivo para não poder adotar agora, ou "".
func adoption_refusal() -> String:
	if not _world.challenge.babies_refusal().is_empty():
		return _world.challenge.babies_refusal()
	if is_full():
		return "Família cheia"
	if _world.funds < int(rules()["adoption_cost"]):
		return "Dinheiro insuficiente"
	return ""


func adopt(adopter: ResidentState) -> ResidentState:
	if not adoption_refusal().is_empty():
		_world.notify("Adoção não foi possível: %s." % adoption_refusal().to_lower())
		return null
	_world.funds -= int(rules()["adoption_cost"])
	var parents: Array[ResidentState] = [adopter]
	var partner: ResidentState = _world.residents.get(_world.relations.partner_of(adopter.uid))
	if partner != null and partner.visit == "":
		parents.append(partner)
	var gender: String = "f" if _world.rng.randf() < 0.5 else "m"
	var baby: ResidentState = _add_baby(parents, Household.random_appearance(_world.library, _world.rng, gender), gender)
	_world.notify("%s chegou para a família. Boas-vindas!" % baby.name)
	_world.diary.add("adoption", "%s chegou para a família por adoção." % baby.name, [baby] + parents)
	return baby


func _add_baby(parents: Array[ResidentState], look: Dictionary, gender: String = "") -> ResidentState:
	var chosen: String = gender if not gender.is_empty() else ("f" if _world.rng.randf() < 0.5 else "m")
	var taken: Array = _world.residents.values().map(func(r: ResidentState) -> String: return r.name)
	taken.append_array(_world.pets.pets.values().map(func(p: PetState) -> String: return p.name))
	var names: Array = (Household.config(_world.library)["names_" + chosen] as Array).filter(
			func(n: String) -> bool: return not n in taken)
	var others: Array[ResidentState] = _world.household_members()
	var baby: ResidentState = _world.add_resident(str(names[_world.rng.randi_range(0, names.size() - 1)]),
			WorldSim.cell_of(parents[0].position), CharacterAppearance.from_dict(look))
	baby.age = "baby"
	baby.gender = chosen
	var relations: Relationships = _world.relations
	for parent: ResidentState in parents:
		# Irmãos: os outros filhos de quem está adotando ou tendo o bebê.
		for link: Dictionary in relations.family.duplicate():
			if str(link["type"]) == Relationships.PARENT and int(link["a"]) == parent.uid \
					and int(link["b"]) != baby.uid and relations.kinship(baby.uid, int(link["b"])) != "sibling":
				relations.add_family(Relationships.SIBLING, int(link["b"]), baby.uid)
		relations.add_family(Relationships.PARENT, parent.uid, baby.uid)
	for other: ResidentState in others:
		relations.change(other.uid, baby.uid, float(rules()["family_friendship"]), 0.0, _world.minute)
	_provide_crib(baby)
	seat_baby(baby)
	return baby


## Depois de uma mudança: garante berço e põe o bebê nele.
func settle_baby(baby: ResidentState) -> void:
	_provide_crib(baby)
	seat_baby(baby)


## Usa um berço vago; sem nenhum, compra um se couber e houver dinheiro.
func _provide_crib(baby: ResidentState) -> void:
	var crib_id: String = str(rules()["crib"])
	for state: ObjectState in _world.lot.objects.values():
		if state.def_id == crib_id and not state.owners.has("baby"):
			state.owners["baby"] = baby.uid
			return
	var def: ObjectDef = _world.library.objects[crib_id]
	if _world.funds < def.price:
		return
	var from: Vector2i = WorldSim.cell_of(baby.position)
	var rooms: RoomMap = _world.rooms()
	var cells: Array[Vector2i] = []
	for y: int in _world.lot.grid.size.y:
		for x: int in _world.lot.grid.size.x:
			if rooms.room_at(Vector2i(x, y)) != null and _world.path_grid.is_walkable(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - from).length_squared() < Vector2(b - from).length_squared())
	for cell: Vector2i in cells:
		# Um berço na frente da porta prenderia alguém lá dentro.
		if _by_a_door(cell) or not _world.editor.check_place(crib_id, cell, 0).is_empty():
			continue
		var state: ObjectState = _world.lot.place_object(def, _world.new_uid(), cell, 0)
		state.bought_day = _world.day()
		state.owners["baby"] = baby.uid
		_world.funds -= def.price
		_world.lot_changed([])
		return


func _by_a_door(cell: Vector2i) -> bool:
	return PathGrid.DIRECTIONS.any(func(step: Vector2i) -> bool:
		var edge: Vector3i = LotEdges.between(cell, cell + step)
		var opening: BuildDef = _world.library.openings.get(_world.lot.openings.get(edge, ""))
		return opening != null and opening.kind == "door")


func crib_of(baby_uid: int) -> ObjectState:
	for state: ObjectState in _world.lot.objects.values():
		if int(state.owners.get("baby", 0)) == baby_uid and state.def_id == str(rules()["crib"]):
			return state
	return null


func _release_crib(who: ResidentState) -> void:
	var crib: ObjectState = crib_of(who.uid)
	if crib != null:
		crib.owners.erase("baby")


## O bebê fica no seu berço; sem berço, num cesto no chão.
func seat_baby(baby: ResidentState) -> void:
	var crib: ObjectState = crib_of(baby.uid)
	if crib == null:
		for state: ObjectState in _world.lot.objects.values():
			if state.def_id == str(rules()["crib"]) and not state.owners.has("baby"):
				state.owners["baby"] = baby.uid
				crib = state
				break
	if crib != null:
		var center: Vector3 = crib.world_center()
		baby.position = Vector2(center.x, center.z)
		baby.facing = WorldSim.exact(wrapf(crib.rotation_radians(), -PI, PI))
	else:
		var cell: Vector2i = WorldSim.cell_of(baby.position)
		if not _world.path_grid.is_walkable(cell):
			baby.position = WorldSim.cell_center(_world.path_grid.nearest_walkable(cell))
	baby.trail = PackedVector2Array([baby.position])


## Mistura a aparência de dois pais: pele no meio do caminho, o resto de um deles.
static func mix(library: ContentLibrary, rng: RandomNumberGenerator, a: CharacterAppearance,
		b: CharacterAppearance) -> Dictionary:
	var first: Dictionary = a.to_dict()
	var second: Dictionary = b.to_dict()
	var one_of := func(key: String) -> Variant: return first[key] if rng.randf() < 0.5 else second[key]
	var result: Dictionary = Household.random_appearance(library, rng)
	result["skin_color"] = a.skin_color.lerp(b.skin_color, rng.randf_range(0.3, 0.7)).to_html(false)
	for key: String in ["hair_color", "eye_color", "eyes", "nose", "mouth"]:
		result[key] = one_of.call(key)
	result["height"] = snappedf((a.height + b.height) * 0.5 + rng.randf_range(-0.03, 0.03), 0.01)
	result["width"] = snappedf((a.width + b.width) * 0.5, 0.01)
	result["accessory"] = "none"
	return result


# --- Despedida -----------------------------------------------------------------

## A casa nunca fica sem um adulto para cuidar dos outros.
func _can_leave(who: ResidentState) -> bool:
	return who.off_lot.is_empty() and _world.household_members().any(func(other: ResidentState) -> bool:
			return other.uid != who.uid and other.age in (rules()["baby"]["carer_ages"] as Array))


func _farewell(who: ResidentState) -> void:
	_world.legacy.mark(who.uid, "memory")
	_world.remove_resident(who)
	memorial.append({"name": who.name, "appearance": who.appearance.to_dict()})
	_world.notify("%s partiu em paz, com todo o carinho. A lembrança fica." % who.name)
	_world.diary.add("farewell", "%s partiu em paz, com todo o carinho." % who.name, [who])


func _haunt(minute_of_day: int) -> void:
	if not ghost.is_empty() and _world.minute >= int(ghost["until"]):
		ghost = {}
	var settings: Dictionary = rules()["ghost"]
	if memorial.is_empty() or minute_of_day != int(settings["hour"]) * 60 \
			or _world.rng.randf() >= float(settings["chance"]):
		return
	var index: int = _world.rng.randi_range(0, memorial.size() - 1)
	ghost = {"index": index, "until": _world.minute + int(settings["minutes"])}
	_world.notify("Um fantasminha simpático de %s veio visitar." % memorial[index]["name"])


func to_dict() -> Dictionary:
	return {"aging": aging, "duration": duration, "death": death, "memorial": memorial.duplicate(true),
			"ghost": ghost.duplicate()}


func load_dict(data: Dictionary) -> void:
	reset()
	aging = bool(data.get("aging", aging))
	duration = float(data.get("duration", duration))
	death = bool(data.get("death", death))
	for entry: Variant in data.get("memorial", []) as Array:
		if entry is Dictionary:
			memorial.append({"name": str((entry as Dictionary).get("name", "?")),
					"appearance": (entry as Dictionary).get("appearance", {})})
	var saved: Dictionary = data.get("ghost", {})
	if not saved.is_empty() and int(saved.get("index", -1)) < memorial.size():
		ghost = {"index": int(saved.get("index", 0)), "until": int(saved.get("until", 0))}
