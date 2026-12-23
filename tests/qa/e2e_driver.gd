extends Node
## Piloto do teste ponta a ponta: só entrada simulada (mouse e teclado). O relógio
## também é adiantado por código nos trechos de "muitos dias" (marcado no log).

var fase: int = 1
var casa: String = "lot_jasmine"
var out: String = "user://qa_e2e"
var main: Node3D
var fails: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--fase="):
			fase = arg.substr(7).to_int()
		elif arg.begins_with("--casa="):
			casa = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("OK    " if ok else "FALHA ") + what)
	if not ok:
		fails += 1


func frames(count: int = 4) -> void:
	for i: int in count:
		await get_tree().process_frame


func seconds(value: float) -> void:
	await get_tree().create_timer(value).timeout


func shot(file: String) -> void:
	await frames(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(file + ".png"))


func motion(at: Vector2, held: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = held
	Input.parse_input_event(event)


func mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	Input.parse_input_event(event)


func click(at: Vector2) -> void:
	motion(at)
	await frames(2)
	mouse(at, true)
	await frames(2)
	mouse(at, false)
	await frames(4)


func drag(from: Vector2, to: Vector2) -> void:
	motion(from)
	await frames(2)
	mouse(from, true)
	await frames(2)
	for i: int in 8:
		motion(from.lerp(to, (i + 1) / 8.0), MOUSE_BUTTON_MASK_LEFT)
		await frames(1)
	mouse(to, false)
	await frames(4)


func tap(code: Key, unicode: int = 0) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.unicode = unicode
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(2)


func type_text(text: String) -> void:
	for i: int in text.length():
		await tap(OS.find_keycode_from_string(text[i].to_upper()), text.unicode_at(i))


func _all(node: Node, result: Array[Button]) -> void:
	for child: Node in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is CanvasLayer and not (child as CanvasLayer).visible:
			continue
		if child is Button and (child as Button).is_visible_in_tree():
			result.append(child)
		_all(child, result)


func buttons(root: Node = null) -> Array[Button]:
	var result: Array[Button] = []
	_all(root if root != null else main, result)
	return result


func by_text(text: String, root: Node = null) -> Button:
	for button: Button in buttons(root):
		if button.text.begins_with(text):
			return button
	return null


func by_name(node_name: String, root: Node = null) -> Button:
	for button: Button in buttons(root):
		if str(button.name) == node_name:
			return button
	return null


## Clica um botão de verdade; rola a lista se for preciso e confere que cabe na tela.
func press(button: Button, what: String) -> bool:
	if button == null:
		check(false, "botão não encontrado: " + what)
		return false
	var parent: Node = button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			(parent as ScrollContainer).ensure_control_visible(button)
			await frames(3)
		parent = parent.get_parent()
	var at: Vector2 = button.get_global_rect().get_center()
	if not get_viewport().get_visible_rect().has_point(at):
		check(false, "botão fora da tela: %s %s" % [what, button.get_global_rect()])
		return false
	if button.disabled:
		check(false, "botão desabilitado: " + what)
		return false
	await click(at)
	return true


func screen(point: Vector3) -> Vector2:
	return (main.get("camera") as DollhouseCamera).camera.unproject_position(point)


func ground(x: float, z: float) -> Vector2:
	return screen(Vector3(x, 0, z))


func state() -> String:
	return JSON.stringify(SimWorld.sim.to_dict(), "", true, true)


func save_text(file: String, text: String) -> void:
	var handle := FileAccess.open(out.path_join(file), FileAccess.WRITE)
	handle.store_string(text)


## Adianta o relógio por código (a janela continua desenhando).
func advance(minutes: int, per_frame: int = 30) -> void:
	var left: int = minutes
	while left > 0:
		for i: int in mini(per_frame, left):
			GameClock.step_minute()
		left -= per_frame
		await get_tree().process_frame


func summary() -> String:
	var lines: Array[String] = []
	for who: ResidentState in SimWorld.sim.household_members():
		var low: Array[String] = []
		for id: String in who.needs:
			low.append("%s=%d" % [id.trim_prefix("need."), int(who.needs[id])])
		lines.append("%s(%s, %s, fila %d, fora '%s') %s" % [who.name, who.age, who.emotion, who.queue.size(),
				who.off_lot, " ".join(low)])
	for pet: PetState in SimWorld.sim.pets.pets.values():
		lines.append("pet %s %s" % [pet.name, pet.needs])
	return "dia %d, %s, ƒ %d\n      %s" % [SimWorld.sim.day(), GameClock.time_text(), SimWorld.sim.funds,
			"\n      ".join(lines)]


func _run() -> void:
	await seconds(2.0)
	main = get_tree().current_scene
	print("user:// = ", OS.get_user_data_dir())
	if fase == 1:
		await _phase_new()
	elif fase == 2:
		await _phase_load()
	print("FALHAS: ", fails)
	if fase == 1:
		# Espera o fechamento de verdade da janela (feito de fora).
		print("AGUARDANDO_FECHAR")
		await seconds(120.0)
		check(false, "ninguém fechou a janela")
	get_tree().quit(1 if fails > 0 else 0)


func _phase_new() -> void:
	var menu: GameMenu = main.get("menu")
	var creator: CharacterCreator = main.get("creator")
	var chooser: HouseChooser = main.get("house_chooser")
	var tutorial: Tutorial = main.get("tutorial")
	var hud: LiveHud = main.get("hud")
	check(menu.is_open(), "abre no menu inicial")
	check(by_text("Continuar", menu) == null, "sem save, não há 'Continuar'")
	await shot("01_menu")
	await press(by_text("Novo jogo", menu), "Novo jogo")
	await press(by_name("play_free", main.get("picker")), "Jogo livre")
	check(creator.visible, "criador aberto")
	await press(by_name("ready", creator), "Família pronta")
	await press(by_text("+ Adicionar", creator), "adicionar 3a pessoa")
	await press(by_text("+ Adicionar", creator), "adicionar 4a pessoa")
	check((creator.draft.spec["members"] as Array).size() == 4, "família de 4 (%d)" % (creator.draft.spec["members"] as Array).size())
	var field: LineEdit = creator.find_child("family_name", true, false)
	await click(field.get_global_rect().get_center())
	await tap(KEY_END)
	for i: int in 30:
		await tap(KEY_BACKSPACE)
	await type_text("Qazte")
	check(str(creator.draft.spec["family_name"]) == "Qazte", "sobrenome digitado: '%s'" % creator.draft.spec["family_name"])
	await press(by_name("tab_7", creator), "aba Bichos")
	await press(by_name("add_dog", creator), "+ cachorro")
	await press(by_name("add_cat", creator), "+ gato")
	check((creator.draft.spec.get("pets", []) as Array).size() == 2, "2 bichos no rascunho")
	await shot("02_criador_pets")
	print("      erros do rascunho: ", creator.draft.errors())
	await press(by_name("continue", creator), "Escolher a casa")
	check(chooser.visible, "escolha de casa aberta")
	await shot("03_casas")
	await press(by_name("back", chooser), "Voltar")
	check(creator.visible and (creator.draft.spec["members"] as Array).size() == 4, "voltar mantém a família")
	await press(by_name("continue", creator), "Escolher a casa de novo")
	await press(by_name(casa, chooser), "Morar aqui " + casa)
	check(not chooser.visible and not creator.visible, "partida começou")
	check(SimWorld.sim.household_members().size() == 4, "4 moradores")
	check(SimWorld.sim.pets.pets.size() == 2, "2 bichos no mundo")
	check(SimWorld.sim.family_name == "Qazte", "nome da família no mundo")
	print("      ", summary())
	if tutorial.visible:
		await shot("04_tutorial")
		for i: int in 20:
			if not tutorial.visible:
				break
			await press(by_name("tutorial_next", tutorial), "tutorial próximo")
		check(not tutorial.visible, "tutorial termina")
	await shot("05_inicio")
	if casa == "lot_empty":
		await _build_house()
	else:
		await _build_in_game()
	await _play()
	# Salvar pelo menu.
	await tap(KEY_P)
	if GameClock.speed_index != 0:
		await tap(KEY_P)
	await press(by_name("menu_button", hud), "☰ Menu")
	await seconds(0.5)
	check(menu.is_open(), "menu de pausa")
	await shot("20_pausa")
	await press(by_text("Salvar como", menu), "Salvar como")
	await press(by_text("Salvar aqui", menu), "Salvar aqui")
	await seconds(0.5)
	check(SaveManager.store.exists("slot_1"), "slot_1 gravado")
	check(not menu.is_open(), "menu fecha após salvar")
	if GameClock.speed_index != 0:
		await tap(KEY_P)
	save_text("estado_slot1.json", state())
	# Continua jogando um pouco: o que vale ao fechar a janela é o automático.
	await advance(90)
	save_text("estado_fechar.json", state())
	save_text("vista_fechar.json", JSON.stringify({"minuto": GameClock.absolute_minute,
			"sel": GameState.selected_uid, "yaw": (main.get("camera") as DollhouseCamera).yaw_degrees}))
	print("      antes de fechar: ", summary())


func _build_in_game() -> void:
	var funds: int = SimWorld.sim.funds
	var walls: int = SimWorld.sim.lot.walls.size()
	var objects: int = SimWorld.sim.lot.objects.size()
	await press(by_text("Construir", main.get("hud")), "Construir")
	check(GameState.mode == GameState.Mode.BUILD, "modo obra")
	await tap(KEY_F3)
	await press(by_name("room", main.get("hud")), "ferramenta Cômodo")
	(main.get("camera") as DollhouseCamera).frame(Vector3(16.5, 0, 8), 18.0, 0.0)
	await seconds(1.0)
	await drag(ground(16, 4), ground(19, 8))
	await shot("06_obra")
	check(SimWorld.sim.lot.walls.size() > walls, "cômodo construído (%d paredes novas, ƒ %d)" % [
			SimWorld.sim.lot.walls.size() - walls, funds - SimWorld.sim.funds])
	await press(by_name("door", main.get("hud")), "ferramenta Porta")
	var openings: int = SimWorld.sim.lot.openings.size()
	await click(ground(16, 6.5))
	check(SimWorld.sim.lot.openings.size() > openings, "porta colocada")
	await tap(KEY_F2)
	check(GameState.mode == GameState.Mode.BUY, "modo compra")
	var editor: EditController = main.get("editor")
	await press(by_name("obj_bed_single", editor.shop), "cartão cama")
	if editor.placing != "":
		await click(ground(17.5, 5.5))
	await shot("07_compra")
	check(SimWorld.sim.lot.objects.size() > objects, "cama comprada e colocada")
	await tap(KEY_F1)
	check(GameState.mode == GameState.Mode.LIVE, "volta a viver")


func _build_house() -> void:
	check(GameState.mode == GameState.Mode.BUILD, "terreno vazio abre no modo obra")
	var funds: int = SimWorld.sim.funds
	await press(by_name("room", main.get("hud")), "ferramenta Cômodo")
	await drag(ground(6, 4), ground(14, 10))
	check(SimWorld.sim.lot.walls.size() >= 28, "casa 8x6 (%d paredes, ƒ %d)" % [SimWorld.sim.lot.walls.size(), funds - SimWorld.sim.funds])
	await press(by_name("door", main.get("hud")), "Porta")
	await click(ground(10.5, 10))
	check(SimWorld.sim.lot.openings.size() >= 1, "porta da frente")
	await press(by_name("window", main.get("hud")), "Janela")
	await click(ground(8.5, 10))
	await shot("06_casa_vazia")
	(main.get("camera") as DollhouseCamera).frame(Vector3(10, 0, 8.5), 16.0, 0.0)
	await seconds(1.0)
	await tap(KEY_F2)
	var editor: EditController = main.get("editor")
	var shopping: Array = [
		["obj_fridge_basic", 6.5, 4.5], ["obj_toilet_basic", 13.5, 4.5], ["obj_shower_basic", 12.5, 4.5],
		["obj_bed_single", 7.5, 8.0], ["obj_bed_single", 9.5, 8.0], ["obj_bed_double", 12.5, 8.0],
		["obj_phone_table", 8.5, 4.5], ["obj_pet_bowl", 10.5, 6.5]]
	for item: Array in shopping:
		var count: int = SimWorld.sim.lot.objects.size()
		var card: Button = null
		var tabs: Node = editor.shop.get_child(0).get_child(0).get_child(0)
		for i: int in tabs.get_child_count():
			card = by_name(str(item[0]), editor.shop)
			if card != null:
				break
			await press(tabs.get_child(i) as Button, "aba da loja")
		card = by_name(str(item[0]), editor.shop)
		if card == null:
			print("      (sem cartão %s)" % item[0])
			continue
		await press(card, str(item[0]))
		await click(ground(item[1], item[2]))
		if SimWorld.sim.lot.objects.size() == count:
			print("      não colocou %s em (%s,%s): %s" % [item[0], item[1], item[2], editor.get("_reason")])
		await tap(KEY_ESCAPE)
		if GameState.mode != GameState.Mode.BUY:
			await tap(KEY_F2)
	await shot("07_mobiliada")
	print("      objetos comprados: %d, saldo ƒ %d" % [SimWorld.sim.lot.objects.size(), SimWorld.sim.funds])
	check(SimWorld.sim.lot.objects.size() >= 5, "mobiliou a casa")
	await tap(KEY_F1)


func _play() -> void:
	var hud: LiveHud = main.get("hud")
	# Ordem direta por clique na geladeira.
	var fridge: ObjectState = SimWorld.sim.lot.find_object("obj.fridge.basic")
	if fridge != null:
		(main.get("camera") as DollhouseCamera).frame(Vector3(fridge.cell.x, 0, fridge.cell.y + 2), 14.0, 0.0)
		await seconds(1.0)
		await click(screen(fridge.world_center() + Vector3(0, 1.2, 0)))
		check(hud.pie.visible, "clique na geladeira abre menu")
		await shot("08_menu_geladeira")
		var option: Button = by_text("Fazer um lanche", hud.pie)
		if option != null:
			await press(option, "Fazer um lanche")
			var who: ResidentState = SimWorld.sim.residents[GameState.selected_uid]
			check(who.queue.any(func(a: SimAction) -> bool: return a.interaction_id == "int.fridge.snack"), "lanche na fila")
		else:
			await tap(KEY_ESCAPE)
	# Espaço troca de morador; retratos.
	var first: int = GameState.selected_uid
	await tap(KEY_SPACE)
	check(GameState.selected_uid != first, "Espaço troca de morador")
	await tap(KEY_4)
	check(GameClock.speed_index == 4, "tecla 4 = ultra")
	var before: int = GameClock.absolute_minute
	await seconds(20.0)
	check(GameClock.absolute_minute > before + 300, "ultra anda o tempo (%d min em 20 s)" % (GameClock.absolute_minute - before))
	print("      FPS em ultra: ", Engine.get_frames_per_second())
	await shot("09_ultra")
	print("      ", summary())
	await tap(KEY_1)
	for day: int in 3:
		await advance(1440)
		(main.get("camera") as DollhouseCamera).frame(Vector3(10.5, 0, 8), 18.0, 25.0)
		await shot("10_dia_%d" % day)
		print("      (relógio adiantado) ", summary())


func _phase_load() -> void:
	var menu: GameMenu = main.get("menu")
	check(menu.is_open(), "reabre no menu inicial")
	check(by_text("Continuar", menu) != null, "há 'Continuar'")
	await shot("30_menu_reaberto")
	var saved: String = FileAccess.get_file_as_string(out.path_join("estado_fechar.json"))
	var view: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(out.path_join("vista_fechar.json")))
	await press(by_text("Continuar", menu), "Continuar")
	await seconds(1.0)
	check(not menu.is_open(), "continuar carrega")
	await tap(KEY_P)
	if GameClock.speed_index != 0:
		await tap(KEY_P)
	check(GameClock.absolute_minute >= int(view["minuto"]) and GameClock.absolute_minute - int(view["minuto"]) < 5,
			"relógio igual (%d x %d)" % [GameClock.absolute_minute, int(view["minuto"])])
	check(GameState.selected_uid == int(view["sel"]), "seleção igual")
	await shot("31_continuado")
	print("      ", summary())
	# Carregar o slot 1 pela tela e comparar o mundo inteiro.
	await press(by_name("menu_button", main.get("hud")), "☰ Menu")
	await seconds(0.5)
	await press(by_text("Carregar", menu), "Carregar")
	await shot("32_lista_saves")
	var card: Node = menu.find_child("slot_1", true, false)
	await press(by_text("Carregar", card), "Carregar slot 1")
	await seconds(0.3)
	check(not menu.is_open(), "slot 1 carregado")
	_compare(FileAccess.get_file_as_string(out.path_join("estado_slot1.json")), state(), "slot 1")
	# Automático: carregar e comparar.
	await press(by_name("menu_button", main.get("hud")), "☰ Menu")
	await seconds(0.5)
	await press(by_text("Carregar", menu), "Carregar")
	card = menu.find_child("auto", true, false)
	await press(by_text("Carregar", card), "Carregar automático")
	await seconds(0.3)
	print("      automático em ", GameClock.time_text(), " / slot mais novo na lista: ", SaveManager.store.list()[0]["slot"])
	# Continua jogando.
	await tap(KEY_3)
	await seconds(5.0)
	await tap(KEY_4)
	await seconds(15.0)
	await tap(KEY_1)
	await advance(2 * 1440)
	await shot("33_dois_dias_depois")
	print("      ", summary())
	# F5 / F9
	await tap(KEY_P)
	if GameClock.speed_index != 0:
		await tap(KEY_P)
	await tap(KEY_F5)
	await seconds(0.5)
	var at_save: String = state()
	await advance(200)
	await tap(KEY_F9)
	await seconds(0.5)
	_compare(at_save, state(), "F5/F9")


func _compare(a: String, b: String, what: String) -> void:
	if a == b:
		check(true, "mundo idêntico após carregar: " + what)
		return
	var at: int = 0
	while at < mini(a.length(), b.length()) and a[at] == b[at]:
		at += 1
	check(false, "mundo difere após carregar (%s) em %d: ...%s... x ...%s..." % [what, at,
			a.substr(maxi(at - 150, 0), 300), b.substr(maxi(at - 150, 0), 300)])
