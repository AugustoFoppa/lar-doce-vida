class_name GigBoard
extends CardPanel
## Mural de bicos: três ofertas por dia para quem está selecionado.


func _ready() -> void:
	name = "gig_board"
	title = "Mural de bicos"
	height = 300
	super._ready()


func _key() -> String:
	var sim: WorldSim = SimWorld.sim
	var who: ResidentState = sim.residents.get(GameState.selected_uid)
	var reasons: Array = []
	if who != null:
		for id: String in sim.gigs.offers():
			reasons.append(sim.gigs.refusal(who, id))
	return "%d:%d:%s" % [sim.day(), GameState.selected_uid, reasons]


func _fill() -> void:
	var sim: WorldSim = SimWorld.sim
	var who: ResidentState = sim.residents.get(GameState.selected_uid)
	if who == null:
		return
	set_title("Mural de bicos  •  %s" % who.name)
	text("Ofertas de hoje. Novas às 7h; um bico por pessoa por dia.", 12)
	for id: String in sim.gigs.offers():
		var job: Dictionary = sim.gigs.gig(id)
		var reason: String = sim.gigs.refusal(who, id)
		var column: VBoxContainer = box()
		var line: HBoxContainer = row(column)
		text("%s\n%d h  •  ƒ %d" % [job["name"], job["hours"], sim.gigs.pay_of(who, id)], 14, UiTheme.COCOA, line)
		var accept: Button = button("Aceitar", "gig_" + id.get_slice(".", 1), func() -> void:
			sim.gigs.accept(who.uid, id)
			visible = false, line)
		accept.disabled = not reason.is_empty()
		accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not reason.is_empty():
			text(reason, 12, Color(UiTheme.COCOA, 0.65), column)
