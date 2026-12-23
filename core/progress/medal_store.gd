class_name MedalStore
extends RefCounted
## Melhor medalha (ou estrelas) de cada desafio, fora do save.

static var path: String = "user://medals.json"


static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


static func best(id: String) -> int:
	return int(read().get(id, 0))


static func record(id: String, value: int) -> void:
	var all: Dictionary = read()
	if value <= int(all.get(id, 0)):
		return
	all[id] = value
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(all, "\t"))
