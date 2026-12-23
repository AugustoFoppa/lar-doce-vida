extends GdUnitTestSuite
## Aceite M1/M2 escrito a partir de docs/design/M00-M02.md (QA independente).

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _manual(seed_value: int = 1) -> WorldSim:
	var sim: WorldSim = SimFixture.world(seed_value, _content)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	return sim


## M1: tabela de objetos (preço, ganho/min, máximo, anúncio).
func test_m1_object_table_matches_design() -> void:
	var rows: Array = [
		["obj.bed.single", 450, "int.bed.sleep", "need.energy", 0.21, 540, 80.0],
		["obj.fridge.basic", 600, "int.fridge.snack", "need.hunger", 1.5, 20, 50.0],  # V3: lanche mata só 30
		["obj.toilet.basic", 300, "int.toilet.use", "need.bladder", 17.0, 6, 100.0],
		["obj.shower.basic", 500, "int.shower.take", "need.hygiene", 5.0, 20, 90.0],
		["obj.tv.basic", 400, "int.tv.watch", "need.fun", 0.7, 120, 45.0],
		["obj.phone.table", 100, "int.phone.call", "need.social", 1.2, 40, 45.0],
	]
	for row: Array in rows:
		assert_int(_content.objects[row[0]].price).is_equal(row[1])
		var def: InteractionDef = _content.interactions[row[2]]
		assert_float(def.per_minute[row[3]]).is_equal_approx(row[4], 0.0001)
		assert_int(def.max_minutes).is_equal(row[5])
		assert_float(def.advertisements[row[3]]).is_equal_approx(row[6], 0.0001)
	assert_int(_content.objects["obj.chair.wood"].price).is_equal(80)
	assert_float(_content.interactions["int.tv.watch"].per_minute["need.social"]).is_equal_approx(0.15, 0.0001)


## M1.4: cancelar mantém o ganho parcial e libera o objeto para outro morador.
func test_m1_cancel_keeps_partial_gain_and_frees_object() -> void:
	var sim: WorldSim = _manual()
	var first: ResidentState = SimFixture.resident(sim)
	var second: ResidentState = sim.add_resident("Beto", Vector2i(9, 6))
	var shower: int = SimFixture.object_uid(sim, "obj.shower.basic")
	first.needs["need.hygiene"] = 10.0
	second.needs["need.hygiene"] = 10.0
	sim.order(first.uid, "int.shower.take", shower)
	for i: int in 30:
		SimFixture.run(sim, 1)
		if first.current().phase == SimAction.Phase.PERFORMING and first.current().elapsed >= 3:
			break
	var gained: float = first.needs["need.hygiene"]
	assert_float(gained).is_greater(20.0)
	sim.order(second.uid, "int.shower.take", shower)
	SimFixture.run(sim, 3)
	assert_int(second.current().phase).is_equal(SimAction.Phase.WAITING)
	assert_bool(sim.cancel(first.uid, first.current().uid)).is_true()
	assert_float(first.needs["need.hygiene"]).is_greater(19.0)
	SimFixture.run(sim, 1)
	assert_int(second.current().phase).is_not_equal(SimAction.Phase.WAITING)
	assert_bool(first.buffs.has("buff.clean")).is_false()


## M1: fila máxima de 8 e ordens em sequência executadas na ordem.
func test_m1_queue_limit_and_order_of_execution() -> void:
	var sim: WorldSim = _manual()
	var who: ResidentState = SimFixture.resident(sim)
	for id: String in who.needs:
		who.needs[id] = 30.0
	var orders: Array = [
		["int.fridge.snack", "obj.fridge.basic"], ["int.toilet.use", "obj.toilet.basic"],
		["int.shower.take", "obj.shower.basic"], ["int.phone.call", "obj.phone.table"],
		["int.tv.watch", "obj.tv.basic"], ["int.seat.sit", "obj.chair.wood"],
		["int.sink.wash", "obj.sink.basic"], ["int.seat.sit", "obj.sofa.basic"],
	]
	for entry: Array in orders:
		assert_bool(sim.order(who.uid, entry[0], SimFixture.object_uid(sim, entry[1]))).is_true()
	assert_bool(sim.order(who.uid, "int.fridge.snack", SimFixture.object_uid(sim, "obj.fridge.basic"))).is_false()
	assert_int(who.queue.size()).is_equal(8)
	var started: Array[String] = []
	sim.action_started.connect(func(_u: int, id: String) -> void: started.append(id))
	SimFixture.run_until_idle(sim, who, 600)
	# A pia pode já não ser necessária, mas é uma ordem: deve rodar na vez dela.
	assert_array(started).contains_exactly(orders.map(func(e: Array) -> String: return e[0]))


## M1: rota que não chega em 60 min é cancelada com aviso.
func test_m1_unreachable_after_60_minutes_gives_up_with_notice() -> void:
	var sim: WorldSim = _manual()
	var who: ResidentState = SimFixture.resident(sim)
	var messages: Array[String] = []
	sim.notified.connect(func(text: String) -> void: messages.append(text))
	_content.configs["config.sim"]["walk_meters_per_minute"] = 0.01
	who.needs["need.hunger"] = 30.0
	sim.order(who.uid, "int.fridge.snack", SimFixture.object_uid(sim, "obj.fridge.basic"))
	SimFixture.run(sim, 60)
	assert_int(who.queue.size()).is_equal(1)
	SimFixture.run(sim, 1)
	_content.configs["config.sim"]["walk_meters_per_minute"] = 1.6
	assert_array(who.queue).is_empty()
	assert_array(messages).is_not_empty()


## M2.1 e invariantes de caminhada/slot em muitas sementes.
func test_m2_three_days_many_seeds_no_need_stuck_at_zero() -> void:
	for seed_value: int in range(100, 140):
		var sim: WorldSim = SimFixture.world(seed_value, _content)
		var who: ResidentState = SimFixture.resident(sim)
		var zero: Dictionary[String, int] = {}
		var empty: int = 0
		var used: Dictionary[String, bool] = {}
		sim.action_started.connect(func(_u: int, id: String) -> void: used[id] = true)
		for i: int in 3 * 1440:
			sim.tick(sim.minute + 1)
			var problem: String = QaHelpers.broken_invariant(sim)
			assert_str(problem).override_failure_message("semente %d min %d: %s" % [seed_value, sim.minute, problem]).is_empty()
			for id: String in who.needs:
				zero[id] = zero.get(id, 0) + 1 if who.needs[id] <= 0.0 else 0
				assert_int(zero[id]).is_less_equal(60)
			empty = empty + 1 if who.queue.is_empty() else 0
			assert_int(empty).override_failure_message("semente %d: parado sem ação" % seed_value).is_less_equal(10)
		for id: String in ["int.bed.sleep", "int.fridge.snack", "int.toilet.use", "int.shower.take",
				"int.tv.watch", "int.phone.call"]:
			assert_bool(used.has(id)).override_failure_message("semente %d nunca usou %s" % [seed_value, id]).is_true()


## M2.2: "dorme 1 vez por noite (5–10 h)". Noite = das 12h às 12h. Ver BUG-001.
func test_m2_sleeps_once_per_night() -> void:
	var report: Array[String] = []
	for seed_value: int in [1, 2, 3, 7, 1234]:
		var sim: WorldSim = SimFixture.world(seed_value, _content)
		var starts: Array[int] = []
		sim.action_started.connect(func(_u: int, id: String) -> void:
			if id == "int.bed.sleep":
				starts.append(sim.minute))
		SimFixture.run(sim, 4 * 1440)
		for night: int in 3:
			var from: int = 720 + night * 1440
			var hours: Array = starts.filter(func(m: int) -> bool: return m >= from and m < from + 1440) \
					.map(func(m: int) -> String:
						@warning_ignore("integer_division")
						return "%02d:%02d" % [(m % 1440) / 60, m % 60])
			if hours.size() != 1:
				report.append("semente %d noite %d: foi dormir %d vezes %s" % [seed_value, night + 1, hours.size(), hours])
	assert_array(report).override_failure_message("\n".join(report)).is_empty()


## M2.3: mesma semente gera o mesmo registro; salvar/carregar no meio da ação não muda o futuro.
## (As necessidades voltam do JSON com diferença na 14ª casa; por isso a tolerância.)
func test_m2_determinism_and_reload_mid_action() -> void:
	var phases: Dictionary[String, bool] = {}
	for round_index: int in 40:
		var minutes: int = 3 + round_index * 37
		var sim: WorldSim = SimFixture.world(11, _content)
		QaHelpers.family(sim, 3)
		SimFixture.run(sim, minutes)
		for who: ResidentState in sim.residents.values():
			if who.current() != null:
				phases["%s:%d" % [who.current().interaction_id, who.current().phase]] = true
		var loaded: WorldSim = QaHelpers.round_trip(sim)
		var original: Array[String] = _record(sim, 900)
		var after_load: Array[String] = _record(loaded, 900)
		assert_array(after_load).override_failure_message("histórico divergiu ao carregar no minuto %d" % minutes) \
				.contains_exactly(original)
		for uid: int in sim.residents:
			for id: String in sim.residents[uid].needs:
				assert_float(loaded.residents[uid].needs[id]).is_equal_approx(sim.residents[uid].needs[id], 0.000001)
	assert_int(phases.size()).is_greater(8)


func _record(sim: WorldSim, minutes: int) -> Array[String]:
	var entries: Array[String] = []
	sim.action_started.connect(func(uid: int, id: String) -> void: entries.append("%d %d %s" % [sim.minute, uid, id]))
	SimFixture.run(sim, minutes)
	return entries


## Ordens, cancelamentos, mudança de autonomia e recargas aleatórias com 1 a 8 moradores.
func test_fuzz_orders_cancels_and_reloads() -> void:
	for seed_value: int in 16:
		var random := RandomNumberGenerator.new()
		random.seed = 900 + seed_value
		var sim: WorldSim = SimFixture.world(seed_value, _content)
		QaHelpers.family(sim, seed_value % 8)
		var ages: Dictionary[int, int] = {}
		for i: int in 3000:
			var who: ResidentState = sim.residents.values()[random.randi_range(0, sim.residents.size() - 1)]
			var roll: int = random.randi_range(0, 99)
			if roll < 12:
				var uids: Array = sim.lot.objects.keys()
				var target: int = uids[random.randi_range(0, uids.size() - 1)]
				var menu: Array[Dictionary] = sim.menu_for(who.uid, target)
				if not menu.is_empty():
					sim.order(who.uid, menu[random.randi_range(0, menu.size() - 1)]["id"], target)
			elif roll < 15:
				sim.order(who.uid, "int.move.here", 0,
						Vector2i(random.randi_range(0, 19), random.randi_range(0, 14)))
			elif roll < 21 and not who.queue.is_empty():
				sim.cancel(who.uid, who.queue[random.randi_range(0, who.queue.size() - 1)].uid)
			elif roll == 21:
				sim.autonomy_level = random.randi_range(0, 2) as WorldSim.Autonomy
			elif roll == 22 and random.randi_range(0, 9) == 0:
				sim = QaHelpers.round_trip(sim)
			sim.tick(sim.minute + 1)
			var problem: String = QaHelpers.broken_invariant(sim)
			assert_str(problem).override_failure_message("fuzz %d min %d: %s" % [seed_value, sim.minute, problem]).is_empty()
			for resident: ResidentState in sim.residents.values():
				assert_int(resident.queue.size()).override_failure_message(str(resident.queue.map(func(x: SimAction) -> String: return "%s:%d:%d" % [x.interaction_id, x.source, x.phase]))).is_less_equal(9)
				var head: SimAction = resident.current()
				if head != null:
					ages[head.uid] = ages.get(head.uid, 0) + 1
					assert_int(ages[head.uid]).override_failure_message(
							"fuzz %d: ação presa %s" % [seed_value, head.interaction_id]) \
							.is_less_equal(_content.interactions[head.interaction_id].max_minutes + 62)


## M2.4: ordem interrompe ação autônoma em qualquer fase; desligada não age.
func test_m2_order_interrupts_sleep_and_off_stays_idle() -> void:
	var sim: WorldSim = SimFixture.world(1, _content)
	var who: ResidentState = SimFixture.resident(sim)
	who.needs["need.energy"] = 10.0
	sim.minute = 23 * 60
	SimFixture.run(sim, 40)
	assert_str(who.current().interaction_id).is_equal("int.bed.sleep")
	assert_bool(sim.order(who.uid, "int.move.here", 0, Vector2i(9, 7))).is_true()
	assert_str(who.current().interaction_id).is_equal("int.move.here")
	SimFixture.run_until_idle(sim, who)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	SimFixture.run(sim, 120)
	assert_array(who.queue).is_empty()


## BUG-002: quem assiste TV em pé não pode ficar atrás nem ao lado da tela.
func test_tv_viewers_stay_in_front_of_the_screen() -> void:
	var sim: WorldSim = _manual()
	var first: ResidentState = SimFixture.resident(sim)
	var second: ResidentState = sim.add_resident("B", Vector2i(11, 8))
	var third: ResidentState = sim.add_resident("C", Vector2i(13, 4))
	var tv: ObjectState = sim.lot.find_object("obj.tv.basic")
	for who: ResidentState in [first, second, third]:
		who.needs["need.fun"] = 20.0
		sim.order(who.uid, "int.tv.watch", tv.uid)
		SimFixture.run(sim, 1)
	SimFixture.run(sim, 20)
	# A TV inicial olha para +Z.
	assert_float(third.current().pose_position.y).override_failure_message(
			"terceiro espectador em %s, TV centrada em %s" % [third.current().pose_position, tv.world_center()]) \
			.is_greater(tv.world_center().z + 0.5)


## BUG-003: DECISOES 26 diz que a ordem em objeto ocupado espera a vez; o menu não deixa.
func test_menu_lets_player_queue_on_busy_object() -> void:
	var sim: WorldSim = _manual()
	var first: ResidentState = SimFixture.resident(sim)
	var second: ResidentState = sim.add_resident("B", Vector2i(9, 6))
	var shower: int = SimFixture.object_uid(sim, "obj.shower.basic")
	first.needs["need.hygiene"] = 20.0
	second.needs["need.hygiene"] = 20.0
	sim.order(first.uid, "int.shower.take", shower)
	SimFixture.run(sim, 2)
	assert_bool(sim.menu_for(second.uid, shower)[0]["enabled"]).is_true()
