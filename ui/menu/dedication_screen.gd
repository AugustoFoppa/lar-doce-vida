class_name DedicationScreen
extends CanvasLayer
## A dedicatória, antes do menu. No jogo exportado, um "dedicatoria.txt" ao lado
## do executável vence o texto embutido: dá para editar sem gerar o jogo de novo.

signal finished()

const EMBEDDED := "res://data/dedicatoria.txt"
const FILE := "dedicatoria.txt"
const LIMIT := 600

var _root := Control.new()
var _label: Label
var _button: Button
var _heart := Control.new()
var _age: float = 0.0


func _init() -> void:
	layer = 20
	visible = false


## Pasta do executável (só no jogo exportado).
static func side_folder() -> String:
	return OS.get_executable_path().get_base_dir() if OS.has_feature("template") else ""


## Texto a mostrar: o arquivo ao lado, se existir; senão o embutido. Vazio = nada.
static func read(folder: String = side_folder(), embedded: String = EMBEDDED) -> String:
	var path: String = embedded
	if not folder.is_empty() and FileAccess.file_exists(folder.path_join(FILE)):
		path = folder.path_join(FILE)
	if not FileAccess.file_exists(path):
		return ""
	var text: String = decode(FileAccess.get_file_as_bytes(path)).replace("\r", "").strip_edges()
	return text if text.length() <= LIMIT else text.left(LIMIT - 1).strip_edges() + "…"


## Aceita o que o Bloco de Notas costuma gravar: UTF-8 (com ou sem BOM), UTF-16
## e o antigo "ANSI".
static func decode(bytes: PackedByteArray) -> String:
	if bytes.size() >= 2 and bytes[0] == 0xFF and bytes[1] == 0xFE:
		return bytes.slice(2).get_string_from_utf16()
	if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
		bytes = bytes.slice(3)
	if _is_utf8(bytes):
		return bytes.get_string_from_utf8()
	var out: String = ""
	for byte: int in bytes:
		out += String.chr(byte)
	return out


static func _is_utf8(bytes: PackedByteArray) -> bool:
	var pending: int = 0
	for byte: int in bytes:
		if pending > 0:
			if byte & 0xC0 != 0x80:
				return false
			pending -= 1
		elif byte >= 0x80:
			if byte & 0xE0 == 0xC0:
				pending = 1
			elif byte & 0xF0 == 0xE0:
				pending = 2
			elif byte & 0xF8 == 0xF0:
				pending = 3
			else:
				return false
	return pending == 0


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var paper := ColorRect.new()
	paper.color = UiTheme.CREAM
	_root.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.SAND, 0.45), 28, 4, 0))
	_root.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 34)
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	center.add_child(box)
	_heart.custom_minimum_size = Vector2(120, 96)
	_heart.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_heart.draw.connect(_draw_heart)
	box.add_child(_heart)
	_label = UiTheme.label("", 26)
	_label.name = "dedication_text"
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size.x = 720
	box.add_child(_label)
	_button = UiTheme.button("Continuar")
	_button.name = "dedication_continue"
	_button.custom_minimum_size = Vector2(220, 44)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.pressed.connect(close)
	box.add_child(_button)


## Mostra o texto; sem texto, segue direto.
func open(text: String = "") -> void:
	var words: String = read() if text.is_empty() else text
	if words.is_empty():
		finished.emit()
		return
	_label.text = words
	_label.add_theme_font_size_override("font_size", 26 if words.length() < 260 else 20)
	visible = true
	_age = 0.0
	_root.modulate.a = 1.0
	_label.modulate.a = 1.0
	if not Settings.reduce_motion():
		_label.modulate.a = 0.0
		_label.create_tween().tween_property(_label, "modulate:a", 1.0, 1.5)


func close() -> void:
	if not visible:
		return
	visible = false
	finished.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if not Settings.reduce_motion():
		_heart.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed()
	# Meio segundo de folga para um clique sem querer não pular o presente.
	if pressed and _age > 0.5:
		get_viewport().set_input_as_handled()
		close()


func _draw_heart() -> void:
	var beat: float = 1.0 if Settings.reduce_motion() else 1.0 + 0.04 * sin(_age * 3.0)
	var points := PackedVector2Array()
	for i: int in 64:
		var t: float = TAU * i / 64.0
		var x: float = 16.0 * pow(sin(t), 3.0)
		var y: float = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		points.append(_heart.size * 0.5 + Vector2(x, y) * 2.8 * beat)
	_heart.draw_colored_polygon(points, UiTheme.WINE)
	points.append(points[0])
	_heart.draw_polyline(points, UiTheme.COCOA, 4.0, true)
