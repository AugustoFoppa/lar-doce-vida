extends GdUnitTestSuite
## Regressões dos BUG-004, 005, 006, 008 e 009 e das observações do QA.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _family(lot: String = "lot.jasmine", members: Array = [{"name": "Ana", "age": "adult", "gender": "f"}],
		pets: Array = []) -> WorldSim:
	var sim := WorldSim.new(_content)
	assert_array(sim.new_world(3, lot, {"family_name": "Teste", "members": members, "relations": [], "pets": pets})).is_empty()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	return sim


func _messages(sim: WorldSim) -> Array[String]:
	var list: Array[String] = []
	sim.notified.connect(func(text: String) -> void: list.append(text))
	return list


func _hire(sim: WorldSim, who: ResidentState) -> void:
	sim.work.hire(who, str(_content.careers.keys()[0]))


func _assert_home(sim: WorldSim) -> void:
	assert_bool(sim.town.at_home()).is_true()
	for who: ResidentState in sim.household_members():
		assert_str(who.off_lot).override_failure_message(who.name).is_empty()


# --- BUG-004 -------------------------------------------------------------------

func test_work_and_school_while_away_never_trap_the_family() -> void:
	var sim: WorldSim = _family("lot.jasmine", [{"name": "Ana", "age": "adult", "gender": "f"},
			{"name": "Caco", "age": "child", "gender": "m"}])
	var ana: ResidentState = sim.household_members()[0]
	_hire(sim, ana)
	var uids: Array = sim.household_members().map(func(r: ResidentState) -> int: return r.uid)
	assert_str(sim.town.travel(uids, "lot.park")).is_empty()
	SimFixture.run(sim, 2 * 1440)
	assert_bool(sim.town.at_home()).is_true()
	SimFixture.run(sim, 3 * 1440)
	assert_int(sim.town.travelers_available().size()).is_greater(0)
	SimFixture.disconnect_all(sim)


func test_return_home_is_never_refused_with_part_of_the_family_out() -> void:
	var sim: WorldSim = _family("lot.jasmine", [{"name": "Ana", "age": "adult", "gender": "f"},
			{"name": "Caco", "age": "child", "gender": "m"}])
	var ana: ResidentState = sim.household_members()[0]
	var uids: Array = sim.household_members().map(func(r: ResidentState) -> int: return r.uid)
	assert_str(sim.town.travel(uids, "lot.cafe")).is_empty()
	ana.off_lot = "work"
	ana.away_until = sim.minute + 600
	assert_str(sim.town.go_home()).is_empty()
	assert_bool(sim.town.at_home()).is_true()
	assert_str(ana.off_lot).is_equal("work")
	SimFixture.run(sim, 601)
	_assert_home(sim)


func test_stuck_save_recovers_on_load() -> void:
	var sim: WorldSim = _family()
	var ana: ResidentState = sim.household_members()[0]
	assert_str(sim.town.travel([ana.uid], "lot.park")).is_empty()
	ana.off_lot = Neighborhood.STAY  # o estado gravado pelo defeito
	var copy: WorldSim = QaHelpers.round_trip(sim)
	_assert_home(copy)


func test_party_away_from_home_ends_with_the_family_able_to_return() -> void:
	var sim: WorldSim = _family()
	var ana: ResidentState = sim.household_members()[0]
	_hire(sim, ana)
	sim.funds += 5000
	var guest: int = sim.town.npcs()[0].uid
	sim.relations.change(ana.uid, guest, 100.0, 0.0, sim.minute)
	var event_id: String = ""
	for entry: Variant in sim.parties.rules()["events"]:
		if "lot.cafe" in (entry as Dictionary)["venues"] and not (entry as Dictionary).has("needs_partner") \
				and not bool((entry as Dictionary).get("romantic", false)):
			event_id = str((entry as Dictionary)["id"])
			break
	assert_str(sim.parties.organize(event_id, ana.uid, [guest], 0, "lot.cafe")).is_empty()
	assert_bool(sim.town.at_home()).is_false()
	SimFixture.run(sim, 1440)
	if not sim.town.at_home():
		assert_str(sim.town.go_home()).is_empty()
	SimFixture.run(sim, 1440)
	assert_bool(sim.town.at_home()).is_true()
	assert_bool(sim.parties.running()).is_false()


# --- BUG-005 -------------------------------------------------------------------

func test_new_family_with_pets_gets_bowl_and_litter_in_every_house() -> void:
	for lot: String in ["lot.jasmine", "lot.sunflower", "lot.empty"]:
		var sim: WorldSim = _family(lot, [{"name": "Ana", "age": "adult", "gender": "f"}],
				[{"species": "dog", "name": "Rex"}, {"species": "cat", "name": "Mia"}])
		assert_bool(sim.pets.has_item("pet_bowl")).override_failure_message(lot).is_true()
		assert_bool(sim.pets.has_item("pet_litter")).override_failure_message(lot).is_true()
		for pet: PetState in sim.pets.pets.values():
			assert_bool(sim.pets.can_reach(pet, "pet_bowl")).override_failure_message(lot).is_true()


func test_warns_when_pet_has_no_bowl() -> void:
	var sim: WorldSim = _family("lot.jasmine", [{"name": "Ana", "age": "adult", "gender": "f"}],
			[{"species": "dog", "name": "Rex"}])
	sim.lot.remove_object(sim.lot.find_object("obj.pet.bowl").uid)
	var messages: Array[String] = _messages(sim)
	(sim.pets.pets.values()[0] as PetState).needs["hunger"] = 0.0
	SimFixture.run(sim, 10)
	assert_str("\n".join(messages)).contains("pote de ração")
	SimFixture.disconnect_all(sim)


# --- BUG-006 -------------------------------------------------------------------

func test_without_fridge_starving_can_still_sleep_and_order_food() -> void:
	var sim: WorldSim = _family()
	var who: ResidentState = sim.household_members()[0]
	for id: String in ["obj.fridge.basic", "obj.stove.basic"]:
		sim.lot.remove_object(sim.lot.find_object(id).uid)
	sim.lot_changed([])
	who.needs["need.hunger"] = 0.0
	who.needs["need.energy"] = 20.0
	var messages: Array[String] = _messages(sim)
	var bed: int = SimFixture.object_uid(sim, "obj.bed.single")
	assert_str(sim.refusal(who, _content.interactions["int.bed.sleep"], bed)).is_empty()
	SimFixture.run(sim, 5)
	assert_str("\n".join(messages)).contains("geladeira")
	var funds: int = sim.funds
	assert_bool(sim.order(who.uid, "int.phone.food", SimFixture.object_uid(sim, "obj.phone.table"))).is_true()
	SimFixture.run_until_idle(sim, who)
	assert_float(who.needs["need.hunger"]).is_greater(60.0)
	assert_int(sim.funds).is_equal(funds - 30)
	SimFixture.disconnect_all(sim)


# --- BUG-008 -------------------------------------------------------------------

func test_pets_and_people_never_share_a_name() -> void:
	for seed_value: int in 60:
		var draft := FamilyDraft.new(_content, seed_value)
		draft.ready_made()
		for i: int in 3:
			draft.add_pet("dog")
		for i: int in 3:
			draft.add_random()
		var names: Array = draft.members().map(func(m: Dictionary) -> String: return m["name"])
		names.append_array((draft.spec["pets"] as Array).map(func(p: Dictionary) -> String: return p["name"]))
		for n: String in names:
			assert_int(names.count(n)).override_failure_message("%d: %s" % [seed_value, names]).is_equal(1)


# --- BUG-009 -------------------------------------------------------------------

func test_furniture_cannot_cover_pet_items_but_covers_rugs() -> void:
	var sim: WorldSim = _family("lot.empty")
	sim.funds = 5000
	var cell := Vector2i(5, 5)
	assert_str(sim.editor.buy("obj.pet.bowl", cell, 0)).is_empty()
	assert_str(sim.editor.buy("obj.pet.scratcher", cell, 0)).is_equal("Espaço ocupado")
	var other := Vector2i(8, 5)
	assert_str(sim.editor.buy("obj.pet.scratcher", other, 0)).is_empty()
	assert_str(sim.editor.buy("obj.pet.bed", other, 0)).is_equal("Espaço ocupado")
	assert_str(sim.editor.buy("obj.rug.round", other, 0)).is_empty()


# --- Presos e sem caminho --------------------------------------------------------

func test_trapped_resident_and_pet_go_to_the_entry_with_warnings() -> void:
	var sim: WorldSim = _family("lot.empty", [{"name": "Ana", "age": "adult", "gender": "f"}],
			[{"species": "dog", "name": "Rex"}])
	sim.funds = 5000
	var who: ResidentState = sim.household_members()[0]
	var pet: PetState = sim.pets.pets.values()[0]
	assert_str(sim.editor.buy("obj.toilet.basic", Vector2i(4, 4), 0)).is_empty()
	assert_str(str(sim.editor.build_room(Vector2i(3, 3), Vector2i(9, 9), "floor.wood")["error"])).is_empty()
	who.position = WorldSim.cell_center(Vector2i(6, 6))
	pet.position = WorldSim.cell_center(Vector2i(7, 7))
	var messages: Array[String] = _messages(sim)
	who.needs["need.bladder"] = 20.0
	SimFixture.run(sim, 10)
	var entry: Vector2i = sim.visitors.entry()
	assert_bool(sim.path_grid.find_path(WorldSim.cell_of(who.position), entry).is_empty()).is_false()
	assert_bool(sim.path_grid.find_path(WorldSim.cell_of(pet.position), entry).is_empty()).is_false()
	var text: String = "\n".join(messages)
	assert_str(text).contains("Ana ficou sem saída")
	assert_str(text).contains("Rex ficou sem saída")
	assert_str(text).contains("não consegue chegar a")
	SimFixture.disconnect_all(sim)
