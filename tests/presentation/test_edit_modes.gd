extends GdUnitTestSuite
## Integração: cliques nos modos compra e obra, sem janela.


func after_test() -> void:
	GameState.set_mode(GameState.Mode.LIVE)
	GameState.wall_mode = GameState.Walls.CUTAWAY
	GameClock.set_speed(1)


func _open() -> Node3D:
	SimWorld.new_world(5)
	GameClock.set_speed(2)
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	for i: int in 3:
		await get_tree().process_frame
	return main


func _screen_of(main: Node3D, point: Vector3) -> Vector2:
	return (main.get("camera") as DollhouseCamera).camera.unproject_position(point)


func test_edit_modes_pause_and_restore_speed() -> void:
	await _open()
	GameState.set_mode(GameState.Mode.BUY)
	assert_int(GameClock.speed_index).is_equal(0)
	GameState.set_mode(GameState.Mode.BUILD)
	GameState.set_mode(GameState.Mode.LIVE)
	assert_int(GameClock.speed_index).is_equal(2)


func test_buy_by_clicking_then_move_and_sell() -> void:
	var main: Node3D = await _open()
	var editor: EditController = main.get("editor")
	GameState.set_mode(GameState.Mode.BUY)
	editor.start_placing("obj.radio")
	var spot: Vector2 = _screen_of(main, Vector3(10.5, 0, 6.5))
	editor.press(spot)
	editor.release(spot)
	assert_int(SimWorld.sim.funds).is_equal(20000 - 120)
	editor.cancel()
	await get_tree().process_frame
	var uid: int = SimWorld.sim.editor.last_uid
	editor.press(_screen_of(main, Vector3(10.5, 0.3, 6.5)))
	assert_int(editor.moving_uid).is_equal(uid)
	editor.release(_screen_of(main, Vector3(10.5, 0, 8.5)))
	assert_that(SimWorld.active_lot.objects[uid].cell).is_equal(Vector2i(10, 8))
	await get_tree().process_frame
	editor.pick_up(uid)
	editor.sell_held()
	assert_bool(SimWorld.active_lot.objects.has(uid)).is_false()
	assert_int(SimWorld.sim.funds).is_equal(20000)


func test_build_tools_draw_walls_door_and_floor_by_dragging() -> void:
	var main: Node3D = await _open()
	var build: BuildTools = (main.get("editor") as EditController).build
	var camera: DollhouseCamera = main.get("camera")
	camera.frame(Vector3(10, 0, 8), 26.0, 0.0)
	GameState.set_mode(GameState.Mode.BUILD)
	await get_tree().process_frame
	build.choose_tool(&"room")
	build.press(_screen_of(main, Vector3(1, 0, 1)))
	build.release(_screen_of(main, Vector3(4, 0, 4)))
	assert_int(SimWorld.sim.rooms().rooms.size()).is_equal(3)
	await get_tree().process_frame
	await get_tree().process_frame
	build.choose_tool(&"door")
	var south: Vector2 = _screen_of(main, Vector3(2.5, 0.1, 4.0))
	build.press(south)
	build.release(south)
	assert_str(SimWorld.active_lot.openings.get(Vector3i(2, 4, 0), "")).is_equal("opening.door_wood")
	build.choose_tool(&"erase")
	build.press(_screen_of(main, Vector3(1, 0, 1)))
	build.release(_screen_of(main, Vector3(4, 0, 1)))
	assert_bool(SimWorld.active_lot.walls.has(Vector3i(2, 1, 0))).is_false()


## BUG-007: tudo do modo compra cabe em 1280 de largura.
func test_shop_bar_fits_the_default_window() -> void:
	var main: Node3D = await _open()
	GameState.set_mode(GameState.Mode.BUY)
	for i: int in 3:
		await get_tree().process_frame
	var panel: ShopPanel = main.find_children("*", "ShopPanel", true, false)[0]
	assert_float(panel.get_combined_minimum_size().x).is_less_equal(1260.0)
	for button: Node in panel.find_children("*", "Button", true, false):
		if not button.get_parent().get_parent() is ScrollContainer:
			assert_float((button as Button).get_global_rect().end.x).is_less_equal(1280.0)


## BUG-010: nunca mais de 4 avisos na tela, mesmo todos no mesmo quadro.
func test_toasts_never_exceed_the_limit() -> void:
	var main: Node3D = await _open()
	var hud: LiveHud = main.get("hud")
	for i: int in 12:
		hud.toast("aviso %d" % i)
	assert_int((hud.get("_toasts") as VBoxContainer).get_child_count()).is_equal(LiveHud.MAX_TOASTS)
