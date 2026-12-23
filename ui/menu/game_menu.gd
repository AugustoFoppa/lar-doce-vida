class_name GameMenu
extends CanvasLayer
## Menu inicial, menu de pausa e telas de salvar/carregar. Pausa o jogo enquanto aberto.

signal opened()
## Tela inicial ligada ou desligada (o HUD some enquanto ela está).
signal title_changed(on: bool)
## O jogador está saindo da partida para o menu inicial.
signal leaving_game()
signal closed()
signal new_game_requested()
signal load_requested(slot: String)
signal save_requested(slot: String)
signal quit_requested()
signal tutorial_requested()
signal help_requested()
signal dedication_requested()
signal legacy_requested()
signal gallery_requested()

enum Page { NONE, TITLE, PAUSE, LOAD, SAVE, CONFIRM, OPTIONS }

const THUMBNAIL := Vector2(176, 99)
const SLOT_NAMES: Dictionary[String, String] = {"auto": "Automático"}

var page: Page = Page.NONE

var _root := Control.new()
var _shade := ColorRect.new()
var _center := CenterContainer.new()
var _back: Page = Page.NONE  ## para onde voltar de LOAD/SAVE/CONFIRM
var _speed_before: int = 1
var _message: String = ""


func _init() -> void:
	layer = 10
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func is_title() -> bool:
	return page == Page.TITLE


func is_open() -> bool:
	return page != Page.NONE


func open_title() -> void:
	_open(Page.TITLE)


func open_pause() -> void:
	_open(Page.PAUSE)


func open_load() -> void:
	_back = page
	_open(Page.LOAD)


func open_options() -> void:
	_back = page
	_open(Page.OPTIONS)


func open_save() -> void:
	_back = page
	_open(Page.SAVE)


## Fecha e devolve a velocidade anterior (a não ser que se troque de partida).
func close(restore_speed: bool = true) -> void:
	if page == Page.NONE:
		return
	page = Page.NONE
	visible = false
	title_changed.emit(false)
	if restore_speed:
		GameClock.set_speed(_speed_before)
	closed.emit()


func show_message(text: String) -> void:
	_message = text
	_rebuild()


func back() -> void:
	match page:
		Page.PAUSE:
			close()
		Page.LOAD, Page.SAVE, Page.OPTIONS:
			if _back == Page.NONE:
				close()
			else:
				_open(_back)
		Page.CONFIRM:
			_open(_back)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed(&"close_menu"):
		back()
	get_viewport().set_input_as_handled()


func _open(value: Page) -> void:
	var was_closed: bool = page == Page.NONE
	if was_closed:
		_speed_before = GameClock.speed_index
		GameClock.set_speed(0)
	page = value
	if value == Page.TITLE or value == Page.PAUSE:
		title_changed.emit(value == Page.TITLE)
	_message = ""
	visible = true
	_rebuild()
	if not Settings.reduce_motion():
		_root.modulate.a = 0.0
		_root.create_tween().tween_property(_root, "modulate:a", 1.0, 0.2)
	if was_closed:
		opened.emit()


func _rebuild() -> void:
	for child: Node in _center.get_children():
		_center.remove_child(child)
		child.queue_free()
	_shade.color = Color(UiTheme.COCOA, 0.55 if page != Page.TITLE else 0.35)
	match page:
		Page.TITLE:
			var box: VBoxContainer = _panel("Lar Doce Vida", 40)
			var saves: Array[Dictionary] = SaveManager.store.list()
			if not saves.is_empty():
				_button(box, "Continuar", func() -> void: load_requested.emit(str(saves[0]["slot"])))
			_button(box, "Novo jogo", func() -> void: new_game_requested.emit())
			_button(box, "Carregar", open_load)
			_button(box, "Fotos", func() -> void: gallery_requested.emit()).name = "gallery"
			_button(box, "Opções", open_options)
			if not DedicationScreen.read().is_empty():
				var again: Button = _button(box, "Ver dedicatória", func() -> void:
					close(false)
					dedication_requested.emit())
				again.name = "see_dedication"
			_button(box, "Sair", func() -> void: quit_requested.emit())
			_add_message(box)
		Page.PAUSE:
			var box: VBoxContainer = _panel("Menu", 30)
			_button(box, "Continuar", close)
			if not SaveManager.current_slot.is_empty():
				_button(box, "Salvar", func() -> void: save_requested.emit(SaveManager.current_slot))
			_button(box, "Salvar como…", open_save)
			if not SimWorld.sim.household_members().is_empty():
				var book: Button = _button(box, "Livro da família" if SimWorld.sim.legacy.active else "Começar um legado",
						func() -> void:
							close()
							legacy_requested.emit())
				book.name = "legacy"
			_button(box, "Carregar", open_load)
			_button(box, "Fotos", func() -> void: gallery_requested.emit()).name = "gallery"
			_button(box, "Opções", open_options)
			_button(box, "Ajuda", func() -> void:
				close()
				help_requested.emit())
			_button(box, "Menu inicial", _ask_title)
			_button(box, "Sair do jogo", func() -> void: quit_requested.emit())
			_add_message(box)
		Page.LOAD, Page.SAVE:
			_build_slots(page == Page.SAVE)
		Page.OPTIONS:
			var box: VBoxContainer = _panel("Opções", 28)
			box.add_child(OptionsPanel.new(_back == Page.PAUSE))
			_button(box, "Ver tutorial", func() -> void:
				var playing: bool = _back == Page.PAUSE
				if playing:
					close()
				tutorial_requested.emit())
			_button(box, "Voltar", back)


func _build_slots(saving: bool) -> void:
	var box: VBoxContainer = _panel("Salvar" if saving else "Carregar", 28)
	_add_message(box)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(880, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var found: Dictionary[String, Dictionary] = {}
	var order: Array[String] = []
	for entry: Dictionary in SaveManager.store.list():
		found[str(entry["slot"])] = entry
		order.append(str(entry["slot"]))
	if saving:
		order.assign(SaveStore.MANUAL_SLOTS)
	for slot: String in order:
		grid.add_child(_card(slot, found.get(slot, {}), saving))
	if order.is_empty():
		grid.add_child(UiTheme.label("Nenhum jogo salvo ainda.", 18))
	_button(box, "Voltar", back)


func _card(slot: String, entry: Dictionary, saving: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = slot
	card.custom_minimum_size = Vector2(425, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SAND, 12, 2, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var picture := TextureRect.new()
	picture.custom_minimum_size = THUMBNAIL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var file: String = SaveManager.store.thumbnail_path(slot)
	if not entry.is_empty() and FileAccess.file_exists(file):
		var image: Image = Image.load_from_file(file)
		if image != null:
			picture.texture = ImageTexture.create_from_image(image)
	row.add_child(picture)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)
	var title: String = SLOT_NAMES.get(slot, "Espaço " + slot.trim_prefix("slot_"))
	var meta: Dictionary = entry.get("meta", {})
	info.add_child(UiTheme.label(title, 17))
	if entry.is_empty():
		info.add_child(UiTheme.label("Vazio", 14))
	elif not str(entry["error"]).is_empty():
		info.add_child(UiTheme.label(str(entry["error"]), 13, UiTheme.WINE))
	else:
		var family := UiTheme.label(str(meta.get("family", "?")), 14)
		family.clip_text = true
		info.add_child(family)
		info.add_child(UiTheme.label(str(meta.get("game_time", "")), 14))
		info.add_child(UiTheme.label(str(meta.get("saved_at", "")), 12))
	var buttons := HBoxContainer.new()
	info.add_child(buttons)
	if saving:
		var save: Button = _button(buttons, "Salvar aqui", func() -> void:
			if entry.is_empty():
				save_requested.emit(slot)
			else:
				_confirm("Substituir o jogo salvo em %s?" % title, func() -> void: save_requested.emit(slot)))
		save.custom_minimum_size = Vector2.ZERO
	elif str(entry.get("error", "")).is_empty():
		var load_button: Button = _button(buttons, "Carregar", func() -> void: load_requested.emit(slot))
		load_button.custom_minimum_size = Vector2.ZERO
	if not entry.is_empty():
		var delete: Button = _button(buttons, "Excluir", func() -> void:
			_confirm("Excluir o jogo salvo em %s? Não dá para desfazer." % title, func() -> void:
				SaveManager.store.delete(slot)
				_open(page if page != Page.CONFIRM else _back)))
		delete.custom_minimum_size = Vector2.ZERO
	return card


func _ask_title() -> void:
	if SaveManager.has_unsaved_changes():
		_confirm("Há mudanças que não estão em nenhum espaço seu (só no salvamento automático). Ir ao menu inicial?",
				_leave)
	else:
		_leave()


func _leave() -> void:
	leaving_game.emit()
	open_title()


## Pergunta antes; "Sim" executa `action`, "Não" volta à tela atual.
func _confirm(question: String, action: Callable) -> void:
	var from: Page = page
	var previous: Page = _back
	page = Page.CONFIRM
	_back = from
	for child: Node in _center.get_children():
		_center.remove_child(child)
		child.queue_free()
	var box: VBoxContainer = _panel("Tem certeza?", 26)
	var label: Label = UiTheme.label(question, 17)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 420
	box.add_child(label)
	_button(box, "Sim", func() -> void:
		page = from
		_back = previous
		action.call())
	_button(box, "Não", func() -> void:
		_back = previous
		_open(from))


func _panel(title: String, size: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 18, 3, 22))
	_center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var label: Label = UiTheme.label(title, size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box


func _add_message(box: VBoxContainer) -> void:
	if not _message.is_empty():
		var label: Label = UiTheme.label(_message, 15)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 260
		box.add_child(label)


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button: Button = UiTheme.button(text)
	button.custom_minimum_size = Vector2(260, 40)
	button.pressed.connect(func() -> void: action.call_deferred())
	parent.add_child(button)
	return button
