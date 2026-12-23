class_name PetPopup
extends PanelContainer
## Adoção pelo telefone.

signal confirmed(spec: Dictionary)

var _box := VBoxContainer.new()


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(420, 0)
	add_child(_box)


func open() -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var spec: Dictionary = PetService.random_spec(ContentDB.library, rng,
			"dog" if rng.randf() < 0.5 else "cat",
			SimWorld.sim.pets.pets.values().map(func(p: PetState) -> String: return p.name)
					+ SimWorld.sim.household_members().map(func(r: ResidentState) -> String: return r.name))
	_box.add_child(UiTheme.label("Adotar um bichinho", 22))
	_box.add_child(PetForm.new(spec))
	var reason: String = SimWorld.sim.pets.adoption_refusal()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	_box.add_child(row)
	var cancel: Button = UiTheme.button("Agora não")
	cancel.pressed.connect(func() -> void: visible = false)
	row.add_child(cancel)
	var cost: int = int(SimWorld.sim.pets.rules()["adoption_cost"])
	var adopt: Button = UiTheme.button("Adotar (%s)" % TopBar.money(cost) if reason.is_empty() else reason)
	adopt.name = "adopt_button"
	adopt.disabled = not reason.is_empty()
	adopt.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.TERRACOTTA, 12, 2, 12))
	adopt.pressed.connect(func() -> void:
			visible = false
			confirmed.emit(spec))
	row.add_child(adopt)
	visible = true
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
