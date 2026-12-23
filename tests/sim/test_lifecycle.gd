extends GdUnitTestSuite
## M9: idades, bebês, gravidez, adoção, genética e despedida.

const DAY: int = 24 * 60

var _library: ContentLibrary


func before() -> void:
	_library = SimFixture.library()


func _world(ages: Array[String] = ["young", "young"], seed_value: int = 5) -> WorldSim:
	var members: Array = []
	for i: int in ages.size():
		members.append({"name": "P%d" % i, "age": ages[i], "traits": []})
	var sim := WorldSim.new(_library)
	assert_array(sim.new_world(seed_value, "lot.sunflower", {"family_name": "Teste", "members": members, "relations": []})).is_empty()
	return sim


func _people(sim: WorldSim) -> Array[ResidentState]:
	return sim.household_members()


func _couple(sim: WorldSim) -> void:
	var people: Array[ResidentState] = _people(sim)
	sim.relations.change(people[0].uid, people[1].uid, 80.0, 80.0, sim.minute)
	sim.relations.set_bond(people[0].uid, people[1].uid, "married")


func _run(sim: WorldSim, minutes: int) -> void:
	for i: int in minutes:
		sim.tick(sim.minute + 1)


func _copy(sim: WorldSim) -> WorldSim:
	return QaHelpers.round_trip(sim)


func test_ages_advance_on_table_days() -> void:
	var sim: WorldSim = _world(["child", "adult"])
	var kid: ResidentState = _people(sim)[0]
	_run(sim, 6 * DAY)
	assert_str(kid.age).is_equal("child")
	_run(sim, DAY)
	assert_str(kid.age).is_equal("teen")
	assert_int(kid.age_days).is_equal(0)


func test_aging_off_and_duration() -> void:
	var sim: WorldSim = _world(["child", "adult"])
	sim.life.aging = false
	_run(sim, 10 * DAY)
	assert_str(_people(sim)[0].age).is_equal("child")
	sim.life.aging = true
	sim.life.duration = 0.5
	_run(sim, 4 * DAY)
	assert_str(_people(sim)[0].age).is_equal("teen")


func test_death_is_off_by_default_and_gentle_when_on() -> void:
	var sim: WorldSim = _world(["elder", "adult"])
	var elder: ResidentState = _people(sim)[0]
	elder.age_days = 50
	_run(sim, DAY)
	assert_bool(sim.residents.has(elder.uid)).is_true()
	sim.life.death = true
	_run(sim, DAY)
	assert_bool(sim.residents.has(elder.uid)).is_false()
	assert_int(sim.life.memorial.size()).is_equal(1)
	assert_int(_copy(sim).life.memorial.size()).is_equal(1)


func test_last_adult_stays() -> void:
	var sim: WorldSim = _world(["elder", "child"])
	sim.life.death = true
	_people(sim)[0].age_days = 50
	_run(sim, DAY)
	assert_int(_people(sim).size()).is_equal(2)


func test_elder_retires_with_pension() -> void:
	var sim: WorldSim = _world(["adult", "adult"])
	var who: ResidentState = _people(sim)[0]
	sim.work.hire(who, _library.careers.keys()[0])
	sim.life.grow_up(who)
	assert_str(who.age).is_equal("elder")
	assert_bool(who.retired).is_true()
	assert_int(sim.work.pension(who)).is_greater(0)


func test_try_baby_refusals() -> void:
	var sim: WorldSim = _world()
	var people: Array[ResidentState] = _people(sim)
	var bed: ObjectState = sim.lot.find_object("obj.bed.double")
	assert_str(sim.life.try_refusal(people[0], bed)).is_not_empty()
	_couple(sim)
	assert_str(sim.life.try_refusal(people[0], bed)).is_empty()
	people[1].age = "teen"
	assert_str(sim.life.try_refusal(people[0], bed)).is_not_empty()


func test_full_household_blocks_babies() -> void:
	var sim: WorldSim = _world(["young", "young", "adult", "adult", "teen", "teen", "child", "child"])
	_couple(sim)
	var bed: ObjectState = sim.lot.find_object("obj.bed.double")
	assert_str(sim.life.try_refusal(_people(sim)[0], bed)).is_equal("Família cheia")
	assert_str(sim.life.adoption_refusal()).is_equal("Família cheia")
	var funds: int = sim.funds
	assert_object(sim.life.adopt(_people(sim)[0])).is_null()
	assert_int(sim.funds).is_equal(funds)


func test_try_baby_in_bed_then_pregnancy_saves_and_birth() -> void:
	var sim: WorldSim = _world()
	_couple(sim)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var people: Array[ResidentState] = _people(sim)
	var bed: ObjectState = sim.lot.find_object("obj.bed.double")
	for attempt: int in 6:
		assert_bool(sim.order(people[0].uid, "int.bed.try_baby", bed.uid)).is_true()
		_run(sim, 5)
		var middle: WorldSim = _copy(sim)
		assert_str(QaHelpers.snapshot(middle)).is_equal(QaHelpers.snapshot(sim))
		_run(sim, 60)
		assert_object(people[0].current()).is_null()
		assert_object(people[1].current()).is_null()
		if people.any(func(w: ResidentState) -> bool: return w.pregnant_until > 0):
			break
	assert_bool(people.any(func(w: ResidentState) -> bool: return w.pregnant_until > 0)).is_true()
	assert_int(sim.life.household_size()).is_equal(3)
	sim.autonomy_level = WorldSim.Autonomy.FULL
	_run(sim, DAY)
	var copy: WorldSim = _copy(sim)
	_run(sim, 2 * DAY + 60)
	_run(copy, 2 * DAY + 60)
	assert_int(_people(sim).size()).is_equal(3)
	assert_str(_people(sim)[2].age).is_equal("baby")
	assert_str(QaHelpers.snapshot(copy)).is_equal(QaHelpers.snapshot(sim))
	assert_str(sim.relations.kinship(_people(sim)[0].uid, _people(sim)[2].uid)).is_not_empty()
	assert_object(sim.life.crib_of(_people(sim)[2].uid)).is_not_null()


func test_baby_is_cared_for_over_days() -> void:
	var sim: WorldSim = _world()
	sim.life.aging = false
	var baby: ResidentState = sim.life.adopt(_people(sim)[0])
	var needs: Array[String] = ["need.hunger", "need.hygiene", "need.social"]
	var zero: Dictionary = {}
	var worst: int = 0
	var lowest: float = 100.0
	var cared: int = 0
	for minute: int in 4 * DAY:
		sim.tick(sim.minute + 1)
		for id: String in needs:
			zero[id] = int(zero.get(id, 0)) + 1 if baby.needs[id] <= 0.5 else 0
			worst = maxi(worst, zero[id])
			lowest = minf(lowest, baby.needs[id])
		for who: ResidentState in _people(sim):
			if who.current() != null and who.current().target_uid == baby.uid:
				cared += 1
	print("bebê: pior zero %d min, mínimo %.1f, minutos de cuidado %d" % [worst, lowest, cared])
	assert_int(worst).is_less(120)
	assert_int(cared).is_greater(0)
	assert_str(_copy(sim).residents[baby.uid].age).is_equal("baby")


func test_baby_becomes_child_and_leaves_crib() -> void:
	var sim: WorldSim = _world()
	var baby: ResidentState = sim.life.adopt(_people(sim)[0])
	_run(sim, 3 * DAY)
	assert_str(baby.age).is_equal("child")
	assert_object(sim.life.crib_of(baby.uid)).is_null()
	assert_bool(sim.path_grid.is_walkable(WorldSim.cell_of(baby.position))).is_true()


func test_genetics_mix_parents() -> void:
	var a := CharacterAppearance.from_dict({"skin_color": "f0c8a0", "hair_color": "201008", "eye_color": "303030"})
	var b := CharacterAppearance.from_dict({"skin_color": "603820", "hair_color": "c08030", "eye_color": "406080"})
	var rng := RandomNumberGenerator.new()
	for i: int in 30:
		rng.seed = i
		var child := CharacterAppearance.from_dict(Lifecycle.mix(_library, rng, a, b))
		assert_bool(child.hair_color.to_html(false) in [a.hair_color.to_html(false), b.hair_color.to_html(false)]).is_true()
		assert_bool(child.eye_color.to_html(false) in [a.eye_color.to_html(false), b.eye_color.to_html(false)]).is_true()
		assert_float(child.skin_color.r).is_between(b.skin_color.r, a.skin_color.r)


func test_three_weeks_with_careers_baby_and_aging() -> void:
	var sim: WorldSim = _world(["young", "adult", "teen"], 11)
	var people: Array[ResidentState] = _people(sim)
	sim.work.hire(people[0], "career.tech")
	sim.work.hire(people[1], _library.careers.keys()[0])
	sim.economy.auto_pay = true
	sim.life.adopt(people[0])
	var out: Dictionary = {}
	var longest_out: int = 0
	for minute: int in 21 * DAY:
		sim.tick(sim.minute + 1)
		for who: ResidentState in _people(sim):
			out[who.uid] = int(out.get(who.uid, 0)) + 1 if not who.off_lot.is_empty() else 0
			longest_out = maxi(longest_out, out[who.uid])
		if minute == 9 * DAY + 11 * 60:
			var middle: WorldSim = _copy(sim)
			assert_str(QaHelpers.snapshot(middle)).is_equal(QaHelpers.snapshot(sim))
	var ages: Array = _people(sim).map(func(w: ResidentState) -> String: return w.age)
	print("três semanas: ƒ %d, dívida %d, maior ausência %d min, idades %s" % [sim.funds, sim.economy.debt, longest_out, ages])
	assert_int(longest_out).is_less(DAY)
	assert_int(sim.economy.debt).is_equal(0)
	assert_int(_people(sim).size()).is_equal(4)
	assert_bool("baby" in ages).is_false()
