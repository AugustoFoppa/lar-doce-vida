class_name PetForm
extends VBoxContainer
## Escolhas de um bichinho (nome, espécie, jeito e aparência). Edita `spec`.

signal changed()

var spec: Dictionary


func _init(p_spec: Dictionary) -> void:
	spec = p_spec
	add_theme_constant_override("separation", 6)


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var data: Dictionary = ContentDB.config("config.pets")
	var species: Dictionary = data["species"]
	_row("Bicho", species.keys(), species.keys().map(func(k: String) -> String: return species[k]["name"]), "species")
	var name_edit := LineEdit.new()
	name_edit.name = "pet_name"
	name_edit.max_length = 16
	name_edit.text = str(spec["name"])
	name_edit.add_theme_stylebox_override("normal", UiTheme.box(Color.WHITE, 8, 2, 8))
	name_edit.add_theme_color_override("font_color", UiTheme.COCOA)
	name_edit.text_changed.connect(func(text: String) -> void:
			spec["name"] = text
			changed.emit())
	add_child(name_edit)
	var personalities: Dictionary = data["personalities"]
	_row("Jeito", personalities.keys(), personalities.keys().map(func(k: String) -> String:
			return personalities[k]["name"]), "personality")
	_swatches("Cor", data["colors"], "color")
	_swatches("Mancha", data["spots"], "spot")
	if spec["species"] == "dog":
		_row("Orelhas", data["ears"], ["Em pé", "Caídas"], "ears")
		var sizes: Dictionary = data["size_names"]
		_row("Porte", sizes.keys(), sizes.values(), "size")


func _row(title: String, ids: Array, names: Array, key: String) -> void:
	add_child(UiTheme.label(title, 14))
	var row := HFlowContainer.new()
	add_child(row)
	for i: int in ids.size():
		var button: Button = UiTheme.button(str(names[i]))
		button.name = "%s_%s" % [key, ids[i]]
		button.toggle_mode = true
		button.button_pressed = str(spec[key]) == str(ids[i])
		button.pressed.connect(_choose.bind(key, str(ids[i])))
		row.add_child(button)


func _swatches(title: String, colors: Array, key: String) -> void:
	add_child(UiTheme.label(title, 14))
	var row := HFlowContainer.new()
	add_child(row)
	for color: Variant in colors:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(34, 28)
		var border: int = 4 if str(spec[key]) == str(color) else 2
		for state: String in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, UiTheme.box(Color(str(color)), 8, border, 2))
		button.pressed.connect(_choose.bind(key, str(color)))
		row.add_child(button)


func _choose(key: String, value: String) -> void:
	spec[key] = value
	if key == "species" and value == "cat":
		spec["ears"] = "pointy"
		spec["size"] = "small"
	_rebuild()
	changed.emit()
