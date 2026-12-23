extends GdUnitTestSuite
## Integração: a cena principal refletindo o núcleo, sem janela.

const SAVE := "user://test_saves/main_scene.json"


func after_test() -> void:
	DirAccess.remove_absolute(SAVE)
	GameClock.set_speed(1)


func _open() -> Node3D:
	SimWorld.new_world(5)
	GameClock.set_speed(0)
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	for i: int in 3:
		await get_tree().process_frame
	return main


func _screen_of(main: Node3D, point: Vector3) -> Vector2:
	return (main.get("camera") as DollhouseCamera).camera.unproject_position(point)


func _buttons(node: Node) -> Array[Button]:
	var result: Array[Button] = []
	for child: Node in node.get_children():
		if child is Button and not child.is_queued_for_deletion():
			result.append(child)
	return result


func test_click_menu_queue_and_cancel() -> void:
	var main: Node3D = await _open()
	var who: ResidentState = SimWorld.sim.residents.values()[0]
	var pie: PieMenu = (main.get("hud") as LiveHud).pie
	who.needs["need.hunger"] = 40.0
	var fridge: ObjectState = SimWorld.active_lot.find_object("obj.fridge.basic")
	main.call("click", _screen_of(main, fridge.world_center() + Vector3(0, 1.2, 0)))
	assert_bool(pie.visible).is_true()
	_buttons(pie)[0].pressed.emit()
	assert_bool(pie.visible).is_false()
	assert_str(who.current().interaction_id).is_equal("int.fridge.snack")
	assert_bool(SimWorld.sim.cancel(who.uid, who.current().uid)).is_true()
	assert_array(who.queue).is_empty()


func test_click_floor_and_second_resident() -> void:
	var main: Node3D = await _open()
	var pie: PieMenu = (main.get("hud") as LiveHud).pie
	var other: ResidentState = SimWorld.sim.add_resident("Beto", Vector2i(11, 7))
	await get_tree().process_frame
	main.call("click", _screen_of(main, Vector3(other.position.x, 1.2, other.position.y)))
	assert_bool(pie.visible).is_true()
	_buttons(pie)[0].pressed.emit()  # "Controlar Beto"
	assert_int(GameState.selected_uid).is_equal(other.uid)
	main.call("click", _screen_of(main, Vector3(10.5, 0, 4.5)))
	assert_bool(pie.visible).is_true()
	_buttons(pie)[0].pressed.emit()
	assert_str(other.current().interaction_id).is_equal("int.move.here")
	assert_vector(other.current().cell).is_equal(Vector2i(10, 4))


func test_views_follow_pause_and_survive_load() -> void:
	var main: Node3D = await _open()
	var who: ResidentState = SimWorld.sim.residents.values()[0]
	SimWorld.sim.order(who.uid, "int.move.here", 0, Vector2i(6, 5))
	GameClock.step_minute()
	await get_tree().process_frame
	var view: ResidentView = (main.get("people") as Node3D).get_child(0)
	assert_str(String(view.rig.animation)).is_equal("walk")
	assert_float(view.rig.speed_scale).is_equal(0.0)
	assert_int(SaveManager.save_game(SAVE)).is_equal(OK)
	assert_str(SaveManager.load_game(SAVE)).is_empty()
	GameClock.set_speed(3)
	for i: int in 3:
		await get_tree().process_frame
	assert_int((main.get("people") as Node3D).get_child_count()).is_equal(1)
	assert_float(((main.get("people") as Node3D).get_child(0) as ResidentView).rig.speed_scale).is_equal(ResidentView.MAX_ANIMATION_SPEED)


func test_interpolation_stays_on_the_path() -> void:
	var trail := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])
	var view: ResidentView = auto_free(ResidentView.new(ResidentState.new(), 1.0))
	assert_vector(view._along(trail, 0.25)[0]).is_equal(Vector3(0.5, 0, 0))
	assert_vector(view._along(trail, 0.75)[0]).is_equal(Vector3(1, 0, 0.5))
	# Na escada o boneco sobe em linha reta, sem passar pela faixa morta da grade.
	view.grid = LotGrid.new(Vector2i(20, 15))
	var climb := PackedVector2Array([Vector2(5.5, 5.5), Vector2(5.5, 2.5 + view.grid.level_offset)])
	assert_vector(view._along(climb, 0.5)[0]).is_equal(Vector3(5.5, LotGrid.FLOOR_HEIGHT * 0.5, 4.0))


func test_social_menu_balloon_portraits_and_visitor_views() -> void:
	var main: Node3D = await _open()
	var sim: WorldSim = SimWorld.sim
	sim.autonomy_level = WorldSim.Autonomy.OFF
	var me: ResidentState = sim.residents.values()[0]
	var other: ResidentState = sim.add_resident("Beto", Vector2i(11, 7))
	for i: int in 3:
		await get_tree().process_frame
	var hud: LiveHud = main.get("hud")
	assert_object(hud.find_child("portrait_%d" % other.uid, true, false)).is_not_null()
	main.call("click", _screen_of(main, Vector3(other.position.x, 1.2, other.position.y)))
	var labels: Array = _buttons(hud.pie).map(func(b: Button) -> String: return b.text)
	assert_array(labels).contains(["Controlar Beto", "Bater papo"])
	hud.pie.close()
	sim.order(me.uid, "int.social.chat", other.uid)
	for i: int in 30:
		GameClock.step_minute()
		if me.current() != null and me.current().phase == SimAction.Phase.PERFORMING:
			break
	GameClock.step_minute()  # o passo da chegada ainda mostra a caminhada
	await get_tree().process_frame
	var balloons: int = 0
	for view: ResidentView in (main.get("people") as Node3D).get_children():
		if view._balloon.visible:
			balloons += 1
	assert_int(balloons).is_equal(1)
	# Visitante aparece e some junto com o estado.
	sim.visitors.next_ring = sim.minute + 1
	GameClock.step_minute()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int((main.get("people") as Node3D).get_child_count()).is_equal(3)
	assert_bool(hud.doorbell.visible).is_true()
	sim.visitors.answer(false)
	for i: int in 70:
		GameClock.step_minute()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int((main.get("people") as Node3D).get_child_count()).is_equal(2)


func test_progress_panel_tabs_and_resident_away_is_hidden() -> void:
	var main: Node3D = await _open()
	var hud: LiveHud = main.get("hud")
	var who: ResidentState = SimWorld.sim.residents.values()[0]
	hud.progress.toggle()
	for tab: int in ProgressPanel.TABS.size():
		hud.progress.show_tab(tab)
		await get_tree().process_frame
		assert_bool(hud.progress.visible).is_true()
	who.off_lot = "work"
	who.away_until = SimWorld.sim.minute + 60
	await get_tree().process_frame
	var people: Node3D = main.get("people")
	assert_bool((people.get_child(0) as Node3D).visible).is_false()


func test_baby_view_romance_overlay_and_departure() -> void:
	var main: Node3D = await _open()
	var hud: LiveHud = main.get("hud")
	var sim: WorldSim = SimWorld.sim
	var first: ResidentState = sim.household_members()[0]
	sim.funds = 2000
	var baby: ResidentState = sim.life.adopt(first)
	GameState.select(baby.uid)
	for i: int in 2:
		await get_tree().process_frame
	assert_bool(sim.menu_for(baby.uid, sim.lot.find_object("obj.fridge.basic").uid)[0]["enabled"]).is_false()
	assert_bool((hud.find_child("romance_overlay", true, false) as Control).visible).is_false()
	sim.life.memorial.append({"name": "Vó", "appearance": first.appearance.to_dict()})
	sim.life.ghost = {"index": 0, "until": sim.minute + 30}
	await get_tree().process_frame
	# Quem parte some da cena e a seleção passa a outro morador.
	sim.residents.erase(baby.uid)
	for i: int in 2:
		await get_tree().process_frame
	assert_int(GameState.selected_uid).is_equal(first.uid)
