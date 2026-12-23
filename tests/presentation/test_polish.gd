extends GdUnitTestSuite
## M12: sons, expressões, opções, luz, dedicatória, tutorial e uma semana inteira.


func test_every_event_has_a_sound() -> void:
	var audio: Dictionary = ContentDB.config("config.audio")
	for id: String in ["click", "buy", "sell", "place", "error", "water", "eat", "doorbell", "level_up",
			"birthday", "notify"]:
		var stream: AudioStreamWAV = Synth.sfx((audio["sounds"] as Dictionary)[id] as Dictionary)
		assert_int(stream.data.size()).override_failure_message(id).is_greater(500)
	for station: String in ["calm", "cheerful", "party"]:
		var music: AudioStreamWAV = Synth.music((audio["music"] as Dictionary)[station] as Dictionary)
		assert_int(music.loop_mode).is_equal(AudioStreamWAV.LOOP_FORWARD)
		assert_float(music.get_length()).is_greater(3.0)
	var low: AudioStreamWAV = Synth.speech("Lopi nara!", 160.0, 0.11, 0.4)
	assert_int(low.data.size()).is_greater(2000)
	assert_array(Array(Synth.speech("Lopi nara!", 420.0, 0.11, 0.4).data)).is_not_equal(Array(low.data))


func test_each_emotion_changes_the_face() -> void:
	var emotions: Dictionary = ContentDB.config("config.mood")["emotions"]
	var seen: Array[Dictionary] = []
	var rig: CharacterRig = auto_free(CharacterRig.new())
	for id: String in emotions:
		var face: Dictionary = (emotions[id] as Dictionary).get("face", {})
		assert_bool(face.is_empty()).override_failure_message(id).is_false()
		assert_bool(seen.has(face)).override_failure_message(id).is_false()
		seen.append(face)
		rig.set_expression(face)
	assert_int(seen.size()).is_equal(9)


func test_options_are_written_to_disk() -> void:
	var before: Variant = Settings.get_value("game", "camera_speed", 1.0)
	Settings.option("game", "camera_speed", 1.5)
	var file := ConfigFile.new()
	assert_int(file.load(Settings.PATH)).is_equal(OK)
	assert_float(float(file.get_value("game", "camera_speed", 0.0))).is_equal(1.5)
	Settings.option("game", "camera_speed", before)


func test_dedication_and_tutorial() -> void:
	assert_str(DedicationScreen.read()).is_not_empty()
	var tutorial: Tutorial = auto_free(Tutorial.new())
	add_child(tutorial)
	var done: Variant = Settings.get_value("game", "tutorial_done", false)
	tutorial.start()
	assert_bool(tutorial.visible).is_true()
	for i: int in (ContentDB.config("config.tutorial")["cards"] as Array).size():
		tutorial.advance()
	assert_bool(tutorial.visible).is_false()
	Settings.option("game", "tutorial_done", done)


func test_night_is_darker_than_noon() -> void:
	var keys: Array = ContentDB.config("config.art")["keys"]
	var noon: Dictionary = DayNight.sample(keys, 12.0)
	var night: Dictionary = DayNight.sample(keys, 23.0)
	assert_float(night["sun_energy"]).is_less(float(noon["sun_energy"]))
	assert_float(night["lamps"]).is_equal(1.0)
	assert_float(noon["lamps"]).is_equal(0.0)


func test_family_of_four_lives_a_week() -> void:
	var content: ContentLibrary = SimFixture.library()
	var sim := WorldSim.new(content)
	var members: Array = [{"name": "Ana", "age": "adult", "gender": "f"}, {"name": "Beto", "age": "adult", "gender": "m"},
			{"name": "Caco", "age": "child", "gender": "m"}, {"name": "Duda", "age": "teen", "gender": "f"}]
	assert_array(sim.new_world(21, "lot.sunflower",
			{"family_name": "Semana", "members": members, "relations": []})).is_empty()
	SimFixture.run(sim, 7 * 1440)
	assert_int(sim.household_members().size()).is_equal(4)
	for who: ResidentState in sim.household_members():
		for id: String in who.needs:
			assert_float(who.needs[id]).is_between(0.0, 100.0)
	SimFixture.disconnect_all(sim)
