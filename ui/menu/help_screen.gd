class_name HelpScreen
extends CanvasLayer
## Tela de ajuda (F12 ou "?"): controles, necessidades, carreiras, receitas e
## construção. Os textos vêm de data/config/help.json e do próprio conteúdo.

var _root := Control.new()
var _tabs := TabContainer.new()
var _speed_before: int = 1


func _init() -> void:
	layer = 12
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(UiTheme.COCOA, 0.45)
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 18, 3, 18))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title: Label = UiTheme.label("Ajuda", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_button: Button = UiTheme.button("Fechar (Esc)")
	close_button.name = "help_close"
	close_button.pressed.connect(close)
	header.add_child(close_button)
	_tabs.custom_minimum_size = Vector2(760, 440)
	_tabs.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SAND, 12, 2, 14))
	_tabs.add_theme_stylebox_override("tab_selected", UiTheme.box(UiTheme.SAND, 8, 2, 8))
	_tabs.add_theme_stylebox_override("tab_unselected", UiTheme.box(UiTheme.CREAM, 8, 1, 8))
	_tabs.add_theme_stylebox_override("tab_hovered", UiTheme.box(Color("#f2cc8f"), 8, 1, 8))
	_tabs.add_theme_stylebox_override("tab_focus", StyleBoxEmpty.new())
	for color: String in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		_tabs.add_theme_color_override(color, UiTheme.COCOA)
	box.add_child(_tabs)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if _tabs.get_child_count() == 0:
		_build()
	_speed_before = GameClock.speed_index
	GameClock.set_speed(0)
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	GameClock.set_speed(_speed_before)


## Títulos das abas, na ordem.
static func tabs() -> Array[String]:
	var result: Array[String] = []
	for tab: Dictionary in ContentDB.config("config.help").get("tabs", []):
		result.append(str(tab["title"]))
	return result


## Linhas de uma aba: os textos fixos e o que sai do conteúdo do jogo.
static func lines(tab: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for line: Variant in tab.get("lines", []):
		result.append(str(line))
	match str(tab.get("source", "")):
		"careers":
			for career: CareerDef in ContentDB.library.careers.values():
				result.append("%s: de %s a %s. Ajuda ter %s." % [career.display_name, career.titles.front(),
						career.titles.back(), ContentDB.library.skills[career.skill].display_name.to_lower()])
		"recipes":
			var recipes: Array = ContentDB.library.recipes.values()
			recipes.sort_custom(func(a: RecipeDef, b: RecipeDef) -> bool:
				return a.level < b.level if a.level != b.level else a.display_name < b.display_name)
			for recipe: RecipeDef in recipes:
				result.append("Nível %d: %s" % [recipe.level, recipe.display_name])
	return result


func _build() -> void:
	for tab: Dictionary in ContentDB.config("config.help").get("tabs", []):
		var scroll := ScrollContainer.new()
		scroll.name = str(tab["title"])
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		scroll.add_child(column)
		for line: String in lines(tab):
			var label: Label = UiTheme.label(line, 16)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size.x = 730
			column.add_child(label)
		_tabs.add_child(scroll)


func _unhandled_input(event: InputEvent) -> void:
	if visible:
		if event.is_action_pressed(&"close_menu") or event.is_action_pressed(&"help"):
			close()
		get_viewport().set_input_as_handled()
