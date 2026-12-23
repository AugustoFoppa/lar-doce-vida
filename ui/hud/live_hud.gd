class_name LiveHud
extends CanvasLayer
## HUD do modo vivo: fila, retratos, humor, necessidades, relógio, velocidade e avisos.

const SPEED_NAMES: Array[String] = ["Pausa", "1x", "2x", "3x", "Ultra"]
const SPEED_ACTIONS: Array[StringName] = [&"clock_pause", &"clock_speed_1", &"clock_speed_2", &"clock_speed_3", &"clock_speed_ultra"]
const AUTONOMY_NAMES: Array[String] = ["Desligada", "Só urgências", "Total"]
const TOAST_SECONDS := 6.0
const MAX_TOASTS := 4
const HELP_SECONDS := 8.0
## Retratos e botões do HUD compacto (o estilo pede <= 15% da tela).
const PANEL_ALPHA := 0.92
const AWAY_NAMES: Dictionary[String, String] = {"school": "Na escola", "gig": "Fazendo um bico"}

signal menu_requested()

var pie := PieMenu.new()
var challenge_panel := ChallengePanel.new()
var gig_board := GigBoard.new()
var top_bar := TopBar.new()

var _root := Control.new()
var _bottom := VBoxContainer.new()
var _portraits := HBoxContainer.new()
var relations := RelationsPanel.new()
var album := AlbumPanel.new()
var diary_panel := DiaryPanel.new()
var story_card := StoryCard.new()
var legacy_panel := LegacyPanel.new()
var doorbell := DoorbellPopup.new()
var progress := ProgressPanel.new()
var pets_panel := PetsPanel.new()
var party_panel := PartyPanel.new()
var party_form := PartyForm.new()
var pet_popup := PetPopup.new()
var recipe_popup := RecipePopup.new()
var _face := MoodFace.new(44.0)
var _romance := ColorRect.new()
var _name_label: Label
var _emotion_label: Label
var _buffs := VBoxContainer.new()
var _bars: Dictionary[String, ProgressBar] = {}
var _clock_label: Label
var _speed_buttons: Array[Button] = []
var _autonomy_button: Button
var _queue := HBoxContainer.new()
var _toasts := VBoxContainer.new()
var _queue_key: String = ""
var _help_panel: PanelContainer
var _saved_label: Label
var _help_left: float = 0.0
var _details: Array[Control] = []  ## somem com o HUD recolhido
var collapsed: bool = false
var _help_mode: int = -1
var _buffs_key: String = ""
var _portraits_key: String = ""


func _ready() -> void:
	_root.theme = UiTheme.compact()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_romance()
	_build_top()
	_build_bottom()
	_build_toasts()
	_build_menu_button()
	_root.add_child(relations)
	_root.add_child(progress)
	_root.add_child(pets_panel)
	_root.add_child(album)
	_root.add_child(diary_panel)
	_root.add_child(party_panel)
	_root.add_child(party_form)
	_root.add_child(doorbell)
	_root.add_child(legacy_panel)
	_root.add_child(story_card)
	_root.add_child(pet_popup)
	_root.add_child(recipe_popup)
	_root.add_child(challenge_panel)
	_root.add_child(gig_board)
	_root.add_child(pie)
	EventBus.notification_posted.connect(toast)


## A tela escurece com corações enquanto o casal tenta ter um bebê.
func _build_romance() -> void:
	_romance.name = "romance_overlay"
	_romance.color = Color(0.12, 0.05, 0.14, 0.9)
	_romance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_romance.visible = false
	_root.add_child(_romance)
	_romance.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hearts: Label = UiTheme.label("♥   ♥\n♥   ♥   ♥\n♥   ♥", 72, Color("#f4a6b8"))
	hearts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hearts.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_romance.add_child(hearts)
	hearts.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _private_moment() -> bool:
	for who: ResidentState in SimWorld.sim.household_members():
		var action: SimAction = who.current()
		if action != null and action.phase == SimAction.Phase.PERFORMING \
				and ContentDB.library.interactions[action.interaction_id].pair and action.elapsed > 0:
			return true
	return false


func show_saved() -> void:
	if _saved_label == null:
		_saved_label = UiTheme.label("Jogo salvo", 14)
		_saved_label.name = "saved_mark"
		_saved_label.add_theme_constant_override("outline_size", 6)
		_saved_label.add_theme_color_override("font_outline_color", UiTheme.CREAM)
		_saved_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_saved_label)
		_saved_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_saved_label.position.y = 14
	_saved_label.modulate.a = 1.0
	var tween: Tween = _saved_label.create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(_saved_label, "modulate:a", 0.0, 0.8)


func toast(text: String) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label: Label = UiTheme.label(text, 16)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 300
	panel.add_child(label)
	_toasts.add_child(panel)
	# queue_free é adiado: tira da lista já, senão o limite não vale.
	while _toasts.get_child_count() > MAX_TOASTS:
		var oldest: Node = _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()
	var tween: Tween = panel.create_tween()
	tween.tween_interval(TOAST_SECONDS)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)


func _update_help(delta: float) -> void:
	if GameState.mode != _help_mode:
		_help_mode = GameState.mode
		# Lembrete dos atalhos ao entrar na compra ou na obra.
		_help_left = HELP_SECONDS if GameState.mode in [GameState.Mode.BUY, GameState.Mode.BUILD] else 0.0
	_help_left = maxf(_help_left - delta, 0.0)
	_help_panel.visible = _help_left > 0.0


func _process(delta: float) -> void:
	_update_help(delta)
	_bottom.visible = GameState.mode == GameState.Mode.LIVE and not SimWorld.sim.household_members().is_empty()
	_romance.visible = GameState.mode == GameState.Mode.LIVE and _private_moment()
	if GameState.mode != GameState.Mode.LIVE:
		relations.visible = false
		progress.visible = false
		pets_panel.visible = false
		pet_popup.visible = false
		party_form.visible = false
		recipe_popup.visible = false
		gig_board.visible = false
	_clock_label.text = GameClock.time_text()
	for i: int in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(i == GameClock.speed_index)
	_autonomy_button.text = "Autonomia: " + AUTONOMY_NAMES[SimWorld.sim.autonomy_level]
	_refresh_portraits()
	relations.refresh()
	progress.refresh()
	doorbell.refresh()
	pets_panel.refresh()
	album.refresh()
	party_panel.refresh()
	pets_panel.position.x = 270.0 if party_panel.visible else 12.0
	var resident: ResidentState = SimWorld.sim.residents.get(GameState.selected_uid)
	if resident == null:
		return
	_name_label.text = resident.name
	var mood: Dictionary = ContentDB.config("config.mood").get("emotions", {})
	var emotion: Dictionary = mood.get(resident.emotion, {})
	_emotion_label.text = str(emotion.get("name", resident.emotion))
	if resident.off_lot == Neighborhood.STAY:
		_emotion_label.text = "Ficou em casa"
	elif not resident.off_lot.is_empty():
		@warning_ignore("integer_division")
		var back: int = (resident.away_until % SimClock.MINUTES_PER_DAY) / 60
		_emotion_label.text = "%s (volta às %dh)" % [str(AWAY_NAMES.get(resident.off_lot, "No trabalho")), back]
	if resident.age == "baby":
		_emotion_label.text = "Bebê"
	_face.age = resident.age
	_face.refresh(resident.appearance, str(emotion.get("tone", "neutral")),
			Color.from_string(str(emotion.get("color", "")), Color.GRAY))
	for id: String in _bars:
		var value: float = resident.needs[id]
		var bar: ProgressBar = _bars[id]
		bar.value = value
		bar.tooltip_text = "%d" % roundi(value)
		var color: Color = UiTheme.GOOD if value > 50.0 else (UiTheme.WARN if value >= 25.0 else UiTheme.WINE)
		# Crítico pisca devagar (desligável em "reduzir animações").
		bar.modulate.a = 1.0 if value >= 25.0 or Settings.reduce_motion() else 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.005)
		(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = color
	_refresh_buffs(resident)
	_refresh_queue(resident)


func _unhandled_input(event: InputEvent) -> void:
	if GameState.mode != GameState.Mode.LIVE:
		return
	for index: int in SPEED_ACTIONS.size():
		if event.is_action_pressed(SPEED_ACTIONS[index]):
			# A tecla de pausa despausa para 1x se o jogo já estiver pausado.
			GameClock.set_speed(1 if index == 0 and GameClock.speed_index == 0 else index)
			return


func _build_top() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top_bar)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.CREAM, PANEL_ALPHA), 8, 1, 8))
	top_bar.pets_requested.connect(pets_panel.toggle)
	top_bar.album_requested.connect(album.toggle)
	top_bar.diary_requested.connect(diary_panel.toggle)
	top_bar.family_requested.connect(func() -> void:
		if legacy_panel.visible:
			legacy_panel.visible = false
		else:
			legacy_panel.open_book())
	top_bar.challenge_requested.connect(challenge_panel.toggle)
	top_bar.gigs_requested.connect(gig_board.toggle)
	top_bar.events_requested.connect(func() -> void: party_form.open(GameState.selected_uid))
	top_bar.help = UiTheme.label("", 12)
	panel.add_child(top_bar.help)
	panel.visible = false
	column.add_child(panel)
	_help_panel = panel
	_root.add_child(column)
	column.position = Vector2(12, 10)


## Painel de um modo de edição, preso ao rodapé.
func add_edit_panel(panel: Control) -> void:
	_root.add_child(panel)
	_root.move_child(panel, pie.get_index())
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 10
	panel.offset_right = -10
	panel.offset_top = -10
	panel.offset_bottom = -10
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.visible = false


func _build_menu_button() -> void:
	var button: Button = UiTheme.button("Menu")
	button.icon = IconFactory.icon("menu", 16)
	button.name = "menu_button"
	button.pressed.connect(func() -> void: menu_requested.emit())
	_root.add_child(button)
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.offset_left = -84
	button.offset_right = -10
	button.offset_top = 8
	button.offset_bottom = 34


func _build_toasts() -> void:
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_theme_constant_override("separation", 6)
	_root.add_child(_toasts)
	_toasts.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_toasts.offset_left = -336
	_toasts.offset_right = -12
	_toasts.offset_top = 44


func _build_bottom() -> void:
	var column: VBoxContainer = _bottom
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	_root.add_child(column)
	column.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	column.offset_left = 8
	column.offset_right = -8
	column.offset_top = -8
	column.offset_bottom = -8
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_queue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_queue.add_theme_constant_override("separation", 4)
	_queue.custom_minimum_size.y = 26
	_portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portraits.add_theme_constant_override("separation", 4)
	column.add_child(_portraits)
	column.add_child(_queue)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	row.add_child(_build_person())
	var needs: PanelContainer = _build_needs()
	row.add_child(needs)
	_details.append(needs)
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(space)
	row.add_child(_build_clock())


func _small(text: String, id: String) -> Button:
	var button: Button = UiTheme.button(text)
	button.name = id
	button.add_theme_font_size_override("font_size", 11)
	return button


## Recolhe o painel do rodapé: fica só o rosto, o nome e o relógio.
func set_collapsed(on: bool) -> void:
	collapsed = on
	for control: Control in _details:
		control.visible = not on


func _build_person() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(_face)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.custom_minimum_size.x = 124
	_name_label = UiTheme.label("", 15)
	_emotion_label = UiTheme.label("", 12)
	info.add_child(_name_label)
	info.add_child(_emotion_label)
	_buffs.add_theme_constant_override("separation", -2)
	info.add_child(_buffs)
	_details.append(_buffs)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	info.add_child(row)
	var profile_button: Button = _small("Perfil", "progress_button")
	profile_button.pressed.connect(func() -> void:
		relations.visible = false
		progress.toggle())
	row.add_child(profile_button)
	var people_button: Button = _small("Relações", "relations_button")
	people_button.pressed.connect(func() -> void:
		progress.visible = false
		relations.toggle())
	row.add_child(people_button)
	var collapse: Button = _small("–", "hud_collapse")
	collapse.tooltip_text = "Recolher ou abrir o painel"
	collapse.custom_minimum_size.x = 22
	collapse.pressed.connect(func() -> void:
		set_collapsed(not collapsed)
		collapse.text = "+" if collapsed else "–")
	row.add_child(collapse)
	box.add_child(info)
	return panel


func _build_needs() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "needs_panel"
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 3)
	panel.add_child(grid)
	for need: NeedDef in ContentDB.library.sorted_needs():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 3)
		line.tooltip_text = need.display_name
		var dot := TextureRect.new()
		dot.texture = IconFactory.icon(need.id, 16)
		dot.custom_minimum_size = Vector2(16, 16)
		dot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.tooltip_text = need.display_name
		line.add_child(dot)
		var bar := ProgressBar.new()
		bar.min_value = need.min_value
		bar.max_value = need.max_value
		bar.step = 0.1
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(86, 10)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.GOOD, 3, 0, 0))
		bar.draw.connect(_draw_segments.bind(bar))
		line.add_child(bar)
		grid.add_child(line)
		_bars[need.id] = bar
	return panel


## Barra curta em 10 pedaços.
func _draw_segments(bar: ProgressBar) -> void:
	for i: int in range(1, 10):
		var x: float = bar.size.x * i / 10.0
		bar.draw_line(Vector2(x, 1), Vector2(x, bar.size.y - 1), UiTheme.CREAM, 1.0)


func _build_clock() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "clock_panel"
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	_clock_label = UiTheme.label("", 15)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	header.add_child(_clock_label)
	var badge := WeatherBadge.new()
	header.add_child(badge)
	var speeds := HBoxContainer.new()
	speeds.alignment = BoxContainer.ALIGNMENT_CENTER
	speeds.add_theme_constant_override("separation", 2)
	box.add_child(speeds)
	for i: int in SPEED_NAMES.size():
		var button: Button = UiTheme.button(SPEED_NAMES[i])
		button.add_theme_font_size_override("font_size", 11)
		button.toggle_mode = true
		button.pressed.connect(GameClock.set_speed.bind(i))
		speeds.add_child(button)
		_speed_buttons.append(button)
	_autonomy_button = _small("", "autonomy_button")
	_autonomy_button.pressed.connect(func() -> void:
		SimWorld.sim.autonomy_level = ((SimWorld.sim.autonomy_level + 1) % AUTONOMY_NAMES.size()) as WorldSim.Autonomy)
	box.add_child(_autonomy_button)
	_details.append(_autonomy_button)
	return panel


## Retratos da família; só aparecem com mais de um morador.
func _refresh_portraits() -> void:
	var members: Array[ResidentState] = SimWorld.sim.household_members()
	var key: String = "%d:%d" % [SimWorld.sim.lot.get_instance_id(), GameState.selected_uid]
	for resident: ResidentState in members:
		key += ",%d" % resident.uid
	if key != _portraits_key:
		_portraits_key = key
		for child: Node in _portraits.get_children():
			_portraits.remove_child(child)
			child.queue_free()
		_portraits.visible = members.size() > 1
		for resident: ResidentState in members:
			var button: Button = UiTheme.button("")
			button.custom_minimum_size = Vector2(36, 36)
			button.tooltip_text = resident.name
			button.name = "portrait_%d" % resident.uid
			if resident.uid == GameState.selected_uid:
				button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 14, 3, 2))
			button.pressed.connect(GameState.select.bind(resident.uid))
			var face := MoodFace.new(30.0)
			face.mouse_filter = Control.MOUSE_FILTER_IGNORE
			face.position = Vector2(3, 3)
			face.size = Vector2(30, 30)
			button.add_child(face)
			_portraits.add_child(button)
	if not _portraits.visible:
		return
	var moods: Dictionary = ContentDB.config("config.mood").get("emotions", {})
	for i: int in _portraits.get_child_count():
		var resident: ResidentState = members[i]
		var emotion: Dictionary = moods.get(resident.emotion, {})
		(_portraits.get_child(i) as Button).modulate.a = 1.0 if resident.off_lot.is_empty() else 0.5
		(_portraits.get_child(i).get_child(0) as MoodFace).age = resident.age
		(_portraits.get_child(i).get_child(0) as MoodFace).refresh(resident.appearance,
				str(emotion.get("tone", "neutral")), Color.from_string(str(emotion.get("color", "")), Color.GRAY))


func _refresh_buffs(resident: ResidentState) -> void:
	var lines: Array[String] = []
	for id: String in resident.buffs:
		var left: int = resident.buffs[id]
		var text: String = ContentDB.library.buffs[id].display_name
		if left >= 60:
			@warning_ignore("integer_division")
			text += " (%dh%02d)" % [left / 60, left % 60]
		elif left >= 0:
			text += " (%d min)" % left
		lines.append(text)
	var key: String = "\n".join(lines)
	if key == _buffs_key:
		return
	_buffs_key = key
	for child: Node in _buffs.get_children():
		child.queue_free()
	for text: String in lines.slice(0, 2):
		_buffs.add_child(UiTheme.label(text, 11))


func _refresh_queue(resident: ResidentState) -> void:
	var parts: Array[String] = [str(resident.uid)]
	for action: SimAction in resident.queue:
		parts.append("%d:%d" % [action.uid, action.phase])
	var key: String = ",".join(parts)
	if key == _queue_key:
		return
	_queue_key = key
	for child: Node in _queue.get_children():
		child.queue_free()
	for i: int in resident.queue.size():
		var action: SimAction = resident.queue[i]
		var def: InteractionDef = ContentDB.library.interactions[action.interaction_id]
		var text: String = def.display_name
		if def.target == "resident":
			var other: ResidentState = SimWorld.sim.person(action.target_uid)
			if other != null:
				text += " (%s)" % other.name
		if i == 0 and action.phase == SimAction.Phase.ROUTING:
			text = "A caminho: " + text
		elif action.phase == SimAction.Phase.WAITING:
			text = "Esperando: " + text
		if def.cancellable:
			text += "   ×"
		var button: Button = UiTheme.button(text)
		button.add_theme_font_size_override("font_size", 12)
		button.disabled = not def.cancellable
		button.tooltip_text = "Cancelar" if def.cancellable else "Não dá para cancelar"
		if i == 0 and def.cancellable:
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 10, 2, 8))
		elif action.source == SimAction.Source.PLAYER:
			button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.CREAM, 10, 2, 8))
		button.pressed.connect(SimWorld.sim.cancel.bind(resident.uid, action.uid))
		_queue.add_child(button)
