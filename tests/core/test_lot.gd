extends GdUnitTestSuite


func test_grid_conversion_and_rotation() -> void:
	var grid := LotGrid.new(Vector2i(10, 8))
	assert_vector(grid.cell_to_world(Vector2i(2, 3))).is_equal(Vector3(2.5, 0, 3.5))
	assert_vector(grid.world_to_cell(Vector3(2.9, 0, 3.1))).is_equal(Vector2i(2, 3))
	assert_vector(LotGrid.rotated_size(Vector2i(2, 1), 1)).is_equal(Vector2i(1, 2))
	assert_bool(grid.in_bounds(Vector2i(10, 0))).is_false()


func test_placement_blocks_overlap_and_out_of_bounds() -> void:
	var lot := LotState.new()
	var sofa: ObjectDef = ContentDB.object("obj.sofa.basic")
	assert_object(lot.place_object(sofa, 1, Vector2i(0, 0))).is_not_null()
	assert_object(lot.place_object(sofa, 2, Vector2i(1, 0))).is_null()
	assert_object(lot.place_object(sofa, 3, Vector2i(19, 0))).is_null()
	assert_object(lot.place_object(sofa, 4, Vector2i(19, 0), 1)).is_not_null()
	assert_bool(lot.remove_object(1)).is_true()
	assert_int(lot.grid.occupant(Vector2i(1, 0))).is_equal(0)


func test_non_blocking_object_can_be_covered() -> void:
	var lot := LotState.new()
	assert_object(lot.place_object(ContentDB.object("obj.rug.living"), 1, Vector2i(0, 0))).is_not_null()
	assert_object(lot.place_object(ContentDB.object("obj.sofa.basic"), 2, Vector2i(0, 0))).is_not_null()


func test_starter_lot_places_every_object() -> void:
	var errors: Array[String] = []
	var counter: Array[int] = [0]
	var next_uid: Callable = func() -> int:
		counter[0] += 1
		return counter[0]
	var data: Dictionary = ContentDB.lot("lot.starter")
	var lot := LotState.from_dict(data, ContentDB.library, next_uid, errors)
	assert_array(errors).is_empty()
	assert_int(lot.objects.size()).is_equal((data["objects"] as Array).size())
	for def_id: String in ["obj.bed.single", "obj.fridge.basic", "obj.toilet.basic", "obj.shower.basic", "obj.tv.basic"]:
		assert_object(lot.find_object(def_id)).is_not_null()
