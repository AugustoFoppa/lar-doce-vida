class_name TravelScreen
extends CanvasLayer
## Tela rápida entre um lugar e outro, com uma frase fofa.

const SECONDS := 1.4

var _root := Control.new()
var _label: Label
var _dots: Label
var _left: float = 0.0
var _done: Callable


func _init() -> void:
	layer = 12
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("#fff4e2")
	_root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	_root.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dots = UiTheme.label("", 40, UiTheme.TERRACOTTA)
	_label = UiTheme.label("", 26)
	for label: Label in [_dots, _label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)


## Cobre a tela por um instante; `done` roda quando ela sai.
func show_trip(phrase: String, done: Callable = Callable()) -> void:
	_label.text = phrase
	_left = SECONDS
	_done = done
	_root.modulate.a = 1.0
	visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	_dots.text = "♥ ".repeat(1 + int((SECONDS - _left) * 4.0) % 3).strip_edges()
	_root.modulate.a = clampf(_left * 4.0, 0.0, 1.0)
	if _left <= 0.0:
		visible = false
		if _done.is_valid():
			_done.call()
