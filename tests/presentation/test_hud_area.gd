extends GdUnitTestSuite
## O HUD do modo vivo ocupa no máximo 15% da tela em 1280x720.

const SCREEN := Vector2(1280, 720)


func after_test() -> void:
	GameClock.set_speed(1)


func _covered(hud: LiveHud) -> float:
	var rects: Array[Rect2] = []
	var root: Control = hud.get("_root")
	for node: Node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.is_visible_in_tree() and (control is PanelContainer or control is Button):
			rects.append(control.get_global_rect())
	var cells: int = 0
	for y: int in range(0, int(SCREEN.y), 4):
		for x: int in range(0, int(SCREEN.x), 4):
			var point := Vector2(x + 2, y + 2)
			if rects.any(func(r: Rect2) -> bool: return r.has_point(point)):
				cells += 16
	return cells / (SCREEN.x * SCREEN.y)


func test_live_hud_stays_small() -> void:
	SimWorld.new_world(5)
	GameClock.set_speed(0)
	var sim: WorldSim = SimWorld.sim
	sim.add_resident("Beto", Vector2i(11, 7))
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	var hud: LiveHud = main.get("hud")
	sim.order(sim.residents.keys()[0], "int.fridge.snack", sim.lot.find_object("obj.fridge.basic").uid)
	(hud.get("_root") as Control).set_anchors_preset(Control.PRESET_TOP_LEFT)
	(hud.get("_root") as Control).size = SCREEN
	for i: int in 5:
		await get_tree().process_frame
	var open: float = _covered(hud)
	print("HUD aberto: %.1f%%" % (open * 100.0))
	assert_float(open).is_less_equal(0.15)
	hud.set_collapsed(true)
	for i: int in 3:
		await get_tree().process_frame
	assert_float(_covered(hud)).is_less(open)
