class_name TraitRules
extends RefCounted
## O efeito somado dos traços (e da aspiração) de um morador. Sem nós.


static func of(library: ContentLibrary, who: ResidentState) -> Array[TraitDef]:
	var result: Array[TraitDef] = []
	for id: String in who.traits:
		if library.traits.has(id):
			result.append(library.traits[id])
	if library.aspirations.has(who.aspiration):
		result.append(library.aspirations[who.aspiration])
	return result


static func decay_factor(library: ContentLibrary, who: ResidentState, need_id: String) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, who):
		value *= float(def.decay.get(need_id, 1.0))
	return value


## Multiplicador de decaimento que só vale em parte do dia (coruja, madrugador).
static func hour_decay_factor(library: ContentLibrary, who: ResidentState, need_id: String, hour: int) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, who):
		var when: Dictionary = def.decay_when
		if not when.is_empty() and InteractionDef.in_hours(hour, int(when["from"]), int(when["to"])):
			value *= float((when["factors"] as Dictionary).get(need_id, 1.0))
	return value


## Multiplicador dos ganhos conforme o lugar (caseiro, aventureiro).
static func gain_factor(library: ContentLibrary, who: ResidentState, need_id: String, outdoor: bool, home: bool) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, who):
		var there: bool = (def.gain_where == "outdoor" and outdoor) or (def.gain_where == "home" and home and not outdoor)
		if there:
			value *= float(def.gain.get(need_id, 1.0))
	return value


static func chore_factor(library: ContentLibrary, who: ResidentState) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, who):
		value *= def.chore
	return value


static func extra_wants(library: ContentLibrary, who: ResidentState) -> int:
	var value: int = 0
	for def: TraitDef in of(library, who):
		value += def.extra_wants
	return value


static func ad_factor(library: ContentLibrary, who: ResidentState, interaction_id: String) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, who):
		value *= float(def.ads.get(interaction_id, 1.0))
	return value


static func acceptance_bonus(library: ContentLibrary, a: ResidentState, b: ResidentState, social: SocialDef,
		known: bool) -> float:
	var value: float = 0.0
	for def: TraitDef in of(library, a):
		value += def.acceptance + float(def.chance.get(social.id, 0.0))
	if not known:
		for def: TraitDef in of(library, b):
			value += def.stranger_acceptance
	return value


static func friendship_factor(library: ContentLibrary, a: ResidentState, social: SocialDef) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, a):
		value *= float(def.friendship.get(social.id, 1.0))
	return value


static func romance_factor(library: ContentLibrary, a: ResidentState) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, a):
		value *= def.romance
	return value


static func social_weight(library: ContentLibrary, a: ResidentState, social: SocialDef) -> float:
	var value: float = 1.0
	for def: TraitDef in of(library, a):
		value *= float(def.social_weight.get(social.id, 1.0))
	return value


static func suppresses(library: ContentLibrary, who: ResidentState, buff_id: String) -> bool:
	return of(library, who).any(func(def: TraitDef) -> bool: return buff_id in def.no_buffs)


static func flirts(library: ContentLibrary, who: ResidentState) -> bool:
	return of(library, who).any(func(def: TraitDef) -> bool: return def.flirts)


static func quarrels(library: ContentLibrary, who: ResidentState) -> bool:
	return of(library, who).any(func(def: TraitDef) -> bool: return def.quarrels)
