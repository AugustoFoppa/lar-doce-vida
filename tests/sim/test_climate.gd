extends GdUnitTestSuite
## M14: estações e clima.


func _outdoor_cell(sim: WorldSim) -> Vector2i:
	for y: int in range(sim.lot.grid.size.y - 1, 0, -1):
		for x: int in sim.lot.grid.size.x:
			var cell := Vector2i(x, y)
			if sim.climate.is_outdoor(cell) and sim.path_grid.is_walkable(cell):
				return cell
	return Vector2i(-1, -1)


## Primeiro dia (a partir de `from`) que satisfaz a condição.
func _day_where(sim: WorldSim, test: Callable) -> int:
	for day: int in 400:
		if test.call(sim.climate.weather(day)):
			return day
	return -1


func _go_to(sim: WorldSim, day: int, hour: int = 12) -> void:
	sim.minute = day * SimClock.MINUTES_PER_DAY + hour * 60


func test_season_changes_every_seven_days() -> void:
	var sim: WorldSim = SimFixture.world(1)
	var expected: Array[String] = ["spring", "summer", "autumn", "winter", "spring"]
	for i: int in 5:
		assert_str(sim.climate.season_of(i * 7)).is_equal(expected[i])
		assert_str(sim.climate.season_of(i * 7 + 6)).is_equal(expected[i])
	sim.climate.season_length = 14
	assert_str(sim.climate.season_of(13)).is_equal("spring")
	assert_str(sim.climate.season_of(14)).is_equal("summer")
	sim.climate.locked = "winter"
	assert_str(sim.climate.season_of(3)).is_equal("winter")


func test_weather_distribution_within_five_percent() -> void:
	var sim: WorldSim = SimFixture.world(12)
	for season: String in ["spring", "summer", "autumn", "winter"]:
		sim.climate.locked = season
		var data: Dictionary = sim.climate.rules()["seasons"][season]
		var counts: Dictionary[String, int] = {}
		var hot: int = 0
		for day: int in 10000:
			var weather: Dictionary = sim.climate.weather(day)
			counts[weather["sky"]] = counts.get(weather["sky"], 0) + 1
			hot += 1 if int(weather["temp"]) >= 30 else 0
			assert_int(weather["temp"]).is_between(2, 34)
		for sky: String in data["weather"]:
			var share: float = counts.get(sky, 0) / 100.0
			assert_float(share).override_failure_message("%s %s = %f" % [season, sky, share]) \
					.is_equal_approx(float(data["weather"][sky]), 5.0)
		if season == "summer":
			assert_float(hot / 100.0).is_equal_approx(14.0, 5.0)


func test_effects_only_outdoors() -> void:
	var sim: WorldSim = SimFixture.world(2)
	var who: ResidentState = SimFixture.resident(sim)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var outside: Vector2i = _outdoor_cell(sim)
	var inside: Vector2i = WorldSim.cell_of(who.position)
	assert_bool(sim.climate.is_outdoor(inside)).is_false()
	_go_to(sim, _day_where(sim, func(w: Dictionary) -> bool: return w["sky"] == "rain"))
	assert_float(sim.climate.affect(who, "need.hygiene", 0.1)).is_equal_approx(0.1, 0.001)
	who.position = WorldSim.cell_center(outside)
	assert_float(sim.climate.affect(who, "need.hygiene", 0.1)).is_equal_approx(0.3, 0.001)
	_go_to(sim, _day_where(sim, func(w: Dictionary) -> bool: return int(w["temp"]) >= 30))
	assert_float(sim.climate.affect(who, "need.energy", 1.0)).is_equal_approx(1.2, 0.001)
	BuffSystem.update(who, sim.library, sim.surroundings(who))
	assert_bool(who.buffs.has("buff.hot")).is_true()
	who.position = WorldSim.cell_center(inside)
	assert_float(sim.climate.affect(who, "need.energy", 1.0)).is_equal_approx(1.0, 0.001)
	BuffSystem.update(who, sim.library, sim.surroundings(who))
	assert_bool(who.buffs.has("buff.hot")).is_false()


func test_fireplace_and_holiday_buffs() -> void:
	var sim: WorldSim = SimFixture.world(2)
	var who: ResidentState = SimFixture.resident(sim)
	_go_to(sim, _day_where(sim, func(w: Dictionary) -> bool: return int(w["temp"]) <= 8))
	BuffSystem.update(who, sim.library, sim.surroundings(who))
	assert_bool(who.buffs.has("buff.cozy")).is_false()
	var cell: Vector2i = WorldSim.cell_of(who.position)
	var placed: bool = false
	for radius: int in range(1, 6):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				var at: Vector2i = cell + Vector2i(dx, dy)
				if not placed and sim.rooms().room_at(at) == sim.rooms().room_at(cell) \
						and sim.editor.check_place("obj.fireplace", at, 0).is_empty():
					placed = sim.lot.place_object(sim.library.objects["obj.fireplace"], sim.new_uid(), at, 0) != null
					sim.lot.revision += 1
	assert_bool(placed).is_true()
	BuffSystem.update(who, sim.library, sim.surroundings(who))
	assert_bool(who.buffs.has("buff.cozy")).is_true()
	_go_to(sim, 3)  # Festa das Flores: dia 4 da primavera
	assert_str(str(sim.climate.holiday(3)["id"])).is_equal("flowers")
	BuffSystem.update(who, sim.library, sim.surroundings(who))
	assert_bool(who.buffs.has("buff.holiday")).is_true()


func test_weather_activities_and_snowman_melts() -> void:
	var sim: WorldSim = SimFixture.world(4)
	var who: ResidentState = SimFixture.resident(sim)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var outside: Vector2i = _outdoor_cell(sim)
	_go_to(sim, 0)
	if sim.climate.sky() != "rain":
		assert_bool(sim.order(who.uid, "int.weather.puddles", 0, outside)).is_false()
	var snow_day: int = _day_where(sim, func(w: Dictionary) -> bool: return w["sky"] == "snow")
	_go_to(sim, snow_day, 9)
	who.needs["need.fun"] = 30.0
	assert_array(sim.weather_options(who.uid, outside).map(func(o: Dictionary) -> String: return o["id"])) \
			.contains(["int.weather.snowman"])
	assert_bool(sim.order(who.uid, "int.weather.snowman", 0, outside)).is_true()
	SimFixture.run_until_idle(sim, who, 200)
	assert_object(sim.lot.find_object("obj.snowman")).is_not_null()
	assert_float(who.needs["need.fun"]).is_greater(60.0)
	var sunny: int = -1
	for day: int in range(snow_day + 1, snow_day + 200):
		if sim.climate.weather(day)["sky"] == "sunny":
			sunny = day
			break
	_go_to(sim, sunny, 11)
	SimFixture.run(sim, 70)
	assert_object(sim.lot.find_object("obj.snowman")).is_null()


func test_kiddie_pool_only_when_warm() -> void:
	var sim: WorldSim = SimFixture.world(4)
	var who: ResidentState = SimFixture.resident(sim)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var outside: Vector2i = _outdoor_cell(sim)
	var pool: ObjectState = sim.lot.place_object(sim.library.objects["obj.pool.kids"], sim.new_uid(),
			outside + Vector2i(1, -1), 0)
	assert_object(pool).is_not_null()
	sim.lot_changed([])
	sim.climate.locked = "winter"
	assert_bool(sim.order(who.uid, "int.pool.splash", pool.uid)).is_false()
	sim.climate.locked = "summer"
	_go_to(sim, _day_where(sim, func(w: Dictionary) -> bool: return w["sky"] == "sunny"))
	who.needs["need.fun"] = 30.0
	assert_bool(sim.order(who.uid, "int.pool.splash", pool.uid)).is_true()
	SimFixture.run_until_idle(sim, who, 200)
	assert_float(who.needs["need.fun"]).is_greater(50.0)


## Simulação longa: uma família com bichinhos atravessa um ano inteiro.
func test_year_with_pets_and_seasons() -> void:
	var sim: WorldSim = SimFixture.world(8)
	var who: ResidentState = SimFixture.resident(sim)
	sim.life.aging = false
	for spec: Dictionary in [{"species": "dog", "name": "A", "personality": "naughty"},
			{"species": "cat", "name": "B", "personality": "playful"}]:
		sim.pets.adopt(spec)
	for def_id: String in ["obj.pet.bowl", "obj.pet.litter"]:
		var cell: Vector2i = _outdoor_cell(sim) + Vector2i(1 if def_id.ends_with("bowl") else 3, 0)
		assert_object(sim.lot.place_object(sim.library.objects[def_id], sim.new_uid(), cell, 0)).is_not_null()
	sim.lot_changed([])
	var seasons: Dictionary[String, bool] = {}
	var low: int = 0
	for i: int in 28 * SimClock.MINUTES_PER_DAY:
		sim.tick(sim.minute + 1)
		seasons[sim.climate.season()] = true
		for need: String in who.needs:
			low = low + 1 if need == "need.hunger" and who.needs[need] <= 0.0 else low
	assert_int(seasons.size()).is_equal(4)
	assert_int(low).is_less(60)
	assert_int(who.queue.size()).is_less(9)
	for pet: PetState in sim.pets.pets.values():
		assert_float(pet.needs["hunger"]).is_greater(0.0)
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var other: WorldSim = SimFixture.world(1)
	assert_array(other.load_dict(data)).is_empty()
	SimFixture.run(sim, 300)
	SimFixture.run(other, 300)
	assert_str(JSON.stringify(other.to_dict())).is_equal(JSON.stringify(sim.to_dict()))
