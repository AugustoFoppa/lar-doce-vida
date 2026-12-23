extends Node
## Carga: 8 moradores e 250 objetos. Mede abertura, salvar, carregar e FPS.
##   godot --path . res://tests/qa/fps_carga.tscn -- --out=C:/pasta


func _ready() -> void:
	print("abertura até a primeira cena: %d ms" % Time.get_ticks_msec())
	_run.call_deferred()


func _run() -> void:
	var out: String = "user://qa"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var draft := FamilyDraft.new(ContentDB.library, 9)
	for i: int in 7:
		draft.add_random()
	SaveManager.new_game(9, "lot.sunflower", draft.spec)
	var sim: WorldSim = SimWorld.sim
	var extras: Array[String] = ["obj.plant", "obj.lamp.floor", "obj.seat.stool", "obj.plant.tall"]
	extras.assign(extras.filter(func(id: String) -> bool: return ContentDB.library.objects.has(id)))
	if extras.is_empty():
		for def: ObjectDef in ContentDB.library.objects.values():
			if def.footprint == Vector2i.ONE and extras.size() < 6 and def.price > 0:
				extras.append(def.id)
	var size: Vector2i = sim.lot.grid.size
	for y: int in size.y:
		for x: int in size.x:
			if sim.lot.objects.size() >= 250:
				break
			# Só nas beiradas, para não fechar a casa.
			if (x > 2 and x < size.x - 3 and y > 2 and y < size.y - 3) or (x + y) % 1 != 0:
				continue
			var def: ObjectDef = ContentDB.object(extras[(x + y) % extras.size()])
			if sim.editor.check_place(def.id, Vector2i(x, y), 0).is_empty():
				sim.lot.place_object(def, sim.new_uid(), Vector2i(x, y), 0)
	sim.lot_changed([])
	var main: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var path: String = out.path_join("carga.json")
	var start: int = Time.get_ticks_msec()
	SaveManager.save_game(path)
	print("salvar: %d ms" % (Time.get_ticks_msec() - start))
	start = Time.get_ticks_msec()
	var error: String = SaveManager.load_game(path)
	print("  dados e cena: %d ms" % (Time.get_ticks_msec() - start))
	await get_tree().process_frame
	print("  primeiro quadro: %d ms" % (Time.get_ticks_msec() - start))
	await get_tree().process_frame
	print("carregar: %d ms %s" % [Time.get_ticks_msec() - start, error])
	sim = SimWorld.sim
	GameState.select(sim.household_members()[0].uid)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var camera: DollhouseCamera = main.get("camera")
	print("moradores %d, objetos %d, janela %s" % [sim.household_members().size(), sim.lot.objects.size(),
			DisplayServer.window_get_size()])
	for setup: Array in [["perto, 1x", 12.0, 1], ["casa, 1x", 22.0, 1], ["longe, 1x", 32.0, 1], ["casa, ultra", 22.0, 4]]:
		camera.frame(Vector3(size.x * 0.5, 0, size.y * 0.5), float(setup[1]), 25.0)
		GameClock.set_speed(int(setup[2]))
		await get_tree().create_timer(2.0).timeout
		var times: Array[float] = []
		var last: int = Time.get_ticks_usec()
		var until: int = last + 6_000_000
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
		get_viewport().get_texture().get_image().save_png(out.path_join("carga_%d_%d.png" % [int(setup[1]), int(setup[2])]))
	get_tree().quit(0)
