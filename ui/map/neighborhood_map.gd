class_name NeighborhoodMap
extends CanvasLayer
## A Vila das Amoras em maquete: clique num lote para visitar ou se mudar.

signal closed()
signal travel_requested(uids: Array, slot: String)
signal move_requested(slot: String)

const KIND_NAMES: Dictionary[String, String] = {"house": "Casa", "empty": "Terreno vazio",
		"npc": "Casa de vizinhos", "community": "Lugar público"}

var selected_slot: String = ""
var card := VBoxContainer.new()

var _root := Control.new()
var _container := SubViewportContainer.new()
var _viewport := SubViewport.new()
var _camera := Camera3D.new()
var _labels := Control.new()
var _checks: Array[CheckBox] = []
var _built: bool = false


func _init() -> void:
	layer = 7
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_container)
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_container.add_child(_viewport)
	_viewport.add_child(_camera)
	_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_labels)
	_labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := PanelContainer.new()
	title.add_child(UiTheme.label("Vila das Amoras", 28))
	_root.add_child(title)
	title.position = Vector2(12, 10)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 320
	card.add_theme_constant_override("separation", 6)
	panel.add_child(card)
	_root.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -12
	panel.offset_left = -332
	panel.offset_top = 12


func open(town: Neighborhood) -> void:
	visible = true
	if not _built:
		_build_scenery(town)
		_built = true
	_build_lots(town)
	select(town.active_id)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"close_menu") or event.is_action_pressed(&"open_map"):
		close()
	get_viewport().set_input_as_handled()


func _build_scenery(town: Neighborhood) -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#bfe0f2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8dcef")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0
	_viewport.add_child(sun)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 110.0
	var center := Vector3(9, 0, 4)
	_camera.look_at_from_position(center + Vector3(0, 80, 62), center, Vector3.UP)
	_box(Vector3(300, 0.2, 230), Vector3(0, -0.4, 0), Color("#8db56f"))
	# Rua principal e travessas.
	_box(Vector3(190, 0.1, 5), Vector3(0, -0.24, 0), Color("#9a958c"))
	for x: float in [-17.0, 17.0]:
		_box(Vector3(4, 0.1, 76), Vector3(x, -0.23, 0), Color("#9a958c"))
	for x: int in range(-90, 91, 6):
		_box(Vector3(2.4, 0.02, 0.25), Vector3(x, -0.17, 0), Color("#f4f1ea"))
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var placed: int = 0
	while placed < 110:
		var at := Vector2(random.randf_range(-90, 92), random.randf_range(-62, 60))
		if absf(at.y) < 5.0 or absf(absf(at.x) - 17.0) < 3.5 or town.slot_ids().any(func(slot: String) -> bool:
				var offset: Vector2 = (at - town.map_position(slot)).abs()
				return offset.x < 17.0 and offset.y < 17.0):
			continue
		placed += 1
		var height: float = random.randf_range(1.6, 3.0)
		_viewport.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.25, 0.3, 1.4), Color("#8a5a3c"), Vector3(at.x, 0.4, at.y)))
		_viewport.add_child(ShapeFactory.instance(ShapeFactory.sphere(height * 0.55, height),
				[Color("#5aa469"), Color("#4f9d5d"), Color("#66b36b"), Color("#f2c14e")][random.randi_range(0, 3)],
				Vector3(at.x, 1.2 + height * 0.4, at.y)))


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_viewport.add_child(ShapeFactory.instance(box, color, at))


func _build_lots(town: Neighborhood) -> void:
	for child: Node in _viewport.get_children():
		if child is LotView:
			_viewport.remove_child(child)
			child.queue_free()
	for child: Node in _labels.get_children():
		_labels.remove_child(child)
		child.queue_free()
	for slot: String in town.slot_ids():
		var lot: LotState = town.lots[slot]
		var view := LotView.new()
		view.maquette = true
		_viewport.add_child(view)
		view.build(lot, ContentDB.library)
		view.show_walls({})
		var at: Vector2 = town.map_position(slot) - Vector2(lot.grid.size) * 0.5
		view.position = Vector3(at.x, 0, at.y)
		var text: String = lot.name
		if slot == town.home_id:
			text = "♥ " + text
		var button: Button = UiTheme.button(text)
		button.name = "lot_" + slot.replace(".", "_")
		button.add_theme_font_size_override("font_size", 15)
		if slot == town.active_id:
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 12, 3, 8))
		button.pressed.connect(select.bind(slot))
		_labels.add_child(button)


## Os nomes acompanham a maquete em qualquer tamanho de tela.
func _process(_delta: float) -> void:
	if not visible:
		return
	var town: Neighborhood = SimWorld.sim.town
	var scale: Vector2 = _container.size / Vector2(_viewport.size)
	var slots: Array[String] = town.slot_ids()
	for i: int in _labels.get_child_count():
		var button := _labels.get_child(i) as Button
		var at: Vector2 = town.map_position(slots[i])
		var front: float = town.lots[slots[i]].grid.size.y * 0.5
		var screen: Vector2 = _camera.unproject_position(Vector3(at.x, 0, at.y + front)) * scale
		button.position = screen - Vector2(button.size.x * 0.5, 4)


func select(slot: String) -> void:
	selected_slot = slot
	var town: Neighborhood = SimWorld.sim.town
	for child: Node in card.get_children():
		card.remove_child(child)
		child.queue_free()
	_checks.clear()
	var lot: LotState = town.lots[slot]
	var data: Dictionary = town.template(slot)
	card.add_child(UiTheme.label(lot.name, 22))
	card.add_child(UiTheme.label(KIND_NAMES.get(town.kind(slot), "") + ("  •  sua casa" if slot == town.home_id else ""), 14))
	var description: Label = UiTheme.label(str(data.get("description", "")), 14)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.x = 290
	card.add_child(description)
	if town.for_sale(slot):
		card.add_child(UiTheme.label("Preço: %s" % TopBar.money(town.price(slot)), 16))
	card.add_child(UiTheme.label(_who_lives(town, slot), 14))
	var around: Array[String] = []
	for npc: ResidentState in SimWorld.sim.away.values():
		if SimWorld.sim.village.place_of(npc, SimWorld.sim.hour()) == slot and town.is_known(npc):
			around.append(npc.name)
	if not around.is_empty():
		card.add_child(UiTheme.label("Costuma estar aqui agora: " + ", ".join(around), 14))
	if slot == town.active_id:
		card.add_child(UiTheme.label("Vocês estão aqui.", 15, UiTheme.WINE))
	else:
		_travel_controls(town, slot)
	if town.for_sale(slot):
		var reason: String = town.move_refusal(slot)
		var note: String = "Sua casa atual vale %s." % TopBar.money(town.sale_value())
		card.add_child(UiTheme.label(note, 13))
		var move: Button = UiTheme.button("Mudar-se" if reason.is_empty() else "Mudar-se (%s)" % reason.to_lower())
		move.name = "move"
		move.disabled = not reason.is_empty()
		move.pressed.connect(_confirm_move.bind(move, slot))
		card.add_child(move)
	var back: Button = UiTheme.button("Fechar (Esc)")
	back.name = "close"
	back.pressed.connect(close)
	card.add_child(back)


func _travel_controls(town: Neighborhood, slot: String) -> void:
	var going_home: bool = slot == town.home_id
	if not town.at_home():
		card.add_child(UiTheme.label("Vai todo mundo que está passeando.", 13))
	else:
		card.add_child(UiTheme.label("Quem vai?", 15))
		for who: ResidentState in town.travelers_available():
			var check := CheckBox.new()
			check.text = who.name
			check.button_pressed = true
			check.focus_mode = Control.FOCUS_NONE
			check.set_meta("uid", who.uid)
			for state: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
				check.add_theme_color_override(state, UiTheme.COCOA)
			card.add_child(check)
			_checks.append(check)
	var go: Button = UiTheme.button("Voltar para casa" if going_home else "Visitar")
	go.name = "visit"
	go.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.TERRACOTTA, 12, 2, 8))
	go.pressed.connect(func() -> void: travel_requested.emit(chosen_travelers(), slot))
	card.add_child(go)


func chosen_travelers() -> Array:
	var town: Neighborhood = SimWorld.sim.town
	if not town.at_home():
		return town.travelers_available().map(func(who: ResidentState) -> int: return who.uid)
	return _checks.filter(func(c: CheckBox) -> bool: return c.button_pressed).map(
			func(c: CheckBox) -> int: return int(c.get_meta("uid")))


## Segundo clique confirma a mudança.
func _confirm_move(button: Button, slot: String) -> void:
	if button.has_meta("sure"):
		move_requested.emit(slot)
		return
	button.set_meta("sure", true)
	button.text = "Vender a casa e mudar? Clique de novo"


func _who_lives(town: Neighborhood, slot: String) -> String:
	var names: Array[String] = []
	if slot == town.home_id:
		for who: ResidentState in SimWorld.sim.household_members():
			names.append(who.name)
	else:
		var ids: Array = (town.template(slot).get("neighborhood", {}) as Dictionary).get("residents", [])
		for who: ResidentState in town.npcs():
			if who.neighbor_id in ids:
				names.append(who.name)
	if names.is_empty():
		return "Ninguém mora aqui." if town.kind(slot) != "community" else "Sempre tem alguém passeando."
	var label: String = "Moradores: " + ", ".join(names)
	return label if label.length() < 46 else label.left(44) + "…"
