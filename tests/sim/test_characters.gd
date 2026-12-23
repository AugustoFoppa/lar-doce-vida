extends GdUnitTestSuite
## V5: aparência (ajustes, roupas por ocasião, acessórios), editor no jogo,
## traços e aspirações novos. Saves antigos continuam abrindo.

var _content: ContentLibrary


func before() -> void:
	_content = SimFixture.library()


func _world() -> WorldSim:
	var sim: WorldSim = SimFixture.world(9, _content)
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.funds = 100000
	return sim


func test_new_fields_round_trip_and_bad_values_are_ignored() -> void:
	var look := CharacterAppearance.from_dict({"sliders": {"head": 9.0, "ears": -0.5, "nada": 1.0}, "streaks": true,
			"hair_color2": "ff0000", "skin_mark": "vitiligo", "outfits": {"sleep": {"top": "pajama", "bottom": "?"},
			"daily": {"top": "tank"}, "lua": {}}})
	assert_float(look.slider("head")).is_equal(1.0)
	assert_float(look.slider("ears")).is_equal(-0.5)
	assert_bool(look.sliders.has("nada")).is_false()
	assert_array(look.outfits.keys()).contains_exactly(["sleep"])
	assert_bool((look.outfits["sleep"] as Dictionary).has("bottom")).is_false()
	var copy := CharacterAppearance.from_dict(JSON.parse_string(JSON.stringify(look.to_dict())))
	assert_dict(copy.to_dict()).is_equal(look.to_dict())
	# Aparência antiga não ganha campos ao ser regravada.
	assert_bool(CharacterAppearance.from_dict({}).to_dict().has("sliders")).is_false()


func test_every_combination_builds_for_every_age() -> void:
	var rig: CharacterRig = auto_free(CharacterRig.new())
	var count: int = CharacterAppearance.HAIR_STYLES.size()
	for age: String in ["child", "teen", "adult", "elder"]:
		rig.age_group = age
		for i: int in count:
			var value: float = [-1.0, 0.0, 1.0][i % 3]
			var sliders: Dictionary = {}
			for key: String in CharacterAppearance.SLIDERS:
				sliders[key] = value
			rig.set_appearance(CharacterAppearance.from_dict({"hair_style": CharacterAppearance.HAIR_STYLES[i],
					"top": CharacterAppearance.TOPS[i % CharacterAppearance.TOPS.size()],
					"bottom": CharacterAppearance.BOTTOMS[i % CharacterAppearance.BOTTOMS.size()],
					"shoes": CharacterAppearance.SHOES[i % CharacterAppearance.SHOES.size()],
					"accessory": CharacterAppearance.ACCESSORIES[i % CharacterAppearance.ACCESSORIES.size()],
					"skin_mark": CharacterAppearance.SKIN_MARKS[i % 4], "streaks": i % 2 == 0, "sliders": sliders}))
			if CharacterAppearance.HAIR_STYLES[i] != "bald":
				assert_object(rig.joint(&"head").get_node_or_null("hair")) \
						.override_failure_message(CharacterAppearance.HAIR_STYLES[i]).is_not_null()
	# Cotovelo dobrado leva o osso de baixo junto (braço sem emenda).
	rig.play(&"phone", true)
	var skeletons: Array[Node] = rig.joint(&"shoulder_r").find_children("*", "Skeleton3D", true, false)
	assert_int(skeletons.size()).is_equal(1)
	var bent: Quaternion = (skeletons[0] as Skeleton3D).get_bone_pose_rotation(1)
	assert_float(bent.angle_to(rig.joint(&"elbow_r").quaternion)).is_less(0.01)
	assert_float(bent.angle_to(Quaternion.IDENTITY)).is_greater(1.0)


func test_two_hundred_random_people_are_valid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in 200:
		var data: Dictionary = Household.random_appearance(_content, rng, ["f", "m", "x"][i % 3])
		var look := CharacterAppearance.from_dict(data)
		for key: String in ["hair_style", "top", "bottom", "shoes", "accessory"]:
			assert_str(str(look.get(key))).is_equal(str(data[key]))
		assert_bool(look.top in ["pajama", "swimsuit"]).is_false()


func test_outfit_follows_the_occasion_and_survives_save() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	who.appearance = CharacterAppearance.from_dict({"top": "tshirt", "outfits": {"party": {"top": "floral_shirt"}}})
	assert_str(Occasion.current(sim, who)).is_equal("daily")
	for occasion: String in ["sleep", "swim", "exercise", "work", "party"]:
		var look: CharacterAppearance = Occasion.look(_content, who, occasion)
		assert_bool(look.to_dict() != who.appearance.to_dict()).override_failure_message(occasion).is_true()
	assert_str(Occasion.look(_content, who, "party").top).is_equal("floral_shirt")
	assert_str(Occasion.look(_content, who, "sleep").top).is_equal("pajama")
	who.career = "career.art"
	assert_str(Occasion.look(_content, who, "work").bottom).is_equal("overalls")
	# Dormindo de verdade: a ação pede o pijama.
	assert_str(sim.editor.buy("obj.bed.single", Vector2i(2, 11), 2)).is_empty()
	who.needs["need.energy"] = 5.0
	assert_bool(sim.order(who.uid, "int.bed.sleep", sim.editor.last_uid)).is_true()
	var seen: bool = false
	for i: int in 200:
		SimFixture.run(sim, 1)
		seen = seen or Occasion.current(sim, who) == "sleep"
	assert_bool(seen).is_true()
	who.leaving = "work"
	sim.runner.cancel(who, who.queue[0].uid if not who.queue.is_empty() else 0)
	who.queue.clear()
	assert_str(Occasion.current(sim, who)).is_equal("work")
	var copy := WorldSim.new(_content)
	assert_array(copy.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict()))) as Array).is_empty()
	assert_dict(copy.residents[who.uid].appearance.to_dict()).is_equal(who.appearance.to_dict())


func test_mirror_asks_for_the_look_editor() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	var asked: Array[int] = []
	sim.look_requested.connect(func(uid: int) -> void: asked.append(uid))
	assert_str(sim.editor.buy("obj.wardrobe", Vector2i(2, 11), 2)).is_empty()
	assert_bool(sim.order(who.uid, "int.look.edit", sim.editor.last_uid)).is_true()
	SimFixture.run_until_idle(sim, who)
	assert_array(asked).contains_exactly([who.uid])
	var data: Dictionary = who.appearance.to_dict()
	data["hair_style"] = "dreads"
	assert_bool(sim.set_look(who.uid, data)).is_true()
	assert_str(who.appearance.hair_style).is_equal("dreads")


func test_traits_change_the_simulation() -> void:
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	who.traits.assign(["trait.night_owl"])
	who.aspiration = ""
	assert_float(TraitRules.hour_decay_factor(_content, who, "need.energy", 23)).is_equal(0.8)
	assert_float(TraitRules.hour_decay_factor(_content, who, "need.energy", 12)).is_equal(1.0)
	who.traits.assign(["trait.homebody", "trait.tidy", "trait.dreamer"])
	assert_float(TraitRules.gain_factor(_content, who, "need.fun", false, true)).is_equal(1.2)
	assert_float(TraitRules.gain_factor(_content, who, "need.fun", true, true)).is_equal(1.0)
	assert_float(TraitRules.chore_factor(_content, who)).is_greater(1.0)
	assert_int(TraitRules.extra_wants(_content, who)).is_equal(1)
	assert_int(_content.traits.size()).is_greater_equal(21)


func test_eight_aspirations_unlock_their_exclusive_object() -> void:
	assert_int(_content.aspirations.size()).is_equal(8)
	var sim: WorldSim = _world()
	var who: ResidentState = SimFixture.resident(sim)
	for id: String in _content.aspirations:
		var reward: String = _content.aspirations[id].reward_object
		assert_bool(_content.objects.has(reward)).override_failure_message(id).is_true()
		who.aspiration = id
		who.goals_done.clear()
		assert_str(sim.editor.buy(reward, Vector2i(9, 3), 0)).override_failure_message(id).is_not_empty()
		for i: int in _content.aspirations[id].goals.size():
			who.goals_done.append(i)
		assert_bool(sim.unlocked(id)).is_true()
	who.aspiration = "asp.home"
	who.goals_done.clear()
	sim.wants.check_aspiration(who)
	assert_bool(0 in who.goals_done).is_true()


func test_old_saves_still_open() -> void:
	var sim: WorldSim = _world()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/save_fase1.json"))
	assert_array(sim.load_dict(data as Dictionary) as Array).is_empty()
	for who: ResidentState in sim.residents.values():
		assert_str(who.appearance.skin_mark).is_equal("none")
