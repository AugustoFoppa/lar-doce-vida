extends SceneTree
## Soak: família de 4 + 2 bichos por várias semanas, com carreiras, festas,
## viagens, obra e save/load no meio. Uso:
##   godot --headless --path . -s res://tests/qa/soak.gd -- --seeds=1,2 --days=56 --house=lot.sunflower [--noshop]

var library: ContentLibrary
var days: int = 56
var house: String = "lot.sunflower"
var shop: bool = true
var build: bool = true
var away_allowed: bool = true
var safe_build: bool = false
var diagnosed: int = 0
var unstuck: int = 0


func _init() -> void:
	var seeds: Array = [11, 22, 33]
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = Array(arg.substr(8).split(",")).map(func(s: String) -> int: return s.to_int())
		elif arg.begins_with("--days="):
			days = arg.substr(7).to_int()
		elif arg.begins_with("--house="):
			house = arg.substr(8)
		elif arg == "--seguro":
			safe_build = true
		elif arg == "--noaway":
			away_allowed = false
		elif arg == "--nobuild":
			build = false
		elif arg == "--noshop":
			shop = false
	library = ContentLibrary.new()
	library.load_all()
	for seed_value: int in seeds:
		_run(seed_value)
	quit(0)


func _family(seed_value: int) -> Dictionary:
	var draft := FamilyDraft.new(library, seed_value)
	draft.add_random()
	draft.add_random()
	draft.add_random()
	for i: int in 4:
		draft.set_age(i, ["adult", "young", "teen", "child"][i])
	draft.set_relation(0, 1, "couple")
	draft.set_relation(0, 2, "parent")
	draft.set_relation(0, 3, "parent")
	draft.set_relation(2, 3, "sibling")
	draft.add_pet("dog")
	draft.add_pet("cat")
	var errors: Array[String] = draft.errors()
	if not errors.is_empty():
		print("PROBLEMA rascunho: ", errors)
	return draft.spec


func _place(sim: WorldSim, id: String) -> int:
	var size: Vector2i = sim.lot.grid.size
	for y: int in range(3, size.y - 2):
		for x: int in range(3, size.x - 2):
			if sim.editor.check_place(id, Vector2i(x, y), 0).is_empty() \
					and not sim.path_grid.find_path(sim.visitors.entry(), Vector2i(x, y)).is_empty() \
					and not sim.lot.objects.values().any(func(o: ObjectState) -> bool: return o.cell == Vector2i(x, y)):
				var error: String = sim.editor.buy(id, Vector2i(x, y), 0)
				return sim.lot.find_object(id).uid if error.is_empty() else 0
	return 0


## Por que alguém está há 4 h sem banho: o que há na casa e o que ele está fazendo.
func _why_dirty(sim: WorldSim, who: ResidentState) -> void:
	var info: Array = []
	for state: ObjectState in sim.lot.objects.values():
		for id: String in library.objects[state.def_id].interactions:
			if library.interactions[id].per_minute.get("need.hygiene", 0.0) > 0.0:
				var def: InteractionDef = library.interactions[id]
				info.append("%s %s recusa='%s' pontos=%.1f" % [id, state.cell, sim.refusal(who, def, state.uid),
						sim.autonomy.score(who, state, def)])
	print("  [sujo 4h] %s (%s) dia %d min %d lote %s fila=%s autonomia=%d %s" % [who.name, who.age, sim.day(), sim.minute % 1440,
			sim.town.active_id, who.queue.map(func(a: SimAction) -> String: return "%s:%d" % [a.interaction_id, a.phase]),
			sim.autonomy_level, info])


func _diagnose(sim: WorldSim, who: ResidentState, here: Vector2i) -> void:
	var entry: Vector2i = sim.visitors.entry()
	var culprits: Array = []
	for state: ObjectState in sim.lot.objects.values().duplicate():
		if not state.blocks:
			continue
		sim.lot.remove_object(state.uid)
		sim.lot_changed([])
		if not sim.path_grid.find_path(here, entry).is_empty():
			culprits.append("%s %s" % [state.def_id, state.cell])
		sim.lot.place_object(library.objects[state.def_id], state.uid, state.cell, state.rotation)
		sim.lot_changed([])
	var reach: int = 0
	for y: int in sim.lot.grid.size.y:
		for x: int in sim.lot.grid.size.x:
			if not sim.path_grid.find_path(here, Vector2i(x, y)).is_empty():
				reach += 1
	print("  [isolado] dia %d min %d %s em %s; entrada %s andável=%s; alcança %d células; festa=%s; tirar um destes libera: %s" % [
			sim.day(), sim.minute % 1440, who.name, here, entry, sim.path_grid.is_walkable(entry), reach, sim.parties.running(), culprits])


## A obra deixou alguém ou um móvel essencial sem caminho desde a entrada?
func _cut_off(sim: WorldSim) -> bool:
	var entry: Vector2i = sim.visitors.entry()
	for who: ResidentState in sim.household_members():
		if who.off_lot.is_empty() and sim.path_grid.find_path(WorldSim.cell_of(who.position), entry).is_empty() \
				and WorldSim.cell_of(who.position) != entry:
			return true
	for state: ObjectState in sim.lot.objects.values():
		var def: ObjectDef = library.objects[state.def_id]
		if def.slots.is_empty() and not def.tags.any(func(t: String) -> bool: return t.begins_with("pet_")):
			continue
		var cells: Array[Vector2i] = []
		if def.blocks:
			cells = sim.path_grid.approach_cells(state)
		else:
			cells = [state.cell]
		if not cells.any(func(c: Vector2i) -> bool: return c == entry or not sim.path_grid.find_path(entry, c).is_empty()):
			return true
	for id: String in ["obj.fridge.basic", "obj.fridge.good"]:
		if sim.lot.find_object(id) != null:
			return false
	return true


func _run(seed_value: int) -> void:
	var sim := WorldSim.new(library)
	var errors: Array[String] = sim.new_world(seed_value, house, _family(seed_value))
	if not errors.is_empty():
		print("PROBLEMA new_world: ", errors)
	if shop:
		sim.funds += 6000
		for id: String in ["obj.pet.bowl", "obj.pet.bed", "obj.pet.litter", "obj.pet.ball", "obj.pet.scratcher"]:
			if _place(sim, id) == 0:
				print("PROBLEMA não coube ", id)
	var careers: Array = library.careers.keys()
	var k: int = 0
	for who: ResidentState in sim.household_members():
		if sim.work.can_work(who):
			sim.work.hire(who, str(careers[(seed_value + k) % careers.size()]))
			k += 1
	diagnosed = 0
	var notes: Dictionary[String, int] = {}
	var zero: Dictionary[String, int] = {}
	var worst: Dictionary[String, int] = {}
	var minutes_zero: Dictionary[String, int] = {}
	var head: Dictionary[int, Array] = {}
	var still: Dictionary[int, Array] = {}
	var problems: Dictionary[String, int] = {}
	var parties: Dictionary[String, int] = {}
	var medals: Array[int] = [0]
	var finished: Array[int] = [0]
	var trips: int = 0
	var builds: int = 0
	var reloads: int = 0
	var day_times: Array[float] = []
	var max_tick: float = 0.0
	var sizes: Array[int] = []
	var connect_world := func(world: WorldSim) -> void:
		world.notified.connect(func(t: String) -> void:
			for word: String in ["não aguentou", "Ops!", "emburrou", "bagunça", "não vai poder", "Medalha", "medalha", "mico", "Bronze", "Prata", "Ouro"]:
				if word in t:
					notes[word] = notes.get(word, 0) + 1)
		world.action_finished.connect(func(_u: int, _i: String, _d: bool) -> void: finished[0] += 1)
	connect_world.call(sim)
	var day_usec: int = 0
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var total: int = days * 1440
	for step: int in total:
		var minute_of_day: int = (sim.minute + 1) % 1440
		var day: int = sim.day()
		var t0: int = Time.get_ticks_usec()
		sim.tick(sim.minute + 1)
		var spent: int = Time.get_ticks_usec() - t0
		day_usec += spent
		max_tick = maxf(max_tick, spent / 1000.0)
		# --- festas
		if minute_of_day == 1110 and day % 3 == 1 and sim.town.at_home():
			var events: Array = sim.parties.rules()["events"]
			var data: Dictionary = events[random.randi_range(0, events.size() - 1)]
			var host: ResidentState = null
			for who: ResidentState in sim.household_members():
				if who.age in (data["host_ages"] as Array) and who.off_lot.is_empty():
					host = who
					break
			if host != null:
				var guests: Array = []
				var partner: int = sim.relations.partner_of(host.uid)
				if (data.has("needs_partner") or bool(data.get("romantic", false))) and partner != 0:
					guests.append(partner)
				else:
					for who: ResidentState in sim.parties.invitable(host.uid):
						if guests.size() < mini(4, int(data.get("max_guests", 8))):
							guests.append(who.uid)
				var venues: Array = data["venues"]
				sim.funds += int(data["cost"])
				var reason: String = sim.parties.organize(str(data["id"]), host.uid, guests, 0, str(venues[random.randi_range(0, venues.size() - 1)]) if away_allowed else "home")
				var key: String = "%s %s" % [data["id"], "ok" if reason.is_empty() else reason]
				parties[key] = parties.get(key, 0) + 1
		# --- viagens
		if away_allowed and minute_of_day == 600 and day % 4 == 2 and sim.town.at_home() and not sim.parties.running():
			var going: Array = sim.town.travelers_available().map(func(w: ResidentState) -> int: return w.uid)
			var places: Array = sim.town.slot_ids().filter(func(s: String) -> bool: return str(sim.town.kind(s)) != "house")
			if not going.is_empty() and not places.is_empty():
				var slot: String = places[random.randi_range(0, places.size() - 1)]
				var reason: String = sim.town.travel(going, slot)
				if reason.is_empty():
					trips += 1
				else:
					problems["viagem: " + reason] = problems.get("viagem: " + reason, 0) + 1
		if minute_of_day == 900 and not sim.town.at_home():
			var reason: String = sim.town.travel(sim.town.travelers_available().map(func(w: ResidentState) -> int: return w.uid), sim.town.home_id)
			if not reason.is_empty():
				problems["voltar: " + reason] = problems.get("voltar: " + reason, 0) + 1
				print("  [preso fora] dia %d %s lote %s: %s" % [day, reason, sim.town.active_id, sim.household_members().map(
						func(w: ResidentState) -> String: return "%s off='%s' volta=%d leaving='%s' min=%d" % [w.name, w.off_lot, w.away_until, w.leaving, sim.minute])])
				# Contorno do BUG-004 (só no teste) para o soak seguir.
				for w: ResidentState in sim.household_members():
					if w.off_lot == Neighborhood.STAY:
						w.off_lot = ""
				sim.town.go_home()
				unstuck += 1
		# --- obra com o jogo andando
		if build and minute_of_day % 377 == 0 and sim.town.at_home():
			builds += 1
			var size: Vector2i = sim.lot.grid.size
			var cell := Vector2i(random.randi_range(1, size.x - 5), random.randi_range(1, size.y - 5))
			match random.randi_range(0, 5):
				0:
					if sim.funds > 500:
						sim.editor.build_room(cell, cell + Vector2i(3, 3), "floor.wood")
						sim.editor.add_opening(LotEdges.between(cell + Vector2i(1, 2), cell + Vector2i(1, 3)), "opening.door_wood")
				1:
					var edges: Array = sim.lot.walls.keys()
					var one: Array[Vector3i] = [edges[random.randi_range(0, edges.size() - 1)]]
					sim.editor.erase_walls(one)
				2:
					var uids: Array = sim.lot.objects.keys()
					var uid: int = uids[random.randi_range(0, uids.size() - 1)]
					if not sim.object_in_use(uid):
						var state: ObjectState = sim.lot.objects[uid]
						sim.editor.move(uid, state.cell + Vector2i(random.randi_range(-1, 1), random.randi_range(-1, 1)), state.rotation)
				3:
					var uids: Array = sim.lot.objects.keys()
					var uid: int = uids[random.randi_range(0, uids.size() - 1)]
					if not sim.object_in_use(uid):
						sim.editor.sell(uid)
						sim.editor.undo()
				4:
					sim.editor.undo()
				5:
					sim.editor.build_walls(cell, cell + Vector2i(random.randi_range(1, 4), 0))
			while safe_build and sim.editor.can_undo() and _cut_off(sim):
				sim.editor.undo()
		# --- vigia
		for who: ResidentState in sim.household_members():
			var away: bool = not who.off_lot.is_empty()
			for id: String in who.needs:
				var key: String = "%s/%s" % [who.name, id.trim_prefix("need.")]
				if who.needs[id] < 0.0 or who.needs[id] > 100.0:
					problems["fora de 0-100 " + key] = 1
				zero[key] = zero.get(key, 0) + 1 if who.needs[id] <= 0.0 and not away else 0
				worst[key] = maxi(worst.get(key, 0), zero[key])
				if who.needs[id] <= 0.0 and not away:
					minutes_zero[id] = minutes_zero.get(id, 0) + 1
				if zero[key] == 240 and id == "need.hygiene":
					_why_dirty(sim, who)
			var action: SimAction = who.current()
			if action != null:
				var entry: Array = head.get(who.uid, [0, 0])
				entry = [action.uid, int(entry[1]) + 1] if entry[0] == action.uid else [action.uid, 1]
				head[who.uid] = entry
				var limit: int = library.interactions[action.interaction_id].max_minutes + 62
				if entry[1] == limit + 1 and not away:
					problems["ação presa %s (dia %d)" % [action.interaction_id, day]] = problems.get("ação presa %s (dia %d)" % [action.interaction_id, day], 0) + 1
			if away:
				var entry: Array = still.get(who.uid, [0, 0])
				entry = ["fora", int(entry[1]) + 1] if str(entry[0]) == "fora" else ["fora", 1]
				still[who.uid] = entry
				if entry[1] == 1441:
					problems["%s fora mais de 24h (%s, dia %d)" % [who.name, who.off_lot, day]] = 1
			else:
				still.erase(who.uid)
				var here: Vector2i = WorldSim.cell_of(who.position)
				if minute_of_day % 60 == 0 and action == null and sim.path_grid.find_path(here, sim.visitors.entry()).is_empty():
					var key: String = "%s sem caminho até a entrada (célula %s, andável %s)" % [who.name, here, sim.path_grid.is_walkable(here)]
					problems[key] = problems.get(key, 0) + 1
					if diagnosed < 4:
						diagnosed += 1
						_diagnose(sim, who, here)
				if not away and minute_of_day % 60 == 0 and not sim.path_grid.is_walkable(here) and action == null:
					var key: String = "%s parado em célula não andável %s" % [who.name, here]
					problems[key] = problems.get(key, 0) + 1
		for pet: PetState in sim.pets.pets.values():
			for need: String in pet.needs:
				var key: String = "pet %s/%s" % [pet.name, need]
				zero[key] = zero.get(key, 0) + 1 if pet.needs[need] <= 0.0 else 0
				worst[key] = maxi(worst.get(key, 0), zero[key])
				if zero[key] == 600 and need == "hunger":
					var bowls: Array = sim.lot.objects.values().filter(func(o: ObjectState) -> bool: return o.def_id == "obj.pet.bowl")
					var info: Array = []
					for b: ObjectState in bowls:
						info.append("pote %s caminho=%d" % [b.cell, sim.path_grid.find_path(WorldSim.cell_of(pet.position), b.cell).size()])
					print("  [pet com fome 10h] %s dia %d em %s recurso=%s alvo=%d fora=%s em casa=%s ƒ %d %s" % [pet.name, day,
							WorldSim.cell_of(pet.position), str(pet.resource), pet.target_uid, pet.away, sim.town.at_home(), sim.funds, info])
		# --- fim do dia
		if (step + 1) % 1440 == 0:
			day_times.append(day_usec / 1440.0 / 1000.0)
			day_usec = 0
			var text: String = JSON.stringify(sim.to_dict(), "\t", false, true)
			sizes.append(text.length())
			if (step + 1) % (1440 * 5) == 0:
				var copy := WorldSim.new(library)
				copy.new_world(1)
				var load_errors: Array[String] = copy.load_dict(JSON.parse_string(text))
				if not load_errors.is_empty():
					problems["load: " + "; ".join(load_errors)] = 1
				else:
					var again: String = JSON.stringify(copy.to_dict(), "\t", false, true)
					if again != text:
						problems["save/load não idêntico (dia %d)" % day] = 1
					sim = copy
					connect_world.call(sim)
					reloads += 1
	print("\n=== semente %d, %s, %d dias, compras de pet=%s ===" % [seed_value, house, days, shop])
	print("ações concluídas %d; viagens %d; obras %d; recargas %d; festas %s" % [finished[0], trips, builds, reloads, parties])
	print("avisos: ", notes, "; destravamentos forçados (BUG-004): ", unstuck)
	unstuck = 0
	print("problemas: ", problems)
	var bad: Array[String] = []
	for key: String in worst:
		if worst[key] > 120:
			bad.append("%s %.1f h" % [key, worst[key] / 60.0])
	print("necessidade em zero por mais de 2 h seguidas: ", bad)
	print("minutos-pessoa em zero: ", minutes_zero)
	print("tick médio (ms) primeiro dia %.3f, último %.3f, pior dia %.3f; pior tick %.1f ms" % [day_times[0], day_times[-1], day_times.max(), max_tick])
	print("save (KB) dia 1 %d, meio %d, fim %d, máx %d" % [sizes[0] / 1024, sizes[sizes.size() / 2] / 1024, sizes[-1] / 1024, sizes.max() / 1024])
	var data: Dictionary = sim.to_dict()
	var parts: Array[String] = []
	for key: String in data:
		parts.append("%s=%d" % [key, JSON.stringify(data[key]).length()])
	print("partes do save (bytes): ", parts)
	print("fim: dia %d, ƒ %d, %d moradores, idades %s, %d objetos, %d paredes" % [sim.day(), sim.funds, sim.household_members().size(),
			sim.household_members().map(func(w: ResidentState) -> String: return w.age), sim.lot.objects.size(), sim.lot.walls.size()])
