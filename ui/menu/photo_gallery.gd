class_name PhotoGallery
extends CanvasLayer
## Galeria: grade de miniaturas, foto grande, apagar, abrir a pasta e colar no diário.

var _root := Control.new()
var _box := VBoxContainer.new()
var _in_game: bool = false
var _shown: String = ""
var _confirming: bool = false
var _message: String = ""


func _init() -> void:
	layer = 12
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.COCOA, 0.75)
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 14, 2, 16))
	center.add_child(panel)
	_box.add_theme_constant_override("separation", 8)
	panel.add_child(_box)


func open(in_game: bool) -> void:
	_in_game = in_game
	_shown = ""
	_confirming = false
	_message = ""
	visible = true
	_rebuild()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"close_menu"):
		if _shown.is_empty():
			visible = false
		else:
			_shown = ""
			_rebuild()
	get_viewport().set_input_as_handled()


func show_photo(name_: String) -> void:
	_shown = name_
	_confirming = false
	_message = ""
	_rebuild()


func _rebuild() -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_child(UiTheme.label("Fotos", 24))
	if _shown.is_empty():
		_grid()
	else:
		_single()
	if not _message.is_empty():
		_box.add_child(UiTheme.label(_message, 13, UiTheme.WINE))


func _grid() -> void:
	var names: Array[String] = PhotoStore.list()
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(820, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	for name_: String in names.slice(0, 60):
		var button: Button = UiTheme.button("")
		button.name = name_
		button.icon = PhotoStore.texture(name_, 250)
		button.custom_minimum_size = Vector2(262, 150)
		button.pressed.connect(func() -> void: show_photo.call_deferred(name_))
		grid.add_child(button)
	if names.is_empty():
		_box.add_child(UiTheme.label("Ainda não há fotos. Aperte F durante o jogo para tirar a primeira.", 14))
	var row: HBoxContainer = _row()
	_button(row, "Abrir pasta", "open_folder", _open_folder)
	_button(row, "Fechar", "close", func() -> void: visible = false)


func _single() -> void:
	var picture := TextureRect.new()
	picture.texture = PhotoStore.texture(_shown, 1280)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(820, 460)
	_box.add_child(picture)
	var row: HBoxContainer = _row()
	if _confirming:
		_box.add_child(UiTheme.label("Apagar esta foto? Não dá para desfazer.", 14, UiTheme.WINE))
		_button(row, "Apagar", "delete_ok", func() -> void:
			PhotoStore.remove(_shown)
			show_photo(""))
		_button(row, "Voltar", "delete_back", show_photo.bind(_shown))
		return
	if _in_game:
		_button(row, "Colar no diário", "paste", paste)
	_button(row, "Abrir pasta", "open_folder", _open_folder)
	_button(row, "Apagar", "delete", func() -> void:
		_confirming = true
		_rebuild())
	_button(row, "Voltar", "back", show_photo.bind(""))


## Entrada nova no diário com a foto e as pessoas que aparecem nela.
func paste() -> void:
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(PhotoStore.folder.path_join(_shown + ".json")))
	var people: Array = (meta as Dictionary).get("people", []) if meta is Dictionary else []
	var entry: Dictionary = SimWorld.sim.diary.add("photo", "Uma foto para guardar.", people)
	entry["photo"] = _shown
	_message = "Colada no diário."
	_rebuild()


func _open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(PhotoStore.folder)
	OS.shell_open(ProjectSettings.globalize_path(PhotoStore.folder))


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	return row


func _button(parent: Control, text: String, id: String, action: Callable) -> void:
	var button: Button = UiTheme.button(text)
	button.name = id
	button.pressed.connect(func() -> void: action.call_deferred())
	parent.add_child(button)
