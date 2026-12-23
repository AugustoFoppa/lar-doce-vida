extends GdUnitTestSuite


func test_score_uses_urgency_distance_and_ignores_satisfied_needs() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	var fridge: ObjectState = sim.lot.find_object("obj.fridge.basic")
	var def: InteractionDef = sim.library.interactions["int.fridge.snack"]
	who.needs["need.hunger"] = 90.0
	assert_float(sim.autonomy.score(who, fridge, def)).is_equal(0.0)
	who.needs["need.hunger"] = 50.0
	var center: Vector3 = fridge.world_center()
	var distance: float = who.position.distance_to(Vector2(center.x, center.z))
	assert_float(sim.autonomy.score(who, fridge, def)).is_equal_approx(50.0 * 0.25 / (1.0 + distance / 10.0), 0.001)


func test_balance_numbers_come_from_data() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.hunger"] = 50.0
	var fridge: ObjectState = sim.lot.find_object("obj.fridge.basic")
	var def: InteractionDef = sim.library.interactions["int.fridge.snack"]
	var normal: float = sim.autonomy.score(who, fridge, def)
	sim.library.configs["config.autonomy"]["urgency_exponent"] = 1
	assert_float(sim.autonomy.score(who, fridge, def)).is_equal_approx(normal * 2.0, 0.001)


func test_autonomy_off_and_urgent_levels() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	SimFixture.run(sim, 300)
	assert_array(who.queue).is_empty()
	sim.autonomy_level = WorldSim.Autonomy.URGENT
	for id: String in who.needs:
		who.needs[id] = 60.0
	SimFixture.run(sim, 20)
	assert_array(who.queue).is_empty()
	who.needs["need.hunger"] = 15.0
	SimFixture.run(sim, 10)
	assert_str(who.current().interaction_id).is_equal("int.fridge.snack")


func test_player_order_interrupts_autonomous_action() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.fun"] = 20.0
	SimFixture.run(sim, 20)
	assert_int(who.current().source).is_equal(SimAction.Source.AUTO)
	who.needs["need.hunger"] = 40.0
	sim.order(who.uid, "int.fridge.snack", SimFixture.object_uid(sim, "obj.fridge.basic"))
	assert_int(who.queue.size()).is_equal(1)
	assert_str(who.current().interaction_id).is_equal("int.fridge.snack")


func test_urgent_need_interrupts_autonomous_but_not_player_action() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.fun"] = 60.0
	sim.runner.push(who, "int.tv.watch", SimFixture.object_uid(sim, "obj.tv.basic"), Vector2i.ZERO, SimAction.Source.AUTO)
	SimFixture.run(sim, 10)
	who.needs["need.bladder"] = 8.0
	SimFixture.run(sim, 1)
	assert_str(who.current().interaction_id).is_equal("int.toilet.use")
	SimFixture.run_until_idle(sim, who)
	sim.order(who.uid, "int.tv.watch", SimFixture.object_uid(sim, "obj.tv.basic"))
	SimFixture.run(sim, 5)
	who.needs["need.bladder"] = 8.0
	SimFixture.run(sim, 2)
	assert_str(who.current().interaction_id).is_equal("int.tv.watch")


func test_collapse_is_temporary_and_cannot_be_cancelled() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.energy"] = 0.0
	SimFixture.run(sim, 1)
	assert_str(who.current().interaction_id).is_equal("int.fail.collapse")
	assert_bool(sim.cancel(who.uid, who.current().uid)).is_false()
	SimFixture.run(sim, 182)
	assert_float(who.needs["need.energy"]).is_greater(20.0)
	assert_bool(who.current() == null or who.current().interaction_id != "int.fail.collapse").is_true()


func test_accident_refills_bladder_and_embarrasses() -> void:
	var sim: WorldSim = SimFixture.world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.bladder"] = 0.0
	SimFixture.run(sim, 1)
	assert_float(who.needs["need.bladder"]).is_equal(100.0)
	assert_float(who.needs["need.hygiene"]).is_equal(5.0)
	SimFixture.run(sim, 1)
	assert_bool(who.buffs.has("buff.embarrassed")).is_true()
	assert_str(who.emotion).is_equal("embarrassed")
	SimFixture.run(sim, 200)
	assert_bool(who.buffs.has("buff.embarrassed")).is_false()


func test_starving_only_allows_food() -> void:
	var sim: WorldSim = SimFixture.world()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.fun"] = 10.0
	sim.order(who.uid, "int.tv.watch", SimFixture.object_uid(sim, "obj.tv.basic"))
	SimFixture.run(sim, 10)
	who.needs["need.hunger"] = 0.0
	SimFixture.run(sim, 8)
	assert_str(who.current().interaction_id).is_equal("int.fridge.snack")


func test_mood_follows_buffs_and_average() -> void:
	var sim: WorldSim = SimFixture.world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var who: ResidentState = SimFixture.resident(sim)
	SimFixture.run(sim, 1)
	assert_str(who.emotion).is_equal("happy")
	who.needs["need.social"] = 10.0
	who.needs["need.hygiene"] = 10.0
	SimFixture.run(sim, 1)
	assert_bool(who.buffs.has("buff.lonely") and who.buffs.has("buff.dirty")).is_true()
	assert_str(who.emotion).is_equal("sad")


func _log_of(seed_value: int, minutes: int) -> Array[String]:
	var sim: WorldSim = SimFixture.world(seed_value)
	var entries: Array[String] = []
	sim.action_started.connect(func(uid: int, id: String) -> void: entries.append("%d %d %s" % [sim.minute, uid, id]))
	SimFixture.run(sim, minutes)
	SimFixture.disconnect_all(sim)
	return entries


func test_same_seed_gives_same_history() -> void:
	var first: Array[String] = _log_of(5, 2000)
	assert_array(first).is_not_empty()
	assert_array(_log_of(5, 2000)).contains_exactly(first)
	assert_str("|".join(_log_of(6, 2000))).is_not_equal("|".join(first))
