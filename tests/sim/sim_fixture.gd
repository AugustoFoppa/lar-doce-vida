class_name SimFixture
extends RefCounted
## Mundo isolado para testes (não usa os autoloads).


static func library() -> ContentLibrary:
	var content := ContentLibrary.new()
	content.load_all()
	return content


static func world(seed_value: int = 1, content: ContentLibrary = null) -> WorldSim:
	var sim := WorldSim.new(content if content != null else library())
	sim.new_world(seed_value)
	return sim


static func resident(sim: WorldSim) -> ResidentState:
	return sim.residents.values()[0]


static func object_uid(sim: WorldSim, def_id: String) -> int:
	return sim.lot.find_object(def_id).uid


static func run(sim: WorldSim, minutes: int) -> void:
	for i: int in minutes:
		sim.tick(sim.minute + 1)


## Solta os sinais do mundo. Um lambda que usa o próprio `sim` cria um ciclo de
## referências que o Godot acusa como vazamento no fim da suíte.
static func disconnect_all(sim: WorldSim) -> void:
	for info: Dictionary in sim.get_signal_list():
		for link: Dictionary in sim.get_signal_connection_list(str(info["name"])):
			(link["signal"] as Signal).disconnect(link["callable"] as Callable)


## Avança até a fila esvaziar; devolve os minutos gastos (ou `limit`).
static func run_until_idle(sim: WorldSim, who: ResidentState, limit: int = 1000) -> int:
	for i: int in limit:
		if who.queue.is_empty():
			return i
		sim.tick(sim.minute + 1)
	return limit
