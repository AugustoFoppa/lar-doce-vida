extends GdUnitTestSuite
## V3: receitas, cozinhar, comer em família, sobras, estrago e louça.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _world(seed_value: int = 3) -> WorldSim:
	var sim: WorldSim = SimFixture.world(seed_value, _content)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	return sim


func _level(who: ResidentState, sim: WorldSim, level: int) -> void:
	who.skills["skill.cooking"] = sim.skills.total_for(level)


func _stove(sim: WorldSim) -> int:
	return SimFixture.object_uid(sim, "obj.stove.basic")


func _platters(sim: WorldSim) -> Array:
	return sim.food.items.values().filter(func(i: Dictionary) -> bool: return i["kind"] == "platter")


func _family(sim: WorldSim, extra: int) -> ResidentState:
	var cook: ResidentState = SimFixture.resident(sim)
	for i: int in extra:
		sim.add_resident("Parente %d" % i, WorldSim.cell_of(cook.position))
	return cook


func test_every_recipe_loads_with_a_price_per_portion() -> void:
	var sim: WorldSim = _world()
	assert_int(_content.recipes.size()).is_equal(52)
	for recipe: RecipeDef in _content.recipes.values():
		assert_int(sim.food.price(recipe, 1)).is_greater(0)
		assert_int(sim.food.price(recipe, recipe.servings)).is_equal(recipe.cost)
		assert_bool(recipe.level >= 1 and recipe.level <= 10).is_true()
	for look: String in RecipeDef.LOOKS:
		assert_bool(_content.recipes.values().any(func(r: RecipeDef) -> bool: return r.look == look)).is_true()


func test_level_locks_and_missing_money_refuse() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	var feijoada: RecipeDef = _content.recipes["recipe.feijoada"]
	assert_bool(sim.food.cook(who.uid, feijoada.id, true, _stove(sim))).is_false()
	_level(who, sim, 6)
	sim.funds = 10
	assert_bool(sim.food.cook(who.uid, feijoada.id, true, _stove(sim))).is_false()
	assert_int(sim.funds).is_equal(10)
	sim.funds = 100
	assert_bool(sim.food.cook(who.uid, feijoada.id, true, _stove(sim))).is_true()


func test_family_cooks_sits_eats_and_keeps_leftovers() -> void:
	var sim: WorldSim = _world()
	var cook: ResidentState = _family(sim, 3)
	_level(cook, sim, 6)
	for who: ResidentState in sim.household_members():
		who.needs["need.hunger"] = 30.0
		who.needs["need.social"] = 40.0
	var funds: int = sim.funds
	assert_bool(sim.food.cook(cook.uid, "recipe.feijoada", true, _stove(sim))).is_true()
	var best: Dictionary = {}
	var seated: int = 0
	for i: int in 400:
		SimFixture.run(sim, 1)
		var now: int = 0
		for who: ResidentState in sim.household_members():
			best[who.uid] = maxf(best.get(who.uid, 0.0), who.needs["need.hunger"])
			var action: SimAction = who.current()
			if action != null and action.interaction_id == FoodService.EAT and action.slot_uid != 0:
				now += 1
		seated = maxi(seated, now)
	assert_int(sim.funds).is_equal(funds - 45)
	assert_int(seated).is_greater_equal(1)
	for uid: int in best:
		assert_float(best[uid]).is_greater(80.0)
	var platter: Dictionary = _platters(sim)[0]
	assert_int(int(platter["servings"])).is_between(1, 4)
	assert_bool(platter["fridge"]).is_true()
	assert_bool(sim.food.items.values().any(func(i: Dictionary) -> bool: return i["kind"] == "dishes")).is_true()
	# Sobra da geladeira, no dia seguinte.
	var left: int = int(platter["servings"])
	cook.needs["need.hunger"] = 20.0
	assert_bool(sim.order(cook.uid, "food:eat:%d" % platter["uid"])).is_true()
	SimFixture.run_until_idle(sim, cook)
	assert_float(cook.needs["need.hunger"]).is_greater(60.0)
	assert_bool(sim.food.items.has(int(platter["uid"]))).is_equal(left > 1)


func test_food_spoils_on_time_and_dishes_make_the_room_ugly() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	sim.lot.remove_object(SimFixture.object_uid(sim, "obj.fridge.basic"))
	sim.lot_changed([])
	var uid: int = sim.food.add_platter(_content.recipes["recipe.canja"], 4, 3, _stove(sim))
	var item: Dictionary = sim.food.items[uid]
	SimFixture.run(sim, 359)
	assert_bool(sim.food.spoiled(item)).is_false()
	SimFixture.run(sim, 1)
	assert_bool(sim.food.spoiled(item)).is_true()
	who.needs["need.hunger"] = 20.0
	sim.order(who.uid, "food:eat:%d" % uid)
	SimFixture.run_until_idle(sim, who)
	assert_bool(who.buffs.has("buff.sick_food")).is_true()
	assert_float(who.needs["need.hunger"]).is_less(50.0)
	var at: ObjectState = sim.lot.objects[int(item["surface"])]
	assert_int(sim.food.ambience_penalty(sim.rooms().room_at(at.cell))).is_greater_equal(1)
	assert_bool(sim.order(who.uid, "food:trash:%d" % uid)).is_true()
	SimFixture.run_until_idle(sim, who)
	assert_bool(sim.food.items.has(uid)).is_false()
	for dirty: Dictionary in sim.food.items.values():
		sim.order(who.uid, "food:wash:%d" % dirty["uid"])
	SimFixture.run_until_idle(sim, who)
	assert_bool(sim.food.items.is_empty()).is_true()


func test_quality_follows_level_and_stove_with_a_fixed_seed() -> void:
	var results: Array = []
	for level: int in [0, 9]:
		var sim: WorldSim = _world(7)
		var who: ResidentState = SimFixture.resident(sim)
		_level(who, sim, level)
		who.needs["need.hunger"] = 90.0
		var total: int = 0
		for i: int in 8:
			sim.funds = 100
			sim.food.cook(who.uid, "recipe.pao_com_manteiga", false, _stove(sim))
			SimFixture.run_until_idle(sim, who)
		for platter: Dictionary in _platters(sim):
			total += int(platter["quality"])
		results.append(float(total) / maxi(_platters(sim).size(), 1))
	assert_float(results[1]).is_equal(5.0)
	assert_float(results[0]).is_between(2.0, 4.0)


func test_save_keeps_the_food() -> void:
	var sim: WorldSim = _world()
	sim.food.add_platter(_content.recipes["recipe.lasanha"], 6, 4, _stove(sim))
	var copy: WorldSim = _world(9)
	assert_array(copy.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())))).is_empty()
	assert_str(JSON.stringify(copy.food.to_dict())).is_equal(JSON.stringify(sim.food.to_dict()))


func test_nobody_starves_in_two_weeks_with_money() -> void:
	var sim: WorldSim = SimFixture.world(5, _content)
	_family(sim, 3)
	sim.funds = 20000
	var starving: Dictionary = {}
	var worst: int = 0
	var cooked: int = 0
	sim.action_finished.connect(func(_uid: int, id: String, done: bool) -> void:
			if done and id == FoodService.COOK:
				cooked += 1)
	for i: int in 14 * 24 * 60:
		sim.tick(sim.minute + 1)
		for who: ResidentState in sim.household_members():
			starving[who.uid] = starving.get(who.uid, 0) + 1 if who.needs["need.hunger"] <= 0.0 else 0
			worst = maxi(worst, starving[who.uid])
	assert_int(worst).is_less(120)
	assert_int(sim.food.items.size()).is_less(30)
	SimFixture.disconnect_all(sim)
