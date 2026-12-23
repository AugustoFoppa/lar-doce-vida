class_name SaveStore
extends RefCounted
## Arquivos de save numa pasta: <slot>.json, <slot>.json.bak e <slot>.png.
## A escrita é atômica (arquivo temporário + renomear). Só JSON, nunca .tres.

const MANUAL_SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3", "slot_4", "slot_5", "slot_6", "slot_7", "slot_8"]
const AUTO_SLOT := "auto"

var dir: String = "user://saves"


func _init(p_dir: String = "user://saves") -> void:
	dir = p_dir


func path(slot: String) -> String:
	return dir.path_join(slot + ".json")


func thumbnail_path(slot: String) -> String:
	return dir.path_join(slot + ".png")


func exists(slot: String) -> bool:
	return FileAccess.file_exists(path(slot)) or FileAccess.file_exists(path(slot) + ".bak")


## Grava em `file_path` sem nunca deixar um arquivo pela metade no lugar.
static func write_atomic(file_path: String, data: Dictionary) -> Error:
	var temporary: String = file_path + ".tmp"
	var error: Error = JsonLoader.write(temporary, data, false)
	if error != OK:
		return error
	if FileAccess.file_exists(file_path):
		error = DirAccess.rename_absolute(file_path, file_path + ".bak")
		if error != OK:
			return error
	return DirAccess.rename_absolute(temporary, file_path)


## {"data": Dictionary, "error": String, "backup": bool}. Se o arquivo principal
## estiver estragado, tenta a cópia anterior.
static func read_file(file_path: String) -> Dictionary:
	var first: Dictionary = _parse(file_path)
	if str(first["error"]).is_empty() or not FileAccess.file_exists(file_path + ".bak"):
		return first
	var backup: Dictionary = _parse(file_path + ".bak")
	if not str(backup["error"]).is_empty():
		return first
	backup["backup"] = true
	return backup


func write(slot: String, data: Dictionary) -> Error:
	return write_atomic(path(slot), data)


func write_thumbnail(slot: String, image: Image) -> Error:
	DirAccess.make_dir_recursive_absolute(dir)
	return image.save_png(thumbnail_path(slot))


func delete(slot: String) -> void:
	for file: String in [path(slot), path(slot) + ".bak", thumbnail_path(slot)]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


## Os saves existentes, do mais novo para o mais antigo:
## {"slot", "meta": Dictionary, "error": String, "time": int}
func list() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot: String in [AUTO_SLOT] + MANUAL_SLOTS:
		if not exists(slot):
			continue
		var read: Dictionary = read_file(path(slot))
		var data: Dictionary = read["data"]
		var meta: Variant = data.get("meta", {})
		var info: Dictionary = meta if meta is Dictionary else {}
		var stamp: Variant = info.get("saved_unix", 0)
		result.append({"slot": slot, "meta": info, "error": read["error"],
				"time": int(stamp) if stamp is float or stamp is int else 0})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["time"]) > int(b["time"]))
	return result


## Primeiro slot manual vazio, ou "" se todos estiverem ocupados.
func free_slot() -> String:
	for slot: String in MANUAL_SLOTS:
		if not exists(slot):
			return slot
	return ""


static func _parse(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {"data": {}, "error": "Save não encontrado.", "backup": false}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK or not json.data is Dictionary:
		return {"data": {}, "error": "O arquivo do jogo salvo está corrompido.", "backup": false}
	return {"data": json.data, "error": "", "backup": false}
