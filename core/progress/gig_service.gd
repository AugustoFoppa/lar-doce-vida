class_name GigService
extends RefCounted
## Mural de bicos: trabalhos avulsos de algumas horas (config.gigs). O morador
## sai pelo portão, como no emprego, e recebe quando volta. Sem nós.

const KIND := "gig"

## uid (texto) -> {"gig", "pay", "day"} do bico em andamento ou já feito no dia.
var taken: Dictionary = {}

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.gigs")


func reset() -> void:
	taken.clear()


func gig(id: String) -> Dictionary:
	for entry: Variant in rules().get("gigs", []) as Array:
		if str((entry as Dictionary)["id"]) == id:
			return entry
	return {}


## As ofertas do dia (iguais para a mesma semente).
func offers(day: int = -1) -> Array[String]:
	var ids: Array = (rules().get("gigs", []) as Array).map(func(g: Dictionary) -> String: return str(g["id"]))
	var random := RandomNumberGenerator.new()
	random.seed = hash("gigs:%d:%d" % [_world.world_seed, _world.day() if day < 0 else day])
	var result: Array[String] = []
	while result.size() < int(rules().get("per_day", 3)) and not ids.is_empty():
		result.append(str(ids.pop_at(random.randi_range(0, ids.size() - 1))))
	return result


func pay_of(who: ResidentState, id: String) -> int:
	var data: Dictionary = gig(id)
	var value: int = int(data.get("pay", 0))
	if data.has("level_skill"):
		value += int(data.get("pay_per_level", 0)) * _world.skills.level_of(who, str(data["level_skill"]))
	return value


## Motivo para o morador não poder aceitar agora, ou "".
func refusal(who: ResidentState, id: String) -> String:
	var data: Dictionary = gig(id)
	if data.is_empty() or not id in offers():
		return "Essa oferta já passou"
	if who.visit != "" or not who.age in (rules().get("ages", []) as Array):
		return "Só jovens, adultos e idosos"
	if _world.hour() < int(rules().get("from_hour", 7)) or _world.hour() >= int(rules().get("to_hour", 18)):
		return "O mural abre das %dh às %dh" % [int(rules().get("from_hour", 7)), int(rules().get("to_hour", 18))]
	if _world.is_out(who):
		return "%s está fora" % who.name
	if int((taken.get(str(who.uid), {}) as Dictionary).get("day", -1)) == _world.day():
		return "Um bico por dia"
	var plan: Dictionary = _world.work.schedule(who)
	if not plan.is_empty() and WorkService.is_workday(_world.day(), int(plan["days"])) and who.skip_day != _world.day():
		var start: int = int(plan["start"])
		if _world.hour() < int(plan["end"]) and _world.hour() + int(data["hours"]) > start:
			return "Bate com o horário do trabalho"
	if data.has("skill") and _world.skills.level_of(who, str(data["skill"])) < int(data.get("level", 1)):
		return "Precisa de %s %d" % [_world.library.skills[str(data["skill"])].display_name, int(data.get("level", 1))]
	return ""


func accept(uid: int, id: String) -> String:
	var who: ResidentState = _world.residents.get(uid)
	if who == null:
		return "Escolha um morador"
	var reason: String = refusal(who, id)
	if not reason.is_empty():
		return reason
	for action: SimAction in who.queue.duplicate():
		_world.runner.drop(who, action)
	taken[str(uid)] = {"gig": id, "pay": pay_of(who, id), "day": _world.day()}
	who.away_until = _world.minute + int(gig(id)["hours"]) * SimClock.MINUTES_PER_HOUR
	who.leaving = KIND
	_world.runner.push(who, WorkService.LEAVE, 0, _world.visitors.entry(), SimAction.Source.FORCED)
	_world.notify("%s saiu para um bico: %s." % [who.name, str(gig(id)["name"]).to_lower()])
	return ""


## Volta do bico: cansaço proporcional às horas e o pagamento.
func come_back(who: ResidentState) -> void:
	var data: Dictionary = taken.get(str(who.uid), {})
	var job: Dictionary = gig(str(data.get("gig", "")))
	var hours: float = float(job.get("hours", 0))
	var floor_value: float = float(rules().get("need_floor", 10))
	var per_hour: Dictionary = rules().get("per_hour", {})
	for need_id: String in per_hour:
		var before: float = who.needs[need_id]
		who.needs[need_id] = WorldSim.exact(maxf(before + float(per_hour[need_id]) * hours, minf(before, floor_value)))
	var pay: int = int(data.get("pay", 0))
	_world.funds += pay
	who.counters["gigs"] = who.counters.get("gigs", 0) + 1
	_world.notify("%s voltou do bico e ganhou ƒ %d." % [who.name, pay])


func to_dict() -> Dictionary:
	return {"taken": taken.duplicate(true)}


func load_dict(data: Dictionary) -> void:
	reset()
	for key: Variant in data.get("taken", {}) as Dictionary:
		var entry: Dictionary = data["taken"][key]
		taken[str(key)] = {"gig": str(entry.get("gig", "")), "pay": int(entry.get("pay", 0)), "day": int(entry.get("day", -1))}
