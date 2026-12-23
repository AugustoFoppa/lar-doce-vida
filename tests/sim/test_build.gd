extends GdUnitTestSuite
## Modo obra no núcleo: cômodos, portas, custos, desfazer, humor e cutaway.


## Mundo com a casa pronta, sem autonomia.
func _world() -> WorldSim:
	var sim: WorldSim = SimFixture.world(1)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	return sim


func _empty_world() -> WorldSim:
	var sim: WorldSim = _world()
	sim.lot.walls.clear()
	sim.lot.openings.clear()
	sim.lot.floors.clear()
	sim.lot.objects.clear()
	sim.lot.grid = LotGrid.new(sim.lot.grid.size)
	sim.lot.revision += 1
	return sim


func test_starter_house_has_two_closed_rooms() -> void:
	var sim: WorldSim = _world()
	assert_int(sim.rooms().rooms.size()).is_equal(2)
	assert_bool(sim.rooms().is_indoor(Vector2i(9, 7))).is_true()
	assert_bool(sim.rooms().is_indoor(Vector2i(2, 2))).is_false()


func test_rectangle_makes_one_room_and_dividing_makes_two() -> void:
	var sim: WorldSim = _empty_world()
	assert_int(sim.rooms().rooms.size()).is_equal(0)
	sim.editor.build_room(Vector2i(2, 2), Vector2i(8, 6), "floor.wood")
	assert_int(sim.rooms().rooms.size()).is_equal(1)
	assert_int(sim.rooms().rooms[0].cells.size()).is_equal(24)
	sim.editor.build_walls(Vector2i(5, 2), Vector2i(5, 6))
	assert_int(sim.rooms().rooms.size()).is_equal(2)


func test_cost_refund_and_undo_match_the_table() -> void:
	var sim: WorldSim = _empty_world()
	var before: String = JSON.stringify(sim.lot.to_dict())
	# 2x2: 8 m de parede a 30 + 4 m² de madeira a 8.
	var quote: Dictionary = sim.editor.build_room(Vector2i(2, 2), Vector2i(4, 4), "floor.wood", true)
	assert_int(quote["cost"]).is_equal(8 * 30 + 4 * 8)
	assert_int(sim.funds).is_equal(20000)
	assert_str(JSON.stringify(sim.lot.to_dict())).is_equal(before)
	sim.editor.build_room(Vector2i(2, 2), Vector2i(4, 4), "floor.wood")
	assert_int(sim.funds).is_equal(20000 - 272)
	assert_int(sim.editor.add_opening(Vector3i(2, 2, 0), "opening.door_wood")["cost"]).is_equal(100)
	assert_int(sim.editor.add_opening(Vector3i(3, 2, 0), "opening.window_large")["cost"]).is_equal(140)
	# Parede com porta: 80% da parede e da porta.
	var edges: Array[Vector3i] = [Vector3i(2, 2, 0)]
	assert_int(sim.editor.erase_walls(edges)["cost"]).is_equal(-(24 + 80))
	var faces: Array[Array] = [[Vector3i(3, 2, 0), "a"], [Vector3i(3, 2, 0), "b"]]
	assert_int(sim.editor.paint(faces, "paint.stripes")["cost"]).is_equal(12)
	var cells: Array[Vector2i] = [Vector2i(2, 2)]
	assert_int(sim.editor.set_floor(cells, "floor.carpet")["cost"]).is_equal(10 - 6)
	var spent: int = 20000 - sim.funds
	assert_int(spent).is_equal(272 + 100 + 140 - 104 + 12 + 4)
	while sim.editor.can_undo():
		assert_str(sim.editor.undo()).is_empty()
	assert_int(sim.funds).is_equal(20000)
	assert_str(JSON.stringify(sim.lot.to_dict())).is_equal(before)


func test_refuses_without_money_through_furniture_or_outside() -> void:
	var sim: WorldSim = _world()
	sim.funds = 10
	assert_str(sim.editor.build_walls(Vector2i(1, 1), Vector2i(4, 1))["error"]).is_equal("Dinheiro insuficiente")
	sim.funds = 20000
	# A cama ocupa (7,3) e (7,4).
	assert_str(sim.editor.build_walls(Vector2i(6, 4), Vector2i(9, 4))["error"]).is_equal("Tem um móvel no caminho")
	assert_str(sim.editor.build_walls(Vector2i(0, 0), Vector2i(30, 0))["error"]).is_equal("Fora do terreno")


func test_painting_needs_a_wall_and_holds_it() -> void:
	var sim: WorldSim = _world()
	assert_str(sim.editor.check_place("obj.painting", Vector2i(9, 7), 0)).is_equal("Precisa de uma parede atrás")
	assert_str(sim.editor.buy("obj.painting", Vector2i(9, 3), 0)).is_empty()
	var edges: Array[Vector3i] = [Vector3i(9, 3, 0)]
	assert_str(sim.editor.erase_walls(edges)["error"]).contains("apoiado")
	assert_str(sim.editor.add_opening(edges[0], "opening.window_small")["error"]).contains("apoiado")


func test_without_door_the_inside_is_unreachable_and_with_door_it_is() -> void:
	var sim: WorldSim = _empty_world()
	sim.editor.build_room(Vector2i(2, 2), Vector2i(6, 6), "floor.wood")
	assert_str(sim.editor.buy("obj.radio", Vector2i(3, 3), 0)).is_equal("Sem acesso para usar")
	sim.editor.add_opening(Vector3i(3, 6, 0), "opening.door_wood")
	assert_str(sim.editor.buy("obj.radio", Vector2i(3, 3), 0)).is_empty()
	var radio: int = sim.editor.last_uid
	sim.editor.remove_opening(Vector3i(3, 6, 0))
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.fun"] = 20.0
	var messages: Array[String] = []
	sim.notified.connect(func(text: String) -> void: messages.append(text))
	assert_bool(sim.order(who.uid, "int.radio.dance", radio)).is_false()
	assert_str("\n".join(messages)).contains("sem caminho")
	sim.editor.add_opening(Vector3i(3, 6, 0), "opening.door_wood")
	assert_bool(sim.order(who.uid, "int.radio.dance", radio)).is_true()
	SimFixture.run(sim, 20)
	assert_that(sim.rooms().room_at(WorldSim.cell_of(who.position))).is_not_null()
	assert_float(who.needs["need.fun"]).is_greater(20.0)


func test_windows_block_the_way_and_doors_are_not_cut_diagonally() -> void:
	var sim: WorldSim = _empty_world()
	sim.editor.build_room(Vector2i(2, 2), Vector2i(4, 4), "floor.wood")
	sim.editor.add_opening(Vector3i(2, 4, 0), "opening.window_small")
	assert_array(sim.path_grid.find_path(Vector2i(2, 6), Vector2i(2, 2))).is_empty()
	sim.editor.add_opening(Vector3i(2, 4, 0), "opening.door_wood")
	var path: Array[Vector2i] = sim.path_grid.find_path(Vector2i(1, 5), Vector2i(2, 2))
	assert_array(path).contains([Vector2i(2, 4), Vector2i(2, 3)])


func test_building_drops_routes_and_life_goes_on() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	var fridge: int = SimFixture.object_uid(sim, "obj.fridge.basic")
	who.needs["need.hunger"] = 30.0
	sim.order(who.uid, "int.fridge.snack", fridge)
	SimFixture.run(sim, 1)
	assert_str(sim.editor.build_walls(Vector2i(8, 7), Vector2i(8, 9))["error"]).is_empty()
	SimFixture.run(sim, 60)
	assert_float(who.needs["need.hunger"]).is_greater(45.0)


## Aceite do projeto: depois de reformar, a autonomia continua se virando.
func test_two_days_alone_after_remodeling() -> void:
	var sim: WorldSim = SimFixture.world(5)
	sim.editor.build_walls(Vector2i(10, 6), Vector2i(10, 9))
	sim.editor.build_room(Vector2i(15, 3), Vector2i(19, 8), "floor.wood")
	sim.editor.add_opening(Vector3i(15, 6, 1), "opening.door_wood")
	assert_str(sim.editor.buy("obj.chess", Vector2i(17, 5), 0)).is_empty()
	var chess: int = sim.editor.last_uid
	var who: ResidentState = SimFixture.resident(sim)
	var used: Dictionary[int, bool] = {}
	for i: int in 2 * SimClock.MINUTES_PER_DAY:
		SimFixture.run(sim, 1)
		for id: String in who.needs:
			assert_float(who.needs[id]).override_failure_message("%s zerou no minuto %d" % [id, sim.minute]).is_greater(5.0)
		if who.current() != null and who.current().phase == SimAction.Phase.PERFORMING:
			used[who.current().target_uid] = true
	assert_bool(used.has(chess)).is_true()


func test_ambience_and_darkness_change_the_mood() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	SimFixture.run(sim, 1)
	assert_bool(who.buffs.has("buff.nice_place")).is_true()
	assert_bool(who.buffs.has("buff.dark")).is_false()
	sim = _empty_world()
	who = SimFixture.resident(sim)
	sim.editor.build_room(Vector2i(8, 6), Vector2i(12, 9), "floor.wood")
	sim.tick(22 * 60)
	assert_bool(who.buffs.has("buff.dark")).is_true()
	assert_str(who.emotion).is_equal("tense")
	assert_str(sim.editor.buy("obj.lamp.floor", Vector2i(11, 8), 0)).is_empty()
	sim.tick(22 * 60 + 1)
	assert_bool(who.buffs.has("buff.dark")).is_false()


func test_cutaway_lowers_front_walls_only() -> void:
	var sim: WorldSim = _empty_world()
	sim.editor.build_room(Vector2i(2, 2), Vector2i(6, 6), "floor.wood")
	var rooms: RoomMap = sim.rooms()
	var view := Vector2(0, 1)  # câmera ao sul
	assert_bool(Cutaway.is_lowered(Vector3i(3, 6, 0), view, rooms)).is_true()
	assert_bool(Cutaway.is_lowered(Vector3i(3, 2, 0), view, rooms)).is_false()
	assert_bool(Cutaway.is_lowered(Vector3i(2, 3, 1), view, rooms)).is_false()
	# Atrás da casa, a parede do fundo também não pode esconder o morador.
	assert_bool(Cutaway.is_lowered(Vector3i(3, 2, 0), view, rooms, Vector2i(3, 0))).is_true()


func test_lot_round_trip_keeps_structure() -> void:
	var sim: WorldSim = _world()
	sim.editor.build_room(Vector2i(16, 3), Vector2i(19, 6), "floor.grass")
	var data: Dictionary = sim.lot.to_dict()
	var errors: Array[String] = []
	var parsed: Variant = JSON.parse_string(JSON.stringify(data))
	var copy := LotState.from_dict(parsed as Dictionary, sim.library, sim.new_uid, errors)
	assert_array(errors).is_empty()
	assert_str(JSON.stringify(copy.to_dict())).is_equal(JSON.stringify(data))
