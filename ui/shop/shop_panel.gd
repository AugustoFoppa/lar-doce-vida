class_name ShopPanel
extends PanelContainer
## Catálogo do modo compra: abas por categoria (config.shop) e um cartão por objeto.

signal chosen(def_id: String)
signal rotate_requested()
signal sell_requested()
signal undo_requested()
signal redo_requested()
signal color_chosen(index: int)
signal eyedropper_requested()

const CARD_SIZE := Vector2(128, 124)

var _tabs := HFlowContainer.new()
var _cards := HBoxContainer.new()
var _status: Label
var _sell: Button
var _undo: Button
var _redo: Button
var _tab: int = 0
var _selected: String = ""
var _search := LineEdit.new()
var _colors := HBoxContainer.new()
var _colors_key: String = ""


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	# Abas numa linha e ferramentas em outra: juntas não cabem em 1280 de largura.
	box.add_child(_tabs)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	_search.name = "shop_search"
	_search.placeholder_text = "Buscar no catálogo..."
	_search.custom_minimum_size = Vector2(220, 0)
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: show_tab(_tab))
	head.add_child(_search)
	_status = UiTheme.label("", 15)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.clip_text = true
	head.add_child(_status)
	_add_tool(head, "Girar (.)", rotate_requested)
	_sell = _add_tool(head, "Vender (Del)", sell_requested)
	_undo = _add_tool(head, "Desfazer", undo_requested)
	_redo = _add_tool(head, "Refazer", redo_requested)
	_add_tool(head, "Conta-gotas (I)", eyedropper_requested).name = "eyedropper_button"
	_colors.add_theme_constant_override("separation", 6)
	_colors.custom_minimum_size.y = 24
	box.add_child(_colors)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = CARD_SIZE.y + 14
	box.add_child(scroll)
	scroll.add_child(_cards)
	var tabs: Array = _tab_data()
	for i: int in tabs.size():
		var button: Button = UiTheme.button(str((tabs[i] as Dictionary)["name"]))
		button.add_theme_font_size_override("font_size", 12)
		button.toggle_mode = true
		button.pressed.connect(show_tab.bind(i))
		_tabs.add_child(button)
	show_tab(0)


func show_tab(index: int) -> void:
	_tab = index
	for i: int in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).set_pressed_no_signal(i == index)
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var list: Array[ObjectDef] = items(index) if _search.text.strip_edges().is_empty() else search(_search.text)
	for def: ObjectDef in list:
		var text: String = "%s\n%s" % [def.display_name, TopBar.money(def.price)]
		var button: Button = UiTheme.button(text)
		button.icon = CatalogStudio.thumbnail(self, def, 0)
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.name = def.id.replace(".", "_")
		button.custom_minimum_size = CARD_SIZE
		button.add_theme_font_size_override("font_size", 12)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.toggle_mode = true
		button.button_pressed = def.id == _selected
		button.tooltip_text = describe(def)
		button.pressed.connect(func() -> void: chosen.emit(def.id))
		_cards.add_child(button)


## Procura pelo nome (e pelo que o objeto faz) em todas as abas, sem ligar para acentos.
func search(text: String) -> Array[ObjectDef]:
	var wanted: String = plain(text.strip_edges())
	var result: Array[ObjectDef] = []
	for i: int in _tab_data().size():
		for def: ObjectDef in items(i):
			if plain(def.display_name + " " + describe(def)).contains(wanted):
				result.append(def)
	return result


static func plain(text: String) -> String:
	var result: String = text.to_lower()
	for pair: Array in [["á", "a"], ["à", "a"], ["â", "a"], ["ã", "a"], ["é", "e"], ["ê", "e"], ["í", "i"],
			["ó", "o"], ["ô", "o"], ["õ", "o"], ["ú", "u"], ["ç", "c"]]:
		result = result.replace(str(pair[0]), str(pair[1]))
	return result


## Bolinhas de cor do objeto na mão (mesmo preço).
func show_colors(def: ObjectDef, selected: int) -> void:
	var key: String = "" if def == null else "%s:%d" % [def.id, selected]
	if key == _colors_key:
		return
	_colors_key = key
	for child: Node in _colors.get_children():
		_colors.remove_child(child)
		child.queue_free()
	if def == null or "stairs" in def.tags:
		return
	_colors.add_child(UiTheme.label("Cor:", 15))
	var choices: Array = [ObjectView.main_color(def)]
	for entry: Variant in ObjectView.variants(def):
		choices.append(Color(str(entry)))
	for i: int in choices.size():
		var button := Button.new()
		button.name = "color_%d" % i
		button.custom_minimum_size = Vector2(28, 22)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, UiTheme.box(choices[i] as Color, 8, 4 if i == selected else 2, 2))
		button.pressed.connect(func() -> void: color_chosen.emit(i))
		_colors.add_child(button)


## Abre a aba onde o objeto está.
func show_tab_of(def: ObjectDef) -> void:
	var tabs: Array = _tab_data()
	for i: int in tabs.size():
		if def.category in (tabs[i] as Dictionary)["categories"]:
			show_tab(i)


func items(index: int) -> Array[ObjectDef]:
	var categories: Array = (_tab_data()[index] as Dictionary)["categories"]
	var result: Array[ObjectDef] = []
	for def: ObjectDef in ContentDB.library.objects.values():
		if def.category in categories and (def.unlock.is_empty() or SimWorld.sim.unlocked(def.unlock)):
			result.append(def)
	result.sort_custom(func(a: ObjectDef, b: ObjectDef) -> bool:
		return a.price < b.price if a.price != b.price else a.id < b.id)
	return result


## O que o objeto faz, em uma ou duas linhas.
static func describe(def: ObjectDef) -> String:
	var parts: Array[String] = []
	for id: String in def.interactions:
		parts.append(ContentDB.library.interactions[id].display_name)
	var text: String = ", ".join(parts)
	var extras: Array[String] = []
	if def.quality > 1.0:
		extras.append("rende +%d%%" % roundi((def.quality - 1.0) * 100.0))
	if def.ambience > 0:
		extras.append("enfeite +%d" % def.ambience)
	if not extras.is_empty():
		text += ("\n" if not text.is_empty() else "") + " • ".join(extras)
	return text


func refresh(selected: String, status: String, can_sell: bool) -> void:
	_status.text = status
	_sell.disabled = not can_sell
	_undo.disabled = not SimWorld.sim.editor.can_undo()
	_redo.disabled = not SimWorld.sim.editor.can_redo()
	if selected != _selected:
		_selected = selected
		for child: Node in _cards.get_children():
			(child as Button).set_pressed_no_signal(child.name == selected.replace(".", "_"))


func _tab_data() -> Array:
	return ContentDB.config("config.shop").get("tabs", [])


func _add_tool(parent: Control, text: String, event: Signal) -> Button:
	var button: Button = UiTheme.button(text)
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(func() -> void: event.emit())
	parent.add_child(button)
	return button
