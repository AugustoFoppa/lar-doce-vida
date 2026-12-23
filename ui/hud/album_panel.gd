class_name AlbumPanel
extends PanelContainer
## Álbum de coleções: o que já foi achado aparece; o resto é silhueta.

var _box := VBoxContainer.new()
var _next: int = 0


func _ready() -> void:
	name = "album_panel"
	visible = false
	position = Vector2(12, 84)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_box.add_theme_constant_override("separation", 8)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)


func toggle() -> void:
	visible = not visible
	_next = 0
	refresh()


func refresh() -> void:
	if not visible or Time.get_ticks_msec() < _next:
		return
	_next = Time.get_ticks_msec() + 1000
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var header := HBoxContainer.new()
	var title: Label = UiTheme.label("Álbum de coleções", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close: Button = UiTheme.button("Fechar")
	close.pressed.connect(toggle)
	header.add_child(close)
	_box.add_child(header)
	var village: VillageService = SimWorld.sim.village
	for id: String in ContentDB.library.collections:
		var data: Dictionary = ContentDB.library.collections[id]
		var items: Array = village.items_of(id)
		var have: Array = village.found_of(id)
		_box.add_child(UiTheme.label("%s  %d/%d%s" % [data["name"], have.size(), items.size(),
				"  •  completa!" if id in village.completed else ""], 17, UiTheme.WINE))
		var hint: Label = UiTheme.label(str(data.get("hint", "")), 13)
		_box.add_child(hint)
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		_box.add_child(grid)
		for item: String in items:
			var got: bool = item in have
			var cell := PanelContainer.new()
			cell.add_theme_stylebox_override("panel", UiTheme.box(
					Color(str(data.get("color", "#f2cc8f"))).lightened(0.45) if got else Color(UiTheme.COCOA, 0.18), 8, 1, 6))
			var label: Label = UiTheme.label(item if got else "?", 12)
			label.custom_minimum_size = Vector2(112, 34)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cell.add_child(label)
			grid.add_child(cell)
