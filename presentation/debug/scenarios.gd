class_name Scenarios
extends RefCounted
## Cenas de demonstração para testar e capturar (--scenario=nome).
##   default     o jogo normal
##   animations  as animações lado a lado
##   characters  variações de aparência
##   home        personagens de vitrine usando os móveis
##   menu        fila cheia e menu radial aberto na geladeira
##   autonomy    cinco moradores vivendo sozinhos
##   night       madrugada: morador dormindo
##   failures    desmaio e acidente

const NAMES: Array[String] = ["default", "buy", "build", "paint", "walls", "title", "pause", "load", "animations", "characters", "home", "menu", "autonomy", "night", "failures", "talk", "doorbell", "creator", "creator_hair", "creator_clothes", "creator_traits",
		"creator_family", "creator_face", "houses", "empty_lot",
		"profile", "skills", "career", "bills", "school",
		"ages", "baby", "love", "ghost", "life", "birthday", "map", "park", "cafe", "neighbor", "floors", "upstairs", "roof", "shop_colors", "roof_tool", "dishes", "table", "recipes", "options", "tutorial", "faces", "evening", "thought",
		"photo", "photo_shot", "gallery", "legacy", "legacy_relic", "story", "diary", "fixer", "delivery", "challenges", "camp", "challenge", "gigs", "dedication", "help", "ui130", "library", "gym", "fair", "lake", "album", "junina",
		"pets", "pets_close", "pet_adopt", "creator_pets",
		"spring", "summer", "autumn", "winter", "rain", "snow", "lights", "forecast",
		"party_form", "party", "party_park", "wedding", "party_end", "showcase", "showcase_close", "exterior",
		"casa_small", "casa_medium", "casa_studio", "casa_pool", "casa_family", "casa_jasmine", "casa_sunflower", "rooms", "swim",
		"sheet_hair", "creator_face", "creator_outfits", "look_edit", "sheet_faces", "sheet_clothes", "sheet_back", "sheet_poses", "sheet_extras"]
const LABELS: Dictionary[StringName, String] = {
	&"idle": "parado", &"walk": "andando", &"sit": "sentado",
	&"sleep": "dormindo", &"eat": "comendo", &"use": "usando",
	&"snack": "lanchando", &"talk": "conversando", &"phone": "ao telefone", &"wash": "banho", &"jump": "pulando", &"dance": "dançando", &"cheer": "comemorando", &"celebrate": "comemorando", &"sad": "triste", &"cry": "chorando", &"angry": "bravo", &"wave": "acenando", &"clap": "palmas", &"hug": "abraço", &"laugh": "rindo", &"read": "lendo", &"cook": "cozinhando", &"paint": "pintando",
}


static func apply(name: String, main: Node3D) -> void:
	var root: Node3D = main.get("actors")
	var camera: DollhouseCamera = main.get("camera")
	if name in ["animations", "characters", "home"]:
		# Vitrines: sem os moradores de verdade.
		(main.get("people") as Node3D).visible = false
		(main.get("hud") as CanvasLayer).visible = false
	if name.begins_with("casa_"):
		_house(main, name.split("_"))
		return
	if name.begins_with("sheet_"):
		_sheet(main, name.trim_prefix("sheet_"))
		return
	match name:
		"rooms", "swim":
			_rooms(main, name == "swim")
		"catalog1", "catalog2", "shop_search":
			_catalog(main, name)
		"dishes":
			_dishes(main)
		"table":
			_table(main)
		"recipes":
			SimWorld.sim.household_members()[0].skills["skill.cooking"] = 100000.0
			var stove: int = SimWorld.active_lot.find_object("obj.stove.basic").uid
			(main.get("hud") as LiveHud).recipe_popup.open(SimWorld.sim.household_members()[0].uid, stove)
		"exterior":
			_exterior(main)
		"showcase", "showcase_close":
			_showcase(main, name == "showcase_close")
		"default":
			pass
		"animations":
			_animations(root, camera)
		"characters":
			_characters(root, camera)
		"home":
			_home(root, camera, SimWorld.active_lot)
		"buy":
			_buy(main)
		"build":
			_build(main)
		"paint":
			_build(main)
			(main.get("editor") as EditController).build.choose_tool(&"paint")
		"walls":
			_build(main)
			GameState.set_mode(GameState.Mode.LIVE)
			GameState.wall_mode = GameState.Walls.UP
		"title":
			(main.get("menu") as GameMenu).open_title()
		"pause":
			main.call("open_pause_menu")
		"load":
			_load(main)
		"menu":
			_menu(main)
		"autonomy":
			_autonomy()
		"night":
			_night()
		"failures":
			_failures()
		"talk":
			_talk(main)
		"profile":
			_progress(main, 0)
		"skills":
			_progress(main, 1)
		"career":
			_progress(main, 2)
		"bills":
			_progress(main, 3)
		"school":
			_progress(main, 2, 2)
		"life":
			_progress(main, 3)
			await main.get_tree().process_frame
			await main.get_tree().process_frame
			for node: Node in (main.get("hud") as LiveHud).progress.find_children("*", "ScrollContainer", true, false):
				(node as ScrollContainer).scroll_vertical = 1000
		"ages":
			_ages(main, root, camera)
		"baby":
			_baby_scene(main)
		"love":
			_love(main)
		"birthday":
			_birthday_scene(main)
		"floors", "upstairs", "roof", "shop_colors", "roof_tool":
			_sobrado(main, name)
		"map":
			main.call("open_map")
		"options":
			(main.get("menu") as GameMenu).open_pause()
			(main.get("menu") as GameMenu).open_options()
		"tutorial":
			(main.get("tutorial") as Tutorial).start()
		"faces":
			_faces(main)
		"evening":
			SimWorld.sim.minute = 21 * 60 + 30
			GameClock.clock.reset(SimWorld.sim.minute)
		"thought":
			var who: ResidentState = SimWorld.sim.household_members()[0]
			who.needs["need.hunger"] = 8.0
			SimWorld.sim.autonomy_level = WorldSim.Autonomy.OFF
			(main.get("camera") as DollhouseCamera).frame(Vector3(who.position.x, 0, who.position.y - 1.0), 10.0, 20.0)
		"pets", "pets_close":
			_pets(main, name == "pets_close")
		"pet_adopt":
			(main.get("hud") as LiveHud).pet_popup.open()
		"creator_face":
			_creator(main, 2)
		"creator_outfits":
			_creator(main, 4)
			var making: CharacterCreator = main.get("creator")
			making.occasion = "sleep"
			making.refresh()
		"look_edit":
			SimWorld.new_world(11)
			(main.get("hud") as CanvasLayer).visible = false
			(main.get("creator") as CharacterCreator).open_edit(ContentDB.library, SimWorld.sim.household_members()[0])
			(main.get("creator") as CharacterCreator).tab = 4
			(main.get("creator") as CharacterCreator).refresh()
		"creator_pets":
			_creator(main, 0)
			var creator: CharacterCreator = main.get("creator")
			creator.draft.add_pet("dog")
			creator.draft.add_pet("cat")
			creator.tab = 7
			creator.refresh()
		"spring", "summer", "autumn", "winter", "rain", "snow", "lights", "forecast":
			_season(main, name)
		"party_form", "party", "party_park", "wedding", "party_end":
			_party(main, name)
		"ui130":
			Settings.set_value("display", "ui_scale", 1.3)
			Settings.apply_display()
			(main.get("menu") as GameMenu).open_pause()
			(main.get("menu") as GameMenu).open_options()
		"dedication":
			(main.get("dedication") as DedicationScreen).open()
		"help":
			(main.get("help") as HelpScreen).open()
		"album":
			var sim: WorldSim = SimWorld.sim
			sim.village.add("col.shells", "Búzio")
			for item: String in sim.village.items_of("col.stickers").slice(0, 4):
				sim.village.add("col.stickers", item)
			(main.get("hud") as LiveHud).album.toggle()
		"junina":
			var day: int = 0
			while str(SimWorld.sim.climate.holiday(day).get("id", "")) != "junina" and day < 200:
				day += 1
			SimWorld.sim.minute = day * SimClock.MINUTES_PER_DAY + 19 * 60
			GameClock.clock.reset(SimWorld.sim.minute)
		"park", "cafe", "neighbor", "library", "gym", "fair", "lake":
			_visit(main, "lot." + name)
		"ghost":
			_ghost_scene(main)
		"doorbell":
			_doorbell()
		"creator":
			_creator(main, 0)
		"creator_hair":
			_creator(main, 3)
		"creator_clothes":
			_creator(main, 4)
		"creator_traits":
			_creator(main, 5)
		"creator_family":
			_creator(main, 6)
		"creator_face":
			_creator(main, 1)
			(main.get("creator") as CharacterCreator).preview.focus_face(true)
		"houses":
			var creator: CharacterCreator = main.get("creator")
			creator.open(ContentDB.library, 5)
			creator.draft.ready_made()
			creator.visible = false
			(main.get("hud") as CanvasLayer).visible = false
			(main.get("house_chooser") as HouseChooser).open(ContentDB.library, creator.draft.spec)
		"empty_lot":
			var creator: CharacterCreator = main.get("creator")
			creator.open(ContentDB.library, 5)
			creator.draft.ready_made()
			creator.visible = false
			main.call("start_game", "lot.empty")
		"challenges":
			(main.get("hud") as CanvasLayer).visible = false
			(main.get("picker") as ChallengePicker).open(ContentDB.library)
		"camp", "challenge", "gigs":
			_challenge(main, name)
		"fixer", "delivery":
			_work(main, name == "delivery")
		"story", "diary":
			_story(main, name == "diary")
		"legacy", "legacy_relic":
			_legacy(main, name == "legacy_relic")
		"photo", "photo_shot", "gallery":
			_photo(main, name)
		_:
			push_warning("Cenário desconhecido '%s'. Opções: %s" % [name, ", ".join(NAMES)])


static func _run(minutes: int) -> void:
	for i: int in minutes:
		GameClock.step_minute()


static func _buy(main: Node3D) -> void:
	SimWorld.new_world(11)
	GameState.set_mode(GameState.Mode.BUY)
	var editor: EditController = main.get("editor")
	editor.shop.show_tab_of(ContentDB.object("obj.plant.tall"))
	editor.start_placing("obj.plant.tall")
	var camera: Camera3D = (main.get("camera") as DollhouseCamera).camera
	await main.get_tree().process_frame
	editor.hover_at(camera.unproject_position(Vector3(10.5, 0, 8.5)))


## Um quarto novo ao lado da casa e a ferramenta de parede no meio de um arraste.
static func _build(main: Node3D) -> void:
	SimWorld.new_world(11)
	GameState.set_mode(GameState.Mode.BUILD)
	var editor: LotEditor = SimWorld.sim.editor
	editor.build_room(Vector2i(15, 6), Vector2i(19, 11), "floor.carpet")
	editor.add_opening(Vector3i(15, 9, 1), "opening.door_glass")
	editor.add_opening(Vector3i(16, 11, 0), "opening.window_large")
	editor.add_opening(Vector3i(17, 6, 0), "opening.window_small")
	editor.paint(editor.room_faces(Vector2i(16, 8)), "paint.flowers")
	editor.paint(editor.room_faces(Vector2i(9, 7)), "paint.sage")
	editor.buy("obj.painting", Vector2i(17, 6), 0)
	editor.buy("obj.painting", Vector2i(9, 3), 0)
	editor.buy("obj.lamp.floor", Vector2i(18, 7), 0)
	var controller: EditController = main.get("editor")
	controller.build.choose_tool(&"wall")
	controller.build.preview_drag(Vector2i(1, 4), Vector2i(1, 9))


## Alguns saves numa pasta à parte, para não mexer nos do jogador.
static func _load(main: Node3D) -> void:
	SaveManager.store = SaveStore.new("user://scenario_saves")
	var menu: GameMenu = main.get("menu")
	SimWorld.new_world(11)
	GameState.select(SimWorld.sim.residents.keys()[0])
	for slot: String in ["slot_1", "slot_2", SaveStore.AUTO_SLOT]:
		for i: int in 8:
			await main.get_tree().process_frame
		var thumbnail: Image = await main.call("_capture_thumbnail")
		SaveManager.save_slot(slot)
		SaveManager.store.write_thumbnail(slot, thumbnail)
		_run(400)
		SimWorld.sim.editor.buy("obj.plant.tall", Vector2i(10, 4) if slot == "slot_1" else Vector2i(9, 5), 0)
	FileAccess.open(SaveManager.store.path("slot_3"), FileAccess.WRITE).store_string("{ estragado")
	menu.open_title()
	menu.open_load()


static func _menu(main: Node3D) -> void:
	SimWorld.new_world(11)
	var sim: WorldSim = SimWorld.sim
	var uid: int = sim.residents.keys()[0]
	var who: ResidentState = sim.residents[uid]
	who.needs["need.hunger"] = 34.0
	who.needs["need.energy"] = 58.0
	who.needs["need.hygiene"] = 18.0
	who.needs["need.fun"] = 46.0
	sim.order(uid, "int.shower.take", sim.lot.find_object("obj.shower.basic").uid)
	sim.order(uid, "int.phone.call", sim.lot.find_object("obj.phone.table").uid)
	sim.order(uid, "int.tv.watch", sim.lot.find_object("obj.tv.basic").uid)
	_run(2)
	GameClock.set_speed(0)
	var fridge: ObjectState = sim.lot.find_object("obj.fridge.basic")
	var camera: Camera3D = (main.get("camera") as DollhouseCamera).camera
	# Espera a câmera existir na tela antes de projetar o ponto.
	await main.get_tree().process_frame
	main.call("click", camera.unproject_position(fridge.world_center() + Vector3(0, 1.0, 0)))


static func _autonomy() -> void:
	SimWorld.new_world(21)
	var sim: WorldSim = SimWorld.sim
	var cells: Array[Vector2i] = [Vector2i(8, 6), Vector2i(10, 7), Vector2i(7, 7), Vector2i(11, 5)]
	var names: Array[String] = ["Beto", "Nina", "Caio", "Duda"]
	for i: int in names.size():
		sim.add_resident(names[i], cells[i], sample_appearance(i + 1))
	var levels: Array[float] = [30.0, 45.0, 35.0, 50.0, 40.0]
	var needs: Array[String] = ["need.hunger", "need.fun", "need.social", "need.hygiene", "need.energy"]
	var index: int = 0
	for resident: ResidentState in sim.residents.values():
		resident.needs[needs[index % needs.size()]] = levels[index]
		index += 1
	_run(25)
	GameClock.set_speed(1)


static func _night() -> void:
	SimWorld.new_world(31)
	GameClock.clock.reset(22 * 60 + 30)
	SimWorld.sim.minute = GameClock.absolute_minute
	(SimWorld.sim.residents.values()[0] as ResidentState).needs["need.energy"] = 20.0
	_run(60)


static func _failures() -> void:
	SimWorld.new_world(41)
	var sim: WorldSim = SimWorld.sim
	var first: ResidentState = sim.residents.values()[0]
	var second: ResidentState = sim.add_resident("Beto", Vector2i(11, 7), sample_appearance(1))
	first.needs["need.energy"] = 0.0
	second.needs["need.bladder"] = 0.0
	_run(3)
	GameState.select(second.uid)


static func _photo(main: Node3D, name: String) -> void:
	SaveManager.new_game(7, "lot.starter", _family())
	var sim: WorldSim = SimWorld.sim
	sim.stories.frequency = "none"
	PhotoStore.folder = "user://fotos_teste"
	for old: String in PhotoStore.list():
		PhotoStore.remove(old)
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var photo: PhotoMode = main.get("photo")
	photo.enter()
	var people: Array[ResidentState] = sim.household_members()
	var views: Dictionary = main.get("_views")
	var center := Vector3(12.0, 0, 13.0)
	var poses: Array[String] = ["wave", "cheer", "floor"]
	for i: int in people.size():
		var view: ResidentView = views[people[i].uid]
		view.position = center + Vector3((i - 1) * 0.9, 0, 0)
		photo.select(people[i].uid)
		photo.pose(poses[i])
	photo.target = center + Vector3(0, 0.9, 0)
	photo.yaw = 0.0
	photo.pitch = 16.0
	photo.distance = 5.0
	photo.fov = 40.0
	photo.hide_walls = true
	photo.set_frame(1, "Domingo em casa")
	photo.call("_set_filter", 1)
	await main.get_tree().process_frame
	for i: int in people.size():
		photo.select(people[i].uid)
		photo.face_camera()
	if name == "photo_shot":
		photo.hide_walls = false
		photo.blur = true
		photo.set_frame(2)
		photo.call("_set_filter", 4)
		photo.call("_apply")
	if name == "photo":
		return
	var taken: String = await photo.shoot()
	var size: Vector2i = Image.load_from_file(PhotoStore.path(taken)).get_size()
	print("FOTO %s %s janela %s" % [PhotoStore.path(taken), size, main.get_viewport().get_texture().get_size()])
	if name == "gallery":
		var gallery: PhotoGallery = main.get("gallery")
		gallery.open(true)
		gallery.show_photo(taken)
		gallery.paste()


static func _legacy(main: Node3D, relic: bool) -> void:
	SaveManager.new_game(7, "lot.starter", _family())
	var sim: WorldSim = SimWorld.sim
	sim.stories.frequency = "none"
	var hud: LiveHud = main.get("hud")
	var people: Array[ResidentState] = sim.household_members()
	sim.legacy.start(people[0].uid)
	var child: ResidentState = people[2]
	while child.age != "young":
		sim.life.grow_up(child)
	sim.funds = 50000
	var grandchild: ResidentState = sim.life.adopt(child)
	sim.legacy.choose_heir(child.uid)
	if relic:
		return
	sim.legacy.choose_relic("obj.relic.clock")
	sim.legacy.sync()
	for i: int in 2:
		sim.life.grow_up(grandchild)
	sim.legacy.sync()
	sim.legacy.mark(people[1].uid, "memory")
	hud.legacy_panel.open_book()
	hud.legacy_panel.set("_picked", child.uid)


static func _story(main: Node3D, diary: bool) -> void:
	SaveManager.new_game(7, "lot.starter", _family())
	var sim: WorldSim = SimWorld.sim
	var hud: LiveHud = main.get("hud")
	var people: Array[ResidentState] = sim.household_members()
	sim.stories._start("ev.puppy", RandomNumberGenerator.new(), people[0].uid)
	if diary:
		sim.stories.choose(0)
		sim.diary.add("birth", "Nasceu Caio!", [people[2], people[0]])
		sim.diary.add("party", "Festa com medalha de ouro: aniversário.", people)
		sim.diary.add("promotion", "%s foi promovida." % people[0].name, [people[0]])
		hud.diary_panel.open()


static func _work(main: Node3D, delivered: bool) -> void:
	main.call("start_work", "ch.fixer")
	var hud: LiveHud = main.get("hud")
	(main.get("camera") as DollhouseCamera).frame(Vector3(10, 0, 9), 17.0, 25.0)
	if delivered:
		for uid: int in SimWorld.sim.lot.objects.keys():
			if SimWorld.sim.lot.objects[uid].def_id == "obj.rubble":
				SimWorld.sim.editor.sell(uid)
		SimWorld.sim.challenge.deliver()
	else:
		hud.challenge_panel.visible = false


static func _challenge(main: Node3D, name: String) -> void:
	var spec: Dictionary = _family()
	(spec["members"] as Array).resize(2)
	spec["relations"] = []
	SaveManager.new_game(7, "lot.empty", spec, "ch.zero")
	var hud: LiveHud = main.get("hud")
	main.call("frame_lot")
	(main.get("camera") as DollhouseCamera).frame(Vector3(15, 0, 11), 16.0, 25.0)
	GameState.select(SimWorld.sim.household_members()[0].uid)
	_run(120)
	if name == "challenge":
		hud.challenge_panel.open()
	elif name == "gigs":
		hud.gig_board.open()


static func _creator(main: Node3D, tab: int) -> void:
	var creator: CharacterCreator = main.get("creator")
	(main.get("hud") as CanvasLayer).visible = false
	creator.open(ContentDB.library, 8)
	creator.draft.ready_made()
	creator.draft.add_random()
	creator.draft.set_age(2, "child")
	creator.draft.set_relation(0, 2, "parent")
	creator.draft.set_relation(1, 2, "parent")
	creator.tab = tab
	creator.refresh()


## Um casal conversando (balões) e um terceiro olhando, com o painel de relações.
static func _talk(main: Node3D) -> void:
	SimWorld.new_world(12, "lot.jasmine", _family())
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var members: Array[ResidentState] = sim.household_members()
	members[0].position = WorldSim.cell_center(Vector2i(8, 7))
	members[1].position = WorldSim.cell_center(Vector2i(11, 7))
	sim.order(members[0].uid, "int.social.flirt", members[1].uid)
	GameState.select(members[0].uid)
	for i: int in 20:
		GameClock.step_minute()
		var action: SimAction = members[0].current()
		if action != null and action.phase == SimAction.Phase.PERFORMING and action.elapsed >= 1:
			break
	GameClock.set_speed(0)
	(main.get("camera") as DollhouseCamera).frame(Vector3(10.0, 0, 6.6), 9.0, 10.0)


static func _doorbell() -> void:
	SimWorld.new_world(12, "lot.jasmine", _family())
	var sim: WorldSim = SimWorld.sim
	sim.visitors.next_ring = sim.minute + 1
	_run(12)
	GameClock.set_speed(0)


## Uma família com emprego, habilidades e contas, e o painel aberto numa aba.
static func _progress(main: Node3D, tab: int, member: int = 0) -> void:
	SimWorld.new_world(12, "lot.jasmine", _family())
	var sim: WorldSim = SimWorld.sim
	var members: Array[ResidentState] = sim.household_members()
	members[0].aspiration = "asp.chef"
	members[0].skills = {"skill.cooking": 200.0, "skill.logic": 75.0, "skill.fitness": 20.0}
	members[1].off_lot = "work"
	members[1].away_until = 17 * 60
	sim.work.hire(members[0], "career.culinary")
	members[0].performance = 70.0
	sim.economy.debt = sim.economy.bill_for(sim.economy.house_value())
	sim.economy.due_minute = sim.minute + 2 * SimClock.MINUTES_PER_DAY
	_run(2)
	members[0].wants[0]["done"] = true
	members[0].points = 100
	sim.wants.check_aspiration(members[0])
	GameState.select(members[member].uid)
	GameClock.set_speed(0)
	var hud: LiveHud = main.get("hud")
	hud.progress.tab = tab
	hud.progress.toggle()


## A mesma pessoa em todas as idades, do bebê ao idoso.
static func _ages(main: Node3D, root: Node3D, camera: DollhouseCamera) -> void:
	(main.get("people") as Node3D).visible = false
	(main.get("hud") as CanvasLayer).visible = false
	var scales: Dictionary = ContentDB.config("config.creator")["age_scale"]
	var look := CharacterAppearance.from_dict({"hair_style": "short", "top_color": "e2665a", "hair_color": "4a2a1e"})
	for i: int in ResidentState.AGES.size():
		var age: String = ResidentState.AGES[i]
		var at := Vector3(5.6 + i * 1.25, 0, 13.6)
		if age == "baby":
			var state := ResidentState.new()
			state.age = "baby"
			state.appearance = look
			state.position = Vector2(at.x, at.z)
			for def: NeedDef in ContentDB.library.sorted_needs():
				state.needs[def.id] = 90.0
			var view := ResidentView.new(state)
			root.add_child(view)
			view.sync(state, ContentDB.library, 1.0, 0.0, 0.1, false)
			view.place_baby(false, -0.6)
		else:
			var rig := CharacterRig.new(look)
			rig.set_age(age, float(scales.get(age, 1.0)))
			rig.position = at
			rig.rotation.y = deg_to_rad(15)
			root.add_child(rig)
			rig.play(&"idle", true)
		var label := Label3D.new()
		label.text = ProgressPanel.age_name(age)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.outline_size = 16
		label.pixel_size = 0.0045
		label.position = at + Vector3(0, 2.1 + 0.28 * (i % 2), 0)
		root.add_child(label)
	camera.frame(Vector3(8.75, 0.9, 13.6), 7.6, 0.0)


static func _couple_world(main: Node3D) -> Array[ResidentState]:
	SimWorld.new_world(12, "lot.sunflower", _family())
	var sim: WorldSim = SimWorld.sim
	var members: Array[ResidentState] = sim.household_members()
	sim.relations.change(members[0].uid, members[1].uid, 80.0, 80.0, sim.minute)
	sim.relations.set_bond(members[0].uid, members[1].uid, "married")
	GameState.select(members[0].uid)
	return members


static func _baby_scene(main: Node3D) -> void:
	var members: Array[ResidentState] = _couple_world(main)
	var sim: WorldSim = SimWorld.sim
	var baby: ResidentState = sim.life.adopt(members[0])
	baby.needs["need.hunger"] = 20.0
	members[1].pregnant_until = sim.minute + SimClock.MINUTES_PER_DAY
	for i: int in 15:
		_run(1)
		var feeding := func(w: ResidentState) -> bool:
			var action: SimAction = w.current()
			return action != null and action.interaction_id == "int.baby.feed" and action.phase == SimAction.Phase.PERFORMING
		if members.any(feeding):
			break
	GameClock.set_speed(0)
	GameState.select(baby.uid)
	(main.get("camera") as DollhouseCamera).frame(Vector3(baby.position.x, 0, baby.position.y), 7.0, 20.0)


static func _love(main: Node3D) -> void:
	var members: Array[ResidentState] = _couple_world(main)
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.order(members[0].uid, "int.bed.try_baby", sim.lot.find_object("obj.bed.double").uid)
	for i: int in 40:
		_run(1)
		var action: SimAction = members[0].current()
		if action != null and action.phase == SimAction.Phase.PERFORMING and action.elapsed > 2:
			break
	GameClock.set_speed(0)


static func _birthday_scene(main: Node3D) -> void:
	var members: Array[ResidentState] = _couple_world(main)
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.life.grow_up(members[2])
	_run(2)
	GameClock.set_speed(0)
	GameState.select(members[2].uid)
	(main.get("camera") as DollhouseCamera).frame(Vector3(members[2].position.x, 0, members[2].position.y), 7.0, 20.0)


static func _ghost_scene(main: Node3D) -> void:
	var members: Array[ResidentState] = _couple_world(main)
	var sim: WorldSim = SimWorld.sim
	sim.life.memorial.append({"name": "Vó Cida", "appearance": members[0].appearance.to_dict()})
	sim.life.ghost = {"index": 0, "until": sim.minute + 600}
	GameClock.set_speed(0)


static func _family() -> Dictionary:
	return {"family_name": "Amora", "relations": [{"type": "couple", "a": 0, "b": 1},
			{"type": "parent", "a": 0, "b": 2}, {"type": "parent", "a": 1, "b": 2}], "members": [
		{"name": "Nina", "age": "young", "gender": "f", "appearance": {"hair_style": "long", "top": "sweater",
				"top_color": "e2665a", "bottom": "skirt", "bottom_color": "5b4b7a", "eyes": 3, "mouth": 1}},
		{"name": "Theo", "age": "young", "gender": "m", "appearance": {"skin_color": "8a5a3c", "hair_style": "curly",
				"hair_color": "171210", "top": "hoodie", "top_color": "3f8f7b", "accessory": "glasses", "eyes": 1}},
		{"name": "Lu", "age": "child", "gender": "f", "appearance": {"skin_color": "c68e6b", "hair_style": "pigtails",
				"hair_color": "4a2a1e", "top": "dress", "top_color": "f2b63c", "eyes": 1, "mouth": 3}},
	]}


static func sample_appearance(index: int) -> CharacterAppearance:
	var samples: Array[Dictionary] = [
		{"skin_color": "d9a07a", "hair_color": "4a2a1e", "hair_style": "long", "top_color": "e2665a", "bottom_color": "3f5f8a"},
		{"skin_color": "8a5a3c", "hair_color": "1d1714", "hair_style": "curly", "top_color": "f2b63c", "bottom_color": "4a4458", "outfit": "shorts", "width": 1.12},
		{"skin_color": "f1c6a5", "hair_color": "c9772f", "hair_style": "bun", "top_color": "7a5ba6", "outfit": "dress", "height": 0.94},
		{"skin_color": "c68e6b", "hair_color": "2b201a", "hair_style": "short", "top_color": "3f8f7b", "bottom_color": "5a5048", "outfit": "sweater", "height": 1.08},
		{"skin_color": "5f3d2b", "hair_color": "171210", "hair_style": "bald", "top_color": "4f86c6", "bottom_color": "33363f", "width": 1.3},
		{"skin_color": "eab99a", "hair_color": "d9b366", "hair_style": "short", "top_color": "d65f8e", "bottom_color": "8a6f4d", "outfit": "shorts", "height": 0.7, "width": 0.9},
	]
	return CharacterAppearance.from_dict(samples[posmod(index, samples.size())])


static func _animations(root: Node3D, camera: DollhouseCamera) -> void:
	for i: int in CharacterRig.ANIMATIONS.size():
		var animation: StringName = CharacterRig.ANIMATIONS[i]
		var spot := Vector3(2.0 + i * 1.9, 0, 13.6)
		var rig := CharacterRig.new(sample_appearance(i))
		rig.position = spot
		rig.rotation.y = deg_to_rad(35)
		if animation == &"sit" or animation == &"eat":
			_add_block(root, spot + Vector3(0, 0.23, 0), Vector3(0.5, 0.46, 0.45), Color("#9a7250"))
		if animation == &"sleep":
			rig.rotation.y = deg_to_rad(-60)
			rig.bed_height = 0.3
			var bed: MeshInstance3D = _add_block(root, spot + Vector3(0, 0.15, 0), Vector3(0.9, 0.3, 1.95), Color("#9db4d8"))
			bed.rotation.y = rig.rotation.y
		root.add_child(rig)
		rig.play(animation, true)
		var label := Label3D.new()
		label.text = LABELS.get(animation, String(animation))
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 56
		label.outline_size = 16
		label.pixel_size = 0.005
		label.position = spot + Vector3(0, 2.15, 0)
		root.add_child(label)
	camera.frame(Vector3(9.5, 0.8, 13.6), 8.0, 0.0)


static func _characters(root: Node3D, camera: DollhouseCamera) -> void:
	for i: int in 6:
		var rig := CharacterRig.new(sample_appearance(i))
		rig.position = Vector3(6.0 + i * 1.1, 0, 13.6)
		root.add_child(rig)
	camera.frame(Vector3(8.75, 0.9, 13.6), 6.5, 0.0)


static func _home(root: Node3D, camera: DollhouseCamera, lot: LotState) -> void:
	_use_slot(root, lot, "obj.bed.single", "sleep", &"sleep", 0)
	_use_slot(root, lot, "obj.sofa.basic", "sit", &"sit", 1)
	_use_slot(root, lot, "obj.chair.wood", "sit", &"eat", 2)
	_use_slot(root, lot, "obj.fridge.basic", "use", &"use", 3)
	camera.frame(Vector3(10.0, 0, 6.8), 12.0, 20.0)


static func _use_slot(root: Node3D, lot: LotState, def_id: String, slot_name: String, animation: StringName, look: int) -> void:
	var state: ObjectState = lot.find_object(def_id)
	var def: ObjectDef = ContentDB.object(def_id)
	if state == null or def == null or not def.slots.has(slot_name):
		return
	var slot: Dictionary = def.slots[slot_name]
	var local: Vector3 = slot["pos"]
	var rig := CharacterRig.new(sample_appearance(look))
	rig.position = state.to_world(Vector3(local.x, 0, local.z))
	rig.rotation.y = state.rotation_radians() + deg_to_rad(float(slot["facing"]))
	rig.seat_height = local.y
	rig.bed_height = local.y
	root.add_child(rig)
	rig.play(animation, true)


static func _add_block(root: Node3D, position: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var block := ShapeFactory.instance(ShapeFactory.rounded_box(size, 0.06), color, position)
	root.add_child(block)
	return block


static func _visit(main: Node3D, slot: String) -> void:
	var town: Neighborhood = SimWorld.sim.town
	main.call("travel_to", town.travelers_available().map(func(r: ResidentState) -> int: return r.uid), slot)
	(main.get("travel_screen") as TravelScreen).visible = false
	GameClock.set_speed(1)


## Um sobrado com jardim e cerca, para ver andares, telhado e cores.
static func _sobrado(main: Node3D, name: String) -> void:
	SimWorld.new_world(5, "lot.empty")
	var sim: WorldSim = SimWorld.sim
	sim.funds = 90000
	for who: ResidentState in sim.household_members():
		who.position = WorldSim.cell_center(Vector2i(15, 16))
	var editor: LotEditor = sim.editor
	var up: int = sim.lot.grid.level_offset
	editor.build_room(Vector2i(8, 5), Vector2i(20, 13), "floor.wood")
	editor.add_opening(Vector3i(13, 13, 0), "opening.door_wood")
	editor.add_opening(Vector3i(10, 13, 0), "opening.window_large")
	editor.add_opening(Vector3i(17, 13, 0), "opening.window_large")
	editor.add_opening(Vector3i(8, 8, 1), "opening.window_small")
	editor.buy("obj.stairs", Vector2i(19, 7), 0)
	editor.build_room(Vector2i(13, 5 + up), Vector2i(20, 13 + up), "floor.tile_cream")
	editor.build_walls(Vector2i(8, 9 + up), Vector2i(13, 9 + up))
	editor.build_room(Vector2i(8, 5 + up), Vector2i(13, 9 + up), "floor.carpet")
	editor.add_opening(Vector3i(13, 7 + up, 1), "opening.door_wood")
	editor.add_opening(Vector3i(15, 13 + up, 0), "opening.window_large")
	editor.add_opening(Vector3i(8, 7 + up, 1), "opening.window_small")
	editor.buy("obj.bed.double", Vector2i(8, 5 + up), 0, 2)
	editor.buy("obj.bed.single", Vector2i(14, 5 + up), 0, 1)
	editor.buy("obj.bookshelf", Vector2i(16, 5 + up), 0, 3)
	editor.buy("obj.armchair", Vector2i(17, 10 + up), 2, 4)
	editor.buy("obj.sofa.basic", Vector2i(10, 9), 2, 2)
	editor.buy("obj.tv.basic", Vector2i(10, 6), 0)
	editor.buy("obj.fridge.basic", Vector2i(8, 11), 1, 3)
	editor.build_fence(Vector2i(5, 16), Vector2i(23, 16))
	editor.build_fence(Vector2i(5, 3), Vector2i(5, 16))
	editor.build_fence(Vector2i(23, 3), Vector2i(23, 16))
	editor.add_gate(Vector3i(13, 16, 0))
	editor.buy("obj.garden.tree", Vector2i(6, 14), 0)
	editor.buy("obj.garden.tree", Vector2i(21, 4), 0)
	editor.buy("obj.garden.bush", Vector2i(21, 14), 0)
	editor.buy("obj.garden.flowers", Vector2i(11, 14), 0)
	editor.buy("obj.garden.flowers", Vector2i(15, 14), 0)
	editor.buy("obj.garden.pond", Vector2i(18, 14), 0)
	var path: Array[Vector2i] = [Vector2i(13, 13), Vector2i(13, 14), Vector2i(13, 15)]
	editor.set_floor(path, "floor.path")
	var people: Array[ResidentState] = sim.household_members()
	people[0].position = WorldSim.cell_center(Vector2i(15, 9 + up) if name == "upstairs" else Vector2i(13, 15))
	GameState.select(people[0].uid)
	var camera: DollhouseCamera = main.get("camera")
	camera.frame(Vector3(14, 0, 10.5), 29.0 if name == "roof" else 20.0, 30.0)
	GameClock.set_speed(0)
	if name == "shop_colors":
		GameState.set_mode(GameState.Mode.BUY)
		var controller: EditController = main.get("editor")
		controller.shop.show_tab_of(ContentDB.object("obj.sofa.basic"))
		controller.start_placing("obj.sofa.basic")
		controller.color = 3
	elif name == "roof_tool":
		GameState.set_mode(GameState.Mode.BUILD)
		(main.get("editor") as EditController).build.choose_tool(&"roof")


## As emoções lado a lado, de perto.
static func _faces(main: Node3D) -> void:
	(main.get("people") as Node3D).visible = false
	(main.get("hud") as CanvasLayer).visible = false
	(main.get("lot_view") as LotView).visible = false
	var root: Node3D = main.get("actors")
	var emotions: Dictionary = ContentDB.config("config.mood").get("emotions", {})
	var index: int = 0
	for id: String in emotions:
		var rig := CharacterRig.new()
		root.add_child(rig)
		rig.set_expression((emotions[id] as Dictionary)["face"] as Dictionary)
		rig.position = Vector3(7.0 + index * 0.62, 0, 8.0)
		var label := Label3D.new()
		label.text = str((emotions[id] as Dictionary)["name"])
		label.pixel_size = 0.0016
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = UiTheme.COCOA
		label.outline_modulate = Color.WHITE
		label.position = rig.position + Vector3(0, 1.95 + (index % 2) * 0.1, 0)
		root.add_child(label)
		# Embaixo, os balões de pensamento de cada necessidade.
		if index < ContentDB.library.needs.size():
			var balloon := Sprite3D.new()
			balloon.texture = IconFactory.balloon(ContentDB.library.needs.keys()[index])
			balloon.pixel_size = 0.0036
			balloon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			balloon.position = rig.position + Vector3(0, -0.35, 0)
			balloon.no_depth_test = true
			root.add_child(balloon)
		index += 1
	var camera: DollhouseCamera = main.get("camera")
	camera.frame(Vector3(8.86, 0, 8.0), 5.0, 0.0)
	camera.floor_height = 0.9
	camera.process_mode = Node.PROCESS_MODE_DISABLED
	camera.snap()


static func _pets(main: Node3D, close: bool) -> void:
	SimWorld.new_world(11)
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var specs: Array[Dictionary] = [
		{"species": "dog", "name": "Paçoca", "personality": "playful", "color": "c8894f", "spot": "fff4e2", "ears": "floppy", "size": "medium"},
		{"species": "cat", "name": "Luna", "personality": "cuddly", "color": "8d8f96", "spot": "fff4e2", "ears": "pointy", "size": "small"},
		{"species": "dog", "name": "Tofu", "personality": "sleepy", "color": "f4efe4", "spot": "6f4e37", "ears": "pointy", "size": "small"}]
	for spec: Dictionary in specs:
		sim.pets.adopt(spec)
	var i: int = 0
	for id: String in ["obj.pet.bowl", "obj.pet.bed", "obj.pet.litter", "obj.pet.ball", "obj.pet.scratcher"]:
		sim.lot.place_object(ContentDB.object(id), sim.new_uid(), Vector2i(7 + i, 12), 0)
		i += 1
	for pet: PetState in sim.pets.pets.values():
		pet.position = Vector2(8.5 + (pet.uid % 3) * 1.4, 13.3)
		pet.trail = PackedVector2Array([pet.position])
		pet.facing = 0.3
	sim.lot_changed([])
	(main.get("camera") as DollhouseCamera).frame(Vector3(10, 0, 13), 5.0 if close else 10.0, 15.0)
	if not close:
		(main.get("hud") as LiveHud).pets_panel.toggle()


static func _season(main: Node3D, name: String) -> void:
	SimWorld.new_world(11)
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var season: String = {"rain": "spring", "snow": "winter", "lights": "winter", "forecast": "autumn"}.get(name, name)
	var index: int = (sim.climate.rules()["order"] as Array).find(season)
	var day: int = index * 7
	var sky: String = {"rain": "rain", "snow": "snow"}.get(name, "sunny")
	if name == "lights":
		day = index * 7 + 4
	else:
		for offset: int in 7:
			if sim.climate.weather(index * 7 + offset)["sky"] == sky:
				day = index * 7 + offset
				break
		if sim.climate.weather(day)["sky"] != sky:
			for seed_value: int in 500:
				sim.world_seed = seed_value
				if sim.climate.weather(day)["sky"] == sky:
					break
	sim.minute = day * SimClock.MINUTES_PER_DAY + 13 * 60
	GameClock.clock.reset(sim.minute)
	var who: ResidentState = sim.household_members()[0]
	who.position = Vector2(10.5, 12.5)
	who.trail = PackedVector2Array([who.position])
	for spot: Array in [["obj.garden.tree", Vector2i(4, 12)], ["obj.garden.bush", Vector2i(6, 13)]]:
		sim.lot.place_object(ContentDB.object(str(spot[0])), sim.new_uid(), spot[1], 0)
	sim.lot.revision += 1
	(main.get("camera") as DollhouseCamera).frame(Vector3(10.5, 0, 10.5), 20.0, 25.0)
	if name == "forecast":
		await main.get_tree().create_timer(0.4).timeout
		var badge: WeatherBadge = (main.get("hud") as LiveHud).find_child("weather_badge", true, false)
		badge.pressed.emit()


static func _party(main: Node3D, name: String) -> void:
	SimWorld.new_world(12)
	var sim: WorldSim = SimWorld.sim
	sim.climate.locked = "spring"
	sim.minute = 14 * 60
	GameClock.clock.reset(sim.minute)
	sim.funds = 20000
	var host: ResidentState = sim.household_members()[0]
	GameState.select(host.uid)
	var guests: Array[int] = []
	for who: ResidentState in sim.parties.invitable(host.uid):
		if guests.size() < 5 and who.age in ["young", "adult"]:
			sim.relations.change(host.uid, who.uid, 100.0, 0.0, sim.minute)
			guests.append(who.uid)
	var hud: LiveHud = main.get("hud")
	var camera: DollhouseCamera = main.get("camera")
	if name == "party_form":
		await main.get_tree().create_timer(0.3).timeout
		hud.party_form.guests = guests.slice(0, 3)
		hud.party_form.open(host.uid)
		return
	var kind: String = "party.wedding" if name == "wedding" else "party.birthday"
	if name == "wedding":
		sim.relations.set_bond(host.uid, guests[0], "dating")
	var venue: String = "lot.park" if name == "party_park" else "home"
	if venue == "home":
		host.position = Vector2(10.5, 12.5)
		host.trail = PackedVector2Array([host.position])
	sim.parties.organize(kind, host.uid, guests, 0, venue)
	for i: int in 80:
		sim.tick(sim.minute + 1)
	GameClock.clock.reset(sim.minute)
	if name == "party_end":
		sim.parties.finish()
		return
	# Depois de viajar a cena reenquadra sozinha; espera para apontar a câmera.
	await main.get_tree().create_timer(0.5).timeout
	var focus: Vector2i = sim.lot.objects[int(sim.parties.party["temp"][0])].cell
	camera.frame(Vector3(focus.x, 0, focus.y), 11.0, 25.0)



## Cena vitrine do estilo: uma sala decorada com dois moradores (sem HUD).
## Vista baixa da rua, para conferir fachadas, telhados, céu e calçada.
## Folha de contato das miniaturas do catálogo (60 por página), e a busca da loja.
static func _catalog(main: Node3D, name: String) -> void:
	if name == "shop_search":
		SimWorld.new_world(11)
		GameState.set_mode(GameState.Mode.BUY)
		var shop: ShopPanel = (main.get("editor") as EditController).shop
		(shop.find_child("shop_search", true, false) as LineEdit).text = "cama"
		shop.show_tab(0)
		(main.get("editor") as EditController).start_placing("obj.bed.canopy")
		return
	(main.get("hud") as CanvasLayer).visible = false
	var layer := CanvasLayer.new()
	layer.layer = 20
	main.add_child(layer)
	var back := ColorRect.new()
	back.color = Color("#d8c8a8")
	back.size = Vector2(1280, 720)
	layer.add_child(back)
	var tabs: Array = ContentDB.config("config.shop").get("tabs", [])
	var list: Array[ObjectDef] = []
	for tab: Dictionary in tabs:
		for def: ObjectDef in ContentDB.library.objects.values():
			if def.category in (tab["categories"] as Array):
				list.append(def)
	var page: int = 0 if name == "catalog1" else 1
	var slice: Array = list.slice(page * 60, page * 60 + 60)
	for i: int in slice.size():
		var def: ObjectDef = slice[i]
		@warning_ignore("integer_division")
		var at := Vector2((i % 10) * 128, (i / 10) * 120)
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.position = at + Vector2(12, 0)
		picture.size = Vector2(104, 104)
		layer.add_child(picture)
		picture.texture = CatalogStudio.thumbnail(picture, def, 0)
		var label: Label = UiTheme.label(def.display_name, 10)
		label.position = at + Vector2(2, 103)
		layer.add_child(label)


## Os dez jeitos de servir, lado a lado, e a louça.
static func _dishes(main: Node3D) -> void:
	(main.get("hud") as CanvasLayer).visible = false
	var layer := Node3D.new()
	layer.position = Vector3(0, 30, 0)
	main.add_child(layer)
	var shown: Array[String] = []
	var i: int = 0
	for recipe: RecipeDef in ContentDB.library.recipes.values():
		if recipe.look in shown:
			continue
		shown.append(recipe.look)
		var node: Node3D = FoodLayer.platter(recipe, 4, false, true)
		node.position = Vector3((i % 4) * 0.5, 0, int(i * 0.25) * 0.5)
		layer.add_child(node)
		i += 1
	var extra: Array[Node3D] = [FoodLayer.dirty(4), FoodLayer.platter(ContentDB.library.recipes["recipe.lasanha"], 2, true, false)]
	for node: Node3D in extra:
		node.position = Vector3((i % 4) * 0.5, 0, int(i * 0.25) * 0.5)
		layer.add_child(node)
		i += 1
	var camera := Camera3D.new()
	camera.fov = 30.0
	main.add_child(camera)
	camera.look_at_from_position(Vector3(0.75, 32.6, 3.4), Vector3(0.75, 30, 0.5))
	camera.make_current()


## A família à mesa com a travessa no meio.
static func _table(main: Node3D) -> void:
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var table: ObjectState = SimWorld.active_lot.find_object("obj.table.small")
	for name: String in ["Bia", "Caio"]:
		sim.add_resident(name, table.cell + Vector2i(-2, 0))
	var uid: int = sim.food.add_platter(ContentDB.library.recipes["recipe.feijoada"], 8, 5, table.uid)
	for who: ResidentState in sim.household_members():
		who.needs["need.hunger"] = 30.0
	sim.food.call_to_table(uid, 80.0)
	for i: int in 8:
		SimWorld.sim.tick(SimWorld.sim.minute + 1)
	GameClock.clock.reset(sim.minute)
	var center: Vector3 = table.world_center()
	(main.get("camera") as DollhouseCamera).frame(center, 5.5, 30.0)


static func _exterior(main: Node3D) -> void:
	(main.get("hud") as CanvasLayer).visible = false
	var camera: DollhouseCamera = main.get("camera")
	camera.set_process(false)
	camera.camera.look_at_from_position(Vector3(19.0, 6.5, 8.0), Vector3(6.0, 2.2, -12.0))


static func _showcase(main: Node3D, close: bool) -> void:
	SimWorld.new_world(7, "lot.showcase")
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.climate.locked = "spring"
	sim.minute = 15 * 60 + 30
	GameClock.clock.reset(sim.minute)
	GameClock.set_speed(0)
	(main.get("people") as Node3D).visible = false
	(main.get("hud") as CanvasLayer).visible = false
	var root: Node3D = main.get("actors")
	var lot: LotState = sim.lot
	_use_slot(root, lot, "obj.sofa.basic", "sit", &"sit", 0)
	var standing := CharacterRig.new(sample_appearance(1))
	standing.position = Vector3(8.35, 0, 5.45)
	standing.rotation.y = deg_to_rad(-30.0)
	root.add_child(standing)
	standing.play(&"talk", true)
	standing.set_process(false)
	var camera: DollhouseCamera = main.get("camera")
	if close:
		camera.frame(Vector3(9.2, 0.4, 6.6), 7.0, 34.0)
	else:
		camera.frame(Vector3(9.5, 0.0, 6.5), 10.0, 32.0)


## Uma casa pronta ("casa_pool"), o andar de cima ("..._up") ou o telhado ("..._roof").
static func _house(main: Node3D, parts: PackedStringArray) -> void:
	SimWorld.new_world(7, "lot." + parts[1])
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.climate.locked = "spring"
	sim.minute = 10 * 60
	GameClock.clock.reset(sim.minute)
	GameClock.set_speed(0)
	(main.get("hud") as CanvasLayer).visible = false
	var view: String = parts[2] if parts.size() > 2 else ""
	var low := Vector2(sim.lot.grid.size)
	var high := Vector2.ZERO
	for edge: Vector3i in sim.lot.walls:
		if edge.y <= sim.lot.grid.size.y:
			low = low.min(LotEdges.center(edge))
			high = high.max(LotEdges.center(edge))
	var middle: Vector2 = (low + high) * 0.5
	var span: float = maxf(high.x - low.x, (high.y - low.y) * 1.4)
	var people: Array[ResidentState] = sim.household_members()
	people[0].position = WorldSim.cell_center(sim.visitors.porch())
	if view == "up":
		GameState.view_level = 1
		people[0].position = Vector2(middle.x, middle.y + sim.lot.grid.level_offset)
		GameState.select(people[0].uid)
	var camera: DollhouseCamera = main.get("camera")
	camera.frame(Vector3(middle.x, 0, middle.y + 0.8), span * (2.7 if view == "roof" else 1.45), 24.0)
	if view == "roof":
		GameState.set_mode(GameState.Mode.BUILD)
		(main.get("editor") as EditController).build.panel.visible = false
		GameState.show_roof = true


## Cômodos prontos num terreno vazio; com `swim`, piscina com alguém nadando.
static func _rooms(main: Node3D, swim: bool) -> void:
	SimWorld.new_world(5, "lot.empty")
	var sim: WorldSim = SimWorld.sim
	sim.funds = 90000
	sim.autonomy_level = WorldSim.Autonomy.OFF
	sim.climate.locked = "summer"
	for seed_value: int in 500:
		sim.world_seed = seed_value
		if sim.climate.allows("warm") and sim.climate.sky() == "sunny":
			break
	var who: ResidentState = sim.household_members()[0]
	who.position = WorldSim.cell_center(Vector2i(14, 13))
	var editor: LotEditor = sim.editor
	var camera: DollhouseCamera = main.get("camera")
	if swim:
		editor.set_floor(LotEditor.cells_between(Vector2i(7, 5), Vector2i(12, 9)), LotState.POOL)
		editor.set_floor(LotEditor.cells_between(Vector2i(5, 3), Vector2i(14, 4)), "floor.deck")
		editor.set_floor(LotEditor.cells_between(Vector2i(5, 10), Vector2i(14, 11)), "floor.deck")
		editor.set_floor(LotEditor.cells_between(Vector2i(5, 5), Vector2i(6, 9)), "floor.deck")
		editor.set_floor(LotEditor.cells_between(Vector2i(13, 5), Vector2i(14, 9)), "floor.deck")
		editor.buy("obj.pool.ladder", Vector2i(6, 7), 1)
		var ladder: int = editor.last_uid
		editor.buy("obj.lounger", Vector2i(13, 6), 0)
		editor.build_fence(Vector2i(3, 2), Vector2i(16, 2), false, "hedge")
		editor.build_fence(Vector2i(16, 2), Vector2i(16, 13), false, "fence_iron")
		editor.build_fence(Vector2i(3, 2), Vector2i(3, 13), false, "fence_rustic")
		sim.order(who.uid, "int.pool.dive", ladder)
		who.position = WorldSim.cell_center(Vector2i(5, 7))
		for i: int in 12:
			sim.tick(sim.minute + 1)
		GameClock.clock.reset(sim.minute)
		camera.frame(Vector3(9.5, 0, 7.5), 13.0, 25.0)
	else:
		var index: int = 0
		for id: String in ContentDB.library.rooms:
			@warning_ignore("integer_division")
			editor.place_room(id, Vector2i(1 + (index % 4) * 5, 1 + (index / 4) * 6), 0)
			index += 1
		camera.frame(Vector3(10, 0, 7.5), 21.0, 12.0)
	GameClock.set_speed(0)


## Folha de personagens num palco próprio, para conferir o modelo de perto.
static func _sheet(main: Node3D, kind: String) -> void:
	(main.get("hud") as CanvasLayer).visible = false
	var looks: Array = []
	var columns: int = 8
	var view: Array = [1.0, 0.35]  # [distância da câmera, giro]
	var close: bool = kind in ["hair", "faces", "back", "extras"]
	var skins: Array = ContentDB.config("config.creator")["skin_colors"]
	var hairs: Array = ContentDB.config("config.creator")["hair_colors"]
	var cloth: Array = ContentDB.config("config.creator")["cloth_colors"]
	match kind:
		"hair", "back":
			for i: int in CharacterAppearance.HAIR_STYLES.size():
				looks.append({"hair_style": CharacterAppearance.HAIR_STYLES[i], "hair_color": hairs[i % hairs.size()],
						"skin_color": skins[(i * 3) % skins.size()], "top_color": cloth[i % cloth.size()]})
			view[1] = PI - 0.45 if kind == "back" else 0.45
		"faces":
			columns = 6
			var keys: Array[String] = CharacterAppearance.SLIDERS
			for i: int in 12:
				var sliders: Dictionary = {}
				for k: int in keys.size():
					sliders[keys[k]] = -1.0 if i == 0 else (1.0 if i == 1 else (0.0 if i == 2 else sin(float(i * 7 + k * 3))))
				looks.append({"hair_style": ["short", "bun", "long_bob", "quiff", "wavy", "pixie"][i % 6], "sliders": sliders,
						"skin_color": skins[i], "eyes": i % 4, "nose": i % 4, "mouth": i % 4, "hair_color": hairs[i % hairs.size()],
						"skin_mark": CharacterAppearance.SKIN_MARKS[i % 4], "streaks": i % 5 == 4})
		"clothes":
			columns = 9
			for i: int in 18:
				looks.append({"top": CharacterAppearance.TOPS[i % 16], "bottom": CharacterAppearance.BOTTOMS[i % 11],
						"shoes": CharacterAppearance.SHOES[i % 8], "top_color": cloth[i % cloth.size()],
						"bottom_color": cloth[(i + 5) % cloth.size()], "hair_style": CharacterAppearance.HAIR_STYLES[(i + 9) % 24],
						"skin_color": skins[(i * 5) % skins.size()], "shoe_color": cloth[(i + 2) % cloth.size()]})
		"extras":
			for i: int in CharacterAppearance.ACCESSORIES.size():
				looks.append({"accessory": CharacterAppearance.ACCESSORIES[i], "hair_style": ["short", "long", "bun", "curly"][i % 4],
						"skin_color": skins[i % skins.size()], "top": "tshirt", "top_color": cloth[i % cloth.size()]})
		"poses":
			columns = 7
			for i: int in 7:
				looks.append({"top": ["tshirt", "sweater", "tank", "shirt", "pajama", "tshirt", "swimsuit"][i],
						"bottom": ["shorts", "pants", "skirt", "jeans", "pants", "jeans", "swim_briefs"][i],
						"top_color": cloth[i], "hair_style": ["bob", "short", "ponytail", "curly", "long", "braid", "bun"][i],
						"skin_color": skins[(i * 2 + 1) % skins.size()]})
	var layer := CanvasLayer.new()
	layer.layer = 50
	main.add_child(layer)
	var back := ColorRect.new()
	back.color = Color("#d9e6dc")
	layer.add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	layer.add_child(grid)
	@warning_ignore("integer_division")
	var rows: int = (looks.size() + columns - 1) / columns
	var size := Vector2(1280.0 / columns - 4.0, minf(720.0 / rows - 4.0, 500.0))
	var poses: Array[StringName] = [&"idle", &"sit", &"eat", &"phone", &"sleep", &"walk", &"dance"]
	for i: int in looks.size():
		var preview := CharacterPreview.new()
		preview.custom_minimum_size = size
		grid.add_child(preview)
		preview.show_member({"appearance": looks[i]}, 1.0)
		preview.focus_face(close)
		preview.turn(float(view[1]) - 0.35)
		if kind == "poses":
			preview.rig.play(poses[i], true)
			preview.turn(0.7)
