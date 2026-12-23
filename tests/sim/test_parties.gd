extends GdUnitTestSuite
## M15: festas e eventos.


func _world(seed_value: int = 1) -> WorldSim:
	var sim: WorldSim = SimFixture.world(seed_value)
	sim.funds = 100000
	return sim


## Vizinhos adultos que com certeza aceitam.
func _friends(sim: WorldSim, count: int) -> Array:
	var host: ResidentState = SimFixture.resident(sim)
	var result: Array = []
	for who: ResidentState in sim.parties.invitable(host.uid):
		if result.size() < count and who.age in ["young", "adult"]:
			sim.relations.change(host.uid, who.uid, 100.0, 0.0, sim.minute)
			result.append(who.uid)
	assert_int(result.size()).is_equal(count)
	return result


func _guests_present(sim: WorldSim) -> int:
	return sim.residents.values().filter(func(r: ResidentState) -> bool: return not r.neighbor_id.is_empty()).size()


## Simula a conclusão de uma ação, como o executor faria.
func _done(sim: WorldSim, who_uid: int, id: String, target: int = 0) -> void:
	var action := SimAction.new()
	action.interaction_id = id
	action.target_uid = target
	action.outcome = 1
	sim.parties.on_action(sim.residents[who_uid], action, sim.library.interactions[id])


func _start(sim: WorldSim, id: String, guests: Array) -> void:
	var host: ResidentState = SimFixture.resident(sim)
	assert_str(sim.parties.organize(id, host.uid, guests)).is_empty()
	SimFixture.run(sim, 70)


func test_refusals_and_cost() -> void:
	var sim: WorldSim = _world()
	var host: ResidentState = SimFixture.resident(sim)
	var guests: Array = _friends(sim, 2)
	assert_str(sim.parties.refusal("party.birthday", host.uid, [], "home")).is_not_empty()
	assert_str(sim.parties.refusal("party.date", host.uid, guests, "home")).is_not_empty()
	assert_str(sim.parties.refusal("party.wedding", host.uid, guests, "home")).is_equal("Precisa estar namorando")
	assert_str(sim.parties.refusal("party.dinner", host.uid, guests, "lot.park")).is_not_empty()
	var funds: int = sim.funds
	assert_str(sim.parties.organize("party.birthday", host.uid, guests, 120)).is_empty()
	assert_int(sim.funds).is_equal(funds - 120)
	assert_bool(sim.parties.running()).is_false()
	assert_str(sim.parties.organize("party.house", host.uid, guests)).is_equal("Já há um evento marcado")
	SimFixture.run(sim, 121)
	assert_bool(sim.parties.running()).is_true()


func test_guests_arrive_within_an_hour_and_leave() -> void:
	var sim: WorldSim = _world()
	var host: ResidentState = SimFixture.resident(sim)
	var objects: int = sim.lot.objects.size()
	assert_str(sim.parties.organize("party.house", host.uid, _friends(sim, 4))).is_empty()
	SimFixture.run(sim, 60)
	assert_int(_guests_present(sim)).is_equal(4)
	assert_int(sim.lot.objects.size()).is_greater(objects)
	SimFixture.run(sim, 5 * 60)
	assert_bool(sim.parties.party.is_empty()).is_true()
	SimFixture.run(sim, 90)
	assert_int(_guests_present(sim)).is_equal(0)
	assert_int(sim.lot.objects.size()).is_equal(objects)


func test_each_goal_is_detected_and_medals() -> void:
	for met: int in 4:
		var sim: WorldSim = _world(3)
		var host: ResidentState = SimFixture.resident(sim)
		var guests: Array = _friends(sim, 3)
		sim.autonomy_level = WorldSim.Autonomy.OFF
		_start(sim, "party.birthday", guests)
		var funds: int = sim.funds
		if met >= 1:
			_done(sim, host.uid, "int.party.candles")
		if met >= 2:
			for i: int in 3:
				_done(sim, host.uid, "int.social.compliment", guests[i])
		if met >= 3:
			# O mesmo convidado duas vezes vale uma.
			_done(sim, guests[0], "int.radio.dance")
			_done(sim, guests[0], "int.radio.dance")
			assert_int(sim.parties.met_count()).is_equal(2)
			_done(sim, guests[1], "int.radio.dance")
		assert_int(sim.parties.met_count()).is_equal(met)
		sim.parties.finish()
		assert_int(sim.parties.last["medal"]).is_equal(met)
		assert_int(sim.funds - funds).is_equal([0, 0, 100, 200][met])
		assert_bool(host.buffs.has(["buff.party_flop", "buff.party_nice", "buff.party_joy", "buff.party_joy"][met])).is_true()


func test_house_dinner_and_date_goals() -> void:
	var sim: WorldSim = _world(2)
	var host: ResidentState = SimFixture.resident(sim)
	var guests: Array = _friends(sim, 3)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	_start(sim, "party.house", guests)
	for uid: int in guests:
		_done(sim, uid, "int.party.snack")
		_done(sim, uid, "int.radio.dance")
	for i: int in 4:
		_done(sim, host.uid, "int.social.chat", guests[i % 3])
	assert_int(sim.parties.met_count()).is_equal(3)
	var before: float = sim.relations.friendship(guests[0], host.uid)
	sim.relations.change(host.uid, guests[0], -50.0, 0.0, sim.minute)
	before = sim.relations.friendship(guests[0], host.uid)
	sim.parties.finish()
	assert_float(sim.relations.friendship(guests[0], host.uid)).is_equal(before + 8.0)
	SimFixture.run(sim, 120)
	_start(sim, "party.dinner", guests)
	_done(sim, host.uid, "int.stove.cook")
	for uid: int in guests:
		_done(sim, uid, "int.party.dine")
	for i: int in 5:
		_done(sim, host.uid, "int.social.joke", guests[i % 3])
	var xp: float = host.skills.get("skill.cooking", 0.0)
	sim.parties.finish()
	assert_float(host.skills["skill.cooking"]).is_equal(xp + 120.0)
	SimFixture.run(sim, 120)
	var partner: int = guests[0]
	_start(sim, "party.date", [partner])
	_done(sim, host.uid, "int.social.compliment", partner)
	_done(sim, partner, "int.social.compliment", host.uid)
	_done(sim, host.uid, "int.social.flirt", partner)
	_done(sim, host.uid, "int.party.snack")
	assert_int(sim.parties.met_count()).is_equal(2)
	_done(sim, partner, "int.party.snack")
	var romance: float = sim.relations.romance(host.uid, partner)
	sim.parties.finish()
	assert_float(sim.relations.romance(host.uid, partner)).is_equal(romance + 15.0)
	assert_object(sim.lot.find_object("obj.memory.frame")).is_not_null()


func test_wedding_marries_the_couple() -> void:
	var sim: WorldSim = _world(5)
	var host: ResidentState = SimFixture.resident(sim)
	var guests: Array = _friends(sim, 4)
	sim.relations.set_bond(host.uid, guests[0], "dating")
	sim.autonomy_level = WorldSim.Autonomy.OFF
	_start(sim, "party.wedding", guests)
	assert_object(sim.lot.find_object("obj.party.arch")).is_not_null()
	assert_bool(sim.order(host.uid, "int.party.vows", sim.lot.find_object("obj.party.arch").uid)).is_true()
	SimFixture.run_until_idle(sim, host, 200)
	assert_str(sim.relations.bond(host.uid, guests[0])).is_equal("married")
	for uid: int in guests:
		_done(sim, uid, "int.party.cake")
	_done(sim, guests[1], "int.radio.dance")
	var funds: int = sim.funds
	sim.parties.finish()
	assert_int(sim.parties.last["medal"]).is_equal(3)
	assert_int(sim.funds).is_equal(funds + 1000)


## Festa inteira só com autonomia: as metas andam sozinhas.
func test_full_party_runs_on_autonomy() -> void:
	var total: int = 0
	for seed_value: int in [1, 4, 7]:
		var sim: WorldSim = _world(seed_value)
		var host: ResidentState = SimFixture.resident(sim)
		assert_str(sim.parties.organize("party.birthday", host.uid, _friends(sim, 3))).is_empty()
		SimFixture.run(sim, 4 * 60 + 1)
		assert_bool(sim.parties.party.is_empty()).is_true()
		total += int(sim.parties.last["met"])
	# Em três festas, pelo menos a maioria das metas sai sem ajuda.
	assert_int(total).is_greater_equal(6)


func test_save_load_in_the_middle_of_a_party() -> void:
	var sim: WorldSim = _world(6)
	var host: ResidentState = SimFixture.resident(sim)
	assert_str(sim.parties.organize("party.house", host.uid, _friends(sim, 3))).is_empty()
	SimFixture.run(sim, 45)
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict()))
	var other: WorldSim = _world(9)
	assert_array(other.load_dict(data)).is_empty()
	assert_bool(other.parties.running()).is_true()
	SimFixture.run(sim, 400)
	SimFixture.run(other, 400)
	assert_bool(other.parties.party.is_empty()).is_true()
	assert_str(JSON.stringify(other.to_dict())).is_equal(JSON.stringify(sim.to_dict()))


func test_party_at_the_park() -> void:
	var sim: WorldSim = _world(2)
	var host: ResidentState = SimFixture.resident(sim)
	assert_str(sim.parties.organize("party.birthday", host.uid, _friends(sim, 3), 0, "lot.park")).is_empty()
	assert_str(sim.town.active_id).is_equal("lot.park")
	SimFixture.run(sim, 90)
	assert_int(_guests_present(sim)).is_greater_equal(3)
	SimFixture.run(sim, 200)
	assert_bool(sim.parties.party.is_empty()).is_true()


func test_leaving_the_venue_ends_the_party_and_removes_the_props() -> void:
	var sim: WorldSim = _world(2)
	var host: ResidentState = SimFixture.resident(sim)
	var objects: int = sim.lot.objects.size()
	assert_str(sim.parties.organize("party.house", host.uid, _friends(sim, 3))).is_empty()
	SimFixture.run(sim, 30)
	var going: Array = sim.town.travelers_available().map(func(who: ResidentState) -> int: return who.uid)
	assert_str(sim.town.travel(going, "lot.park")).is_empty()
	SimFixture.run(sim, 2)
	assert_bool(sim.parties.party.is_empty()).is_true()
	assert_int(sim.town.lots[sim.town.home_id].objects.size()).is_equal(objects)

