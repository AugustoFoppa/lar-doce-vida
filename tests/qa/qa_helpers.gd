class_name QaHelpers
extends RefCounted
## Invariantes usadas pelos testes de aceite do QA.


## "" se o segmento de caminhada não atravessa parede nem móvel; senão descreve.
static func bad_segment(sim: WorldSim, a: Vector2, b: Vector2) -> String:
	var steps: int = maxi(ceili(a.distance_to(b) / 0.05), 1)
	var previous: Vector2i = WorldSim.cell_of(a)
	for i: int in range(1, steps + 1):
		var cell: Vector2i = WorldSim.cell_of(a.lerp(b, float(i) / steps))
		if cell == previous:
			continue
		if sim.lot.grid.occupant(cell) != 0:
			return "atravessa móvel em %s (%s -> %s)" % [cell, a, b]
		var delta: Vector2i = cell - previous
		if absi(delta.x) + absi(delta.y) == 1 and sim.path_grid.is_blocked(previous, cell):
			return "atravessa parede %s|%s (%s -> %s)" % [previous, cell, a, b]
		previous = cell
	return ""


## "" se o estado do mundo respeita os limites; senão descreve a primeira quebra.
static func broken_invariant(sim: WorldSim) -> String:
	var taken: Dictionary[String, int] = {}
	for who: ResidentState in sim.residents.values():
		for id: String in who.needs:
			if who.needs[id] < 0.0 or who.needs[id] > 100.0:
				return "%s %s = %f" % [who.name, id, who.needs[id]]
		for i: int in who.trail.size() - 1:
			var problem: String = bad_segment(sim, who.trail[i], who.trail[i + 1])
			if not problem.is_empty():
				return "%s %s" % [who.name, problem]
		for i: int in who.queue.size():
			var action: SimAction = who.queue[i]
			var def: InteractionDef = sim.library.interactions[action.interaction_id]
			if action.phase == SimAction.Phase.PERFORMING and action.elapsed > def.max_minutes:
				return "%s passou do máximo (%d > %d)" % [def.id, action.elapsed, def.max_minutes]
			if i > 0 and action.phase != SimAction.Phase.QUEUED:
				return "ação fora da vez em andamento: %s" % def.id
		var current: SimAction = who.current()
		if current != null and current.slot_uid != 0:
			var key: String = "%d:%s" % [current.slot_uid, current.slot_name]
			if taken.has(key):
				return "dois moradores no mesmo lugar: " + key
			taken[key] = who.uid
	return ""


static func family(sim: WorldSim, extra: int) -> void:
	for i: int in extra:
		sim.add_resident("Morador %d" % i, Vector2i(9 + i % 3, 6 + i % 2))


static func snapshot(sim: WorldSim) -> String:
	return JSON.stringify(sim.to_dict(), "", true, true)


## Passa o mundo pelo JSON (como o save) e devolve um mundo novo carregado.
static func round_trip(sim: WorldSim) -> WorldSim:
	var copy := WorldSim.new(sim.library)
	copy.new_world(1)
	var data: Dictionary = JSON.parse_string(JSON.stringify(sim.to_dict(), "\t", false, true))
	var errors: Array[String] = copy.load_dict(data)
	assert(errors.is_empty(), "; ".join(errors))
	return copy
