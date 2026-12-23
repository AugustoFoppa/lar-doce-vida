class_name BuildTools
extends Node3D
## Ferramentas do modo obra: arraste no mundo vira um comando do LotEditor.
## A prévia usa o mesmo comando com `preview`, então custo e erro são os reais.

const WALL_TOOLS: Array[StringName] = [&"wall", &"room", &"fence"]

var controller: EditController
var panel := BuildPanel.new()
var tool: StringName = &"wall"

var _ghost := Ghost.new()
var _floor: String = ""
var _paint: String = ""
var _opening: Dictionary[StringName, String] = {&"door": "opening.door_wood", &"window": "opening.window_small"}
var _fence: String = "fence"
var _room: String = "room.bedroom.couple"
var _turn: int = 0
var _dragging: bool = false
var _from := Vector2i.ZERO  ## vértice (parede/cômodo/marreta) ou célula (piso)
var _to := Vector2i.ZERO
var _from_screen := Vector2.ZERO
var _screen := Vector2.ZERO
var _shift: bool = false
var _result: Dictionary = {}


func _init() -> void:
	add_child(_ghost)


func setup() -> void:
	controller.hud.add_edit_panel(panel)
	_floor = str(ContentDB.config("config.build").get("default_floor", ""))
	_paint = str(ContentDB.config("config.build").get("default_paint", ""))
	panel.tool_chosen.connect(choose_tool)
	panel.option_chosen.connect(_on_option)
	panel.undo_requested.connect(controller.undo)
	panel.redo_requested.connect(controller.redo)
	panel.eyedropper_requested.connect(controller.arm_eyedropper)
	EventBus.mode_changed.connect(func(_mode: int) -> void: cancel())
	EventBus.world_loaded.connect(cancel)
	choose_tool(&"wall")


func _process(_delta: float) -> void:
	_ghost.position = Vector3(0, controller.lot_view.level * LotGrid.FLOOR_HEIGHT,
			-controller.lot_view.level * SimWorld.active_lot.grid.level_offset)
	var active: bool = GameState.mode == GameState.Mode.BUILD
	panel.visible = active
	_ghost.visible = active
	if not active:
		return
	var status: String = "Clique em piso, parede, porta ou janela para copiar." if controller.dropping \
			else BuildPanel.HINTS[tool]
	if not _result.is_empty():
		var cost: int = _result["cost"]
		if not str(_result["error"]).is_empty():
			status = str(_result["error"]) + "."
		elif cost >= 0:
			status = "Custo: " + TopBar.money(cost)
		else:
			status = "Você recebe: " + TopBar.money(-cost)
	panel.refresh(status)


func handle(event: InputEvent) -> bool:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_shift = motion.shift_pressed
		hover(motion.position)
		return false
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_shift = button.shift_pressed
		if button.pressed:
			press(button.position)
		else:
			release(button.position)
		return true
	if tool == &"prefab" and (event.is_action_pressed(&"rotate_piece_left") or event.is_action_pressed(&"rotate_piece_right")):
		rotate_room(1 if event.is_action_pressed(&"rotate_piece_right") else -1)
		return true
	if event.is_action_pressed(&"redo"):
		controller.redo()
	elif event.is_action_pressed(&"undo"):
		controller.undo()
	elif event.is_action_pressed(&"close_menu"):
		if _dragging:
			cancel()
		else:
			GameState.set_mode(GameState.Mode.LIVE)
	else:
		return false
	return true


func choose_tool(value: StringName) -> void:
	cancel()
	tool = value
	panel.show_tool(tool, _selected_option())


func rotate_room(steps: int) -> void:
	_turn = posmod(_turn + steps, 4)
	_update()


func cancel() -> void:
	_dragging = false
	_result = {}
	_ghost.clear()


## Conta-gotas: pega o piso, a pintura, a porta/janela ou o móvel sob o cursor.
func eyedrop(screen: Vector2) -> void:
	_screen = screen
	var lot: LotState = SimWorld.active_lot
	var wall: Dictionary = _wall_under()
	if not wall.is_empty():
		var edge: Vector3i = wall["edge"]
		if lot.openings.has(edge):
			var id: String = lot.openings[edge]
			var kind: StringName = StringName(ContentDB.library.openings[id].kind)
			choose_tool(kind)
			_on_option(id)
			return
		var paints: Dictionary = lot.walls[edge]
		var painted: String = str(paints.get("a" if wall["side"] == LotEdges.SIDE_A else "b", ""))
		if not painted.is_empty():
			choose_tool(&"paint")
			_on_option(painted)
			return
	var point: Variant = controller.ground_point(screen)
	if point != null:
		var cell: Vector2i = lot.grid.world_to_cell(point as Vector3)
		if lot.floors.has(cell):
			var floor_id: String = lot.floors[cell]
			choose_tool(&"floor")
			_on_option(floor_id)
			return
	controller.hud.toast("Não há nada para copiar aí.")


func press(screen: Vector2) -> void:
	if controller.dropping:
		controller.eyedrop(screen)
		return
	var point: Variant = controller.ground_point(screen)
	if point == null:
		return
	_from_screen = screen
	_screen = screen
	_from = _grid_point(point as Vector3)
	_to = _from
	_dragging = true
	_update()


func hover(screen: Vector2) -> void:
	var point: Variant = controller.ground_point(screen)
	if point == null:
		return
	_screen = screen
	_to = _grid_point(point as Vector3)
	if not _dragging:
		_from = _to
		_from_screen = screen
	_update()


func release(screen: Vector2) -> void:
	if not _dragging:
		return
	hover(screen)
	_dragging = false
	var command: Callable = _command()
	if command.is_valid():
		var result: Dictionary = command.call(false)
		var error: String = result["error"]
		# Um clique sem arrastar não é erro para parede e cômodo.
		if not error.is_empty() and not (tool in WALL_TOOLS and _from == _to):
			AudioManager.play("error")
			controller.hud.toast(error + ".")
		elif error.is_empty():
			AudioManager.play("place")
	_result = {}
	_ghost.clear()


## Para as capturas: mostra a prévia de um arraste entre dois vértices.
func preview_drag(from: Vector2i, to: Vector2i) -> void:
	_from = from
	_to = to
	_dragging = true
	_update()


func _on_option(id: String) -> void:
	if id == "see_roof":
		GameState.show_roof = not GameState.show_roof
		panel.show_tool(tool, "")
		return
	if tool == &"roof":
		var roof: Dictionary = SimWorld.active_lot.roof
		var type: String = id.trim_prefix("type:") if id.begins_with("type:") else str(roof["type"])
		var paint: String = id.trim_prefix("color:") if id.begins_with("color:") else str(roof["color"])
		var result: Dictionary = SimWorld.sim.editor.set_roof(type, paint)
		if not str(result["error"]).is_empty():
			controller.hud.toast(str(result["error"]) + ".")
		panel.show_tool(tool, "")
		return
	match tool:
		&"room", &"floor":
			_floor = id
		&"paint":
			_paint = id
		&"fence":
			_fence = id
		&"prefab":
			_room = id
		_:
			_opening[tool] = id
	panel.show_tool(tool, id)


func _selected_option() -> String:
	match tool:
		&"room", &"floor":
			return _floor
		&"paint":
			return _paint
		&"door", &"window":
			return _opening[tool]
		&"fence":
			return _fence
		&"prefab":
			return _room
	return ""


## Canto do cômodo pronto, centrado sob o cursor.
func _room_origin() -> Vector2i:
	var data: Dictionary = ContentDB.library.rooms[_room]
	var size := Vector2i(int(data["size"][0]), int(data["size"][1]))
	if _turn % 2 == 1:
		size = Vector2i(size.y, size.x)
	@warning_ignore("integer_division")
	return _to - size / 2


## Vértice para paredes; célula para o resto.
func _grid_point(point: Vector3) -> Vector2i:
	var size: Vector2i = SimWorld.active_lot.grid.size
	var first: int = controller.lot_view.level * SimWorld.active_lot.grid.level_offset
	if tool in WALL_TOOLS or tool == &"erase":
		return Vector2i(clampi(roundi(point.x), 0, size.x), clampi(roundi(point.z), first, first + size.y))
	return Vector2i(floori(point.x), floori(point.z))


## Parede sob o cursor: a que aparece na tela ou a aresta mais próxima no chão.
func _wall_under() -> Dictionary:
	var hit: Dictionary = Picker.pick_wall(controller.camera.camera, _screen, controller.lot_view)
	if not hit.is_empty():
		return hit
	var point: Variant = controller.ground_point(_screen)
	if point == null:
		return {}
	var at := Vector2((point as Vector3).x, (point as Vector3).z)
	var edge: Vector3i = LotEdges.nearest(at)
	if LotEdges.center(edge).distance_to(at) > 0.6 or not SimWorld.active_lot.walls.has(edge):
		return {}
	return {"edge": edge, "side": Picker.side_facing(edge, SimWorld.active_lot.grid.view_to_flat(
			controller.camera.camera.global_position, controller.lot_view.level))}


## Cerca sob o cursor, ou Vector3i(-1, -1, -1).
func _fence_under() -> Vector3i:
	var point: Variant = controller.ground_point(_screen)
	if point != null:
		var at := Vector2((point as Vector3).x, (point as Vector3).z)
		var edge: Vector3i = LotEdges.nearest(at)
		if LotEdges.center(edge).distance_to(at) <= 0.6 and SimWorld.active_lot.fences.has(edge):
			return edge
	return Vector3i(-1, -1, -1)


## O comando que soltar o botão agora executaria; recebe `preview`.
func _command() -> Callable:
	var editor: LotEditor = SimWorld.sim.editor
	var lot: LotState = SimWorld.active_lot
	match tool:
		&"wall":
			return func(preview: bool) -> Dictionary: return editor.build_walls(_from, _to, preview)
		&"room":
			return func(preview: bool) -> Dictionary: return editor.build_room(_from, _to, _floor, preview)
		&"fence":
			return func(preview: bool) -> Dictionary: return editor.build_fence(_from, _to, preview, _fence)
		&"prefab":
			return func(preview: bool) -> Dictionary: return editor.place_room(_room, _room_origin(), _turn, preview)
		&"gate":
			var post: Vector3i = _fence_under()
			if post.x < 0:
				return Callable()
			return func(preview: bool) -> Dictionary: return editor.add_gate(post, preview)
		&"erase":
			if _screen.distance_to(_from_screen) > 12.0 and _from != _to:
				return func(preview: bool) -> Dictionary: return editor.erase_walls(LotEdges.line(_from, _to), preview)
			var wall: Dictionary = _wall_under()
			if not wall.is_empty():
				var edge: Vector3i = wall["edge"]
				if lot.openings.has(edge):
					return func(preview: bool) -> Dictionary: return editor.remove_opening(edge, preview)
				var edges: Array[Vector3i] = [edge]
				return func(preview: bool) -> Dictionary: return editor.erase_walls(edges, preview)
			var post: Vector3i = _fence_under()
			if post.x >= 0:
				var posts: Array[Vector3i] = [post]
				return func(preview: bool) -> Dictionary: return editor.erase_walls(posts, preview)
			var point: Variant = controller.ground_point(_screen)
			if point == null:
				return Callable()
			var cells: Array[Vector2i] = [lot.grid.world_to_cell(point as Vector3)]
			if lot.floors.has(cells[0]):
				return func(preview: bool) -> Dictionary: return editor.set_floor(cells, "", preview)
			return Callable()
		&"door", &"window":
			var wall: Dictionary = _wall_under()
			if wall.is_empty():
				return Callable()
			return func(preview: bool) -> Dictionary: return editor.add_opening(wall["edge"], _opening[tool], preview)
		&"paint":
			var wall: Dictionary = _wall_under()
			if wall.is_empty():
				return Callable()
			var edge: Vector3i = wall["edge"]
			var faces: Array[Array] = [[edge, wall["side"]]]
			if _shift:
				var cell: Vector2i = LotEdges.cell_a(edge) if wall["side"] == LotEdges.SIDE_A else LotEdges.cell_b(edge)
				var room_faces: Array[Array] = editor.room_faces(cell)
				if not room_faces.is_empty():
					faces = room_faces
			return func(preview: bool) -> Dictionary: return editor.paint(faces, _paint, preview)
		&"floor":
			var room: RoomMap.Room = SimWorld.sim.rooms().room_at(_to)
			var cells: Array[Vector2i] = LotEditor.cells_between(_from, _to)
			if _shift and room != null:
				cells = room.cells
			return func(preview: bool) -> Dictionary: return editor.set_floor(cells, _floor, preview)
	return Callable()


func _update() -> void:
	_ghost.clear()
	var command: Callable = _command()
	_result = {}
	if command.is_valid():
		_result = command.call(true)
		# Antes de arrastar não há o que reclamar.
		if _from == _to and tool in WALL_TOOLS:
			_result = {}
	_draw_preview(_result.is_empty() or str(_result["error"]).is_empty())


func _draw_preview(valid: bool) -> void:
	var color: Color = Ghost.OK_COLOR if valid else Ghost.BAD_COLOR
	var lot: LotState = SimWorld.active_lot
	match tool:
		&"prefab":
			var plan: Dictionary = SimWorld.sim.editor.room_plan(_room, _room_origin(), _turn)
			for edge: Vector3i in plan["walls"] as Array[Vector3i]:
				_ghost.add_edge(edge, color, 1.4)
			for piece: Array in plan["objects"] as Array:
				var def: ObjectDef = ContentDB.object(piece[0])
				var area: Vector2i = LotGrid.rotated_size(def.footprint, piece[2])
				var cell: Vector2i = piece[1]
				_ghost.add_box(Vector3(cell.x + area.x * 0.5, 0.3, cell.y + area.y * 0.5),
						Vector3(area.x * 0.8, 0.6, area.y * 0.8), color)
			for piece: Array in plan["openings"] as Array:
				_ghost.add_edge(piece[0], Color(color.darkened(0.4), color.a), 2.1)
		&"gate":
			var post: Vector3i = _fence_under()
			if post.x >= 0:
				_ghost.add_edge(post, color, 1.1)
		&"wall", &"room", &"fence":
			var edges: Array[Vector3i] = LotEdges.rectangle(_from, _to) if tool == &"room" \
					else LotEdges.line(_from, _to)
			for edge: Vector3i in edges:
				_ghost.add_edge(edge, color, 1.4)
			_ghost.add_box(Vector3(_to.x, 0.75, _to.y), Vector3(0.22, 1.5, 0.22), color)
		&"erase":
			if _screen.distance_to(_from_screen) > 12.0 and _from != _to:
				for edge: Vector3i in LotEdges.line(_from, _to):
					_ghost.add_edge(edge, Ghost.BAD_COLOR, 0.5)
			else:
				var wall: Dictionary = _wall_under()
				if not wall.is_empty():
					_ghost.add_edge(wall["edge"], Ghost.BAD_COLOR, 0.5)
		&"door", &"window", &"paint":
			var wall: Dictionary = _wall_under()
			if not wall.is_empty():
				var edge: Vector3i = wall["edge"]
				var height: float = controller.lot_view.wall_views[edge].height \
						if controller.lot_view.wall_views.has(edge) else 0.4
				_ghost.add_edge(edge, color, height)
		&"floor":
			var room: RoomMap.Room = SimWorld.sim.rooms().room_at(_to)
			var cells: Array[Vector2i] = LotEditor.cells_between(_from, _to)
			if _shift and room != null:
				cells = room.cells
			for cell: Vector2i in cells:
				if lot.grid.in_bounds(cell):
					_ghost.add_tile(cell, color)
