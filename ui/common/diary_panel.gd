class_name DiaryPanel
extends CardPanel
## O diário da família, com filtro por pessoa.

var _who: String = ""


func _init() -> void:
	title = "Diário"
	width = 620.0
	height = 480.0


func _key() -> String:
	return "%s:%d" % [_who, SimWorld.sim.diary.entries.size()]


func _fill() -> void:
	var diary: Diary = SimWorld.sim.diary
	var filters := HFlowContainer.new()
	body.add_child(filters)
	var names: Array[String] = [""]
	names.append_array(diary.people())
	for who: String in names:
		var chip: Button = button("Todos" if who.is_empty() else who, "who_" + who, func() -> void:
			_who = who
			_last_key = "?", filters)
		chip.toggle_mode = true
		chip.button_pressed = who == _who
	var shown: Array[Dictionary] = diary.of(_who)
	if shown.is_empty():
		text("As páginas ainda estão em branco. Vivam um pouco e voltem aqui.", 14)
	var seasons: Dictionary = ContentDB.config("config.seasons")["seasons"]
	for entry: Dictionary in shown.slice(0, 80):
		var column: VBoxContainer = box(UiTheme.HONEY.lightened(0.55) if bool(entry["milestone"]) else UiTheme.SAND)
		var season: String = str((seasons.get(entry["season"], {}) as Dictionary).get("name", ""))
		text("Dia %d  ·  %s" % [int(entry["day"]) + 1, season], 11, UiTheme.TERRACOTTA, column)
		text(str(entry["text"]), 13, UiTheme.COCOA, column)
		_extra(entry, column)


## Fotos coladas entram aqui.
func _extra(entry: Dictionary, column: VBoxContainer) -> void:
	var texture: Texture2D = PhotoStore.texture(str(entry.get("photo", "")), 320)
	if texture == null:
		return
	var picture := TextureRect.new()
	picture.texture = texture
	picture.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(picture)
