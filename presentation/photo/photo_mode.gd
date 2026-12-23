class_name PhotoMode
extends CanvasLayer
## Modo foto: pausa, esconde o HUD e dá uma câmera livre. Nada da simulação
## muda; a hora, o clima e as poses valem só aqui.

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform int mode = 0;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	if (mode == 1) c = mix(c, c * vec3(1.12, 1.0, 0.8) + vec3(0.03, 0.015, 0.0), 0.85);
	if (mode == 2) c = mix(c, c * vec3(1.05, 0.93, 1.06) + vec3(0.07, 0.02, 0.05), 0.85);
	if (mode == 3) c = mix(c, vec3(g) * vec3(1.12, 0.95, 0.72) + vec3(0.05, 0.03, 0.01), 0.75);
	if (mode == 4) c = vec3(clamp((g - 0.5) * 1.12 + 0.5, 0.0, 1.0));
	if (mode == 5) {
		vec3 soft = textureLod(screen, SCREEN_UV, 2.6).rgb;
		c = 1.0 - (1.0 - c) * (1.0 - soft * 0.38);
	}
	float edge = distance(SCREEN_UV, vec2(0.5));
	if (mode == 1 || mode == 3) c *= 1.0 - smoothstep(0.45, 0.85, edge) * 0.3;
	COLOR = vec4(c, 1.0);
}
"""

var active: bool = false
var camera := Camera3D.new()
var target := Vector3.ZERO
var yaw: float = 0.0
var pitch: float = 35.0
var roll: float = 0.0
var fov: float = 40.0
var distance: float = 10.0
var hide_walls: bool = false
var blur: bool = false
var picked_uid: int = 0

var _main: Node3D
var _speed: int = 1
var _filter := ColorRect.new()
var _frame := PhotoOverlay.new()
var _grid := PhotoOverlay.new()
var _panel: PanelContainer
var _poses: VBoxContainer
var _gallery: PhotoGallery
var _shooting: bool = false


func _init() -> void:
	layer = 8
	visible = false


func setup(main: Node3D, gallery: PhotoGallery) -> void:
	_main = main
	_gallery = gallery
	add_child(camera)
	var shader := Shader.new()
	shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	_filter.material = material
	_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_filter)
	_filter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	add_child(_grid)


func rules() -> Dictionary:
	return ContentDB.config("config.photo")


func enter() -> void:
	if active:
		return
	active = true
	visible = true
	_speed = GameClock.speed_index
	GameClock.set_speed(0)
	var doll: DollhouseCamera = _main.get("camera")
	target = Vector3(doll.target.x, doll.floor_height + 0.8, doll.target.z)
	yaw = doll.yaw_degrees
	distance = doll.distance
	pitch = doll.pitch_for(distance)
	roll = 0.0
	fov = doll.camera.fov
	hide_walls = false
	blur = false
	picked_uid = 0
	doll.process_mode = Node.PROCESS_MODE_DISABLED
	(_main.get("hud") as LiveHud).visible = false
	(_main.get("broken_marks") as Node3D).visible = false
	for view: ResidentView in _views():
		view.set_photo(true)
	for view: PetView in _pet_views():
		view.photo = true
	var day_night: DayNight = _main.get("day_night")
	day_night.overridden = true
	day_night.hour_override = -1.0
	day_night.sky_override = SimWorld.sim.climate.sky()
	_frame.frame = 0
	_frame.caption = ""
	_grid.grid = false
	_redraw()
	_set_filter(0)
	_build_panel()
	_apply()
	camera.current = true


func exit() -> void:
	if not active:
		return
	active = false
	visible = false
	for view: ResidentView in _views():
		view.set_photo(false)
	for view: PetView in _pet_views():
		view.photo = false
	var day_night: DayNight = _main.get("day_night")
	day_night.overridden = false
	var doll: DollhouseCamera = _main.get("camera")
	doll.process_mode = Node.PROCESS_MODE_INHERIT
	doll.camera.current = true
	(_main.get("hud") as LiveHud).visible = true
	(_main.get("broken_marks") as Node3D).visible = true
	GameClock.set_speed(_speed)


## Clima escolhido (para a chuva e a neve caindo).
func weather() -> String:
	return (_main.get("day_night") as DayNight).sky_override


func _views() -> Array[ResidentView]:
	var result: Array[ResidentView] = []
	result.assign((_main.get("_views") as Dictionary).values())
	return result


func _pet_views() -> Array[PetView]:
	var result: Array[PetView] = []
	result.assign((_main.get("_pet_views") as Dictionary).values())
	return result


func _view_of(uid: int) -> ResidentView:
	for view: ResidentView in _views():
		if view.uid == uid:
			return view
	return null


func _apply() -> void:
	var ranges: Dictionary = rules()["ranges"]
	pitch = _clamped(pitch, ranges["pitch"])
	roll = _clamped(roll, ranges["roll"])
	fov = _clamped(fov, ranges["fov"])
	distance = _clamped(distance, ranges["distance"])
	target.y = clampf(target.y, 0.2, 8.0)
	var back := Vector3(0, sin(deg_to_rad(pitch)), cos(deg_to_rad(pitch))).rotated(Vector3.UP, deg_to_rad(yaw))
	var at: Vector3 = target + back * distance
	at.y = maxf(at.y, 0.15)
	camera.position = at
	camera.rotation = Vector3(0, deg_to_rad(yaw), 0)
	camera.rotate_object_local(Vector3.RIGHT, -atan2(at.y - target.y, Vector2(at.x - target.x, at.z - target.z).length()))
	camera.rotate_object_local(Vector3.BACK, deg_to_rad(roll))
	camera.fov = fov
	if blur:
		var attributes := CameraAttributesPractical.new()
		attributes.dof_blur_far_enabled = true
		attributes.dof_blur_far_distance = distance + 1.5
		attributes.dof_blur_far_transition = 4.0
		attributes.dof_blur_amount = 0.09
		camera.attributes = attributes
	else:
		camera.attributes = null


static func _clamped(value: float, range_: Array) -> float:
	return clampf(value, float(range_[0]), float(range_[1]))


func _process(delta: float) -> void:
	if not active or _shooting:
		return
	if GameClock.speed_index != 0:
		GameClock.set_speed(0)
	if get_viewport().gui_get_focus_owner() is LineEdit or _gallery.visible:
		return
	var move: Vector2 = Input.get_vector(&"camera_left", &"camera_right", &"camera_forward", &"camera_back")
	var offset := Vector3(move.x, 0, move.y).rotated(Vector3.UP, deg_to_rad(yaw))
	target += offset * 5.0 * delta
	yaw += Input.get_axis(&"camera_rotate_left", &"camera_rotate_right") * 70.0 * delta
	if Input.is_physical_key_pressed(KEY_R):
		target.y += 2.0 * delta
	if Input.is_physical_key_pressed(KEY_V):
		target.y -= 2.0 * delta
	_apply()


func _input(event: InputEvent) -> void:
	if not active or _gallery.visible:
		return
	var typing: bool = get_viewport().gui_get_focus_owner() is LineEdit
	if event.is_action_pressed(&"close_menu"):
		if typing:
			get_viewport().gui_release_focus()
		else:
			exit()
		get_viewport().set_input_as_handled()
	elif not typing and event is InputEventKey:
		if event.is_action_pressed(&"photo_shot"):
			shoot()
		elif event.is_action_pressed(&"photo_mode"):
			exit()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not active or _gallery.visible:
		return
	var motion := event as InputEventMouseMotion
	var button := event as InputEventMouseButton
	if motion != null and motion.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE) != 0:
		yaw -= motion.relative.x * 0.3
		pitch += motion.relative.y * 0.3
		_apply()
	elif button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance /= 1.1
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance *= 1.1
		elif button.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().gui_release_focus()
			_click(button.position)
		_apply()
	get_viewport().set_input_as_handled()


func _click(screen: Vector2) -> void:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var direction: Vector3 = camera.project_ray_normal(screen)
	var best: float = INF
	var found: int = 0
	for view: ResidentView in _views():
		var hit: Variant = view.click_box().intersects_ray(origin, direction)
		if view.visible and hit != null and origin.distance_to(hit as Vector3) < best:
			best = origin.distance_to(hit as Vector3)
			found = view.uid
	for view: PetView in _pet_views():
		var hit: Variant = view.click_box().intersects_ray(origin, direction)
		if view.visible and hit != null and origin.distance_to(hit as Vector3) < best:
			best = origin.distance_to(hit as Vector3)
			found = -(view.get_instance_id() as int)
	select(found)


func select(uid: int) -> void:
	picked_uid = uid
	_fill_poses()


## Olha para a câmera.
func face_camera() -> void:
	if picked_uid > 0 and _view_of(picked_uid) != null:
		var view: ResidentView = _view_of(picked_uid)
		view.turn_to(atan2(camera.position.x - view.position.x, camera.position.z - view.position.z))
	elif picked_uid < 0:
		var pet := instance_from_id(-picked_uid) as PetView
		if pet != null:
			pet.rotation.y = atan2(camera.position.x - pet.position.x, camera.position.z - pet.position.z)


func pose(id: String) -> void:
	var view: ResidentView = _view_of(picked_uid)
	for item: Variant in rules()["poses"] as Array:
		var data: Dictionary = item
		if view != null and str(data["id"]) == id:
			view.strike_pose(StringName(id), data["face"] as Dictionary)


func set_hour(hour: float) -> void:
	(_main.get("day_night") as DayNight).hour_override = hour


func set_weather(id: String) -> void:
	(_main.get("day_night") as DayNight).sky_override = id


func _set_filter(index: int) -> void:
	_filter.visible = index > 0
	(_filter.material as ShaderMaterial).set_shader_parameter(&"mode", index)


func set_frame(index: int, caption: String = "") -> void:
	_frame.frame = index
	_frame.caption = caption.left(int(rules()["caption_limit"]))
	_redraw()


func _redraw() -> void:
	_frame.queue_redraw()
	_grid.queue_redraw()


## Nomes de quem aparece no quadro.
func visible_people() -> Array[String]:
	var result: Array[String] = []
	var screen := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	for view: ResidentView in _views():
		var who: ResidentState = SimWorld.sim.residents.get(view.uid)
		var at: Vector3 = view.position + Vector3(0, 0.9, 0)
		if who != null and view.visible and not camera.is_position_behind(at) \
				and screen.has_point(camera.unproject_position(at)):
			result.append(who.name)
	return result


## Grava a foto (sem os controles) e devolve o nome.
func shoot() -> String:
	if _shooting or DisplayServer.get_name() == "headless":
		return ""
	_shooting = true
	_panel.visible = false
	_grid.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	_panel.visible = true
	_grid.visible = true
	_shooting = false
	return keep(image, visible_people())


## Guarda a imagem com os dados e conta a foto em família do legado.
func keep(image: Image, people: Array[String]) -> String:
	var sim: WorldSim = SimWorld.sim
	var name_: String = PhotoStore.save(image, {"date": Time.get_datetime_string_from_system(), "day": sim.day(),
			"people": people, "lot": sim.lot.def_id})
	if name_.is_empty():
		sim.notify("Não consegui salvar a foto.")
		return ""
	var family: int = sim.household_members().filter(func(who: ResidentState) -> bool: return who.name in people).size()
	if sim.town.at_home() and family >= int(sim.config("config.legacy")["photo_min_people"]):
		sim.legacy.score("photo")
	AudioManager.play("click")
	sim.notify("Foto guardada na galeria.")
	return name_


# --- Painel --------------------------------------------------------------------

func _build_panel() -> void:
	if _panel != null:
		remove_child(_panel)
		_panel.queue_free()
	_panel = PanelContainer.new()
	_panel.theme = UiTheme.create()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.CREAM, 0.92), 14, 2, 10))
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -300.0
	_panel.offset_right = -10.0
	_panel.offset_top = 10.0
	_panel.offset_bottom = -10.0
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 5)
	scroll.add_child(column)
	column.add_child(UiTheme.label("Modo foto", 20))
	_button(column, "Tirar foto (P)", "shoot", shoot)
	var row := HBoxContainer.new()
	column.add_child(row)
	_button(row, "Galeria", "gallery", func() -> void: _gallery.open(true))
	_button(row, "Sair (Esc)", "photo_exit", exit)
	var ranges: Dictionary = rules()["ranges"]
	_slider(column, "Inclinar", ranges["roll"], roll, func(v: float) -> void:
		roll = v
		_apply())
	_slider(column, "Lente", ranges["fov"], fov, func(v: float) -> void:
		fov = v
		_apply())
	_slider(column, "Hora", ranges["hour"], clampf(fposmod(SimWorld.sim.minute, 1440.0) / 60.0, 6.0, 23.0), set_hour)
	var weathers: Array = rules()["weathers"]
	_choice(column, "Clima", weathers.map(func(w: Dictionary) -> String: return str(w["name"])),
			maxi(weathers.map(func(w: Dictionary) -> String: return str(w["id"])).find(weather()), 0),
			func(i: int) -> void: set_weather(str((weathers[i] as Dictionary)["id"])))
	_choice(column, "Filtro", rules()["filters"] as Array, 0, _set_filter)
	var caption := LineEdit.new()
	caption.name = "caption"
	caption.placeholder_text = "Legenda da instantânea"
	caption.max_length = int(rules()["caption_limit"])
	_choice(column, "Moldura", rules()["frames"] as Array, 0, func(i: int) -> void: set_frame(i, caption.text))
	caption.text_changed.connect(func(text: String) -> void: set_frame(_frame.frame, text))
	column.add_child(caption)
	_check(column, "Desfocar o fundo", func(on: bool) -> void:
		blur = on
		_apply())
	_check(column, "Grade de terços", func(on: bool) -> void:
		_grid.grid = on
		_redraw())
	_check(column, "Esconder paredes", func(on: bool) -> void: hide_walls = on)
	_poses = VBoxContainer.new()
	column.add_child(_poses)
	_fill_poses()
	var hint: Label = UiTheme.label("WASD anda, Q e E giram, R e V sobem e descem.\nBotão direito olha em volta, rodinha aproxima.", 10)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 250
	column.add_child(hint)


func _fill_poses() -> void:
	if _poses == null:
		return
	for child: Node in _poses.get_children():
		_poses.remove_child(child)
		child.queue_free()
	var who: ResidentState = SimWorld.sim.residents.get(picked_uid)
	if picked_uid == 0:
		_poses.add_child(UiTheme.label("Cliquem em alguém para escolher a pose.", 11, UiTheme.WINE))
		return
	_poses.add_child(UiTheme.label("Pose de %s" % who.name if who != null else "Bichinho", 15, UiTheme.WINE))
	if who != null:
		var flow := HFlowContainer.new()
		_poses.add_child(flow)
		for item: Variant in rules()["poses"] as Array:
			var data: Dictionary = item
			_button(flow, str(data["name"]), "pose_" + str(data["id"]), pose.bind(str(data["id"])))
	_button(_poses, "Olhar para a câmera", "face_camera", face_camera)
	_slider(_poses, "Girar", [-180.0, 180.0], 0.0, func(v: float) -> void:
		if _view_of(picked_uid) != null:
			_view_of(picked_uid).turn_to(deg_to_rad(v))
		elif picked_uid < 0 and instance_from_id(-picked_uid) != null:
			(instance_from_id(-picked_uid) as PetView).rotation.y = deg_to_rad(v))


func _button(parent: Control, text: String, id: String, action: Callable) -> void:
	var button: Button = UiTheme.button(text)
	button.name = id
	button.add_theme_font_size_override("font_size", 12)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: action.call_deferred())
	parent.add_child(button)


func _slider(parent: Control, label: String, range_: Array, value: float, changed: Callable) -> void:
	parent.add_child(UiTheme.label(label, 11))
	var slider := HSlider.new()
	slider.min_value = float(range_[0])
	slider.max_value = float(range_[1])
	slider.step = 0.5
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(changed)
	parent.add_child(slider)


func _choice(parent: Control, label: String, options: Array, selected: int, changed: Callable) -> void:
	parent.add_child(UiTheme.label(label, 11))
	var choice := OptionButton.new()
	for option: Variant in options:
		choice.add_item(str(option))
	choice.selected = selected
	choice.focus_mode = Control.FOCUS_NONE
	choice.item_selected.connect(changed)
	parent.add_child(choice)


func _check(parent: Control, label: String, changed: Callable) -> void:
	var check := CheckBox.new()
	check.text = label
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(changed)
	parent.add_child(check)
