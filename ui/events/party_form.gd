class_name PartyForm
extends PanelContainer
## Organizar um evento: tipo, anfitrião, convidados, quando e onde.
## Embaixo, o calendário com aniversários e datas especiais.

var event_id: String = ""
var host_uid: int = 0
var guests: Array[int] = []
var delay: int = 0
var venue: String = "home"

var _box := VBoxContainer.new()
var _confirm: Button


func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(640, 0)
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)


func open(p_host_uid: int) -> void:
	host_uid = p_host_uid
	if event_id.is_empty():
		event_id = str((SimWorld.sim.parties.rules()["events"] as Array)[0]["id"])
	_rebuild()
	visible = true


func _rebuild() -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var sim: WorldSim = SimWorld.sim
	var rules: Dictionary = sim.parties.rules()
	var data: Dictionary = sim.parties.event(event_id)
	_box.add_child(UiTheme.label("Organizar um evento", 22))
	var kinds := HFlowContainer.new()
	_box.add_child(kinds)
	for entry: Dictionary in rules["events"]:
		var id: String = entry["id"]
		var button: Button = _toggle(str(entry["name"]), id == event_id, func() -> void:
				event_id = id
				guests.clear()
				venue = "home")
		kinds.add_child(button)
	var goals: Array = (data["goals"] as Array).map(func(g: Dictionary) -> String: return str(g["text"]))
	_box.add_child(UiTheme.label("%d h • %s • Metas: %s" % [int(data["hours"]), TopBar.money(int(data["cost"])),
			" · ".join(goals)], 13))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	_box.add_child(grid)
	var family: Array[ResidentState] = sim.household_members().filter(
			func(who: ResidentState) -> bool: return who.age in (data["host_ages"] as Array))
	if not family.is_empty() and not family.any(func(who: ResidentState) -> bool: return who.uid == host_uid):
		host_uid = family[0].uid
	_option(grid, "Quem organiza", family.map(func(w: ResidentState) -> String: return w.name),
			maxi(family.map(func(w: ResidentState) -> int: return w.uid).find(host_uid), 0),
			func(i: int) -> void:
				host_uid = family[i].uid
				guests.erase(host_uid))
	var delays: Array = rules["delays"]
	_option(grid, "Quando", rules["delay_names"], maxi(delays.map(func(v: Variant) -> int: return int(v)).find(delay), 0),
			func(i: int) -> void: delay = int(delays[i]))
	var venues: Array = data["venues"]
	_option(grid, "Onde", venues.map(func(v: String) -> String: return str(rules["venues"][v])),
			maxi(venues.find(venue), 0), func(i: int) -> void: venue = str(venues[i]))

	var limit: int = int(data.get("max_guests", rules["max_guests"]))
	_box.add_child(UiTheme.label("Convidados (%d/%d)" % [guests.size(), limit], 15))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 76)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	var people := HFlowContainer.new()
	people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(people)
	for who: ResidentState in sim.parties.invitable(host_uid):
		var uid: int = who.uid
		var chance: int = roundi(sim.parties.accept_chance(host_uid, who) * 100.0)
		var button: Button = _toggle("%s (%d%%)" % [who.name, chance], uid in guests, func() -> void:
				if uid in guests:
					guests.erase(uid)
				else:
					if guests.size() >= limit:
						guests.pop_front()
					guests.append(uid))
		button.add_theme_font_size_override("font_size", 14)
		people.add_child(button)

	var coming: Array = sim.parties.calendar(14).slice(0, 3).map(func(entry: Dictionary) -> String:
			var days: int = entry["in"]
			return "%s %s" % [entry["text"], "hoje" if days == 0 else ("amanhã" if days == 1 else "em %d dias" % days)])
	if not coming.is_empty():
		_box.add_child(UiTheme.label("Calendário: " + " · ".join(coming), 13))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	_box.add_child(row)
	var cancel: Button = UiTheme.button("Fechar")
	cancel.pressed.connect(func() -> void: visible = false)
	row.add_child(cancel)
	var reason: String = sim.parties.refusal(event_id, host_uid, guests, venue)
	_confirm = UiTheme.button("Convidar" if reason.is_empty() else reason)
	_confirm.name = "party_confirm"
	_confirm.disabled = not reason.is_empty()
	_confirm.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.TERRACOTTA, 12, 2, 12))
	_confirm.pressed.connect(confirm)
	row.add_child(_confirm)
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func confirm() -> void:
	var reason: String = SimWorld.sim.parties.organize(event_id, host_uid, guests, delay, venue)
	if reason.is_empty():
		guests.clear()
		visible = false
	else:
		SimWorld.sim.notify(reason)
		_rebuild()


func _toggle(text: String, on: bool, action: Callable) -> Button:
	var button: Button = UiTheme.button(text)
	button.toggle_mode = true
	button.set_pressed_no_signal(on)
	button.pressed.connect(func() -> void:
			action.call()
			_rebuild())
	return button


func _option(grid: GridContainer, title: String, items: Array, selected: int, action: Callable) -> void:
	grid.add_child(UiTheme.label(title, 14))
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	for item: Variant in items:
		option.add_item(str(item))
	if not items.is_empty():
		option.selected = selected
	option.item_selected.connect(func(i: int) -> void:
			action.call(i)
			_rebuild())
	grid.add_child(option)
