extends GdUnitTestSuite
## M10: bairro, viagens, mudança, vizinhos e save de todos os lotes.

const PATH := "user://test_saves/town.json"

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func after_test() -> void:
	for file: String in [PATH, PATH + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	GameClock.set_speed(1)


func _family(lot: String = "lot.jasmine", seed_value: int = 11) -> WorldSim:
	var sim := WorldSim.new(_content)
	var members: Array = [{"name": "Ana", "age": "adult", "gender": "f"}, {"name": "Beto", "age": "adult", "gender": "m"},
			{"name": "Caco", "age": "child", "gender": "m"}]
	assert_array(sim.new_world(seed_value, lot, {"family_name": "Teste", "members": members, "relations": []})).is_empty()
	return sim


func _uid(sim: WorldSim, who_name: String) -> int:
	for who: ResidentState in sim.household_members():
		if who.name == who_name:
			return who.uid
	return 0


func _lot_text(lot: LotState) -> String:
	var data: Dictionary = lot.to_dict()
	return var_to_str(data)


func test_every_lot_loads_and_has_eight_neighbors() -> void:
	var sim: WorldSim = _family()
	assert_array(sim.town.slot_ids()).contains_exactly(["lot.jasmine", "lot.sunflower", "lot.empty",
			"lot.neighbor", "lot.park", "lot.cafe", "lot.small", "lot.medium", "lot.studio", "lot.pool", "lot.family",
			"lot.library", "lot.gym", "lot.fair", "lot.lake"])
	assert_int(sim.town.lots.size()).is_equal(15)
	assert_int(sim.town.npcs().size()).is_equal(8)
	var again: WorldSim = _family()
	assert_array(sim.town.npcs().map(func(r: ResidentState) -> String: return r.name)) \
			.is_equal(again.town.npcs().map(func(r: ResidentState) -> String: return r.name))
	# Toda casa à venda vale menos do que custa (senão mudar daria dinheiro).
	for slot: String in ["lot.jasmine", "lot.sunflower", "lot.neighbor", "lot.small", "lot.medium", "lot.studio",
			"lot.pool", "lot.family"]:
		var lot: LotState = sim.town.lots[slot]
		var value: int = sim.economy.build_value(lot) + floori(sim.economy.furniture_value(lot) * 0.8)
		if sim.town.price(slot) > 0:
			assert_int(value).override_failure_message(slot).is_less(sim.town.price(slot))


func test_travel_and_return_keeps_house_funds_and_family() -> void:
	var sim: WorldSim = _family()
	var house: String = _lot_text(sim.town.home_lot())
	var funds: int = sim.funds
	var ana: int = _uid(sim, "Ana")
	var caco: int = _uid(sim, "Caco")
	assert_str(sim.town.travel([caco], "lot.park")).is_equal("Criança não sai sozinha")
	assert_str(sim.town.travel([ana, caco], "lot.park")).is_empty()
	assert_str(sim.lot.def_id).is_equal("lot.park")
	assert_bool(sim.town.at_home()).is_false()
	assert_str(sim.residents[_uid(sim, "Beto")].off_lot).is_equal(Neighborhood.STAY)
	var locals: Array = sim.residents.values().filter(func(r: ResidentState) -> bool: return r.visit == ResidentState.VISIT_LOCAL)
	assert_int(locals.size()).is_between(2, 5)
	assert_int(sim.household_members().size()).is_equal(3)
	SimFixture.run(sim, 600)
	var beto: ResidentState = sim.residents[_uid(sim, "Beto")]
	for id: String in beto.needs:
		assert_float(beto.needs[id]).is_between(40.0, 90.0)
	assert_str(sim.editor.buy("obj.chess", Vector2i(3, 3), 0)).is_equal(LotEditor.AWAY)
	assert_str(sim.town.go_home()).is_empty()
	assert_bool(sim.town.at_home()).is_true()
	assert_str(_lot_text(sim.town.home_lot())).is_equal(house)
	assert_int(sim.funds).is_equal(funds)
	assert_int(sim.household_members().size()).is_equal(3)
	assert_int(sim.residents.size()).is_equal(3)
	assert_bool(sim.household_members().all(func(r: ResidentState) -> bool: return r.off_lot.is_empty())).is_true()


func test_cafe_charges_the_family_and_npcs_do_not_spend() -> void:
	var sim: WorldSim = _family()
	var ana: int = _uid(sim, "Ana")
	sim.town.travel([ana], "lot.cafe")
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var funds: int = sim.funds
	var counter: int = sim.lot.find_object("obj.cafe.counter").uid
	sim.residents[ana].needs["need.hunger"] = 40.0
	assert_bool(sim.order(ana, "int.cafe.cake", counter)).is_true()
	SimFixture.run_until_idle(sim, sim.residents[ana])
	assert_int(sim.funds).is_equal(funds - 12)
	assert_float(sim.residents[ana].needs["need.hunger"]).is_greater(55.0)
	sim.autonomy_level = WorldSim.Autonomy.FULL
	SimFixture.run(sim, 400)
	assert_int(sim.funds).is_equal(funds - 12)


func test_neighbor_house_has_its_owners() -> void:
	var sim: WorldSim = _family()
	sim.town.travel([_uid(sim, "Ana")], "lot.neighbor")
	var names: Array = sim.residents.values().filter(func(r: ResidentState) -> bool: return not r.neighbor_id.is_empty()) \
			.map(func(r: ResidentState) -> String: return r.name)
	assert_array(names).contains_exactly_in_any_order(["Tereza", "Seu Joaquim", "Bia"])


func test_move_without_money_is_blocked_and_bills_follow_the_new_lot() -> void:
	var sim: WorldSim = _family()
	sim.funds = 100
	assert_str(sim.town.move("lot.sunflower")).is_equal("Dinheiro insuficiente")
	assert_str(sim.town.move("lot.park")).is_equal("Não está à venda")
	assert_str(sim.town.home_id).is_equal("lot.jasmine")
	sim.funds = 20000
	var sale: int = sim.town.sale_value()
	var before: int = sim.economy.house_value()
	assert_str(sim.town.move("lot.sunflower")).is_empty()
	assert_int(sim.funds).is_equal(20000 + sale - 17000)
	assert_str(sim.town.home_id).is_equal("lot.sunflower")
	assert_str(sim.lot.def_id).is_equal("lot.sunflower")
	assert_int(sim.economy.house_value()).is_not_equal(before)
	assert_int(sim.economy.house_value()).is_equal(
			sim.economy.build_value(sim.lot) + sim.economy.furniture_value(sim.lot))
	assert_bool(sim.town.for_sale("lot.jasmine")).is_true()


func test_two_weeks_of_neighborhood_life() -> void:
	var sim: WorldSim = _family("lot.sunflower", 5)
	for day: int in 14:
		SimFixture.run(sim, SimClock.MINUTES_PER_DAY)
	var changed: int = sim.town.npcs().filter(func(r: ResidentState) -> bool:
			return not r.career.is_empty() or sim.relations.partner_of(r.uid) != 0 or not r.buffs.is_empty()).size()
	assert_int(changed).is_greater(0)


func test_save_keeps_every_lot_and_where_the_family_is() -> void:
	SimWorld.new_world(77)
	GameClock.clock.reset(SimWorld.sim.minute)
	var sim: WorldSim = SimWorld.sim
	sim.editor.buy("obj.chess", Vector2i(2, 2), 0)
	var who: ResidentState = sim.household_members()[0]
	for slot: String in sim.town.slot_ids():
		if slot != sim.town.active_id:
			sim.town.travel(sim.town.travelers_available().map(func(r: ResidentState) -> int: return r.uid), slot)
		# Poucos minutos por parada: com onze lotes, passar da noite mandaria a família para casa.
		for i: int in 5:
			GameClock.step_minute()
		assert_int(SaveManager.save_game(PATH)).is_equal(OK)
		var before: String = var_to_str(sim.to_dict())
		SimWorld.new_world(1)
		assert_str(SaveManager.load_game(PATH)).is_empty()
		assert_str(var_to_str(sim.to_dict())).override_failure_message(slot).is_equal(before)
		assert_str(sim.town.active_id).is_equal(slot)
		for i: int in 8:
			GameClock.step_minute()
	sim.town.go_home()
	assert_object(sim.lot.find_object("obj.chess")).is_not_null()
	assert_bool(sim.residents.has(who.uid)).is_true()


func test_save_from_before_the_neighborhood_still_loads() -> void:
	var sim: WorldSim = SimFixture.world(3, _content)
	var data: Dictionary = sim.to_dict()
	data.erase("town")
	var other := WorldSim.new(_content)
	assert_array(other.load_dict(data)).is_empty()
	assert_str(other.town.home_id).is_equal("lot.jasmine")
	assert_int(other.town.lots.size()).is_equal(15)
	assert_object(other.town.home_lot()).is_same(other.lot)
