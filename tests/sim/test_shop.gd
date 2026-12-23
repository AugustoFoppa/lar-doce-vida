extends GdUnitTestSuite
## Modo compra no núcleo: preço, validação, venda, mover, desfazer.


func _world() -> WorldSim:
	return SimFixture.world(1)


func test_buying_charges_and_refuses_without_money() -> void:
	var sim: WorldSim = _world()
	assert_int(sim.funds).is_equal(20000)
	var count: int = sim.lot.objects.size()
	assert_str(sim.editor.buy("obj.chair.wood", Vector2i(10, 6), 0)).is_empty()
	assert_int(sim.funds).is_equal(20000 - 80)
	assert_int(sim.lot.objects.size()).is_equal(count + 1)
	sim.funds = 50
	assert_str(sim.editor.buy("obj.chair.wood", Vector2i(10, 8), 0)).is_equal("Dinheiro insuficiente")
	assert_int(sim.funds).is_equal(50)


func test_overlap_bounds_people_and_access_are_refused() -> void:
	var sim: WorldSim = _world()
	assert_str(sim.editor.check_place("obj.chair.wood", Vector2i(7, 3), 0)).is_equal("Espaço ocupado")
	assert_str(sim.editor.check_place("obj.sofa.basic", Vector2i(19, 0), 0)).is_equal("Fora do terreno")
	var who: ResidentState = SimFixture.resident(sim)
	assert_str(sim.editor.check_place("obj.chair.wood", WorldSim.cell_of(who.position), 0)).is_equal("Tem alguém aí")
	# Geladeira virada para a borda do terreno: não há onde ficar.
	assert_str(sim.editor.check_place("obj.fridge.basic", Vector2i(0, 0), 2)).is_equal("Sem acesso para usar")
	# Um balcão na frente da geladeira a inutilizaria.
	var fridge: ObjectState = sim.lot.find_object("obj.fridge.basic")
	assert_str(sim.editor.check_place("obj.counter.basic", fridge.cell + Vector2i(1, 0), 0)).contains("Bloquearia")


## Tudo que vem na casa passaria nas regras de colocação.
func test_starter_house_respects_the_rules() -> void:
	var sim: WorldSim = _world()
	for state: ObjectState in sim.lot.objects.values().duplicate():
		assert_str(sim.editor.check_place(state.def_id, state.cell, state.rotation, state.uid)) \
				.override_failure_message(state.def_id).is_empty()


func test_selling_refunds_by_day_and_removes_adverts() -> void:
	var sim: WorldSim = _world()
	assert_str(sim.editor.buy("obj.radio", Vector2i(10, 6), 0)).is_empty()
	var uid: int = sim.editor.last_uid
	assert_int(sim.editor.sell_value(uid)).is_equal(120)
	sim.minute += SimClock.MINUTES_PER_DAY
	assert_int(sim.editor.sell_value(uid)).is_equal(96)
	var funds: int = sim.funds
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.fun"] = 10.0
	assert_bool(sim.autonomy.candidates(who).any(func(c: Dictionary) -> bool: return c["target"] == uid)).is_true()
	assert_str(sim.editor.sell(uid)).is_empty()
	assert_int(sim.funds).is_equal(funds + 96)
	assert_bool(sim.autonomy.candidates(who).any(func(c: Dictionary) -> bool: return c["target"] == uid)).is_false()


func test_object_in_use_cannot_be_sold_or_moved() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	var fridge: int = SimFixture.object_uid(sim, "obj.fridge.basic")
	who.needs["need.hunger"] = 30.0
	sim.order(who.uid, "int.fridge.snack", fridge)
	SimFixture.run(sim, 1)
	assert_str(sim.editor.sell(fridge)).is_equal("Em uso")
	assert_str(sim.editor.move(fridge, Vector2i(10, 6), 0)).is_equal("Em uso")


func test_move_is_free_and_queued_actions_are_dropped() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	var phone: int = SimFixture.object_uid(sim, "obj.phone.table")
	who.needs["need.social"] = 30.0
	sim.order(who.uid, "int.phone.call", phone)
	var funds: int = sim.funds
	assert_str(sim.editor.move(phone, Vector2i(10, 6), 1)).is_empty()
	assert_int(sim.funds).is_equal(funds)
	assert_array(who.queue).is_empty()
	assert_that(sim.lot.objects[phone].cell).is_equal(Vector2i(10, 6))


func test_undo_and_redo_restore_lot_and_money() -> void:
	var sim: WorldSim = _world()
	var before: String = JSON.stringify(sim.lot.to_dict())
	sim.editor.buy("obj.chess", Vector2i(10, 6), 0)
	var after: String = JSON.stringify(sim.lot.to_dict())
	assert_str(sim.editor.undo()).is_empty()
	assert_int(sim.funds).is_equal(20000)
	assert_str(JSON.stringify(sim.lot.to_dict())).is_equal(before)
	assert_str(sim.editor.redo()).is_empty()
	assert_int(sim.funds).is_equal(20000 - 280)
	assert_str(JSON.stringify(sim.lot.to_dict())).is_equal(after)
	sim.editor.undo()
	sim.editor.buy("obj.chess", Vector2i(10, 6), 0)
	SimFixture.run(sim, 1)
	assert_bool(sim.editor.can_undo()).is_false()


## Um objeto que só existe em JSON entra no catálogo e é usado sozinho.
func test_new_json_object_is_used_by_autonomy() -> void:
	var content: ContentLibrary = SimFixture.library()
	var errors: Array[String] = []
	var def := ObjectDef.from_dict(DictReader.new({"id": "obj.test.drum", "display_name": "Tambor",
			"category": "hobby", "price": 10, "footprint": [1, 1], "interactions": ["int.radio.dance"],
			"slots": [{"name": "use", "pos": [0, 0, 0.7], "facing": 180}],
			"parts": [{"size": [0.5, 0.5, 0.5], "pos": [0, 0.25, 0]}]}, "teste", errors))
	assert_array(errors).is_empty()
	content.objects[def.id] = def
	var sim: WorldSim = SimFixture.world(1, content)
	assert_str(sim.editor.buy(def.id, Vector2i(10, 6), 0)).is_empty()
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.fun"] = 5.0
	var uid: int = sim.editor.last_uid
	var used: Array[bool] = [false]
	for i: int in 600:
		SimFixture.run(sim, 1)
		var action: SimAction = who.current()
		used[0] = used[0] or (action != null and action.target_uid == uid)
	assert_bool(used[0]).is_true()


func test_every_catalog_object_can_be_bought_and_used() -> void:
	var sim: WorldSim = _world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.funds = 100000000
	var who: ResidentState = SimFixture.resident(sim)
	var adult: String = who.age
	var used: int = 0
	for def: ObjectDef in sim.library.objects.values():
		if "stairs" in def.tags:
			continue  # precisa de um cômodo (testada em test_floors)
		if not def.unlock.is_empty():
			continue  # liberado por aspiração (testado em test_characters)
		if "pool_ladder" in def.tags:
			continue  # precisa de piscina (testada em test_construction)
		who.position = WorldSim.cell_center(Vector2i(9, 7))
		var at: Vector2i = Vector2i(9, 3) if def.on_wall else Vector2i(2, 11)
		assert_str(sim.editor.buy(def.id, at, 2 if def.footprint.y > 1 else 0, def.colors.size())) \
				.override_failure_message(def.id).is_empty()
		var uid: int = sim.editor.last_uid
		for id: String in def.interactions:
			var interaction: InteractionDef = sim.library.interactions[id]
			# Ações a dois pedem um casal (testadas em test_lifecycle);
			# as que dependem do tempo, em test_climate.
			if not interaction.weather.is_empty() or interaction.pair:
				continue
			who.age = adult if interaction.ages.is_empty() or adult in interaction.ages else interaction.ages[0]
			if not interaction.hours.is_empty():
				var day_start: int = sim.minute - sim.minute % SimClock.MINUTES_PER_DAY + SimClock.MINUTES_PER_DAY
				sim.minute = day_start + int(interaction.hours["from"]) * 60
			for need: String in who.needs:
				who.needs[need] = 30.0
			assert_bool(sim.order(who.uid, id, uid)).override_failure_message(def.id + " " + id).is_true()
			var before: Dictionary = who.needs.duplicate()
			var minutes: int = SimFixture.run_until_idle(sim, who)
			assert_int(minutes).override_failure_message(def.id + " " + id).is_less(700)
			# A interação precisa mesmo acontecer (não só desistir).
			if not interaction.per_minute.is_empty():
				assert_bool(interaction.per_minute.keys().any(func(n: String) -> bool:
						return who.needs[n] != before[n])).override_failure_message(def.id + " " + id + " não fez efeito").is_true()
			used += 1
		who.age = adult
		# Lembranças (prêmios de desafio) não se vendem.
		if not sim.editor.sell(uid).is_empty():
			sim.lot.remove_object(uid)
			sim.lot_changed([uid])
	assert_int(used).is_greater(120)


## Todo item da loja tem preço, aba e interação; contando cores são >= 150.
func test_catalog_counts_and_shop_rules() -> void:
	var content: ContentLibrary = SimFixture.library()
	var categories: Array = []
	for tab: Dictionary in content.configs["config.shop"]["tabs"]:
		categories.append_array(tab["categories"] as Array)
	var items: int = 0
	for def: ObjectDef in content.objects.values():
		if not def.category in categories:
			continue
		items += 1 + def.colors.size()
		assert_int(def.price).override_failure_message(def.id).is_greater(0)
		if not "stairs" in def.tags:
			assert_str(def.variants).override_failure_message(def.id).is_not_empty()
			assert_array(def.interactions).override_failure_message(def.id).is_not_empty()
	assert_int(items).is_greater_equal(150)


func test_light_toggles_and_is_saved() -> void:
	var sim: WorldSim = _world()
	sim.autonomy_level = WorldSim.Autonomy.OFF
	assert_str(sim.editor.buy("obj.lamp.table", Vector2i(10, 6), 0, 2)).is_empty()
	var uid: int = sim.editor.last_uid
	var who: ResidentState = SimFixture.resident(sim)
	sim.order(who.uid, "int.light.toggle", uid)
	SimFixture.run_until_idle(sim, who)
	assert_bool(sim.lot.objects[uid].lit).is_false()
	var copy := WorldSim.new(sim.library)
	copy.new_world(2)
	assert_array(copy.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict()))) as Array).is_empty()
	assert_bool(copy.lot.objects[uid].lit).is_false()
	assert_int(copy.lot.objects[uid].color).is_equal(2)


## Save escrito pelo código da fase 1 (tag fase1): abre, sem cor nem luz salvas novas.
func test_phase_one_save_still_opens() -> void:
	var sim: WorldSim = _world()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_fase1.json"))
	assert_array(sim.load_dict(data as Dictionary) as Array).is_empty()
	var chess: ObjectState = sim.lot.find_object("obj.chess")
	assert_int(chess.color).is_equal(2)
	for state: ObjectState in sim.lot.objects.values():
		assert_bool(state.lit).is_true()
		assert_bool(sim.library.objects.has(state.def_id)).is_true()
	SimFixture.run(sim, 1440)
	assert_int(sim.lot.objects.size()).is_greater(10)
