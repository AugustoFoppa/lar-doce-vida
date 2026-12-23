extends GdUnitTestSuite
## Criador de personagem: limites, sorteio, aparência salva e efeito dos traços.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func test_trait_limits_and_conflicts() -> void:
	var draft := FamilyDraft.new(_content, 1)
	draft.member(0)["traits"] = []
	draft.set_age(0, "adult")
	assert_bool(draft.toggle_trait(0, "trait.lazy")).is_true()
	assert_bool(draft.toggle_trait(0, "trait.active")).is_false()
	assert_bool(draft.toggle_trait(0, "trait.neat")).is_true()
	assert_bool(draft.toggle_trait(0, "trait.funny")).is_true()
	assert_bool(draft.toggle_trait(0, "trait.shy")).is_false()
	draft.set_age(0, "child")
	assert_array(draft.member(0)["traits"]).contains_exactly(["trait.lazy"])
	assert_bool(draft.errors().any(func(e: String) -> bool: return e.contains("adulto"))).is_true()
	draft.set_age(0, "teen")
	assert_bool(draft.toggle_trait(0, "trait.funny")).is_true()
	assert_bool(draft.toggle_trait(0, "trait.shy")).is_false()


func test_random_characters_and_families_are_valid_a_hundred_times() -> void:
	for i: int in 100:
		var draft := FamilyDraft.new(_content, i)
		draft.add_random()
		draft.randomize_member(0)
		assert_array(draft.errors()).override_failure_message("semente %d: %s" % [i, draft.errors()]).is_empty()
		var look: Dictionary = draft.member(0)["appearance"]
		assert_dict(CharacterAppearance.from_dict(look).to_dict()).contains_keys(["top", "eyes"])
		assert_str(CharacterAppearance.from_dict(look).hair_style).is_equal(look["hair_style"])
		assert_dict(look).is_not_equal(draft.member(1)["appearance"])
		draft.ready_made()
		assert_array(draft.errors()).is_empty()


func test_family_rules_block_bad_relations() -> void:
	var draft := FamilyDraft.new(_content, 4)
	draft.add_random()
	draft.add_random()
	draft.set_age(2, "child")
	draft.set_relation(2, 0, "child")
	assert_str(draft.relation(0, 2)).is_equal("parent")
	assert_array(draft.errors()).is_empty()
	draft.set_relation(0, 2, "couple")
	assert_array(draft.errors()).is_not_empty()
	draft.set_relation(0, 2, "")
	draft.set_relation(0, 1, "sibling")
	(draft.spec["relations"] as Array).append({"type": "couple", "a": 0, "b": 1})
	assert_array(draft.errors()).is_not_empty()
	assert_bool(draft.remove_member(0)).is_true()
	assert_array(draft.spec["relations"]).is_empty()
	draft.spec["family_name"] = "  "
	assert_array(draft.errors()).is_not_empty()
	while draft.add_random() >= 0:
		pass
	assert_int(draft.members().size()).is_equal(8)


func test_created_family_moves_in_and_looks_survive_save() -> void:
	var draft := FamilyDraft.new(_content, 12)
	draft.ready_made()
	draft.add_random()
	draft.set_age(2, "child")
	draft.set_relation(0, 2, "parent")
	var sim := WorldSim.new(_content)
	assert_array(sim.new_world(3, "lot.sunflower", draft.spec)).is_empty()
	assert_int(sim.funds).is_equal(20000 - 17000)
	var people: Array[ResidentState] = sim.household_members()
	assert_int(people.size()).is_equal(3)
	assert_str(sim.relations.bond(people[0].uid, people[1].uid)).is_equal("dating")
	assert_bool(sim.relations.are_relatives(people[0].uid, people[2].uid)).is_true()
	var loaded: WorldSim = QaHelpers.round_trip(sim)
	for i: int in 3:
		var before: ResidentState = people[i]
		var after: ResidentState = loaded.residents[before.uid]
		assert_dict(after.appearance.to_dict()).is_equal(before.appearance.to_dict())
		assert_dict(after.appearance.to_dict()).is_equal(CharacterAppearance.from_dict(draft.member(i)["appearance"]).to_dict())
		assert_array(after.traits).is_equal(before.traits)
		assert_str(after.age).is_equal(before.age)
		assert_str(after.aspiration).is_equal(before.aspiration)
	assert_str(loaded.family_name).is_equal(draft.spec["family_name"])


func test_old_outfit_saves_still_load() -> void:
	assert_str(CharacterAppearance.from_dict({"outfit": "dress"}).top).is_equal("dress")
	assert_str(CharacterAppearance.from_dict({"outfit": "shorts"}).bottom).is_equal("shorts")


# --- Efeito dos traços ---------------------------------------------------------

func _with(traits: Array) -> WorldSim:
	var sim: WorldSim = SimFixture.world(1, _content)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	SimFixture.resident(sim).traits.assign(traits)
	return sim


func _lost(traits: Array, need: String) -> float:
	var sim: WorldSim = _with(traits)
	var before: float = SimFixture.resident(sim).needs[need]
	SimFixture.run(sim, 120)
	return before - SimFixture.resident(sim).needs[need]


func test_traits_change_decay() -> void:
	assert_float(_lost(["trait.lazy"], "need.energy")).is_equal_approx(_lost([], "need.energy") * 1.2, 0.01)
	assert_float(_lost(["trait.active"], "need.energy")).is_equal_approx(_lost([], "need.energy") * 0.85, 0.01)
	assert_float(_lost(["trait.foodie"], "need.hunger")).is_equal_approx(_lost([], "need.hunger") * 1.25, 0.01)
	assert_float(_lost(["trait.shy"], "need.social")).is_equal_approx(_lost([], "need.social") * 0.6, 0.01)


func test_traits_change_what_autonomy_wants() -> void:
	for row: Array in [["trait.bookworm", "int.bookshelf.read", "obj.bookshelf", "need.fun", 1.6],
			["trait.neat", "int.shower.take", "obj.shower.basic", "need.hygiene", 1.4],
			["asp.mind", "int.bookshelf.read", "obj.bookshelf", "need.fun", 1.2]]:
		var sim: WorldSim = _with([])
		var who: ResidentState = SimFixture.resident(sim)
		who.needs[row[3]] = 30.0
		var state: ObjectState = sim.lot.find_object(row[2])
		var def: InteractionDef = _content.interactions[row[1]]
		var plain: float = sim.autonomy.score(who, state, def)
		if str(row[0]).begins_with("asp."):
			who.aspiration = row[0]
		else:
			who.traits.assign([row[0]])
		assert_float(sim.autonomy.score(who, state, def)).is_equal_approx(plain * float(row[4]), 0.001)


func test_traits_change_mood_and_conversations() -> void:
	var sim: WorldSim = _with(["trait.cheerful"])
	var who: ResidentState = SimFixture.resident(sim)
	SimFixture.run(sim, 1)
	assert_bool(who.buffs.has("buff.cheerful")).is_true()
	assert_str(who.emotion).is_equal("happy")
	who.traits.assign(["trait.slob"])
	who.needs["need.hygiene"] = 10.0
	SimFixture.run(sim, 1)
	assert_bool(who.buffs.has("buff.dirty")).is_false()
	assert_bool(who.buffs.has("buff.cheerful")).is_false()
	var other: ResidentState = sim.add_resident("B", Vector2i(10, 7))
	var joke: SocialDef = _content.socials["int.social.joke"]
	who.traits.assign([])
	var plain: float = sim.social.chance(who, other, joke)
	who.traits.assign(["trait.funny"])
	assert_float(sim.social.chance(who, other, joke)).is_equal_approx(plain + 0.15, 0.001)
	sim.social.apply(who, other, joke, true)
	assert_float(sim.relations.friendship(who.uid, other.uid)).is_equal(6.0)
	who.traits.assign(["trait.outgoing"])
	other.traits.assign(["trait.shy"])
	var stranger: ResidentState = sim.add_resident("C", Vector2i(9, 7))
	stranger.traits.assign(["trait.shy"])
	assert_float(sim.social.chance(who, stranger, joke)).is_equal_approx(joke.chance + 0.1 - 0.05, 0.001)
	who.traits.assign(["trait.romantic"])
	sim.social.apply(who, other, _content.socials["int.social.flirt"], true)
	assert_float(sim.relations.romance(who.uid, other.uid)).is_equal_approx(7.8, 0.001)
