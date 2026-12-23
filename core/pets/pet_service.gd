class_name PetService
extends RefCounted
## Bichinhos: adoção, necessidades, autonomia, vínculo e bagunça. Sem nós;
## números em config.pets. Ninguém morre nem é levado: só emburra.

var pets: Dictionary[int, PetState] = {}

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.pets")


func reset() -> void:
	pets.clear()


# --- Adoção --------------------------------------------------------------------

static func random_spec(library: ContentLibrary, rng: RandomNumberGenerator, species: String = "dog",
		taken: Array = []) -> Dictionary:
	var data: Dictionary = library.configs["config.pets"]
	var pick := func(list: Array) -> String: return str(list[rng.randi_range(0, list.size() - 1)])
	var names: Array = (data["names"] as Array).filter(func(n: String) -> bool: return not n in taken)
	var color: String = pick.call(data["colors"])
	var spots: Array = (data["spots"] as Array).filter(func(s: String) -> bool: return s != color)
	return {"species": species, "name": pick.call(names), "color": color, "spot": pick.call(spots),
			"ears": "pointy" if species == "cat" else pick.call(data["ears"]),
			"size": "small" if species == "cat" else pick.call((data["sizes"] as Dictionary).keys()),
			"personality": pick.call((data["personalities"] as Dictionary).keys())}


func adoption_refusal() -> String:
	if _world.challenge.active() and pets.size() >= int(_world.challenge.rule("max_pets", 99)):
		return "O desafio não deixa ter mais bichinhos"
	if pets.size() >= int(rules()["max_pets"]):
		return "Já tem bichinhos demais"
	if _world.funds < int(rules()["adoption_cost"]):
		return "Dinheiro insuficiente"
	return ""


## `announce` falso: veio junto com a família no começo do jogo.
func adopt(spec: Dictionary, announce: bool = true) -> PetState:
	var reason: String = adoption_refusal()
	if not reason.is_empty():
		_world.notify("Adoção não foi possível: %s." % reason.to_lower())
		return null
	var species: String = str(spec.get("species", "dog"))
	if not (rules()["species"] as Dictionary).has(species):
		return null
	_world.funds -= int(rules()["adoption_cost"])
	var pet := PetState.new()
	pet.uid = _world.new_uid()
	pet.name = str(spec.get("name", "")).strip_edges()
	if pet.name.is_empty():
		pet.name = "Bichinho"
	pet.species = species
	var personality: String = str(spec.get("personality", ""))
	pet.personality = personality if (rules()["personalities"] as Dictionary).has(personality) else "playful"
	for key: String in ["color", "spot", "ears", "size"]:
		if spec.has(key):
			pet.set(key, str(spec[key]))
	for need: String in rules()["needs"]:
		pet.needs[need] = float(rules()["start_need"])
	var cell: Vector2i = _world.visitors.entry()
	var members: Array[ResidentState] = _world.household_members()
	if not members.is_empty():
		cell = _free_near(WorldSim.cell_of(members[pets.size() % members.size()].position))
	_place(pet, cell)
	pets[pet.uid] = pet
	if announce:
		_world.diary.add("adoption", "%s entrou para a família." % pet.name, [pet.name])
		_world.notify("%s chegou em casa. Boas-vindas à família!" % pet.name)
		if not has_item("pet_bowl"):
			_world.notify("Falta um pote de ração para %s: compre um (F2, aba Animais)." % pet.name)
	return pet


func has_item(tag: String) -> bool:
	return _world.lot.objects.values().any(func(s: ObjectState) -> bool:
			return tag in _world.library.objects[s.def_id].tags)


## Casa nova com bichinhos: o pote (e a caixa de areia, para gato) vêm de brinde.
func furnish() -> void:
	if pets.is_empty():
		return
	var tags: Array[String] = ["pet_bowl"]
	if pets.values().any(func(pet: PetState) -> bool: return pet.species == "cat"):
		tags.append("pet_litter")
	for tag: String in tags:
		if has_item(tag):
			continue
		for def: ObjectDef in _world.library.objects.values():
			if tag in def.tags:
				_world.place_near_family(def)
				break


## Pedido por telefone: o morador liga e o bichinho chega ao desligar.
func request_adoption(resident_uid: int, phone_uid: int, spec: Dictionary) -> bool:
	var reason: String = adoption_refusal()
	if not reason.is_empty():
		_world.notify("Adoção não foi possível: %s." % reason.to_lower())
		return false
	if not _world.order(resident_uid, "int.phone.pet", phone_uid):
		return false
	_world.residents[resident_uid].queue.back().topic = JSON.stringify(spec)
	return true


func finish_adoption(topic: String) -> void:
	var spec: Variant = JSON.parse_string(topic)
	if spec is Dictionary:
		adopt(spec as Dictionary)


## Há um objeto com a marca ao alcance do bichinho?
func can_reach(pet: PetState, tag: String) -> bool:
	var from := WorldSim.cell_of(pet.position)
	for state: ObjectState in _world.lot.objects.values():
		var def: ObjectDef = _world.library.objects[state.def_id]
		if not tag in def.tags:
			continue
		var cells: Array[Vector2i] = []
		if def.blocks:
			cells = _world.path_grid.approach_cells(state)
		else:
			cells = [state.cell]
		for cell: Vector2i in cells:
			if not _world.path_grid.find_path(from, cell).is_empty():
				return true
	return false


## Leva o bichinho direto para a célula, largando o que fazia.
func send_to(pet: PetState, cell: Vector2i) -> void:
	_stop(pet)
	_place(pet, cell)


## Casa nova: os bichinhos vão junto.
func relocate() -> void:
	for pet: PetState in pets.values():
		_stop(pet)
		pet.busy_with = 0
		pet.away = false
		_place(pet, _free_near(_world.visitors.entry()))


func _place(pet: PetState, cell: Vector2i) -> void:
	pet.position = WorldSim.cell_center(cell)
	pet.trail = PackedVector2Array([pet.position])


func _free_near(cell: Vector2i) -> Vector2i:
	for step: Vector2i in PathGrid.DIRECTIONS:
		if _world.path_grid.is_walkable(cell + step) and not _world.path_grid.has_wall(cell, cell + step):
			return cell + step
	return _world.path_grid.nearest_walkable(cell)


# --- Passo ---------------------------------------------------------------------

func tick() -> void:
	if pets.is_empty():
		return
	for pet: PetState in pets.values():
		pet.trail = PackedVector2Array([pet.position])
		# Sem a família por perto, ficam bem cuidados pelo vizinho.
		if not _world.town.at_home():
			for need: String in pet.needs:
				pet.needs[need] = clampf(pet.needs[need], 40.0, 90.0)
			continue
		_decay(pet)
		_step(pet)
		_complain(pet)
	_daily_mess()


func _decay(pet: PetState) -> void:
	var personality: Dictionary = (rules()["personalities"] as Dictionary).get(pet.personality, {})
	var sleeping: bool = is_asleep(pet)
	for need: String in rules()["needs"]:
		if sleeping and need == "energy":
			continue
		var amount: float = float(rules()["needs"][need]["decay_per_hour"]) / 60.0
		if str(personality.get("need", "")) == need:
			amount *= float(personality.get("decay_factor", 1.0))
		change(pet, need, -amount)


func change(pet: PetState, need: String, delta: float) -> void:
	pet.needs[need] = WorldSim.exact(clampf(pet.needs.get(need, 100.0) + delta, 0.0, 100.0))


func is_asleep(pet: PetState) -> bool:
	return pet.resource >= 0 and pet.path_index >= pet.path.size() \
			and str((rules()["resources"][pet.resource] as Dictionary)["anim"]) == "sleep"


## "walk", "sleep", "eat", "sit", "play" ou "idle" (para a tela).
func animation_of(pet: PetState) -> String:
	if pet.trail.size() > 1:
		return "walk"
	if pet.busy_with != 0:
		return "play" if _holding_action(pet) == "int.pet.play" else "sit"
	if pet.resource >= 0:
		return str((rules()["resources"][pet.resource] as Dictionary)["anim"])
	return "idle"


func _holding_action(pet: PetState) -> String:
	var who: ResidentState = _world.residents.get(pet.busy_with)
	var action: SimAction = who.current() if who != null else null
	return action.interaction_id if action != null and action.target_uid == pet.uid else ""


func _step(pet: PetState) -> void:
	if pet.busy_with != 0:
		if _holding_action(pet).is_empty():
			pet.busy_with = 0
			pet.away = false
		else:
			_accompany(pet)
			return
	var cell := WorldSim.cell_of(pet.position)
	if not _world.path_grid.is_walkable(cell):
		_place(pet, _world.path_grid.nearest_walkable(cell))
		_stop(pet)
	if pet.path_index < pet.path.size():
		_walk(pet)
	elif pet.resource >= 0:
		_use(pet)
	else:
		_decide(pet)


## Com o morador: no passeio vai junto; no resto espera sentado.
func _accompany(pet: PetState) -> void:
	var data: Dictionary = (rules()["interactions"] as Dictionary).get(_holding_action(pet), {})
	var who: ResidentState = _world.residents[pet.busy_with]
	var action: SimAction = who.current()
	if not bool(data.get("outside", false)):
		var toward: Vector2 = who.position - pet.position
		if toward.length() > 0.1:
			pet.facing = WorldSim.exact(atan2(toward.x, toward.y))
		return
	if action.phase == SimAction.Phase.PERFORMING:
		pet.away = true
		_place(pet, WorldSim.cell_of(who.position))
	elif pet.position.distance_to(who.position) > 1.2:
		_go(pet, WorldSim.cell_of(who.position))
		_walk(pet)


func _walk(pet: PetState) -> void:
	var budget: float = float(rules()["walk_meters_per_minute"])
	while budget > 0.0 and pet.path_index < pet.path.size():
		var next: Vector2 = pet.path[pet.path_index]
		if not _world.path_grid.is_walkable(WorldSim.cell_of(next)):
			_stop(pet)
			return
		var distance: float = pet.position.distance_to(next)
		if distance > 0.001:
			pet.facing = WorldSim.exact(atan2(next.x - pet.position.x, next.y - pet.position.y))
		var stairs: bool = _world.lot.grid.level_of_point(pet.position) != _world.lot.grid.level_of_point(next)
		if stairs or distance <= budget:
			pet.position = next
			budget = 0.0 if stairs else budget - distance
			pet.path_index += 1
		else:
			pet.position = pet.position.move_toward(next, budget)
			budget = 0.0
		pet.trail.append(pet.position)


func _go(pet: PetState, cell: Vector2i) -> bool:
	var path: Array[Vector2i] = _world.path_grid.find_path(WorldSim.cell_of(pet.position), cell)
	if path.is_empty():
		return false
	pet.path = PackedVector2Array()
	for i: int in path.size():
		if i > 0 or pet.position.distance_to(WorldSim.cell_center(path[0])) > 0.01:
			pet.path.append(WorldSim.cell_center(path[i]))
	pet.path_index = 0
	return true


func _stop(pet: PetState) -> void:
	pet.resource = -1
	pet.target_uid = 0
	pet.path = PackedVector2Array()
	pet.path_index = 0
	pet.elapsed = 0


## A necessidade mais baixa que tenha como resolver.
func _decide(pet: PetState) -> void:
	var limits: Dictionary = rules()["seek_below"]
	var wanted: Array = limits.keys().filter(func(need: String) -> bool: return pet.needs[need] < float(limits[need]))
	wanted.sort_custom(func(a: String, b: String) -> bool:
		return pet.needs[a] < pet.needs[b] if pet.needs[a] != pet.needs[b] else a < b)
	var resources: Array = rules()["resources"]
	for need: String in wanted:
		for index: int in resources.size():
			var data: Dictionary = resources[index]
			if data["need"] == need and str(data.get("species", pet.species)) == pet.species and _seek(pet, index):
				return
	_follow_or_wander(pet)


func _seek(pet: PetState, index: int) -> bool:
	var data: Dictionary = rules()["resources"][index]
	var tag: String = str(data["tag"])
	if int(data.get("cost", 0)) > _world.funds:
		return false
	if tag == "floor":
		pet.resource = index
		return true
	if tag == "yard":
		var yard: Vector2i = _yard_cell(pet)
		if yard.x < 0 or not _go(pet, yard):
			return false
		pet.resource = index
		return true
	var best: ObjectState = null
	var best_distance: float = INF
	var goal := Vector2i.ZERO
	for state: ObjectState in _world.lot.objects.values():
		var def: ObjectDef = _world.library.objects[state.def_id]
		var matches: bool = tag in def.tags or (tag == "sofa" and state.def_id.begins_with("obj.sofa"))
		if not matches:
			continue
		var center: Vector3 = state.world_center()
		var distance: float = _world.distance(pet.position, Vector2(center.x, center.z))
		if distance >= best_distance:
			continue
		var cells: Array[Vector2i] = []
		if def.blocks:
			cells = _world.path_grid.approach_cells(state)
		else:
			cells = [state.cell]
		for cell: Vector2i in cells:
			if not _world.path_grid.find_path(WorldSim.cell_of(pet.position), cell).is_empty():
				best = state
				best_distance = distance
				goal = cell
				break
	if best == null or not _go(pet, goal):
		return false
	pet.resource = index
	pet.target_uid = best.uid
	return true


## Célula ao ar livre mais próxima que dá para alcançar; (-1, -1) se não houver.
func _yard_cell(pet: PetState) -> Vector2i:
	var rooms: RoomMap = _world.rooms()
	var from: Vector2i = WorldSim.cell_of(pet.position)
	for radius: int in 30:
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var cell: Vector2i = from + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == radius and _world.lot.grid.in_bounds(cell) \
						and _world.lot.grid.level_of(cell) == 0 and rooms.room_at(cell) == null \
						and _world.path_grid.is_walkable(cell) and not _world.path_grid.find_path(from, cell).is_empty():
					return cell
	return Vector2i(-1, -1)


func _use(pet: PetState) -> void:
	var data: Dictionary = rules()["resources"][pet.resource]
	if pet.target_uid != 0 and not _world.lot.objects.has(pet.target_uid):
		_stop(pet)
		return
	if pet.elapsed == 0 and int(data.get("cost", 0)) > 0:
		if _world.funds < int(data["cost"]):
			_stop(pet)
			return
		_world.funds -= int(data["cost"])
	# Na caminha, na caixa ou no sofá: em cima dele.
	if pet.elapsed == 0 and pet.target_uid != 0 and str(data["anim"]) in ["sleep", "sit"]:
		var center: Vector3 = _world.lot.objects[pet.target_uid].world_center()
		pet.position = Vector2(center.x, center.z)
		pet.trail = PackedVector2Array([pet.position])
	pet.elapsed += 1
	var need: String = str(data["need"])
	change(pet, need, float(data["per_minute"]))
	var done: bool = pet.elapsed >= int(data["minutes"]) if data.has("minutes") \
			else pet.needs[need] >= float(data.get("until", 100.0))
	# Fome ou aperto acordam.
	if not done and str(data["anim"]) == "sleep" and (pet.needs["hunger"] < 15.0 or pet.needs["bladder"] < 15.0):
		done = true
	if done:
		_stop(pet)


func _follow_or_wander(pet: PetState) -> void:
	var friend: ResidentState = null
	for who: ResidentState in _world.household_members():
		if who.off_lot.is_empty() and who.age != "baby" and pet.bond(who.uid) >= float(rules()["follow_bond"]) \
				and (friend == null or pet.bond(who.uid) > pet.bond(friend.uid)):
			friend = who
	if friend != null:
		if _world.distance(pet.position, friend.position) > 2.0:
			_go(pet, _free_near(WorldSim.cell_of(friend.position)))
		return
	if _world.rng.randf() < float(rules()["wander_chance"]):
		var cell: Vector2i = WorldSim.cell_of(pet.position) \
				+ Vector2i(_world.rng.randi_range(-3, 3), _world.rng.randi_range(-3, 3))
		if _world.lot.grid.in_bounds(cell) and _world.path_grid.is_walkable(cell) \
				and _world.path_grid.find_path(WorldSim.cell_of(pet.position), cell).size() <= 8:
			_go(pet, cell)


## Necessidade zerada: emburra e faz barulho.
func _complain(pet: PetState) -> void:
	for need: String in pet.needs:
		if pet.needs[need] > 0.0:
			if pet.needs[need] > 20.0:
				pet.complained.erase(need)
			continue
		if need == "bladder":
			make_mess(pet)
			pet.needs[need] = 100.0
			continue
		if not need in pet.complained:
			pet.complained.append(need)
			pet.complain_until = _world.minute + 30
			_world.notify("%s emburrou: %s (%s)." % [pet.name, str(rules()["species"][pet.species]["sound"]),
					str(rules()["needs"][need]["name"]).to_lower()])
		elif _world.minute % 60 == 0:
			pet.complain_until = _world.minute + 10


func _daily_mess() -> void:
	if not _world.town.at_home() or _world.minute % SimClock.MINUTES_PER_DAY != int(rules()["mess_minute"]):
		return
	for pet: PetState in pets.values():
		var personality: Dictionary = (rules()["personalities"] as Dictionary).get(pet.personality, {})
		if personality.has("mess_chance") and _world.rng.randf() < float(personality["mess_chance"]):
			make_mess(pet)


## Sujeira no chão, perto do bichinho.
func make_mess(pet: PetState) -> void:
	var def: ObjectDef = _world.library.objects[str(rules()["mess_object"])]
	var cell: Vector2i = WorldSim.cell_of(pet.position)
	if _world.lot.grid.occupant(cell) != 0:
		cell = _world.path_grid.nearest_walkable(cell)
	if _world.lot.objects.values().any(func(s: ObjectState) -> bool: return s.def_id == def.id and s.cell == cell):
		return
	if _world.lot.place_object(def, _world.new_uid(), cell, 0) != null:
		_world.notify("%s aprontou uma bagunça." % pet.name)


func clean(object_uid: int) -> void:
	var state: ObjectState = _world.lot.objects.get(object_uid)
	if state != null and state.def_id == str(rules()["mess_object"]):
		_world.lot.remove_object(object_uid)
		_world.lot_changed([object_uid])


# --- Interações com moradores --------------------------------------------------

func refusal(resident: ResidentState, def: InteractionDef, pet_uid: int) -> String:
	var pet: PetState = pets.get(pet_uid)
	if pet == null or not _world.town.at_home():
		return "Não está aqui"
	if pet.away or (pet.busy_with != 0 and pet.busy_with != resident.uid):
		return "Ocupado"
	var data: Dictionary = (rules()["interactions"] as Dictionary).get(def.id, {})
	if data.has("species") and not pet.species in (data["species"] as Array):
		return "Gato não passeia"
	if bool(data.get("trick", false)) and pet.tricks >= (rules()["tricks"] as Array).size():
		return "Já sabe todos os truques"
	if meeting_cell(resident, pet, def).x < 0:
		return "Sem caminho"
	return ""


## Menu ao clicar no bichinho.
func options(resident: ResidentState, pet: PetState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in rules()["interactions"]:
		var def: InteractionDef = _world.library.interactions[id]
		var data: Dictionary = rules()["interactions"][id]
		if data.has("species") and not pet.species in (data["species"] as Array):
			continue
		var why: String = _world.refusal(resident, def, pet.uid)
		var label: String = def.display_name
		result.append({"id": id, "label": label, "enabled": why.is_empty(), "reason": why})
	return result


func meeting_cell(resident: ResidentState, pet: PetState, def: InteractionDef) -> Vector2i:
	var grid: PathGrid = _world.path_grid
	var from: Vector2i = WorldSim.cell_of(resident.position)
	var data: Dictionary = (rules()["interactions"] as Dictionary).get(def.id, {})
	if bool(data.get("outside", false)):
		var entry: Vector2i = _world.visitors.entry()
		return entry if not grid.find_path(from, entry).is_empty() else Vector2i(-1, -1)
	var spot: Vector2i = WorldSim.cell_of(pet.position)
	var best := Vector2i(-1, -1)
	var best_length: int = 1000000
	for step: Vector2i in PathGrid.DIRECTIONS:
		var cell: Vector2i = spot + step
		if grid.is_walkable(cell) and not grid.has_wall(spot, cell):
			var path: Array[Vector2i] = grid.find_path(from, cell)
			if not path.is_empty() and path.size() < best_length:
				best = cell
				best_length = path.size()
	if best.x < 0 and grid.is_walkable(spot) and not grid.find_path(from, spot).is_empty():
		best = spot
	return best


## O bichinho para o que fazia e espera o morador.
func hold(pet: PetState, resident_uid: int) -> void:
	_stop(pet)
	pet.busy_with = resident_uid


## Um minuto de interação; falso se o bichinho sumiu.
func perform(resident: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	var pet: PetState = pets.get(action.target_uid)
	if pet == null:
		return false
	pet.busy_with = resident.uid
	var gains: Dictionary = (rules()["interactions"][def.id] as Dictionary)["pet"]
	for need: String in gains:
		change(pet, need, float(gains[need]) / maxi(action.duration, 1))
	return true


func completed(resident: ResidentState, action: SimAction, def: InteractionDef) -> void:
	var pet: PetState = pets.get(action.target_uid)
	if pet == null:
		return
	var data: Dictionary = rules()["interactions"][def.id]
	pet.bonds[resident.uid] = minf(pet.bond(resident.uid) + float(data.get("bond", 0.0)), 100.0)
	var xp: Dictionary = data.get("xp", {})
	for skill: String in xp:
		_world.skills.add_xp(resident, skill, float(xp[skill]))
	if bool(data.get("trick", false)) and pet.tricks < (rules()["tricks"] as Array).size():
		_world.notify("%s aprendeu a %s!" % [pet.name, rules()["tricks"][pet.tricks]])
		pet.tricks += 1
	pet.busy_with = 0
	pet.away = false


# --- Save ------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var list: Array = []
	for pet: PetState in pets.values():
		list.append(pet.to_dict())
	return {"list": list}


func load_dict(data: Dictionary) -> void:
	pets.clear()
	for entry: Variant in data.get("list", []) as Array:
		if not entry is Dictionary:
			continue
		var pet := PetState.from_dict(entry as Dictionary)
		if not (rules()["species"] as Dictionary).has(pet.species):
			continue
		for need: String in rules()["needs"]:
			if not pet.needs.has(need):
				pet.needs[need] = float(rules()["start_need"])
		if pet.resource >= (rules()["resources"] as Array).size():
			pet.resource = -1
		pets[pet.uid] = pet
