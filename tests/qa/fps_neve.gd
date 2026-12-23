extends Node
## FPS numa cena cheia com neve (8 moradores, 3 bichos, Casa Girassol), e o
## limite de avisos na tela. Rode com janela e APPDATA temporário:
##   godot --path . res://tests/qa/fps_neve.tscn -- --out=C:/pasta

var out: String = "user://qa"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	var draft := FamilyDraft.new(ContentDB.library, 9)
	for i: int in 7:
		draft.add_random()
	draft.add_pet("dog")
	draft.add_pet("cat")
	draft.add_pet("dog")
	SaveManager.new_game(9, "lot.sunflower", draft.spec)
	var sim: WorldSim = SimWorld.sim
	sim.climate.locked = "winter"
	var day: int = 0
	while str(sim.climate.weather(day)["sky"]) != "snow":
		day += 1
	sim.minute = day * 1440 + 720
	GameClock.clock.reset(sim.minute)
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	GameState.select(sim.household_members()[0].uid)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var camera: DollhouseCamera = main.get("camera")
	print("moradores %d, bichos %d, céu %s, janela %s" % [sim.household_members().size(), sim.pets.pets.size(),
			sim.climate.sky(), DisplayServer.window_get_size()])
	for setup: Array in [["perto, 1x", 12.0, 1], ["casa, 1x", 20.0, 1], ["longe com telhado, 1x", 30.0, 1], ["casa, ultra", 20.0, 4]]:
		camera.frame(Vector3(12, 0, 9), float(setup[1]), 25.0)
		GameClock.set_speed(int(setup[2]))
		await get_tree().create_timer(3.0).timeout
		var times: Array[float] = []
		var last: int = Time.get_ticks_usec()
		var until: int = last + 8_000_000
		while last < until:
			await get_tree().process_frame
			var now: int = Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		var total: float = 0.0
		for t: float in times:
			total += t
		print("%s: média %.0f FPS, 1%% pior %.1f ms, máximo %.1f ms" % [setup[0], 1000.0 * times.size() / total,
				times[int(times.size() * 0.99)], times[-1]])
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("neve_%d_%d.png" % [int(setup[1]), int(setup[2])]))
	GameClock.set_speed(0)
	var hud: LiveHud = main.get("hud")
	for i: int in 12:
		hud.toast("Aviso de teste número %d" % i)
	await get_tree().create_timer(1.0).timeout
	var toasts: int = (hud.get("_toasts") as VBoxContainer).get_child_count()
	print("avisos na tela após 12 no mesmo quadro (limite 4): ", toasts)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("avisos.png"))
	get_tree().quit(0)
