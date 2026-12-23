extends GdUnitTestSuite
## G2: legado.

const Fixture := preload("res://tests/sim/sim_fixture.gd")


func _sim() -> WorldSim:
	var sim := WorldSim.new(Fixture.library())
	assert_array(sim.new_world(11)).is_empty()
	sim.stories.frequency = "none"
	sim.funds = 100000
	return sim


## O herdeiro atual adota, o filho cresce, é escolhido e assume.
func _next_generation(sim: WorldSim) -> ResidentState:
	var child: ResidentState = sim.life.adopt(sim.residents[sim.legacy.heir_uid])
	assert_object(child).is_not_null()
	sim.legacy.sync()
	while not child.age in LegacyService.GROWN:
		sim.life.grow_up(child)
	sim.legacy.sync()
	assert_str(sim.legacy.pending()).is_equal("heir")
	assert_str(sim.legacy.choose_heir(child.uid)).is_empty()
	return child


func test_three_generations_keep_everyone_in_the_book() -> void:
	var sim: WorldSim = _sim()
	var founder: ResidentState = sim.household_members()[0]
	founder.age = "adult"
	founder.skills["skill.cooking"] = sim.skills.total_for(6)
	var others: int = sim.household_members().size() - 1
	assert_str(sim.legacy.start(founder.uid)).is_empty()
	assert_bool(sim.life.aging).is_true()
	var second: ResidentState = _next_generation(sim)
	assert_int(sim.legacy.generation).is_equal(2)
	assert_int(sim.skills.level_of(second, "skill.cooking")).is_equal(1)
	assert_str(sim.legacy.pending()).is_equal("relic")
	assert_str(sim.legacy.choose_relic("obj.relic.clock")).is_empty()
	var relic: ObjectState = sim.lot.find_object("obj.relic.clock")
	assert_str(relic.label).is_equal("Relógio de %s" % founder.name)
	assert_str(sim.editor.sell(relic.uid)).is_not_empty()
	# O fundador parte e fica no livro.
	sim.legacy.mark(founder.uid, "memory")
	sim.remove_resident(founder)
	for who: ResidentState in sim.household_members():
		if who.uid != second.uid:
			sim.remove_resident(who)
	_next_generation(sim)
	sim.legacy.choose_relic("obj.relic.vase")
	_next_generation(sim)
	assert_int(sim.legacy.generation).is_equal(4)
	assert_int(sim.legacy.book.size()).is_equal(others + 4)
	assert_str(str(sim.legacy.entry(founder.uid)["status"])).is_equal("memory")
	assert_bool(sim.legacy.certificate_pending).is_true()
	assert_object(sim.lot.find_object("obj.reward.family_tree")).is_not_null()
	Fixture.run(sim, SimClock.MINUTES_PER_DAY)
	var other := WorldSim.new(sim.library)
	assert_array(other.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)).is_empty()
	var plain := func(d: Dictionary) -> Variant: return JSON.parse_string(JSON.stringify(d))
	assert_dict(plain.call(other.legacy.to_dict()) as Dictionary).is_equal(plain.call(sim.legacy.to_dict()) as Dictionary)
	assert_str(other.lot.find_object("obj.relic.clock").label).is_equal("Relógio de %s" % founder.name)


func test_move_out_keeps_the_sibling_in_the_tree() -> void:
	var sim: WorldSim = _sim()
	var founder: ResidentState = sim.household_members()[0]
	founder.age = "adult"
	sim.legacy.start(founder.uid)
	var first: ResidentState = sim.life.adopt(founder)
	var second: ResidentState = sim.life.adopt(founder)
	sim.legacy.sync()
	for child: ResidentState in [first, second]:
		while child.age != "young":
			sim.life.grow_up(child)
	sim.legacy.sync()
	assert_str(sim.legacy.choose_heir(first.uid)).is_empty()
	assert_str(sim.legacy.move_out(first.uid)).is_not_empty()
	assert_str(sim.legacy.move_out(second.uid)).is_empty()
	assert_bool(sim.residents.has(second.uid)).is_false()
	assert_str(str(sim.legacy.entry(second.uid)["status"])).is_equal("moved")


func test_points_never_repeat() -> void:
	var sim: WorldSim = _sim()
	sim.legacy.score("marriage")
	assert_int(sim.legacy.points).is_equal(0)
	sim.legacy.start(sim.legacy.founders()[0].uid)
	sim.legacy.score("marriage")
	sim.legacy.score("marriage")
	sim.legacy.score("aspiration", "a")
	sim.legacy.score("aspiration", "a")
	sim.legacy.score("aspiration", "b")
	assert_int(sim.legacy.points).is_equal(25)
	sim.legacy.generation = 2
	sim.legacy.score("marriage")
	sim.legacy.score("aspiration", "a")
	assert_int(sim.legacy.points).is_equal(30)


func test_keepsakes_move_with_the_family() -> void:
	var sim: WorldSim = _sim()
	sim.place_near_family(sim.library.objects["obj.relic.clock"])
	var slot: String = ""
	for id: String in sim.town.lots:
		if id != sim.town.home_id and sim.town.move_refusal(id).is_empty():
			slot = id
	assert_str(slot).is_not_empty()
	assert_str(sim.town.move(slot)).is_empty()
	assert_object(sim.lot.find_object("obj.relic.clock")).is_not_null()


func test_old_save_has_no_legacy() -> void:
	var sim: WorldSim = _sim()
	var data: Dictionary = sim.to_dict()
	data.erase("legacy")
	var other := WorldSim.new(sim.library)
	assert_array(other.load_dict(JSON.parse_string(JSON.stringify(data)) as Dictionary)).is_empty()
	assert_bool(other.legacy.active).is_false()
