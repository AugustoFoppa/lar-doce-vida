extends GdUnitTestSuite
## A loja cabe em 1280x720, busca em todas as abas e mostra as cores.


func after_test() -> void:
	GameState.set_mode(GameState.Mode.LIVE)
	GameClock.set_speed(1)


func test_search_tabs_colors_and_size() -> void:
	SimWorld.new_world(5)
	var main: Node3D = auto_free((load("res://scenes/main.tscn") as PackedScene).instantiate())
	add_child(main)
	await get_tree().process_frame
	GameState.set_mode(GameState.Mode.BUY)
	var shop: ShopPanel = (main.get("editor") as EditController).shop
	var root: Control = (main.get("hud") as LiveHud).get("_root")
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.size = Vector2(1280, 720)
	for index: int in (ContentDB.config("config.shop")["tabs"] as Array).size():
		shop.show_tab(index)
		await get_tree().process_frame
		await get_tree().process_frame
		var rect: Rect2 = shop.get_global_rect()
		assert_bool(rect.position.x >= 0 and rect.end.x <= 1281 and rect.end.y <= 721).override_failure_message(str(rect)).is_true()
		assert_float(rect.size.y).is_less(330.0)
	var found: Array = shop.search("violao").map(func(d: ObjectDef) -> String: return d.id)
	assert_array(found).contains(["obj.guitar"])
	shop.show_colors(ContentDB.object("obj.sofa.basic"), 0)
	assert_object(shop.find_child("color_7", true, false)).is_not_null()
