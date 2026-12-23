extends GdUnitTestSuite
## V7: dedicatória, tutorial, ajuda, configurações e salvamento automático.


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func test_dedication_side_file_wins_over_embedded() -> void:
	var folder: String = create_temp_dir("dedication")
	var embedded: String = DedicationScreen.read("")
	assert_str(embedded).is_not_empty()
	assert_str(DedicationScreen.read(folder)).is_equal(embedded)
	_write(folder.path_join("dedicatoria.txt"), "Para você, com carinho.\r\nAté já!\r\n".to_utf8_buffer())
	assert_str(DedicationScreen.read(folder)).is_equal("Para você, com carinho.\nAté já!")
	# Arquivo vazio: a tela é pulada.
	_write(folder.path_join("dedicatoria.txt"), "  \n".to_utf8_buffer())
	assert_str(DedicationScreen.read(folder)).is_empty()
	# "ANSI" do Bloco de Notas e textos longos.
	_write(folder.path_join("dedicatoria.txt"), PackedByteArray([0x56, 0x6F, 0x63, 0xEA]))
	assert_str(DedicationScreen.read(folder)).is_equal("Você")
	_write(folder.path_join("dedicatoria.txt"), "a ".repeat(900).to_utf8_buffer())
	assert_int(DedicationScreen.read(folder).length()).is_less_equal(DedicationScreen.LIMIT)


func test_dedication_screen_shows_and_continues() -> void:
	var screen: DedicationScreen = auto_free(DedicationScreen.new())
	add_child(screen)
	var done: Array[bool] = [false]
	screen.finished.connect(func() -> void: done[0] = true)
	screen.open()
	assert_bool(screen.visible).is_true()
	screen.close()
	assert_bool(screen.visible).is_false()
	assert_bool(done[0]).is_true()


func test_tutorial_advances_by_doing() -> void:
	var tutorial: Tutorial = auto_free(Tutorial.new())
	add_child(tutorial)
	var before: Variant = Settings.get_value("game", "tutorial_done", false)
	tutorial.start()
	assert_str(tutorial.step()).is_equal("camera")
	tutorial.did("buy")
	assert_str(tutorial.step()).is_equal("camera")
	for action: String in ["camera", "action"]:
		tutorial.did(action)
	assert_str(tutorial.step()).is_equal("")
	tutorial.advance()
	for action: String in ["speed", "buy", "cook"]:
		assert_str(tutorial.step()).is_equal(action)
		tutorial.did(action)
	EventBus.game_saved.emit("slot_1")
	assert_bool(tutorial.visible).is_false()
	Settings.option("game", "tutorial_done", before)


func test_help_has_every_tab_and_recipe() -> void:
	assert_array(HelpScreen.tabs()).is_equal(["Controles", "Necessidades", "Carreiras", "Receitas", "Construção"])
	var tabs: Array = ContentDB.config("config.help")["tabs"]
	assert_int(HelpScreen.lines(tabs[2]).size()).is_greater_equal(ContentDB.library.careers.size())
	assert_int(HelpScreen.lines(tabs[3]).size()).is_greater_equal(ContentDB.library.recipes.size())
	var help: HelpScreen = auto_free(HelpScreen.new())
	add_child(help)
	help.open()
	assert_bool(help.visible).is_true()
	help.close()


func test_autosave_modes() -> void:
	var before: Variant = Settings.get_value("game", "autosave_mode", -1)
	Settings.set_value("game", "autosave_mode", 0)
	assert_int(SaveManager.autosave_mode()).is_equal(0)
	Settings.set_value("game", "autosave_mode", 2)
	assert_int(SaveManager.autosave_mode()).is_equal(2)
	Settings.set_value("game", "autosave_mode", null if int(before) < 0 else before)


func test_settings_apply_scale_and_quality() -> void:
	var scale: Variant = Settings.get_value("display", "ui_scale", 1.0)
	Settings.set_value("display", "ui_scale", 2.0)
	assert_float(Settings.ui_scale()).is_equal(1.3)
	Settings.set_value("display", "ui_scale", scale)
