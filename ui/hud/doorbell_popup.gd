class_name DoorbellPopup
extends PanelContainer
## "Fulano está na porta": convidar para entrar ou ignorar.

var _text: Label
var _face := MoodFace.new(56.0)


func _init() -> void:
	name = "doorbell"
	visible = false
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 18, 3, 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	row.add_child(_face)
	_text = UiTheme.label("", 18)
	row.add_child(_text)
	var accept: Button = UiTheme.button("Convidar")
	accept.pressed.connect(func() -> void: SimWorld.sim.visitors.answer(true))
	row.add_child(accept)
	var ignore: Button = UiTheme.button("Ignorar")
	ignore.pressed.connect(func() -> void: SimWorld.sim.visitors.answer(false))
	row.add_child(ignore)


func _ready() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = 0.0
	offset_right = 0.0
	offset_top = 100.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH


func refresh() -> void:
	var guest: ResidentState = SimWorld.sim.visitors.waiting()
	visible = guest != null and GameState.mode == GameState.Mode.LIVE
	if guest == null:
		return
	_text.text = "Ding-dong! %s está na porta." % guest.name
	_face.refresh(guest.appearance, "good", UiTheme.SAND)
