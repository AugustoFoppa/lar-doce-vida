class_name CardPanel
extends PanelContainer
## Cartão flutuante no meio da tela (desafio, mural, diário...): título,
## "Fechar" e um corpo com rolagem. Quem herda preenche `_fill(body)` e diz em
## `_key()` quando o conteúdo mudou.

var width: float = 520.0
var height: float = 440.0
var title: String = ""

var body := VBoxContainer.new()
var _title_label: Label
var _last_key: String = "?"


func _ready() -> void:
	visible = false
	add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.CREAM, 0.96), 14, 2, 14))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var header := HBoxContainer.new()
	_title_label = UiTheme.label(title, 21)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)
	var close: Button = UiTheme.button("Fechar")
	close.name = "close"
	close.pressed.connect(func() -> void: visible = false)
	header.add_child(close)
	column.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(width, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH


func toggle() -> void:
	visible = not visible
	if visible:
		open()


func open() -> void:
	visible = true
	_last_key = "?"
	refresh()


func set_title(text: String) -> void:
	title = text
	if _title_label != null:
		_title_label.text = text


func refresh() -> void:
	if not visible:
		return
	var key: String = _key()
	if key == _last_key:
		return
	_last_key = key
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	_fill()


func _process(_delta: float) -> void:
	refresh()


func _key() -> String:
	return ""


func _fill() -> void:
	pass


## Texto com quebra de linha, na largura do cartão.
func text(value: String, size: int = 13, color: Color = UiTheme.COCOA, parent: Control = null) -> Label:
	var label: Label = UiTheme.label(value, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 120
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(body if parent == null else parent).add_child(label)
	return label


func button(value: String, id: String, action: Callable, parent: Control = null) -> Button:
	var result: Button = UiTheme.button(value)
	result.name = id
	result.pressed.connect(func() -> void: action.call_deferred())
	(body if parent == null else parent).add_child(result)
	return result


func row(parent: Control = null) -> HBoxContainer:
	var result := HBoxContainer.new()
	result.add_theme_constant_override("separation", 8)
	(body if parent == null else parent).add_child(result)
	return result


## Caixinha de destaque dentro do cartão.
func box(color: Color = UiTheme.SAND) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(color, 10, 1, 8))
	body.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	panel.add_child(column)
	return column
