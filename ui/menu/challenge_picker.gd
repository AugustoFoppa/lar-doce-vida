class_name ChallengePicker
extends CanvasLayer
## "Novo jogo": jogo livre ou um desafio, em cartões.

signal chosen(challenge_id: String)
signal cancelled()

var _root := Control.new()
var _cards := GridContainer.new()
var _library: ContentLibrary


func _init() -> void:
	layer = 8
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("#cfe8d8")
	_root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_root.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_top = 16
	column.offset_bottom = -16
	var title: Label = UiTheme.label("Como vocês querem jogar?", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.name = "scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var holder := CenterContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(_cards)
	scroll.add_child(holder)
	column.add_child(scroll)
	_cards.columns = 4
	_cards.add_theme_constant_override("h_separation", 10)
	_cards.add_theme_constant_override("v_separation", 10)
	var back: Button = UiTheme.button("← Voltar ao menu")
	back.name = "back"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_cancel)
	column.add_child(back)


func _cancel() -> void:
	visible = false
	cancelled.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		if event.is_action_pressed(&"close_menu"):
			_cancel()
		get_viewport().set_input_as_handled()


static func ordered(library: ContentLibrary) -> Array[String]:
	var ids: Array[String] = []
	ids.assign(library.challenges.keys())
	ids.sort_custom(func(a: String, b: String) -> bool:
			return int(library.challenges[a].get("order", 99)) < int(library.challenges[b].get("order", 99)))
	return ids


func open(library: ContentLibrary) -> void:
	_library = library
	visible = true
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_cards.add_child(_card("", {"name": "Jogo livre", "description": "Sem metas e sem regras: criem a família, escolham a casa e vivam.",
			"rules_text": ["Do jeito de vocês"]}))
	for id: String in ordered(library):
		_cards.add_child(_card(id, library.challenges[id]))


func _card(id: String, data: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(296, 0)
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 16, 2, 12))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	box.add_child(UiTheme.label(str(data["name"]), 20))
	var difficulty: int = int(data.get("difficulty", 0))
	if difficulty > 0:
		box.add_child(UiTheme.label("Dificuldade " + "♥".repeat(difficulty) + "♡".repeat(3 - difficulty), 13, UiTheme.WINE))
	_wrapped(box, str(data.get("description", "")), 13, 56)
	for line: Variant in data.get("rules_text", []) as Array:
		_wrapped(box, "• " + str(line), 12, 0)
	if data.has("reward_text"):
		_wrapped(box, "Prêmio: " + str(data["reward_text"]), 12, 0)
	var best: int = MedalStore.best(id) if not id.is_empty() else 0
	if best > 0:
		box.add_child(UiTheme.label("Melhor: %s" % ("★".repeat(best) if str(data.get("kind", "")) == "build"
				else "medalha de " + ChallengeService.MEDALS[mini(best, 3)]), 13, UiTheme.WINE))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var button: Button = UiTheme.button("Jogar")
	button.name = "play_" + (id.get_slice(".", 1) if not id.is_empty() else "free")
	button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.TERRACOTTA, 12, 2, 8))
	button.pressed.connect(func() -> void:
		visible = false
		chosen.emit(id))
	box.add_child(button)
	return panel


func _wrapped(parent: Control, value: String, size: int, min_height: int) -> void:
	var label: Label = UiTheme.label(value, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(270, min_height)
	parent.add_child(label)
