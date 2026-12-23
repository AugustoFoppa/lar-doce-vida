extends GdUnitTestSuite
## Sete dias de uma família de 2 e de 4 vivendo sozinha, conversas e parentesco.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _spec(count: int) -> Dictionary:
	var members: Array = [
		{"name": "Ana", "age": "adult", "gender": "f"}, {"name": "Beto", "age": "adult", "gender": "m"},
		{"name": "Caio", "age": "teen", "gender": "m"}, {"name": "Duda", "age": "child", "gender": "f"},
	]
	var relations: Array = [{"type": "couple", "a": 0, "b": 1}, {"type": "parent", "a": 0, "b": 2},
			{"type": "parent", "a": 0, "b": 3}, {"type": "parent", "a": 1, "b": 2},
			{"type": "parent", "a": 1, "b": 3}, {"type": "sibling", "a": 2, "b": 3}]
	return {"family_name": "Teste", "members": members.slice(0, count),
			"relations": relations.filter(func(r: Dictionary) -> bool: return maxi(r["a"], r["b"]) < count)}


func _family(count: int, seed_value: int, lot: String) -> WorldSim:
	var sim := WorldSim.new(_content)
	assert_array(sim.new_world(seed_value, lot, _spec(count))).is_empty()
	return sim


func _uid(sim: WorldSim, who: String) -> int:
	for resident: ResidentState in sim.residents.values():
		if resident.name == who:
			return resident.uid
	return 0


func _person(sim: WorldSim, who: String) -> ResidentState:
	return sim.residents[_uid(sim, who)]


func _week(count: int, seed_value: int, lot: String) -> void:
	var sim: WorldSim = _family(count, seed_value, lot)
	var label: String = "família de %d, semente %d" % [count, seed_value]
	var talks: Dictionary[int, int] = {}
	var romances: Array[String] = []
	var forced: Array[String] = []
	sim.action_started.connect(func(uid: int, id: String) -> void:
		if id.begins_with("int.social."):
			talks[uid] = talks.get(uid, 0) + 1
		if id.begins_with("int.fail."):
			forced.append("%s %s min %d" % [sim.residents[uid].name, id, sim.minute]))
	var members: Array[ResidentState] = sim.household_members()
	var sums: Dictionary[String, float] = {}
	var zero: Dictionary[String, int] = {}
	var total: int = 7 * SimClock.MINUTES_PER_DAY
	for i: int in total:
		sim.tick(sim.minute + 1)
		var problem: String = QaHelpers.broken_invariant(sim)
		assert_str(problem).override_failure_message("%s min %d: %s" % [label, sim.minute, problem]).is_empty()
		for who: ResidentState in members:
			for id: String in who.needs:
				var key: String = "%s %s" % [who.name, id.trim_prefix("need.")]
				sums[key] = sums.get(key, 0.0) + who.needs[id]
				zero[key] = zero.get(key, 0) + 1 if who.needs[id] <= 0.0 else 0
				assert_int(zero[key]).override_failure_message("%s: %s em zero (min %d)" % [label, key, sim.minute]).is_less_equal(60)
	SimFixture.disconnect_all(sim)
	for key: String in sums:
		assert_float(sums[key] / total).override_failure_message("%s: média baixa de %s = %.1f" % [label, key, sums[key] / total]).is_greater(40.0)
	for who: ResidentState in members:
		assert_int(talks.get(who.uid, 0)).override_failure_message("%s: %s nunca conversou" % [label, who.name]).is_greater(3)
	print("[%s] conversas por pessoa %s; acidentes/colapsos: %s" % [label, talks.values(), forced])
	assert_int(forced.size()).override_failure_message("\n".join(forced)).is_less(4)
	# Pais e filhos nunca viram romance.
	for who: ResidentState in members:
		for other: ResidentState in members:
			if who.uid != other.uid and sim.relations.are_relatives(who.uid, other.uid):
				assert_float(sim.relations.romance(who.uid, other.uid)).is_equal(0.0)


func test_family_of_two_lives_seven_days() -> void:
	_week(2, 5, "lot.jasmine")
	_week(2, 77, "lot.jasmine")


func test_family_of_four_lives_seven_days() -> void:
	_week(4, 5, "lot.sunflower")
	_week(4, 77, "lot.sunflower")


func test_family_of_eight_three_days_with_visitors_has_no_deadlock() -> void:
	var sim: WorldSim = _family(2, 9, "lot.sunflower")
	for i: int in 6:
		sim.add_resident("Extra %d" % i, Vector2i(9 + i % 3, 8 + i % 2))
	var finished: Array[int] = [0]
	sim.action_finished.connect(func(_u: int, _i: String, _d: bool) -> void: finished[0] += 1)
	var ages: Dictionary[int, int] = {}
	for i: int in 3 * SimClock.MINUTES_PER_DAY:
		sim.tick(sim.minute + 1)
		if sim.visitors.waiting() != null:
			sim.visitors.answer(true)
		var problem: String = QaHelpers.broken_invariant(sim)
		assert_str(problem).override_failure_message("min %d: %s" % [sim.minute, problem]).is_empty()
		for who: ResidentState in sim.residents.values():
			var action: SimAction = who.current()
			if action != null:
				ages[action.uid] = ages.get(action.uid, 0) + 1
				assert_int(ages[action.uid]).override_failure_message("presa: " + action.interaction_id) \
						.is_less_equal(_content.interactions[action.interaction_id].max_minutes + 62)
	SimFixture.disconnect_all(sim)
	assert_int(finished[0]).is_greater(150)


func test_social_walks_both_faces_them_and_changes_both_sides() -> void:
	var sim: WorldSim = _family(2, 3, "lot.jasmine")
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var ana: ResidentState = _person(sim, "Ana")
	var beto: ResidentState = _person(sim, "Beto")
	ana.needs["need.social"] = 30.0
	beto.needs["need.social"] = 30.0
	var before: float = sim.relations.friendship(ana.uid, beto.uid)
	_content.socials["int.social.chat"].chance = 1.0
	assert_bool(sim.order(ana.uid, "int.social.chat", beto.uid)).is_true()
	var talked: bool = false
	for i: int in 40:
		sim.tick(sim.minute + 1)
		if ana.current() != null and ana.current().phase == SimAction.Phase.PERFORMING and not talked:
			talked = true
			assert_str(beto.current().interaction_id).is_equal("int.social.reply")
			var gap: Vector2 = beto.position - ana.position
			assert_float(gap.length()).is_between(0.5, 1.5)
			assert_float(absf(angle_difference(ana.facing, atan2(gap.x, gap.y)))).is_less(0.05)
			assert_float(absf(angle_difference(beto.facing, atan2(-gap.x, -gap.y)))).is_less(0.05)
	_content.socials["int.social.chat"].chance = 0.95
	assert_bool(talked).is_true()
	assert_array(ana.queue).is_empty()
	assert_array(beto.queue).is_empty()
	assert_float(sim.relations.friendship(ana.uid, beto.uid)).is_equal(before + 3.0)
	assert_float(ana.needs["need.social"]).is_greater(40.0)
	assert_float(beto.needs["need.social"]).is_greater(40.0)


func test_refusal_turns_half_of_the_gain_into_loss() -> void:
	var sim: WorldSim = _family(2, 3, "lot.jasmine")
	var ana: ResidentState = _person(sim, "Ana")
	var beto: ResidentState = _person(sim, "Beto")
	var before: float = sim.relations.friendship(ana.uid, beto.uid)
	sim.social.apply(ana, beto, _content.socials["int.social.joke"], false)
	assert_float(sim.relations.friendship(ana.uid, beto.uid)).is_equal(before - 2.0)


func test_requirements_are_respected() -> void:
	var sim: WorldSim = _family(2, 3, "lot.jasmine")
	var ana: int = _uid(sim, "Ana")
	var beto: int = _uid(sim, "Beto")
	sim.relations.change(ana, beto, -200.0, -200.0, 0)
	assert_bool(sim.order(ana, "int.social.hug", beto)).is_false()
	assert_bool(sim.order(ana, "int.social.kiss", beto)).is_false()
	assert_bool(sim.order(ana, "int.social.apologize", beto)).is_true()


func test_romance_blocked_for_relatives_and_non_adults() -> void:
	var sim: WorldSim = _family(4, 3, "lot.sunflower")
	var stranger: ResidentState = sim.add_resident("Vizinha", Vector2i(10, 8))
	for pair: Array in [["Ana", "Caio"], ["Ana", "Duda"], ["Caio", "Duda"], ["Caio", "Vizinha"]]:
		var a: ResidentState = _person(sim, pair[0])
		var b: ResidentState = _person(sim, pair[1])
		sim.relations.change(a.uid, b.uid, 100.0, 100.0, 0)
		assert_bool(sim.social.romance_allowed(a, b)).override_failure_message(str(pair)).is_false()
		for id: String in ["int.social.flirt", "int.social.kiss", "int.social.date_ask", "int.social.propose"]:
			assert_bool(sim.order(a.uid, id, b.uid)).is_false()
			assert_bool(sim.menu_for(a.uid, b.uid).any(func(o: Dictionary) -> bool: return o["id"] == id)).is_false()
	# Primos, avós e tios também são parentes; o casal não.
	var relations := Relationships.new()
	relations.add_family("parent", 1, 2)
	relations.add_family("parent", 1, 3)
	relations.add_family("sibling", 2, 3)
	relations.add_family("parent", 2, 4)
	relations.add_family("parent", 3, 5)
	relations.add_family("parent", 6, 4)
	for pair: Array in [[1, 4], [3, 4], [4, 5], [2, 3]]:
		assert_bool(relations.are_relatives(pair[0], pair[1])).override_failure_message(str(pair)).is_true()
	assert_bool(relations.are_relatives(2, 6)).is_false()
	assert_bool(sim.social.romance_allowed(_person(sim, "Ana"), stranger)).is_true()


func test_doorbell_accept_ignore_and_phone_invite() -> void:
	var sim: WorldSim = _family(2, 3, "lot.jasmine")
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.visitors.next_ring = sim.minute + 1
	sim.tick(sim.minute + 1)
	var guest: ResidentState = sim.visitors.waiting()
	assert_object(guest).is_not_null()
	assert_int(sim.household_members().size()).is_equal(2)
	sim.visitors.answer(false)
	for i: int in 70:
		sim.tick(sim.minute + 1)
	assert_bool(sim.away.has(guest.uid)).is_true()
	var ana: int = _uid(sim, "Ana")
	var phone: int = SimFixture.object_uid(sim, "obj.phone.table")
	assert_bool(sim.order(ana, "invite:%d" % guest.uid, phone)).is_true()
	for i: int in 80:
		sim.tick(sim.minute + 1)
	assert_str(guest.visit).is_equal(ResidentState.VISIT_INSIDE)
	assert_bool(sim.order(ana, "int.social.chat", guest.uid)).is_true()
	var loaded: WorldSim = QaHelpers.round_trip(sim)
	assert_str(QaHelpers.snapshot(loaded)).is_equal(QaHelpers.snapshot(sim))
	for i: int in 260:
		sim.tick(sim.minute + 1)
	assert_bool(sim.away.has(guest.uid)).is_true()
	assert_bool(sim.relations.met(ana, guest.uid)).is_true()
