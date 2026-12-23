extends GdUnitTestSuite
## V4: cômodos prontos, piscina, cercas, colunas e desfazer/refazer.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _empty() -> WorldSim:
	var sim := WorldSim.new(_content)
	assert_array(sim.new_world(1, "lot.empty")).is_empty()
	sim.funds = 100000
	return sim


func test_content_loads_without_errors() -> void:
	assert_array(_content.errors).is_empty()
	assert_int(_content.rooms.size()).is_greater_equal(8)


func test_every_room_can_be_placed_in_every_rotation() -> void:
	for id: String in _content.rooms:
		for rotation: int in 4:
			var sim: WorldSim = _empty()
			SimFixture.resident(sim).position = Vector2(1.5, 1.5)
			var before: int = sim.funds
			var result: Dictionary = sim.editor.place_room(id, Vector2i(6, 6), rotation)
			assert_str(str(result["error"])).override_failure_message("%s r%d: %s" % [id, rotation, result["error"]]).is_empty()
			assert_int(before - sim.funds).is_equal(int(result["cost"]))
			assert_int(sim.lot.objects.size()).is_greater_equal((_content.rooms[id]["objects"] as Array).size())
			assert_str(sim.editor.undo()).is_empty()
			assert_int(sim.funds).is_equal(before)


func test_pool_needs_two_by_two_blocks_walking_and_takes_a_ladder() -> void:
	var sim: WorldSim = _empty()
	var who: ResidentState = SimFixture.resident(sim)
	who.position = Vector2(2.5, 8.5)
	var line: Array[Vector2i] = LotEditor.cells_between(Vector2i(8, 8), Vector2i(11, 8))
	assert_str(str(sim.editor.set_floor(line, "floor.pool")["error"])).is_not_empty()
	var cells: Array[Vector2i] = LotEditor.cells_between(Vector2i(8, 6), Vector2i(11, 9))
	assert_str(str(sim.editor.set_floor(cells, "floor.pool")["error"])).is_empty()
	assert_bool(sim.path_grid.is_walkable(Vector2i(9, 7))).is_false()
	assert_str(sim.editor.buy("obj.chair.wood", Vector2i(9, 7), 0)).is_not_empty()
	assert_str(sim.editor.buy("obj.pool.ladder", Vector2i(2, 2), 0)).is_not_empty()
	# Na borda esquerda, virada para +X (a água).
	assert_str(sim.editor.buy("obj.pool.ladder", Vector2i(7, 7), 1)).is_empty()
	who.needs["need.fun"] = 20.0
	for i: int in 30 * 1440:
		if sim.climate.allows("warm"):
			break
		sim.tick(sim.minute + 1)
	who.needs["need.fun"] = 20.0
	sim.order(who.uid, "int.pool.dive", sim.editor.last_uid)
	var swam: bool = false
	for i: int in 90:
		sim.tick(sim.minute + 1)
		swam = swam or sim.lot.is_water(WorldSim.cell_of(who.current().pose_position if who.current() != null else who.position)) \
				and who.current() != null and who.current().phase == SimAction.Phase.PERFORMING
	assert_bool(swam).is_true()
	SimFixture.run_until_idle(sim, who)
	assert_str(str(sim.editor.set_floor(cells, "")["error"])).contains("escada")


func test_fences_block_and_gate_opens() -> void:
	var sim: WorldSim = _empty()
	for style: String in LotState.FENCES:
		assert_str(str(sim.editor.build_fence(Vector2i(2, 4), Vector2i(8, 4), false, style)["error"])).is_empty()
		assert_bool(sim.path_grid.is_blocked(Vector2i(3, 3), Vector2i(3, 4))).is_true()
		assert_str(str(sim.editor.add_gate(Vector3i(3, 4, 0))["error"])).is_empty()
		assert_bool(sim.path_grid.is_blocked(Vector2i(3, 3), Vector2i(3, 4))).is_false()
		sim.editor.undo()
		sim.editor.undo()


func test_twenty_mixed_actions_undo_and_redo() -> void:
	var sim: WorldSim = _empty()
	SimFixture.resident(sim).position = Vector2(1.5, 1.5)
	var start_funds: int = sim.funds
	var start: String = JSON.stringify(sim.lot.to_dict())
	var steps: Array[Callable] = [
		func() -> Variant: return sim.editor.build_room(Vector2i(3, 3), Vector2i(8, 8), "floor.parquet"),
		func() -> Variant: return sim.editor.add_opening(Vector3i(5, 8, 0), "opening.door_blue"),
		func() -> Variant: return sim.editor.add_opening(Vector3i(5, 3, 0), "opening.window_round"),
		func() -> Variant: return sim.editor.add_opening(Vector3i(3, 5, 1), "opening.window_shutter_red"),
		func() -> Variant: return sim.editor.paint(sim.editor.room_faces(Vector2i(4, 4)), "paint.leaves"),
		func() -> Variant: return sim.editor.buy("obj.chair.wood", Vector2i(4, 4), 0),
		func() -> Variant: return sim.editor.move(sim.editor.last_uid, Vector2i(6, 5), 1),
		func() -> Variant: return sim.editor.recolor(sim.editor.last_uid, 2),
		func() -> Variant: return sim.editor.buy("obj.column.round", Vector2i(10, 4), 0),
		func() -> Variant: return sim.editor.buy("obj.garden.pine", Vector2i(14, 4), 0),
		func() -> Variant: return sim.editor.build_fence(Vector2i(2, 12), Vector2i(9, 12), false, "hedge"),
		func() -> Variant: return sim.editor.add_gate(Vector3i(5, 12, 0)),
		func() -> Variant: return sim.editor.set_floor(LotEditor.cells_between(Vector2i(12, 8), Vector2i(14, 10)), "floor.pool"),
		func() -> Variant: return sim.editor.set_floor(LotEditor.cells_between(Vector2i(2, 10), Vector2i(8, 10)), "floor.gravel"),
		func() -> Variant: return sim.editor.set_roof("hip", "green"),
		func() -> Variant: return sim.editor.place_room("room.bathroom", Vector2i(10, 1), 0),
		func() -> Variant: return sim.editor.build_walls(Vector2i(16, 3), Vector2i(16, 6)),
		func() -> Variant: return sim.editor.erase_walls(LotEdges.line(Vector2i(16, 3), Vector2i(16, 4))),
		func() -> Variant: return sim.editor.remove_opening(Vector3i(3, 5, 1)),
		func() -> Variant: return sim.editor.sell(sim.editor.last_uid),
	]
	for i: int in steps.size():
		var result: Variant = steps[i].call()
		var error: String = str((result as Dictionary)["error"]) if result is Dictionary else str(result)
		assert_str(error).override_failure_message("passo %d: %s" % [i, error]).is_empty()
	var end_funds: int = sim.funds
	var end: String = JSON.stringify(sim.lot.to_dict())
	for i: int in steps.size():
		assert_str(sim.editor.undo()).is_empty()
	assert_int(sim.funds).is_equal(start_funds)
	assert_str(JSON.stringify(sim.lot.to_dict())).is_equal(start)
	for i: int in steps.size():
		assert_str(sim.editor.redo()).is_empty()
	assert_int(sim.funds).is_equal(end_funds)
	assert_str(JSON.stringify(sim.lot.to_dict())).is_equal(end)


func test_saves_from_older_versions_still_open() -> void:
	var sim: WorldSim = SimFixture.world(1, _content)
	var old: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_fase1.json"))
	assert_array(sim.load_dict(old as Dictionary) as Array).is_empty()
	SimFixture.run(sim, 600)
	# Save completo escrito pelo código da v3.
	assert_str(SaveManager.load_game("res://tests/fixtures/save_v3.json")).is_empty()
	assert_str(str(SimWorld.active_lot.roof["type"])).is_equal("hip")
	assert_int(SimWorld.active_lot.fences.size()).is_equal(5)
	for i: int in 600:
		GameClock.step_minute()
	GameClock.set_speed(1)
