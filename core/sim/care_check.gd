class_name CareCheck
extends RefCounted
## Rede de segurança: tira de células sem saída quem ficou preso e avisa quando
## falta (ou não dá para alcançar) o que alguém precisa. Sem nós.

const EVERY := 5  ## minutos de jogo entre uma checagem e outra
const LOW := 25.0  ## necessidade abaixo disto merece aviso

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()

## assunto -> dia do último aviso (cada um sai no máximo uma vez por dia).
var _warned: Dictionary[String, int] = {}


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func reset() -> void:
	_warned.clear()


func tick() -> void:
	if _world.minute % EVERY != 0:
		return
	_rescue()
	if _world.town.at_home():
		_check_residents()
		_check_pets()


# --- Presos ----------------------------------------------------------------------

func _rescue() -> void:
	var grid: PathGrid = _world.path_grid
	var entry: Vector2i = _world.visitors.entry()
	var outside: Dictionary[Vector2i, bool] = grid.reachable([entry])
	for who: ResidentState in _world.residents.values():
		if who.age == "baby" or not who.off_lot.is_empty() or not _trapped(WorldSim.cell_of(who.position), outside):
			continue
		for action: SimAction in who.queue.duplicate():
			_world.runner.drop(who, action)
		who.position = WorldSim.cell_center(entry)
		who.trail = PackedVector2Array([who.position])
		who.idle_minutes = 0
		_world.notify("%s ficou sem saída e foi para a entrada. Falta uma porta?" % who.name)
	if not _world.town.at_home():
		return
	for pet: PetState in _world.pets.pets.values():
		if pet.away or pet.busy_with != 0 or not _trapped(WorldSim.cell_of(pet.position), outside):
			continue
		_world.pets.send_to(pet, entry)
		_world.notify("%s ficou sem saída e foi para a entrada. Falta uma porta?" % pet.name)


## Preso: não chega à entrada, e do lado de lá há mais espaço que aqui (se é a
## entrada que foi cercada, ninguém é levado para dentro do cercado).
func _trapped(cell: Vector2i, outside: Dictionary[Vector2i, bool]) -> bool:
	var grid: PathGrid = _world.path_grid
	var at: Vector2i = cell if grid.is_walkable(cell) else grid.nearest_walkable(cell)
	return not outside.has(at) and outside.size() > grid.reachable([at]).size()


# --- Avisos ----------------------------------------------------------------------

func _check_residents() -> void:
	for who: ResidentState in _world.household_members():
		if who.age == "baby" or not who.off_lot.is_empty():
			continue
		for need_id: String in _world.library.needs:
			if who.needs[need_id] >= LOW or _world.has_free_source(who, need_id):
				continue
			var target: String = _unreachable_name(who, need_id)
			if not target.is_empty():
				_warn("%d:%s" % [who.uid, need_id], "%s não consegue chegar a: %s. Falta uma porta?" % [who.name, target])
			elif not _world.library.needs[need_id].restrict_tags_at_zero.is_empty():
				_warn("food", _no_food_text())


## Nome de um móvel gratuito que resolveria a necessidade (mas está fora de alcance).
func _unreachable_name(who: ResidentState, need_id: String) -> String:
	for state: ObjectState in _world.lot.objects.values():
		var object_def: ObjectDef = _world.library.objects[state.def_id]
		for id: String in object_def.interactions:
			var def: InteractionDef = _world.library.interactions[id]
			if def.price == 0 and def.per_minute.get(need_id, 0.0) > 0.0 and (def.ages.is_empty() or who.age in def.ages):
				return object_def.display_name
	return ""


func _no_food_text() -> String:
	var phone: bool = _world.pets.has_item("phone")
	return "Não há comida em casa: compre uma geladeira (F2, aba Cozinha)%s." \
			% (" ou peça comida pelo telefone" if phone else "")


func _check_pets() -> void:
	for pet: PetState in _world.pets.pets.values():
		if pet.away or pet.needs["hunger"] >= LOW or _world.pets.can_reach(pet, "pet_bowl"):
			continue
		if _world.pets.has_item("pet_bowl"):
			_warn("pet:%d" % pet.uid, "%s não consegue chegar ao pote de ração." % pet.name)
		else:
			_warn("pet:%d" % pet.uid, "%s está com fome e não há pote de ração: compre um (F2, aba Animais)." % pet.name)


func _warn(key: String, text: String) -> void:
	if _warned.get(key, -1) == _world.day():
		return
	_warned[key] = _world.day()
	_world.notify(text)
