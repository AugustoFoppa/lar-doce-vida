class_name FoodLayer
extends Node3D
## Os pratos à vista: travessas na mesa ou na bancada, louça suja e o prato de
## quem está comendo sentado.

var _key: String = ""


func update(sim: WorldSim, view_level: int, roof: bool) -> void:
	var eaters: Array = []
	for resident: ResidentState in sim.residents.values():
		var action: SimAction = resident.current()
		if action != null and action.interaction_id == FoodService.EAT \
				and action.phase == SimAction.Phase.PERFORMING and resident.off_lot.is_empty():
			eaters.append([resident.uid, action.topic, action.slot_uid])
	var steaming: Array = sim.food.items.keys().filter(func(uid: int) -> bool:
		return sim.minute - int(sim.food.items[uid]["made"]) < 45)
	var key: String = "%d %d %s %d %s %s %s" % [sim.food.revision, sim.lot.revision, sim.lot.def_id,
			view_level, roof, eaters, steaming]
	if key == _key:
		return
	_key = key
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var used: Dictionary[int, int] = {}
	for item: Dictionary in sim.food.items.values():
		if str(item["lot"]) != sim.lot.def_id or item["fridge"]:
			continue
		var surface: ObjectState = sim.lot.objects.get(int(item["surface"]))
		var at: Vector3
		if surface != null:
			var slot: int = used.get(surface.uid, 0)
			used[surface.uid] = slot + 1
			var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(0.28, 0, 0.08), Vector3(-0.28, 0, -0.08),
					Vector3(0.05, 0, -0.26), Vector3(-0.1, 0, 0.26)]
			at = surface.world_center() + offsets[slot % offsets.size()]
			at.y = height_of(sim, surface)
		else:
			var cell: Array = item["cell"]
			var flat: Vector2 = WorldSim.cell_center(Vector2i(int(cell[0]), int(cell[1])))
			at = Vector3(flat.x, 0.02, flat.y)
		var recipe: RecipeDef = sim.library.recipes.get(str(item["recipe"]))
		if item["kind"] == "dishes":
			_place(sim, dirty(int(item["servings"])), at, view_level, roof)
		elif recipe != null:
			_place(sim, platter(recipe, int(item["servings"]), sim.food.spoiled(item),
					steaming.has(int(item["uid"]))), at, view_level, roof)
	for entry: Array in eaters:
		var chair: ObjectState = sim.lot.objects.get(int(entry[2]))
		var recipe: RecipeDef = sim.library.recipes.get(str(entry[1]))
		if chair == null or recipe == null:
			continue
		for state: ObjectState in sim.lot.objects.values():
			var tables: Dictionary = sim.food.rules()["tables"]
			if not tables.has(state.def_id) or state.world_center().distance_to(chair.world_center()) \
					> float(sim.food.rules()["seat_radius"]):
				continue
			var at: Vector3 = chair.world_center().move_toward(state.world_center(), 0.62)
			at.y = float(tables[state.def_id])
			_place(sim, portion(recipe), at, view_level, roof)
			break


func height_of(sim: WorldSim, surface: ObjectState) -> float:
	for key: String in ["tables", "counters"]:
		var heights: Dictionary = sim.food.rules()[key]
		if heights.has(surface.def_id):
			return float(heights[surface.def_id])
	return 0.9


func _place(sim: WorldSim, node: Node3D, at: Vector3, view_level: int, roof: bool) -> void:
	var flat := Vector2(at.x, at.z)
	if sim.lot.grid.level_of_point(flat) > view_level and not roof:
		node.free()
		return
	node.position = sim.lot.grid.flat_to_view(at)
	add_child(node)


static func _dish(maker: Props, radius: float, at: Vector3, color: Color = Color("#efe9dc")) -> void:
	maker.cyl(radius, radius * 0.72, 0.022, color, at + Vector3(0, 0.011, 0))
	maker.cyl(radius * 0.78, radius * 0.78, 0.006, color.darkened(0.12), at + Vector3(0, 0.024, 0))


static func _bowl(maker: Props, radius: float, at: Vector3, color: Color) -> void:
	maker.cyl(radius, radius * 0.55, 0.075, color, at + Vector3(0, 0.038, 0))
	maker.cyl(radius * 1.06, radius * 1.06, 0.012, color.lightened(0.25), at + Vector3(0, 0.074, 0))


## Comida por cima de um prato ou dentro de uma vasilha.
static func _heap(maker: Props, recipe: RecipeDef, at: Vector3, radius: float, pieces: int) -> void:
	maker.ball(radius * 0.85, recipe.colors[0], at, radius * 0.6)
	for i: int in pieces:
		var turn: float = TAU * i / maxi(pieces, 1) + 0.6
		var color: Color = recipe.colors[(i + 1) % recipe.colors.size()]
		maker.ball(radius * 0.24, color, at + Vector3(cos(turn) * radius * 0.45, radius * 0.26, sin(turn) * radius * 0.45))


static func _food(maker: Props, recipe: RecipeDef, amount: int) -> void:
	var colors: Array[Color] = recipe.colors
	var main: Color = colors[0]
	var second: Color = colors[1 % colors.size()]
	match recipe.look:
		"plate":
			_dish(maker, 0.17, Vector3.ZERO)
			_heap(maker, recipe, Vector3(0, 0.04, 0), 0.12, 5)
		"bowl":
			_bowl(maker, 0.14, Vector3.ZERO, Color("#4f7fa8"))
			_heap(maker, recipe, Vector3(0, 0.072, 0), 0.12, 4)
		"balls":
			_dish(maker, 0.17, Vector3.ZERO)
			for i: int in clampi(amount + 2, 3, 7):
				var turn: float = TAU * i / 6.0
				var radius: float = 0.0 if i >= 6 else 0.095
				maker.ball(0.04, main if i % 3 != 2 else second,
						Vector3(cos(turn) * radius, 0.06 if i < 6 else 0.1, sin(turn) * radius))
		"cake":
			_dish(maker, 0.19, Vector3.ZERO)
			maker.cyl(0.13, 0.135, 0.09, main, Vector3(0, 0.072, 0))
			maker.cyl(0.133, 0.133, 0.022, second, Vector3(0, 0.126, 0))
			for i: int in 5:
				maker.ball(0.018, colors[colors.size() - 1].lightened(0.3),
						Vector3(cos(TAU * i / 5.0) * 0.08, 0.146, sin(TAU * i / 5.0) * 0.08))
		"slice":
			_dish(maker, 0.17, Vector3.ZERO)
			for i: int in clampi(amount, 1, 4):
				var turn: float = TAU * i / 4.0
				var at := Vector3(cos(turn) * 0.07, 0.045, sin(turn) * 0.07)
				maker.box(Vector3(0.1, 0.035, 0.07), main, at, 0.012, Vector3(0, -turn, 0))
				maker.box(Vector3(0.08, 0.014, 0.05), second, at + Vector3(0, 0.024, 0), 0.005, Vector3(0, -turn, 0))
		"bread":
			_dish(maker, 0.15, Vector3.ZERO)
			for i: int in 3:
				var at := Vector3(-0.055 + i * 0.055, 0.05 + i * 0.008, 0)
				maker.box(Vector3(0.05, 0.075, 0.1), main, at, 0.022, Vector3(0, 0, 0.35))
				maker.box(Vector3(0.012, 0.045, 0.07), second, at + Vector3(-0.012, 0.022, 0), 0.005, Vector3(0, 0, 0.35))
		"pot":
			maker.cyl(0.15, 0.13, 0.11, Color("#8a4a32"), Vector3(0, 0.055, 0))
			maker.cyl(0.16, 0.16, 0.014, Color("#a35c3c"), Vector3(0, 0.112, 0))
			for side: float in [-1.0, 1.0]:
				maker.box(Vector3(0.045, 0.02, 0.07), Color("#8a4a32"), Vector3(side * 0.17, 0.09, 0), 0.008)
			_heap(maker, recipe, Vector3(0, 0.108, 0), 0.13, 5)
		"cup":
			for i: int in clampi(amount, 1, 4):
				var at := Vector3(-0.1 + (i % 2) * 0.2, 0, -0.06 + floorf(i * 0.5) * 0.12)
				maker.cyl(0.042, 0.034, 0.11, Color("#dbe8ea"), at + Vector3(0, 0.055, 0))
				maker.cyl(0.039, 0.039, 0.012, main, at + Vector3(0, 0.112, 0))
				maker.cyl(0.005, 0.005, 0.1, Color("#d9574c"), at + Vector3(0.012, 0.15, 0), Vector3(0, 0, -0.25))
		"skewer":
			_dish(maker, 0.2, Vector3.ZERO, Color("#a87a52"))
			for i: int in 3:
				var z: float = -0.07 + i * 0.07
				maker.box(Vector3(0.34, 0.008, 0.008), Color("#d9b071"), Vector3(0, 0.045, z), 0.002)
				for k: int in 4:
					maker.box(Vector3(0.045, 0.038, 0.042), colors[k % colors.size()], Vector3(-0.09 + k * 0.058, 0.05, z), 0.012)
		"stack":
			_dish(maker, 0.17, Vector3.ZERO)
			for i: int in 4:
				maker.cyl(0.095, 0.095, 0.024, main if i % 2 == 0 else second, Vector3(0, 0.04 + i * 0.025, 0))
			maker.ball(0.02, colors[colors.size() - 1], Vector3(0.01, 0.145, 0))


static func platter(recipe: RecipeDef, servings: int, spoiled: bool, fresh: bool) -> Node3D:
	var maker := Props.new()
	if spoiled:
		var bad: RecipeDef = RecipeDef.new()
		bad.look = recipe.look
		for color: Color in recipe.colors:
			bad.colors.append(color.lerp(Color("#6b7f3a"), 0.65))
		recipe = bad
	_food(maker, recipe, servings)
	if spoiled:
		for i: int in 3:
			maker.ball(0.012, Color("#2a2624"), Vector3(cos(i * 2.3) * 0.13, 0.22 + i * 0.04, sin(i * 2.3) * 0.13))
	elif fresh:
		for i: int in 3:
			var steam: MeshInstance3D = maker.ball(0.011 - i * 0.002, Color("#f7f3ea"),
					Vector3(sin(i * 2.4) * 0.025, 0.18 + i * 0.045, 0), 0.04, 0.4)
			steam.transparency = 0.6 + i * 0.12
			steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return maker.root


static func dirty(count: int) -> Node3D:
	var maker := Props.new()
	for i: int in mini(count, 6):
		var at := Vector3(0.012 * (i % 2), i * 0.022, 0.0)
		_dish(maker, 0.11, at, Color("#d9d2c2"))
		maker.ball(0.018, Color("#8a5a32"), at + Vector3(0.03, 0.028, 0.02), 0.012)
	maker.box(Vector3(0.012, 0.012, 0.19), Color("#b8c0c4"), Vector3(0.13, 0.012 , 0), 0.004, Vector3(0, 0.3, 0))
	return maker.root


static func portion(recipe: RecipeDef) -> Node3D:
	var maker := Props.new()
	_food(maker, recipe, 1)
	maker.root.scale = Vector3.ONE * 0.72
	return maker.root
