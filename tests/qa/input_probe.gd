extends Node
## Teste de entrada COM janela (não roda em headless):
##   godot --path . res://tests/qa/input_probe.tscn -- --out=C:/pasta/capturas
## Atenção: usa F5/F9 (slot 0). Rode com APPDATA apontando para uma pasta temporária.

var _main: Node3D
var _out: String = "user://qa_shots"
var _fails: Array[String] = []
var _sim_world: Node
var _clock: Node
var _state: Node


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("OK    " if ok else "FALHA ") + what)
	if not ok:
		_fails.append(what)


func _frames(count: int = 4) -> void:
	for i: int in count:
		await get_tree().process_frame


func _seconds(value: float) -> void:
	await get_tree().create_timer(value).timeout


func _shot(file: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(file + ".png"))


func _mouse(position: Vector2, pressed: bool, index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)


func _motion(position: Vector2, relative: Vector2 = Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = relative
	Input.parse_input_event(event)


func _click(position: Vector2) -> void:
	_motion(position)
	await _frames(1)
	_mouse(position, true)
	await _frames(2)
	_mouse(position, false)
	await _frames(3)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frames(2)
	_key(code, false)
	await _frames(3)


func _buttons(node: Node, result: Array[Button] = []) -> Array[Button]:
	for child: Node in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Button and (child as Button).is_visible_in_tree():
			result.append(child)
		_buttons(child, result)
	return result


func _button(node: Node, text: String) -> Button:
	for button: Button in _buttons(node):
		if button.text.begins_with(text):
			return button
	return null


func _press(button: Button) -> void:
	await _click(button.get_global_rect().get_center())


func _screen(point: Vector3) -> Vector2:
	return (_main.get("camera") as DollhouseCamera).camera.unproject_position(point)


func _run() -> void:
	_sim_world = get_node("/root").get_node("SimWorld")
	_clock = get_node("/root").get_node("GameClock")
	_state = get_node("/root").get_node("GameState")
	_sim_world.call("new_world", 5)
	_clock.call("set_speed", 0)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await _seconds(1.0)
	var sim: WorldSim = _sim_world.get("sim")
	var who: ResidentState = sim.residents.values()[0]
	var hud: LiveHud = _main.get("hud")
	var pie: PieMenu = hud.pie
	var camera: DollhouseCamera = _main.get("camera")
	await _shot("01_inicio")

	# Clique real no objeto -> menu -> opção -> fila -> cancelar pelo ×.
	who.needs["need.hunger"] = 40.0
	var fridge: ObjectState = sim.lot.find_object("obj.fridge.basic")
	await _click(_screen(fridge.world_center() + Vector3(0, 1.2, 0)))
	_check(pie.visible, "clique na geladeira abre o menu")
	await _shot("02_menu_geladeira")
	var option: Button = _button(pie, "Fazer um lanche")
	_check(option != null, "menu tem 'Fazer um lanche'")
	if option != null:
		await _press(option)
	_check(who.queue.size() == 1, "escolher a opção com o mouse enfileira")
	_check(not pie.visible, "menu fecha após escolher")
	var chip: Button = _button(hud, "Fazer um lanche")
	_check(chip != null, "fila mostra a ação")
	if chip != null:
		await _press(chip)
	_check(who.queue.is_empty(), "clicar no × da fila cancela")

	# Fechar menu: clique fora e Esc.
	await _click(_screen(fridge.world_center() + Vector3(0, 1.2, 0)))
	await _click(Vector2(1240, 300))
	_check(not pie.visible, "clique fora fecha o menu sem reabrir")
	await _click(_screen(fridge.world_center() + Vector3(0, 1.2, 0)))
	await _tap(KEY_ESCAPE)
	_check(not pie.visible, "Esc fecha o menu")

	# Clique no HUD não age no mundo.
	await _click(Vector2(700, 660))
	_check(not pie.visible, "clique no painel de necessidades não abre menu do chão")

	# Teclas de velocidade e botões.
	for entry: Array in [[KEY_1, 1], [KEY_2, 2], [KEY_3, 3], [KEY_4, 4], [KEY_P, 0], [KEY_P, 1], [KEY_0, 0]]:
		await _tap(entry[0])
		_check(_clock.get("speed_index") == entry[1], "tecla %s -> velocidade %d" % [OS.get_keycode_string(entry[0]), entry[1]])
	for entry: Array in [["1x", 1], ["Ultra", 4], ["Pausa", 0]]:
		await _press(_button(hud, entry[0]))
		_check(_clock.get("speed_index") == entry[1], "botão %s" % entry[0])
	var level: int = sim.autonomy_level
	await _press(_button(hud, "Autonomia"))
	_check(sim.autonomy_level == (level + 1) % 3, "botão de autonomia alterna")
	sim.autonomy_level = WorldSim.Autonomy.OFF

	# Ordens em sequência pelo mouse, depois "Parar tudo" clicando no próprio morador.
	who.needs["need.hunger"] = 40.0
	who.needs["need.hygiene"] = 40.0
	who.needs["need.fun"] = 40.0
	for entry: Array in [["obj.fridge.basic", "Fazer um lanche", 1.2], ["obj.shower.basic", "Tomar banho", 1.2], ["obj.tv.basic", "Assistir TV", 0.9]]:
		var state: ObjectState = sim.lot.find_object(entry[0])
		await _click(_screen(state.world_center() + Vector3(0, entry[2], 0)))
		var found: Button = _button(pie, entry[1]) if pie.visible else null
		_check(found != null, "menu de %s clicável na vista inicial" % entry[0])
		if found != null:
			await _press(found)
		else:
			await _tap(KEY_ESCAPE)
	_check(who.queue.size() == 3, "três ordens na fila (veio %d)" % who.queue.size())
	await _shot("03_fila")
	await _click(_screen(Vector3(who.position.x, 1.2, who.position.y)))
	var stop: Button = _button(pie, "Parar tudo") if pie.visible else null
	_check(stop != null, "clicar no morador oferece Parar tudo")
	if stop != null:
		await _press(stop)
	_check(who.queue.is_empty(), "Parar tudo esvazia a fila")

	# F5/F9 no meio da ação.
	sim.order(who.uid, "int.shower.take", sim.lot.find_object("obj.shower.basic").uid)
	for i: int in 4:
		_clock.call("step_minute")
	await _frames()
	var saved: String = JSON.stringify(sim.to_dict())
	await _tap(KEY_F5)
	for i: int in 30:
		_clock.call("step_minute")
	await _tap(KEY_F9)
	_check(JSON.stringify(sim.to_dict()) == saved, "F5/F9 volta ao meio da ação")
	await _shot("04_apos_carregar")
	who = sim.residents.values()[0]
	_check(_button(hud, "Tomar banho") != null or _button(hud, "A caminho: Tomar banho") != null, "fila reaparece após carregar")
	sim.cancel(who.uid, who.current().uid)

	# Câmera: limites por roda, teclado e arrasto.
	for i: int in 60:
		_mouse(Vector2(640, 300), true, MOUSE_BUTTON_WHEEL_UP)
		_mouse(Vector2(640, 300), false, MOUSE_BUTTON_WHEEL_UP)
	await _seconds(0.8)
	_check(is_equal_approx(camera.distance, 5.0) and absf(rad_to_deg(-camera.camera.rotation.x) - 35.0) < 0.1, "zoom perto para em 5 m / 35 graus (%.2f, %.2f)" % [camera.distance, rad_to_deg(-camera.camera.rotation.x)])
	await _shot("05_zoom_perto")
	for i: int in 60:
		_mouse(Vector2(640, 300), true, MOUSE_BUTTON_WHEEL_DOWN)
		_mouse(Vector2(640, 300), false, MOUSE_BUTTON_WHEEL_DOWN)
	await _seconds(0.8)
	_check(is_equal_approx(camera.distance, 30.0) and absf(rad_to_deg(-camera.camera.rotation.x) - 70.0) < 0.1, "zoom longe para em 30 m / 70 graus")
	await _shot("06_zoom_longe")
	for code: Key in [KEY_A, KEY_W, KEY_D, KEY_S]:
		_key(code, true)
		await _seconds(3.2)
		_key(code, false)
		_check(camera.bounds.grow(0.001).has_point(Vector2(camera.target.x, camera.target.z)), "pan %s fica no lote %s" % [OS.get_keycode_string(code), camera.target])
	camera.frame(Vector3(10, 0, 8), 15.5, 0.0)
	await _tap(KEY_Q)
	_check(is_equal_approx(camera.yaw_degrees, -45.0), "Q gira -45 (%.1f)" % camera.yaw_degrees)
	await _tap(KEY_E)
	await _tap(KEY_E)
	_check(is_equal_approx(camera.yaw_degrees, 45.0), "E gira +45 (%.1f)" % camera.yaw_degrees)

	# Arrasto com botão direito soltando em cima do HUD.
	_mouse(Vector2(640, 300), true, MOUSE_BUTTON_RIGHT)
	await _frames()
	_motion(Vector2(700, 660), Vector2(60, 360))
	await _frames()
	_mouse(Vector2(700, 660), false, MOUSE_BUTTON_RIGHT)
	await _frames()
	var yaw: float = camera.yaw_degrees
	_motion(Vector2(500, 300), Vector2(-200, 0))
	await _frames()
	_check(is_equal_approx(camera.yaw_degrees, yaw), "soltar o botão direito sobre o HUD encerra o arrasto")

	# Dois moradores: Espaço, clique no outro, opção Ocupado.
	camera.frame(Vector3(10.5, 0, 8.9), 15.5, 25.0)
	var other: ResidentState = sim.add_resident("Beto", Vector2i(11, 7))
	await _seconds(0.5)
	await _tap(KEY_SPACE)
	_check(_state.get("selected_uid") == other.uid, "Espaço passa ao próximo morador")
	await _tap(KEY_SPACE)
	_check(_state.get("selected_uid") == who.uid, "Espaço volta ao primeiro")
	other.needs["need.hygiene"] = 30.0
	who.needs["need.hygiene"] = 30.0
	sim.order(other.uid, "int.shower.take", sim.lot.find_object("obj.shower.basic").uid)
	for i: int in 3:
		_clock.call("step_minute")
	await _frames()
	var shower_uid: int = sim.lot.find_object("obj.shower.basic").uid
	for option_data: Dictionary in sim.menu_for(who.uid, shower_uid):
		print("      chuveiro ocupado, menu do outro morador: ", option_data)
	_check((sim.menu_for(who.uid, shower_uid)[0] as Dictionary)["enabled"], "com o chuveiro ocupado o jogador ainda consegue mandar esperar a vez")
	hud.pie.open(Vector2(640, 300), "Chuveiro", sim.menu_for(who.uid, shower_uid))
	await _shot("07_ocupado")
	await _tap(KEY_ESCAPE)

	# Janela menor.
	DisplayServer.window_set_size(Vector2i(800, 600))
	await _seconds(0.6)
	await _shot("08_janela_800x600")

	print("FALHAS: ", _fails.size())
	get_tree().quit(1 if not _fails.is_empty() else 0)
