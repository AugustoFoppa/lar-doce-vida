extends GdUnitTestSuite
## Integração: menu inicial → novo jogo → jogar → salvar → carregar.

const DIR := "user://test_saves/menu"


func before_test() -> void:
	SaveManager.store = SaveStore.new(DIR)
	SaveManager.current_slot = ""


func after_test() -> void:
	for slot: String in [SaveStore.AUTO_SLOT] + SaveStore.MANUAL_SLOTS:
		SaveManager.store.delete(slot)
	SaveManager.store = SaveStore.new()
	SaveManager.autosave_enabled = false
	GameClock.set_speed(1)


func _press(menu: GameMenu, text: String) -> void:
	for node: Node in menu.find_children("*", "Button", true, false):
		if (node as Button).text == text and not node.is_queued_for_deletion():
			(node as Button).pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
			return
	fail("botão não encontrado: " + text)


func test_full_flow_title_new_game_save_and_load() -> void:
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	var menu: GameMenu = main.get("menu")
	menu.open_title()
	assert_int(GameClock.speed_index).is_equal(0)
	await _press(menu, "Novo jogo")
	assert_bool(menu.is_open()).is_false()
	var creator: CharacterCreator = main.get("creator")
	var chooser: HouseChooser = main.get("house_chooser")
	var picker: ChallengePicker = main.get("picker")
	assert_bool(picker.visible).is_true()
	(picker.find_child("play_free", true, false) as Button).pressed.emit()
	assert_bool(creator.visible).is_true()
	(creator.find_child("ready", true, false) as Button).pressed.emit()
	(creator.find_child("continue", true, false) as Button).pressed.emit()
	assert_bool(chooser.visible).is_true()
	(chooser.find_child("lot_jasmine", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_bool(chooser.visible or creator.visible).is_false()
	assert_int(SimWorld.sim.household_members().size()).is_equal(2)
	assert_int(SimWorld.sim.funds).is_equal(20000 - 12000)
	assert_int(GameClock.absolute_minute).is_equal(480)
	for i: int in 30:
		GameClock.step_minute()
	GameClock.set_speed(3)
	await main.call("open_pause_menu")
	assert_int(GameClock.speed_index).is_equal(0)
	await _press(menu, "Salvar como…")
	await _press(menu, "Salvar aqui")
	assert_bool(menu.is_open()).is_false()
	assert_int(GameClock.speed_index).is_equal(3)
	assert_bool(SaveManager.store.exists("slot_1")).is_true()
	var funds: int = SimWorld.sim.funds
	SimWorld.sim.editor.buy("obj.radio", Vector2i(10, 6), 0)
	await main.call("open_pause_menu")
	await _press(menu, "Carregar")
	await _press(menu, "Carregar")
	assert_bool(menu.is_open()).is_false()
	assert_int(SimWorld.sim.funds).is_equal(funds)
	# Excluir pede confirmação.
	await main.call("open_pause_menu")
	await _press(menu, "Carregar")
	await _press(menu, "Excluir")
	assert_bool(SaveManager.store.exists("slot_1")).is_true()
	await _press(menu, "Sim")
	assert_bool(SaveManager.store.exists("slot_1")).is_false()
	menu.close()
	# Fechar a janela salva no automático, e "Continuar" volta à mesma cena.
	var camera: DollhouseCamera = main.get("camera")
	camera.frame(Vector3(7, 0, 6), 11.0, 75.0)
	for i: int in 25:
		GameClock.step_minute()
	var minute: int = GameClock.absolute_minute
	var position: Vector2 = SimWorld.sim.residents.values()[0].position
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	SimWorld.new_world(123)
	camera.frame(Vector3(10, 0, 8), 20.0, 0.0)
	menu.open_title()
	await _press(menu, "Continuar")
	assert_int(GameClock.absolute_minute).is_equal(minute)
	assert_vector(SimWorld.sim.residents.values()[0].position).is_equal(position)
	assert_float(camera.yaw_degrees).is_equal(75.0)
	assert_float(camera.distance).is_equal(11.0)
