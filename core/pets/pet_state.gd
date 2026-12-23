class_name PetState
extends RefCounted
## Estado de um bichinho. Só dados; as regras ficam em PetService.

var uid: int
var name: String
var species: String = "dog"  ## "dog" ou "cat"
var personality: String = "playful"
var color: String = "c8894f"
var spot: String = "fff4e2"
var ears: String = "floppy"
var size: String = "medium"
var position := Vector2.ZERO
var facing: float = 0.0
var trail := PackedVector2Array()
var needs: Dictionary[String, float] = {}
## uid do morador -> vínculo de 0 a 100
var bonds: Dictionary[int, float] = {}
var tricks: int = 0
## O que está fazendo: "" ou um índice de config.pets.resources.
var resource: int = -1
var target_uid: int = 0  ## objeto em uso
var path := PackedVector2Array()
var path_index: int = 0
var elapsed: int = 0
var busy_with: int = 0  ## morador que está com ele
var away: bool = false  ## passeando fora do lote
var complained: Array[String] = []  ## necessidades zeradas já avisadas
var complain_until: int = 0


func look() -> Dictionary:
	return {"species": species, "color": color, "spot": spot, "ears": ears, "size": size}


func bond(resident_uid: int) -> float:
	return bonds.get(resident_uid, 0.0)


func to_dict() -> Dictionary:
	var points: Array = []
	for point: Vector2 in path:
		points.append([point.x, point.y])
	var saved_bonds: Dictionary = {}
	for id: int in bonds:
		saved_bonds[str(id)] = bonds[id]
	return {
		"uid": uid, "name": name, "species": species, "personality": personality, "color": color,
		"spot": spot, "ears": ears, "size": size, "position": [position.x, position.y], "facing": facing,
		"needs": needs.duplicate(), "bonds": saved_bonds, "tricks": tricks, "resource": resource,
		"target": target_uid, "path": points, "path_index": path_index, "elapsed": elapsed,
		"busy_with": busy_with, "away": away, "complained": complained.duplicate(), "complain_until": complain_until,
	}


static func from_dict(data: Dictionary) -> PetState:
	var pet := PetState.new()
	pet.uid = int(data.get("uid", 0))
	pet.name = str(data.get("name", "?"))
	pet.species = str(data.get("species", "dog"))
	pet.personality = str(data.get("personality", "playful"))
	pet.color = str(data.get("color", pet.color))
	pet.spot = str(data.get("spot", pet.spot))
	pet.ears = str(data.get("ears", pet.ears))
	pet.size = str(data.get("size", pet.size))
	var at: Array = data.get("position", [0, 0])
	pet.position = Vector2(float(at[0]), float(at[1]))
	pet.trail = PackedVector2Array([pet.position])
	pet.facing = float(data.get("facing", 0.0))
	var saved_needs: Dictionary = data.get("needs", {})
	for id: String in saved_needs:
		pet.needs[id] = float(saved_needs[id])
	var saved_bonds: Dictionary = data.get("bonds", {})
	for id: String in saved_bonds:
		pet.bonds[id.to_int()] = float(saved_bonds[id])
	pet.tricks = int(data.get("tricks", 0))
	pet.resource = int(data.get("resource", -1))
	pet.target_uid = int(data.get("target", 0))
	for point: Variant in data.get("path", []) as Array:
		var pair: Array = point
		pet.path.append(Vector2(float(pair[0]), float(pair[1])))
	pet.path_index = int(data.get("path_index", 0))
	pet.elapsed = int(data.get("elapsed", 0))
	pet.busy_with = int(data.get("busy_with", 0))
	pet.away = bool(data.get("away", false))
	for id: Variant in data.get("complained", []) as Array:
		pet.complained.append(str(id))
	pet.complain_until = int(data.get("complain_until", 0))
	return pet
