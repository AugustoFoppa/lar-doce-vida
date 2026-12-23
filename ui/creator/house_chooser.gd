class_name HouseChooser
extends CanvasLayer
## Onde a família vai morar: cartões com a casa vista de cima e o preço.

signal cancelled()
signal chosen(lot_id: String)

var _root := Control.new()
var _cards := GridContainer.new()
var _title: Label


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
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	_root.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = UiTheme.label("", 28)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_cards.columns = 4
	_cards.add_theme_constant_override("h_separation", 12)
	_cards.add_theme_constant_override("v_separation", 12)
	_cards.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var scroll := ScrollContainer.new()
	scroll.name = "scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var holder := CenterContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(_cards)
	scroll.add_child(holder)
	column.add_child(scroll)
	var back: Button = UiTheme.button("← Voltar para a família")
	back.name = "back"
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void:
			visible = false
			cancelled.emit())
	column.add_child(back)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		if event.is_action_pressed(&"close_menu"):
			visible = false
			cancelled.emit()
		get_viewport().set_input_as_handled()


## Casas à escolha, na ordem do campo "choice" dos lotes.
static func houses(library: ContentLibrary) -> Array[String]:
	var ids: Array[String] = []
	for id: String in library.lots:
		if library.lots[id].has("choice"):
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
			return int(library.lots[a]["choice"]) < int(library.lots[b]["choice"]))
	return ids


func open(library: ContentLibrary, spec: Dictionary) -> void:
	visible = true
	var funds: int = int(library.configs["config.new_game"].get("funds", 0))
	var people: int = (spec.get("members", []) as Array).size()
	_title.text = "Onde a família %s vai morar?  (você tem %s)" % [spec.get("family_name", ""), TopBar.money(funds)]
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for id: String in houses(library):
		_cards.add_child(_card(library, id, funds, people))


func _card(library: ContentLibrary, id: String, funds: int, people: int) -> PanelContainer:
	var data: Dictionary = library.lots[id]
	var errors: Array[String] = []
	var counter: Array[int] = [1]
	var lot: LotState = LotState.from_dict(data, library, func() -> int:
			counter[0] += 1
			return counter[0], errors)
	var beds: int = 0
	for state: ObjectState in lot.objects.values():
		var def: ObjectDef = library.objects[state.def_id]
		if "bed" in def.tags:
			beds += def.slots.size()
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 300
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 18, 3, 14))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	box.add_child(preview(library, lot))
	box.add_child(UiTheme.label(str(data.get("name", id)), 21))
	var description: Label = UiTheme.label(str(data.get("description", "")), 12)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(280, 40)
	box.add_child(description)
	var price: int = int(data.get("price", 0))
	box.add_child(UiTheme.label("Preço: %s   •   Sobra: %s" % [TopBar.money(price), TopBar.money(maxi(funds - price, 0))], 14))
	var note: String = "Camas para %d" % beds
	if beds < people:
		note = "Só %d cama(s) para %d pessoas" % [beds, people] if beds > 0 else "Sem móveis: compre tudo (F2)"
	box.add_child(UiTheme.label(note, 14, UiTheme.WINE if beds < people else UiTheme.COCOA))
	var button: Button = UiTheme.button("Morar aqui")
	button.name = id.replace(".", "_")
	button.custom_minimum_size.y = 36
	if price > funds:
		button.text = "Junte mais %s" % TopBar.money(price - funds)
	button.disabled = price > funds
	button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.TERRACOTTA, 12, 2, 10))
	button.pressed.connect(func() -> void:
			visible = false
			chosen.emit(id))
	box.add_child(button)
	return panel


static func area_top(lot: LotState) -> int:
	var top: int = lot.grid.size.y
	for edge: Vector3i in lot.walls:
		top = mini(top, edge.y)
	return top


## A casa desenhada num mundo à parte, vista de cima e de frente.
static func preview(library: ContentLibrary, lot: LotState) -> SubViewportContainer:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(285, 140)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	container.add_child(viewport)
	var view := LotView.new()
	viewport.add_child(view)
	view.build(lot, library)
	var lowered: Dictionary[Vector3i, bool] = {}
	for edge: Vector3i in lot.walls:
		# As paredes de frente ficam baixas para mostrar o interior.
		if edge.z == LotEdges.HORIZONTAL:
			lowered[edge] = edge.y > area_top(lot) + 1
		if not lowered.get(edge, false):
			lowered.erase(edge)
	view.show_walls(lowered)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#bfe0f2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8dcef")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	# Enquadra as paredes do térreo (ou o meio do terreno vazio).
	var area := Rect2(Vector2(lot.grid.size) * 0.5, Vector2.ZERO)
	var first: bool = true
	for edge: Vector3i in lot.walls:
		if edge.y > lot.grid.size.y:
			continue
		var at: Vector2 = LotEdges.center(edge)
		area = Rect2(at, Vector2.ZERO) if first else area.expand(at)
		first = false
	camera.size = maxf(maxf(area.size.x * 0.82, area.size.y * 1.15), 10.0)
	var center := Vector3(area.get_center().x, 0.5, area.get_center().y)
	camera.look_at_from_position(center + Vector3(0, 14, 10), center, Vector3.UP)
	return container
