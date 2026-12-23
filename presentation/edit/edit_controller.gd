class_name EditController
extends Node3D
## Mouse e teclado dos modos de edição: transforma a tela em comandos do LotEditor.

var camera: DollhouseCamera
var lot_view: LotView
var hud: LiveHud
var shop := ShopPanel.new()
var build := BuildTools.new()

## Objeto escolhido no catálogo (compra) ou pego do lote (mover).
var placing: String = ""
var moving_uid: int = 0
var rotation_steps: int = 0
var color: int = 0  ## variação de cor do que está sendo comprado
## Conta-gotas armado: o próximo clique copia.
var dropping: bool = false

var _ghost := Ghost.new()
var _hover := Vector2i(-999, -999)
var _ghost_key: String = ""
var _reason: String = ""
var _grab_screen := Vector2(-1000, -1000)


func _init() -> void:
	add_child(_ghost)
	add_child(build)


func setup() -> void:
	hud.add_edit_panel(shop)
	build.controller = self
	build.setup()
	shop.chosen.connect(start_placing)
	shop.rotate_requested.connect(rotate_piece.bind(1))
	shop.sell_requested.connect(sell_held)
	shop.undo_requested.connect(undo)
	shop.redo_requested.connect(redo)
	shop.color_chosen.connect(choose_color)
	shop.eyedropper_requested.connect(arm_eyedropper)
	EventBus.mode_changed.connect(func(_mode: int) -> void: cancel())
	EventBus.world_loaded.connect(cancel)


func _process(_delta: float) -> void:
	# A prévia é desenhada na grade plana; no 1º andar ela sobe junto.
	_ghost.position = Vector3(0, lot_view.level * LotGrid.FLOOR_HEIGHT,
			-lot_view.level * SimWorld.active_lot.grid.level_offset)
	var buying: bool = GameState.mode == GameState.Mode.BUY
	shop.visible = buying
	_ghost.visible = buying
	if not buying:
		return
	var status: String = "Clique num móvel para copiar." if dropping else "Escolha um item ou clique num objeto."
	var def_id: String = _held_def()
	if not def_id.is_empty():
		var def: ObjectDef = ContentDB.object(def_id)
		status = def.display_name
		var held: ObjectState = SimWorld.sim.lot.objects.get(moving_uid)
		if held != null and not held.label.is_empty():
			status = held.label
		if moving_uid != 0:
			var value: int = SimWorld.sim.editor.sell_value(moving_uid)
			status += " — tirar: " + TopBar.money(-value) if value < 0 else " — venda: " + TopBar.money(value)
		if not _reason.is_empty():
			status += " — " + _reason
	shop.refresh(placing, status, moving_uid != 0)
	shop.show_colors(ContentDB.object(def_id) if not def_id.is_empty() else null, _held_color())
	_refresh_ghost()


## Devolve true se o evento foi consumido.
func handle(event: InputEvent) -> bool:
	if GameState.mode == GameState.Mode.LIVE:
		return false
	if event.is_action_pressed(&"eyedropper"):
		eyedrop(get_viewport().get_mouse_position())
		return true
	if GameState.mode == GameState.Mode.BUILD:
		return build.handle(event)
	var motion := event as InputEventMouseMotion
	if motion != null:
		hover_at(motion.position)
		return false
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			press(button.position)
		else:
			release(button.position)
		return true
	if event.is_action_pressed(&"rotate_piece_left"):
		rotate_piece(-1)
	elif event.is_action_pressed(&"rotate_piece_right"):
		rotate_piece(1)
	elif event.is_action_pressed(&"delete_piece"):
		sell_held()
	elif event.is_action_pressed(&"redo"):
		redo()
	elif event.is_action_pressed(&"undo"):
		undo()
	elif event.is_action_pressed(&"close_menu"):
		if _held_def().is_empty():
			GameState.set_mode(GameState.Mode.LIVE)
		else:
			cancel()
	else:
		return false
	return true


func start_placing(def_id: String) -> void:
	cancel()
	placing = def_id


func arm_eyedropper() -> void:
	cancel()
	dropping = true


## Copia o que está sob o cursor: móvel (e a cor) na compra; piso, pintura,
## porta ou janela na obra.
func eyedrop(screen: Vector2) -> void:
	dropping = false
	if GameState.mode == GameState.Mode.BUILD:
		build.eyedrop(screen)
		return
	var uid: int = object_at(screen)
	if uid == 0:
		hud.toast("Aponte para um móvel.")
		return
	var state: ObjectState = SimWorld.active_lot.objects[uid]
	start_placing(state.def_id)
	color = state.color
	rotation_steps = state.rotation
	shop.show_tab_of(ContentDB.object(state.def_id))


func choose_color(index: int) -> void:
	if moving_uid != 0:
		_report(SimWorld.sim.editor.recolor(moving_uid, index))
	else:
		color = index


func _held_color() -> int:
	var state: ObjectState = SimWorld.active_lot.objects.get(moving_uid)
	return state.color if state != null else color


func cancel() -> void:
	dropping = false
	color = 0
	if moving_uid != 0 and lot_view.object_views.has(moving_uid):
		lot_view.object_views[moving_uid].visible = true
	placing = ""
	moving_uid = 0
	_reason = ""
	_ghost_key = ""
	_ghost.clear()


func rotate_piece(steps: int) -> void:
	rotation_steps = posmod(rotation_steps + steps, 4)


func sell_held() -> void:
	if moving_uid == 0:
		return
	var value: int = SimWorld.sim.editor.sell_value(moving_uid)
	var uid: int = moving_uid
	var error: String = SimWorld.sim.editor.sell(uid)
	if _report(error):
		moving_uid = 0
		cancel()
		AudioManager.play("sell")
		hud.toast("Vendido por %s." % TopBar.money(value))


func undo() -> void:
	cancel()
	_report(SimWorld.sim.editor.undo())


func redo() -> void:
	cancel()
	_report(SimWorld.sim.editor.redo())


func hover_at(screen: Vector2) -> void:
	var def_id: String = _held_def()
	if def_id.is_empty():
		return
	var point: Variant = ground_point(screen)
	if point == null:
		return
	var def: ObjectDef = ContentDB.object(def_id)
	if def.on_wall:
		_snap_to_wall(point as Vector3)
		return
	_hover = cell_for(def, point as Vector3, rotation_steps)


## Quadro: célula sob o cursor, virado de costas para a parede mais próxima.
func _snap_to_wall(point: Vector3) -> void:
	var cell := Vector2i(floori(point.x), floori(point.z))
	var best: float = INF
	for turn: int in 4:
		var edge: Vector3i = LotEdges.between(cell, cell + LotEditor.behind(turn))
		if not SimWorld.active_lot.walls.has(edge):
			continue
		var distance: float = LotEdges.center(edge).distance_to(Vector2(point.x, point.z))
		if distance < best:
			best = distance
			rotation_steps = turn
	_hover = cell


func press(screen: Vector2) -> void:
	_grab_screen = Vector2(-1000, -1000)
	if dropping:
		eyedrop(screen)
		return
	hover_at(screen)
	if not _held_def().is_empty():
		_drop()
		return
	var uid: int = object_at(screen)
	if uid != 0:
		pick_up(uid)
		_grab_screen = screen


## Arrastar também move: soltar longe de onde pegou larga o objeto.
func release(screen: Vector2) -> void:
	if moving_uid != 0 and _grab_screen.x > -999 and screen.distance_to(_grab_screen) > 12.0:
		hover_at(screen)
		_drop()
	_grab_screen = Vector2(-1000, -1000)


func pick_up(uid: int) -> void:
	cancel()
	if SimWorld.sim.object_in_use(uid):
		hud.toast("Em uso.")
		return
	var state: ObjectState = SimWorld.active_lot.objects[uid]
	moving_uid = uid
	rotation_steps = state.rotation
	_hover = state.cell


## uid do objeto sob o ponto, ou 0 (inclui tapetes).
func object_at(screen: Vector2) -> int:
	var views: Array[ResidentView] = []
	var lot: LotState = SimWorld.active_lot
	var hit: Dictionary = Picker.pick(camera.camera, screen, lot_view, views, lot)
	if str(hit.get("type", "")) == "object":
		return int(hit["uid"])
	if str(hit.get("type", "")) == "floor":
		for state: ObjectState in lot.objects.values():
			if hit["cell"] in LotGrid.footprint_cells(state.cell, state.footprint, state.rotation):
				return state.uid
	return 0


func ground_point(screen: Vector2) -> Variant:
	var origin: Vector3 = camera.camera.project_ray_origin(screen)
	var direction: Vector3 = camera.camera.project_ray_normal(screen)
	var level: int = lot_view.level
	var hit: Variant = Plane(Vector3.UP, level * LotGrid.FLOOR_HEIGHT).intersects_ray(origin, direction)
	return null if hit == null else SimWorld.active_lot.grid.view_to_flat(hit as Vector3, level)


## Canto do footprint para o objeto ficar centrado sob o cursor.
static func cell_for(def: ObjectDef, point: Vector3, rotation: int) -> Vector2i:
	var area: Vector2i = LotGrid.rotated_size(def.footprint, rotation)
	return Vector2i(roundi(point.x - area.x * 0.5), roundi(point.z - area.y * 0.5))


func _held_def() -> String:
	if moving_uid != 0:
		var state: ObjectState = SimWorld.active_lot.objects.get(moving_uid)
		return state.def_id if state != null else ""
	return placing


func _drop() -> void:
	var editor: LotEditor = SimWorld.sim.editor
	if moving_uid != 0:
		if _report(editor.move(moving_uid, _hover, rotation_steps)):
			AudioManager.play("place")
			cancel()
	elif _report(editor.buy(placing, _hover, rotation_steps, color)):
		AudioManager.play("buy")
		_ghost_key = ""


func _report(error: String) -> bool:
	if not error.is_empty():
		AudioManager.play("error")
		hud.toast(error + ".")
	return error.is_empty()


func _refresh_ghost() -> void:
	var def_id: String = _held_def()
	if def_id.is_empty() or _hover.x < -900:
		_ghost.clear()
		_ghost_key = ""
		return
	if moving_uid != 0 and lot_view.object_views.has(moving_uid):
		lot_view.object_views[moving_uid].visible = false
	var key: String = "%s:%s:%d:%d:%d:%d" % [def_id, _hover, rotation_steps, moving_uid,
			SimWorld.active_lot.revision, SimWorld.sim.funds]
	if key == _ghost_key:
		return
	_ghost_key = key
	_reason = SimWorld.sim.editor.check_place(def_id, _hover, rotation_steps, moving_uid)
	_ghost.show_object(ContentDB.object(def_id), _hover, rotation_steps, _reason.is_empty())
