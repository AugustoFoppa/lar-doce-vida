extends GdUnitTestSuite
## G4: obras com tema, área máxima, reforma e vistoria.

const Fixture := preload("res://tests/sim/sim_fixture.gd")


func _work(id: String) -> WorldSim:
	var sim := WorldSim.new(Fixture.library())
	assert_array(sim.new_world(5, "", {}, id)).is_empty()
	return sim


func _buy(sim: WorldSim, def: String, x: int, y: int, rot: int = 0) -> void:
	assert_str(sim.editor.buy(def, Vector2i(x, y), rot)).override_failure_message("%s em %d,%d" % [def, x, y]).is_empty()


func test_work_starts_without_family() -> void:
	var sim: WorldSim = _work("ch.tiny")
	assert_array(sim.household_members()).is_empty()
	assert_int(sim.funds).is_equal(14000)


func test_empty_lot_gets_the_lowest_score() -> void:
	var result: Dictionary = _work("ch.budget").challenge.deliver()
	assert_int(int(result["total"])).is_equal(0)
	assert_int(int(result["stars"])).is_equal(1)


## Um cômodo de 5×5 com porta, uma janela, cama e fogão.
func test_known_house_gets_an_exact_score() -> void:
	var sim: WorldSim = _work("ch.tiny")
	assert_str(str(sim.editor.build_room(Vector2i(5, 5), Vector2i(10, 10), "floor.wood")["error"])).is_empty()
	sim.editor.add_opening(Vector3i(7, 10, LotEdges.HORIZONTAL), "opening.door_wood")
	sim.editor.add_opening(Vector3i(7, 5, LotEdges.HORIZONTAL), "opening.window_small")
	_buy(sim, "obj.bed.single", 5, 5)
	_buy(sim, "obj.stove.basic", 9, 5)
	var result: Dictionary = sim.challenge.deliver()
	# Vida 10 (cama, fogão) + Janela 10 + tema 20 (25 células, dois usos) = 40; aconchego pelo enfeite.
	var cozy: float = 20.0 * clampf(sim.rooms().rooms[0].ambience / 6.0, 0.0, 1.0)
	assert_int(int(result["total"])).is_equal(roundi(40.0 + cozy))


func test_area_limit_blocks_with_reason() -> void:
	var sim: WorldSim = _work("ch.tiny")
	var result: Dictionary = sim.editor.build_room(Vector2i(2, 2), Vector2i(9, 9), "floor.wood")
	assert_str(str(result["error"])).contains("36")
	assert_int(sim.lot.walls.size()).is_equal(0)
	assert_int(sim.funds).is_equal(14000)


func test_full_refund_during_work() -> void:
	var sim: WorldSim = _work("ch.budget")
	sim.editor.build_room(Vector2i(5, 5), Vector2i(8, 8), "floor.wood")
	sim.editor.erase_walls(LotEdges.rectangle(Vector2i(5, 5), Vector2i(8, 8)))
	sim.editor.set_floor(LotEditor.cells_between(Vector2i(5, 5), Vector2i(7, 7)), "")
	assert_int(sim.funds).is_equal(9000)


func test_fixer_keeps_outer_walls_and_charges_rubble_and_fixes() -> void:
	var sim: WorldSim = _work("ch.fixer")
	var outer: Array[Vector3i] = [Vector3i(6, 3, LotEdges.HORIZONTAL)]
	assert_str(str(sim.editor.erase_walls(outer)["error"])).contains("de fora")
	var rubble: int = sim.lot.find_object("obj.rubble").uid
	assert_str(sim.editor.sell(rubble)).is_empty()
	assert_int(sim.funds).is_equal(8000 - 40)
	var stove: int = sim.lot.find_object("obj.stove.basic").uid
	assert_bool(sim.village.is_broken(stove)).is_true()
	assert_str(sim.challenge.fix(stove)).is_empty()
	assert_int(sim.funds).is_equal(8000 - 40 - 60)


func test_new_fixer_scores_low_and_five_stars_fit_the_budget() -> void:
	var sim: WorldSim = _work("ch.fixer")
	var start: Dictionary = sim.challenge.deliver()
	assert_int(int(start["stars"])).is_less(2)
	# A reforma.
	for uid: int in sim.lot.objects.keys():
		if sim.lot.objects[uid].def_id == "obj.rubble":
			assert_str(sim.editor.sell(uid)).is_empty()
		elif sim.village.is_broken(uid):
			assert_str(sim.challenge.fix(uid)).is_empty()
	var cells: Array[Vector2i] = LotEditor.cells_between(Vector2i(5, 3), Vector2i(14, 10))
	assert_str(str(sim.editor.set_floor(cells, "floor.wood")["error"])).is_empty()
	var faces: Array[Array] = []
	for edge: Vector3i in sim.lot.walls:
		faces.append([edge, LotEdges.SIDE_A])
		faces.append([edge, LotEdges.SIDE_B])
	assert_str(str(sim.editor.paint(faces, "paint.cream")["error"])).is_empty()
	sim.editor.add_opening(Vector3i(12, 11, LotEdges.HORIZONTAL), "opening.window_small")
	_buy(sim, "obj.bed.single", 6, 3)
	_buy(sim, "obj.bed.single", 8, 3)
	_buy(sim, "obj.bed.single", 13, 8)
	_buy(sim, "obj.table.small", 7, 9)
	_buy(sim, "obj.chair.wood", 8, 9, 3)
	_buy(sim, "obj.tv.basic", 11, 9)
	# Luz e enfeite em cada cômodo.
	for room: Array in [[Vector2i(5, 5), Vector2i(9, 6)], [Vector2i(11, 6), Vector2i(13, 4)], [Vector2i(5, 10), Vector2i(9, 7)], [Vector2i(14, 8), Vector2i(11, 7)]]:
		_buy(sim, "obj.lamp.floor", room[0].x, room[0].y)
		_buy(sim, "obj.plant.tall", room[1].x, room[1].y)
	var result: Dictionary = sim.challenge.deliver()
	assert_int(sim.funds).is_greater_equal(0)
	assert_int(int(result["stars"])).override_failure_message(str(result["lines"])).is_equal(5)
	assert_object(sim.lot.find_object("obj.reward.key")).is_not_null()


func test_built_house_can_receive_a_family_and_save_keeps_work() -> void:
	var sim: WorldSim = _work("ch.fixer")
	var other := WorldSim.new(sim.library)
	assert_array(other.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)).is_empty()
	assert_int(other.challenge.protected.size()).is_equal(sim.challenge.protected.size())
	assert_dict(other.challenge.before).is_not_empty()
	var spec: Dictionary = {"family_name": "Nova", "relations": [], "lot_data": sim.lot.to_dict(),
			"members": [{"name": "Ana", "age": "young", "gender": "f", "traits": [], "aspiration": ""}]}
	assert_array(other.new_world(1, "lot.fixer", spec)).is_empty()
	assert_int(other.household_members().size()).is_equal(1)
	assert_bool(other.challenge.active()).is_false()
	assert_int(other.lot.walls.size()).is_equal(sim.lot.walls.size())
