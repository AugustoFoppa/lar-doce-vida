class_name ProgressPanel
extends PanelContainer
## Perfil do morador selecionado: desejos e aspiração, habilidades, carreira ou
## escola e a casa (contas). Só mostra e chama o núcleo.

const TABS: Array[String] = ["Perfil", "Habilidades", "Carreira", "Casa"]
const WIDTH := 400.0

var tab: int = 0

var _tabs := HBoxContainer.new()
var _list := VBoxContainer.new()
var _key: String = ""


func _init() -> void:
	name = "progress_panel"
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_tabs.add_theme_constant_override("separation", 4)
	box.add_child(_tabs)
	for i: int in TABS.size():
		var button: Button = UiTheme.button(TABS[i])
		button.name = "tab_%d" % i
		button.toggle_mode = true
		button.pressed.connect(show_tab.bind(i))
		_tabs.add_child(button)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(WIDTH, 290)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	position = Vector2(10, 100)


func toggle() -> void:
	visible = not visible
	_key = ""
	refresh()


func show_tab(index: int) -> void:
	tab = index
	_key = ""
	refresh()


func refresh() -> void:
	if not visible:
		return
	for i: int in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).set_pressed_no_signal(i == tab)
	var sim: WorldSim = SimWorld.sim
	var who: ResidentState = sim.residents.get(GameState.selected_uid)
	if who == null:
		return
	var key: String = _state_key(sim, who)
	if key == _key:
		return
	_key = key
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	match tab:
		0:
			_profile(sim, who)
		1:
			_skills(sim, who)
		2:
			_career(sim, who)
		3:
			_house(sim)


## Muda quando algo que a aba mostra muda.
func _state_key(sim: WorldSim, who: ResidentState) -> String:
	var parts: Array = [tab, who.uid, who.age, who.age_days, who.pregnant_until, sim.day()]
	match tab:
		0:
			parts.append_array([who.wants, who.points, who.rewards, who.goals_done, who.aspiration, who.traits])
		1:
			for id: String in who.skills:
				parts.append_array([id, floori(who.skills[id] / 3.0)])
		2:
			parts.append_array([who.career, who.career_level, roundi(who.performance), roundi(who.grade),
					who.skip_day, who.off_lot, who.retired, sim.day()])
		3:
			parts.append_array([sim.life.aging, sim.life.duration, sim.life.death, sim.economy.debt, sim.economy.auto_pay, sim.lot.revision, sim.funds >= sim.economy.debt,
					sim.day(), sim.economy.cut_off()])
	return str(parts)


func _title(text: String) -> void:
	_list.add_child(UiTheme.label(text, 18))


func _line(text: String, size: int = 14) -> Label:
	var label: Label = UiTheme.label(text, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH - 20
	_list.add_child(label)
	return label


func _button(text: String, action: Callable) -> Button:
	var button: Button = UiTheme.button(text)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(func() -> void:
		action.call()
		_key = "")
	_list.add_child(button)
	return button


func _bar(label: String, fraction: float, color: Color, value: String) -> void:
	var row := HBoxContainer.new()
	var name_label: Label = UiTheme.label(label, 14)
	name_label.custom_minimum_size.x = 110
	row.add_child(name_label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = fraction
	bar.custom_minimum_size = Vector2(180, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", UiTheme.box(color, 6, 1, 0))
	row.add_child(bar)
	row.add_child(UiTheme.label(" " + value, 14))
	_list.add_child(row)


static func age_name(age: String) -> String:
	for pair: Array in ContentDB.config("config.creator").get("ages", []) as Array:
		if pair[0] == age:
			return pair[1]
	return "Bebê" if age == "baby" else age


func _profile(sim: WorldSim, who: ResidentState) -> void:
	_title("%s — %s" % [who.name, age_name(who.age)])
	if not sim.life.aging:
		_line("O tempo não envelhece ninguém.")
	elif who.age != ResidentState.AGES.back():
		var left: int = sim.life.days_left(who)
		_line("Próximo aniversário: %s." % ("hoje às 18h" if left <= 1 else "em %d dias" % left))
	if who.pregnant_until > 0:
		_line("Bebê a caminho: faltam %d dia(s)." % ceili(float(who.pregnant_until - sim.minute) / SimClock.MINUTES_PER_DAY))
	if who.age == "baby":
		_line("Os adultos da casa dão mamadeira, trocam a fralda e ninam. Sem adulto em casa, a babá cuida.")
		return
	var traits: Array = who.traits.map(func(id: String) -> String:
			return ContentDB.library.traits[id].display_name if ContentDB.library.traits.has(id) else id)
	_line("Traços: " + (", ".join(traits) if not traits.is_empty() else "nenhum"))
	_title("Desejos")
	if who.wants.is_empty():
		_line("Nenhum por enquanto.")
	for want: Dictionary in who.wants:
		var data: Dictionary = ContentDB.library.wants.get(want["id"], {})
		_line(("● Feito: " if want["done"] else "○ ") + str(data.get("text", "")))
	var settings: Dictionary = sim.wants.rules()
	var step: int = int(settings.get("reward_every", 500))
	_bar("Pontos", float(who.points % step) / step, UiTheme.HONEY, "%d" % who.points)
	for reward: Dictionary in settings.get("rewards", []) as Array:
		if str(reward["id"]) in who.rewards:
			_line("Recompensa: " + str(reward["name"]))
	var aspiration: TraitDef = ContentDB.library.aspirations.get(who.aspiration)
	if aspiration == null:
		return
	_title("Aspiração: " + aspiration.display_name)
	for i: int in aspiration.goals.size():
		_line(("● " if i in who.goals_done else "○ ") + str(aspiration.goals[i]["text"]))
	if who.goals_done.size() == aspiration.goals.size():
		_line("Selo conquistado: %s!" % aspiration.display_name)


func _skills(sim: WorldSim, who: ResidentState) -> void:
	_title("Habilidades de " + who.name)
	if who.age == "baby":
		_line("Ainda está aprendendo a segurar a mamadeira.")
		return
	var defs: Array = ContentDB.library.skills.values()
	defs.sort_custom(func(a: SkillDef, b: SkillDef) -> bool: return a.order < b.order)
	for def: SkillDef in defs:
		_bar(def.display_name, sim.skills.progress(who, def.id), def.color, "nível %d" % sim.skills.level_of(who, def.id))
		_line(def.description, 12)


func _career(sim: WorldSim, who: ResidentState) -> void:
	var skip: bool = who.skip_day == sim.day()
	if sim.work.is_student(who):
		var school: Dictionary = sim.work.school()
		_title("Escola")
		_line("Das %dh às %dh, %d dias por semana." % [school["start_hour"], school["end_hour"], school["days"]])
		_bar("Nota " + sim.work.grade_letter(who), who.grade / 100.0, UiTheme.GOOD, "%d" % roundi(who.grade))
		_line("Ir às aulas e fazer a lição (computador ou mesa) aumenta a nota.", 12)
		_button("Vou à aula" if skip else "Faltar hoje", sim.work.skip_today.bind(who, not skip))
		return
	if who.retired:
		_title("Aposentadoria")
		_line("%s se aposentou como %s e recebe ƒ %d por dia útil." % [who.name, sim.work.title(who), sim.work.pension(who)])
		return
	if not sim.work.can_work(who):
		_line("%s não tem idade para trabalhar." % who.name)
		return
	var career: CareerDef = ContentDB.library.careers.get(who.career)
	if career != null:
		_title("%s — %s" % [sim.work.title(who), career.display_name])
		_line("Cargo %d de %d • ƒ %d por dia" % [who.career_level, career.titles.size(), sim.work.salary(who)])
		_line("Das %dh às %dh, %d dias por semana." % [career.start_hour, career.end_hour, career.days])
		_line("Hoje é dia de folga." if not WorkService.is_workday(sim.day(), career.days) else "Hoje é dia de trabalho.")
		_bar("Desempenho", who.performance / 100.0, UiTheme.GOOD, "%d" % roundi(who.performance))
		if who.career_level < career.titles.size():
			var work: Dictionary = sim.work.rules()
			_line("Promoção: desempenho %d e %s nível %d." % [work["promote_at"],
					ContentDB.library.skills[career.skill].display_name, int(work["skill_per_level"]) * who.career_level], 13)
		_button("Vou trabalhar" if skip else "Faltar hoje", sim.work.skip_today.bind(who, not skip))
		_button("Pedir demissão", sim.work.quit.bind(who))
		_title("Outras carreiras")
	else:
		_title("Procurar emprego")
		_line("A candidatura é feita pelo telefone ou computador da casa.", 12)
	for option: CareerDef in ContentDB.library.careers.values():
		if option.id == who.career:
			continue
		var button: Button = _button("%s: %s, %dh–%dh, ƒ %d" % [option.display_name, option.titles[0],
				option.start_hour, option.end_hour, option.base_pay], sim.apply_job.bind(who.uid, option.id))
		button.name = option.id.replace(".", "_")


func _life_settings(sim: WorldSim) -> void:
	var life: Lifecycle = sim.life
	_title("Tempo de vida")
	var aging: Button = _button("Envelhecimento: " + ("ligado" if life.aging else "desligado"),
			func() -> void: life.aging = not life.aging)
	aging.name = "aging_toggle"
	var options: Array = life.rules()["duration_options"]
	_button("Duração das fases: %s×" % str(life.duration).trim_suffix(".0"), func() -> void:
		life.duration = float(options[(options.find(life.duration) + 1) % options.size()]))
	_button("Despedida por velhice: " + ("ligada" if life.death else "desligada"),
			func() -> void: life.death = not life.death)


func _house(sim: WorldSim) -> void:
	var economy: Economy = sim.economy
	var bills: Dictionary = economy.rules()
	var value: int = economy.house_value()
	_title("Contas da casa")
	_line("Valor da casa: %s" % TopBar.money(value))
	_line("A cada %d dias chega uma conta de cerca de %s." % [bills["every_days"], TopBar.money(economy.bill_for(value))])
	if economy.debt > 0:
		@warning_ignore("integer_division")
		var due: int = economy.due_minute / SimClock.MINUTES_PER_DAY + 1
		_line("A pagar: %s (%s)" % [TopBar.money(economy.debt),
				"atrasada: TV e computador sem luz" if economy.cut_off() else "vence no dia %d" % due], 16)
		var pay: Button = _button("Pagar agora", economy.pay)
		pay.name = "pay_bills"
		pay.disabled = sim.funds < economy.debt
	else:
		_line("Nada a pagar.")
	_button("Pagar sozinho: " + ("ligado" if economy.auto_pay else "desligado"),
			func() -> void: economy.auto_pay = not economy.auto_pay)
	_life_settings(sim)
