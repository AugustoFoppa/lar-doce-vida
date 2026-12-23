extends GdUnitTestSuite
## V6: carreiras, habilidades, conversas novas, coleções, quebras, rotina,
## lugares, sons e emoções.

const Fixture := preload("res://tests/sim/sim_fixture.gd")


func _world() -> WorldSim:
	SimWorld.new_world(5)
	return SimWorld.sim


func test_careers_skills_and_socials_load() -> void:
	assert_int(ContentDB.library.careers.size()).is_equal(10)
	assert_int(ContentDB.library.skills.size()).is_equal(8)
	assert_int(ContentDB.library.socials.size()).is_equal(21)
	var sim: WorldSim = _world()
	var who: ResidentState = sim.household_members()[0]
	for career: CareerDef in ContentDB.library.careers.values():
		sim.work.hire(who, career.id)
		assert_str(who.career).is_equal(career.id)
		assert_str(sim.work.title(who)).is_equal(career.titles[0])
	for id: String in ContentDB.library.skills:
		sim.skills.add_xp(who, id, sim.skills.total_for(3))
		assert_int(sim.skills.level_of(who, id)).is_equal(3)


func test_every_new_social_can_be_reached() -> void:
	var sim: WorldSim = _world()
	var people: Array[ResidentState] = sim.household_members()
	var a: ResidentState = people[0]
	var b: ResidentState = people[1] if people.size() > 1 else sim.add_resident("Bia", Vector2i(8, 8))
	a.age = "adult"
	b.age = "adult"
	sim.relations = Relationships.new()
	sim.funds = 500
	sim.relations.change(a.uid, b.uid, 80.0, 80.0, 0)
	sim.skills.add_xp(a, "skill.music", sim.skills.total_for(4))
	var errors: Array[String] = []
	var radio := {"def": "obj.radio", "cell": [WorldSim.cell_of(a.position).x + 1, WorldSim.cell_of(a.position).y], "rot": 0}
	for id: String in ["secret", "advice", "highfive", "gift", "story", "tickle", "serenade"]:
		assert_str(sim.social.refusal(a, b, ContentDB.library.socials["int.social." + id])).override_failure_message(id).is_empty()
	assert_str(sim.social.refusal(a, b, ContentDB.library.socials["int.social.comfort"])).is_not_empty()
	b.emotion = "sad"
	assert_str(sim.social.refusal(a, b, ContentDB.library.socials["int.social.comfort"])).is_empty()
	sim.relations.set_bond(a.uid, b.uid, "dating")
	assert_str(sim.social.refusal(a, b, ContentDB.library.socials["int.social.hands"])).is_empty()
	var uid: int = sim.new_uid()
	var state := ObjectState.new()
	state.uid = uid
	state.def_id = str(radio["def"])
	state.cell = WorldSim.cell_of(a.position)
	sim.lot.objects[uid] = state
	assert_str(sim.social.refusal(a, b, ContentDB.library.socials["int.social.dance"])).is_empty()
	assert_array(errors).is_empty()
	var before: int = sim.funds
	sim.social.apply(a, b, ContentDB.library.socials["int.social.gift"], true)
	assert_int(sim.funds).is_equal(before - 30)


func test_collections_complete_pay_and_unlock() -> void:
	var sim: WorldSim = _world()
	for id: String in ContentDB.library.collections:
		var reward: String = str(ContentDB.library.collections[id]["reward"])
		assert_str(ContentDB.object(reward).unlock).is_equal(id)
		assert_bool(sim.unlocked(id)).is_false()
		var before: int = sim.funds
		for item: String in sim.village.items_of(id):
			assert_bool(sim.village.add(id, item)).is_true()
		assert_int(sim.funds).is_equal(before + 500)
		assert_bool(sim.unlocked(id)).is_true()


func test_collections_and_breakage_survive_save() -> void:
	var sim: WorldSim = _world()
	sim.village.add("col.shells", "Búzio")
	var uid: int = sim.lot.objects.keys()[0]
	sim.village.broken[str(uid)] = true
	var data: Variant = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var other := WorldSim.new(ContentDB.library)
	assert_array(other.load_dict(data as Dictionary)).is_empty()
	assert_array(other.village.found_of("col.shells")).contains(["Búzio"])
	assert_bool(other.village.is_broken(uid)).is_true()


func test_broken_object_is_refused_until_fixed() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = sim.household_members()[0]
	var fridge: int = 0
	for state: ObjectState in sim.lot.objects.values():
		if state.def_id.begins_with("obj.tv"):
			fridge = state.uid
	assert_int(fridge).is_greater(0)
	sim.village.broken[str(fridge)] = true
	var watch: InteractionDef = ContentDB.library.interactions["int.tv.watch"]
	assert_str(sim.refusal(who, watch, fridge)).contains("Quebrado")
	assert_array(sim.menu_for(who.uid, fridge).map(func(o: Dictionary) -> String: return o["id"])).contains(["int.fix"])
	sim.autonomy_level = WorldSim.Autonomy.OFF
	assert_bool(sim.order(who.uid, "int.fix", fridge)).is_true()
	for i: int in 120:
		sim.tick(sim.minute + 1)
		if not sim.village.is_broken(fridge):
			break
	assert_bool(sim.village.is_broken(fridge)).is_false()


func test_every_neighbor_has_a_routine_and_places_exist() -> void:
	var sim: WorldSim = _world()
	assert_int(sim.town.npcs().size()).is_equal(8)
	for npc: ResidentState in sim.town.npcs():
		for hour: int in 24:
			var place: String = sim.village.place_of(npc, hour)
			assert_bool(place in ["home", "work"] or sim.town.lots.has(place)).override_failure_message(place).is_true()


## Em todo lugar novo, cada móvel com uso é alcançável a partir da entrada.
func test_new_places_are_usable() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = sim.household_members()[0]
	who.age = "adult"
	for slot: String in ["lot.library", "lot.gym", "lot.fair", "lot.lake", "lot.park"]:
		assert_str(sim.town.travel([who.uid], slot) if sim.town.active_id != slot else "").is_empty()
		for state: ObjectState in sim.lot.objects.values():
			var def: ObjectDef = ContentDB.object(state.def_id)
			if def.interactions.is_empty():
				continue
			var reachable: bool = def.interactions.any(func(id: String) -> bool:
					return sim.runner.destination(who, state, ContentDB.library.interactions[id]).x >= 0)
			assert_bool(reachable).override_failure_message("%s: %s %s" % [slot, state.def_id, state.cell]).is_true()


func test_market_saturday_and_junina() -> void:
	var sim: WorldSim = _world()
	sim.minute = 5 * SimClock.MINUTES_PER_DAY + 600
	assert_bool(sim.village.is_market_day()).is_true()
	assert_float(sim.village.price_factor()).is_less(1.0)
	var days: Array = range(28).filter(func(d: int) -> bool: return str(sim.climate.holiday(d).get("id", "")) == "junina")
	assert_array(days).is_not_empty()


func test_every_sound_and_station_has_a_file() -> void:
	var audio: Dictionary = ContentDB.config("config.audio")
	assert_int((audio["files"] as Array).size()).is_greater_equal(20)
	for id: String in audio["files"]:
		assert_bool(ResourceLoader.exists(AudioManager.FOLDER % id)).override_failure_message(id).is_true()
	for station: String in ["menu", "day", "night", "party"]:
		var stream: AudioStreamWAV = AudioManager.stream_of(station)
		assert_float(stream.get_length()).is_between(60.0, 95.0)
		assert_int(stream.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)


func test_emotions_have_faces_and_thoughts_follow_needs() -> void:
	var emotions: Dictionary = ContentDB.config("config.mood")["emotions"]
	for buff: BuffDef in ContentDB.library.buffs.values():
		assert_bool(emotions.has(buff.emotion)).override_failure_message(buff.emotion).is_true()
	for id: String in ["tired", "in_love", "sad", "happy"]:
		assert_bool((emotions[id] as Dictionary).has("face")).is_true()
	var sim: WorldSim = _world()
	var who: ResidentState = sim.household_members()[0]
	who.needs["need.hunger"] = 5.0
	assert_str(ResidentView.thought_icon(who, ContentDB.library, 0)).is_equal("need.hunger")


## Quatro moradores e os oito vizinhos por 28 dias: ninguém fica preso.
func test_four_weeks_with_neighbors() -> void:
	var sim: WorldSim = _world()
	while sim.household_members().size() < 4:
		sim.add_resident("Morador%d" % sim.household_members().size(), Vector2i(8 + sim.household_members().size(), 9))
	var stuck: Dictionary = {}
	var worst: int = 0
	for i: int in 28 * SimClock.MINUTES_PER_DAY:
		sim.tick(sim.minute + 1)
		if i % 60 != 0:
			continue
		for who: ResidentState in sim.household_members():
			var zero: bool = who.off_lot.is_empty() and (who.needs["need.hunger"] <= 0.0 or who.needs["need.energy"] <= 0.0)
			stuck[who.uid] = int(stuck.get(who.uid, 0)) + 1 if zero else 0
			worst = maxi(worst, int(stuck[who.uid]))
	assert_int(sim.town.npcs().size()).is_equal(8)
	assert_int(worst).is_less(12)
