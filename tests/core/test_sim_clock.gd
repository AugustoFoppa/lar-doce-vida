extends GdUnitTestSuite


func _clock(speed: int) -> SimClock:
	var clock := SimClock.new()
	clock.set_speed(speed)
	return clock


func test_speeds_are_canonical() -> void:
	var clock := SimClock.new()
	clock.configure(ContentDB.config("config.time"))
	assert_array(clock.speeds).contains_exactly([0.0, 1.0, 3.0, 6.0, 30.0])


func test_one_real_second_per_speed() -> void:
	for pair: Array in [[0, 0], [1, 1], [2, 3], [3, 6], [4, 30]]:
		var clock: SimClock = _clock(pair[0])
		var total: int = 0
		for frame: int in 60:
			total += clock.consume(1.0 / 60.0)
		assert_int(total).is_equal(pair[1])


func test_long_frame_is_capped() -> void:
	var clock: SimClock = _clock(4)
	assert_int(clock.consume(10.0)).is_equal(clock.max_ticks_per_frame)
	assert_int(clock.consume(0.0)).is_equal(1)
	assert_int(clock.consume(0.0)).is_equal(0)


func test_hour_and_day() -> void:
	var clock := SimClock.new()
	clock.reset(SimClock.MINUTES_PER_DAY * 2 + 8 * 60 + 5)
	assert_int(clock.day()).is_equal(2)
	assert_int(clock.hour()).is_equal(8)
	assert_int(clock.minute_of_hour()).is_equal(5)


func test_game_clock_ticks_world_and_emits_signals() -> void:
	var previous: int = GameClock.absolute_minute
	GameClock.clock.reset(SimClock.MINUTES_PER_DAY - 1)
	var ticks_before: int = SimWorld.ticks_processed
	var days: Array[int] = []
	var listener: Callable = func(day: int) -> void: days.append(day)
	GameClock.day_changed.connect(listener)
	GameClock.step_minute()
	GameClock.day_changed.disconnect(listener)
	assert_int(SimWorld.ticks_processed).is_equal(ticks_before + 1)
	assert_array(days).contains_exactly([1])
	GameClock.clock.reset(previous)
