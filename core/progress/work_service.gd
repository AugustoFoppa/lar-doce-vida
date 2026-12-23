class_name WorkService
extends RefCounted
## Emprego e escola: aviso, saída do lote, volta, salário, desempenho e nota.
## Sem nós; números em config.progress e data/careers.

const LEAVE := "int.work.leave"
const WORK := "work"
const SCHOOL := "school"

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.progress").get("work", {})


func school() -> Dictionary:
	return _world.config("config.progress").get("school", {})


func can_work(who: ResidentState) -> bool:
	return who.visit == "" and who.age in (rules().get("ages", []) as Array)


func is_student(who: ResidentState) -> bool:
	return who.visit == "" and who.age in (school().get("ages", []) as Array)


## {"kind", "start", "end", "days"} de quem tem onde ir; vazio para os demais.
func schedule(who: ResidentState) -> Dictionary:
	if is_student(who):
		var data: Dictionary = school()
		return {"kind": SCHOOL, "start": int(data["start_hour"]), "end": int(data["end_hour"]), "days": int(data["days"])}
	var career: CareerDef = _world.library.careers.get(who.career)
	if career == null or not can_work(who):
		return {}
	return {"kind": WORK, "start": career.start_hour, "end": career.end_hour, "days": career.days}


## Semana de 7 dias; as folgas ficam no fim.
static func is_workday(day: int, days: int) -> bool:
	return day % 7 < days


func salary(who: ResidentState) -> int:
	var career: CareerDef = _world.library.careers.get(who.career)
	if career == null:
		return 0
	var levels: Array = rules()["level_pay"]
	var bonus: float = 1.0 + career.pay_bonus_per_level * _world.skills.level_of(who, career.skill)
	return roundi(career.base_pay * float(levels[clampi(who.career_level, 1, levels.size()) - 1]) * bonus)


func title(who: ResidentState) -> String:
	var career: CareerDef = _world.library.careers.get(who.career)
	if career == null:
		return "Sem emprego"
	return career.titles[clampi(who.career_level, 1, career.titles.size()) - 1]


func hire(who: ResidentState, career_id: String) -> bool:
	if not _world.library.careers.has(career_id) or not can_work(who) or who.career == career_id:
		return false
	who.career = career_id
	who.career_level = 1
	who.performance = float(rules()["start_performance"])
	who.retired = false
	var career: CareerDef = _world.library.careers[career_id]
	_world.notify("%s começou como %s. Expediente das %dh às %dh." % [who.name, title(who), career.start_hour, career.end_hour])
	return true


func quit(who: ResidentState) -> void:
	if who.career.is_empty():
		return
	who.career = ""
	who.career_level = 1
	who.retired = false


## Faltar hoje (ou desistir de faltar).
func skip_today(who: ResidentState, skip: bool) -> void:
	who.skip_day = _world.day() if skip else -1


func tick() -> void:
	var minute_of_day: int = _world.minute % SimClock.MINUTES_PER_DAY
	for who: ResidentState in _world.residents.values():
		if who.visit != "":
			continue
		var stayed: bool = who.off_lot == Neighborhood.STAY
		if not who.off_lot.is_empty() and not stayed:
			if _world.minute >= who.away_until:
				_come_back(who)
			continue
		if not who.leaving.is_empty():
			if not who.queue.any(func(a: SimAction) -> bool: return a.interaction_id == LEAVE):
				_go(who)
			continue
		var plan: Dictionary = schedule(who)
		if not plan.is_empty() and is_workday(_world.day(), int(plan["days"])):
			var start: int = int(plan["start"]) * 60
			if minute_of_day == start - int(rules()["warn_minutes"]):
				_world.notify("%s sai para %s daqui a uma hora." % [who.name,
						"a escola" if plan["kind"] == SCHOOL else "o trabalho"])
			elif minute_of_day == start:
				if who.skip_day == _world.day():
					_miss(who, str(plan["kind"]))
				else:
					_leave(who, plan)
		_homework(who, minute_of_day)
		_pension(who, minute_of_day)


func _leave(who: ResidentState, plan: Dictionary) -> void:
	_drop_all(who)
	@warning_ignore("integer_division")
	var day_start: int = _world.minute / SimClock.MINUTES_PER_DAY * SimClock.MINUTES_PER_DAY
	who.away_until = day_start + int(plan["end"]) * 60
	# Quem ficou em casa sai de lá, fora da vista.
	if who.off_lot == Neighborhood.STAY:
		who.off_lot = str(plan["kind"])
		who.left_tone = "neutral"
		return
	who.leaving = str(plan["kind"])
	_world.runner.push(who, LEAVE, 0, _world.visitors.entry(), SimAction.Source.FORCED)


func _go(who: ResidentState) -> void:
	_drop_all(who)
	who.off_lot = who.leaving
	who.leaving = ""
	var emotions: Dictionary = _world.config("config.mood").get("emotions", {})
	who.left_tone = str((emotions.get(who.emotion, {}) as Dictionary).get("tone", "neutral"))
	who.position = WorldSim.cell_center(_world.visitors.entry())
	who.trail = PackedVector2Array([who.position])


func _drop_all(who: ResidentState) -> void:
	for action: SimAction in who.queue.duplicate():
		_world.runner.drop(who, action)


func _come_back(who: ResidentState) -> void:
	var kind: String = who.off_lot
	# Volta para casa; se a família está passeando, fica lá esperando.
	who.off_lot = "" if _world.town.at_home() else Neighborhood.STAY
	if who.off_lot.is_empty():
		who.position = WorldSim.cell_center(_world.visitors.entry())
		who.trail = PackedVector2Array([who.position])
	else:
		who.position = WorldSim.cell_center(_world.town.home_entry())
		who.trail = PackedVector2Array([who.position])
	who.idle_minutes = 0
	if kind == GigService.KIND:
		_world.gigs.come_back(who)
		return
	_apply_away(who)
	if kind == SCHOOL:
		_change_grade(who, float(school()["went"]))
		_world.notify("%s voltou da escola." % who.name)
		return
	if not _world.library.careers.has(who.career):
		return
	var pay: int = salary(who)
	_world.funds += pay
	_world.notify("%s voltou do trabalho e ganhou ƒ %d." % [who.name, pay])
	if who.retired:
		return
	var data: Dictionary = rules()
	var delta: float = float(data["went"])
	if who.left_tone == "good":
		delta += float(data["good_mood"])
	elif who.left_tone == "bad":
		delta += float(data["bad_mood"])
	_change_performance(who, delta)


## O dia fora cansa, alimenta e distrai; ninguém volta desmaiando.
func _apply_away(who: ResidentState) -> void:
	var data: Dictionary = rules()
	var floor_value: float = float(data["away_floor"])
	var effects: Dictionary = data["away_effects"]
	for need_id: String in effects:
		var before: float = who.needs[need_id]
		var after: float = before + float(effects[need_id])
		if float(effects[need_id]) < 0.0:
			after = maxf(after, minf(before, floor_value))
		who.needs[need_id] = WorldSim.exact(clampf(after, 0.0, 100.0))
	var fixed: Dictionary = data["away_set"]
	for need_id: String in fixed:
		who.needs[need_id] = float(fixed[need_id])


func _miss(who: ResidentState, kind: String) -> void:
	who.skip_day = -1
	if kind == SCHOOL:
		_change_grade(who, float(school()["missed"]))
		_world.notify("%s faltou à escola." % who.name)
		return
	_world.notify("%s faltou ao trabalho." % who.name)
	_change_performance(who, float(rules()["missed"]))


func _change_grade(who: ResidentState, delta: float) -> void:
	who.grade = clampf(who.grade + delta, 0.0, 100.0)


## Promove com desempenho alto e habilidade; demite quando zera.
func _change_performance(who: ResidentState, delta: float) -> void:
	var data: Dictionary = rules()
	var career: CareerDef = _world.library.careers[who.career]
	who.performance = clampf(who.performance + delta, 0.0, 100.0)
	if who.performance <= float(data["fire_at"]):
		_world.notify("%s perdeu o emprego de %s." % [who.name, title(who)])
		quit(who)
		return
	if who.performance < float(data["promote_at"]) or who.career_level >= career.titles.size():
		return
	var needed: int = int(data["skill_per_level"]) * who.career_level
	if _world.skills.level_of(who, career.skill) < needed:
		return
	who.career_level += 1
	who.performance = float(data["start_performance"])
	if who.career_level >= 5:
		_world.legacy.score("career5")
	_world.notify("Promoção! %s agora é %s (ƒ %d por dia)." % [who.name, title(who), salary(who)])
	_world.diary.add("promotion", "%s teve uma promoção e agora é %s." % [who.name, title(who)], [who])


func grade_letter(who: ResidentState) -> String:
	if who.grade >= 85.0:
		return "A"
	if who.grade >= 70.0:
		return "B"
	if who.grade >= 45.0:
		return "C"
	if who.grade >= 25.0:
		return "D"
	return "E"


## Criança livre no fim da tarde faz a lição sozinha.
func _homework(who: ResidentState, minute_of_day: int) -> void:
	var data: Dictionary = school()
	if not is_student(who) or minute_of_day != int(data["homework_hour"]) * 60 \
			or _world.autonomy_level != WorldSim.Autonomy.FULL or who.homework_day == _world.day() \
			or not is_workday(_world.day(), int(data["days"])):
		return
	if who.current() != null and who.current().source != SimAction.Source.AUTO:
		return
	var id: String = str(data["homework_interaction"])
	var def: InteractionDef = _world.library.interactions[id]
	for state: ObjectState in _world.lot.objects.values():
		if id in _world.library.objects[state.def_id].interactions and _world.refusal(who, def, state.uid).is_empty():
			_world.runner.drop_autonomous(who)
			_world.runner.push(who, id, state.uid, Vector2i.ZERO, SimAction.Source.AUTO)
			return


## Lição feita (conta uma vez por dia).
func homework_done(who: ResidentState) -> void:
	if not is_student(who) or who.homework_day == _world.day():
		return
	who.homework_day = _world.day()
	_change_grade(who, float(school()["homework"]))


func pension(who: ResidentState) -> int:
	return roundi(salary(who) * float(rules()["pension_rate"])) if who.retired else 0


func _pension(who: ResidentState, minute_of_day: int) -> void:
	if not who.retired or minute_of_day != int(rules()["pension_hour"]) * 60:
		return
	var career: CareerDef = _world.library.careers.get(who.career)
	if career != null and is_workday(_world.day(), career.days):
		_world.funds += pension(who)
		_world.notify("%s recebeu a aposentadoria: ƒ %d." % [who.name, pension(who)])
