extends GdUnitTestSuite
## M13: bichinhos.


func _world(seed_value: int = 1) -> WorldSim:
	return SimFixture.world(seed_value)


func _adopt(sim: WorldSim, species: String, personality: String = "cuddly") -> PetState:
	return sim.pets.adopt({"species": species, "name": "Teste", "personality": personality})


func _put(sim: WorldSim, def_id: String) -> void:
	var def: ObjectDef = sim.library.objects[def_id]
	var from: Vector2i = WorldSim.cell_of(SimFixture.resident(sim).position)
	for radius: int in range(1, 10):
		for dy: int in range(-radius, radius + 1):
			for dx: int in range(-radius, radius + 1):
				if sim.editor.check_place(def_id, from + Vector2i(dx, dy), 0).is_empty():
					sim.lot.place_object(def, sim.new_uid(), from + Vector2i(dx, dy), 0)
					sim.lot_changed([])
					return
	fail("sem espaço para " + def_id)


func test_adoption_costs_and_limit() -> void:
	var sim: WorldSim = _world()
	var funds: int = sim.funds
	for i: int in 3:
		assert_object(_adopt(sim, "dog")).is_not_null()
	assert_int(sim.funds).is_equal(funds - 600)
	assert_object(_adopt(sim, "cat")).is_null()
	assert_int(sim.pets.pets.size()).is_equal(3)
	assert_int(sim.household_members().size()).is_equal(1)


func test_pet_alone_three_days_with_bowl_and_litter() -> void:
	for seed_value: int in [1, 5]:
		var sim: WorldSim = _world(seed_value)
		var who: ResidentState = SimFixture.resident(sim)
		for id: String in ["obj.pet.bowl", "obj.pet.litter"]:
			_put(sim, id)
		var cat: PetState = _adopt(sim, "cat", "playful")
		var dog: PetState = _adopt(sim, "dog", "sleepy")
		sim.autonomy_level = WorldSim.Autonomy.OFF
		var zero: Dictionary[String, int] = {}
		for i: int in 3 * SimClock.MINUTES_PER_DAY:
			sim.tick(sim.minute + 1)
			for need: String in who.needs:
				who.needs[need] = 80.0
			for pet: PetState in [cat, dog]:
				assert_int(pet.path_index).is_less_equal(pet.path.size())
				for need: String in ["hunger", "energy", "bladder"]:
					var key: String = pet.species + need
					zero[key] = zero.get(key, 0) + 1 if pet.needs[need] <= 0.0 else 0
					assert_int(zero[key]).override_failure_message("%s zerado (semente %d, minuto %d)" % [key, seed_value, sim.minute]).is_less_equal(30)
		assert_float(cat.needs["hunger"]).is_greater(20.0)


func test_interactions_change_pet_and_resident() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var dog: PetState = _adopt(sim, "dog")
	dog.needs["affection"] = 30.0
	dog.needs["fun"] = 30.0
	who.needs["need.fun"] = 40.0
	assert_bool(sim.order(who.uid, "int.pet.play", dog.uid)).is_true()
	SimFixture.run_until_idle(sim, who, 200)
	assert_float(dog.needs["affection"]).is_greater(40.0)
	assert_float(dog.needs["fun"]).is_greater(55.0)
	assert_float(who.needs["need.fun"]).is_greater(50.0)
	assert_float(dog.bond(who.uid)).is_equal(8.0)
	assert_bool(sim.order(who.uid, "int.pet.trick", dog.uid)).is_true()
	SimFixture.run_until_idle(sim, who, 200)
	assert_int(dog.tricks).is_equal(1)
	dog.needs["bladder"] = 20.0
	var xp: float = who.skills.get("skill.fitness", 0.0)
	assert_bool(sim.order(who.uid, "int.pet.walk", dog.uid)).is_true()
	SimFixture.run_until_idle(sim, who, 300)
	assert_float(dog.needs["bladder"]).is_greater(90.0)
	assert_float(who.skills.get("skill.fitness", 0.0)).is_equal(xp + 30.0)
	var cat: PetState = _adopt(sim, "cat")
	assert_bool(sim.order(who.uid, "int.pet.walk", cat.uid)).is_false()


func test_residents_care_and_clean_on_their_own() -> void:
	var sim: WorldSim = _world(3)
	var who: ResidentState = SimFixture.resident(sim)
	var cat: PetState = _adopt(sim, "cat")
	sim.pets.make_mess(cat)
	assert_object(sim.lot.find_object("obj.pet.mess")).is_not_null()
	cat.needs["affection"] = 5.0
	for i: int in 2 * SimClock.MINUTES_PER_DAY:
		sim.tick(sim.minute + 1)
		if cat.bond(who.uid) > 0.0 and sim.lot.find_object("obj.pet.mess") == null:
			break
	assert_float(cat.bond(who.uid)).is_greater(0.0)
	assert_object(sim.lot.find_object("obj.pet.mess")).is_null()


func test_save_keeps_pets_and_bond() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	var dog: PetState = _adopt(sim, "dog", "naughty")
	dog.bonds[who.uid] = 72.0
	SimFixture.run(sim, 500)
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var other: WorldSim = _world(9)
	assert_array(other.load_dict(data)).is_empty()
	assert_dict(other.pets.pets[dog.uid].to_dict()).is_equal(dog.to_dict())
	SimFixture.run(sim, 700)
	SimFixture.run(other, 700)
	assert_str(JSON.stringify(other.to_dict())).is_equal(JSON.stringify(sim.to_dict()))


func test_family_draft_brings_pets() -> void:
	var content: ContentLibrary = SimFixture.library()
	var draft := FamilyDraft.new(content, 3)
	draft.add_pet("dog")
	draft.add_pet("cat")
	assert_array(draft.errors()).is_empty()
	var sim := WorldSim.new(content)
	sim.new_world(3, "lot.jasmine", draft.spec)
	assert_int(sim.pets.pets.size()).is_equal(2)
