class_name PartyPanel
extends PanelContainer
## O evento em andamento: tempo que falta, as três metas e a medalha.

const MEDAL_COLORS: Array[Color] = [Color("#d9d2c5"), Color("#c98a55"), Color("#c6ccd4"), Color("#f2c14e")]

var _box := VBoxContainer.new()
var _key: String = ""


func _ready() -> void:
	visible = false
	custom_minimum_size.x = 250
	add_child(_box)
	position = Vector2(12, 96)


func refresh() -> void:
	var parties: PartyService = SimWorld.sim.parties
	visible = not parties.party.is_empty() and GameState.mode == GameState.Mode.LIVE
	if not visible:
		_key = ""
		return
	var minutes: int = int(parties.party["end" if parties.running() else "start"]) - SimWorld.sim.minute
	var key: String = "%s %s %d %s" % [parties.party["id"], parties.running(), minutes, parties.party["progress"]]
	if key == _key:
		return
	_key = key
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var data: Dictionary = parties.event(str(parties.party["id"]))
	_box.add_child(UiTheme.label(str(data["name"]), 18))
	@warning_ignore("integer_division")
	var clock: String = "%dh%02d" % [maxi(minutes, 0) / 60, maxi(minutes, 0) % 60]
	_box.add_child(UiTheme.label(("Falta " if parties.running() else "Começa em ") + clock, 13))
	var goals: Array = data["goals"]
	for i: int in goals.size():
		var count: int = int(goals[i]["count"])
		var done: int = (parties.party["progress"][i] as Array).size()
		var line: String = "%s %s" % ["✔" if done >= count else "•", goals[i]["text"]]
		if count > 1:
			line += " (%d/%d)" % [done, count]
		_box.add_child(UiTheme.label(line, 14, Color("#3f7a4a") if done >= count else UiTheme.COCOA))
	var meter := HBoxContainer.new()
	_box.add_child(meter)
	var met: int = parties.met_count()
	for i: int in range(1, 4):
		var medal := Panel.new()
		medal.custom_minimum_size = Vector2(56, 10)
		medal.add_theme_stylebox_override("panel", UiTheme.box(MEDAL_COLORS[i] if met >= i else MEDAL_COLORS[0], 5, 1, 0))
		meter.add_child(medal)
	meter.add_child(UiTheme.label(str(parties.rules()["medals"][met]), 13))
	if parties.running():
		var stop: Button = UiTheme.button("Encerrar agora")
		stop.add_theme_font_size_override("font_size", 13)
		stop.pressed.connect(parties.finish)
		_box.add_child(stop)
	reset_size()
