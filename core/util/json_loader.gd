class_name JsonLoader
extends RefCounted
## Leitura de JSON com mensagens de erro que dizem o arquivo e a linha.


## Devolve {"data": Variant, "error": String}. "error" vazio significa sucesso.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"data": null, "error": "%s: arquivo não encontrado" % path}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"data": null, "error": "%s: JSON inválido na linha %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()]}
	return {"data": json.data, "error": ""}


## `full_precision` falso escreve ~15 dígitos, que o Godot relê sem erro de
## arredondamento (com 17 ele às vezes erra o último bit).
static func write(path: String, data: Variant, full_precision: bool = true) -> Error:
	var dir_error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dir_error != OK:
		return dir_error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t", false, full_precision))
	return file.get_error()
