class_name Household
extends RefCounted
## Uma família por mudar: valida, sorteia personagens e instala no mundo.
## spec = {"family_name", "members": [{"name", "age", "gender", "appearance",
## "traits", "aspiration"}], "relations": [{"type", "a", "b"}]} (a e b são índices;
## type: "couple", "married", "parent" (a é mãe/pai de b) ou "sibling").

const RELATION_TYPES: Array[String] = ["couple", "married", "parent", "sibling"]


static func config(library: ContentLibrary) -> Dictionary:
	return library.configs.get("config.creator", {})


static func trait_limit(library: ContentLibrary, age: String) -> int:
	return int((config(library).get("trait_limits", {}) as Dictionary).get(age, 3))


## Pode acrescentar o traço sem passar do limite nem brigar com outro?
static func can_add_trait(library: ContentLibrary, traits: Array, age: String, id: String) -> bool:
	if not library.traits.has(id) or id in traits or traits.size() >= trait_limit(library, age):
		return false
	for other: Variant in traits:
		if id in library.traits[str(other)].conflicts or str(other) in library.traits[id].conflicts:
			return false
	return true


## Motivos para não poder jogar com esta família (lista vazia = tudo certo).
static func validate(library: ContentLibrary, spec: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var members: Array = spec.get("members", [])
	if str(spec.get("family_name", "")).strip_edges().is_empty():
		errors.append("Dê um nome à família.")
	if members.is_empty() or members.size() > int(config(library).get("max_members", 8)):
		errors.append("A família precisa de 1 a 8 pessoas.")
		return errors
	var social_config: Dictionary = library.configs.get("config.social", {})
	var adults: Array = social_config.get("adult_ages", [])
	if not members.any(func(m: Variant) -> bool: return str((m as Dictionary).get("age")) in adults):
		errors.append("Precisa de pelo menos um adulto (jovem ou mais).")
	for member: Variant in members:
		var data: Dictionary = member
		var who: String = str(data.get("name", "")).strip_edges()
		if who.is_empty():
			errors.append("Todo mundo precisa de um nome.")
		if not str(data.get("age")) in ResidentState.AGES:
			errors.append("%s: idade desconhecida." % who)
		var traits: Array = []
		for id: Variant in data.get("traits", []) as Array:
			if not can_add_trait(library, traits, str(data.get("age")), str(id)):
				errors.append("%s: traços demais ou que não combinam." % who)
				break
			traits.append(str(id))
	var max_pets: int = int((library.configs.get("config.pets", {}) as Dictionary).get("max_pets", 3))
	if (spec.get("pets", []) as Array).size() > max_pets:
		errors.append("No máximo %d bichinhos." % max_pets)
	var relations := Relationships.new()
	var couples: Array = []
	for entry: Variant in spec.get("relations", []) as Array:
		var link: Dictionary = entry
		var a: int = int(link.get("a", -1))
		var b: int = int(link.get("b", -1))
		var type: String = str(link.get("type", ""))
		if not type in RELATION_TYPES or a == b or mini(a, b) < 0 or maxi(a, b) >= members.size():
			errors.append("Parentesco inválido.")
			continue
		if type in ["couple", "married"]:
			couples.append([a, b])
		else:
			relations.add_family(type, a, b)
			if type == "parent" and ResidentState.AGES.find(str((members[a] as Dictionary).get("age"))) \
					<= ResidentState.AGES.find(str((members[b] as Dictionary).get("age"))):
				errors.append("Mãe ou pai precisa ser mais velho que o filho.")
	var paired: Array = []
	for couple: Array in couples:
		for i: int in couple:
			if not str((members[i] as Dictionary).get("age")) in adults:
				errors.append("Casais só entre adultos.")
			if i in paired:
				errors.append("Cada pessoa só pode ter um par.")
			paired.append(i)
		if relations.are_relatives(couple[0], couple[1]):
			errors.append("Parentes não podem formar um casal.")
	return errors


## Instala a família no mundo recém-criado, dentro de casa.
static func move_in(world: WorldSim, spec: Dictionary) -> void:
	var library: ContentLibrary = world.library
	var rules: Dictionary = world.config("config.social")
	world.family_name = str(spec.get("family_name", "")).strip_edges()
	var cells: Array[Vector2i] = spawn_cells(world, (spec.get("members", []) as Array).size())
	var uids: Array[int] = []
	for entry: Variant in spec.get("members", []) as Array:
		var data: Dictionary = entry
		var who: ResidentState = world.add_resident(str(data.get("name", "?")).strip_edges(), cells[uids.size()],
				CharacterAppearance.from_dict(data.get("appearance", {}) as Dictionary))
		who.age = str(data.get("age", "adult"))
		who.gender = str(data.get("gender", "x"))
		for id: Variant in data.get("traits", []) as Array:
			if can_add_trait(library, who.traits, who.age, str(id)):
				who.traits.append(str(id))
		who.aspiration = str(data.get("aspiration", ""))
		uids.append(who.uid)
	for entry: Variant in spec.get("pets", []) as Array:
		world.pets.adopt(entry as Dictionary, false)
	# Quem mora junto já se conhece.
	for i: int in uids.size():
		for j: int in range(i + 1, uids.size()):
			world.relations.change(uids[i], uids[j], 25.0, 0.0, world.minute)
	for entry: Variant in spec.get("relations", []) as Array:
		var link: Dictionary = entry
		var a: int = uids[int(link["a"])]
		var b: int = uids[int(link["b"])]
		var type: String = str(link["type"])
		if type in ["couple", "married"]:
			var friendship: float = float(rules.get("couple_friendship", 60.0)) - world.relations.friendship(a, b)
			world.relations.change(a, b, friendship, float(rules.get("couple_romance", 60.0)), world.minute)
			world.relations.set_bond(a, b, "married" if type == "married" else "dating")
		else:
			world.relations.add_family(type, a, b)
			var bonus: float = float(rules.get("family_friendship", 45.0)) - world.relations.friendship(a, b)
			world.relations.change(a, b, maxf(bonus, 0.0), 0.0, world.minute)


## Células livres dentro de casa, perto do centro da construção (ou do terreno).
static func spawn_cells(world: WorldSim, count: int) -> Array[Vector2i]:
	var size: Vector2i = world.lot.grid.size
	var center := Vector2(size) * 0.5
	var inside: Array[Vector2i] = []
	var outside: Array[Vector2i] = []
	for y: int in size.y:
		for x: int in size.x:
			var cell := Vector2i(x, y)
			if not world.path_grid.is_walkable(cell):
				continue
			(inside if world.rooms().room_at(cell) != null else outside).append(cell)
	var near := func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a).distance_squared_to(center) < Vector2(b).distance_squared_to(center)
	inside.sort_custom(near)
	outside.sort_custom(near)
	var result: Array[Vector2i] = []
	for cell: Vector2i in inside + outside:
		# Um de cada vez, sem ficarem grudados.
		if result.all(func(other: Vector2i) -> bool: return Vector2(cell - other).length() >= 1.5):
			result.append(cell)
		if result.size() == count:
			break
	while result.size() < count:
		result.append(Vector2i(center))
	return result


# --- Sorteio -----------------------------------------------------------------

static func random_appearance(library: ContentLibrary, rng: RandomNumberGenerator, gender: String = "x") -> Dictionary:
	var colors: Dictionary = config(library)
	var pick := func(list: Array) -> Variant: return list[rng.randi_range(0, list.size() - 1)]
	# Roupa do dia a dia: pijama, maiô e afins ficam para as ocasiões.
	var tops: Array = CharacterAppearance.TOPS.filter(func(t: String) -> bool:
			return not t in ["pajama", "swimsuit", "sport_tank"])
	var bottoms: Array = CharacterAppearance.BOTTOMS.filter(func(b: String) -> bool: return b != "swim_briefs")
	var shoes: Array = CharacterAppearance.SHOES.filter(func(s: String) -> bool: return not s in ["slippers", "barefoot"])
	var hair: Array = CharacterAppearance.HAIR_STYLES.duplicate()
	# O sorteio segue um jeito comum; no criador tudo está liberado para todos.
	if gender == "m":
		tops.erase("dress")
		tops.erase("cropped")
		bottoms = bottoms.filter(func(b: String) -> bool: return not b.contains("skirt"))
		hair = hair.filter(func(h: String) -> bool: return not h in ["pigtails", "bun", "bob", "ponytail", "double_bun", "high_pony",
				"long_bob", "bangs"])
	var accessory: String = "none"
	if rng.randf() < 0.35:
		accessory = pick.call(CharacterAppearance.ACCESSORIES)
		if gender == "m" and accessory in ["bow", "earrings", "flower"]:
			accessory = "glasses"
	return {
		"skin_color": pick.call(colors["skin_colors"]),
		"hair_color": pick.call((colors["hair_colors"] as Array).slice(0, 9) if rng.randf() < 0.85 else colors["hair_colors"]),
		"eye_color": pick.call(colors["eye_colors"]),
		"top_color": pick.call(colors["cloth_colors"]),
		"bottom_color": pick.call(colors["cloth_colors"]),
		"shoe_color": pick.call(["33302e", "6f4e37", "fff4e2", "c8553d", "3f5f8a"]),
		"hair_style": pick.call(hair), "top": pick.call(tops), "bottom": pick.call(bottoms),
		"shoes": pick.call(shoes), "accessory": accessory,
		"eyes": rng.randi_range(0, CharacterAppearance.FACE_OPTIONS - 1),
		"nose": rng.randi_range(0, CharacterAppearance.FACE_OPTIONS - 1),
		"mouth": rng.randi_range(0, CharacterAppearance.FACE_OPTIONS - 1),
		"height": snappedf(rng.randf_range(0.93, 1.07), 0.01),
		"width": snappedf(rng.randf_range(0.9, 1.18), 0.01),
	}


static func random_member(library: ContentLibrary, rng: RandomNumberGenerator, age: String = "",
		taken_names: Array = []) -> Dictionary:
	var data: Dictionary = config(library)
	var ages: Array[String] = ["young", "young", "adult"]
	var chosen_age: String = age if not age.is_empty() else ages[rng.randi_range(0, ages.size() - 1)]
	var gender: String = "f" if rng.randf() < 0.5 else "m"
	var names: Array = (data["names_" + gender] as Array).filter(func(n: String) -> bool: return not n in taken_names)
	var traits: Array = []
	var ids: Array = library.traits.keys()
	for attempt: int in 20:
		var id: String = ids[rng.randi_range(0, ids.size() - 1)]
		if can_add_trait(library, traits, chosen_age, id):
			traits.append(id)
	var aspirations: Array = library.aspirations.keys()
	return {
		"name": names[rng.randi_range(0, names.size() - 1)], "age": chosen_age, "gender": gender,
		"appearance": random_appearance(library, rng, gender), "traits": traits,
		"aspiration": aspirations[rng.randi_range(0, aspirations.size() - 1)],
	}


static func random_family_name(library: ContentLibrary, rng: RandomNumberGenerator) -> String:
	var names: Array = config(library)["family_names"]
	return names[rng.randi_range(0, names.size() - 1)]


## Um casal pronto para jogar.
static func ready_made(library: ContentLibrary, rng: RandomNumberGenerator) -> Dictionary:
	var first: Dictionary = random_member(library, rng, "young")
	var second: Dictionary = random_member(library, rng, "young", [first["name"]])
	return {"family_name": random_family_name(library, rng), "members": [first, second],
			"relations": [{"type": "couple", "a": 0, "b": 1}]}
