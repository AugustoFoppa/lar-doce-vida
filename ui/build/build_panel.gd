class_name BuildPanel
extends PanelContainer
## Ferramentas do modo obra e as opções de cada uma (pisos, pinturas, portas...).

signal tool_chosen(tool: StringName)
signal option_chosen(id: String)
signal undo_requested()
signal redo_requested()
signal eyedropper_requested()

const TOOLS: Array[Array] = [
	[&"wall", "Parede"], [&"room", "Cômodo"], [&"erase", "Marreta"], [&"door", "Porta"],
	[&"window", "Janela"], [&"floor", "Piso"], [&"paint", "Pintura"], [&"fence", "Cerca"],
	[&"gate", "Portão"], [&"roof", "Telhado"], [&"prefab", "Cômodo pronto"],
]
const FENCE_NAMES: Dictionary[String, String] = {
	"fence": "Madeira branca", "fence_rustic": "Rústica", "fence_iron": "Ferro", "hedge": "Cerca viva",
}
const HINTS: Dictionary[StringName, String] = {
	&"wall": "Arraste de um canto a outro para erguer uma parede.",
	&"room": "Arraste um retângulo: paredes e piso de uma vez.",
	&"erase": "Clique numa parede, porta ou piso; arraste para derrubar vários.",
	&"door": "Clique numa parede para pôr a porta.",
	&"window": "Clique numa parede para pôr a janela.",
	&"floor": "Arraste sobre o chão. Shift+clique preenche o cômodo.",
	&"paint": "Clique numa face da parede. Shift+clique pinta o cômodo todo.",
	&"fence": "Arraste de um canto a outro para cercar.",
	&"gate": "Clique num trecho de cerca para pôr o portão.",
	&"roof": "O telhado é automático. Use Ver telhado, escolha o formato e a cor.",
	&"prefab": "Escolha um cômodo e clique no chão. Q e E (ou , e .) giram.",
}

var _tools := HBoxContainer.new()
var _options := HBoxContainer.new()
var _status: Label
var _walls: Button
var _undo: Button
var _redo: Button


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	head.add_child(_tools)
	for tool: Array in TOOLS:
		var button: Button = UiTheme.button(str(tool[1]))
		button.name = str(tool[0])
		button.toggle_mode = true
		button.pressed.connect(func() -> void: tool_chosen.emit(tool[0]))
		_tools.add_child(button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_walls = UiTheme.button("")
	_walls.tooltip_text = "Home / End"
	_walls.pressed.connect(GameState.cycle_wall_mode.bind(1))
	head.add_child(_walls)
	_undo = UiTheme.button("Desfazer")
	_undo.pressed.connect(func() -> void: undo_requested.emit())
	head.add_child(_undo)
	_redo = UiTheme.button("Refazer")
	_redo.pressed.connect(func() -> void: redo_requested.emit())
	head.add_child(_redo)
	var dropper: Button = UiTheme.button("Conta-gotas (I)")
	dropper.name = "eyedropper_button"
	dropper.pressed.connect(func() -> void: eyedropper_requested.emit())
	head.add_child(dropper)
	for button: Node in _tools.get_children() + head.get_children().filter(func(n: Node) -> bool: return n is Button):
		(button as Button).add_theme_font_size_override("font_size", 14)
	_status = UiTheme.label("", 16)
	box.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 62
	box.add_child(scroll)
	scroll.add_child(_options)


func show_tool(tool: StringName, selected: String) -> void:
	for button: Node in _tools.get_children():
		(button as Button).set_pressed_no_signal(button.name == tool)
	for child: Node in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	var library: ContentLibrary = ContentDB.library
	var price: int = int(ContentDB.config("config.build").get("wall_price", 30))
	match tool:
		&"wall":
			_options.add_child(UiTheme.label("Parede: %s por metro" % TopBar.money(price), 15))
		&"room":
			_add_items(_shown(library.floors.values()), selected, "/m²")
		&"floor":
			_add_items(_shown(library.floors.values()), selected, "/m²")
		&"paint":
			_add_items(_shown(library.paints.values()), selected, "/face")
		&"door", &"window":
			_add_items(library.openings.values().filter(func(d: BuildDef) -> bool: return d.kind == tool), selected, "")
		&"fence":
			var prices: Dictionary = ContentDB.config("config.build").get("fence_prices", {})
			for id: String in LotState.FENCES:
				_add_choice(id, "%s\n%s/m" % [FENCE_NAMES[id], TopBar.money(int(prices.get(id, 10)))], id == selected)
		&"gate":
			_options.add_child(UiTheme.label("Portão: %s" % TopBar.money(int(ContentDB.config("config.build").get("gate_price", 60))), 15))
		&"prefab":
			for id: String in library.rooms:
				var data: Dictionary = library.rooms[id]
				_add_choice(id, "%s %d×%d\n%s" % [data["display_name"], data["size"][0], data["size"][1],
						TopBar.money(SimWorld.sim.editor.room_price(id))], id == selected)
		&"roof":
			var build: Dictionary = ContentDB.config("config.build")
			var roof: Dictionary = SimWorld.active_lot.roof
			var see: Button = _add_choice("see_roof", "Ver telhado", GameState.show_roof)
			see.name = "see_roof"
			_options.add_child(VSeparator.new())
			for entry: Variant in build.get("roof_types", []) as Array:
				_add_roof("type:" + str((entry as Array)[0]), str((entry as Array)[1]), roof["type"] == (entry as Array)[0])
			_options.add_child(VSeparator.new())
			for entry: Variant in build.get("roof_colors", []) as Array:
				var button: Button = _add_roof("color:" + str((entry as Array)[0]), str((entry as Array)[1]),
						roof["color"] == (entry as Array)[0])
				var image: Image = Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
				image.fill(Color(str((entry as Array)[2])))
				button.icon = ImageTexture.create_from_image(image)
		&"erase":
			var rate: float = float(ContentDB.config("config.build").get("demolish_refund_rate", 0.8))
			_options.add_child(UiTheme.label("Demolir devolve %d%% do valor." % roundi(rate * 100.0), 15))


func _add_roof(id: String, text: String, selected: bool) -> Button:
	var button: Button = UiTheme.button(text)
	button.name = id.replace(":", "_")
	button.toggle_mode = true
	button.button_pressed = selected
	button.add_theme_font_size_override("font_size", 14)
	button.custom_minimum_size = Vector2(90, 56)
	button.pressed.connect(func() -> void: option_chosen.emit(id))
	_options.add_child(button)
	return button


func _add_choice(id: String, text: String, selected: bool) -> Button:
	var button: Button = UiTheme.button(text)
	button.name = id.replace(".", "_")
	button.toggle_mode = true
	button.button_pressed = selected
	button.add_theme_font_size_override("font_size", 14)
	button.custom_minimum_size = Vector2(130, 56)
	button.pressed.connect(func() -> void: option_chosen.emit(id))
	_options.add_child(button)
	return button


func refresh(status: String) -> void:
	_status.text = status
	_walls.text = "Paredes: " + GameState.WALL_NAMES[GameState.wall_mode]
	_undo.disabled = not SimWorld.sim.editor.can_undo()
	_redo.disabled = not SimWorld.sim.editor.can_redo()


func _add_items(items: Array, selected: String, unit: String) -> void:
	for def: BuildDef in items:
		var button: Button = UiTheme.button("%s\n%s%s" % [def.display_name, TopBar.money(def.price), unit])
		button.name = def.id.replace(".", "_")
		button.toggle_mode = true
		button.button_pressed = def.id == selected
		button.add_theme_font_size_override("font_size", 14)
		button.custom_minimum_size = Vector2(150, 56)
		button.icon = _swatch(def)
		button.pressed.connect(func() -> void: option_chosen.emit(def.id))
		_options.add_child(button)


## Amostra da estampa (ou um desenho simples da porta/janela).
func _swatch(def: BuildDef) -> Texture2D:
	var image: Image
	if def.id.begins_with("opening."):
		image = Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
		var frame: Color = def.color.darkened(0.25)
		var inside: Color = Color("#a9d3e6") if def.glass else def.color
		var rect: Rect2i = Rect2i(7, 2, 18, 28) if def.kind == "door" else \
				(Rect2i(2, 4, 28, 24) if def.sill < 0.9 else Rect2i(6, 9, 20, 14))
		image.fill_rect(rect, frame)
		image.fill_rect(rect.grow(-3), inside)
	else:
		image = SurfaceMaterials.texture(def).get_image()
		image.clear_mipmaps()
		image.resize(32, 32)
	return ImageTexture.create_from_image(image)


func _shown(list: Array) -> Array:
	return list.filter(func(def: BuildDef) -> bool: return not def.hidden)
