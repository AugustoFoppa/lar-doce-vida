extends GdUnitTestSuite
## G1: desafio "Do Zero ao Topo", bicos, vendas, colheita e save.

const Fixture := preload("res://tests/sim/sim_fixture.gd")


static func family(count: int = 2) -> Dictionary:
	var members: Array = []
	for i: int in count:
		members.append({"name": ["Ana", "Bia", "Caio", "Duda"][i], "age": "young", "gender": "f", "traits": [], "aspiration": ""})
	return {"family_name": "Teste", "members": members, "relations": []}


static func zero(seed_value: int = 3, count: int = 2) -> WorldSim:
	var sim := WorldSim.new(Fixture.library())
	sim.new_world(seed_value, "", family(count), "ch.zero")
	return sim


func _who(sim: WorldSim) -> ResidentState:
	return sim.household_members()[0]


func _kit_uid(sim: WorldSim, id: String) -> int:
	return sim.lot.find_object(id).uid


func test_starts_broke_with_camping_kit() -> void:
	var sim: WorldSim = zero()
	assert_str(sim.challenge.id).is_equal("ch.zero")
	assert_int(sim.funds).is_equal(0)
	assert_str(sim.lot.def_id).is_equal("lot.empty")
	for id: String in ["tent", "latrine", "shower", "cooler", "stump", "veg"]:
		assert_object(sim.lot.find_object("obj.camp." + id)).override_failure_message(id).is_not_null()


func test_kit_is_worth_nothing_and_does_not_count() -> void:
	var sim: WorldSim = zero()
	assert_int(sim.challenge.measure({"type": "own", "interaction": "int.bed.sleep", "count": 1}).x).is_equal(0)
	assert_int(sim.challenge.built_value(sim.lot)).is_equal(0)
	assert_str(sim.editor.sell(_kit_uid(sim, "obj.camp.tent"))).is_empty()
	assert_int(sim.funds).is_equal(0)


func test_only_first_three_catches_pay() -> void:
	var sim: WorldSim = zero()
	var who: ResidentState = _who(sim)
	var action := SimAction.new()
	action.elapsed = 20
	var def: InteractionDef = sim.library.interactions["int.lake.fish"]
	for i: int in 3:
		var before: int = sim.funds
		sim.challenge.on_action(who, action, def)
		assert_int(sim.funds - before).is_between(10, 24)
	var total: int = sim.funds
	sim.challenge.on_action(who, action, def)
	assert_int(sim.funds).is_equal(total)
	# Ação curta não vende.
	action.elapsed = 10
	sim.challenge.on_action(sim.household_members()[1], action, def)
	assert_int(sim.funds).is_equal(total)


func test_one_day_of_gig_fishing_and_harvest() -> void:
	var sim: WorldSim = zero()
	var who: ResidentState = _who(sim)
	var offered: Array[String] = sim.gigs.offers().filter(func(id: String) -> bool: return sim.gigs.refusal(who, id).is_empty())
	assert_array(offered).is_not_empty()
	assert_str(sim.gigs.accept(who.uid, offered[0])).is_empty()
	assert_str(sim.gigs.refusal(who, offered[0])).is_not_empty()
	Fixture.run(sim, 8 * 60)
	assert_str(who.off_lot).is_empty()
	var gig_money: int = sim.funds
	assert_int(gig_money).is_between(40, 100)
	var action := SimAction.new()
	action.elapsed = 30
	for i: int in 3:
		sim.challenge.on_action(who, action, sim.library.interactions["int.lake.fish"])
	action.target_uid = _kit_uid(sim, "obj.camp.veg")
	sim.village.on_action(who, action, sim.library.interactions["int.garden"])
	assert_int(sim.funds).is_between(80, 200)


func test_same_seed_offers_same_gigs() -> void:
	assert_array(zero(9).gigs.offers()).is_equal(zero(9).gigs.offers())
	assert_int(zero(9).gigs.offers().size()).is_equal(3)


func test_rules_block_job_move_and_babies() -> void:
	var sim: WorldSim = zero()
	var who: ResidentState = _who(sim)
	assert_str(sim.refusal(who, sim.library.interactions["int.phone.job"], 0)).contains("emprego")
	assert_str(sim.town.move_refusal("lot.sunflower")).contains("mudar")
	assert_str(sim.challenge.babies_refusal()).is_not_empty()
	assert_bool(sim.challenge.bills_suspended()).is_true()
	var spec: Dictionary = family(3)
	assert_str(ChallengeService.household_refusal(sim.library.challenges["ch.zero"], spec)).is_not_empty()


func test_stages_advance_and_pay_once() -> void:
	var sim: WorldSim = zero()
	sim.funds = 5000
	assert_str(sim.editor.buy("obj.bed.single", Vector2i(15, 14), 0)).is_empty()
	assert_int(sim.challenge.stage).is_equal(0)
	var before: int = sim.funds
	assert_str(sim.editor.buy("obj.toilet.basic", Vector2i(20, 14), 0)).is_empty()
	assert_int(sim.challenge.stage).is_equal(1)
	assert_int(sim.funds).is_equal(before - 300 + 150)
	sim.challenge.check()
	assert_int(sim.funds).is_equal(before - 300 + 150)
	# Vender depois não desfaz a meta.
	sim.editor.sell(sim.lot.find_object("obj.bed.single").uid)
	assert_int(sim.challenge.stage).is_equal(1)


func test_medal_depends_on_days() -> void:
	for expected: Array in [[0, 3], [30, 2], [60, 1]]:
		var sim: WorldSim = zero()
		sim.minute += int(expected[0]) * SimClock.MINUTES_PER_DAY
		sim.challenge.stage = 2
		sim.challenge.done = ["2:0", "2:1", "2:2"]
		sim.challenge.check()
		assert_int(sim.challenge.medal).is_equal(int(expected[1]))
		assert_object(sim.lot.find_object("obj.reward.first_brick")).is_not_null()
		assert_str(sim.editor.sell(sim.lot.find_object("obj.reward.first_brick").uid)).contains("lembrança")


func test_save_keeps_challenge_and_old_saves_are_free_play() -> void:
	var sim: WorldSim = zero()
	sim.challenge.stage = 1
	sim.challenge.done = ["0:0", "0:1"]
	var text: String = JSON.stringify(sim.to_dict())
	var other := WorldSim.new(sim.library)
	assert_array(other.load_dict(JSON.parse_string(text) as Dictionary)).is_empty()
	assert_str(other.challenge.id).is_equal("ch.zero")
	assert_int(other.challenge.stage).is_equal(1)
	var old: Dictionary = JSON.parse_string(text)
	old.erase("challenge")
	old.erase("gigs")
	assert_array(other.load_dict(old)).is_empty()
	assert_bool(other.challenge.active()).is_false()


## Uma semana só com o kit: ninguém passa mais de 3 h com necessidade zerada.
func test_a_week_on_the_camping_kit() -> void:
	var sim: WorldSim = zero(21)
	var streak: Dictionary = {}
	var worst: Dictionary = {}
	for minute: int in 7 * SimClock.MINUTES_PER_DAY:
		sim.tick(sim.minute + 1)
		for who: ResidentState in sim.household_members():
			for id: String in who.needs:
				var key: String = who.name + " " + id
				streak[key] = int(streak.get(key, 0)) + 1 if who.needs[id] <= 0.0 else 0
				worst[key] = maxi(int(worst.get(key, 0)), int(streak[key]))
	for key: String in worst:
		assert_int(int(worst[key])).override_failure_message("%s zerado por %d min" % [key, worst[key]]).is_less_equal(180)


# --- G3: os outros desafios ------------------------------------------------------

## Força todas as metas do desafio e devolve a medalha.
func _fulfil(sim: WorldSim) -> void:
	var who: ResidentState = _who(sim)
	for goal: Variant in sim.challenge.stages()[0]["goals"] as Array:
		var data: Dictionary = goal
		match str(data["type"]):
			"skill":
				sim.skills.add_xp(who, str(data["skill"]), sim.skills.total_for(int(data["level"])))
			"counter":
				who.counters[str(data["counter"])] = int(data["count"])
			"funds":
				sim.funds = int(data["amount"])
			"collection_items":
				for id: String in sim.library.collections:
					for item: String in sim.village.items_of(id):
						if sim.challenge.measure(data).x < int(data["count"]) and str(data.get("collection", "")) in ["", id]:
							sim.village.add(id, item)
			"collections_done":
				for id: String in sim.library.collections.keys().slice(0, int(data["count"])):
					for item: String in sim.village.items_of(id):
						sim.village.add(id, item)
			"parties":
				sim.challenge.add_counter("party_medal_%d" % int(data["medal"]), int(data["count"]))
			"friends":
				for npc: ResidentState in sim.town.npcs().slice(0, int(data["count"])):
					sim.relations.change(who.uid, npc.uid, 50.0, 0.0, sim.minute)
			"pets":
				sim.pets.adopt(PetService.random_spec(sim.library, sim.rng), false)
			"rooms":
				for i: int in int(data["count"]):
					var x: int = 1 + i * 4
					sim.funds += 2000
					sim.editor.build_room(Vector2i(x, 1), Vector2i(x + 3, 4), "floor.wood")
					sim.editor.add_opening(Vector3i(x + 1, 4, LotEdges.HORIZONTAL), "opening.door_wood")
			"grades":
				for child: ResidentState in sim.household_members():
					child.grade = float(data["min"])


func test_every_challenge_can_be_won() -> void:
	var content: ContentLibrary = Fixture.library()
	assert_array(content.errors).is_empty()
	assert_int(content.challenges.size()).is_greater_equal(7)
	for id: String in content.challenges:
		if id == "ch.zero" or str(content.challenges[id]["kind"]) != "life":
			continue
		var spec: Dictionary = family(1)
		if id == "ch.kids":
			spec = family(3)
			spec["members"][1]["age"] = "child"
			spec["members"][2]["age"] = "child"
		assert_str(ChallengeService.household_refusal(content.challenges[id], spec)).override_failure_message(id).is_empty()
		var sim := WorldSim.new(content)
		assert_array(sim.new_world(4, "", spec, id)).is_empty()
		assert_int(sim.funds).is_equal(int(content.challenges[id]["start"]["funds"]))
		sim.challenge.check()
		assert_int(sim.challenge.medal).override_failure_message(id).is_equal(0)
		_fulfil(sim)
		sim.challenge.check()
		assert_int(sim.challenge.medal).override_failure_message(id + " " + str(sim.challenge.done)).is_equal(3)


func test_no_phone_food_rule_shows_reason() -> void:
	var sim := WorldSim.new(Fixture.library())
	sim.new_world(4, "", family(1), "ch.chef")
	var reason: String = sim.refusal(_who(sim), sim.library.interactions["int.phone.food"], 0)
	assert_str(reason).contains("pedir comida")


func test_medal_store_keeps_the_best() -> void:
	var before: String = MedalStore.path
	MedalStore.path = "user://medals_test.json"
	DirAccess.remove_absolute(MedalStore.path)
	MedalStore.record("ch.zero", 2)
	MedalStore.record("ch.zero", 1)
	assert_int(MedalStore.best("ch.zero")).is_equal(2)
	DirAccess.remove_absolute(MedalStore.path)
	MedalStore.path = before
