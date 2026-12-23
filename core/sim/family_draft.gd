class_name FamilyDraft
extends RefCounted
## A família enquanto está sendo criada: as regras do criador, sem nós.
## `spec` é o mesmo formato que Household instala no mundo.

var library: ContentLibrary
var rng := RandomNumberGenerator.new()
var spec: Dictionary = {"family_name": "", "members": [], "relations": [], "pets": []}


func _init(p_library: ContentLibrary, seed_value: int) -> void:
	library = p_library
	rng.seed = seed_value
	spec["family_name"] = Household.random_family_name(library, rng)
	add_random()


func members() -> Array:
	return spec["members"]


func member(index: int) -> Dictionary:
	return members()[index]


func max_members() -> int:
	return int(Household.config(library).get("max_members", 8))


func errors() -> Array[String]:
	return Household.validate(library, spec)


## Nomes em uso: gente e bichinhos não repetem nome.
func _names() -> Array:
	var result: Array = members().map(func(m: Dictionary) -> String: return m["name"])
	for pet: Dictionary in spec.get("pets", []):
		result.append(pet["name"])
	return result


## Devolve o índice do novo personagem, ou -1 se a família estiver cheia.
func add_random() -> int:
	if members().size() >= max_members():
		return -1
	members().append(Household.random_member(library, rng, "", _names()))
	return members().size() - 1


func duplicate_member(index: int) -> int:
	if members().size() >= max_members():
		return -1
	var copy: Dictionary = member(index).duplicate(true)
	copy["name"] = str(copy["name"]) + " 2"
	members().append(copy)
	return members().size() - 1


## A família nunca fica vazia.
func remove_member(index: int) -> bool:
	if members().size() <= 1:
		return false
	members().remove_at(index)
	var kept: Array = []
	for link: Dictionary in spec["relations"]:
		if int(link["a"]) == index or int(link["b"]) == index:
			continue
		for side: String in ["a", "b"]:
			if int(link[side]) > index:
				link[side] = int(link[side]) - 1
		kept.append(link)
	spec["relations"] = kept
	return true


## Bichinhos da família (até o limite de config.pets); -1 se não couber mais.
func add_pet(species: String) -> int:
	if not spec.has("pets"):
		spec["pets"] = []
	var list: Array = spec["pets"]
	if list.size() >= int(library.configs["config.pets"]["max_pets"]):
		return -1
	list.append(PetService.random_spec(library, rng, species, _names()))
	return list.size() - 1


func remove_pet(index: int) -> void:
	(spec["pets"] as Array).remove_at(index)


## Sorteia aparência, traços, aspiração e nome, mantendo idade e gênero.
func randomize_member(index: int) -> void:
	var old: Dictionary = member(index)
	var fresh: Dictionary = Household.random_member(library, rng, str(old["age"]), _names())
	fresh["gender"] = old["gender"]
	fresh["appearance"] = Household.random_appearance(library, rng, str(old["gender"]))
	var names: Array = (Household.config(library)["names_" + str(old["gender"])] as Array).filter(
			func(n: String) -> bool: return not n in _names())
	fresh["name"] = names[rng.randi_range(0, names.size() - 1)] if not names.is_empty() else old["name"]
	members()[index] = fresh


## Um casal pronto no lugar da família atual.
func ready_made() -> void:
	spec = Household.ready_made(library, rng)


func set_age(index: int, age: String) -> void:
	var data: Dictionary = member(index)
	data["age"] = age
	var kept: Array = []
	for id: String in data["traits"]:
		if Household.can_add_trait(library, kept, age, id):
			kept.append(id)
	data["traits"] = kept
	var adults: Array = library.configs["config.social"]["adult_ages"]
	if not age in adults:
		spec["relations"] = (spec["relations"] as Array).filter(func(link: Dictionary) -> bool:
				return not (str(link["type"]) in ["couple", "married"] and (int(link["a"]) == index or int(link["b"]) == index)))


## Liga ou desliga um traço; false se não couber ou não combinar.
func toggle_trait(index: int, id: String) -> bool:
	var traits: Array = member(index)["traits"]
	if id in traits:
		traits.erase(id)
		return true
	if not Household.can_add_trait(library, traits, str(member(index)["age"]), id):
		return false
	traits.append(id)
	return true


## O que `a` é para `b`: "", "couple", "married", "parent", "child" ou "sibling".
func relation(a: int, b: int) -> String:
	for link: Dictionary in spec["relations"]:
		var type: String = link["type"]
		if int(link["a"]) == a and int(link["b"]) == b:
			return type
		if int(link["a"]) == b and int(link["b"]) == a:
			return "child" if type == "parent" else type
	return ""


func set_relation(a: int, b: int, type: String) -> void:
	spec["relations"] = (spec["relations"] as Array).filter(func(link: Dictionary) -> bool:
			return not ((int(link["a"]) == a and int(link["b"]) == b) or (int(link["a"]) == b and int(link["b"]) == a)))
	if type == "child":
		(spec["relations"] as Array).append({"type": "parent", "a": b, "b": a})
	elif not type.is_empty():
		(spec["relations"] as Array).append({"type": type, "a": a, "b": b})
