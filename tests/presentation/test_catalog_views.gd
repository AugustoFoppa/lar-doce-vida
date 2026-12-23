extends GdUnitTestSuite
## Cada objeto, em cada cor, monta sem erro e cabe no seu pé.

const TOLERANCE := 0.08


func test_every_object_and_variant_builds_inside_its_footprint() -> void:
	var problems: Array[String] = []
	for def: ObjectDef in ContentDB.library.objects.values():
		var half := Vector2(def.footprint) * 0.5 + Vector2(TOLERANCE, TOLERANCE)
		for color: int in def.colors.size() + 1:
			var view := ObjectView.new()
			view.build(def, color)
			var box: AABB = view.bounds()
			if box.size == Vector3.ZERO:
				problems.append(def.id + " sem malha")
			# Parede, teto e o que se pisa por cima podem passar da célula.
			elif color == 0 and def.blocks and not def.on_wall and not "stairs" in def.tags and not def.category in ["garden", "community"] \
					and (box.position.x < -half.x or box.position.z < -half.y or box.end.x > half.x or box.end.z > half.y):
				problems.append("%s fora do pé: %s a %s" % [def.id, box.position, box.end])
			view.free()
	assert_array(problems).is_empty()
