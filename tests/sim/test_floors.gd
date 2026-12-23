extends GdUnitTestSuite
## Andares, escadas, cercas, telhado, cores — no núcleo.

var library: ContentLibrary


func before() -> void:
	library = SimFixture.library()


## Terreno vazio com um sobrado: cômodo 6×6 no térreo e outro em cima.
func _world() -> WorldSim:
	var sim := WorldSim.new(library)
	sim.new_world(3, "lot.empty")
	sim.funds = 50000
	# Ninguém no caminho da obra.
	for who: ResidentState in sim.household_members():
		who.position = WorldSim.cell_center(Vector2i(20, 15))
	assert_str(str(sim.editor.build_room(Vector2i(4, 4), Vector2i(10, 10), "floor.wood")["error"])).is_empty()
	assert_str(str(sim.editor.add_opening(Vector3i(6, 10, 0), "opening.door_wood")["error"])).is_empty()
	return sim


func _upstairs(sim: WorldSim) -> int:
	return sim.lot.grid.level_offset


func _with_stairs() -> WorldSim:
	var sim: WorldSim = _world()
	assert_str(sim.editor.buy("obj.stairs", Vector2i(9, 5), 0)).is_empty()
	var up: int = _upstairs(sim)
	assert_str(str(sim.editor.build_room(Vector2i(4, 4 + up), Vector2i(10, 10 + up), "floor.wood")["error"])).is_empty()
	return sim


func _who(sim: WorldSim) -> ResidentState:
	var who: ResidentState = sim.household_members()[0]
	who.position = WorldSim.cell_center(Vector2i(6, 12))
	who.queue.clear()
	return who


func test_upper_floor_only_over_rooms() -> void:
	var sim: WorldSim = _world()
	var up: int = _upstairs(sim)
	var outside: Array[Vector2i] = [Vector2i(20, 3 + up)]
	assert_str(str(sim.editor.set_floor(outside, "floor.wood")["error"])).is_not_empty()
	var inside: Array[Vector2i] = [Vector2i(5, 5 + up)]
	assert_str(str(sim.editor.set_floor(inside, "floor.wood")["error"])).is_empty()
	# Não dá para derrubar a parede que segura o andar.
	var edges: Array[Vector3i] = [Vector3i(4, 5, 1)]
	assert_str(str(sim.editor.erase_walls(edges)["error"])).is_not_empty()


func test_resident_uses_object_upstairs_and_comes_back() -> void:
	var sim: WorldSim = _with_stairs()
	var up: int = _upstairs(sim)
	assert_str(sim.editor.buy("obj.bed.single", Vector2i(4, 4 + up), 0)).is_empty()
	var bed: int = sim.lot.grid.occupant(Vector2i(4, 4 + up))
	var who: ResidentState = _who(sim)
	who.needs["need.energy"] = 10.0
	sim.order(who.uid, "int.bed.sleep", bed)
	for i: int in 120:
		SimFixture.run(sim, 1)
		if not who.queue.is_empty() and who.queue[0].phase == SimAction.Phase.PERFORMING:
			break
	assert_int(sim.lot.grid.level_of_point(who.position)).is_equal(1)
	assert_int(who.queue[0].phase).is_equal(SimAction.Phase.PERFORMING)
	assert_str(sim.editor.sell(sim.lot.grid.occupant(Vector2i(9, 6)))).is_equal("Tem gente lá em cima")
	assert_bool(sim.path_grid.find_path(WorldSim.cell_of(who.position), Vector2i(6, 12)).is_empty()).is_false()


func test_without_stairs_upstairs_is_unreachable_without_hanging() -> void:
	var sim: WorldSim = _with_stairs()
	var up: int = _upstairs(sim)
	assert_str(sim.editor.buy("obj.bed.single", Vector2i(4, 4 + up), 0)).is_empty()
	var bed: int = sim.lot.grid.occupant(Vector2i(4, 4 + up))
	assert_str(sim.editor.sell(sim.lot.grid.occupant(Vector2i(9, 6)))).is_empty()
	var who: ResidentState = _who(sim)
	who.needs["need.energy"] = 10.0
	sim.order(who.uid, "int.bed.sleep", bed)
	SimFixture.run(sim, 60)
	assert_int(sim.lot.grid.level_of_point(who.position)).is_equal(0)
	assert_bool(who.queue.any(func(a: SimAction) -> bool: return a.interaction_id == "int.bed.sleep")).is_false()


func test_fence_blocks_and_gate_passes() -> void:
	var sim: WorldSim = _world()
	assert_str(str(sim.editor.build_fence(Vector2i(2, 14), Vector2i(20, 14))["error"])).is_empty()
	assert_bool(sim.path_grid.is_blocked(Vector2i(5, 13), Vector2i(5, 14))).is_true()
	assert_bool(sim.rooms().is_indoor(Vector2i(5, 13))).is_false()
	assert_str(str(sim.editor.add_gate(Vector3i(5, 14, 0))["error"])).is_empty()
	assert_bool(sim.path_grid.is_blocked(Vector2i(5, 13), Vector2i(5, 14))).is_false()
	var posts: Array[Vector3i] = [Vector3i(6, 14, 0)]
	assert_str(str(sim.editor.erase_walls(posts)["error"])).is_empty()
	assert_bool(sim.lot.fences.has(Vector3i(6, 14, 0))).is_false()


func test_roof_has_no_holes_on_rectangle_and_l() -> void:
	var rectangle: Array[Vector2i] = LotEditor.cells_between(Vector2i(0, 0), Vector2i(5, 3))
	var shape: Array[Vector2i] = rectangle.duplicate()
	shape.append_array(LotEditor.cells_between(Vector2i(0, 4), Vector2i(2, 7)))
	for cells: Array[Vector2i] in [rectangle, shape]:
		for type: String in ["gable", "hip", "flat"]:
			var points: PackedVector3Array = RoofShape.triangles(cells, type, 0.55, 2.2)
			var area: float = 0.0
			var heights: Dictionary[Vector2, float] = {}
			for i: int in range(0, points.size(), 3):
				var a := Vector2(points[i].x, points[i].z)
				var b := Vector2(points[i + 1].x, points[i + 1].z)
				var c := Vector2(points[i + 2].x, points[i + 2].z)
				area += absf((b - a).cross(c - a)) * 0.5
				for k: int in 3:
					var at := Vector2(points[i + k].x, points[i + k].z)
					# Um mesmo ponto tem sempre a mesma altura: sem frestas.
					assert_float(heights.get(at, points[i + k].y)).is_equal(points[i + k].y)
					heights[at] = points[i + k].y
			assert_float(area).is_equal_approx(float(cells.size()), 0.001)


func test_stairs_fences_roof_and_colors_survive_save() -> void:
	var sim: WorldSim = _with_stairs()
	sim.editor.build_fence(Vector2i(2, 14), Vector2i(8, 14))
	sim.editor.set_roof("hip", "blue")
	sim.editor.buy("obj.sofa.basic", Vector2i(5, 5 + _upstairs(sim)), 0, 2)
	var copy := WorldSim.new(library)
	assert_array(copy.load_dict(JSON.parse_string(JSON.stringify(sim.to_dict())) as Dictionary)).is_empty()
	assert_str(JSON.stringify(copy.lot.to_dict())).is_equal(JSON.stringify(sim.lot.to_dict()))
	assert_int(copy.lot.fences.size()).is_equal(6)
	assert_bool(copy.lot.has_upper()).is_true()
