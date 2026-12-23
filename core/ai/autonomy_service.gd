class_name AutonomyService
extends RefCounted
## Escolhe o que um morador faz sozinho. Toda a afinação em config.autonomy.

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func update(resident: ResidentState) -> void:
	# Quem está na porta ou indo embora não decide nada.
	if _world.autonomy_level == WorldSim.Autonomy.OFF \
			or not resident.visit in ["", ResidentState.VISIT_INSIDE, ResidentState.VISIT_LOCAL]:
		return
	var config: Dictionary = _world.config("config.autonomy")
	var action: SimAction = resident.current()
	if action != null:
		if action.source == SimAction.Source.AUTO:
			_interrupt_if_urgent(resident, action, config)
		return
	resident.idle_minutes += 1
	if resident.idle_minutes >= int(config.get("think_delay_minutes", 5)):
		decide(resident)


## Enfileira a próxima ação autônoma, se houver.
func decide(resident: ResidentState) -> bool:
	var config: Dictionary = _world.config("config.autonomy")
	var only_below: float = INF
	if _world.autonomy_level == WorldSim.Autonomy.URGENT:
		only_below = float(config.get("urgent_level_below", 20))
	var choices: Array[Dictionary] = candidates(resident, only_below)
	choices = choices.slice(0, int(config.get("top_n", 3)))
	if not choices.is_empty():
		var choice: Dictionary = _weighted(choices, float(config.get("weight_exponent", 2.0)))
		choice = _preparation(resident, choice)
		if choice.is_empty():
			# Esperando a vez (banheiro cheio): pensa de novo daqui a pouco.
			resident.idle_minutes = 0
			return false
		return _start(resident, choice)
	if _world.autonomy_level == WorldSim.Autonomy.FULL:
		return _idle(resident, config)
	return false


## Antes de dormir: ir ao banheiro, comer... para não acordar no meio da noite.
func _preparation(resident: ResidentState, choice: Dictionary) -> Dictionary:
	var def: InteractionDef = _world.library.interactions[choice["id"]]
	for need_id: String in def.prepare_needs:
		if resident.needs[need_id] >= float(def.prepare_needs[need_id]):
			continue
		for other: Dictionary in candidates(resident):
			if _world.library.interactions[other["id"]].advertisements.has(need_id):
				return other
		# Ocupado: melhor esperar do que dormir sujo a noite inteira, se ainda aguenta.
		if resident.needs["need.energy"] > float(_world.config("config.autonomy").get("prepare_wait_above", 4.0)) \
				and _busy_source(resident, need_id):
			return {}
	return choice


## Há quem resolva a necessidade, mas outra pessoa está usando.
func _busy_source(resident: ResidentState, need_id: String) -> bool:
	for state: ObjectState in _world.lot.objects.values():
		for id: String in _world.library.objects[state.def_id].interactions:
			var def: InteractionDef = _world.library.interactions[id]
			if def.autonomous and def.advertisements.has(need_id) and def.per_minute.get(need_id, 0.0) > 0.0 \
					and _world.refusal(resident, def, state.uid) == "Ocupado":
				return true
	return false


## Opções válidas com pontuação suficiente, da melhor para a pior.
## `only_below`: considera apenas necessidades abaixo deste valor.
func candidates(resident: ResidentState, only_below: float = INF) -> Array[Dictionary]:
	var config: Dictionary = _world.config("config.autonomy")
	var result: Array[Dictionary] = []
	for state: ObjectState in _world.lot.objects.values():
		for id: String in _world.library.objects[state.def_id].interactions:
			var def: InteractionDef = _world.library.interactions[id]
			if def.advertisements.is_empty() and def.chore <= 0.0:
				continue
			if not def.autonomous or def.idle or not _allowed_for(resident, def) or not _world.climate.allows(def.weather):
				continue
			if not def.auto_above.is_empty() \
					and resident.needs[str(def.auto_above["need"])] < float(def.auto_above["value"]):
				continue
			if not def.auto_hours.is_empty() and not InteractionDef.in_hours(_world.hour(),
					int(def.auto_hours["from"]), int(def.auto_hours["to"])) \
					and resident.needs[str(def.auto_hours["need"])] >= float(def.auto_hours["below"]):
				continue
			var value: float = score(resident, state, def, only_below)
			if value < float(config.get("min_score", 2.0)):
				continue
			if not _world.refusal(resident, def, state.uid).is_empty():
				continue
			# Só cozinha se não houver comida pronta e der para pagar uma receita.
			if id == FoodService.COOK and (_world.food.has_edible() or _world.food.pick_recipe(resident) == null):
				continue
			result.append({"id": id, "target": state.uid, "score": value, "order": result.size()})
	_add_repairs(resident, result, only_below)
	_add_socials(resident, result, only_below)
	_world.food.add_choices(resident, result, only_below)
	_add_pets(resident, result, only_below)
	_add_weather(resident, result, only_below)
	_add_party(resident, result, only_below)
	for entry: Dictionary in result.duplicate():
		var fallback: String = _world.library.interactions[entry["id"]].fallback_for
		if not fallback.is_empty() and result.any(func(other: Dictionary) -> bool: return other["id"] == fallback):
			result.erase(entry)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["score"] == b["score"]:
			return int(a["order"]) < int(b["order"])
		return float(a["score"]) > float(b["score"]))
	return result


## Coisa quebrada em casa pede conserto (quem é da casa).
func _add_repairs(resident: ResidentState, result: Array[Dictionary], only_below: float) -> void:
	if only_below != INF or resident.visit != "" or _world.village.broken.is_empty():
		return
	var def: InteractionDef = _world.library.interactions[VillageService.FIX]
	for state: ObjectState in _world.lot.objects.values():
		if _world.village.is_broken(state.uid) and _world.refusal(resident, def, state.uid).is_empty():
			result.append({"id": def.id, "target": state.uid, "score": float(_world.village.rules().get("fix_score", 12.0)),
					"order": result.size()})


## Visitas só conversam, sentam e veem TV.
func _allowed_for(resident: ResidentState, def: InteractionDef) -> bool:
	# Ninguém da família gasta dinheiro sem o jogador mandar.
	if resident.visit == "":
		return def.price == 0
	return "guest" in def.tags


## Conversas como opção: anúncio social, para quem estiver disponível.
## A conversa em si é sorteada só se esta opção for a escolhida.
func _add_socials(resident: ResidentState, result: Array[Dictionary], only_below: float) -> void:
	var config: Dictionary = _world.config("config.autonomy")
	var value: float = resident.needs["need.social"]
	if value >= float(config.get("ignore_at_or_above", 85.0)) or value >= only_below:
		return
	var rules: Dictionary = _world.config("config.social")
	var need: NeedDef = _world.library.needs["need.social"]
	var lack: float = 1.0 - (value - need.min_value) / (need.max_value - need.min_value)
	for other: ResidentState in _world.residents.values():
		if other.uid == resident.uid or not _world.social.available(other):
			continue
		var score_value: float = float(rules.get("advertisement", 50.0)) * pow(lack, float(config.get("urgency_exponent", 2.0)))
		score_value /= 1.0 + _world.distance(resident.position, other.position) / float(config.get("distance_divisor", 10.0))
		if score_value < float(config.get("min_score", 2.0)):
			continue
		result.append({"id": "int.social.chat", "target": other.uid, "score": score_value, "order": result.size(),
				"social": true})


## As metas da festa (o anfitrião vale o dobro).
func _add_party(resident: ResidentState, result: Array[Dictionary], only_below: float) -> void:
	if only_below != INF or not _world.parties.running():
		return
	for choice: Dictionary in _world.parties.wishes(resident):
		choice["order"] = result.size()
		result.append(choice)


## Chuva e neve chamam para brincar lá fora (criança adora poça).
func _add_weather(resident: ResidentState, result: Array[Dictionary], only_below: float) -> void:
	var sky: String = _world.climate.sky()
	if only_below != INF or resident.visit != "" or not sky in ["rain", "snow"]:
		return
	var rules: Dictionary = _world.climate.rules()
	var value: float = resident.needs["need.fun"]
	var config: Dictionary = _world.config("config.autonomy")
	if value >= float(config.get("ignore_at_or_above", 85.0)):
		return
	var id: String = "int.weather.puddles" if sky == "rain" else "int.weather.snowman"
	var ad: float = float(rules["snowman_advertisement"])
	if sky == "rain":
		ad = float(rules["child_puddle_advertisement" if resident.age == "child" else "puddle_advertisement"])
	var score_value: float = ad * pow(1.0 - value / 100.0, 2.0)
	if score_value < float(config.get("min_score", 2.0)):
		return
	var cell: Vector2i = _outdoor_cell(resident)
	if cell.x >= 0:
		result.append({"id": id, "target": 0, "cell": cell, "score": score_value, "order": result.size()})


## Célula ao ar livre mais perto que dá para alcançar; (-1, -1) se não houver.
func _outdoor_cell(resident: ResidentState) -> Vector2i:
	var from: Vector2i = WorldSim.cell_of(resident.position)
	for radius: int in 16:
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var cell: Vector2i = from + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == radius and _world.climate.is_outdoor(cell) \
						and _world.path_grid.is_walkable(cell) and not _world.path_grid.find_path(from, cell).is_empty():
					return cell
	return Vector2i(-1, -1)


## Bichinho carente vira um convite para fazer carinho ou brincar.
func _add_pets(resident: ResidentState, result: Array[Dictionary], only_below: float) -> void:
	if only_below != INF or resident.visit != "":
		return
	var config: Dictionary = _world.config("config.autonomy")
	var rules: Dictionary = _world.pets.rules()
	for pet: PetState in _world.pets.pets.values():
		var id: String = "int.pet.cuddle" if pet.needs["affection"] <= pet.needs["fun"] else "int.pet.play"
		var value: float = minf(pet.needs["affection"], pet.needs["fun"])
		if value >= float(rules["care_below"]) or not _world.pets.refusal(resident, _world.library.interactions[id], pet.uid).is_empty():
			continue
		var score_value: float = float(rules["care_advertisement"]) * pow(1.0 - value / 100.0, 2.0)
		score_value /= 1.0 + _world.distance(resident.position, pet.position) / float(config.get("distance_divisor", 10.0))
		if score_value >= float(config.get("min_score", 2.0)):
			result.append({"id": id, "target": pet.uid, "score": score_value, "order": result.size()})


## Põe a escolha na fila (sorteando a conversa, se for o caso).
func _start(resident: ResidentState, choice: Dictionary) -> bool:
	var id: String = choice["id"]
	if choice.get("social", false):
		id = _world.social.pick(resident, _world.residents[choice["target"]])
		if id.is_empty():
			return false
	if id == FoodService.COOK:
		return _world.food.queue_cook(resident, "", 0, choice["target"], SimAction.Source.AUTO)
	_world.runner.push(resident, id, choice["target"], choice.get("cell", Vector2i.ZERO), SimAction.Source.AUTO)
	return true


## Σ anúncio × (1 − valor/100)^2 × peso da hora ÷ (1 + distância/10)
func score(resident: ResidentState, state: ObjectState, def: InteractionDef, only_below: float = INF) -> float:
	var config: Dictionary = _world.config("config.autonomy")
	var total: float = def.chore * TraitRules.chore_factor(_world.library, resident) if only_below == INF else 0.0
	for need_id: String in def.advertisements:
		var value: float = resident.needs[need_id]
		if value >= float(config.get("ignore_at_or_above", 85.0)) or value >= only_below:
			continue
		var need: NeedDef = _world.library.needs[need_id]
		var lack: float = 1.0 - (value - need.min_value) / (need.max_value - need.min_value)
		var quality: float = _world.library.objects[state.def_id].quality
		total += minf(def.advertisements[need_id] * quality, 100.0) * pow(lack, float(config.get("urgency_exponent", 2.0)))
	var center: Vector3 = state.world_center()
	var distance: float = _world.distance(resident.position, Vector2(center.x, center.z))
	total *= def.hour_multiplier(_world.hour()) * TraitRules.ad_factor(_world.library, resident, def.id)
	if def.asleep and not state.owners.is_empty():
		total *= float(config.get("own_bed_bonus", 1.5)) if resident.uid in state.owners.values() else 1.0
	total /= 1.0 + distance / float(config.get("distance_divisor", 10.0))
	total *= _world.climate.outdoor_factor(state)
	if def.id == resident.last_interaction:
		total *= float(config.get("repeat_bonus", 1.15))
	return total


func _weighted(choices: Array[Dictionary], exponent: float) -> Dictionary:
	var weights := PackedFloat32Array()
	for choice: Dictionary in choices:
		weights.append(pow(float(choice["score"]), exponent))
	return choices[_world.rng.rand_weighted(weights)]


## Necessidade crítica interrompe uma ação autônoma que não ajuda em nada urgente.
func _interrupt_if_urgent(resident: ResidentState, action: SimAction, config: Dictionary) -> void:
	var def: InteractionDef = _world.library.interactions[action.interaction_id]
	# Ninguém larga um bebê chorando.
	if def.target == "baby":
		return
	var threshold: float = float(config.get("interrupt_below", 15.0))
	if _world.autonomy_level == WorldSim.Autonomy.URGENT:
		threshold = minf(threshold, float(config.get("urgent_level_below", 20.0)))
	var always: Array = config.get("always_interrupts", [])
	var sleep_limits: Dictionary = config.get("sleep_interrupts", {})
	for need_id: String in _world.library.needs:
		var value: float = resident.needs[need_id]
		var limit: float = threshold
		if def.asleep:
			if not sleep_limits.has(need_id):
				continue
			limit = float(sleep_limits[need_id])
		if value >= limit or def.per_minute.has(need_id):
			continue
		# Quem está fazendo comida ou comendo não larga por causa da fome.
		if need_id == "need.hunger" and "food" in def.tags:
			continue
		# Não troca no meio de algo que está recuperando outra necessidade baixa.
		if not need_id in always and def.per_minute.keys().any(func(id: String) -> bool:
				return resident.needs[id] < float(config.get("keep_current_below", 50.0))):
			continue
		for choice: Dictionary in candidates(resident):
			if _world.library.interactions[choice["id"]].advertisements.has(need_id):
				# Ir dormir também passa pelo preparo (ou espera o banheiro vagar).
				var picked: Dictionary = _preparation(resident, choice)
				if picked.is_empty() or (picked["id"] == action.interaction_id and picked["target"] == action.target_uid):
					return
				_world.runner.cancel(resident, action.uid)
				_start(resident, picked)
				return


## Sem nada útil: passeia, olha em volta ou senta.
func _idle(resident: ResidentState, config: Dictionary) -> bool:
	var options: Array[Dictionary] = []
	for id: Variant in config.get("idle_interactions", []) as Array:
		var def: InteractionDef = _world.library.interactions.get(str(id))
		if def == null or not _world.allowed_by_needs(resident, def) \
				or (resident.visit != "" and def.target == "object" and not "guest" in def.tags):
			continue
		match def.target:
			"self":
				options.append({"id": def.id, "target": 0, "cell": Vector2i.ZERO})
			"floor":
				var cell: Vector2i = _wander_cell(resident, int(config.get("wander_radius", 5)))
				if cell.x >= 0:
					options.append({"id": def.id, "target": 0, "cell": cell})
			"object":
				for state: ObjectState in _world.lot.objects.values():
					if def.id in _world.library.objects[state.def_id].interactions \
							and _world.refusal(resident, def, state.uid).is_empty():
						options.append({"id": def.id, "target": state.uid, "cell": Vector2i.ZERO})
						break
	if options.is_empty():
		return false
	var choice: Dictionary = options[_world.rng.randi_range(0, options.size() - 1)]
	_world.runner.push(resident, choice["id"], choice["target"], choice["cell"], SimAction.Source.AUTO)
	return true


func _wander_cell(resident: ResidentState, radius: int) -> Vector2i:
	var from: Vector2i = WorldSim.cell_of(resident.position)
	for attempt: int in 8:
		var cell: Vector2i = from + Vector2i(_world.rng.randi_range(-radius, radius), _world.rng.randi_range(-radius, radius))
		if cell == from or not _world.path_grid.is_walkable(cell):
			continue
		var path: Array[Vector2i] = _world.path_grid.find_path(from, cell)
		# Não dá a volta ao mundo para "passear" do outro lado de uma parede.
		if not path.is_empty() and path.size() <= radius * 2:
			return cell
	return Vector2i(-1, -1)
