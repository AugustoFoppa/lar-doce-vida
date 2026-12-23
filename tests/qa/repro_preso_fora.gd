extends SceneTree
## BUG-004: família fora de casa fica presa depois de um dia de trabalho.
##   godot --headless --path . -s res://tests/qa/repro_preso_fora.gd


func _init() -> void:
	var library := ContentLibrary.new()
	library.load_all()
	var sim := WorldSim.new(library)
	var draft := FamilyDraft.new(library, 3)
	draft.set_age(0, "adult")
	sim.new_world(3, "lot.jasmine", draft.spec)
	var who: ResidentState = sim.household_members()[0]
	sim.work.hire(who, str(library.careers.keys()[0]))
	print("viagem: '", sim.town.travel([who.uid], "lot.park"), "' (vazio = ok), minuto ", sim.minute)
	for i: int in 2 * 1440:
		sim.tick(sim.minute + 1)
		if sim.minute % 360 == 0:
			print("dia %d %02d h: lote %s, off_lot '%s'" % [sim.day(), (sim.minute % 1440) / 60, sim.town.active_id, who.off_lot])
	print("voltar para casa: '", sim.town.go_home(), "'")
	print("disponíveis para viajar: ", sim.town.travelers_available().size(), "; em casa? ", sim.town.at_home())
	quit(0)
