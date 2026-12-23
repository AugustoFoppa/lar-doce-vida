extends GdUnitTestSuite
## Habilidades, carreiras, escola, contas, desejos e aspirações.

const DAY := SimClock.MINUTES_PER_DAY

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _world(members: Array = [{"name": "Ana", "age": "adult"}], lot: String = "lot.jasmine", seed_value: int = 4) -> WorldSim:
	var sim := WorldSim.new(_content)
	assert_array(sim.new_world(seed_value, lot, {"family_name": "Teste", "members": members, "relations": []})).is_empty()
	return sim


func _person(sim: WorldSim, index: int = 0) -> ResidentState:
	return sim.household_members()[index]


## Avança até o minuto pedido (dia a partir de 0).
func _until(sim: WorldSim, day: int, hour: int, minute: int = 0) -> void:
	while sim.minute < day * DAY + hour * 60 + minute:
		sim.tick(sim.minute + 1)


func test_xp_and_levels_follow_the_table() -> void:
	var sim: WorldSim = _world()
	var ana: ResidentState = _person(sim)
	assert_float(sim.skills.total_for(1)).is_equal(60.0)
	assert_float(sim.skills.total_for(2)).is_equal(180.0)
	sim.skills.add_xp(ana, "skill.cooking", 59.0)
	assert_int(sim.skills.level_of(ana, "skill.cooking")).is_equal(0)
	sim.skills.add_xp(ana, "skill.cooking", 1.0)
	assert_int(sim.skills.level_of(ana, "skill.cooking")).is_equal(1)
	sim.skills.add_xp(ana, "skill.cooking", 100000.0)
	assert_int(sim.skills.level_of(ana, "skill.cooking")).is_equal(10)
	# V3: cozinhar melhor libera receitas e não queima (em vez de multiplicar a fome).
	assert_float(sim.food.fail_chance(ana, sim.library.recipes["recipe.banquete_vila_das_amoras"])).is_equal(0.0)
	sim.skills.add_xp(ana, "skill.fitness", 180.0)
	assert_float(sim.skills.decay_factor(ana, "need.energy")).is_equal_approx(0.96, 0.001)


func test_training_gives_one_xp_per_minute_with_trait_bonus() -> void:
	var sim: WorldSim = _world([{"name": "Ana", "age": "adult", "traits": ["trait.bookworm"]}])
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var ana: ResidentState = _person(sim)
	var book: int = SimFixture.object_uid(sim, "obj.bookshelf")
	assert_bool(sim.order(ana.uid, "int.bookshelf.read", book)).is_true()
	for i: int in 200:
		sim.tick(sim.minute + 1)
	assert_float(ana.skills.get("skill.logic", 0.0)).is_equal_approx(90 * 1.3, 1.4)
	assert_int(sim.skills.level_of(ana, "skill.logic")).is_equal(1)


func test_a_week_of_work_pays_salaries_and_bills() -> void:
	var sim: WorldSim = _world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.visitors.next_ring = -1
	var ana: ResidentState = _person(sim)
	assert_bool(sim.work.hire(ana, "career.tech")).is_true()
	sim.economy.auto_pay = true
	var funds: int = sim.funds
	var bill: int = sim.economy.bill_for(sim.economy.house_value())
	assert_int(bill).is_greater(0)
	for day: int in 5:
		_until(sim, day, 12)
		assert_str(ana.off_lot).is_equal("work")
		_until(sim, day, 17, 1)
		assert_str(ana.off_lot).is_equal("")
		assert_bool(sim.path_grid.is_walkable(WorldSim.cell_of(ana.position))).is_true()
	for day: int in [5, 6]:
		_until(sim, day, 12)
		assert_str(ana.off_lot).override_failure_message("folga").is_equal("")
	_until(sim, 7, 0)
	assert_int(sim.funds).is_equal(funds + 5 * 180 - 2 * bill)
	assert_int(sim.economy.debt).is_equal(0)


func test_promotion_needs_performance_and_skill_and_zero_fires() -> void:
	var sim: WorldSim = _world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var ana: ResidentState = _person(sim)
	sim.work.hire(ana, "career.tech")
	_until(sim, 1, 18)
	assert_int(ana.career_level).override_failure_message("sem habilidade não sobe").is_equal(1)
	sim.skills.add_xp(ana, "skill.logic", sim.skills.total_for(2))
	ana.performance = 90.0
	_until(sim, 2, 18)
	assert_int(ana.career_level).is_equal(2)
	assert_int(sim.work.salary(ana)).is_equal(roundi(180 * 1.35 * 1.1))
	ana.performance = 40.0
	sim.work.skip_today(ana, false)
	_until(sim, 3, 7)
	sim.work.skip_today(ana, true)
	_until(sim, 3, 10)
	assert_str(ana.off_lot).is_equal("")
	assert_float(ana.performance).is_equal(15.0)
	_until(sim, 4, 7)
	sim.work.skip_today(ana, true)
	_until(sim, 4, 10)
	assert_str(ana.career).is_equal("")


func test_week_with_family_careers_and_school_leaves_nobody_outside() -> void:
	var members: Array = [{"name": "Ana", "age": "adult"}, {"name": "Beto", "age": "young"},
			{"name": "Duda", "age": "child"}]
	for seed_value: int in [5, 77]:
		var sim: WorldSim = _world(members, "lot.sunflower", seed_value)
		sim.economy.auto_pay = true
		sim.work.hire(_person(sim, 0), "career.culinary")
		sim.work.hire(_person(sim, 1), "career.sport")
		var zero: Dictionary = {}
		for i: int in 7 * DAY:
			sim.tick(sim.minute + 1)
			assert_str(QaHelpers.broken_invariant(sim)).is_empty()
			for who: ResidentState in sim.household_members():
				if sim.hour() < 7:
					assert_str(who.off_lot).override_failure_message("%s preso fora, min %d" % [who.name, sim.minute]).is_equal("")
				for id: String in who.needs:
					var key: String = who.name + id
					zero[key] = int(zero.get(key, 0)) + 1 if who.needs[id] <= 0.0 else 0
					assert_int(zero[key]).override_failure_message("%s em zero, min %d" % [key, sim.minute]).is_less_equal(90)
		assert_int(sim.economy.debt).is_equal(0)
		assert_str(_person(sim, 0).career).is_equal("career.culinary")
		assert_str(_person(sim, 1).career).is_equal("career.sport")
		assert_float(_person(sim, 2).grade).is_greater(60.0)
		print("[semana de trabalho %d] ƒ %d, desempenho %.0f/%.0f, nota %.0f, pontos %s" % [seed_value, sim.funds,
				_person(sim, 0).performance, _person(sim, 1).performance, _person(sim, 2).grade,
				sim.household_members().map(func(w: ResidentState) -> int: return w.points)])


func test_save_and_load_in_the_middle_of_work() -> void:
	var sim: WorldSim = _world([{"name": "Ana", "age": "adult", "aspiration": "asp.chef"},
			{"name": "Duda", "age": "child"}])
	sim.work.hire(_person(sim), "career.tech")
	sim.economy.debt = 100
	sim.economy.due_minute = 3 * DAY
	_until(sim, 1, 11, 30)
	assert_str(_person(sim).off_lot).is_equal("work")
	var loaded: WorldSim = QaHelpers.round_trip(sim)
	assert_str(QaHelpers.snapshot(loaded)).is_equal(QaHelpers.snapshot(sim))
	_until(sim, 1, 18)
	_until(loaded, 1, 18)
	assert_str(QaHelpers.snapshot(loaded)).is_equal(QaHelpers.snapshot(sim))
	assert_str(_person(loaded).off_lot).is_equal("")


func test_unpaid_bills_cut_tv_until_paid() -> void:
	var sim: WorldSim = _world()
	var ana: ResidentState = _person(sim)
	var tv: int = SimFixture.object_uid(sim, "obj.tv.basic")
	ana.needs["need.fun"] = 20.0
	sim.economy.debt = 200
	sim.economy.due_minute = sim.minute
	assert_bool(sim.order(ana.uid, "int.tv.watch", tv)).is_false()
	assert_bool(sim.menu_for(ana.uid, tv)[0]["enabled"]).is_false()
	assert_bool(sim.economy.pay()).is_true()
	assert_bool(sim.order(ana.uid, "int.tv.watch", tv)).is_true()


func test_job_by_phone_and_order_refused_while_away() -> void:
	var sim: WorldSim = _world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var ana: ResidentState = _person(sim)
	var phone: int = SimFixture.object_uid(sim, "obj.phone.table")
	assert_bool(sim.menu_for(ana.uid, phone).any(func(o: Dictionary) -> bool: return o["id"] == "job:career.art")).is_true()
	assert_bool(sim.apply_job(ana.uid, "career.art")).is_true()
	SimFixture.run_until_idle(sim, ana)
	assert_str(ana.career).is_equal("career.art")
	_until(sim, 1, 10, 30)
	assert_bool(sim.order(ana.uid, "int.tv.watch", SimFixture.object_uid(sim, "obj.tv.basic"))).is_false()
	assert_str(sim.menu_for(ana.uid, phone)[0]["label"]).is_equal("Fora de casa")


func test_wants_change_every_eight_hours_and_reward_at_500() -> void:
	var sim: WorldSim = _world()
	sim.tick(sim.minute + 1)
	var ana: ResidentState = _person(sim)
	assert_int(ana.wants.size()).is_equal(2)
	var first: Array = ana.wants.duplicate(true)
	_until(sim, 0, 16, 1)
	assert_int(ana.want_block).is_equal(2)
	assert_array(ana.wants).is_not_equal(first)
	ana.points = 400
	ana.wants.assign([{"id": "want.tv", "done": false}])
	sim.wants.on_action(ana, "int.tv.watch")
	assert_int(ana.points).is_equal(500)
	assert_array(ana.rewards).contains_exactly(["iron_stomach"])
	assert_float(sim.wants.reward_factor(ana, "need.hunger")).is_equal_approx(0.7, 0.001)


func test_aspiration_goals_pay_once() -> void:
	var sim: WorldSim = _world([{"name": "Ana", "age": "adult", "aspiration": "asp.artist"}])
	var ana: ResidentState = _person(sim)
	sim.skills.add_xp(ana, "skill.creativity", sim.skills.total_for(6))
	ana.counters["paintings"] = 5
	var funds: int = sim.funds
	sim.wants.check_aspiration(ana)
	sim.wants.check_aspiration(ana)
	assert_int(ana.goals_done.size()).is_equal(3)
	assert_int(sim.funds).is_equal(funds + 1000)


func test_painting_sells_a_picture() -> void:
	var sim: WorldSim = _world()
	var ana: ResidentState = _person(sim)
	var funds: int = sim.funds
	for i: int in 90:
		sim.skills.train(ana, "skill.creativity")
	assert_int(ana.counters["paintings"]).is_equal(1)
	assert_int(sim.funds).is_equal(funds + 20)


func test_children_go_to_school_and_do_homework() -> void:
	var sim: WorldSim = _world([{"name": "Ana", "age": "adult"}, {"name": "Duda", "age": "child"}])
	var duda: ResidentState = _person(sim, 1)
	assert_bool(sim.order(duda.uid, "int.stove.cook", SimFixture.object_uid(sim, "obj.stove.basic"))).is_false()
	_until(sim, 1, 9)
	assert_str(duda.off_lot).is_equal("school")
	_until(sim, 1, 14, 1)
	assert_str(duda.off_lot).is_equal("")
	# +5 da lição de ontem, +5 da aula de hoje.
	assert_float(duda.grade).is_equal(60.0)
	_until(sim, 1, 20)
	assert_float(duda.grade).is_equal(65.0)
