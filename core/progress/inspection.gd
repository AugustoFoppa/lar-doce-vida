class_name Inspection
extends RefCounted
## Vistoria de uma obra (0 a 100 pontos, 1 a 5 estrelas), feita pela vizinha
## Dona Amélia. Partes: Vida 40, Luz 20, Aconchego 20 e Tema 20. Sem nós.

const INSPECTOR := "Dona Amélia"

const LIFE: Array[Array] = [
	["beds", "Camas para todo mundo", "Faltam camas para quem vai morar aqui."],
	["toilet", "Vaso", "Um vaso faria muita falta."],
	["shower", "Chuveiro ou banheira", "E o banho, meus queridos?"],
	["stove", "Fogão", "Sem fogão não tem bolo para me oferecer."],
	["fridge", "Geladeira", "Onde vão guardar o leite?"],
	["sink", "Pia", "Falta uma pia para lavar as mãos."],
	["table", "Mesa com assento", "Uma mesa com cadeira deixa a refeição gostosa."],
	["fun", "Um lazer", "Só trabalho não dá: ponham algo para se distrair."],
]


## {"total", "stars", "lines": [{"label", "points", "max", "hint"}]}
static func evaluate(world: WorldSim, data: Dictionary) -> Dictionary:
	var rules: Dictionary = data.get("inspection", {})
	var lines: Array[Dictionary] = []
	var people: int = int(rules.get("people", 1))
	var have: Dictionary = _life(world, people)
	for entry: Array in LIFE:
		var ok: bool = bool(have.get(entry[0], false))
		lines.append(_line(str(entry[1]), 5.0 if ok else 0.0, 5.0, "" if ok else str(entry[2])))
	var rooms: Array[RoomMap.Room] = world.rooms().rooms
	var windows: float = 0.0
	var lights: float = 0.0
	var cozy: float = 0.0
	for room: RoomMap.Room in rooms:
		windows += 1.0 if room.has_window else 0.0
		lights += 1.0 if room.has_light else 0.0
		cozy += clampf(room.ambience / 6.0, 0.0, 1.0)
	var count: float = maxf(rooms.size(), 1.0)
	lines.append(_line("Janelas", 10.0 * windows / count, 10.0,
			"" if windows >= count else "Tem cômodo sem janela: um pouco de sol faz bem."))
	lines.append(_line("Luz acesa", 10.0 * lights / count, 10.0,
			"" if lights >= count else "Ponham um abajur ou lustre em cada cômodo."))
	lines.append(_line("Aconchego", 20.0 * cozy / count, 20.0,
			"" if cozy >= count - 0.01 and not rooms.is_empty() else "Plantas, quadros e tapetes deixam tudo com cara de lar."))
	for rule: Variant in rules.get("theme", []) as Array:
		var item: Dictionary = rule
		var ok: bool = _theme(world, data, item)
		lines.append(_line(str(item.get("text", "")), float(item["points"]) if ok else 0.0, float(item["points"]),
				"" if ok else "Ainda falta: %s." % str(item.get("text", "")).to_lower()))
	var total: float = 0.0
	for line: Dictionary in lines:
		total += float(line["points"])
	var points: int = roundi(total)
	return {"total": points, "stars": stars_of(points), "lines": lines}


static func stars_of(points: int) -> int:
	for entry: Array in [[90, 5], [75, 4], [60, 3], [40, 2]]:
		if points >= int(entry[0]):
			return int(entry[1])
	return 1


## Células dentro de casa, somando os andares.
static func indoor_cells(rooms: RoomMap) -> int:
	var total: int = 0
	for room: RoomMap.Room in rooms.rooms:
		total += room.cells.size()
	return total


static func _line(label: String, points: float, maximum: float, hint: String) -> Dictionary:
	return {"label": label, "points": points, "max": maximum, "hint": hint}


## Que necessidades da vida a casa atende (objetos quebrados não contam).
static func _life(world: WorldSim, people: int) -> Dictionary:
	var result: Dictionary = {}
	var beds: int = 0
	var tables: Array[Vector2i] = []
	var seats: Array[Vector2i] = []
	for state: ObjectState in world.lot.objects.values():
		if world.village.is_broken(state.uid):
			continue
		var def: ObjectDef = world.library.objects[state.def_id]
		if "bed" in def.tags:
			beds += def.slots.size()
		if "seat" in def.tags:
			seats.append(state.cell)
		if "surface" in def.tags and def.category == "dining":
			tables.append(state.cell)
		for id: String in def.interactions:
			match id:
				"int.toilet.use":
					result["toilet"] = true
				"int.shower.take", "int.bathtub.bathe":
					result["shower"] = true
				"int.stove.cook":
					result["stove"] = true
				"int.fridge.snack":
					result["fridge"] = true
				"int.sink.wash":
					result["sink"] = true
			var use: InteractionDef = world.library.interactions[id]
			if float(use.advertisements.get("need.fun", 0.0)) >= 20.0:
				result["fun"] = true
	result["beds"] = beds >= people
	result["table"] = tables.any(func(t: Vector2i) -> bool:
			return seats.any(func(s: Vector2i) -> bool: return Vector2(t - s).length() <= 2.0))
	return result


static func _theme(world: WorldSim, data: Dictionary, rule: Dictionary) -> bool:
	var lot: LotState = world.lot
	var rooms: RoomMap = world.rooms()
	match str(rule.get("type", "")):
		"max_area":
			var area: int = indoor_cells(rooms)
			return area > 0 and area <= int(rule["cells"])
		"multi_use_room":
			return rooms.rooms.any(func(room: RoomMap.Room) -> bool: return _uses(world, room) >= 2)
		"leftover":
			var budget: float = float((data.get("start", {}) as Dictionary).get("funds", 0))
			return not rooms.rooms.is_empty() and world.funds >= budget * float(rule["fraction"])
		"garden":
			var plants: int = 0
			for state: ObjectState in lot.objects.values():
				if "int.garden" in world.library.objects[state.def_id].interactions and not rooms.is_indoor(state.cell):
					plants += 1
			return plants >= int(rule["count"])
		"no_rubble":
			return not lot.objects.values().any(func(s: ObjectState) -> bool:
					return "rubble" in world.library.objects[s.def_id].tags)
		"no_worn":
			if lot.floors.values().any(func(id: String) -> bool: return id == "floor.worn"):
				return false
			return not lot.walls.values().any(func(faces: Dictionary) -> bool:
					return "paint.stained" in faces.values())
		"all_fixed":
			return not lot.objects.keys().any(func(uid: int) -> bool: return world.village.is_broken(uid))
	return false


## Quantos usos diferentes o cômodo tem (dormir, cozinhar, comer, lazer).
static func _uses(world: WorldSim, room: RoomMap.Room) -> int:
	var uses: Dictionary = {}
	var cells: Dictionary = {}
	for cell: Vector2i in room.cells:
		cells[cell] = true
	for state: ObjectState in world.lot.objects.values():
		if not cells.has(state.cell):
			continue
		var def: ObjectDef = world.library.objects[state.def_id]
		if "bed" in def.tags:
			uses["sleep"] = true
		if "int.stove.cook" in def.interactions:
			uses["cook"] = true
		if "surface" in def.tags and def.category == "dining":
			uses["eat"] = true
		if "int.tv.watch" in def.interactions or "int.easel.paint" in def.interactions \
				or "int.computer.play" in def.interactions or "int.radio.dance" in def.interactions \
				or "int.bookshelf.read" in def.interactions:
			uses["fun"] = true
	return uses.size()
