class_name RecipePopup
extends PanelContainer
## Lista de receitas do fogão: uma porção ou para a família.

var _box := VBoxContainer.new()


func _ready() -> void:
	visible = false
	name = "recipe_popup"
	add_child(_box)


func open(uid: int, stove_uid: int) -> void:
	var sim: WorldSim = SimWorld.sim
	var who: ResidentState = sim.residents.get(uid)
	if who == null:
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var head := HBoxContainer.new()
	_box.add_child(head)
	var title: Label = UiTheme.label("Cozinhar — %s (culinária %d)" % [who.name, sim.food.cooking_level(who)], 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close: Button = UiTheme.button("Fechar")
	close.pressed.connect(func() -> void: visible = false)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var recipes: Array = ContentDB.library.recipes.values()
	recipes.sort_custom(func(a: RecipeDef, b: RecipeDef) -> bool:
		return a.level < b.level if a.level != b.level else a.cost < b.cost)
	for recipe: RecipeDef in recipes:
		var row := HBoxContainer.new()
		list.add_child(row)
		var text: String = "%s   nível %d · %d min" % [recipe.display_name, recipe.level, recipe.prep]
		if recipe.id == sim.food.favorite(who):
			text += " · prato favorito"
		var label: Label = UiTheme.label(text, 14)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if not sim.food.unlocked(who, recipe):
			label.modulate.a = 0.45
			row.add_child(UiTheme.label("culinária nível %d" % (recipe.level - 1), 13))
			continue
		_add_choice(row, who, recipe, false, stove_uid)
		if recipe.servings > 1:
			_add_choice(row, who, recipe, true, stove_uid)
	visible = true
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _add_choice(row: HBoxContainer, who: ResidentState, recipe: RecipeDef, family: bool, stove_uid: int) -> void:
	var sim: WorldSim = SimWorld.sim
	var portions: int = recipe.servings if family else 1
	var cost: String = TopBar.money(sim.food.price(recipe, portions))
	var button: Button = UiTheme.button("%s %s" % ["Família (%d)" % portions if family else "1 porção", cost])
	button.name = ("family_" if family else "one_") + recipe.id.trim_prefix("recipe.")
	button.add_theme_font_size_override("font_size", 13)
	button.disabled = not sim.food.refusal(who, recipe, portions).is_empty()
	button.pressed.connect(func() -> void:
			visible = false
			sim.food.cook(who.uid, recipe.id, family, stove_uid))
	row.add_child(button)
