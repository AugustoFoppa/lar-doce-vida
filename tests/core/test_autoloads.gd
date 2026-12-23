extends GdUnitTestSuite


func test_all_eight_autoloads_exist() -> void:
	for autoload_name: String in ["EventBus", "ContentDB", "GameClock", "SimWorld",
			"SaveManager", "GameState", "Settings", "AudioManager"]:
		assert_object(get_tree().root.get_node_or_null(autoload_name)).is_not_null()


func test_game_state_emits_mode_change() -> void:
	var modes: Array[int] = []
	var listener: Callable = func(mode: int) -> void: modes.append(mode)
	EventBus.mode_changed.connect(listener)
	GameState.set_mode(GameState.Mode.BUILD)
	GameState.set_mode(GameState.Mode.BUILD)
	GameState.set_mode(GameState.Mode.LIVE)
	EventBus.mode_changed.disconnect(listener)
	assert_array(modes).contains_exactly([GameState.Mode.BUILD, GameState.Mode.LIVE])
