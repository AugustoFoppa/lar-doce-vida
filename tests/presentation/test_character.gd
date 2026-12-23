extends GdUnitTestSuite


func test_appearance_round_trip_and_clamping() -> void:
	var appearance := CharacterAppearance.from_dict({"hair_style": "bun", "top": "dress", "height": 9.0, "width": 1.2})
	assert_float(appearance.height).is_equal_approx(CharacterAppearance.HEIGHT_RANGE.y, 0.00001)
	var copy := CharacterAppearance.from_dict(appearance.to_dict())
	assert_dict(copy.to_dict()).is_equal(appearance.to_dict())
	assert_str(CharacterAppearance.from_dict({"hair_style": "?"}).hair_style).is_equal("short")


func test_every_style_and_animation_builds() -> void:
	var rig: CharacterRig = auto_free(CharacterRig.new())
	for style: String in CharacterAppearance.HAIR_STYLES:
		for i: int in 8:
			rig.set_appearance(CharacterAppearance.from_dict({"hair_style": style, "top": CharacterAppearance.TOPS[i],
					"bottom": CharacterAppearance.BOTTOMS[i % 6], "shoes": CharacterAppearance.SHOES[i % 4],
					"accessory": CharacterAppearance.ACCESSORIES[i], "eyes": i % 4, "nose": i % 4, "mouth": i % 4}))
	for animation: StringName in CharacterRig.ANIMATIONS:
		rig.play(animation)
		rig.advance(0.5)
		assert_str(String(rig.animation)).is_equal(String(animation))


func test_sit_bends_legs_and_sleep_lies_down() -> void:
	var rig: CharacterRig = auto_free(CharacterRig.new())
	rig.play(&"sit", true)
	assert_float(rig.joint(&"hip_l").rotation.x).is_less(-1.2)
	assert_float(rig.joint(&"knee_l").rotation.x).is_greater(1.2)
	rig.play(&"sleep", true)
	var body := rig.joint(&"hips").get_parent() as Node3D
	assert_float(body.rotation.x).is_equal_approx(-PI * 0.5, 0.001)


func test_camera_limits_zoom_and_target() -> void:
	var camera: DollhouseCamera = auto_free(DollhouseCamera.new())
	camera.zoom(100)
	assert_float(camera.distance).is_equal(DollhouseCamera.MAX_DISTANCE)
	camera.zoom(-200)
	assert_float(camera.distance).is_equal(DollhouseCamera.MIN_DISTANCE)
	camera.pan(Vector2(1, 1), 500.0)
	assert_bool(camera.bounds.grow(0.001).has_point(Vector2(camera.target.x, camera.target.z))).is_true()
	assert_float(camera.pitch_for(DollhouseCamera.MIN_DISTANCE)).is_equal(DollhouseCamera.MIN_PITCH)
	assert_float(camera.pitch_for(DollhouseCamera.DEFAULT_DISTANCE)).is_equal(DollhouseCamera.DEFAULT_PITCH)
	assert_float(camera.pitch_for(DollhouseCamera.MAX_DISTANCE)).is_equal(DollhouseCamera.MAX_PITCH)
