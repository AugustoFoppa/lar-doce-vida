class_name Climate
extends RefCounted
## Calendário, estações e clima. O tempo de cada dia sai da semente do mundo e
## do número do dia (nada a salvar além das opções). Números em config.seasons.

var season_length: int = 7
## "" = o ano passa; senão a estação fica fixa.
var locked: String = ""

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func rules() -> Dictionary:
	return _world.config("config.seasons")


func reset() -> void:
	season_length = int(rules().get("days_per_season", 7))
	locked = ""


## `day` = 0 no primeiro dia (primavera).
func season_of(day: int) -> String:
	if not locked.is_empty():
		return locked
	var order: Array = rules()["order"]
	@warning_ignore("integer_division")
	return str(order[(day / season_length) % order.size()])


func season() -> String:
	return season_of(_world.day())


## 1 = primeiro dia da estação.
func day_of_season(day: int) -> int:
	return day % season_length + 1


func season_data(day: int) -> Dictionary:
	return rules()["seasons"][season_of(day)]


## {"season", "sky", "temp"}
func weather(day: int) -> Dictionary:
	var data: Dictionary = season_data(day)
	var random := RandomNumberGenerator.new()
	random.seed = hash([_world.world_seed, day, "weather"])
	var weights: Dictionary = data["weather"]
	var total: float = 0.0
	for value: float in weights.values():
		total += value
	var roll: float = random.randf() * total
	var sky: String = "sunny"
	for key: String in weights:
		roll -= float(weights[key])
		if roll < 0.0:
			sky = key
			break
	var span: Array = data["temp"]
	if sky == "sunny" and random.randf() < float(data.get("heat_chance", 0.0)):
		span = data["hot_temp"]
	var temp: int = random.randi_range(int(span[0]), int(span[1]))
	# Neve só no frio.
	if sky == "snow":
		temp = mini(temp, int(rules()["cold_at"]))
	return {"season": season_of(day), "sky": sky, "temp": temp}


func today() -> Dictionary:
	return weather(_world.day())


func is_hot() -> bool:
	return int(today()["temp"]) >= int(rules()["hot_at"])


func is_cold() -> bool:
	return int(today()["temp"]) <= int(rules()["cold_at"])


func sky() -> String:
	return str(today()["sky"])


## A ação pede um tempo específico? ("rain", "snow" ou "warm")
func allows(requirement: String) -> bool:
	match requirement:
		"":
			return true
		"warm":
			return int(today()["temp"]) >= int(rules()["warm_at"]) and sky() != "rain"
		_:
			return sky() == requirement


func refusal_text(requirement: String) -> String:
	return str({"rain": "Só com chuva", "snow": "Só com neve", "warm": "Está frio para isso"}.get(requirement, "Agora não"))


# --- Lugar -----------------------------------------------------------------------

## Ao ar livre: no térreo e fora de qualquer cômodo.
func is_outdoor(cell: Vector2i) -> bool:
	return _world.lot.grid.in_bounds(cell) and _world.lot.grid.level_of(cell) == 0 \
			and _world.rooms().room_at(cell) == null


func resident_outdoor(who: ResidentState) -> bool:
	return is_outdoor(WorldSim.cell_of(who.position))


func _near_fireplace(cell: Vector2i) -> bool:
	var room: RoomMap.Room = _world.rooms().room_at(cell)
	if room == null:
		return false
	for state: ObjectState in _world.lot.objects.values():
		if "fireplace" in _world.library.objects[state.def_id].tags and _world.rooms().room_at(state.cell) == room:
			return true
	return false


## Condições de humor que o tempo cria onde o morador está.
func around(who: ResidentState) -> Dictionary:
	var cell: Vector2i = WorldSim.cell_of(who.position)
	return {
		"hot": is_hot() and is_outdoor(cell),
		"cozy": is_cold() and _near_fireplace(cell),
		"holiday": not holiday(_world.day()).is_empty(),
	}


## Gasto extra do minuto para quem está ao ar livre.
func affect(who: ResidentState, need_id: String, amount: float) -> float:
	if not need_id in ["need.hygiene", "need.energy"] or not resident_outdoor(who):
		return amount
	if need_id == "need.hygiene" and sky() == "rain":
		return amount + float(rules()["rain_hygiene_per_minute"])
	if need_id == "need.energy" and is_hot():
		return amount * float(rules()["heat_energy_factor"])
	return amount


## Objetos de fora atraem menos com chuva ou neve.
func outdoor_factor(state: ObjectState) -> float:
	if sky() in ["rain", "snow"] and is_outdoor(state.cell):
		return float(rules()["outdoor_bad_weather_factor"])
	return 1.0


# --- Datas -------------------------------------------------------------------------

## A data especial do dia, ou {}.
func holiday(day: int) -> Dictionary:
	var current: String = season_of(day)
	for entry: Variant in rules()["holidays"] as Array:
		var data: Dictionary = entry
		if str(data["season"]) == current and int(data["day"]) == day_of_season(day):
			return data
	return {}


func tick() -> void:
	var minute_of_day: int = _world.minute % SimClock.MINUTES_PER_DAY
	var day: int = _world.day()
	if minute_of_day == 0 and day > 0 and season_of(day) != season_of(day - 1):
		_world.notify("Chegou %s!" % ("o " if season_of(day) in ["summer", "autumn", "winter"] else "a ") \
				+ str(season_data(day)["name"]))
	if minute_of_day == int(rules()["warn_hour"]) * 60 and not holiday(day + 1).is_empty():
		_world.notify("Amanhã é %s!" % holiday(day + 1)["name"])
	var today_holiday: Dictionary = holiday(day)
	if today_holiday.has("gift_hour") and minute_of_day == int(today_holiday["gift_hour"]) * 60:
		for who: ResidentState in _world.household_members():
			_world.change_need(who, "need.fun", float(today_holiday["gift_fun"]))
		_world.notify("Presentes debaixo da árvore! Todo mundo se animou.")
	if minute_of_day == int(rules()["melt_hour"]) * 60 and sky() == "sunny":
		_melt()


# --- Neve ----------------------------------------------------------------------

## O boneco fica pronto perto de quem o fez, sempre com folga de paredes e
## móveis para nunca fechar uma passagem.
func build_snowman(who: ResidentState) -> void:
	var def: ObjectDef = _world.library.objects[str(rules()["snowman_object"])]
	var from: Vector2i = WorldSim.cell_of(who.position)
	var near: Array[Vector2i] = []
	for ring: int in range(1, 4):
		for x: int in range(-ring, ring + 1):
			for y: int in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) == ring:
					near.append(from + Vector2i(x, y))
	for cell: Vector2i in near:
		if is_outdoor(cell) and _has_room(cell) and _world.editor.check_place(def.id, cell, 0).is_empty():
			var state: ObjectState = _world.lot.place_object(def, _world.new_uid(), cell, 0)
			state.bought_day = _world.day()
			_world.lot_changed([])
			return


func _has_room(cell: Vector2i) -> bool:
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			if _world.lot.grid.occupant(cell + Vector2i(x, y)) != 0:
				return false
	var center: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	for edge: Vector3i in _world.lot.walls:
		if LotEdges.center(edge).distance_to(center) < 1.6:
			return false
	return true


func _melt() -> void:
	var melted: Array = []
	for state: ObjectState in _world.lot.objects.values():
		if state.def_id == str(rules()["snowman_object"]) and state.bought_day < _world.day():
			melted.append(state.uid)
	for uid: int in melted:
		_world.lot.remove_object(uid)
	if not melted.is_empty():
		_world.lot_changed(melted)
		_world.notify("O boneco de neve derreteu ao sol.")


func to_dict() -> Dictionary:
	return {"length": season_length, "locked": locked}


func load_dict(data: Dictionary) -> void:
	reset()
	season_length = maxi(int(data.get("length", season_length)), 1)
	var saved: String = str(data.get("locked", ""))
	locked = saved if (rules()["seasons"] as Dictionary).has(saved) else ""
