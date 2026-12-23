class_name ContentLibrary
extends RefCounted
## Carrega e valida o conteúdo JSON de uma pasta raiz (normalmente res://data).
##
## Cada subpasta é um tipo. Um arquivo pode conter um objeto ou uma lista deles,
## e todo item tem um "id" único com o prefixo do tipo. Um tipo novo (traços,
## interações, carreiras...) é uma linha em KINDS e um método em _build().

## subpasta -> prefixo obrigatório do id
const KINDS: Dictionary[String, String] = {
	"config": "config.",
	"needs": "need.",
	"objects": "obj.",
	"lots": "lot.",
	"interactions": "int.",
	"buffs": "buff.",
	"floors": "floor.",
	"paints": "paint.",
	"openings": "opening.",
	"social": "int.social.",
	"traits": "trait.",
	"aspirations": "asp.",
	"skills": "skill.",
	"careers": "career.",
	"wants": "want.",
	"recipes": "recipe.",
	"rooms": "room.",
	"collections": "col.",
	"challenges": "ch.", "events": "ev.",
}

var errors: Array[String] = []
var configs: Dictionary[String, Dictionary] = {}
var needs: Dictionary[String, NeedDef] = {}
var objects: Dictionary[String, ObjectDef] = {}
var lots: Dictionary[String, Dictionary] = {}
var interactions: Dictionary[String, InteractionDef] = {}
var buffs: Dictionary[String, BuffDef] = {}
var floors: Dictionary[String, BuildDef] = {}
var paints: Dictionary[String, BuildDef] = {}
var openings: Dictionary[String, BuildDef] = {}
var socials: Dictionary[String, SocialDef] = {}
var traits: Dictionary[String, TraitDef] = {}
var aspirations: Dictionary[String, TraitDef] = {}
var skills: Dictionary[String, SkillDef] = {}
var careers: Dictionary[String, CareerDef] = {}
var wants: Dictionary[String, Dictionary] = {}
var recipes: Dictionary[String, RecipeDef] = {}
## Cômodos prontos (ver LotEditor.place_room).
var rooms: Dictionary[String, Dictionary] = {}
## Coleções do álbum (ver VillageService).
var collections: Dictionary[String, Dictionary] = {}

## Desafios (ver ChallengeService).
var events: Dictionary[String, Dictionary]
var challenges: Dictionary[String, Dictionary] = {}

var _seen_ids: Dictionary[String, String] = {}


## Devolve true se tudo carregou sem erros. Os erros ficam em `errors`.
func load_all(root: String = "res://data") -> bool:
	errors.clear()
	configs.clear()
	needs.clear()
	objects.clear()
	lots.clear()
	interactions.clear()
	buffs.clear()
	floors.clear()
	paints.clear()
	openings.clear()
	socials.clear()
	traits.clear()
	aspirations.clear()
	skills.clear()
	careers.clear()
	wants.clear()
	recipes.clear()
	rooms.clear()
	collections.clear()
	challenges.clear()
	events.clear()
	_seen_ids.clear()
	if not DirAccess.dir_exists_absolute(root):
		errors.append("%s: pasta de conteúdo não encontrada" % root)
		return false
	for kind: String in KINDS:
		_load_folder(root.path_join(kind), kind)
	_add_social_interactions()
	_validate_references()
	return errors.is_empty()


## Necessidades na ordem de exibição.
func sorted_needs() -> Array[NeedDef]:
	var list: Array[NeedDef] = []
	list.assign(needs.values())
	list.sort_custom(func(a: NeedDef, b: NeedDef) -> bool: return a.order < b.order)
	return list


func _load_folder(path: String, kind: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var files: PackedStringArray = DirAccess.get_files_at(path)
	files.sort()
	for file_name: String in files:
		if file_name.ends_with(".json"):
			_load_file(path.path_join(file_name), kind)


func _load_file(path: String, kind: String) -> void:
	var result: Dictionary = JsonLoader.read(path)
	var error: String = result["error"]
	if not error.is_empty():
		errors.append(error)
		return
	var data: Variant = result["data"]
	var items: Array = []
	if data is Array:
		items = data
	else:
		items = [data]
	for index: int in items.size():
		var item: Variant = items[index]
		if item is Dictionary:
			_add_item(item, "%s [item %d]" % [path, index], kind)
		else:
			errors.append("%s [item %d]: esperado um objeto JSON" % [path, index])


func _add_item(item: Dictionary, context: String, kind: String) -> void:
	var reader := DictReader.new(item, context, errors)
	var id: String = reader.text("id", "", true)
	if id.is_empty():
		return
	reader.context = "%s (%s)" % [context, id]
	if not id.begins_with(KINDS[kind]):
		reader.fail("id deve começar com '%s'" % KINDS[kind])
		return
	if _seen_ids.has(id):
		reader.fail("id repetido; já definido em %s" % _seen_ids[id])
		return
	_seen_ids[id] = context
	_build(reader, id, kind)


func _build(reader: DictReader, id: String, kind: String) -> void:
	var error_count: int = errors.size()
	match kind:
		"config":
			configs[id] = reader.source
		"needs":
			var need := NeedDef.from_dict(reader)
			if errors.size() == error_count:
				needs[id] = need
		"objects":
			var object := ObjectDef.from_dict(reader)
			if errors.size() == error_count:
				objects[id] = object
		"lots":
			lots[id] = reader.source
		"interactions":
			var interaction := InteractionDef.from_dict(reader)
			if errors.size() == error_count:
				interactions[id] = interaction
		"buffs":
			var buff := BuffDef.from_dict(reader)
			if errors.size() == error_count:
				buffs[id] = buff
		"social":
			var social := SocialDef.from_dict(reader)
			if errors.size() == error_count:
				socials[id] = social
		"traits", "aspirations":
			var personality := TraitDef.from_dict(reader)
			if errors.size() == error_count:
				(traits if kind == "traits" else aspirations)[id] = personality
		"skills":
			var skill := SkillDef.from_dict(reader)
			if errors.size() == error_count:
				skills[id] = skill
		"careers":
			var career := CareerDef.from_dict(reader)
			if errors.size() == error_count:
				careers[id] = career
		"wants":
			wants[id] = reader.source
		"rooms":
			rooms[id] = reader.source
		"collections":
			collections[id] = reader.source
		"challenges":
			challenges[id] = reader.source
		"events":
			events[id] = reader.source
		"recipes":
			var recipe := RecipeDef.from_dict(reader)
			if errors.size() == error_count:
				recipes[id] = recipe
		"floors", "paints", "openings":
			var item := BuildDef.from_dict(reader)
			if errors.size() == error_count:
				var table: Dictionary[String, BuildDef] = floors if kind == "floors" \
						else (paints if kind == "paints" else openings)
				table[id] = item


## Cada conversa também é uma interação (alvo: morador), com os ganhos por minuto.
func _add_social_interactions() -> void:
	var settings: Dictionary = configs.get("config.social", {})
	var minutes: int = int(settings.get("duration_minutes", 8))
	for id: String in socials:
		var social: SocialDef = socials[id]
		var gains: Dictionary = {}
		if social.social != 0.0:
			gains["need.social"] = social.social / minutes
		if social.fun != 0.0:
			gains["need.fun"] = social.fun / minutes
		var reader := DictReader.new({"id": id, "display_name": social.display_name, "target": "resident",
				"anim": "talk", "autonomous": false, "price": social.price, "per_minute": gains, "max_minutes": minutes}, id, errors)
		interactions[id] = InteractionDef.from_dict(reader)


## "F6" = a original mais 5 cores do conjunto F de config.palettes.
func _resolve_variants() -> void:
	var sets: Dictionary = (configs.get("config.palettes", {}) as Dictionary).get("sets", {})
	for id: String in objects:
		var def: ObjectDef = objects[id]
		if def.variants in ["", "1"]:
			continue
		var letter: String = def.variants.left(1)
		var count: int = def.variants.substr(1).to_int()
		var colors: Array = sets.get(letter, [])
		if count < 2 or colors.size() < count - 1:
			errors.append("%s: 'variants' inválido '%s'" % [id, def.variants])
			continue
		def.colors = colors.slice(0, count - 1)


func _validate_references() -> void:
	_resolve_variants()
	_validate_interactions()
	for career_id: String in careers:
		if not skills.has(careers[career_id].skill):
			errors.append("%s: habilidade desconhecida '%s'" % [career_id, careers[career_id].skill])
	for want_id: String in wants:
		for interaction_id: Variant in wants[want_id].get("interactions", []) as Array:
			if not interactions.has(str(interaction_id)):
				errors.append("%s: interação desconhecida '%s'" % [want_id, interaction_id])
	_validate_challenges()
	for lot_id: String in lots:
		var placements: Variant = lots[lot_id].get("objects", [])
		if not placements is Array:
			errors.append("%s: 'objects' deve ser uma lista" % lot_id)
			continue
		for placement: Variant in placements as Array:
			if not placement is Dictionary:
				errors.append("%s: cada objeto do lote deve ser um objeto JSON" % lot_id)
				continue
			var def_id: String = str((placement as Dictionary).get("def", ""))
			if not objects.has(def_id):
				errors.append("%s: objeto desconhecido '%s'" % [lot_id, def_id])


## Toda meta, peça de kit e recompensa aponta para algo que existe.
func _validate_challenges() -> void:
	for id: String in challenges:
		var data: Dictionary = challenges[id]
		var start: Dictionary = data.get("start", {})
		var used_objects: Array = (start.get("kit", []) as Array).map(func(k: Dictionary) -> String: return str(k["def"]))
		if start.has("lot") and not lots.has(str(start["lot"])):
			errors.append("%s: lote desconhecido '%s'" % [id, start["lot"]])
		for stage: Variant in data.get("stages", []) as Array:
			var reward: String = str(((stage as Dictionary).get("reward", {}) as Dictionary).get("object", ""))
			if not reward.is_empty():
				used_objects.append(reward)
			for goal: Variant in (stage as Dictionary).get("goals", []) as Array:
				var item: Dictionary = goal
				if item.has("interaction") and not interactions.has(str(item["interaction"])):
					errors.append("%s: interação desconhecida '%s'" % [id, item["interaction"]])
				if not str(item.get("skill", "")).is_empty() and not skills.has(str(item["skill"])):
					errors.append("%s: habilidade desconhecida '%s'" % [id, item["skill"]])
				if not str(item.get("collection", "")).is_empty() and not collections.has(str(item["collection"])):
					errors.append("%s: coleção desconhecida '%s'" % [id, item["collection"]])
		for def_id: String in used_objects:
			if not objects.has(def_id):
				errors.append("%s: objeto desconhecido '%s'" % [id, def_id])


func _validate_interactions() -> void:
	for object_id: String in objects:
		var def: ObjectDef = objects[object_id]
		for interaction_id: String in def.interactions:
			if not interactions.has(interaction_id):
				errors.append("%s: interação desconhecida '%s'" % [object_id, interaction_id])
			elif not interactions[interaction_id].slots.any(func(s: String) -> bool: return def.slots.has(s)):
				errors.append("%s: falta o slot usado por '%s'" % [object_id, interaction_id])
	for interaction_id: String in interactions:
		var interaction: InteractionDef = interactions[interaction_id]
		if not interaction.skill.is_empty() and not skills.has(interaction.skill):
			errors.append("%s: habilidade desconhecida '%s'" % [interaction_id, interaction.skill])
		var used: Array = interaction.per_minute.keys() + interaction.advertisements.keys()
		if not interaction.until_full.is_empty():
			used.append(interaction.until_full)
		for need_id: String in used:
			if not needs.has(need_id):
				errors.append("%s: necessidade desconhecida '%s'" % [interaction_id, need_id])
		_validate_effects(interaction_id, interaction.effects_on_start + interaction.effects_on_finish)
	for need_id: String in needs:
		var on_zero: Dictionary = needs[need_id].on_zero
		var action: String = str(on_zero.get("action", ""))
		if not action.is_empty() and not interactions.has(action):
			errors.append("%s: interação desconhecida '%s'" % [need_id, action])
		_validate_effects(need_id, on_zero.get("effects", []) as Array)


func _validate_effects(owner_id: String, effects: Array) -> void:
	for effect: Variant in effects:
		var data: Dictionary = effect as Dictionary
		match str(data.get("type", "")):
			"add_buff":
				if not buffs.has(str(data.get("buff", ""))):
					errors.append("%s: buff desconhecido '%s'" % [owner_id, data.get("buff")])
			"need_set":
				if not needs.has(str(data.get("need", ""))):
					errors.append("%s: necessidade desconhecida '%s'" % [owner_id, data.get("need")])
			_:
				errors.append("%s: efeito desconhecido '%s'" % [owner_id, data.get("type")])
