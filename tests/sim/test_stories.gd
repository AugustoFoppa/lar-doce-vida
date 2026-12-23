extends GdUnitTestSuite
## G5: acontecimentos e diário.

const Fixture := preload("res://tests/sim/sim_fixture.gd")


func _sim(seed_value: int = 9) -> WorldSim:
	var sim := WorldSim.new(Fixture.library())
	assert_array(sim.new_world(seed_value)).is_empty()
	sim.stories.frequency = "many"
	return sim


## Roda os sorteios das 17h de `days` dias, respondendo a primeira escolha.
func _days(sim: WorldSim, days: int) -> Array[String]:
	var seen: Array[String] = []
	for day: int in days:
		sim.minute = day * SimClock.MINUTES_PER_DAY + 17 * 60
		sim.stories.tick()
		if not sim.stories.pending.is_empty():
			seen.append("%d:%s" % [day, sim.stories.pending["id"]])
			sim.stories.choose(0 if sim.stories.choice_refusal(0).is_empty() else 1)
	return seen


func test_content_is_valid() -> void:
	var content: ContentLibrary = Fixture.library()
	assert_array(content.errors).is_empty()
	assert_int(content.events.size()).is_greater_equal(12)
	for id: String in content.events:
		for choice: Variant in content.events[id]["choices"] as Array:
			assert_int(int((choice as Dictionary).get("cost", 0))).is_less_equal(200)
			for outcome: Variant in (choice as Dictionary)["outcomes"] as Array:
				for effect: Variant in (outcome as Dictionary)["effects"] as Array:
					var data: Dictionary = effect
					if data.has("buff"):
						assert_bool(content.buffs.has(data["buff"])).is_true()
					if data.has("need"):
						assert_bool(content.needs.has(data["need"])).is_true()
					if data.has("skill"):
						assert_bool(content.skills.has(data["skill"])).is_true()
				var next: Dictionary = (outcome as Dictionary).get("follow_up", {})
				if not next.is_empty():
					assert_bool(content.events.has(next["event"])).is_true()


func test_same_seed_same_events_and_cooldown() -> void:
	var first: Array[String] = _days(_sim(), 60)
	assert_array(first).is_equal(_days(_sim(), 60))
	assert_int(first.size()).is_greater(10)
	var last: Dictionary = {}
	for line: String in first:
		var day: int = line.get_slice(":", 0).to_int()
		var id: String = line.get_slice(":", 1)
		if id in ["ev.puppy_owner", "ev.library_plaque"]:
			continue
		if last.has(id):
			assert_int(day - int(last[id])).override_failure_message(id).is_greater_equal(14)
		last[id] = day


func test_none_never_happens() -> void:
	var sim: WorldSim = _sim()
	sim.stories.frequency = "none"
	assert_array(_days(sim, 30)).is_empty()


func test_conditions_and_once() -> void:
	var sim: WorldSim = _sim()
	sim.minute = 17 * 60
	assert_bool(sim.stories.available("ev.group_work")).is_false()
	assert_bool(sim.stories.available("ev.painting_contest")).is_false()
	assert_bool(sim.stories.available("ev.puppy_owner")).is_false()
	assert_bool(sim.stories.available("ev.old_note")).is_false()
	sim.minute = 5 * SimClock.MINUTES_PER_DAY
	assert_bool(sim.stories.available("ev.old_note")).is_true()
	sim.stories.history["ev.old_note"] = 0
	sim.minute = 40 * SimClock.MINUTES_PER_DAY
	assert_bool(sim.stories.available("ev.old_note")).is_false()


func test_funds_never_go_negative_and_follow_up_comes() -> void:
	var sim: WorldSim = _sim()
	sim.minute = 17 * 60
	sim.funds = 10
	sim.stories._start("ev.puppy", RandomNumberGenerator.new(), 0)
	assert_str(sim.stories.choice_refusal(0)).is_not_empty()
	assert_str(sim.stories.choose(0)).is_empty()
	sim.funds = 40
	assert_str(sim.stories.choose(0)).is_not_empty()
	assert_int(sim.funds).is_equal(0)
	sim.stories.frequency = "few"
	sim.minute = 3 * SimClock.MINUTES_PER_DAY + 17 * 60
	sim.stories.tick()
	assert_str(str(sim.stories.pending.get("id", ""))).is_equal("ev.puppy_owner")


func test_diary_records_milestones_keeps_them_and_survives_save() -> void:
	var sim: WorldSim = _sim()
	var who: ResidentState = sim.household_members()[0]
	sim.life.grow_up(who)
	assert_str(str(sim.diary.entries.back()["kind"])).is_equal("stage")
	for i: int in 600:
		sim.diary.add("event", "nada %d" % i)
	assert_int(sim.diary.entries.size()).is_equal(500)
	assert_str(str(sim.diary.entries[0]["kind"])).is_equal("stage")
	assert_int(sim.diary.of(who.name).size()).is_equal(1)
	sim.minute = 17 * 60
	sim.stories._start("ev.blackout", RandomNumberGenerator.new(), 0)
	var other := WorldSim.new(sim.library)
	assert_array(other.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)).is_empty()
	assert_int(other.diary.entries.size()).is_equal(500)
	assert_str(str(other.stories.pending["id"])).is_equal("ev.blackout")
	var old := WorldSim.new(sim.library)
	var data: Dictionary = sim.to_dict()
	data.erase("diary")
	data.erase("stories")
	assert_array(old.load_dict(JSON.parse_string(JSON.stringify(data)) as Dictionary)).is_empty()
	assert_array(old.diary.entries).is_empty()
