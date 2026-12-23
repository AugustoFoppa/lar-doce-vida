class_name PetsPanel
extends PanelContainer
## Como estão os bichinhos: necessidades, jeito, truques e de quem gostam.

var _box := VBoxContainer.new()
var _next: int = 0


func _ready() -> void:
	visible = false
	custom_minimum_size.x = 300
	add_child(_box)
	position = Vector2(12, 130)


func toggle() -> void:
	visible = not visible
	_next = 0


func refresh() -> void:
	if not visible or Time.get_ticks_msec() < _next:
		return
	_next = Time.get_ticks_msec() + 500
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var data: Dictionary = ContentDB.config("config.pets")
	for pet: PetState in SimWorld.sim.pets.pets.values():
		_box.add_child(UiTheme.label("%s — %s %s" % [pet.name, data["species"][pet.species]["name"],
				str(data["personalities"][pet.personality]["name"]).to_lower()], 16))
		var grid := GridContainer.new()
		grid.columns = 4
		_box.add_child(grid)
		for need: String in data["needs"]:
			grid.add_child(UiTheme.label(str(data["needs"][need]["name"]), 13))
			var bar := ProgressBar.new()
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(64, 12)
			bar.value = pet.needs[need]
			var color: Color = UiTheme.GOOD if pet.needs[need] > 50.0 else (UiTheme.WARN if pet.needs[need] >= 25.0 else UiTheme.WINE)
			bar.add_theme_stylebox_override("fill", UiTheme.box(color, 6, 1, 0))
			grid.add_child(bar)
		var friends: Array[String] = []
		for who: ResidentState in SimWorld.sim.household_members():
			if pet.bond(who.uid) > 0.0:
				friends.append("%s %d" % [who.name, roundi(pet.bond(who.uid))])
		var line: String = "Truques: %d/%d" % [pet.tricks, (data["tricks"] as Array).size()]
		if not friends.is_empty():
			line += "  •  Vínculo: " + ", ".join(friends)
		var label: Label = UiTheme.label(line, 13)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 280
		_box.add_child(label)
	reset_size()
