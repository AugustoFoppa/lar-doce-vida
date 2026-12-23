class_name Occasion
extends RefCounted
## Que roupa o morador deve estar usando agora (sem nós). A visão só reflete.
##
## A ação em curso manda (campo "outfit" da interação: dormir, nadar, malhar);
## depois a saída para o trabalho ou a escola, a festa e, por fim, o dia a dia.


static func current(sim: WorldSim, who: ResidentState) -> String:
	var action: SimAction = who.current()
	if action != null and action.phase == SimAction.Phase.PERFORMING:
		var def: InteractionDef = sim.library.interactions.get(action.interaction_id)
		if def != null and not def.outfit.is_empty():
			return def.outfit
	if not who.leaving.is_empty():
		return "work"
	if sim.parties.running() and sim.parties.is_participant(who):
		return "party"
	return "daily"


## A roupa padrão da ocasião: o uniforme da carreira no trabalho, senão a dos dados.
static func default_outfit(library: ContentLibrary, who: ResidentState, occasion: String) -> Dictionary:
	if occasion == "work" and library.careers.has(who.career):
		var uniform: Dictionary = library.careers[who.career].uniform
		if not uniform.is_empty():
			return uniform
	var creator: Dictionary = library.configs.get("config.creator", {})
	return (creator.get("occasion_outfits", {}) as Dictionary).get(occasion, {})


## A aparência com a roupa do momento.
static func look(library: ContentLibrary, who: ResidentState, occasion: String) -> CharacterAppearance:
	if occasion == "daily":
		return who.appearance
	return who.appearance.dressed(occasion, default_outfit(library, who, occasion))
