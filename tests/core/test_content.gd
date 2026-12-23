extends GdUnitTestSuite


func test_project_data_loads_without_errors() -> void:
	var library := ContentLibrary.new()
	var ok: bool = library.load_all()
	assert_array(library.errors).is_empty()
	assert_bool(ok).is_true()


func test_has_the_six_needs_by_id() -> void:
	var library := ContentLibrary.new()
	library.load_all()
	var ids: Array[String] = []
	for need: NeedDef in library.sorted_needs():
		ids.append(need.id)
	assert_array(ids).contains_exactly(["need.hunger", "need.energy", "need.bladder",
			"need.hygiene", "need.fun", "need.social"])
	assert_float(library.needs["need.hunger"].decay_per_hour).is_greater(0.0)


func test_autoload_exposes_content() -> void:
	assert_str(ContentDB.need("need.energy").display_name).is_equal("Energia")
	assert_object(ContentDB.object("obj.fridge.basic")).is_not_null()


func test_bad_content_gives_clear_errors() -> void:
	var library := ContentLibrary.new()
	assert_bool(library.load_all("res://tests/fixtures/content_bad")).is_false()
	var text: String = "\n".join(library.errors)
	assert_str(text).contains("id repetido")
	assert_str(text).contains("id deve começar com 'need.'")
	assert_str(text).contains("campo obrigatório 'start'")
	assert_str(text).contains("campo 'start' deve ser número")
	assert_str(text).contains("syntax.json: JSON inválido na linha")
	assert_array(library.needs.keys()).contains_exactly(["need.ok"])


func test_missing_root_is_an_error() -> void:
	var library := ContentLibrary.new()
	assert_bool(library.load_all("res://does_not_exist")).is_false()
	assert_str(library.errors[0]).contains("não encontrada")
