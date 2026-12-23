class_name FoodService
extends RefCounted
## Cozinha: receitas, travessas prontas, sobras na geladeira, comida estragada
## e louça suja. Regras em config.food; pratos em data/recipes.

const COOK := "int.stove.cook"
const PREP := "int.food.prep"
const EAT := "int.food.eat"
const WASH := "int.food.wash"
const TRASH := "int.food.trash"
const SINK_WASH := "int.dishes.wash"

## uid -> {"uid", "kind": "platter"|"dishes", "recipe", "servings", "quality", "made",
## "surface" (uid do móvel; 0 = chão), "cell": [x, y], "fridge", "lot"}
var items: Dictionary[int, Dictionary] = {}
## Muda quando algo visível muda.
var revision: int = 0

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func reset() -> void:
	items.clear()
	revision += 1


func rules() -> Dictionary:
	return _world.config("config.food")


# --- Receitas ----------------------------------------------------------------

func cooking_level(who: ResidentState) -> int:
	return _world.skills.level_of(who, "skill.cooking")


func unlocked(who: ResidentState, recipe: RecipeDef) -> bool:
	return recipe.level <= cooking_level(who) + 1


func fail_chance(who: ResidentState, recipe: RecipeDef) -> float:
	return clampf(float(rules()["fail_per_level"]) * (recipe.level - cooking_level(who)), 0.0, 1.0)


## `servings`: 1 = uma porção; qualquer outro valor = a receita inteira.
func price(recipe: RecipeDef, servings: int) -> int:
	# Sábado de feira: ingredientes mais baratos.
	if servings == 1 and recipe.servings > 1:
		return ceili(float(recipe.cost) / recipe.servings * float(rules()["single_portion_factor"]) * _world.village.price_factor())
	return ceili(recipe.cost * _world.village.price_factor())


func refusal(who: ResidentState, recipe: RecipeDef, servings: int) -> String:
	if who.age in ["baby", "child"]:
		return "Não é para essa idade"
	if not unlocked(who, recipe):
		return "Culinária nível %d" % (recipe.level - 1)
	if _world.funds < price(recipe, servings):
		return "Dinheiro insuficiente"
	return ""


func in_meal_hours(recipe: RecipeDef) -> bool:
	var range_: Array = (rules()["meal_hours"] as Dictionary).get(recipe.meal, [])
	return range_.is_empty() or InteractionDef.in_hours(_world.hour(), int(range_[0]), int(range_[1]))


## O que o morador faria sozinho: o maior nível que o dinheiro paga, na hora certa.
func pick_recipe(who: ResidentState) -> RecipeDef:
	if who.age in ["baby", "child"]:
		return null
	var hungry: int = maxi(_hungry(float(rules()["auto_call_below_hunger"])).size(), 1)
	var sweet: bool = who.needs["need.fun"] < float(rules()["sweet_below_fun"])
	var best: Array[RecipeDef] = []
	var best_score: int = -1
	for recipe: RecipeDef in _world.library.recipes.values():
		if not refusal(who, recipe, 0).is_empty() or not in_meal_hours(recipe) \
				or recipe.prep > int(rules()["autonomous_max_prep"]):
			continue
		if recipe.meal in ["doce", "bebida"] and not sweet:
			continue
		# Prefere o que não queima, mata a fome de verdade e dá para todos.
		var value: int = recipe.level
		value += 100 if fail_chance(who, recipe) <= 0.0 else 0
		value += 40 if recipe.hunger >= 30.0 else 0
		value += 20 if recipe.servings >= mini(hungry, 4) else 0
		if value > best_score:
			best_score = value
			best = [recipe]
		elif value == best_score:
			best.append(recipe)
	if best.is_empty():
		return null
	return best[(_world.day() + who.uid) % best.size()]


## Põe na fila o preparo (na bancada ou pia, se houver) e o fogão.
## `recipe_id` vazio = escolhe sozinho; `servings` 0 = conforme a casa.
func queue_cook(who: ResidentState, recipe_id: String, servings: int, stove_uid: int,
		source: SimAction.Source) -> bool:
	var recipe: RecipeDef = _world.library.recipes.get(recipe_id)
	if recipe == null:
		recipe = pick_recipe(who)
	if recipe == null or not _world.lot.objects.has(stove_uid):
		return false
	var portions: int = servings if servings > 0 else (recipe.servings if _world.household_members().size() > 1 else 1)
	if not refusal(who, recipe, portions).is_empty():
		return false
	var prep_uid: int = _prep_surface(who)
	if prep_uid != 0:
		var prep: SimAction = _world.runner.push(who, PREP, prep_uid, Vector2i.ZERO, source)
		prep.topic = recipe.id
	var action: SimAction = _world.runner.push(who, COOK, stove_uid, Vector2i.ZERO, source)
	action.topic = recipe.id
	action.amount = portions
	action.outcome = 1 if prep_uid != 0 else 0
	return true


## Pedido do jogador na lista de receitas.
func cook(uid: int, recipe_id: String, family: bool, stove_uid: int) -> bool:
	var who: ResidentState = _world.residents.get(uid)
	var recipe: RecipeDef = _world.library.recipes.get(recipe_id)
	if who == null or recipe == null or _world.is_out(who):
		return false
	var portions: int = recipe.servings if family else 1
	var reason: String = refusal(who, recipe, portions)
	if not reason.is_empty():
		_world.notify("%s: %s" % [recipe.display_name, reason.to_lower()])
		return false
	_world.runner.drop_autonomous(who)
	return queue_cook(who, recipe_id, portions, stove_uid, SimAction.Source.PLAYER)


func _prep_surface(who: ResidentState) -> int:
	var def: InteractionDef = _world.library.interactions[PREP]
	for state: ObjectState in _world.lot.objects.values():
		var object_def: ObjectDef = _world.library.objects[state.def_id]
		if (rules()["counters"] as Dictionary).has(state.def_id) and not COOK in object_def.interactions \
				and object_def.slots.has("use") and _world.refusal(who, def, state.uid).is_empty():
			return state.uid
	return 0


## Ao chegar no fogão ou na bancada: cobra e acerta a duração.
func started(who: ResidentState, action: SimAction, def: InteractionDef) -> bool:
	if not def.id in [PREP, COOK]:
		return true
	var recipe: RecipeDef = _world.library.recipes.get(action.topic)
	if recipe == null:
		recipe = pick_recipe(who)
		if recipe == null:
			return false
		action.topic = recipe.id
		action.amount = recipe.servings if _world.household_members().size() > 1 else 1
	var share: int = roundi(recipe.prep * float(rules()["prep_share"]))
	if def.id == PREP:
		action.duration = maxi(share, 1)
		return true
	var cost: int = price(recipe, action.amount)
	if _world.funds < cost:
		return false
	_world.funds -= cost
	action.duration = maxi(recipe.prep - (share if action.outcome == 1 else 0), 1)
	return true


func _quality(who: ResidentState, recipe: RecipeDef, stove: ObjectState) -> int:
	var stove_quality: float = 1.0 if stove == null else _world.library.objects[stove.def_id].quality
	var value: float = float(rules()["quality_base"]) \
			+ (cooking_level(who) + 1 - recipe.level) * float(rules()["quality_per_level"]) \
			+ (stove_quality - 1.0) * float(rules()["quality_per_stove"]) \
			+ _world.rng.randf_range(-1.0, 1.0) * float(rules()["quality_noise"])
	return clampi(roundi(value), 1, 5)


# --- Travessas e louça -------------------------------------------------------

func _here(item: Dictionary) -> bool:
	return str(item.get("lot", "")) == _world.lot.def_id


func spoiled(item: Dictionary) -> bool:
	if item["kind"] != "platter":
		return false
	var limit: int = int(rules()["fridge_minutes" if item["fridge"] else "spoil_minutes"])
	return _world.minute - int(item["made"]) >= limit


func has_edible() -> bool:
	return items.values().any(func(item: Dictionary) -> bool:
		return item["kind"] == "platter" and _here(item) and int(item["servings"]) > 0 and not spoiled(item))


## Comida pronta, ou fogão com dinheiro para a receita mais barata.
func can_feed(who: ResidentState) -> bool:
	if has_edible():
		return true
	if who.age in ["baby", "child"]:
		return false
	var def: InteractionDef = _world.library.interactions[COOK]
	for state: ObjectState in _world.lot.objects.values():
		if COOK in _world.library.objects[state.def_id].interactions \
				and _world.runner.destination(who, state, def).x >= 0:
			return _world.library.recipes.values().any(func(recipe: RecipeDef) -> bool:
				return refusal(who, recipe, 1).is_empty())
	return false


func add_platter(recipe: RecipeDef, servings: int, quality: int, near_uid: int) -> int:
	var surface: int = _serving_surface(near_uid)
	var uid: int = _world.new_uid()
	var at: ObjectState = _world.lot.objects.get(surface)
	var cell: Vector2i = at.cell if at != null else Vector2i.ZERO
	items[uid] = {"uid": uid, "kind": "platter", "recipe": recipe.id, "servings": servings,
			"quality": quality, "made": _world.minute, "surface": surface, "cell": [cell.x, cell.y],
			"fridge": false, "lot": _world.lot.def_id}
	revision += 1
	return uid


## Mesa mais perto do fogão; sem mesa, uma bancada; por último o próprio fogão.
func _serving_surface(near_uid: int) -> int:
	var near: ObjectState = _world.lot.objects.get(near_uid)
	if near == null:
		return 0
	for key: String in ["tables", "counters"]:
		var best: int = 0
		var best_distance: float = INF
		for state: ObjectState in _world.lot.objects.values():
			var object_def: ObjectDef = _world.library.objects[state.def_id]
			if not (rules()[key] as Dictionary).has(state.def_id) or COOK in object_def.interactions:
				continue
			var distance: float = state.world_center().distance_to(near.world_center())
			if distance < best_distance:
				best = state.uid
				best_distance = distance
		if best != 0:
			return best
	return near_uid


func _add_dish(surface: int, cell: Vector2i) -> void:
	for item: Dictionary in items.values():
		if item["kind"] == "dishes" and _here(item) and int(item["surface"]) == surface:
			item["servings"] = int(item["servings"]) + 1
			revision += 1
			return
	var uid: int = _world.new_uid()
	items[uid] = {"uid": uid, "kind": "dishes", "recipe": "", "servings": 1, "quality": 0,
			"made": _world.minute, "surface": surface, "cell": [cell.x, cell.y], "fridge": false,
			"lot": _world.lot.def_id}
	revision += 1


func fridge() -> ObjectState:
	for state: ObjectState in _world.lot.objects.values():
		if "food_source" in _world.library.objects[state.def_id].tags:
			return state
	return null


func _busy(uid: int) -> bool:
	for resident: ResidentState in _world.residents.values():
		var action: SimAction = resident.current()
		if action != null and action.target_uid == uid and action.phase != SimAction.Phase.QUEUED:
			return true
	return false


func tick() -> void:
	var cold: ObjectState = fridge()
	for uid: int in items.keys():
		var item: Dictionary = items[uid]
		if not _here(item):
			continue
		# Móvel vendido: o que estava em cima vai para o chão.
		if int(item["surface"]) != 0 and not _world.lot.objects.has(int(item["surface"])):
			item["surface"] = 0
			item["fridge"] = false
			revision += 1
		if item["kind"] != "platter":
			continue
		if int(item["servings"]) <= 0 and not _busy(uid):
			items.erase(uid)
			revision += 1
		elif not item["fridge"] and cold != null and not spoiled(item) and not _busy(uid) \
				and _world.minute - int(item["made"]) >= int(rules()["auto_store_minutes"]):
			store(uid)
		elif _world.minute - int(item["made"]) == int(rules()["spoil_minutes"]) and not item["fridge"]:
			revision += 1


func store(uid: int) -> bool:
	var cold: ObjectState = fridge()
	if cold == null or not items.has(uid) or items[uid]["kind"] != "platter":
		return false
	items[uid]["fridge"] = true
	items[uid]["surface"] = cold.uid
	revision += 1
	return true


## Quanto a comida estragada e a louça enfeiam o cômodo (null = fora de casa).
func ambience_penalty(room: RoomMap.Room) -> int:
	var bad: int = 0
	var dishes: int = 0
	for item: Dictionary in items.values():
		if not _here(item) or item["fridge"]:
			continue
		var at: ObjectState = _world.lot.objects.get(int(item["surface"]))
		if at == null or _world.rooms().room_at(at.cell) != room:
			continue
		if item["kind"] == "dishes":
			dishes += int(item["servings"]) * int(rules()["dirty_ambience"])
		elif spoiled(item):
			bad = int(rules()["spoiled_ambience"])
	return bad + mini(dishes, int(rules()["dirty_ambience_max"]))


# --- Comer, lavar e jogar fora -----------------------------------------------

func favorite(who: ResidentState) -> String:
	var ids: Array = _world.library.recipes.keys()
	return "" if ids.is_empty() else str(ids[posmod(who.name.hash(), ids.size())])


func _hungry(below: float) -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for who: ResidentState in _world.household_members():
		if who.age != "baby" and who.off_lot.is_empty() and who.needs["need.hunger"] < below:
			result.append(who)
	return result


## Chama quem está com fome para comer da travessa. Devolve quantos vieram.
func call_to_table(item_uid: int, below: float, except_uid: int = 0) -> int:
	var item: Dictionary = items.get(item_uid, {})
	if item.is_empty() or item["kind"] != "platter" or spoiled(item):
		return 0
	var left: int = int(item["servings"])
	if except_uid != 0:
		left -= 1
	var called: int = 0
	for who: ResidentState in _hungry(below):
		if left <= 0:
			break
		if who.uid == except_uid or _world.is_out(who):
			continue
		var action: SimAction = who.current()
		if action != null and (action.source != SimAction.Source.AUTO
				or _world.library.interactions[action.interaction_id].asleep):
			continue
		_world.runner.drop_autonomous(who)
		_world.runner.push(who, EAT, item_uid, Vector2i.ZERO, SimAction.Source.AUTO)
		left -= 1
		called += 1
	return called


## Opções no menu de um móvel: o que há em cima dele (ou dentro da geladeira).
func options(who: ResidentState, object_uid: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in items.values():
		if not _here(item) or int(item["surface"]) != object_uid:
			continue
		var uid: int = item["uid"]
		if item["kind"] == "dishes":
			result.append(_option("wash", uid, "Lavar louça (%d)" % item["servings"]))
			continue
		var recipe: RecipeDef = _world.library.recipes.get(str(item["recipe"]))
		if recipe == null or int(item["servings"]) <= 0:
			continue
		var title: String = "%s (%d, %s)" % [recipe.display_name, item["servings"], "★".repeat(int(item["quality"]))]
		if spoiled(item):
			result.append(_option("eat", uid, "Comer mesmo assim: " + title))
			result.append(_option("trash", uid, "Jogar fora: " + recipe.display_name))
			continue
		result.append(_option("eat", uid, "Comer: " + title))
		if who.age != "baby" and _world.household_members().size() > 1:
			result.append(_option("call", uid, "Chamar para comer"))
		if not item["fridge"] and fridge() != null:
			result.append(_option("store", uid, "Guardar sobras"))
	return result


func _option(verb: String, uid: int, label: String) -> Dictionary:
	return {"id": "food:%s:%d" % [verb, uid], "label": label, "enabled": true, "reason": ""}


func order(who: ResidentState, verb: String, uid: int) -> bool:
	if not items.has(uid) or _world.is_out(who) or who.age == "baby":
		return false
	match verb:
		"store":
			return store(uid)
		"call":
			var called: int = call_to_table(uid, float(rules()["call_below_hunger"]))
			if called == 0:
				_world.notify("Ninguém está com fome agora.")
			return called > 0
	var id: String = {"eat": EAT, "wash": WASH, "trash": TRASH}.get(verb, "")
	if id.is_empty():
		return false
	if who.queue.size() >= int(_world.config("config.sim").get("queue_limit", 8)):
		_world.notify("Fila cheia")
		return false
	_world.runner.drop_autonomous(who)
	_world.runner.push(who, id, uid, Vector2i.ZERO, SimAction.Source.PLAYER)
	return true


## Escolhas sozinho: comer o que está pronto, lavar e jogar fora.
func add_choices(who: ResidentState, result: Array[Dictionary], only_below: float) -> void:
	if who.visit != "":
		return
	var hunger: float = who.needs["need.hunger"]
	for item: Dictionary in items.values():
		if not _here(item):
			continue
		var value: float = 0.0
		var id: String = EAT
		if item["kind"] == "dishes":
			id = WASH
			if only_below == INF and who.age != "child":
				value = float(rules()["dirty_chore"]) * int(item["servings"])
		elif spoiled(item):
			id = TRASH
			if only_below == INF and who.age != "child":
				value = float(rules()["spoiled_chore"])
		elif int(item["servings"]) > 0 and hunger < float(rules()["eat_below_hunger"]) and hunger < only_below:
			value = float(rules()["eat_advertisement"]) * pow(1.0 - hunger / 100.0, 2.0)
		if value < float(_world.config("config.autonomy").get("min_score", 2.0)):
			continue
		if id != EAT and _busy(int(item["uid"])):
			continue
		result.append({"id": id, "target": int(item["uid"]), "score": value, "order": result.size()})


## Onde a ação acontece; define o assento e a pose. (-1, -1) se não der.
func place(who: ResidentState, action: SimAction, def: InteractionDef) -> Vector2i:
	var item: Dictionary = items.get(action.target_uid, {})
	if item.is_empty() or not _here(item) or (def.id == EAT and int(item["servings"]) <= 0):
		return Vector2i(-1, -1)
	var from: Vector2i = WorldSim.cell_of(who.position)
	var surface: ObjectState = _world.lot.objects.get(int(item["surface"]))
	if def.id == EAT:
		var seat: Dictionary = _seat_for(who, surface, bool(item["fridge"]))
		if not seat.is_empty():
			var chair: ObjectState = seat["state"]
			var goal: Vector2i = seat["cell"]
			action.slot_uid = chair.uid
			action.slot_name = seat["slot"]
			var data: Dictionary = _world.library.objects[chair.def_id].slots[seat["slot"]]
			var at: Vector3 = chair.to_world(data["pos"])
			action.anim = &"sit"
			action.pose_position = Vector2(at.x, at.z)
			action.pose_height = WorldSim.exact((data["pos"] as Vector3).y)
			action.pose_facing = WorldSim.exact(wrapf(chair.rotation_radians() + deg_to_rad(float(data["facing"])), -PI, PI))
			return goal
	var target: Vector2i = from
	var center: Vector2 = who.position
	if surface != null:
		var best: float = INF
		target = Vector2i(-1, -1)
		for cell: Vector2i in _world.path_grid.approach_cells(surface):
			var path: Array[Vector2i] = _world.path_grid.find_path(from, cell)
			if not path.is_empty() and path.size() < best:
				best = path.size()
				target = cell
		if target.x < 0:
			return target
		center = Vector2(surface.world_center().x, surface.world_center().z)
	action.anim = def.anim
	action.pose_position = WorldSim.cell_center(target)
	action.pose_height = 0.0
	var toward: Vector2 = center - action.pose_position
	action.pose_facing = WorldSim.exact(atan2(toward.x, toward.y))
	return target


## Cadeira livre encostada na mesa da travessa (da geladeira: em qualquer mesa).
func _seat_for(who: ResidentState, surface: ObjectState, from_fridge: bool) -> Dictionary:
	var tables: Array[ObjectState] = []
	for state: ObjectState in _world.lot.objects.values():
		if (rules()["tables"] as Dictionary).has(state.def_id) and (from_fridge or surface == null or state == surface):
			tables.append(state)
	var from: Vector2i = WorldSim.cell_of(who.position)
	var best: Dictionary = {}
	var best_length: int = 1000000
	for state: ObjectState in _world.lot.objects.values():
		var object_def: ObjectDef = _world.library.objects[state.def_id]
		if not "seat" in object_def.tags or not tables.any(func(table: ObjectState) -> bool:
				return table.world_center().distance_to(state.world_center()) <= float(rules()["seat_radius"])):
			continue
		for slot: String in object_def.slots:
			if _world.runner.slot_owner(state.uid, slot, who.uid) != 0:
				continue
			var at: Vector3 = state.to_world(object_def.slots[slot]["pos"])
			var goal := WorldSim.cell_of(Vector2(at.x, at.z))
			var cells: Array[Vector2i] = [goal]
			if not _world.path_grid.is_walkable(goal):
				cells = _world.path_grid.approach_cells(state)
			for cell: Vector2i in cells:
				var path: Array[Vector2i] = _world.path_grid.find_path(from, cell)
				if not path.is_empty() and path.size() < best_length:
					best = {"state": state, "slot": slot, "cell": cell}
					best_length = path.size()
	return best


## Um minuto comendo (a porção sai da travessa no primeiro).
func perform(who: ResidentState, action: SimAction, def: InteractionDef) -> void:
	if def.id != EAT:
		return
	var item: Dictionary = items.get(action.target_uid, {})
	if action.elapsed == 1:
		if item.is_empty() or int(item["servings"]) <= 0:
			return
		var recipe: RecipeDef = _world.library.recipes[str(item["recipe"])]
		var factor: float = float(rules()["hunger_at_one_star"]) \
				+ float(rules()["hunger_per_star"]) * (int(item["quality"]) - 1)
		if spoiled(item):
			factor = float(rules()["spoiled_hunger_factor"])
		action.amount = roundi(recipe.hunger * factor)
		action.outcome = -1 if spoiled(item) else int(item["quality"])
		action.topic = recipe.id
		item["servings"] = int(item["servings"]) - 1
		revision += 1
	_world.change_need(who, "need.hunger", float(action.amount) / maxi(action.duration, 1))


func completed(who: ResidentState, action: SimAction, def: InteractionDef) -> void:
	match def.id:
		COOK:
			_cooked(who, action)
		EAT:
			_ate(who, action)
		WASH, TRASH:
			if items.erase(action.target_uid):
				revision += 1
		SINK_WASH:
			for uid: int in items.keys():
				if items[uid]["kind"] == "dishes" and _here(items[uid]):
					items.erase(uid)
					revision += 1


func _cooked(who: ResidentState, action: SimAction) -> void:
	var recipe: RecipeDef = _world.library.recipes.get(action.topic)
	if recipe == null:
		return
	if _world.rng.randf() < fail_chance(who, recipe):
		_world.notify("%s deixou queimar: %s." % [who.name, recipe.display_name])
		return
	var quality: int = _quality(who, recipe, _world.lot.objects.get(action.target_uid))
	var uid: int = add_platter(recipe, action.amount, quality, action.target_uid)
	_world.notify("%s fez %s %s" % [who.name, recipe.display_name, "★".repeat(quality)])
	if who.needs["need.hunger"] < float(rules()["eat_below_hunger"]):
		var eat: SimAction = _world.runner.push(who, EAT, uid, Vector2i.ZERO, action.source)
		who.queue.erase(eat)
		who.queue.push_front(eat)
	if action.amount > 1:
		call_to_table(uid, float(rules()["auto_call_below_hunger"]), who.uid)


func _ate(who: ResidentState, action: SimAction) -> void:
	var recipe: RecipeDef = _world.library.recipes.get(action.topic)
	if recipe == null:
		return
	var chair: ObjectState = _world.lot.objects.get(action.slot_uid)
	var item: Dictionary = items.get(action.target_uid, {})
	var surface: int = 0 if item.is_empty() else int(item["surface"])
	if chair != null:
		_world.change_need(who, "need.fun", float(rules()["table_fun"]))
		# A louça fica na mesa ao lado da cadeira.
		for state: ObjectState in _world.lot.objects.values():
			if (rules()["tables"] as Dictionary).has(state.def_id) \
					and state.world_center().distance_to(chair.world_center()) <= float(rules()["seat_radius"]):
				surface = state.uid
				break
	if not item.is_empty() and item["fridge"] and surface == int(item["surface"]):
		surface = 0
	var at: ObjectState = _world.lot.objects.get(surface)
	_add_dish(surface, at.cell if at != null else WorldSim.cell_of(who.position))
	for other: ResidentState in _world.residents.values():
		var current: SimAction = other.current()
		if other.uid != who.uid and current != null and current.interaction_id == EAT \
				and current.phase == SimAction.Phase.PERFORMING:
			_world.change_need(who, "need.social", float(rules()["together_social"]))
			break
	if recipe.id == favorite(who):
		_world.change_need(who, "need.fun", float(rules()["favorite_fun"]))
	if recipe.meal == "doce":
		_world.change_need(who, "need.fun", float(rules()["sweet_fun"]))
	var buff: String = {-1: "buff.sick_food", 1: "buff.bad_food", 5: "buff.delicious"}.get(action.outcome, "")
	if not buff.is_empty():
		_world.apply_effects(who, [{"type": "add_buff", "buff": buff}])


# --- Save --------------------------------------------------------------------

func to_dict() -> Dictionary:
	var list: Array = []
	for item: Dictionary in items.values():
		list.append(item.duplicate())
	return {"items": list}


func load_dict(data: Dictionary) -> void:
	items.clear()
	for entry: Variant in data.get("items", []) as Array:
		if not entry is Dictionary:
			continue
		var raw: Dictionary = entry
		var cell: Array = raw.get("cell", [0, 0])
		var uid: int = int(raw.get("uid", 0))
		var recipe: String = str(raw.get("recipe", ""))
		if uid <= 0 or (not recipe.is_empty() and not _world.library.recipes.has(recipe)):
			continue
		items[uid] = {"uid": uid, "kind": str(raw.get("kind", "platter")), "recipe": recipe,
				"servings": int(raw.get("servings", 0)), "quality": int(raw.get("quality", 3)),
				"made": int(raw.get("made", 0)), "surface": int(raw.get("surface", 0)),
				"cell": [int(cell[0]), int(cell[1])], "fridge": bool(raw.get("fridge", false)),
				"lot": str(raw.get("lot", ""))}
	revision += 1
