class_name WorldSim
extends RefCounted
## A simulação inteira, sem nós: lote, moradores, RNG e o passo de 1 minuto.
## Interface para a UI: order(), cancel(), menu_for(). Avançar: tick(minuto).

signal notified(text: String)
signal action_started(resident_uid: int, interaction_id: String)
signal action_finished(resident_uid: int, interaction_id: String, completed: bool)
signal buff_added(resident_uid: int, buff_id: String)
signal leveled_up(resident_uid: int, skill_id: String)
## O morador chegou ao guarda-roupa ou espelho para mudar o visual (a tela abre o editor).
signal look_requested(resident_uid: int)

enum Autonomy { OFF, URGENT, FULL }

const JOB_INTERACTIONS: Dictionary[String, String] = {"phone": "int.phone.job", "computer": "int.computer.job"}

var library: ContentLibrary
var lot: LotState
var path_grid: PathGrid
var runner: ActionRunner
var autonomy: AutonomyService
var editor: LotEditor
var social: SocialService
var visitors: Visitors
var skills: SkillService
var work: WorkService
var economy: Economy
var wants: WantService
var life: Lifecycle
var babies: BabyCare
var town: Neighborhood
var pets: PetService
var climate: Climate
var parties: PartyService
var care: CareCheck
var food: FoodService
var village: VillageService
var challenge: ChallengeService
var gigs: GigService
var stories: StoryService
var diary: Diary
var legacy: LegacyService
var relations := Relationships.new()
## Vizinhos que não estão no lote.
var away: Dictionary[int, ResidentState] = {}
var family_name: String = ""
var funds: int = 0
var _rooms: RoomMap
var _rooms_lot: LotState
var _rooms_revision: int = -1
var residents: Dictionary[int, ResidentState] = {}
var rng := RandomNumberGenerator.new()
var world_seed: int = 0
var next_uid: int = 1
var minute: int = 0
var autonomy_level: Autonomy = Autonomy.FULL


func _init(p_library: ContentLibrary) -> void:
	library = p_library
	runner = ActionRunner.new(self)
	autonomy = AutonomyService.new(self)
	editor = LotEditor.new(self)
	social = SocialService.new(self)
	visitors = Visitors.new(self)
	skills = SkillService.new(self)
	work = WorkService.new(self)
	economy = Economy.new(self)
	wants = WantService.new(self)
	life = Lifecycle.new(self)
	babies = BabyCare.new(self)
	town = Neighborhood.new(self)
	pets = PetService.new(self)
	climate = Climate.new(self)
	parties = PartyService.new(self)
	care = CareCheck.new(self)
	food = FoodService.new(self)
	village = VillageService.new(self)
	challenge = ChallengeService.new(self)
	gigs = GigService.new(self)
	stories = StoryService.new(self)
	diary = Diary.new(self)
	legacy = LegacyService.new(self)
	challenge.completed.connect(_on_challenge_completed)
	parties.ended.connect(_on_party_ended)


func _on_party_ended(result: Dictionary) -> void:
	var medal: int = int(result.get("medal", 0))
	challenge.add_counter("party_medal_%d" % medal)
	if medal >= 3:
		legacy.score("party_gold")
	if medal > 0:
		diary.add("party", "Festa com medalha de %s: %s." % [["", "bronze", "prata", "ouro"][medal],
				result.get("name", "a comemoração")], household_members())


func _on_challenge_completed(challenge_id: String, medal: int) -> void:
	diary.add("challenge", "Desafio \"%s\": %d de recompensa." % [library.challenges[challenge_id]["name"], medal]
			if str(library.challenges[challenge_id].get("kind", "")) == "build"
			else "Desafio \"%s\": medalha de %s." % [library.challenges[challenge_id]["name"],
			["", "bronze", "prata", "ouro"][clampi(medal, 0, 3)]], household_members())


## Mundo novo a partir de config.new_game, ou da família criada pelo jogador
## (ver Household). Devolve erros do lote.
func new_world(seed_value: int, lot_id: String = "", household: Dictionary = {},
		challenge_id: String = "") -> Array[String]:
	var errors: Array[String] = []
	var setup: Dictionary = config("config.new_game")
	world_seed = seed_value
	rng.seed = seed_value
	next_uid = 1
	minute = int(config("config.time").get("start_minute", 0))
	autonomy_level = int(config("config.autonomy").get("default_level", Autonomy.FULL)) as Autonomy
	residents.clear()
	funds = int(setup.get("funds", 0))
	editor.clear_history()
	economy.reset()
	life.reset()
	pets.reset()
	climate.reset()
	parties.reset()
	care.reset()
	food.reset()
	village.reset()
	challenge.reset()
	gigs.reset()
	stories.reset()
	diary.reset()
	legacy.reset()
	var plan: Dictionary = library.challenges.get(challenge_id, {})
	var start: Dictionary = plan.get("start", {})
	var id: String = lot_id if not lot_id.is_empty() else str(start.get("lot", setup.get("lot", "")))
	# "lot_data": casa construída numa obra, para uma família se mudar.
	var template: Dictionary = household.get("lot_data", library.lots.get(id, {}))
	set_lot(LotState.from_dict(template, library, new_uid, errors))
	relations = Relationships.new()
	away.clear()
	family_name = ""
	if str(plan.get("kind", "")) == "build":
		funds = int(start.get("funds", 0))
	elif household.is_empty():
		for entry: Variant in setup.get("residents", []) as Array:
			var data: Dictionary = entry
			var cell: Array = data.get("cell", [0, 0])
			add_resident(str(data.get("name", "?")), Vector2i(int(cell[0]), int(cell[1])),
					CharacterAppearance.from_dict(data.get("appearance", {}) as Dictionary))
	else:
		if not bool(start.get("free_lot", false)):
			funds -= int((library.lots.get(id, {}) as Dictionary).get("price", 0))
		Household.move_in(self, household)
	visitors.create_neighbors()
	town.create_npcs()
	town.setup(id)
	pets.furnish()
	challenge.start(challenge_id)
	return errors


## Quem mora na casa (sem as visitas).
func household_members() -> Array[ResidentState]:
	var result: Array[ResidentState] = []
	for resident: ResidentState in residents.values():
		if resident.visit == "" and resident.neighbor_id.is_empty():
			result.append(resident)
	return result


## Morador ou vizinho, esteja onde estiver.
## Alguém deixa a casa (mudança ou despedida): ações, namoro e camas.
func remove_resident(who: ResidentState) -> void:
	for action: SimAction in who.queue.duplicate():
		runner.drop(who, action)
	residents.erase(who.uid)
	relations.end_bonds(who.uid)
	for state: ObjectState in town.home_lot().objects.values():
		for slot: String in state.owners.keys():
			if state.owners[slot] == who.uid:
				state.owners.erase(slot)


func person(uid: int) -> ResidentState:
	return residents[uid] if residents.has(uid) else away.get(uid)


func set_lot(value: LotState) -> void:
	lot = value
	path_grid = PathGrid.new(lot, library)


func add_resident(resident_name: String, cell: Vector2i, appearance: CharacterAppearance = null) -> ResidentState:
	var resident := ResidentState.new()
	resident.uid = new_uid()
	resident.name = resident_name
	if appearance != null:
		resident.appearance = appearance
	resident.position = cell_center(path_grid.nearest_walkable(cell) if not path_grid.is_walkable(cell) else cell)
	resident.trail = PackedVector2Array([resident.position])
	for def: NeedDef in library.sorted_needs():
		resident.needs[def.id] = def.start_value
	resident.emotion = BuffSystem.emotion_of(resident, library)
	residents[resident.uid] = resident
	return resident


func new_uid() -> int:
	var uid: int = next_uid
	next_uid += 1
	return uid


func config(id: String) -> Dictionary:
	return library.configs.get(id, {})


func hour() -> int:
	@warning_ignore("integer_division")
	return (minute % SimClock.MINUTES_PER_DAY) / SimClock.MINUTES_PER_HOUR


## Dia atual (0 = primeiro).
func day() -> int:
	@warning_ignore("integer_division")
	return minute / SimClock.MINUTES_PER_DAY


## Cômodos do lote (recalculados quando o lote muda).
func rooms() -> RoomMap:
	if _rooms == null or _rooms_lot != lot or _rooms_revision != lot.revision:
		_rooms_lot = lot
		_rooms_revision = lot.revision
		_rooms = RoomMap.compute(lot, library)
	return _rooms


## O que o lugar onde o morador está faz com o humor.
func surroundings(resident: ResidentState) -> Dictionary:
	var result: Dictionary = climate.around(resident)
	var room: RoomMap.Room = rooms().room_at(cell_of(resident.position))
	if room == null:
		result.merge({"ambience": -food.ambience_penalty(null), "dark": false})
		return result
	var build: Dictionary = config("config.build")
	var night: bool = hour() >= int(build.get("night_from", 19)) or hour() < int(build.get("night_to", 6))
	result.merge({"ambience": room.ambience - food.ambience_penalty(room), "dark": night and not room.has_window and not room.has_light})
	return result


# --- Mudanças no lote --------------------------------------------------------

## Alguém está usando ou indo usar o objeto?
func object_in_use(object_uid: int) -> bool:
	for resident: ResidentState in residents.values():
		var action: SimAction = resident.current()
		if action != null and action.phase != SimAction.Phase.QUEUED \
				and (action.slot_uid == object_uid or action.target_uid == object_uid):
			return true
	return false


## Depois de uma edição: tira ações sobre o que sumiu ou mudou de lugar,
## refaz rotas e tira moradores de dentro de móveis.
func lot_changed(changed_uids: Array) -> void:
	lot.revision += 1
	for resident: ResidentState in residents.values():
		for action: SimAction in resident.queue.duplicate():
			var def: InteractionDef = library.interactions[action.interaction_id]
			if def.pair:
				if action.target_uid in changed_uids or not lot.objects.has(action.target_uid):
					runner.drop(resident, action)
				continue
			if def.target in ["resident", "baby", "pet", "food"]:
				if action.phase == SimAction.Phase.ROUTING:
					runner.drop(resident, action)
				continue
			var gone: bool = action.target_uid != 0 and not lot.objects.has(action.target_uid)
			if gone or action.target_uid in changed_uids or action.slot_uid in changed_uids:
				resident.queue.erase(action)
				resident.idle_minutes = 0
			elif action.phase == SimAction.Phase.ROUTING:
				action.phase = SimAction.Phase.QUEUED
				action.slot_uid = 0
				action.slot_name = ""
		var cell := cell_of(resident.position)
		# Sem escada de volta, quem estava em cima desce.
		var stranded: bool = lot.grid.level_of(cell) == 1 and (not path_grid.is_walkable(cell)
				or path_grid.find_path(cell, visitors.entry()).is_empty())
		if stranded:
			cell = lot.grid.to_level(cell, 0)
			resident.position = cell_center(path_grid.nearest_walkable(cell))
			resident.trail = PackedVector2Array([resident.position])
		if resident.age != "baby" and not path_grid.is_walkable(cell):
			resident.position = cell_center(path_grid.nearest_walkable(cell))
			resident.trail = PackedVector2Array([resident.position])


## Volta o lote a um estado anterior (desfazer).
func restore_lot(data: Dictionary) -> void:
	var errors: Array[String] = []
	var previous: LotState = lot
	var restored: LotState = LotState.from_dict(data, library, new_uid, errors)
	restored.revision = previous.revision + 1
	set_lot(restored)
	town.lots[town.active_id] = restored
	var changed: Array = []
	for uid: int in previous.objects:
		var now: ObjectState = restored.objects.get(uid)
		if now == null or now.cell != previous.objects[uid].cell or now.rotation != previous.objects[uid].rotation:
			changed.append(uid)
	lot_changed(changed)


## 6 casas decimais: o número sobrevive igual a uma ida e volta pelo JSON.
static func exact(value: float) -> float:
	return round(value * 1000000.0) / 1000000.0


## Algum morador já realizou a aspiração? (libera o objeto exclusivo dela)
func unlocked(aspiration_id: String) -> bool:
	# Prêmios de coleção usam o mesmo campo "unlock" dos objetos.
	if aspiration_id.begins_with("col."):
		return aspiration_id in village.completed
	var def: TraitDef = library.aspirations.get(aspiration_id)
	if def == null:
		return false
	for who: ResidentState in household_members():
		if who.aspiration == aspiration_id and who.goals_done.size() >= def.goals.size():
			return true
	return false


## Põe o objeto na primeira célula vazia e alcançável perto de alguém da família.
## Devolve o uid, ou 0 se não couber.
func place_near_family(def: ObjectDef) -> int:
	var members: Array[ResidentState] = household_members()
	var from: Vector2i = visitors.entry() if members.is_empty() else cell_of(members[0].position)
	var taken: Dictionary = {}
	for state: ObjectState in lot.objects.values():
		for c: Vector2i in LotGrid.footprint_cells(state.cell, state.footprint, state.rotation):
			taken[c] = true
	for radius: int in range(1, 16):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var cell: Vector2i = from + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != radius or not path_grid.is_walkable(cell) \
						or LotGrid.footprint_cells(cell, def.footprint, 0).any(func(c: Vector2i) -> bool:
								return taken.has(c) or not path_grid.is_walkable(c)) \
						or path_grid.find_path(from, cell).is_empty():
					continue
				var placed: ObjectState = lot.place_object(def, new_uid(), cell, 0)
				if placed != null:
					return placed.uid
	return 0


## Aplica a aparência nova (editor de aparência dentro do jogo; de graça).
func set_look(resident_uid: int, data: Dictionary) -> bool:
	var who: ResidentState = residents.get(resident_uid)
	if who == null:
		return false
	who.appearance = CharacterAppearance.from_dict(data)
	return true


## Distância para a autonomia: cada andar de diferença soma uns bons metros.
func distance(a: Vector2, b: Vector2) -> float:
	var level_a: int = lot.grid.level_of_point(a)
	var level_b: int = lot.grid.level_of_point(b)
	var offset := Vector2(0, lot.grid.level_offset)
	var flat: float = (a - offset * level_a).distance_to(b - offset * level_b)
	return flat + absi(level_a - level_b) * float(config("config.build").get("floor_distance", 10.0))


static func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell.x + 0.5, cell.y + 0.5) * LotGrid.TILE_SIZE


static func cell_of(position: Vector2) -> Vector2i:
	return Vector2i(floori(position.x / LotGrid.TILE_SIZE), floori(position.y / LotGrid.TILE_SIZE))


# --- Passo de simulação ------------------------------------------------------

func tick(p_minute: int) -> void:
	minute = p_minute
	editor.clear_history()
	if minute % SimClock.MINUTES_PER_DAY == 0:
		var rules: Dictionary = config("config.social")
		relations.decay_day(float(rules.get("friendship_decay_per_day", 2.0)),
				float(rules.get("romance_decay_per_day", 1.0)), minute)
	for resident: ResidentState in residents.values():
		resident.trail = PackedVector2Array([resident.position])
	life.tick()
	work.tick()
	town.tick()
	economy.tick()
	wants.tick()
	babies.tick()
	climate.tick()
	parties.tick()
	for resident: ResidentState in residents.values():
		if not resident.off_lot.is_empty():
			continue
		var leaving: bool = not resident.leaving.is_empty()
		if resident.age == "baby":
			babies.decay(resident)
			BuffSystem.update(resident, library, surroundings(resident))
			continue
		if resident.visit == "" or resident.visit == ResidentState.VISIT_LOCAL:
			_decay(resident)
		elif parties.is_guest(resident.uid):
			# Na festa as visitas gastam devagar.
			_decay(resident, float(parties.rules()["guest_decay"]))
		runner.advance(resident)
		BuffSystem.update(resident, library, surroundings(resident))
		if resident.visit == "" and resident.neighbor_id.is_empty() and not leaving:
			_check_failures(resident)
		if not leaving:
			autonomy.update(resident)
	pets.tick()
	visitors.tick()
	food.tick()
	village.tick()
	care.tick()
	challenge.tick()
	stories.tick()
	legacy.tick()


func _decay(resident: ResidentState, factor: float = 1.0) -> void:
	var action: SimAction = resident.current()
	var asleep: bool = action != null and action.phase == SimAction.Phase.PERFORMING \
			and library.interactions[action.interaction_id].asleep
	for id: String in library.needs:
		var def: NeedDef = library.needs[id]
		var amount: float = def.decay_per_hour / 60.0
		if asleep:
			amount *= def.sleep_decay_mult
		amount *= TraitRules.decay_factor(library, resident, id)
		amount *= TraitRules.hour_decay_factor(library, resident, id, hour())
		amount *= skills.decay_factor(resident, id) * wants.reward_factor(resident, id)
		amount = climate.affect(resident, id, amount)
		change_need(resident, id, -amount * factor)


func change_need(resident: ResidentState, need_id: String, delta: float) -> void:
	var def: NeedDef = library.needs[need_id]
	resident.needs[need_id] = exact(clampf(resident.needs.get(need_id, def.start_value) + delta, def.min_value, def.max_value))


## Colapsos cômicos: nunca há morte.
func _check_failures(resident: ResidentState) -> void:
	for id: String in library.needs:
		var def: NeedDef = library.needs[id]
		if resident.needs[id] > def.min_value:
			continue
		if restricts(resident, def):
			runner.drop_restricted(resident, def.restrict_tags_at_zero)
		if def.on_zero.is_empty():
			continue
		var forced: String = str(def.on_zero.get("action", ""))
		var collapsed: bool = resident.current() != null and resident.current().source == SimAction.Source.FORCED
		var has_effects: bool = not (def.on_zero.get("effects", []) as Array).is_empty()
		if collapsed and not has_effects:
			continue
		apply_effects(resident, def.on_zero.get("effects", []) as Array)
		var message: String = str(def.on_zero.get("message", ""))
		if not message.is_empty():
			notify(message % resident.name)
		if not forced.is_empty() and not collapsed:
			runner.force(resident, forced)


func apply_effects(resident: ResidentState, effects: Array, cancelled: bool = false) -> void:
	for effect: Variant in effects:
		var data: Dictionary = effect
		if cancelled and not bool(data.get("on_cancel", false)):
			continue
		var required: Dictionary = data.get("if_need_at_least", {})
		if required.keys().any(func(id: String) -> bool: return resident.needs[id] < float(required[id])):
			continue
		match str(data["type"]):
			"add_buff":
				var id: String = str(data["buff"])
				resident.buffs[id] = library.buffs[id].duration_min
				resident.emotion = BuffSystem.emotion_of(resident, library)
				buff_added.emit(resident.uid, id)
			"need_set":
				resident.needs[str(data["need"])] = exact(float(data["value"]))


func notify(text: String) -> void:
	notified.emit(text)


## Interações liberadas quando alguma necessidade está em zero (ex.: faminto).
func allowed_by_needs(resident: ResidentState, def: InteractionDef) -> bool:
	for id: String in library.needs:
		var need: NeedDef = library.needs[id]
		if not need.restrict_tags_at_zero.any(func(tag: String) -> bool: return tag in def.tags) \
				and restricts(resident, need):
			return false
	return true


## A necessidade zerada só trava o resto se der para resolvê-la de graça aqui:
## sem geladeira ao alcance, dormir e tomar banho continuam liberados.
func restricts(resident: ResidentState, need: NeedDef) -> bool:
	return not need.restrict_tags_at_zero.is_empty() and resident.needs[need.id] <= need.min_value \
			and has_free_source(resident, need.id)


## Há no lote algo gratuito e alcançável que recupere a necessidade?
func has_free_source(resident: ResidentState, need_id: String) -> bool:
	if need_id == "need.hunger" and food.can_feed(resident):
		return true
	for state: ObjectState in lot.objects.values():
		for id: String in library.objects[state.def_id].interactions:
			var def: InteractionDef = library.interactions[id]
			if def.price == 0 and def.per_minute.get(need_id, 0.0) > 0.0 \
					and (def.ages.is_empty() or resident.age in def.ages) \
					and runner.destination(resident, state, def).x >= 0:
				return true
	return false


# --- Ordens do jogador -------------------------------------------------------

## Brincadeiras do tempo para quem clica num pedaço de chão lá fora.
func weather_options(resident_uid: int, cell: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var resident: ResidentState = residents.get(resident_uid)
	if resident == null or is_out(resident) or resident.age == "baby" or not climate.is_outdoor(cell):
		return result
	for def: InteractionDef in library.interactions.values():
		if def.target == "floor" and not def.weather.is_empty() and climate.allows(def.weather):
			var why: String = refusal(resident, def, 0)
			result.append({"id": def.id, "label": def.display_name, "enabled": why.is_empty(), "reason": why})
	return result


## Opções do menu para um objeto (ou o chão, com target_uid 0).
## Cada item: {"id", "label", "enabled", "reason"}.
func menu_for(resident_uid: int, target_uid: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var resident: ResidentState = residents.get(resident_uid)
	if resident == null:
		return result
	var ids: Array[String] = []
	if resident.off_lot == Neighborhood.STAY:
		return [{"id": "", "label": "Ficou em casa", "enabled": false, "reason": "volte para casa"}]
	if is_out(resident):
		var back: String = "volta às %dh" % ((resident.away_until % SimClock.MINUTES_PER_DAY) / 60)
		return [{"id": "", "label": "Fora de casa", "enabled": false, "reason": back}]
	if resident.age == "baby":
		return [{"id": "", "label": "É só um bebê", "enabled": false, "reason": "precisa de colo"}]
	if residents.has(target_uid) and residents[target_uid].age == "baby":
		for id: String in (babies.rules()["care"] as Dictionary).values():
			var def: InteractionDef = library.interactions[id]
			var why: String = refusal(resident, def, target_uid)
			result.append({"id": id, "label": def.display_name, "enabled": why.is_empty(), "reason": why})
		return result
	if residents.has(target_uid):
		return social.options(resident, residents[target_uid])
	if pets.pets.has(target_uid):
		return pets.options(resident, pets.pets[target_uid])
	if target_uid == 0:
		ids.append(str(config("config.sim").get("move_interaction", "")))
	elif lot.objects.has(target_uid):
		ids = library.objects[lot.objects[target_uid].def_id].interactions
		result.append_array(food.options(resident, target_uid))
		if village.is_broken(target_uid):
			var fix: InteractionDef = library.interactions[VillageService.FIX]
			var why_not: String = refusal(resident, fix, target_uid)
			result.append({"id": fix.id, "label": fix.display_name, "enabled": why_not.is_empty(), "reason": why_not})
	for id: String in ids:
		var def: InteractionDef = library.interactions[id]
		# Lição nem aparece para quem não é da escola.
		if id == str(work.school().get("homework_interaction", "")) and not work.is_student(resident):
			continue
		var reason: String = refusal(resident, def, target_uid)
		var label: String = def.display_name
		var partner: ResidentState = residents.get(relations.partner_of(resident.uid))
		if def.pair and partner != null:
			label += " (com %s)" % partner.name
		# Ocupado não impede a ordem: o morador espera a vez.
		if reason == "Ocupado":
			label += " (esperar)"
			reason = ""
		# Candidatar-se vira uma opção por carreira.
		if def.id in JOB_INTERACTIONS.values():
			_job_options(resident, reason, result)
			continue
		result.append({"id": id, "label": label, "enabled": reason.is_empty(), "reason": reason})
	if target_uid != 0 and lot.objects.has(target_uid) and town.at_home() \
			and "phone" in library.objects[lot.objects[target_uid].def_id].tags:
		for neighbor: ResidentState in away.values():
			result.append({"id": "invite:%d" % neighbor.uid, "label": "Convidar " + neighbor.name,
					"enabled": true, "reason": ""})
	return result


func _job_options(resident: ResidentState, reason: String, result: Array[Dictionary]) -> void:
	if not work.can_work(resident) or challenge.flag("no_career"):
		return
	for career: CareerDef in library.careers.values():
		if career.id != resident.career:
			result.append({"id": "job:" + career.id, "label": "Trabalhar: " + career.display_name,
					"enabled": reason.is_empty(), "reason": reason})
	if not resident.career.is_empty():
		result.append({"id": "quit_job", "label": "Pedir demissão", "enabled": true, "reason": ""})


## Fora do lote (ou a caminho do portão): não recebe ordens.
func is_out(resident: ResidentState) -> bool:
	return not resident.off_lot.is_empty() or not resident.leaving.is_empty()


## Candidata-se pelo telefone ou computador que der para usar.
func apply_job(resident_uid: int, career_id: String) -> bool:
	for state: ObjectState in lot.objects.values():
		for id: String in library.objects[state.def_id].interactions:
			if id in JOB_INTERACTIONS.values() and order(resident_uid, "job:" + career_id, state.uid):
				return true
	notify("É preciso um telefone ou computador para procurar emprego.")
	return false


## "" se o morador pode fazer a ação agora, senão o motivo.
func refusal(resident: ResidentState, def: InteractionDef, target_uid: int) -> String:
	if resident.queue.size() >= int(config("config.sim").get("queue_limit", 8)):
		return "Fila cheia"
	if not def.ages.is_empty() and not resident.age in def.ages and resident.visit == "":
		return "Não é para essa idade"
	if def.price > 0 and resident.visit == "" and funds < def.price:
		return "Dinheiro insuficiente"
	if def.pair:
		if not lot.objects.has(target_uid):
			return "Objeto não existe"
		return life.try_refusal(resident, lot.objects[target_uid])
	if not challenge.refusal(def).is_empty():
		return challenge.refusal(def)
	if def.target == "pet":
		return pets.refusal(resident, def, target_uid)
	if def.id == Lifecycle.ADOPT and not life.adoption_refusal().is_empty():
		return life.adoption_refusal()
	if def.target == "object" and lot.objects.has(target_uid) \
			and economy.is_cut(library.objects[lot.objects[target_uid].def_id]):
		return "Sem luz: pague as contas"
	if def.target == "object" and def.id != VillageService.FIX and village.is_broken(target_uid):
		return "Quebrado: conserte primeiro"
	if def.id == VillageService.FIX and not village.is_broken(target_uid):
		return "Não está quebrado"
	if not climate.allows(def.weather):
		return climate.refusal_text(def.weather)
	if not def.hours.is_empty() and not InteractionDef.in_hours(hour(), int(def.hours["from"]), int(def.hours["to"])):
		return str(def.hours.get("reason", "Não é hora"))
	if not allowed_by_needs(resident, def):
		return "Com fome demais"
	if not def.require_below.is_empty() \
			and resident.needs[str(def.require_below["need"])] >= float(def.require_below["value"]):
		return str(def.require_below.get("reason", "Agora não"))
	if def.target == "object":
		if not lot.objects.has(target_uid):
			return "Objeto não existe"
		if def.seat_search.is_empty() and runner.free_slot(lot.objects[target_uid], def, resident.uid).is_empty():
			return "Ocupado"
		if runner.destination(resident, lot.objects[target_uid], def).x < 0:
			return "Sem caminho"
	return ""


## Ordem do jogador: entra na fila e interrompe o que era autônomo.
func order(resident_uid: int, interaction_id: String, target_uid: int = 0, cell: Vector2i = Vector2i.ZERO) -> bool:
	var resident: ResidentState = residents.get(resident_uid)
	if resident != null and (is_out(resident) or resident.age == "baby"):
		return false
	if resident != null and interaction_id == "quit_job":
		work.quit(resident)
		return true
	if resident != null and interaction_id.begins_with("food:"):
		return food.order(resident, interaction_id.get_slice(":", 1), interaction_id.get_slice(":", 2).to_int())
	if resident != null and interaction_id.begins_with("job:"):
		return _order_job(resident, interaction_id.trim_prefix("job:"), target_uid)
	if resident != null and interaction_id.begins_with("invite:"):
		var guest: int = interaction_id.get_slice(":", 1).to_int()
		if not away.has(guest) or not order(resident_uid, "int.phone.invite", target_uid):
			return false
		resident.queue.back().guest_uid = guest
		return true
	if resident == null or not library.interactions.has(interaction_id):
		return false
	var def: InteractionDef = library.interactions[interaction_id]
	var reason: String = refusal(resident, def, target_uid)
	# "Ocupado" entra na fila mesmo assim: o morador espera a vez.
	if not reason.is_empty() and reason != "Ocupado":
		notify("%s: %s" % [def.display_name, reason.to_lower()])
		return false
	if def.target == "resident" and (not library.socials.has(interaction_id) or not residents.has(target_uid)
			or not social.refusal(resident, residents[target_uid], library.socials[interaction_id]).is_empty()):
		return false
	if def.target == "baby" and (not residents.has(target_uid) or residents[target_uid].age != "baby"):
		return false
	if def.target == "floor" and (not path_grid.is_walkable(cell) or (not def.weather.is_empty() and not climate.is_outdoor(cell))):
		return false
	runner.drop_autonomous(resident)
	runner.push(resident, interaction_id, target_uid, cell, SimAction.Source.PLAYER)
	return true


func _order_job(resident: ResidentState, career_id: String, target_uid: int) -> bool:
	if not library.careers.has(career_id) or not work.can_work(resident) or not lot.objects.has(target_uid):
		return false
	for id: String in library.objects[lot.objects[target_uid].def_id].interactions:
		if id in JOB_INTERACTIONS.values() and order(resident.uid, id, target_uid):
			resident.queue.back().topic = career_id
			return true
	return false


func cancel(resident_uid: int, action_uid: int) -> bool:
	var resident: ResidentState = residents.get(resident_uid)
	if resident == null:
		return false
	return runner.cancel(resident, action_uid)


# --- Save --------------------------------------------------------------------

func to_dict() -> Dictionary:
	var list: Array = []
	for resident: ResidentState in residents.values():
		list.append(resident.to_dict())
	# Inteiros de 64 bits viram texto: o JSON os arredondaria.
	var outside: Array = []
	for resident: ResidentState in away.values():
		outside.append(resident.to_dict())
	return {
		"family_name": family_name, "relations": relations.to_dict(), "away": outside,
		"invites": visitors.invites.duplicate(true), "next_ring": visitors.next_ring,
		"world_seed": str(world_seed), "rng_state": str(rng.state), "next_uid": next_uid,
		"minute": minute, "autonomy_level": autonomy_level, "funds": funds, "town": town.to_dict(),
		"active_lot": lot.to_dict(), "residents": list, "bills": economy.to_dict(), "life": life.to_dict(),
		"pets": pets.to_dict(), "climate": climate.to_dict(), "parties": parties.to_dict(), "food": food.to_dict(), "village": village.to_dict(),
		"challenge": challenge.to_dict(), "gigs": gigs.to_dict(), "stories": stories.to_dict(), "diary": diary.to_dict(), "legacy": legacy.to_dict(),
	}


## Substitui o mundo pelo salvo. Em caso de erro nada muda.
func load_dict(data: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var reader := DictReader.new(data, "mundo", errors)
	var seed_text: String = reader.text("world_seed", "0", true)
	var state_text: String = reader.text("rng_state", "0", true)
	var saved_next_uid: int = reader.integer("next_uid", 1, true)
	var lot_data: Dictionary = reader.dict("active_lot", true)
	var resident_data: Array = reader.list("residents", true)
	if not errors.is_empty():
		return errors
	var loaded_lot := LotState.from_dict(lot_data, library, new_uid, errors)
	var loaded: Array[ResidentState] = []
	for entry: Variant in resident_data:
		if not ResidentState.is_valid_data(entry):
			reader.fail("morador com dados inválidos")
			continue
		var resident := ResidentState.from_dict(entry as Dictionary)
		# Conteúdo que mudou entre versões: completa e descarta o que sumiu.
		for def: NeedDef in library.sorted_needs():
			if not resident.needs.has(def.id):
				resident.needs[def.id] = def.start_value
		for id: String in resident.buffs.keys():
			if not library.buffs.has(id):
				resident.buffs.erase(id)
		for action: SimAction in resident.queue:
			if not library.interactions.has(action.interaction_id):
				reader.fail("interação desconhecida '%s'" % action.interaction_id)
		loaded.append(resident)
	var outside: Array[ResidentState] = []
	for entry: Variant in reader.list("away"):
		if ResidentState.is_valid_data(entry):
			outside.append(ResidentState.from_dict(entry as Dictionary))
		else:
			reader.fail("vizinho com dados inválidos")
	var saved_town: Dictionary = reader.dict("town")
	# O lote atual já consumiu os uids dele; os outros vêm com os próprios.
	var other_lots: Dictionary[String, LotState] = town.load_dict(saved_town, errors)
	var saved_relations: Dictionary = reader.dict("relations")
	var saved_invites: Array = reader.list("invites")
	var saved_bills: Dictionary = reader.dict("bills")
	var saved_life: Dictionary = reader.dict("life")
	var saved_pets: Dictionary = reader.dict("pets")
	var saved_climate: Dictionary = reader.dict("climate")
	var saved_parties: Dictionary = reader.dict("parties")
	var saved_food: Dictionary = reader.dict("food")
	var saved_village: Dictionary = reader.dict("village")
	var saved_challenge: Dictionary = reader.dict("challenge")
	var saved_gigs: Dictionary = reader.dict("gigs")
	if not errors.is_empty():
		return errors
	family_name = reader.text("family_name")
	relations = Relationships.from_dict(saved_relations)
	world_seed = seed_text.to_int()
	rng.seed = world_seed
	rng.state = state_text.to_int()
	next_uid = saved_next_uid
	minute = reader.integer("minute")
	autonomy_level = reader.integer("autonomy_level", Autonomy.FULL) as Autonomy
	funds = reader.integer("funds", int(config("config.new_game").get("funds", 0)))
	editor.clear_history()
	set_lot(loaded_lot)
	economy.load_dict(saved_bills)
	life.load_dict(saved_life)
	pets.load_dict(saved_pets)
	climate.load_dict(saved_climate)
	parties.load_dict(saved_parties)
	food.load_dict(saved_food)
	village.load_dict(saved_village)
	challenge.load_dict(saved_challenge)
	gigs.load_dict(saved_gigs)
	stories.load_dict(data.get("stories", {}) as Dictionary)
	diary.load_dict(data.get("diary", []) as Array)
	legacy.load_dict(data.get("legacy", {}) as Dictionary)
	care.reset()
	residents.clear()
	for resident: ResidentState in loaded:
		residents[resident.uid] = resident
	away.clear()
	for resident: ResidentState in outside:
		away[resident.uid] = resident
	visitors.invites.clear()
	for entry: Variant in saved_invites:
		if entry is Dictionary:
			visitors.invites.append({"uid": int((entry as Dictionary).get("uid", 0)), "at": int((entry as Dictionary).get("at", 0))})
	visitors.next_ring = reader.integer("next_ring", -1)
	# Save de antes da vizinhança existir.
	if not data.has("away"):
		visitors.create_neighbors()
		town.create_npcs()
	town.restore(saved_town, other_lots)
	town.return_if_nobody_left()
	return errors
