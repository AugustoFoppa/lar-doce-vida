extends Node3D
## Bootstrap do lote ao vivo: luz, lote, moradores, câmera, HUD e cliques.

const CLICK_TOLERANCE := 6.0  ## pixels

var lot_view := LotView.new()
var camera := DollhouseCamera.new()
var actors := Node3D.new()
var people := Node3D.new()
var hud := LiveHud.new()
var editor := EditController.new()
var menu := GameMenu.new()
var creator := CharacterCreator.new()
var house_chooser := HouseChooser.new()
var map := NeighborhoodMap.new()
var travel_screen := TravelScreen.new()
var tutorial := Tutorial.new()
var help := HelpScreen.new()
var picker := ChallengePicker.new()
var photo := PhotoMode.new()
var gallery := PhotoGallery.new()
## Desafio escolhido no "Novo jogo" ("" = jogo livre).
var _challenge: String = ""
## Casa pronta de uma obra, esperando a família.
var _built_lot: Dictionary = {}
var dedication := DedicationScreen.new()
var day_night := DayNight.new()
var weather_fx := WeatherFx.new()
var _party_framed: bool = false
var _sun: DirectionalLight3D
var _environment: Environment

var _views: Dictionary[int, ResidentView] = {}
var _pet_views: Dictionary[int, PetView] = {}
var _ghost: CharacterRig
var _options: LaunchOptions
var _press := Vector2(-1000, -1000)
var _target_uid: int = 0
var _target_cell := Vector2i.ZERO
var _live_speed: int = 1
var _was_live: bool = true
var _thumbnail: Image
var _speed_before_map: int = 1
var _selected_level: int = -1  ## andar do morador selecionado, para a câmera seguir

var food_layer := FoodLayer.new()
var broken_marks := BrokenMarks.new()


func _ready() -> void:
	# O fechamento passa por AudioManager.quit_game (solta os sons antes).
	if get_tree().current_scene == self:
		get_tree().auto_accept_quit = false
	_options = LaunchOptions.parse(OS.get_cmdline_user_args())
	_add_lighting()
	add_child(lot_view)
	add_child(people)
	add_child(weather_fx)
	add_child(camera)
	add_child(actors)
	add_child(hud)
	editor.camera = camera
	editor.lot_view = lot_view
	editor.hud = hud
	add_child(editor)
	editor.setup()
	GameState.set_mode(GameState.Mode.LIVE)
	EventBus.mode_changed.connect(_on_mode_changed)
	hud.pie.chosen.connect(_on_menu_chosen)
	add_child(menu)
	_connect_menu()
	add_child(creator)
	add_child(house_chooser)
	add_child(picker)
	_connect_new_game()
	add_child(photo)
	add_child(gallery)
	photo.setup(self, gallery)
	hud.top_bar.photo_requested.connect(photo.enter)
	menu.gallery_requested.connect(func() -> void: gallery.open(not menu.is_title()))
	EventBus.world_loaded.connect(photo.exit)
	hud.pet_popup.confirmed.connect(func(spec: Dictionary) -> void:
		SimWorld.sim.pets.request_adoption(GameState.selected_uid, _target_uid, spec))
	_connect_map()
	add_child(tutorial)
	tutorial.camera = camera
	tutorial.hud = hud
	menu.tutorial_requested.connect(tutorial.start)
	add_child(help)
	hud.top_bar.help_requested.connect(help.toggle)
	menu.help_requested.connect(help.open)
	menu.legacy_requested.connect(func() -> void:
		GameState.set_mode(GameState.Mode.LIVE)
		hud.legacy_panel.open_book())
	add_child(dedication)
	menu.dedication_requested.connect(dedication.open.bind(""))
	dedication.finished.connect(func() -> void:
		if not menu.is_open():
			menu.open_title())
	EventBus.game_saved.connect(_on_game_saved)
	day_night.sun = _sun
	day_night.environment = _environment
	day_night.lot_view = lot_view
	day_night.setup_sky()
	add_child(day_night)
	Settings.changed.connect(_apply_options)
	_apply_options()
	SaveManager.view_provider = _view_state
	EventBus.world_loaded.connect(_rebuild)
	EventBus.level_up.connect(_celebrate)
	_rebuild()
	# Um pouco abaixo da casa: a barra do HUD cobre o rodapé da tela.
	camera.frame(Vector3(10.5, 0, 8.9), 15.5, 25.0)
	Scenarios.apply(_options.scenario, self)
	if not is_nan(_options.hour):
		SimWorld.sim.minute = int(_options.hour * 60.0)
		GameClock.clock.reset(SimWorld.sim.minute)
	if not is_nan(_options.yaw) or not is_nan(_options.zoom):
		camera.frame(camera.target,
				camera.distance if is_nan(_options.zoom) else _options.zoom,
				camera.yaw_degrees if is_nan(_options.yaw) else _options.yaw)
	if not _options.screenshot_path.is_empty():
		var taker := ScreenshotTaker.new()
		taker.path = _options.screenshot_path
		taker.frames = _options.frames
		add_child(taker)
	# Jogo normal: começa no menu inicial (testes e cenários pulam).
	elif get_tree().current_scene == self and _options.scenario == "default":
		dedication.open()
	add_child(food_layer)
	add_child(broken_marks)


## O salvamento automático avisa baixinho e guarda uma miniatura.
func _on_game_saved(slot: String) -> void:
	if slot != SaveStore.AUTO_SLOT or menu.is_open():
		return
	hud.show_saved()
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	SaveManager.store.write_thumbnail(slot, image)


func _exit_tree() -> void:
	SaveManager.view_provider = Callable()
	SaveManager.autosave_enabled = false


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	if SaveManager.autosave_enabled:
		SaveManager.autosave()
	if get_tree().current_scene == self:
		AudioManager.quit_game()


func _connect_menu() -> void:
	hud.menu_requested.connect(open_pause_menu)
	menu.opened.connect(func() -> void:
		hud.pie.close()
		camera.process_mode = Node.PROCESS_MODE_DISABLED)
	menu.closed.connect(func() -> void: camera.process_mode = Node.PROCESS_MODE_INHERIT)
	menu.new_game_requested.connect(func() -> void:
		menu.close(false)
		GameState.set_mode(GameState.Mode.LIVE)
		GameClock.set_speed(0)
		picker.open(ContentDB.library)
		_set_setup(true))
	menu.title_changed.connect(func(on: bool) -> void:
		hud.visible = not on
		GameState.at_title = on)
	menu.leaving_game.connect(func() -> void:
		if SaveManager.autosave_enabled:
			SaveManager.autosave()
			SaveManager.autosave_enabled = false)
	menu.load_requested.connect(load_slot)
	menu.save_requested.connect(save_slot)
	menu.quit_requested.connect(func() -> void:
		if SaveManager.autosave_enabled:
			SaveManager.autosave()
		AudioManager.quit_game())


func _connect_map() -> void:
	add_child(map)
	add_child(travel_screen)
	EventBus.map_requested.connect(open_map)
	EventBus.go_home_requested.connect(go_home)
	map.closed.connect(func() -> void:
		GameClock.set_speed(_speed_before_map)
		hud.visible = true
		camera.process_mode = Node.PROCESS_MODE_INHERIT)
	map.travel_requested.connect(travel_to)
	map.move_requested.connect(move_to)


func open_map() -> void:
	if map.visible or menu.is_open() or creator.visible or picker.visible or house_chooser.visible:
		return
	GameState.set_mode(GameState.Mode.LIVE)
	_speed_before_map = GameClock.speed_index
	GameClock.set_speed(0)
	hud.pie.close()
	hud.visible = false
	camera.process_mode = Node.PROCESS_MODE_DISABLED
	map.open(SimWorld.sim.town)


## Viaja (30 minutos de jogo passam) e mostra a tela de viagem.
func travel_to(uids: Array, slot: String) -> void:
	var reason: String = SimWorld.sim.town.travel_refusal(uids, slot)
	if not reason.is_empty():
		hud.toast(reason + ".")
		return
	map.close()
	GameState.set_mode(GameState.Mode.LIVE)
	SimWorld.sim.town.travel(uids, slot)
	for i: int in int(SimWorld.sim.town.rules().get("travel_minutes", 30)):
		GameClock.step_minute()
	_after_moving()
	_show_trip_screen()


func go_home() -> void:
	var town: Neighborhood = SimWorld.sim.town
	travel_to(town.travelers_available().map(func(who: ResidentState) -> int: return who.uid), town.home_id)


func move_to(slot: String) -> void:
	var reason: String = SimWorld.sim.town.move(slot)
	if not reason.is_empty():
		hud.toast(reason + ".")
		return
	map.close()
	_after_moving()
	_show_trip_screen()


func _show_trip_screen() -> void:
	var phrases: Array = SimWorld.sim.town.rules().get("travel_phrases", [""])
	travel_screen.show_trip(str(phrases[randi() % phrases.size()]))


func _after_moving() -> void:
	_rebuild()
	frame_lot()
	for who: ResidentState in SimWorld.sim.household_members():
		if who.uid == GameState.selected_uid and who.off_lot.is_empty():
			return
	for who: ResidentState in SimWorld.sim.household_members():
		if who.off_lot.is_empty():
			GameState.select(who.uid)
			return


## Enquadra a construção do lote (ou o meio do terreno).
func frame_lot() -> void:
	var lot: LotState = SimWorld.active_lot
	camera.bounds = Rect2(Vector2.ZERO, Vector2(lot.grid.size))
	var area := Rect2(Vector2(lot.grid.size) * 0.5, Vector2.ZERO)
	var first: bool = true
	for edge: Vector3i in lot.walls:
		if first:
			area = Rect2(LotEdges.center(edge), Vector2.ZERO)
			first = false
		area = area.expand(LotEdges.center(edge))
	var center: Vector2 = area.get_center()
	camera.frame(Vector3(center.x, 0, center.y + 1.4), clampf(maxf(area.size.x, area.size.y) * 1.55, 15.5, 24.0), 25.0)


## Novo jogo: criar a família → escolher a casa → jogar.
func _connect_new_game() -> void:
	creator.cancelled.connect(func() -> void:
		if creator.editing == 0:
			_set_setup(false)
			menu.open_title())
	menu.new_game_requested.connect(func() -> void: _built_lot = {})
	picker.cancelled.connect(func() -> void:
		_set_setup(false)
		menu.open_title())
	picker.chosen.connect(choose_challenge)
	creator.rule_check = func(spec: Dictionary) -> String:
		return ChallengeService.household_refusal(ContentDB.library.challenges.get(_challenge, {}), spec)
	creator.confirmed.connect(func(spec: Dictionary) -> void:
		var plan: Dictionary = ContentDB.library.challenges.get(_challenge, {})
		var fixed: String = str((plan.get("start", {}) as Dictionary).get("lot", ""))
		if not _built_lot.is_empty():
			var home: Dictionary = spec.duplicate(true)
			home["lot_data"] = _built_lot
			start_game(str(_built_lot["id"]), home)
		elif fixed.is_empty():
			house_chooser.open(ContentDB.library, spec)
		else:
			start_game(fixed))
	hud.challenge_panel.move_in_requested.connect(move_family_in)
	house_chooser.cancelled.connect(creator.reopen)
	house_chooser.chosen.connect(start_game)
	EventBus.look_requested.connect(edit_look)
	creator.edited.connect(finish_look)
	creator.cancelled.connect(func() -> void:
			if creator.editing != 0:
				_resume())


## Depois da obra: criar uma família para morar na casa (partida nova).
func move_family_in() -> void:
	_built_lot = SimWorld.sim.lot.to_dict()
	_challenge = ""
	GameState.set_mode(GameState.Mode.LIVE)
	_set_setup(true)
	creator.open(ContentDB.library, randi())


## Depois de escolher como jogar: criar a família.
func choose_challenge(id: String) -> void:
	_challenge = id
	if str((ContentDB.library.challenges.get(id, {}) as Dictionary).get("kind", "")) == "build":
		start_work(id)
		return
	_set_setup(true)
	creator.open(ContentDB.library, randi())


## Obra: sem família, direto no modo construção com o relógio parado.
func start_work(id: String) -> void:
	SaveManager.new_game(randi(), "", {}, id)
	SaveManager.autosave_enabled = true
	_set_setup(false)
	frame_lot()
	GameState.select(0)
	GameState.set_mode(GameState.Mode.BUILD)
	hud.challenge_panel.open()


## Espelho ou guarda-roupa: pausa e abre o editor de aparência.
func edit_look(uid: int) -> void:
	var who: ResidentState = SimWorld.sim.residents.get(uid)
	if who == null or menu.is_open() or creator.visible or map.visible:
		return
	_speed_before_map = GameClock.speed_index
	GameClock.set_speed(0)
	hud.pie.close()
	_set_setup(true)
	creator.open_edit(ContentDB.library, who)


func finish_look(uid: int, appearance: Dictionary) -> void:
	SimWorld.sim.set_look(uid, appearance)
	_resume()


func _resume() -> void:
	_set_setup(false)
	GameClock.set_speed(_speed_before_map)


## O criador cobre o jogo: sem HUD nem câmera por baixo.
func _set_setup(on: bool) -> void:
	hud.visible = not on
	camera.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func start_game(lot_id: String, spec: Dictionary = {}) -> void:
	SaveManager.new_game(randi(), lot_id, creator.draft.spec if spec.is_empty() else spec, _challenge)
	_built_lot = {}
	SaveManager.autosave_enabled = true
	_set_setup(false)
	frame_lot()
	var members: Array[ResidentState] = SimWorld.sim.household_members()
	GameState.select(members[0].uid)
	apply_game_defaults(SimWorld.sim)
	if not bool(Settings.get_value("game", "tutorial_done", false)):
		tutorial.start()
	if SimWorld.sim.challenge.active():
		hud.challenge_panel.open()
		hud.toast("Desafio começado! Aperte 1 para o tempo andar.")
	elif SimWorld.sim.lot.objects.is_empty():
		GameState.set_mode(GameState.Mode.BUILD)
		hud.toast("Terreno vazio: levante as paredes, depois aperte F2 para comprar móveis.")
	else:
		hud.toast("A casa é de vocês! Aperte 1 para o tempo começar.")


## Preferências das opções que valem para uma partida nova.
static func apply_game_defaults(sim: WorldSim) -> void:
	sim.autonomy_level = clampi(int(Settings.get_value("game", "autonomy", sim.autonomy_level)), 0, 2) as WorldSim.Autonomy
	sim.life.aging = bool(Settings.get_value("game", "aging", sim.life.aging))
	sim.life.death = bool(Settings.get_value("game", "death", sim.life.death))
	sim.climate.season_length = int(Settings.get_value("game", "season_length", sim.climate.season_length))
	sim.climate.locked = str(Settings.get_value("game", "season_lock", sim.climate.locked))


func _apply_options() -> void:
	camera.speed = float(Settings.get_value("game", "camera_speed", 1.0))
	var shadows: String = str(Settings.get_value("display", "shadows", "high"))
	_sun.shadow_enabled = shadows != "off"
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if shadows == "low" \
			else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_environment.ssao_enabled = shadows == "high" and Settings.pretty()
	_environment.glow_enabled = Settings.pretty()
	weather_fx.visible = Settings.pretty()


## A miniatura é tirada antes de o menu cobrir a tela.
func open_pause_menu() -> void:
	GameState.set_mode(GameState.Mode.LIVE)
	_thumbnail = await _capture_thumbnail()
	menu.open_pause()


func save_slot(slot: String) -> void:
	# A velocidade é a de antes do menu.
	var error: Error = SaveManager.save_slot(slot)
	if error == OK and _thumbnail != null:
		SaveManager.store.write_thumbnail(slot, _thumbnail)
	if error != OK:
		menu.show_message("Não consegui salvar (erro %d)." % error)
		return
	menu.close()
	hud.toast("Jogo salvo.")


func load_slot(slot: String) -> void:
	GameState.set_mode(GameState.Mode.LIVE)
	var message: String = SaveManager.load_slot(slot)
	if not message.is_empty():
		if menu.is_open():
			menu.show_message(message)
		else:
			hud.toast(message)
		return
	menu.close(false)
	SaveManager.autosave_enabled = true
	hud.toast("Jogo carregado.")


func _capture_thumbnail() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	hud.visible = false
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	hud.visible = true
	image.resize(320, 180, Image.INTERPOLATE_LANCZOS)
	return image


func _view_state() -> Dictionary:
	return {
		"selected": GameState.selected_uid, "wall_mode": GameState.wall_mode,
		"target": [camera.target.x, camera.target.z], "yaw": camera.yaw_degrees, "distance": camera.distance,
	}


func _restore_view() -> void:
	var view: Dictionary = SaveManager.loaded_view
	var target: Variant = view.get("target")
	if target is Array and (target as Array).size() == 2:
		camera.frame(Vector3(float(target[0]), 0, float(target[1])),
				float(view.get("distance", camera.distance)), float(view.get("yaw", camera.yaw_degrees)))
		GameState.select(int(view.get("selected", 0)))
		GameState.wall_mode = clampi(int(view.get("wall_mode", 1)), 0, 2) as GameState.Walls
	SaveManager.loaded_view = {}


func _rebuild() -> void:
	var lot: LotState = SimWorld.active_lot
	_apply_season()
	lot_view.build(lot, ContentDB.library)
	camera.bounds = Rect2(Vector2.ZERO, Vector2(lot.grid.size))
	for child: Node in people.get_children():
		child.queue_free()
	_views.clear()
	_pet_views.clear()
	hud.pie.close()
	hud.pet_popup.visible = false
	hud.recipe_popup.visible = false
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	GameState.view_level = 0
	_selected_level = -1
	_restore_view()
	var members: Array[ResidentState] = SimWorld.sim.household_members()
	if not members.any(func(who: ResidentState) -> bool: return who.uid == GameState.selected_uid):
		GameState.select(members[0].uid if not members.is_empty() else 0)


## Comprar e construir pausam o jogo; voltar retoma a velocidade anterior.
func _on_mode_changed(mode: int) -> void:
	hud.pie.close()
	var live: bool = mode == GameState.Mode.LIVE
	if _was_live and not live:
		_live_speed = GameClock.speed_index
		GameClock.set_speed(0)
	elif live and not _was_live:
		GameClock.set_speed(_live_speed)
	_was_live = live


func _process(delta: float) -> void:
	# Obra sem moradores: o relógio não anda.
	if GameClock.speed_index != 0 and SimWorld.sim.challenge.kind() == "build" and SimWorld.sim.household_members().is_empty():
		GameClock.set_speed(0)
	_frame_party()
	broken_marks.sync(SimWorld.sim, delta)
	var lot: LotState = SimWorld.active_lot
	if _apply_season() or lot_view.built_lot != lot or lot_view.built_revision != lot.revision:
		lot_view.build(lot, ContentDB.library)
	var climate: Climate = SimWorld.sim.climate
	var sky: String = climate.sky()
	var shown: String = photo.weather() if photo.active else sky
	weather_fx.show_weather(shown if shown in ["rain", "snow"] else ("leaves" if climate.season() == "autumn" else ""),
			lot, SimWorld.sim.rooms())
	_follow_level(lot)
	var walls: Dictionary[Vector3i, bool] = lowered_walls()
	if photo.active and photo.hide_walls:
		for edge: Vector3i in lot.walls:
			walls[edge] = true
	lot_view.show_walls(walls)
	for uid: int in _views.keys():
		if not SimWorld.sim.residents.has(uid):
			_views[uid].queue_free()
			_views.erase(uid)
	# Quem estava selecionado pode ter partido.
	var home: Array[ResidentState] = SimWorld.sim.household_members()
	if not SimWorld.sim.residents.has(GameState.selected_uid) and not home.is_empty():
		GameState.select(home[0].uid)
	for resident: ResidentState in SimWorld.sim.residents.values():
		# Trocou de roupa: refaz o boneco.
		if _views.has(resident.uid) and _views[resident.uid].get_meta(&"top") != resident.appearance.top_color:
			_views[resident.uid].queue_free()
			_views.erase(resident.uid)
		if not _views.has(resident.uid):
			_views[resident.uid] = ResidentView.new(resident, _age_scale(resident.age))
			_views[resident.uid].set_meta(&"top", resident.appearance.top_color)
			people.add_child(_views[resident.uid])
		_views[resident.uid].grid = lot.grid
		_views[resident.uid].visible = resident.off_lot.is_empty() \
				and (lot.grid.level_of_point(resident.position) <= lot_view.level or lot_view.roof_visible)
		_views[resident.uid].sync(resident, ContentDB.library, GameClock.clock.fraction(),
				GameClock.speed_factor(), delta, resident.uid == GameState.selected_uid)
		if resident.age == "baby":
			_views[resident.uid].place_baby(SimWorld.sim.life.crib_of(resident.uid) != null, resident.facing)
		_views[resident.uid].show_cake(SimWorld.sim.minute < resident.party_until)
		var outside: bool = climate.resident_outdoor(resident)
		_views[resident.uid].set_weather_gear(outside and climate.season() == "winter", outside and sky == "rain")
	_update_pets(delta)
	_update_ghost(delta)
	var walkers: Array[Vector3] = []
	for view: ResidentView in _views.values():
		if view.visible:
			walkers.append(view.position)
	for view: PetView in _pet_views.values():
		if view.visible:
			walkers.append(view.position)
	lot_view.update_doors(walkers, delta)
	var busy: Dictionary[int, bool] = {}
	for resident: ResidentState in SimWorld.sim.residents.values():
		var action: SimAction = resident.current()
		if action != null and action.phase == SimAction.Phase.PERFORMING and action.target_uid != 0:
			busy[action.target_uid] = true
	lot_view.set_active_objects(busy)
	food_layer.update(SimWorld.sim, lot_view.level, lot_view.roof_visible)


## Festa na praça ou no café: a câmera vai junto, uma vez.
func _frame_party() -> void:
	var parties: PartyService = SimWorld.sim.parties
	var away: bool = parties.running() and str(parties.party["venue"]) != "home" and not SimWorld.sim.town.at_home()
	if away and not _party_framed:
		var state: ObjectState = SimWorld.active_lot.objects.get(int((parties.party["temp"] as Array).front()))
		if state != null:
			camera.bounds = Rect2(Vector2.ZERO, Vector2(SimWorld.active_lot.grid.size))
			camera.frame(Vector3(state.cell.x, 0, state.cell.y), 16.0, 25.0)
	_party_framed = away


## Passa a estação e a data do dia para o cenário; true se mudou.
func _apply_season() -> bool:
	var climate: Climate = SimWorld.sim.climate
	var season: String = climate.season()
	var holiday: String = str(climate.holiday(SimWorld.sim.day()).get("id", ""))
	if season == lot_view.season and holiday == lot_view.holiday:
		return false
	lot_view.season = season
	lot_view.holiday = holiday
	return true


func _update_pets(delta: float) -> void:
	var sim: WorldSim = SimWorld.sim
	var lot: LotState = sim.lot
	for uid: int in _pet_views.keys():
		if not sim.pets.pets.has(uid):
			_pet_views[uid].queue_free()
			_pet_views.erase(uid)
	for pet: PetState in sim.pets.pets.values():
		if not _pet_views.has(pet.uid):
			_pet_views[pet.uid] = PetView.new(pet)
			people.add_child(_pet_views[pet.uid])
		var view: PetView = _pet_views[pet.uid]
		view.grid = lot.grid
		view.visible = sim.town.at_home() and not pet.away \
				and (lot.grid.level_of_point(pet.position) <= lot_view.level or lot_view.roof_visible)
		view.sync(pet, sim, GameClock.clock.fraction(), GameClock.speed_factor(), delta)


## Mostra o andar escolhido (e o telhado, quando a câmera está longe). Se o
## morador selecionado muda de andar, a câmera vai junto.
func _follow_level(lot: LotState) -> void:
	var who: ResidentState = SimWorld.sim.residents.get(GameState.selected_uid)
	if who != null and who.off_lot.is_empty() and GameState.mode == GameState.Mode.LIVE:
		var level: int = lot.grid.level_of_point(who.position)
		if level != _selected_level:
			_selected_level = level
			GameState.view_level = level
	var far: float = float(ContentDB.config("config.build").get("roof_view_distance", 26))
	if GameState.mode != GameState.Mode.BUILD:
		GameState.show_roof = false
	lot_view.set_view(GameState.view_level, GameState.show_roof or (GameState.mode == GameState.Mode.LIVE and camera.distance >= far))
	camera.floor_height = lot_view.level * LotGrid.FLOOR_HEIGHT


## Um visitante translúcido que flutua pela sala de vez em quando.
func _update_ghost(delta: float) -> void:
	var data: Dictionary = SimWorld.sim.life.ghost
	if data.is_empty() or not SimWorld.sim.town.at_home():
		if _ghost != null:
			_ghost.queue_free()
			_ghost = null
		return
	if _ghost == null:
		var look: Dictionary = SimWorld.sim.life.memorial[int(data["index"])]["appearance"]
		_ghost = CharacterRig.new(CharacterAppearance.from_dict(look))
		_ghost.set_age("elder", 0.96)
		actors.add_child(_ghost)
		for mesh: Node in _ghost.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).transparency = 0.55
		var cell: Vector2i = SimWorld.sim.visitors.porch()
		_ghost.position = Vector3(cell.x + 0.5, 0, cell.y + 0.5)
	var t: float = Time.get_ticks_msec() * 0.001
	var center := Vector3(SimWorld.active_lot.grid.size.x * 0.5, 0.25 + sin(t * 2.0) * 0.1, SimWorld.active_lot.grid.size.y * 0.5)
	_ghost.position = _ghost.position.move_toward(center + Vector3(sin(t * 0.4) * 2.0, 0, cos(t * 0.4) * 1.5),
			delta * 0.8)
	_ghost.rotation.y += delta * 0.3


func _age_scale(age: String) -> float:
	var scales: Dictionary = ContentDB.config("config.creator").get("age_scale", {})
	return float(scales.get(age, 1.0))


## Paredes que descem agora, conforme o modo e a posição da câmera.
func lowered_walls() -> Dictionary[Vector3i, bool]:
	var result: Dictionary[Vector3i, bool] = {}
	if GameState.wall_mode == GameState.Walls.UP or lot_view.roof_visible:
		return result
	var yaw: float = camera.camera.rotation.y
	var view := Vector2(sin(yaw), cos(yaw))
	var rooms: RoomMap = SimWorld.sim.rooms()
	var focus := Vector2i(-1, -1)
	var resident: ResidentState = SimWorld.sim.residents.get(GameState.selected_uid)
	if resident != null and GameState.mode == GameState.Mode.LIVE:
		focus = WorldSim.cell_of(resident.position)
	for edge: Vector3i in SimWorld.active_lot.walls:
		if GameState.wall_mode == GameState.Walls.DOWN or Cutaway.is_lowered(edge, view, rooms, focus):
			result[edge] = true
	return result


func _unhandled_input(event: InputEvent) -> void:
	if menu.is_open() or creator.visible or picker.visible or house_chooser.visible or map.visible or travel_screen.visible \
			or help.visible or dedication.visible or photo.active or gallery.visible:
		return
	if event.is_action_pressed(&"photo_mode") and GameState.mode == GameState.Mode.LIVE:
		photo.enter()
		return
	if event.is_action_pressed(&"help"):
		help.toggle()
		return
	if event.is_action_pressed(&"open_map"):
		open_map()
		return
	if (event.is_action_pressed(&"mode_build") or event.is_action_pressed(&"mode_buy")) and not SimWorld.sim.town.at_home():
		hud.toast(LotEditor.AWAY + ".")
		return
	if event.is_action_pressed(&"floor_up") or event.is_action_pressed(&"floor_down"):
		GameState.view_level = 1 if event.is_action_pressed(&"floor_up") else 0
		editor.cancel()
		return
	if event.is_action_pressed(&"walls_up"):
		GameState.cycle_wall_mode(-1)
		return
	if event.is_action_pressed(&"walls_down"):
		GameState.cycle_wall_mode(1)
		return
	if event.is_action_pressed(&"mode_build"):
		GameState.set_mode(GameState.Mode.BUILD)
		return
	if event.is_action_pressed(&"mode_live"):
		GameState.set_mode(GameState.Mode.LIVE)
		return
	if event.is_action_pressed(&"mode_buy"):
		GameState.set_mode(GameState.Mode.BUY)
		return
	if GameState.mode != GameState.Mode.LIVE and editor.handle(event):
		get_viewport().set_input_as_handled()
		return
	var button := event as InputEventMouseButton
	if GameState.mode != GameState.Mode.LIVE:
		button = null
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_press = button.position
		elif button.position.distance_to(_press) <= CLICK_TOLERANCE:
			click(button.position)
	elif event.is_action_pressed(&"close_menu"):
		if hud.pie.visible:
			hud.pie.close()
		else:
			open_pause_menu()
	elif event.is_action_pressed(&"next_resident"):
		var ids: Array = SimWorld.sim.household_members().map(func(who: ResidentState) -> int: return who.uid)
		if ids.is_empty():
			return
		GameState.select(ids[(ids.find(GameState.selected_uid) + 1) % ids.size()])
		_center_selected()
	elif event.is_action_pressed(&"center_resident"):
		_center_selected()
	elif event.is_action_pressed(&"quick_save"):
		quick_save()
	elif event.is_action_pressed(&"quick_load"):
		var saves: Array[Dictionary] = SaveManager.store.list()
		var slot: String = SaveManager.current_slot
		if slot.is_empty() and not saves.is_empty():
			slot = str(saves[0]["slot"])
		if slot.is_empty():
			hud.toast("Ainda não há jogo salvo.")
		else:
			load_slot(slot)


## F5: salva no espaço em uso; sem um, no primeiro livre (ou abre a escolha).
func quick_save() -> void:
	_thumbnail = await _capture_thumbnail()
	var slot: String = SaveManager.current_slot
	if slot.is_empty():
		slot = SaveManager.store.free_slot()
	if slot.is_empty():
		menu.open_save()
		return
	save_slot(slot)


## Clique em si mesmo: parar; em outro: o que dizer a ele.
func _open_person_menu(screen: Vector2, uid: int) -> void:
	var sim: WorldSim = SimWorld.sim
	var selected: int = GameState.selected_uid
	var other: ResidentState = sim.residents[uid]
	var options: Array[Dictionary] = []
	if uid == selected:
		options.append({"id": "cancel_all", "label": "Parar tudo", "enabled": true, "reason": ""})
		hud.pie.open(screen, other.name, options)
		return
	_target_uid = uid
	if other.visit == "":
		options.append({"id": "control", "label": "Controlar " + other.name, "enabled": true, "reason": ""})
	elif other.visit == ResidentState.VISIT_INSIDE:
		options.append({"id": "dismiss", "label": "Pedir para ir embora", "enabled": true, "reason": ""})
	options.append_array(sim.menu_for(selected, uid))
	hud.pie.open(screen, "%s — %s" % [other.name, sim.social.badge(selected, uid)], options)


## Confete sobre quem subiu de nível.
func _celebrate(uid: int, _skill: String) -> void:
	var view: ResidentView = _views.get(uid)
	if view == null or not view.visible or Settings.reduce_motion():
		return
	var confetti := Confetti.new()
	confetti.position = view.position + Vector3(0, 2.0, 0)
	actors.add_child(confetti)


## Abre o menu do que estiver sob o ponto da tela.
func click(screen: Vector2) -> void:
	var views: Array[ResidentView] = []
	views.assign(_views.values().filter(func(v: ResidentView) -> bool: return v.visible))
	var pets: Array[PetView] = []
	pets.assign(_pet_views.values().filter(func(v: PetView) -> bool: return v.visible))
	var hit: Dictionary = Picker.pick(camera.camera, screen, lot_view, views, SimWorld.active_lot, pets)
	if hit.is_empty():
		return
	var selected: int = GameState.selected_uid
	_target_uid = 0
	match str(hit["type"]):
		"resident":
			_open_person_menu(screen, int(hit["uid"]))
		"pet":
			_target_uid = int(hit["uid"])
			var pet: PetState = SimWorld.sim.pets.pets[_target_uid]
			hud.pie.open(screen, pet.name, SimWorld.sim.menu_for(selected, _target_uid))
		"object":
			_target_uid = int(hit["uid"])
			var def: ObjectDef = ContentDB.object(SimWorld.active_lot.objects[_target_uid].def_id)
			var options: Array[Dictionary] = SimWorld.sim.menu_for(selected, _target_uid)
			if "phone" in def.tags:
				options.append({"id": "open_map", "label": "Sair para passear…", "enabled": true, "reason": ""})
				if SimWorld.sim.town.at_home():
					options.append({"id": "adopt_pet", "label": "Adotar um bichinho…", "enabled": true, "reason": ""})
					options.append({"id": "throw_party", "label": "Organizar um evento…", "enabled": true, "reason": ""})
			if options.is_empty():
				options = [{"id": "", "label": "Só enfeite", "enabled": false, "reason": "nada a fazer aqui"}]
			hud.pie.open(screen, def.display_name, options)
		"floor":
			_target_cell = hit["cell"]
			if SimWorld.sim.path_grid.is_walkable(_target_cell):
				var ground: Array[Dictionary] = SimWorld.sim.menu_for(selected, 0)
				ground.append_array(SimWorld.sim.weather_options(selected, _target_cell))
				hud.pie.open(screen, "Chão", ground)


func _on_menu_chosen(id: String) -> void:
	var resident: ResidentState = SimWorld.sim.residents.get(GameState.selected_uid)
	if resident == null:
		return
	if id != FoodService.COOK:
		tutorial.did("action")
	if id == "open_map":
		open_map()
		return
	if id == "adopt_pet":
		hud.pet_popup.open()
		return
	if id == FoodService.COOK:
		tutorial.did("action")
		hud.recipe_popup.open(resident.uid, _target_uid)
		return
	if id == "throw_party":
		hud.party_form.open(resident.uid)
		return
	if id == "control":
		GameState.select(_target_uid)
		_center_selected()
		return
	if id == "dismiss":
		SimWorld.sim.visitors.leave(_target_uid)
		return
	if id == "cancel_all":
		for action: SimAction in resident.queue.duplicate():
			SimWorld.sim.cancel(resident.uid, action.uid)
		return
	SimWorld.sim.order(resident.uid, id, _target_uid, _target_cell)


func _center_selected() -> void:
	var resident: ResidentState = SimWorld.sim.residents.get(GameState.selected_uid)
	if resident != null:
		var at: Vector3 = SimWorld.active_lot.grid.flat_to_view(Vector3(resident.position.x, 0, resident.position.y))
		camera.target = Vector3(at.x, 0, at.z)
		_selected_level = -1
		camera.pan(Vector2.ZERO, 0.0)


func _add_lighting() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#bfe0f2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8dcef")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var art: Dictionary = ContentDB.config("config.art")
	environment.adjustment_enabled = true
	environment.adjustment_saturation = float(art.get("saturation", 1.0))
	environment.adjustment_contrast = float(art.get("contrast", 1.0))
	environment.ssao_enabled = true
	environment.tonemap_exposure = float(art.get("exposure", 1.0))
	environment.ssao_radius = 0.6
	environment.ssao_intensity = 2.2
	environment.glow_enabled = true
	environment.glow_intensity = 0.4
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.0
	# Névoa leve só ao longe: o bairro some suave no horizonte.
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 26.0
	environment.fog_depth_end = 90.0
	environment.fog_sky_affect = 0.0
	_environment = environment
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.6
	sun.shadow_opacity = float(art.get("shadow_opacity", 1.0))
	sun.light_angular_distance = 0.0
	add_child(sun)
	_sun = sun
	# Luz de preenchimento do lado da câmera: rostos na contraluz não somem.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 45, 0)
	fill.light_specular = 0.0
	add_child(fill)
	day_night.fill = fill
