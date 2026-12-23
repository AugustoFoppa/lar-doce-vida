class_name ChallengePanel
extends CardPanel
## Etapa atual, metas com marcação e dia do desafio. "Desistir" vira jogo livre.

signal move_in_requested()

var _confirming: bool = false


func _ready() -> void:
	name = "challenge_panel"
	title = "Desafio"
	height = 360
	super._ready()


func open() -> void:
	_confirming = false
	super.open()


func _key() -> String:
	var challenge: ChallengeService = SimWorld.sim.challenge
	var numbers: Array = []
	if challenge.active() and challenge.stage < challenge.stages().size():
		for goal: Variant in (challenge.stages()[challenge.stage] as Dictionary).get("goals", []):
			numbers.append(challenge.measure(goal as Dictionary))
	if challenge.kind() == "build":
		return "build:%s:%d:%d:%s:%s" % [challenge.result, SimWorld.sim.village.broken.size(), SimWorld.sim.lot.revision, challenge.id, _confirming]
	return "%s:%d:%d:%s:%s:%s" % [challenge.id, challenge.stage, challenge.day_number(), numbers, challenge.done, _confirming]


func _fill() -> void:
	var challenge: ChallengeService = SimWorld.sim.challenge
	if not challenge.active():
		set_title("Desafio")
		text("Vocês estão em jogo livre.")
		return
	set_title(str(challenge.data()["name"]))
	if challenge.kind() == "build":
		_fill_work(challenge)
		return
	var medal: String = "" if challenge.medal == 0 else "  •  medalha de %s" % ChallengeService.MEDALS[challenge.medal]
	text("Dia %d%s" % [challenge.day_number(), medal], 15, UiTheme.WINE)
	var rules: Dictionary = challenge.data().get("medals", {})
	if challenge.medal == 0 and int(rules.get("gold_days", 0)) > 0:
		text("Ouro até o dia %d, prata até o dia %d. Passar disso ainda vale bronze." % [rules["gold_days"], rules["silver_days"]], 12)
	var stages: Array = challenge.stages()
	for index: int in stages.size():
		var stage: Dictionary = stages[index]
		var current: bool = index == challenge.stage
		var column: VBoxContainer = box(UiTheme.HONEY.lightened(0.45) if current else UiTheme.SAND)
		var mark: String = "✔ " if index < challenge.stage else ""
		var optional: String = " (se quiser)" if bool(stage.get("optional", false)) else ""
		text("%sEtapa %d: %s%s" % [mark, index + 1, stage.get("name", ""), optional], 15, UiTheme.COCOA, column)
		if not current:
			continue
		var goals: Array = stage.get("goals", [])
		for i: int in goals.size():
			var done: bool = challenge.goal_done(index, i)
			var progress: Vector2i = challenge.measure(goals[i] as Dictionary)
			var count: String = "" if done or progress.y <= 1 else "  (%d de %d)" % [mini(progress.x, progress.y), progress.y]
			text("%s  %s%s" % ["✔" if done else "○", (goals[i] as Dictionary).get("text", ""), count], 13,
					UiTheme.GOOD.darkened(0.25) if done else UiTheme.COCOA, column)
	_give_up_row(challenge)


func _give_up_row(challenge: ChallengeService) -> void:
	if _confirming:
		text("Desistir do desafio? A casa, a família e o dinheiro continuam como estão.", 13, UiTheme.WINE)
		var line: HBoxContainer = row()
		button("Desistir", "give_up_confirm", func() -> void:
			challenge.give_up()
			_confirming = false, line)
		button("Voltar", "give_up_back", func() -> void: _confirming = false, line)
	else:
		button("Desistir do desafio", "give_up", func() -> void: _confirming = true)


## Obra: o pedido, os consertos, a entrega e a vistoria.
func _fill_work(challenge: ChallengeService) -> void:
	var sim: WorldSim = SimWorld.sim
	var rules: Dictionary = challenge.data()["inspection"]
	text("%s  (moram %d)" % [rules.get("brief", ""), rules.get("people", 1)], 14)
	for item: Variant in rules.get("theme", []) as Array:
		text("• %s" % (item as Dictionary).get("text", ""), 12)
	var cost: int = int(challenge.rule("fix_cost", 0))
	for uid: int in sim.lot.objects:
		if sim.village.is_broken(uid):
			var line: HBoxContainer = row()
			text("Precisa de conserto: %s" % ContentDB.object(sim.lot.objects[uid].def_id).display_name, 13, UiTheme.WINE, line)
			button("Consertar (%s)" % TopBar.money(cost), "fix_%d" % uid, func() -> void: challenge.fix(uid), line)
	button("Entregar obra", "deliver", func() -> void: challenge.deliver())
	if not challenge.result.is_empty():
		_fill_result(challenge)
	_give_up_row(challenge)


func _fill_result(challenge: ChallengeService) -> void:
	var stars: int = int(challenge.result["stars"])
	var column: VBoxContainer = box(UiTheme.HONEY.lightened(0.45))
	text("%s deu a nota: %d de 100   %s" % [Inspection.INSPECTOR, int(challenge.result["total"]),
			"★".repeat(stars) + "☆".repeat(5 - stars)], 17, UiTheme.WINE, column)
	for line: Variant in challenge.result["lines"] as Array:
		var data: Dictionary = line
		var hint: String = "" if str(data["hint"]).is_empty() else "  —  " + str(data["hint"])
		text("%d/%d  %s%s" % [roundi(float(data["points"])), int(data["max"]), data["label"], hint], 12, UiTheme.COCOA, column)
	if DisplayServer.get_name() != "headless" and not challenge.before.is_empty():
		var pictures: HBoxContainer = row()
		for pair: Array in [["Antes", challenge.before], ["Depois", SimWorld.sim.lot.to_dict()]]:
			var holder := VBoxContainer.new()
			holder.add_child(UiTheme.label(str(pair[0]), 13))
			holder.add_child(_picture(pair[1] as Dictionary))
			pictures.add_child(holder)
	button("Mudar uma família para cá", "move_in", func() -> void:
		visible = false
		move_in_requested.emit())


func _picture(lot_data: Dictionary) -> Control:
	var errors: Array[String] = []
	var counter: Array[int] = [100000]
	var lot: LotState = LotState.from_dict(lot_data, ContentDB.library, func() -> int:
			counter[0] += 1
			return counter[0], errors)
	return HouseChooser.preview(ContentDB.library, lot)
