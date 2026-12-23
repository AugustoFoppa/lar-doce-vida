extends GdUnitTestSuite
## Simulação acelerada: um morador (e depois vários) vivendo só com autonomia.

const DAYS := 7
const CRITICAL := 15.0


## Roda e devolve estatísticas; falha em qualquer invariante quebrado.
func _simulate(seed_value: int, days: int) -> Dictionary:
	var sim: WorldSim = SimFixture.world(seed_value)
	var who: ResidentState = SimFixture.resident(sim)
	var total: int = days * SimClock.MINUTES_PER_DAY
	var sums: Dictionary[String, float] = {}
	var lows: Dictionary[String, float] = {}
	var zero_run: Dictionary[String, int] = {}
	var stuck: int = 0
	var worst_stuck: int = 0
	var collapsed: int = 0
	var head_uid: int = 0
	var head_age: int = 0
	var sleep_minutes: Dictionary[int, int] = {}
	var used: Dictionary[String, int] = {}
	var forced: Array[String] = []
	sim.action_started.connect(func(_u: int, id: String) -> void:
		used[id] = used.get(id, 0) + 1
		if id.begins_with("int.fail."):
			forced.append("%s min %d" % [id, sim.minute]))
	var label: String = "semente %d" % seed_value
	for i: int in total:
		sim.tick(sim.minute + 1)
		var critical: bool = false
		for id: String in who.needs:
			var value: float = who.needs[id]
			assert_bool(value >= 0.0 and value <= 100.0).override_failure_message("%s: %s = %f" % [label, id, value]).is_true()
			sums[id] = sums.get(id, 0.0) + value
			lows[id] = minf(lows.get(id, 100.0), value)
			zero_run[id] = zero_run.get(id, 0) + 1 if value <= 0.0 else 0
			assert_int(zero_run[id]).override_failure_message("%s: %s em zero no minuto %d" % [label, id, sim.minute]).is_less_equal(60)
			critical = critical or value < CRITICAL
		var action: SimAction = who.current()
		var moving: bool = who.trail.size() > 1
		var doing: bool = action != null and action.phase == SimAction.Phase.PERFORMING \
				and not sim.library.interactions[action.interaction_id].per_minute.is_empty()
		stuck = stuck + 1 if critical and not moving and not doing else 0
		worst_stuck = maxi(worst_stuck, stuck)
		if action == null:
			head_uid = 0
			continue
		head_age = head_age + 1 if action.uid == head_uid else 1
		head_uid = action.uid
		var def: InteractionDef = sim.library.interactions[action.interaction_id]
		assert_int(head_age).override_failure_message("%s: fila travada em %s" % [label, def.id]) \
				.is_less_equal(def.max_minutes + 62)
		if action.phase == SimAction.Phase.PERFORMING:
			assert_int(action.elapsed).override_failure_message("%s: %s passou do máximo" % [label, def.id]) \
					.is_less_equal(def.max_minutes)
			if def.id == "int.fail.collapse":
				collapsed += 1
			if def.asleep:
				# "Noite" começa ao meio-dia.
				@warning_ignore("integer_division")
				var night: int = (sim.minute - 720) / SimClock.MINUTES_PER_DAY
				sleep_minutes[night] = sleep_minutes.get(night, 0) + 1
	SimFixture.disconnect_all(sim)
	var averages: Dictionary[String, float] = {}
	for id: String in sums:
		averages[id] = sums[id] / total
	return {"averages": averages, "lows": lows, "stuck": worst_stuck, "collapsed": collapsed,
			"sleep": sleep_minutes, "used": used, "forced": forced, "total": total}


func test_one_resident_lives_well_for_seven_days() -> void:
	for seed_value: int in [1234, 7, 99]:
		var stats: Dictionary = _simulate(seed_value, DAYS)
		var averages: Dictionary = stats["averages"]
		var used: Dictionary = stats["used"]
		var sleep: Dictionary = stats["sleep"]
		var report: Array[String] = []
		for id: String in averages:
			report.append("%s média %.1f mín %.1f" % [id.trim_prefix("need."), averages[id], stats["lows"][id]])
		print("[sim %d dias, semente %d] %s" % [DAYS, seed_value, "; ".join(report)])
		print("  sono por noite (h): %s | colapsos/acidentes: %s | pior parada crítica: %d min" % [
				sleep.values().map(func(m: int) -> float: return snappedf(m / 60.0, 0.1)), stats["forced"], stats["stuck"]])
		print("  usos: %s" % used)
		for id: String in averages:
			assert_float(averages[id]).override_failure_message("média baixa: " + id).is_greater(45.0)
		assert_int(stats["stuck"]).is_less_equal(60)
		assert_int(stats["collapsed"]).is_less(int(stats["total"]) / 50)
		assert_array(stats["forced"]).is_empty()
		for night: int in range(0, DAYS - 1):
			assert_float(sleep.get(night, 0) / 60.0).override_failure_message("noite %d, semente %d" % [night, seed_value]) \
					.is_between(5.0, 10.0)
		for id: String in ["int.bed.sleep", "int.fridge.snack", "int.toilet.use", "int.shower.take",
				"int.tv.watch", "int.phone.call"]:
			assert_bool(used.has(id)).override_failure_message("nunca usou " + id).is_true()


func test_family_of_eight_never_shares_slots_or_locks_up() -> void:
	var sim: WorldSim = SimFixture.world(3)
	for i: int in 7:
		sim.add_resident("Morador %d" % i, Vector2i(9 + i % 3, 6 + i % 2))
	var finished: Array[int] = [0]
	sim.action_finished.connect(func(_u: int, _i: String, _d: bool) -> void: finished[0] += 1)
	var ages: Dictionary[int, int] = {}
	for i: int in 2 * SimClock.MINUTES_PER_DAY:
		sim.tick(sim.minute + 1)
		var taken: Dictionary[String, int] = {}
		for who: ResidentState in sim.residents.values():
			var action: SimAction = who.current()
			if action == null:
				continue
			if action.slot_uid != 0:
				var key: String = "%d:%s" % [action.slot_uid, action.slot_name]
				assert_bool(taken.has(key)).override_failure_message("slot duplo " + key).is_false()
				taken[key] = who.uid
			ages[action.uid] = ages.get(action.uid, 0) + 1
			assert_int(ages[action.uid]).is_less_equal(sim.library.interactions[action.interaction_id].max_minutes + 62)
	assert_int(finished[0]).is_greater(100)
