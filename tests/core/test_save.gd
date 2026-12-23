extends GdUnitTestSuite

const DIR := "user://test_saves/slots"
const PATH := "user://test_saves/round_trip.json"


func before_test() -> void:
	SaveManager.store = SaveStore.new(DIR)
	SaveManager.current_slot = ""


func after_test() -> void:
	for slot: String in [SaveStore.AUTO_SLOT] + SaveStore.MANUAL_SLOTS:
		SaveManager.store.delete(slot)
	SaveManager.store.delete("round_trip")
	for file: String in [PATH, PATH + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	SaveManager.store = SaveStore.new()
	SaveManager.autosave_enabled = false
	GameClock.set_speed(1)


## Um mundo com reforma, compras, cômodo novo e um morador no meio de uma ação.
func _busy_world() -> void:
	SimWorld.new_world(1234)
	GameClock.clock.reset(SimWorld.sim.minute)
	var sim: WorldSim = SimWorld.sim
	sim.editor.build_room(Vector2i(15, 3), Vector2i(19, 8), "floor.carpet")
	sim.editor.add_opening(Vector3i(15, 7, 1), "opening.door_glass")
	sim.editor.paint(sim.editor.room_faces(Vector2i(16, 4)), "paint.flowers")
	sim.editor.buy("obj.chess", Vector2i(17, 5), 1)
	sim.add_resident("Beto", Vector2i(10, 7))
	for i: int in 437:
		GameClock.step_minute()
	var who: ResidentState = sim.residents.values()[0]
	sim.order(who.uid, "int.chess.play", sim.editor.last_uid)
	who.needs["need.fun"] = 33.333333333
	GameClock.step_minute()


## Texto completo do mundo (com todos os bits dos números).
func _world_text() -> String:
	return var_to_str(SimWorld.to_dict())


func test_round_trip_restores_world_clock_and_rng() -> void:
	_busy_world()
	assert_int(SaveManager.save_game(PATH)).is_equal(OK)
	var before: String = _world_text()
	var minute: int = GameClock.absolute_minute
	var expected_next: int = SimWorld.rng.randi()

	SimWorld.new_world(999)
	GameClock.clock.reset(1)
	assert_str(SaveManager.load_game(PATH)).is_empty()
	assert_int(SimWorld.world_seed).is_equal(1234)
	assert_int(GameClock.absolute_minute).is_equal(minute)
	assert_str(_world_text()).is_equal(before)
	assert_int(SimWorld.rng.randi()).is_equal(expected_next)


func test_a_day_after_loading_equals_a_day_without_saving() -> void:
	_busy_world()
	assert_int(SaveManager.save_game(PATH)).is_equal(OK)
	for i: int in SimClock.MINUTES_PER_DAY:
		GameClock.step_minute()
	var straight: String = _world_text()
	assert_str(SaveManager.load_game(PATH)).is_empty()
	for i: int in SimClock.MINUTES_PER_DAY:
		GameClock.step_minute()
	assert_str(_world_text()).is_equal(straight)


func test_bad_files_give_friendly_errors_and_keep_the_world() -> void:
	SimWorld.new_world(42)
	for content: Dictionary in [
		{"save_version": 99, "clock": {"absolute_minute": 1}, "world": {}},
		{"save_version": 0, "clock": {"absolute_minute": 1}, "world": {}},
		{"save_version": 1, "clock": {}, "world": {}},
		{"save_version": 1, "clock": {"absolute_minute": 1}, "world": {"world_seed": "1", "rng_state": "1",
				"next_uid": 3, "active_lot": {"id": "x", "size": [20, 15]}, "residents": [{"position": "aqui"}]}},
	]:
		JsonLoader.write(PATH, content)
		assert_str(SaveManager.load_game(PATH)).is_not_empty()
		assert_int(SimWorld.world_seed).is_equal(42)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string("{ isso não é json")
	file.close()
	assert_str(SaveManager.load_game(PATH)).contains("corrompido")
	assert_str(SaveManager.load_game(DIR.path_join("nada.json"))).contains("não encontrado")


func test_writing_keeps_a_backup_used_when_the_file_breaks() -> void:
	SimWorld.new_world(7)
	assert_int(SaveManager.save_slot("slot_2")).is_equal(OK)
	assert_int(SaveManager.save_slot("slot_2")).is_equal(OK)
	assert_bool(FileAccess.file_exists(SaveManager.store.path("slot_2") + ".bak")).is_true()
	assert_bool(FileAccess.file_exists(SaveManager.store.path("slot_2") + ".tmp")).is_false()
	var file := FileAccess.open(SaveManager.store.path("slot_2"), FileAccess.WRITE)
	file.store_string("lixo")
	file.close()
	SimWorld.new_world(8)
	assert_str(SaveManager.load_slot("slot_2")).is_empty()
	assert_int(SimWorld.world_seed).is_equal(7)


func test_slots_are_listed_with_metadata_and_can_be_deleted() -> void:
	SaveManager.new_game(7)
	assert_str(SaveManager.store.free_slot()).is_equal("slot_1")
	SaveManager.save_slot("slot_1")
	var list: Array[Dictionary] = SaveManager.store.list()
	assert_int(list.size()).is_equal(1)
	assert_str(str(list[0]["meta"]["family"])).is_equal("Casa de Lia")
	assert_str(str(list[0]["meta"]["game_time"])).contains("Dia 1")
	assert_str(SaveManager.store.free_slot()).is_equal("slot_2")
	SaveManager.store.delete("slot_1")
	assert_array(SaveManager.store.list()).is_empty()


func test_autosave_happens_at_game_midnight() -> void:
	SimWorld.new_world(7)
	GameClock.clock.reset(SimClock.MINUTES_PER_DAY - 2)
	SimWorld.sim.minute = GameClock.absolute_minute
	SaveManager.autosave_enabled = true
	GameClock.step_minute()
	assert_bool(SaveManager.store.exists(SaveStore.AUTO_SLOT)).is_false()
	GameClock.step_minute()
	assert_bool(SaveManager.store.exists(SaveStore.AUTO_SLOT)).is_true()


func test_unsaved_changes_are_detected() -> void:
	SaveManager.new_game(3)
	assert_bool(SaveManager.has_unsaved_changes()).is_true()
	SaveManager.save_slot("slot_1")
	assert_bool(SaveManager.has_unsaved_changes()).is_false()
	SimWorld.sim.editor.buy("obj.radio", Vector2i(10, 6), 0)
	assert_bool(SaveManager.has_unsaved_changes()).is_true()
