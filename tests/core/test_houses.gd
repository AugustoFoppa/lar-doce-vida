extends GdUnitTestSuite
## As casas à escolha carregam, cabem nos fundos e tudo nelas é alcançável.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func test_every_house_loads_and_every_object_is_usable() -> void:
	for id: String in HouseChooser.houses(_content) + (["lot.starter"] as Array[String]):
		var sim := WorldSim.new(_content)
		assert_array(sim.new_world(1, id)).is_empty()
		var who: ResidentState = SimFixture.resident(sim)
		who.position = WorldSim.cell_center(sim.visitors.porch())
		for state: ObjectState in sim.lot.objects.values():
			for interaction: String in _content.objects[state.def_id].interactions:
				var def: InteractionDef = _content.interactions[interaction]
				assert_int(sim.runner.destination(who, state, def).x) \
						.override_failure_message("%s: sem caminho até %s (%s)" % [id, state.def_id, state.cell]) \
						.is_greater_equal(0)
		# Sempre há onde morar com os fundos iniciais.
		assert_int(int(_content.lots["lot.small"]["price"])) \
				.is_less_equal(int(_content.configs["config.new_game"]["funds"]))


## V4: pelo menos 6 casas, com portas, janelas, luz e lugar à mesa para a família.
func test_ready_houses_are_complete() -> void:
	var houses: Array[String] = HouseChooser.houses(_content)
	assert_int(houses.size()).is_greater_equal(7)
	for id: String in houses:
		var sim := WorldSim.new(_content)
		assert_array(sim.new_world(1, id)).is_empty()
		if id == "lot.empty":
			continue
		var beds: int = 0
		var seats: int = 0
		var lamps: int = 0
		var tables: Array[Vector2i] = []
		for state: ObjectState in sim.lot.objects.values():
			var def: ObjectDef = _content.objects[state.def_id]
			if "bed" in def.tags:
				beds += def.slots.size()
			if "light" in def.tags:
				lamps += 1
			if state.def_id in ["obj.table.family", "obj.table.small"]:
				tables.append_array(LotGrid.footprint_cells(state.cell, state.footprint, state.rotation))
		for state: ObjectState in sim.lot.objects.values():
			if state.def_id.begins_with("obj.chair") and tables.any(func(c: Vector2i) -> bool:
					return (c - state.cell).length() == 1.0):
				seats += 1
		assert_int(seats).override_failure_message("%s: %d cadeiras para %d camas" % [id, seats, beds]) \
				.is_greater_equal(beds)
		assert_int(lamps).override_failure_message(id + ": sem luz").is_greater_equal(1)
		var kinds: Array = sim.lot.openings.values().map(func(o: String) -> String: return _content.openings[o].kind)
		assert_bool("door" in kinds and "window" in kinds).is_true()
		assert_str(sim.lot.upper_problem(_content)).override_failure_message(id).is_empty()
		assert_int(sim.lot.decor.size()).is_greater_equal(12)
