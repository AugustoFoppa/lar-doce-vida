class_name LegacyPanel
extends CardPanel
## Livro da família: fundar o legado, árvore, escolher herdeiro e relíquia.

var _founding: bool = false
var _asking: bool = false  ## escolhendo herdeiro pelo livro
var _picked: int = 0
var _speed: int = -1


func _init() -> void:
	title = "Livro da família"
	width = 900.0
	height = 470.0


## Aberto pelo menu: se ainda não há legado, escolhe o fundador.
func open_book() -> void:
	_founding = not SimWorld.sim.legacy.active
	_asking = false
	_picked = 0
	open()


func _process(delta: float) -> void:
	var sim: WorldSim = SimWorld.sim
	var asking: bool = not sim.legacy.pending().is_empty()
	if GameState.mode == GameState.Mode.LIVE and asking and not visible and sim.stories.pending.is_empty():
		_speed = GameClock.speed_index
		_founding = false
		open()
	if visible and asking and GameClock.speed_index != 0:
		GameClock.set_speed(0)
	if _speed >= 0 and not asking:
		GameClock.set_speed(_speed)
		_speed = -1
	super(delta)


func _key() -> String:
	var legacy: LegacyService = SimWorld.sim.legacy
	return "%s:%s:%s:%d:%d:%d:%d:%s:%d" % [_founding, _asking, legacy.pending(), _picked, legacy.book.size(),
			legacy.points, legacy.generation, legacy.book.values().map(func(e: Dictionary) -> String: return str(e["status"])),
			legacy.heir_uid]


func _fill() -> void:
	var legacy: LegacyService = SimWorld.sim.legacy
	if not legacy.active:
		_fill_founder(legacy)
		return
	match "heir" if _asking else legacy.pending():
		"heir":
			_fill_heir(legacy)
		"relic":
			_fill_relic(legacy)
		"certificate":
			_fill_certificate(legacy)
		_:
			_fill_book(legacy)


func _fill_founder(legacy: LegacyService) -> void:
	set_title("Começar um legado")
	text("Escolham quem funda a história da família. O envelhecimento fica ligado e cada geração ganha um herdeiro.", 15)
	for who: ResidentState in legacy.founders():
		button(who.name, "founder_%d" % who.uid, func() -> void:
			legacy.start(who.uid)
			_founding = false
			_last_key = "?")
	if legacy.founders().is_empty():
		text("É preciso ter um jovem ou adulto em casa.", 13, UiTheme.WINE)


func _fill_heir(legacy: LegacyService) -> void:
	set_title("Quem continua a história?")
	for who: ResidentState in legacy.candidates():
		var note: String = "" if who.age in LegacyService.GROWN else "  (assume quando virar jovem)"
		button(who.name + note, "heir_%d" % who.uid, func() -> void:
			legacy.choose_heir(who.uid)
			_asking = false
			_last_key = "?")
	if legacy.candidates().is_empty():
		text("Ainda não há filhos crescidos para escolher.", 14)
	button("Depois", "heir_later", func() -> void:
		legacy.postponed = true
		if _asking:
			_asking = false
		else:
			visible = false
		_last_key = "?")


func _fill_relic(legacy: LegacyService) -> void:
	set_title("Uma relíquia para a nova geração")
	text("Escolham o que fica de lembrança de %s. Dá para mudar de lugar, mas nunca se perde." % legacy.founder_name, 15)
	for id: String in legacy.relics_left():
		button("%s de %s" % [ContentDB.object(id).display_name, legacy.founder_name], "relic_" + id.get_slice(".", 2),
				func() -> void:
					var reason: String = legacy.choose_relic(id)
					if not reason.is_empty():
						SimWorld.sim.notify(reason)
						visible = false
					_last_key = "?")


func _fill_certificate(legacy: LegacyService) -> void:
	set_title("Certificado de família")
	var column: VBoxContainer = box(UiTheme.HONEY.lightened(0.4))
	text("Certificamos que a família %s chegou à %dª geração, a partir de %s, com %d pontos de legado." % [
			SimWorld.sim.family_name, legacy.generation, legacy.founder_name, legacy.points], 19, UiTheme.WINE, column)
	text("A Árvore da família já está em casa. A história continua enquanto vocês quiserem.", 14, UiTheme.COCOA, column)
	button("Guardar", "certificate_ok", func() -> void:
		legacy.certificate_pending = false
		_last_key = "?")


func _fill_book(legacy: LegacyService) -> void:
	set_title("Livro da família")
	text("Geração %d  ·  %d pontos de legado  ·  fundado por %s" % [legacy.generation, legacy.points, legacy.founder_name], 15)
	if legacy.next_heir == 0 and not legacy.candidates().is_empty():
		button("Escolher quem continua a história", "choose_heir", func() -> void:
			_asking = true
			_last_key = "?")
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var tree := FamilyTree.new()
	scroll.add_child(tree)
	body.add_child(scroll)
	tree.build(legacy)
	scroll.custom_minimum_size = Vector2(width, tree.custom_minimum_size.y + 14.0)
	tree.person_clicked.connect(func(uid: int) -> void:
		_picked = uid
		_last_key = "?")
	if not legacy.book.has(str(_picked)):
		text("Cliquem em alguém para ver a ficha e as lembranças.", 12)
		return
	_fill_person(legacy, legacy.entry(_picked))


func _fill_person(legacy: LegacyService, entry: Dictionary) -> void:
	var column: VBoxContainer = box()
	var traits: Array = (entry.get("traits", []) as Array).map(func(id: Variant) -> String:
			return ContentDB.library.traits[str(id)].display_name if ContentDB.library.traits.has(str(id)) else "")
	var aspiration: String = str(entry.get("aspiration", ""))
	text("%s  ·  %dª geração" % [entry["name"], int(entry["generation"])], 17, UiTheme.WINE, column)
	text("Jeito: %s" % (", ".join(PackedStringArray(traits)) if not traits.is_empty() else "ainda se descobrindo"), 13,
			UiTheme.COCOA, column)
	if ContentDB.library.aspirations.has(aspiration):
		text("Aspiração: %s" % ContentDB.library.aspirations[aspiration].display_name, 13, UiTheme.COCOA, column)
	if legacy.move_out_refusal(_picked).is_empty():
		button("Mudar para a vila", "move_out", func() -> void:
			legacy.move_out(_picked)
			_last_key = "?", column)
	for item: Dictionary in SimWorld.sim.diary.of(str(entry["name"])).slice(0, 8):
		text("Dia %d  ·  %s" % [int(item["day"]) + 1, item["text"]], 12, UiTheme.COCOA, column)
