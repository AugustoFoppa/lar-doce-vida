class_name CharacterCreator
extends CanvasLayer
## Criar a família: lista à esquerda, prévia 3D no meio, opções à direita.

signal cancelled()
signal confirmed(spec: Dictionary)

## Edição dentro do jogo (espelho ou guarda-roupa): só a aparência.
signal edited(resident_uid: int, appearance: Dictionary)

const TABS: Array[String] = ["Identidade", "Corpo", "Rosto", "Cabelo", "Roupa", "Jeito", "Família", "Bichos"]
const EDIT_TABS: Array[int] = [1, 2, 3, 4]
const HAIR_NAMES: Array[String] = ["Curto", "Longo", "Coque", "Cacheado", "Careca", "Rabo de cavalo", "Chanel",
		"Maria-chiquinha", "Black power", "Trança", "Arrepiado", "Joãozinho", "Chanel longo", "Ondulado",
		"Cachos longos", "Coque duplo", "Coque baixo", "Tranças box", "Dreads", "Moicano", "Lateral raspada",
		"Topete", "Franja reta", "Rabo alto"]
const TOP_NAMES: Array[String] = ["Camiseta", "Suéter", "Regata", "Camisa", "Moletom capuz", "Jaqueta", "Listrada",
		"Vestido", "Cropped", "Moletom", "Suéter listrado", "Blazer", "Regata esportiva", "Camisa florida", "Pijama", "Maiô"]
const BOTTOM_NAMES: Array[String] = ["Calça", "Jeans", "Short", "Saia", "Saia longa", "Legging", "Jardineira",
		"Bermuda", "Cargo", "Minissaia", "Sunga"]
const SHOE_NAMES: Array[String] = ["Tênis", "Botas", "Sandálias", "Social", "Cano alto", "Sapatilha", "Pantufa", "Descalço"]
const ACCESSORY_NAMES: Array[String] = ["Nada", "Óculos", "Óculos escuros", "Laço", "Flor", "Chapéu", "Boné", "Brincos",
		"Fones", "Tiara", "Cachecol", "Mochila", "Relógio", "Bandana", "Gorro", "Coroa de flores"]
const SKIN_MARK_NAMES: Array[String] = ["Nenhuma", "Sardas", "Vitiligo", "Pinta"]
const EYE_NAMES: Array[String] = ["Redondos", "Brilhantes", "Serenos", "Com cílios"]
const NOSE_NAMES: Array[String] = ["Botão", "Pontinho", "Comprido", "Redondo"]
const MOUTH_NAMES: Array[String] = ["Discreta", "Sorriso", "Lábios cheios", "Risada"]
const RELATION_NAMES: Dictionary[String, String] = {"": "Só moram juntos", "couple": "Namoram", "married": "Casados",
		"parent": "É mãe ou pai de", "child": "É filho ou filha de", "sibling": "É irmã ou irmão de"}
const SHOE_COLORS: Array = ["33302e", "6f4e37", "fff4e2", "c8553d", "3f5f8a", "f2b63c", "d65f8e", "81b29a"]

var draft: FamilyDraft
var selected: int = 0
var tab: int = 0
var occasion: String = "daily"  ## roupa que está sendo escolhida
var editing: int = 0  ## uid do morador em edição; 0 = criando família
var preview := CharacterPreview.new()

var _root := Control.new()
var _family_name := LineEdit.new()
var _list := VBoxContainer.new()
var _content := VBoxContainer.new()
var _tab_buttons: Array[Button] = []
var _scroll := ScrollContainer.new()
var _error: Label
var _continue: Button
## Regra extra de quem abriu o criador (desafios): spec -> motivo ou "".
var rule_check: Callable
var _title_label: Label
var _add_button: Button
var _duplicate_button: Button
var _remove_button: Button
var _face_button: Button
var _family_panel: PanelContainer
var _random_button: Button
var _ready_button: Button
var _uniform: Dictionary = {}


func _init() -> void:
	layer = 8
	visible = false


func _ready() -> void:
	_root.theme = UiTheme.create()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sky := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color("#bfe0f2"))
	gradient.set_color(1, Color("#ffe3d0"))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	sky.texture = texture
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_root.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)
	_family_panel = _build_family()
	row.add_child(_family_panel)
	row.add_child(_build_stage())
	row.add_child(_build_options())
	column.add_child(_build_bottom())


## Começa uma família nova.
func open(library: ContentLibrary, seed_value: int) -> void:
	draft = FamilyDraft.new(library, seed_value)
	selected = 0
	tab = 0
	_set_editing(0)
	visible = true
	refresh()


## Muda a aparência de quem já mora na casa (de graça).
func open_edit(library: ContentLibrary, who: ResidentState) -> void:
	draft = FamilyDraft.new(library, who.uid)
	draft.spec = {"family_name": SimWorld.sim.family_name, "relations": [], "members": [{"name": who.name,
			"age": who.age, "gender": who.gender, "appearance": who.appearance.to_dict(),
			"traits": who.traits.duplicate(), "aspiration": who.aspiration}]}
	selected = 0
	tab = 4
	_set_editing(who.uid)
	_uniform = Occasion.default_outfit(library, who, "work")
	visible = true
	refresh()


func _set_editing(uid: int) -> void:
	editing = uid
	occasion = "daily"
	_uniform = {}
	_family_panel.visible = uid == 0
	_random_button.visible = uid == 0
	_ready_button.visible = uid == 0
	_continue.text = "Escolher a casa →" if uid == 0 else "Pronto ✔"
	for i: int in _tab_buttons.size():
		_tab_buttons[i].visible = uid == 0 or i in EDIT_TABS


## Volta da escolha de casa com a mesma família.
func reopen() -> void:
	visible = true
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"close_menu"):
		_cancel()
	# Nada de atalhos do jogo enquanto se cria a família.
	if event is InputEventKey:
		get_viewport().set_input_as_handled()


# --- Montagem ----------------------------------------------------------------

func _build_family() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 250
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(UiTheme.label("Família", 22))
	_family_name.name = "family_name"
	_family_name.placeholder_text = "Sobrenome"
	_family_name.max_length = 24
	_family_name.add_theme_stylebox_override("normal", UiTheme.box(Color.WHITE, 8, 2, 8))
	_family_name.add_theme_color_override("font_color", UiTheme.COCOA)
	_family_name.text_changed.connect(func(text: String) -> void:
			draft.spec["family_name"] = text
			_refresh_status())
	box.add_child(_family_name)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_add_button = _action(box, "+ Adicionar pessoa", func() -> void: _select(draft.add_random()))
	_duplicate_button = _action(box, "Duplicar", func() -> void: _select(draft.duplicate_member(selected)))
	_remove_button = _action(box, "Remover", func() -> void:
			if draft.remove_member(selected):
				_select(mini(selected, draft.members().size() - 1)))
	return panel


func _build_stage() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label = UiTheme.label("", 26)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title_label)
	preview.name = "preview"
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(preview)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_action(buttons, "⟲ Girar", func() -> void: preview.turn(-PI / 4.0))
	_face_button = _action(buttons, "Ver o rosto", func() -> void:
			preview.focus_face(_face_button.button_pressed)
			_face_button.text = "Ver o corpo" if _face_button.button_pressed else "Ver o rosto")
	_face_button.toggle_mode = true
	_action(buttons, "Girar ⟳", func() -> void: preview.turn(PI / 4.0))
	return box


func _build_options() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 510
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	box.add_child(tabs)
	for i: int in TABS.size():
		var button: Button = _action(tabs, TABS[i], func() -> void:
				tab = i
				_scroll.scroll_vertical = 0
				refresh())
		button.name = "tab_%d" % i
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 12)
		_tab_buttons.append(button)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)
	return panel


func _build_bottom() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_action(bar, "← Voltar", _cancel)
	_random_button = _action(bar, "🎲 Aleatório", func() -> void:
			draft.randomize_member(selected)
			refresh())
	_random_button.name = "random"
	_ready_button = _action(bar, "Família pronta", func() -> void:
			draft.ready_made()
			selected = 0
			refresh())
	_ready_button.name = "ready"
	_error = UiTheme.label("", 15, UiTheme.WINE)
	_error.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error.clip_text = true
	bar.add_child(_error)
	_continue = _action(bar, "Escolher a casa →", func() -> void:
			if editing != 0:
				visible = false
				edited.emit(editing, draft.member(0)["appearance"])
			elif draft.errors().is_empty():
				var why: String = str(rule_check.call(draft.spec)) if rule_check.is_valid() else ""
				if not why.is_empty():
					_error.text = why
					return
				visible = false
				confirmed.emit(draft.spec))
	_continue.name = "continue"
	_continue.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.TERRACOTTA, 12, 2, 14))
	return bar


func _action(parent: Control, text: String, action: Callable) -> Button:
	var button: Button = UiTheme.button(text)
	button.custom_minimum_size.y = 34
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _cancel() -> void:
	visible = false
	cancelled.emit()


func _select(index: int) -> void:
	if index >= 0:
		selected = index
	refresh()


# --- Atualização -------------------------------------------------------------

func _age_scale(age: String) -> float:
	return float((Household.config(draft.library).get("age_scale", {}) as Dictionary).get(age, 1.0))


func refresh() -> void:
	if _family_name.text != str(draft.spec["family_name"]):
		_family_name.text = str(draft.spec["family_name"])
	_refresh_list()
	for i: int in _tab_buttons.size():
		_tab_buttons[i].set_pressed_no_signal(i == tab)
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	var member: Dictionary = draft.member(selected)
	match tab:
		0:
			_tab_identity(member)
		1:
			_tab_body(member)
		2:
			_tab_face(member)
		3:
			_tab_hair(member)
		4:
			_tab_clothes(member)
		5:
			_tab_personality(member)
		6:
			_tab_family()
		7:
			_tab_pets()
	_show(member)
	_refresh_status()


func _tab_pets() -> void:
	var list: Array = draft.spec.get("pets", [])
	_heading("Bichinhos (%d de %d) — ƒ %d cada" % [list.size(), int(ContentDB.config("config.pets")["max_pets"]),
			int(ContentDB.config("config.pets")["adoption_cost"])])
	var row := HBoxContainer.new()
	_content.add_child(row)
	var species: Dictionary = ContentDB.config("config.pets")["species"]
	for id: String in species:
		var add: Button = _action(row, "+ " + str(species[id]["name"]), func() -> void:
				draft.add_pet(id)
				refresh())
		add.name = "add_" + id
		add.disabled = list.size() >= int(ContentDB.config("config.pets")["max_pets"])
	for i: int in list.size():
		var panel := PanelContainer.new()
		_content.add_child(panel)
		var box := VBoxContainer.new()
		panel.add_child(box)
		box.add_child(PetForm.new(list[i]))
		_action(box, "Remover", func() -> void:
				draft.remove_pet(i)
				refresh())


## A prévia veste a roupa da ocasião escolhida na aba Roupa.
func _show(member: Dictionary) -> void:
	var shown: Dictionary = member
	if tab == 4 and occasion != "daily":
		shown = member.duplicate()
		var look: CharacterAppearance = CharacterAppearance.from_dict(member["appearance"])
		shown["appearance"] = look.dressed(occasion, _default_outfit()).to_dict()
	preview.show_member(shown, _age_scale(str(member["age"])))


func _default_outfit() -> Dictionary:
	if occasion == "work" and not _uniform.is_empty():
		return _uniform
	return (Household.config(draft.library).get("occasion_outfits", {}) as Dictionary).get(occasion, {})


func _refresh_status() -> void:
	var errors: Array[String] = draft.errors()
	if editing != 0:
		errors = []
	_error.text = errors[0] if not errors.is_empty() else ""
	_continue.disabled = not errors.is_empty()
	_title_label.text = "%s %s" % [draft.member(selected)["name"], draft.spec["family_name"]]
	var full: bool = draft.members().size() >= draft.max_members()
	_add_button.disabled = full
	_duplicate_button.disabled = full
	_remove_button.disabled = draft.members().size() <= 1


func _refresh_list() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var ages: Dictionary = {}
	for pair: Array in Household.config(draft.library)["ages"]:
		ages[pair[0]] = pair[1]
	for i: int in draft.members().size():
		var member: Dictionary = draft.member(i)
		var button: Button = UiTheme.button("")
		button.name = "member_%d" % i
		button.custom_minimum_size.y = 52
		if i == selected:
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 12, 3, 4))
		button.pressed.connect(_select.bind(i))
		var face := MoodFace.new(42.0)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.position = Vector2(6, 5)
		face.size = Vector2(42, 42)
		face.refresh(CharacterAppearance.from_dict(member["appearance"]), "good", Color("#bfe0f2"))
		button.add_child(face)
		var text: Label = UiTheme.label("%s\n%s" % [member["name"], ages.get(member["age"], "")], 14)
		text.position = Vector2(56, 5)
		button.add_child(text)
		_list.add_child(button)


# --- Abas --------------------------------------------------------------------

func _heading(text: String) -> void:
	_content.add_child(UiTheme.label(text, 17))


## Grade de opções com nome; `current` fica destacado.
func _choices(names: Array, current: int, choose: Callable, columns: int = 3, group: String = "") -> void:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_content.add_child(grid)
	for i: int in names.size():
		var button: Button = _action(grid, str(names[i]), func() -> void:
				choose.call(i)
				refresh())
		button.name = "%s_%d" % [group, i]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		if i == current:
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 10, 3, 6))


func _swatches(colors: Array, current: Color, choose: Callable, group: String) -> void:
	var grid := GridContainer.new()
	grid.columns = 11
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 7)
	_content.add_child(grid)
	for i: int in colors.size():
		var color := Color.from_string(str(colors[i]), Color.GRAY)
		var button := Button.new()
		button.name = "%s_%d" % [group, i]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(36, 36)
		var chosen: bool = color.to_html(false) == current.to_html(false)
		for state: String in ["normal", "hover", "pressed"]:
			var style: StyleBoxFlat = UiTheme.box(color, 18, 4 if chosen else 1, 2)
			if state == "hover" and not chosen:
				style.set_border_width_all(2)
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(func() -> void:
				choose.call(str(colors[i]))
				refresh())
		grid.add_child(button)


## Grade para um campo de texto da aparência (cabelo, roupa...).
func _style_grid(member: Dictionary, key: String, values: Array[String], names: Array[String], columns: int = 3) -> void:
	var look: Dictionary = member["appearance"]
	_choices(names, values.find(str(look.get(key, values[0]))), func(i: int) -> void: look[key] = values[i], columns, key)


func _color_row(member: Dictionary, key: String, colors: Array) -> void:
	var look: Dictionary = member["appearance"]
	_swatches(colors, Color.from_string(str(look.get(key, "")), Color.BLACK), func(value: String) -> void: look[key] = value, key)


func _tab_identity(member: Dictionary) -> void:
	var config: Dictionary = Household.config(draft.library)
	_heading("Nome")
	var field := LineEdit.new()
	field.name = "member_name"
	field.text = str(member["name"])
	field.max_length = 16
	field.add_theme_stylebox_override("normal", UiTheme.box(Color.WHITE, 8, 2, 8))
	field.add_theme_color_override("font_color", UiTheme.COCOA)
	field.text_changed.connect(func(text: String) -> void:
			member["name"] = text
			_refresh_list()
			_refresh_status())
	_content.add_child(field)
	var ages: Array = config["ages"]
	_heading("Idade")
	_choices(ages.map(func(p: Array) -> String: return p[1]),
			ages.map(func(p: Array) -> String: return p[0]).find(member["age"]),
			func(i: int) -> void: draft.set_age(selected, ages[i][0]), 3, "age")
	var genders: Array = config["genders"]
	_heading("Gênero")
	_choices(genders.map(func(p: Array) -> String: return p[1]),
			genders.map(func(p: Array) -> String: return p[0]).find(member["gender"]),
			func(i: int) -> void: member["gender"] = genders[i][0], 3, "gender")
	var hint: Label = UiTheme.label("Todas as roupas e cabelos valem para qualquer gênero.", 13)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(hint)


func _slider(member: Dictionary, key: String, range_: Vector2, left: String, right: String) -> void:
	var value_now: float = float((member["appearance"] as Dictionary).get(key, 1.0))
	_bar(key, range_, value_now, left, right).value_changed.connect(func(value: float) -> void:
			(member["appearance"] as Dictionary)[key] = snappedf(value, 0.01)
			_show(member))


func _bar(key: String, range_: Vector2, current: float, left: String, right: String) -> HSlider:
	var row := HBoxContainer.new()
	_content.add_child(row)
	row.add_child(UiTheme.label(left, 14))
	var slider := HSlider.new()
	slider.name = key
	slider.min_value = range_.x
	slider.max_value = range_.y
	slider.step = 0.01
	slider.value = current
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.add_theme_stylebox_override("slider", UiTheme.box(UiTheme.SAND, 5, 2, 4))
	slider.add_theme_stylebox_override("grabber_area", UiTheme.box(UiTheme.HONEY, 5, 2, 4))
	slider.add_theme_stylebox_override("grabber_area_highlight", UiTheme.box(UiTheme.HONEY, 5, 2, 4))
	for icon: String in ["grabber", "grabber_highlight"]:
		slider.add_theme_icon_override(icon, _knob())
	row.add_child(slider)
	row.add_child(UiTheme.label(right, 14))
	return slider


## Botão redondo do controle deslizante.
func _knob() -> ImageTexture:
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	for y: int in 24:
		for x: int in 24:
			var distance: float = Vector2(x - 11.5, y - 11.5).length()
			if distance <= 11.5:
				image.set_pixel(x, y, UiTheme.TERRACOTTA if distance <= 8.5 else UiTheme.COCOA)
	return ImageTexture.create_from_image(image)


func _tab_body(member: Dictionary) -> void:
	var config: Dictionary = Household.config(draft.library)
	var look: Dictionary = member["appearance"]
	_heading("Tom de pele")
	_color_row(member, "skin_color", config["skin_colors"])
	_heading("Marcas na pele")
	_style_grid(member, "skin_mark", CharacterAppearance.SKIN_MARKS, SKIN_MARK_NAMES, 4)
	_heading("Altura")
	_slider(member, "height", Vector2(0.92, 1.08), "Baixa", "Alta")
	_heading("Corpo")
	_slider(member, "width", Vector2(0.85, 1.28), "Fino", "Cheinho")
	_sliders(member, ["shoulders", "hips"])
	if look.has("sliders"):
		_action(_content, "Voltar rosto e corpo ao padrão", func() -> void:
				look.erase("sliders")
				refresh()).name = "reset_sliders"


func _tab_face(member: Dictionary) -> void:
	var look: Dictionary = member["appearance"]
	_heading("Olhos")
	_choices(EYE_NAMES, int(look.get("eyes", 0)), func(i: int) -> void: look["eyes"] = i, 4, "eyes")
	_color_row(member, "eye_color", Household.config(draft.library)["eye_colors"])
	_heading("Nariz")
	_choices(NOSE_NAMES, int(look.get("nose", 0)), func(i: int) -> void: look["nose"] = i, 4, "nose")
	_heading("Boca")
	_choices(MOUTH_NAMES, int(look.get("mouth", 0)), func(i: int) -> void: look["mouth"] = i, 4, "mouth")
	_sliders(member, ["head", "chin", "eye_size", "eye_distance", "eye_height", "brows", "nose_size",
			"mouth_width", "mouth_height", "ears"])


## Controles finos (-1 a 1), com os nomes de config.creator.
func _sliders(member: Dictionary, keys: Array) -> void:
	var look: Dictionary = member["appearance"]
	for entry: Array in Household.config(draft.library)["sliders"]:
		var key: String = str(entry[0])
		if not key in keys:
			continue
		_heading(str(entry[1]))
		var current: float = float((look.get("sliders", {}) as Dictionary).get(key, 0.0))
		var slider: HSlider = _bar(key, Vector2(-1, 1), current, str(entry[2]), str(entry[3]))
		slider.value_changed.connect(func(value: float) -> void:
				if not look.has("sliders"):
					look["sliders"] = {}
				(look["sliders"] as Dictionary)[key] = snappedf(value, 0.01)
				_show(member))


func _tab_hair(member: Dictionary) -> void:
	var look: Dictionary = member["appearance"]
	var colors: Array = Household.config(draft.library)["hair_colors"]
	_heading("Penteado")
	_style_grid(member, "hair_style", CharacterAppearance.HAIR_STYLES, HAIR_NAMES)
	_heading("Cor do cabelo")
	_color_row(member, "hair_color", colors)
	_heading("Mechas coloridas")
	var streaks: bool = bool(look.get("streaks", false))
	_choices(["Sem mechas", "Com mechas"], int(streaks), func(i: int) -> void: look["streaks"] = i == 1, 2, "streaks")
	if streaks:
		_color_row(member, "hair_color2", colors)
	_heading("Acessório")
	_style_grid(member, "accessory", CharacterAppearance.ACCESSORIES, ACCESSORY_NAMES)


func _tab_clothes(member: Dictionary) -> void:
	var config: Dictionary = Household.config(draft.library)
	var colors: Array = config["cloth_colors"]
	var occasions: Array = config["occasions"]
	_heading("Ocasião")
	_choices(occasions.map(func(p: Array) -> String: return p[1]),
			occasions.map(func(p: Array) -> String: return p[0]).find(occasion),
			func(i: int) -> void: occasion = occasions[i][0], 3, "occasion")
	var look: Dictionary = member["appearance"]
	# Nas outras ocasiões escolhe-se uma cópia, gravada só quando algo muda.
	var target: Dictionary = look
	if occasion != "daily":
		var dressed: Dictionary = CharacterAppearance.from_dict(look).dressed(occasion, _default_outfit()).to_dict()
		target = {}
		for key: String in ["top", "bottom", "shoes", "top_color", "bottom_color", "shoe_color"]:
			target[key] = dressed[key]
	var keep: Callable = func() -> void:
			if occasion != "daily":
				if not look.has("outfits"):
					look["outfits"] = {}
				(look["outfits"] as Dictionary)[occasion] = target
	_heading("Parte de cima")
	_outfit_grid(target, "top", CharacterAppearance.TOPS, TOP_NAMES, keep, 3)
	_outfit_colors(target, "top_color", colors, keep)
	_heading("Parte de baixo")
	_outfit_grid(target, "bottom", CharacterAppearance.BOTTOMS, BOTTOM_NAMES, keep, 3)
	_outfit_colors(target, "bottom_color", colors, keep)
	if str(target.get("top", "")) == "dress":
		_content.add_child(UiTheme.label("Com vestido, a parte de baixo não aparece.", 13))
	_heading("Calçado")
	_outfit_grid(target, "shoes", CharacterAppearance.SHOES, SHOE_NAMES, keep, 4)
	_outfit_colors(target, "shoe_color", SHOE_COLORS, keep)


func _outfit_grid(target: Dictionary, key: String, values: Array[String], names: Array[String], keep: Callable,
		columns: int) -> void:
	_choices(names, values.find(str(target.get(key, values[0]))), func(i: int) -> void:
			target[key] = values[i]
			keep.call(), columns, key)


func _outfit_colors(target: Dictionary, key: String, colors: Array, keep: Callable) -> void:
	_swatches(colors, Color.from_string(str(target.get(key, "")), Color.BLACK), func(value: String) -> void:
			target[key] = value
			keep.call(), key)


func _tab_personality(member: Dictionary) -> void:
	var limit: int = Household.trait_limit(draft.library, str(member["age"]))
	var traits: Array = member["traits"]
	_heading("Traços (%d de %d)" % [traits.size(), limit])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_content.add_child(grid)
	for id: String in draft.library.traits:
		var def: TraitDef = draft.library.traits[id]
		var chosen: bool = id in traits
		var button: Button = _action(grid, ("✔ " if chosen else "") + def.display_name, func() -> void:
				draft.toggle_trait(selected, id)
				refresh())
		button.name = id.replace(".", "_")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = def.description
		button.disabled = not chosen and not Household.can_add_trait(draft.library, traits, str(member["age"]), id)
		if chosen:
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 10, 3, 6))
	for id: String in traits:
		var description: Label = UiTheme.label("%s: %s" % [draft.library.traits[id].display_name,
				draft.library.traits[id].description], 13)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content.add_child(description)
	_heading("Sonho de vida")
	var ids: Array = draft.library.aspirations.keys()
	_choices(ids.map(func(id: String) -> String: return draft.library.aspirations[id].display_name),
			ids.find(member["aspiration"]), func(i: int) -> void: member["aspiration"] = ids[i], 2, "asp")
	if draft.library.aspirations.has(member["aspiration"]):
		_content.add_child(UiTheme.label(draft.library.aspirations[member["aspiration"]].description, 13))


func _tab_family() -> void:
	_heading("Parentesco de %s" % draft.member(selected)["name"])
	if draft.members().size() < 2:
		_content.add_child(UiTheme.label("Adicione mais pessoas para ligar a família.", 14))
		return
	var types: Array = RELATION_NAMES.keys()
	for i: int in draft.members().size():
		if i == selected:
			continue
		var row := HBoxContainer.new()
		_content.add_child(row)
		var options := OptionButton.new()
		options.name = "relation_%d" % i
		options.focus_mode = Control.FOCUS_NONE
		options.custom_minimum_size.x = 250
		for type: String in types:
			options.add_item(RELATION_NAMES[type])
		options.select(types.find(draft.relation(selected, i)))
		options.item_selected.connect(func(index: int) -> void:
				draft.set_relation(selected, i, types[index])
				_refresh_status())
		row.add_child(options)
		row.add_child(UiTheme.label(str(draft.member(i)["name"]), 16))
	var note: Label = UiTheme.label("Romance é só entre adultos que não são parentes.", 13)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(note)
