extends GdUnitTestSuite
## Aceite do estilo que dá para medir: proporção do corpo e enfeites das casas.

const READY_LOTS: Array[String] = ["starter", "jasmine", "sunflower", "neighbor", "cafe", "park", "showcase"]


## Altura em "cabeças": topo do crânio dividido pelo tamanho da cabeça.
func _heads_tall(age_group: String) -> float:
	var rig: CharacterRig = auto_free(CharacterRig.new())
	rig.age_group = age_group
	rig.set_appearance(CharacterAppearance.from_dict({"hair_style": "bald"}))
	var y: float = 0.0
	var node: Node3D = rig.joint(&"head")
	var head_scale: float = node.scale.y
	while node != rig:
		y += node.position.y
		node = node.get_parent() as Node3D
	var head: float = (CharacterHead.TOP - float(CharacterHead.RINGS[0][0])) * head_scale
	return (y + CharacterHead.TOP * head_scale) / head


func test_adult_and_child_proportions() -> void:
	assert_float(_heads_tall("adult")).is_between(7.0, 7.5)
	assert_float(_heads_tall("child")).is_between(4.8, 5.4)


func test_ready_lots_decor_builds_geometry() -> void:
	for lot_name: String in READY_LOTS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lots/%s.json" % lot_name))
		var decor: Array = data.get("decor", [])
		assert_int(decor.size()).override_failure_message(lot_name).is_greater_equal(12)
		for entry: Dictionary in decor:
			var size: Array = entry.get("size", [0.3, 0.3, 0.3])
			var node: Node3D = auto_free(Props.create({"prop": entry["prop"], "size": Vector3(size[0], size[1], size[2])}))
			assert_int(node.get_child_count()).override_failure_message("%s: %s" % [lot_name, entry["prop"]]).is_greater(0)


func test_decor_survives_lot_round_trip() -> void:
	SimWorld.new_world(7, "lot.showcase")
	var lot: LotState = SimWorld.sim.lot
	assert_int(lot.decor.size()).is_greater(0)
	var errors: Array[String] = []
	var next: Array[int] = [1000]
	var copy := LotState.from_dict(JSON.parse_string(JSON.stringify(lot.to_dict())), ContentDB.library,
			func() -> int:
				next[0] += 1
				return next[0], errors)
	assert_int(copy.decor.size()).is_equal(lot.decor.size())
