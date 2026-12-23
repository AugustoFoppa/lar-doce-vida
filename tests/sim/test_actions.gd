extends GdUnitTestSuite


func _manual_world() -> WorldSim:
	var sim: WorldSim = SimFixture.world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	return sim


func test_needs_decay_by_the_table_after_one_hour() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	var before: Dictionary = who.needs.duplicate()
	SimFixture.run(sim, 60)
	for id: String in sim.library.needs:
		assert_float(before[id] - who.needs[id]).is_equal_approx(sim.library.needs[id].decay_per_hour, 0.1)


func test_every_object_interaction_raises_its_need_and_ends() -> void:
	var content: ContentLibrary = SimFixture.library()
	var tested: int = 0
	for def_id: String in ["obj.bed.single", "obj.fridge.basic", "obj.toilet.basic", "obj.shower.basic",
			"obj.sink.basic", "obj.tv.basic", "obj.phone.table", "obj.chair.wood", "obj.sofa.basic"]:
		for interaction_id: String in content.objects[def_id].interactions:
			var sim: WorldSim = SimFixture.world(1, content)
			sim.autonomy_level = WorldSim.Autonomy.OFF
			var who: ResidentState = SimFixture.resident(sim)
			for need_id: String in who.needs:
				who.needs[need_id] = 40.0
			var def: InteractionDef = content.interactions[interaction_id]
			assert_bool(sim.order(who.uid, interaction_id, SimFixture.object_uid(sim, def_id))) \
					.override_failure_message("recusou " + interaction_id).is_true()
			var finished: Array[bool] = []
			sim.action_finished.connect(func(_u: int, _i: String, done: bool) -> void: finished.append(done))
			var spent: int = SimFixture.run_until_idle(sim, who)
			assert_array(finished).override_failure_message("não completou " + interaction_id).contains_exactly([true])
			assert_int(spent).is_less_equal(def.max_minutes + 20)
			for need_id: String in def.per_minute:
				# Compara com o que teria sem fazer nada (sentar rende menos que o decaimento).
				var idle_value: float = 40.0 - content.needs[need_id].decay_per_hour / 60.0 * spent
				assert_float(who.needs[need_id]).override_failure_message(interaction_id).is_greater(idle_value)
				assert_float(who.needs[need_id]).is_less_equal(100.0)
			tested += 1
	assert_int(tested).is_greater_equal(10)


func test_values_stay_in_range_without_care() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	for i: int in 3000:
		sim.tick(sim.minute + 1)
		for value: float in who.needs.values():
			assert_bool(value >= 0.0 and value <= 100.0).is_true()


func test_cancel_releases_slot_and_keeps_partial_gain() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	var bed: int = SimFixture.object_uid(sim, "obj.bed.single")
	who.needs["need.energy"] = 30.0
	assert_bool(sim.order(who.uid, "int.bed.sleep", bed)).is_true()
	SimFixture.run(sim, 40)
	assert_int(sim.runner.slot_owner(bed, "sleep")).is_equal(who.uid)
	var gained: float = who.needs["need.energy"]
	assert_float(gained).is_greater(30.0)
	assert_bool(sim.cancel(who.uid, who.current().uid)).is_true()
	assert_int(sim.runner.slot_owner(bed, "sleep")).is_equal(0)
	assert_float(who.needs["need.energy"]).is_equal(gained)


func test_queue_runs_in_order_and_is_limited() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.hunger"] = 30.0
	who.needs["need.bladder"] = 30.0
	var fridge: int = SimFixture.object_uid(sim, "obj.fridge.basic")
	sim.order(who.uid, "int.fridge.snack", fridge)
	sim.order(who.uid, "int.toilet.use", SimFixture.object_uid(sim, "obj.toilet.basic"))
	var started: Array[String] = []
	sim.action_started.connect(func(_u: int, id: String) -> void: started.append(id))
	SimFixture.run_until_idle(sim, who)
	assert_array(started).contains_exactly(["int.fridge.snack", "int.toilet.use"])
	who.needs["need.hunger"] = 30.0
	for i: int in 8:
		assert_bool(sim.order(who.uid, "int.fridge.snack", fridge)).is_true()
	assert_bool(sim.order(who.uid, "int.fridge.snack", fridge)).is_false()


func test_unavailable_options_explain_why() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	var menu: Array[Dictionary] = sim.menu_for(who.uid, SimFixture.object_uid(sim, "obj.bed.single"))
	assert_bool(menu[0]["enabled"]).is_false()
	assert_str(menu[0]["reason"]).is_equal("Sem sono")
	who.needs["need.hunger"] = 0.0
	menu = sim.menu_for(who.uid, SimFixture.object_uid(sim, "obj.tv.basic"))
	assert_str(menu[0]["reason"]).is_equal("Com fome demais")


func test_move_here_walks_without_crossing_walls() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	assert_bool(sim.order(who.uid, "int.move.here", 0, Vector2i(2, 1))).is_true()
	var previous: Vector2i = WorldSim.cell_of(who.position)
	for i: int in 60:
		sim.tick(sim.minute + 1)
		for point: Vector2 in who.trail:
			var cell: Vector2i = WorldSim.cell_of(point)
			if cell != previous:
				if absi(cell.x - previous.x) + absi(cell.y - previous.y) == 1:
					assert_bool(sim.path_grid.is_blocked(previous, cell)).is_false()
				previous = cell
	assert_vector(who.position).is_equal(Vector2(2.5, 1.5))
	assert_array(who.queue).is_empty()


func test_wall_blocks_the_edge_and_path_goes_around() -> void:
	var sim: WorldSim = _manual_world()
	assert_bool(sim.path_grid.has_wall(Vector2i(11, 3), Vector2i(12, 3))).is_true()
	assert_bool(sim.path_grid.has_wall(Vector2i(10, 3), Vector2i(11, 3))).is_false()
	var path: Array[Vector2i] = sim.path_grid.find_path(Vector2i(11, 3), Vector2i(12, 4))
	assert_int(path.size()).is_greater(2)
	for i: int in path.size() - 1:
		assert_bool(sim.path_grid.is_blocked(path[i], path[i + 1])).is_false()


func test_unreachable_target_is_refused_and_route_times_out() -> void:
	var sim: WorldSim = _manual_world()
	var who: ResidentState = SimFixture.resident(sim)
	var messages: Array[String] = []
	sim.notified.connect(func(text: String) -> void: messages.append(text))
	var content: ContentLibrary = sim.library
	sim.order(who.uid, "int.move.here", 0, Vector2i(0, 0))
	content.configs["config.sim"]["route_timeout_minutes"] = 2
	SimFixture.run(sim, 5)
	assert_array(who.queue).is_empty()
	assert_str("\n".join(messages)).contains("demorou demais")
	# Cerca o telefone: sem caminho.
	for edge: Vector3i in [Vector3i(11, 3, 0), Vector3i(11, 4, 0), Vector3i(11, 3, 1)]:
		sim.lot.add_wall(edge, "paint.cream", "paint.cream")
	sim.lot.revision += 1
	who.needs["need.social"] = 20.0
	assert_str(sim.refusal(who, content.interactions["int.phone.call"],
			SimFixture.object_uid(sim, "obj.phone.table"))).is_equal("Sem caminho")


func test_two_residents_never_share_a_slot() -> void:
	var sim: WorldSim = _manual_world()
	var first: ResidentState = SimFixture.resident(sim)
	var second: ResidentState = sim.add_resident("Beto", Vector2i(9, 8))
	var toilet: int = SimFixture.object_uid(sim, "obj.toilet.basic")
	first.needs["need.bladder"] = 20.0
	second.needs["need.bladder"] = 20.0
	sim.order(first.uid, "int.toilet.use", toilet)
	sim.tick(sim.minute + 1)
	sim.order(second.uid, "int.toilet.use", toilet)
	sim.tick(sim.minute + 1)
	assert_int(second.current().phase).is_equal(SimAction.Phase.WAITING)
	assert_int(sim.runner.slot_owner(toilet, "sit")).is_equal(first.uid)
	SimFixture.run_until_idle(sim, second)
	assert_float(second.needs["need.bladder"]).is_greater(90.0)


func test_watching_tv_uses_the_sofa_and_two_fit() -> void:
	var sim: WorldSim = _manual_world()
	var first: ResidentState = SimFixture.resident(sim)
	var second: ResidentState = sim.add_resident("Beto", Vector2i(9, 8))
	var tv: int = SimFixture.object_uid(sim, "obj.tv.basic")
	sim.order(first.uid, "int.tv.watch", tv)
	sim.order(second.uid, "int.tv.watch", tv)
	SimFixture.run(sim, 20)
	var sofa: int = SimFixture.object_uid(sim, "obj.sofa.basic")
	for who: ResidentState in [first, second]:
		assert_int(who.current().slot_uid).is_equal(sofa)
		assert_str(String(who.current().anim)).is_equal("sit")
	assert_str(first.current().slot_name).is_not_equal(second.current().slot_name)


func test_save_and_load_continue_identically() -> void:
	var content: ContentLibrary = SimFixture.library()
	var sim: WorldSim = SimFixture.world(77, content)
	SimFixture.run(sim, 1000)
	var text: String = JSON.stringify(sim.to_dict(), "", false, true)
	var copy := WorldSim.new(content)
	assert_array(copy.load_dict(JSON.parse_string(text) as Dictionary)).is_empty()
	SimFixture.run(sim, 600)
	SimFixture.run(copy, 600)
	var a: ResidentState = SimFixture.resident(sim)
	var b: ResidentState = SimFixture.resident(copy)
	assert_vector(b.position).is_equal_approx(a.position, Vector2(0.001, 0.001))
	for id: String in a.needs:
		assert_float(b.needs[id]).is_equal_approx(a.needs[id], 0.001)
	assert_int(copy.rng.state).is_equal(sim.rng.state)
