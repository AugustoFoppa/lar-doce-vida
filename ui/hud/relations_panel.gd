class_name RelationsPanel
extends PanelContainer
## Com quem o morador selecionado se dá: nível, parentesco, amizade e romance.

var _list := VBoxContainer.new()
var _key: String = ""


func _init() -> void:
	name = "relations_panel"
	visible = false
	var box := VBoxContainer.new()
	add_child(box)
	box.add_child(UiTheme.label("Relações", 20))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(350, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	position = Vector2(10, 100)


func toggle() -> void:
	visible = not visible
	_key = ""
	refresh()


func refresh() -> void:
	if not visible:
		return
	var sim: WorldSim = SimWorld.sim
	var me: int = GameState.selected_uid
	var everyone: Array[ResidentState] = []
	everyone.assign(sim.residents.values() + sim.away.values())
	var shown: Array[ResidentState] = everyone.filter(func(who: ResidentState) -> bool:
			return who.uid != me and sim.relations.met(me, who.uid))
	var key: String = str(me)
	for who: ResidentState in shown:
		key += ",%d:%d:%d:%s" % [who.uid, roundi(sim.relations.friendship(me, who.uid)),
				roundi(sim.relations.romance(me, who.uid)), sim.relations.bond(me, who.uid)]
	if key == _key:
		return
	_key = key
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if shown.is_empty():
		_list.add_child(UiTheme.label("Ainda não conhece ninguém.", 15))
	var kin: Dictionary[String, String] = {"parent": "mãe/pai", "child": "filho(a)", "sibling": "irmão/irmã", "relative": "parente"}
	for who: ResidentState in shown:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		var title: String = "%s — %s" % [who.name, sim.social.badge(me, who.uid)]
		var family: String = kin.get(sim.relations.kinship(me, who.uid), "")
		if not family.is_empty():
			title += " (%s)" % family
		row.add_child(UiTheme.label(title, 15))
		row.add_child(_meter("Amizade", sim.relations.friendship(me, who.uid), UiTheme.GOOD))
		if sim.relations.romance(me, who.uid) != 0.0:
			row.add_child(_meter("Romance", sim.relations.romance(me, who.uid), Color("#f4a6b8")))
		_list.add_child(row)


func _meter(text: String, value: float, color: Color) -> HBoxContainer:
	var line := HBoxContainer.new()
	var label: Label = UiTheme.label(text, 13)
	label.custom_minimum_size.x = 66
	line.add_child(label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(200, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.value = absf(value)
	bar.add_theme_stylebox_override("fill", UiTheme.box(color if value >= 0.0 else UiTheme.WINE, 6, 1, 0))
	line.add_child(bar)
	line.add_child(UiTheme.label(" %d" % roundi(value), 13))
	return line
