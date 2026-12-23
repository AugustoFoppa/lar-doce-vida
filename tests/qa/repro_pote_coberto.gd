extends SceneTree
## BUG-009: móvel posto em cima do pote de ração; o bicho passa fome.
## Com --sem-sobrepor os itens ficam em células livres (controle).
##   godot --headless --path . -s res://tests/qa/repro_pote_coberto.gd -- --seed=44 --house=lot.sunflower


func _init() -> void:
	var seed_value: int = 44
	var house: String = "lot.sunflower"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = arg.substr(7).to_int()
		elif arg.begins_with("--house="):
			house = arg.substr(8)
	var overlap: bool = not "--sem-sobrepor" in OS.get_cmdline_user_args()
	var library := ContentLibrary.new()
	library.load_all()
	var draft := FamilyDraft.new(library, seed_value)
	draft.add_pet("dog")
	draft.add_pet("cat")
	var sim := WorldSim.new(library)
	sim.new_world(seed_value, house, draft.spec)
	sim.funds += 2000
	# Itens de animal, cada um no primeiro lugar livre alcançável desde a entrada.
	for id: String in ["obj.pet.bowl", "obj.pet.bed", "obj.pet.litter", "obj.pet.ball", "obj.pet.scratcher"]:
		var placed: bool = false
		for y: int in range(3, sim.lot.grid.size.y - 2):
			for x: int in range(3, sim.lot.grid.size.x - 2):
				if not placed and sim.editor.check_place(id, Vector2i(x, y), 0).is_empty() \
						and not sim.path_grid.find_path(sim.visitors.entry(), Vector2i(x, y)).is_empty() \
						and (overlap or not sim.lot.objects.values().any(func(o: ObjectState) -> bool: return o.cell == Vector2i(x, y))):
					placed = sim.editor.buy(id, Vector2i(x, y), 0).is_empty()
					print(id, " em ", Vector2i(x, y))
	var stuck: Dictionary = {}
	for i: int in 10 * 1440:
		sim.tick(sim.minute + 1)
		for pet: PetState in sim.pets.pets.values():
			var cell: Vector2i = WorldSim.cell_of(pet.position)
			var cut_off: bool = sim.path_grid.find_path(cell, sim.visitors.entry()).is_empty() and cell != sim.visitors.entry()
			stuck[pet.uid] = int(stuck.get(pet.uid, 0)) + 1 if cut_off else 0
			if stuck[pet.uid] == 720:
				var occupant: int = sim.lot.grid.occupant(cell)
				var what: String = sim.lot.objects[occupant].def_id if sim.lot.objects.has(occupant) else "nada"
				print("%s preso há 12 h desde o dia %d na célula %s (em cima de: %s; andável: %s) fome %.0f" % [pet.name, sim.day(),
						cell, what, sim.path_grid.is_walkable(cell), pet.needs["hunger"]])
	for pet: PetState in sim.pets.pets.values():
		print("fim: %s célula %s, fome %.0f" % [pet.name, WorldSim.cell_of(pet.position), pet.needs["hunger"]])
	quit(0)
