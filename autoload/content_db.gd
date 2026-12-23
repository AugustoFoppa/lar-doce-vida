extends Node
## Acesso global ao conteúdo de res://data. Carrega no boot.

var library := ContentLibrary.new()


func _ready() -> void:
	if not library.load_all():
		for message: String in library.errors:
			push_error("ContentDB: " + message)


func need(id: String) -> NeedDef:
	if not library.needs.has(id):
		push_error("ContentDB: necessidade desconhecida '%s'" % id)
		return null
	return library.needs[id]


func object(id: String) -> ObjectDef:
	if not library.objects.has(id):
		push_error("ContentDB: objeto desconhecido '%s'" % id)
		return null
	return library.objects[id]


func config(id: String) -> Dictionary:
	if not library.configs.has(id):
		push_error("ContentDB: configuração desconhecida '%s'" % id)
		return {}
	return library.configs[id]


func lot(id: String) -> Dictionary:
	if not library.lots.has(id):
		push_error("ContentDB: lote desconhecido '%s'" % id)
		return {}
	return library.lots[id]
