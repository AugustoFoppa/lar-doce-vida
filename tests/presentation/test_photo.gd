extends GdUnitTestSuite
## G6: modo foto não muda a simulação; galeria grava e apaga os dois arquivos.

const DIR := "user://test_fotos"


func before_test() -> void:
	PhotoStore.folder = DIR


func after_test() -> void:
	for name_: String in PhotoStore.list():
		PhotoStore.remove(name_)
	PhotoStore.folder = "user://fotos"
	GameClock.set_speed(1)


func test_enter_and_exit_change_nothing() -> void:
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed(2)
	var before: String = JSON.stringify(SimWorld.to_dict())
	var photo: PhotoMode = main.get("photo")
	var camera: DollhouseCamera = main.get("camera")
	var yaw: float = camera.yaw_degrees
	photo.enter()
	assert_int(GameClock.speed_index).is_equal(0)
	assert_bool((main.get("hud") as LiveHud).visible).is_false()
	photo.select(SimWorld.sim.household_members()[0].uid)
	photo.pose("cheer")
	photo.face_camera()
	photo.set_hour(22.0)
	photo.set_weather("snow")
	photo.distance = 100.0
	photo.pitch = -20.0
	photo.call("_apply")
	assert_float(photo.distance).is_equal(40.0)
	assert_float(photo.camera.position.y).is_greater(0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	photo.exit()
	assert_str(JSON.stringify(SimWorld.to_dict())).is_equal(before)
	assert_int(GameClock.speed_index).is_equal(2)
	assert_bool((main.get("hud") as LiveHud).visible).is_true()
	assert_bool(camera.camera.current).is_true()
	assert_float(camera.yaw_degrees).is_equal(yaw)


func test_store_saves_lists_and_removes_both_files() -> void:
	var image := Image.create_empty(320, 180, false, Image.FORMAT_RGB8)
	var first: String = PhotoStore.save(image, {"people": ["Nina"]})
	var second: String = PhotoStore.save(image, {})
	assert_str(first).is_not_equal(second)
	assert_int(PhotoStore.list().size()).is_equal(2)
	assert_int(Image.load_from_file(PhotoStore.path(first)).get_width()).is_equal(320)
	PhotoStore.remove(first)
	assert_bool(FileAccess.file_exists(PhotoStore.path(first))).is_false()
	assert_bool(FileAccess.file_exists(DIR.path_join(first + ".json"))).is_false()
	assert_int(PhotoStore.list().size()).is_equal(1)


func test_family_photo_scores_and_goes_to_the_diary() -> void:
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	var sim: WorldSim = SimWorld.sim
	SimWorld.new_world(3, "lot.starter", {"family_name": "Foto", "relations": [], "members": [
		{"name": "Ana", "age": "young", "gender": "f", "traits": [], "aspiration": ""},
		{"name": "Bia", "age": "young", "gender": "f", "traits": [], "aspiration": ""},
		{"name": "Caio", "age": "child", "gender": "m", "traits": [], "aspiration": ""}]})
	sim.legacy.start(sim.household_members()[0].uid)
	var photo: PhotoMode = main.get("photo")
	var name_: String = photo.keep(Image.create_empty(64, 36, false, Image.FORMAT_RGB8), ["Ana", "Bia", "Caio"])
	assert_int(sim.legacy.points).is_equal(5)
	var gallery: PhotoGallery = main.get("gallery")
	gallery.open(true)
	gallery.show_photo(name_)
	gallery.paste()
	assert_str(str(sim.diary.entries.back()["photo"])).is_equal(name_)
	assert_int((sim.diary.entries.back()["people"] as Array).size()).is_equal(3)
