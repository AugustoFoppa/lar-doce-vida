class_name Economy
extends RefCounted
## Contas da casa: chegam de tempos em tempos; sem pagar, TV e computador param.
## Sem nós; números em config.progress.bills.

var debt: int = 0
var due_minute: int = 0
var auto_pay: bool = false

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.progress").get("bills", {})


func reset() -> void:
	debt = 0
	due_minute = 0
	auto_pay = false


## Terreno + construção + objetos da casa da família.
func house_value() -> int:
	var lot: LotState = _world.town.home_lot()
	return build_value(lot) + furniture_value(lot)


func furniture_value(lot: LotState) -> int:
	var total: int = 0
	for state: ObjectState in lot.objects.values():
		total += _world.library.objects[state.def_id].price
	return total


## Terreno + paredes, portas, janelas e pisos.
func build_value(lot: LotState) -> int:
	var library: ContentLibrary = _world.library
	var template: Dictionary = library.lots.get(lot.def_id, {})
	var total: int = int((template.get("neighborhood", {}) as Dictionary).get("land", rules().get("land_value", 0)))
	var build: Dictionary = _world.config("config.build")
	for id: String in lot.fences.values():
		total += int(build.get("gate_price" if id == "gate" else "fence_price", 10))
	total += lot.walls.size() * int(_world.config("config.build").get("wall_price", 0))
	for id: String in lot.openings.values():
		total += library.openings[id].price
	for id: String in lot.floors.values():
		total += library.floors[id].price
	return total


func bill_for(value: int) -> int:
	var rate: float = float(rules()["top_rate"])
	for bracket: Array in rules()["brackets"]:
		if value <= int(bracket[0]):
			rate = float(bracket[1])
			break
	return roundi(value * rate)


## Passou do prazo sem pagar?
func cut_off() -> bool:
	return debt > 0 and _world.minute >= due_minute


## Este objeto está sem luz?
func is_cut(def: ObjectDef) -> bool:
	return _world.town.at_home() and cut_off() and (rules()["cut_tags"] as Array).any(func(tag: Variant) -> bool: return str(tag) in def.tags)


func pay() -> bool:
	if debt <= 0 or _world.funds < debt:
		return false
	_world.funds -= debt
	_world.notify("Contas pagas: ƒ %d." % debt)
	debt = 0
	return true


func tick() -> void:
	var data: Dictionary = rules()
	var minute: int = _world.minute
	var every: int = int(data["every_days"])
	if not _world.challenge.bills_suspended() and _world.day() > 0 and _world.day() % every == 0 and minute % SimClock.MINUTES_PER_DAY == int(data["hour"]) * 60:
		var amount: int = bill_for(house_value())
		if debt == 0:
			due_minute = minute + int(data["due_days"]) * SimClock.MINUTES_PER_DAY
		debt += amount
		_world.notify("Chegaram as contas: ƒ %d. Pague até o dia %d." % [amount, due_minute / SimClock.MINUTES_PER_DAY + 1])
	if debt <= 0:
		return
	if auto_pay:
		pay()
	elif minute == due_minute - SimClock.MINUTES_PER_DAY:
		_world.notify("Lembrete: as contas vencem amanhã (ƒ %d)." % debt)
	elif minute == due_minute:
		_world.notify("Contas atrasadas: TV e computador ficaram sem luz.")
		_stop_cut_actions()


func _stop_cut_actions() -> void:
	for who: ResidentState in _world.residents.values():
		for action: SimAction in who.queue.duplicate():
			var target: ObjectState = _world.lot.objects.get(action.target_uid)
			if target != null and is_cut(_world.library.objects[target.def_id]) \
					and _world.library.interactions[action.interaction_id].target == "object":
				_world.runner.drop(who, action)


func to_dict() -> Dictionary:
	return {"debt": debt, "due": due_minute, "auto_pay": auto_pay}


func load_dict(data: Dictionary) -> void:
	debt = int(data.get("debt", 0))
	due_minute = int(data.get("due", 0))
	auto_pay = bool(data.get("auto_pay", false))
