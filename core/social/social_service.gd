class_name SocialService
extends RefCounted
## Regras das conversas: quem pode, chance de aceitar, o que muda. Sem nós.

var _world_ref: WeakRef
var _world: WorldSim:
	get:
		return _world_ref.get_ref()


func _init(world: WorldSim) -> void:
	_world_ref = weakref(world)


func config() -> Dictionary:
	return _world.config("config.social")


func is_adult(who: ResidentState) -> bool:
	return who.age in (config().get("adult_ages", []) as Array)


## Romance só entre adultos e nunca entre parentes.
func romance_allowed(a: ResidentState, b: ResidentState) -> bool:
	return a.uid != b.uid and is_adult(a) and is_adult(b) and not _world.relations.are_relatives(a.uid, b.uid)


## "" se `a` pode tentar isso com `b`, senão o motivo.
func refusal(a: ResidentState, b: ResidentState, def: SocialDef) -> String:
	var relations: Relationships = _world.relations
	if a == null or b == null or a.uid == b.uid or a.age == "baby" or b.age == "baby":
		return "Não dá"
	if def.romantic:
		if not romance_allowed(a, b):
			return "Romance não é possível"
		var taken: bool = [a, b].any(func(who: ResidentState) -> bool:
				var partner: int = relations.partner_of(who.uid)
				return partner != 0 and partner != a.uid and partner != b.uid)
		if taken and not def.bond_result.is_empty():
			return "Já tem alguém"
	var requires: Dictionary = def.requires
	if requires.has("friendship_at_least") and relations.friendship(a.uid, b.uid) < float(requires["friendship_at_least"]):
		return "Precisam de mais amizade"
	if requires.has("friendship_below") and relations.friendship(a.uid, b.uid) >= float(requires["friendship_below"]):
		return "Não há o que desculpar"
	if requires.has("romance_at_least") and relations.romance(a.uid, b.uid) < float(requires["romance_at_least"]):
		return "Precisam de mais romance"
	if requires.has("bond") and relations.bond(a.uid, b.uid) != str(requires["bond"]):
		return "Precisam namorar antes" if str(requires["bond"]) == "dating" else "Já são um casal"
	if requires.has("bonds") and not relations.bond(a.uid, b.uid) in (requires["bonds"] as Array):
		return "Só para casais"
	for skill: String in requires.get("skill", {}) as Dictionary:
		var level: int = int((requires["skill"] as Dictionary)[skill])
		if _world.skills.level_of(a, skill) < level:
			return "%s nível %d" % [_world.library.skills[skill].display_name, level]
	if requires.has("target_emotion") and b.emotion != str(requires["target_emotion"]):
		return "Não precisa de consolo agora"
	if requires.has("radio") and not _radio_near(a):
		return "Precisa de um rádio por perto"
	if def.price > 0 and a.visit == "" and _world.funds < def.price:
		return "Dinheiro insuficiente"
	return ""


## Há um rádio no mesmo cômodo (ou, lá fora, no quintal)?
func _radio_near(who: ResidentState) -> bool:
	var radios: Array = _world.config("config.village").get("radios", [])
	var room: RoomMap.Room = _world.rooms().room_at(WorldSim.cell_of(who.position))
	return _world.lot.objects.values().any(func(state: ObjectState) -> bool:
			return state.def_id in radios and _world.rooms().room_at(state.cell) == room)


## `who` pode entrar numa conversa agora? Dormindo, no banheiro, conversando
## com outra pessoa ou cumprindo ordem do jogador, não.
func available(who: ResidentState) -> bool:
	if who == null or who.age == "baby" or (who.visit != "" and who.visit != ResidentState.VISIT_INSIDE) or _world.is_out(who):
		return false
	var action: SimAction = who.current()
	if action == null:
		return true
	var def: InteractionDef = _world.library.interactions[action.interaction_id]
	if def.asleep or def.target == "resident" or action.source != SimAction.Source.AUTO:
		return false
	return not (config().get("private_tags", []) as Array).any(func(tag: Variant) -> bool: return str(tag) in def.tags)


## Chance de `b` aceitar: base + amizade/400 + traços.
func chance(a: ResidentState, b: ResidentState, def: SocialDef) -> float:
	var settings: Dictionary = config()
	var friendship: float = _world.relations.friendship(a.uid, b.uid)
	var value: float = def.chance + friendship / float(settings.get("friendship_chance_divisor", 400.0))
	value += TraitRules.acceptance_bonus(_world.library, a, b, def, _world.relations.met(a.uid, b.uid))
	value += _world.skills.acceptance(a)
	if def.chance >= 1.0:
		return 1.0
	return clampf(value, float(settings.get("min_chance", 0.05)), float(settings.get("max_chance", 1.0)))


## Aplica o resultado nas relações (os ganhos de necessidade são por minuto).
func apply(a: ResidentState, b: ResidentState, def: SocialDef, accepted: bool) -> void:
	var friendship: float = def.friendship
	var romance: float = def.romance if romance_allowed(a, b) else 0.0
	friendship *= TraitRules.friendship_factor(_world.library, a, def) if friendship > 0.0 else 1.0
	romance *= TraitRules.romance_factor(_world.library, a) if romance > 0.0 else 1.0
	if not accepted:
		var penalty: float = float(config().get("refusal_penalty", 0.5))
		friendship = -absf(friendship) * penalty
		romance = -absf(romance) * penalty
	_world.relations.change(a.uid, b.uid, friendship, romance, _world.minute)
	if def.price > 0 and a.visit == "" and a.neighbor_id.is_empty():
		_world.funds = maxi(_world.funds - def.price, 0)
	if accepted and def.romantic:
		for who: ResidentState in [a, b]:
			_world.apply_effects(who, [{"type": "add_buff", "buff": "buff.in_love"}])
	if accepted and not def.bond_result.is_empty():
		_world.relations.set_bond(a.uid, b.uid, def.bond_result)
		if def.bond_result == "married":
			_world.legacy.score("marriage")
			_world.diary.add("marriage", "%s e %s se casaram!" % [a.name, b.name], [a, b])
		var what: String = "começaram a namorar!" if def.bond_result == "dating" else "vão se casar!"
		_world.notify("%s e %s %s" % [a.name, b.name, what])
	elif not accepted and (a.visit == "" or b.visit == ""):
		_world.notify("%s não gostou quando %s tentou \"%s\"." % [b.name, a.name, def.display_name])


## Opções do menu social: as possíveis primeiro. Romance impossível nem aparece.
func options(a: ResidentState, b: ResidentState) -> Array[Dictionary]:
	var enabled: Array[Dictionary] = []
	var disabled: Array[Dictionary] = []
	for def: SocialDef in _world.library.socials.values():
		if def.romantic and not romance_allowed(a, b):
			continue
		if def.requires.has("friendship_below") and _world.relations.friendship(a.uid, b.uid) >= 0.0:
			continue
		var reason: String = refusal(a, b, def)
		if reason.is_empty() and a.queue.size() >= int(_world.config("config.sim").get("queue_limit", 8)):
			reason = "Fila cheia"
		var item: Dictionary = {"id": def.id, "label": def.display_name, "enabled": reason.is_empty(), "reason": reason}
		(enabled if reason.is_empty() else disabled).append(item)
	enabled.append_array(disabled)
	return enabled


## O que `a` faria sozinho com `b`: sorteio entre as conversas cabíveis.
func pick(a: ResidentState, b: ResidentState) -> String:
	var relations: Relationships = _world.relations
	var ids: Array[String] = []
	var weights := PackedFloat32Array()
	var couple: bool = not relations.bond(a.uid, b.uid).is_empty()
	for def: SocialDef in _world.library.socials.values():
		var weight: float = def.weight * TraitRules.social_weight(_world.library, a, def)
		if not def.friendly:
			# Discussão só entre quem se estranha (ou de gênio difícil).
			if def.friendship >= 0.0 or (relations.friendship(a.uid, b.uid) > float(config().get("autonomy_argue_below", -10.0))
					and not TraitRules.quarrels(_world.library, a)):
				continue
		if def.romantic and not couple and not TraitRules.flirts(_world.library, a):
			continue
		if weight > 0.0 and refusal(a, b, def).is_empty():
			ids.append(def.id)
			weights.append(weight)
	if ids.is_empty():
		return ""
	return ids[_world.rng.rand_weighted(weights)]


## Nome do nível da relação.
func badge(a: int, b: int) -> String:
	var relations: Relationships = _world.relations
	var levels: Dictionary = config().get("badges", {})
	var bond: String = relations.bond(a, b)
	if bond == "married":
		return "Casados"
	if bond == "dating":
		return "Namorados"
	if not relations.met(a, b):
		return "Desconhecidos"
	var friendship: float = relations.friendship(a, b)
	if friendship <= float(levels.get("enemy", -30.0)):
		return "Desafetos"
	if relations.romance(a, b) >= float(levels.get("crush", 20.0)):
		return "Paquera"
	if friendship >= float(levels.get("best_friend", 70.0)):
		return "Melhores amigos"
	if friendship >= float(levels.get("friend", 30.0)):
		return "Amigos"
	return "Conhecidos"
