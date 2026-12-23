class_name Tutorial
extends CanvasLayer
## Cartões curtos de boas-vindas (data/config/tutorial.json). Cada um passa
## sozinho quando a pessoa faz o que ele pede; dá para avançar ou pular.

var index: int = 0
## Ligados pela cena principal para perceber a câmera e a lista de receitas.
var camera: DollhouseCamera
var hud: LiveHud

var _cards: Array = []
var _title: Label
var _text: Label
var _next: Button
var _view := Vector4.ZERO
var _moved: Array[bool] = [false, false, false]
var _objects: int = 0


func _init() -> void:
	layer = 9
	visible = false


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.theme = UiTheme.create()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_right", 12)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "tutorial_card"
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 16, 3, 14))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_title = UiTheme.label("", 20)
	box.add_child(_title)
	_text = UiTheme.label("", 15)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(330, 0)
	box.add_child(_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var skip: Button = UiTheme.button("Pular tutorial")
	skip.name = "tutorial_skip"
	skip.pressed.connect(finish)
	row.add_child(skip)
	_next = UiTheme.button("Próximo")
	_next.name = "tutorial_next"
	_next.pressed.connect(advance)
	row.add_child(_next)
	EventBus.clock_speed_changed.connect(func(speed: int) -> void:
		if speed > 0:
			did("speed"))
	EventBus.game_saved.connect(func(slot: String) -> void:
		if slot != SaveStore.AUTO_SLOT:
			did("save"))


func start() -> void:
	_cards = ContentDB.config("config.tutorial").get("cards", [])
	index = 0
	visible = not _cards.is_empty()
	_show()


## O que o cartão atual espera que a pessoa faça ("" = só ler).
func step() -> String:
	return str((_cards[index] as Dictionary).get("do", "")) if visible else ""


func did(action: String) -> void:
	if visible and step() == action:
		AudioManager.play("notify")
		advance()


func advance() -> void:
	index += 1
	if index >= _cards.size():
		finish()
	else:
		_show()


func finish() -> void:
	visible = false
	Settings.option("game", "tutorial_done", true)


func _show() -> void:
	if not visible:
		return
	var card: Dictionary = _cards[index]
	_title.text = "%s  (%d/%d)" % [card["title"], index + 1, _cards.size()]
	_text.text = str(card["text"])
	_next.text = "Concluir" if index == _cards.size() - 1 else "Próximo"
	_moved = [false, false, false]
	_view = _camera_state()
	_objects = SimWorld.active_lot.objects.size() if SimWorld.active_lot != null else 0


func _camera_state() -> Vector4:
	if camera == null:
		return Vector4.ZERO
	return Vector4(camera.target.x, camera.target.z, camera.yaw_degrees, camera.distance)


func _process(_delta: float) -> void:
	if not visible:
		return
	match step():
		"camera":
			if camera == null:
				return
			var now: Vector4 = _camera_state()
			_moved[0] = _moved[0] or Vector2(now.x - _view.x, now.y - _view.y).length() > 0.5
			_moved[1] = _moved[1] or absf(now.z - _view.z) > 10.0
			_moved[2] = _moved[2] or absf(now.w - _view.w) > 1.0
			if _moved[0] and _moved[1] and _moved[2]:
				did("camera")
		"buy":
			if GameState.mode == GameState.Mode.BUY and SimWorld.active_lot.objects.size() > _objects:
				did("buy")
		"cook":
			if hud != null and hud.recipe_popup.visible:
				did("cook")
