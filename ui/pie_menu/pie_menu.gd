class_name PieMenu
extends Control
## Menu radial. open() com até 8 opções por vez (o resto fica em "Mais…").

signal chosen(id: String)

const MAX_SLICES := 8
const RADIUS := Vector2(150, 92)
const BUTTON_SIZE := Vector2(164, 48)

var _options: Array[Dictionary] = []
var _title: String = ""
var _center := Vector2.ZERO
var _page: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## options: {"id", "label", "enabled", "reason"}
func open(screen_position: Vector2, title: String, options: Array[Dictionary]) -> void:
	_title = title
	_options = options
	_center = screen_position
	_page = 0
	visible = true
	_rebuild()


func close() -> void:
	visible = false


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		close()
		accept_event()


func _rebuild() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var shown: Array[Dictionary] = _options
	if _options.size() > MAX_SLICES:
		var per_page: int = MAX_SLICES - 1
		shown = _options.slice(_page * per_page, (_page + 1) * per_page)
		shown.append({"id": "", "label": "Mais…", "enabled": true, "reason": ""})
	# Poucas opções ficam perto do centro; muitas abrem a roda.
	var radius: Vector2 = RADIUS if shown.size() > 4 else Vector2(110, 80)
	var margin: Vector2 = radius + BUTTON_SIZE * 0.5 + Vector2(8, 8)
	var center: Vector2 = _center.clamp(margin, (size - margin).max(margin))
	# O nome é só um rótulo no meio: sem cara de botão.
	var title := PanelContainer.new()
	var chip: StyleBoxFlat = UiTheme.box(Color(UiTheme.COCOA, 0.88), 14, 0, 12)
	chip.shadow_size = 0
	title.add_theme_stylebox_override("panel", chip)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(UiTheme.label(_title, 15, UiTheme.CREAM))
	add_child(title)
	title.reset_size()
	title.position = center - title.get_combined_minimum_size() * 0.5
	for i: int in shown.size():
		var option: Dictionary = shown[i]
		var text: String = str(option["label"])
		if not bool(option["enabled"]):
			text += "\n" + str(option["reason"])
		var button: Button = UiTheme.button(text)
		button.disabled = not bool(option["enabled"])
		button.custom_minimum_size = BUTTON_SIZE
		button.icon = IconFactory.icon(option_icon(str(option["id"])), 24)
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		if bool(option["enabled"]):
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.CREAM, 22, 2, 8))
		var id: String = str(option["id"])
		button.pressed.connect(_pick.bind(id))
		add_child(button)
		var angle: float = -PI * 0.5 + TAU * i / maxi(shown.size(), 1)
		button.position = center + Vector2(cos(angle), sin(angle)) * radius - BUTTON_SIZE * 0.5
		button.pivot_offset = BUTTON_SIZE * 0.5
		if not Settings.reduce_motion():
			button.scale = Vector2.ONE * 0.92
			button.modulate.a = 0.0
			var tween: Tween = button.create_tween().set_parallel()
			tween.tween_property(button, "scale", Vector2.ONE, 0.15)
			tween.tween_property(button, "modulate:a", 1.0, 0.12)


## Ícone pelo que a opção faz: a necessidade que mais recupera, ou o tipo.
static func option_icon(id: String) -> String:
	if id.begins_with("job:") or id == "quit_job":
		return "bag"
	if id.begins_with("invite:") or id in ["control", "open_map", "dismiss"]:
		return "talk" if id != "open_map" else "house"
	if id == "cancel_all":
		return "cross"
	var def: InteractionDef = ContentDB.library.interactions.get(id)
	if def == null:
		return "star"
	if def.target == "resident":
		return ContentDB.library.socials[id].icon if ContentDB.library.socials.has(id) else "talk"
	if def.skill == "skill.logic":
		return "book"
	if def.anim == &"dance":
		return "note"
	var best: String = ""
	var amount: float = 0.0
	for gains: Dictionary in [def.per_minute, def.advertisements]:
		for need_id: String in gains:
			var value: float = gains[need_id]
			if value > amount:
				amount = value
				best = need_id
		if not best.is_empty():
			return best
	return "star"


func _pick(id: String) -> void:
	if id.is_empty():
		_page = (_page + 1) % ceili(float(_options.size()) / (MAX_SLICES - 1))
		_rebuild.call_deferred()
		return
	close()
	chosen.emit(id)
