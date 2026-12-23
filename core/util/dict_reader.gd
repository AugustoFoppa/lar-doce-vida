class_name DictReader
extends RefCounted
## Lê campos tipados de um Dictionary vindo de JSON, acumulando erros claros.

var source: Dictionary
var context: String
var errors: Array[String]


func _init(p_source: Dictionary, p_context: String, p_errors: Array[String]) -> void:
	source = p_source
	context = p_context
	errors = p_errors


func fail(message: String) -> void:
	errors.append("%s: %s" % [context, message])


func text(key: String, default: String = "", required: bool = false) -> String:
	var value: Variant = _raw(key, required)
	if value == null:
		return default
	if not value is String:
		fail("campo '%s' deve ser texto" % key)
		return default
	return value


func number(key: String, default: float = 0.0, required: bool = false) -> float:
	var value: Variant = _raw(key, required)
	if value == null:
		return default
	if not (value is float or value is int):
		fail("campo '%s' deve ser número" % key)
		return default
	return value


func integer(key: String, default: int = 0, required: bool = false) -> int:
	return int(number(key, default, required))


func flag(key: String, default: bool = false) -> bool:
	var value: Variant = _raw(key, false)
	if value == null:
		return default
	if not value is bool:
		fail("campo '%s' deve ser true ou false" % key)
		return default
	return value


func list(key: String, required: bool = false) -> Array:
	var value: Variant = _raw(key, required)
	if value == null:
		return []
	if not value is Array:
		fail("campo '%s' deve ser uma lista" % key)
		return []
	return value


func dict(key: String, required: bool = false) -> Dictionary:
	var value: Variant = _raw(key, required)
	if value == null:
		return {}
	if not value is Dictionary:
		fail("campo '%s' deve ser um objeto" % key)
		return {}
	return value


## Lista de exatamente `count` números.
func numbers(key: String, count: int, default: Array[float], required: bool = false) -> Array[float]:
	var value: Array = list(key, required)
	if value.is_empty():
		return default
	if value.size() != count or not value.all(func(v: Variant) -> bool: return v is float or v is int):
		fail("campo '%s' deve ser uma lista de %d números" % [key, count])
		return default
	var result: Array[float] = []
	for item: float in value:
		result.append(item)
	return result


func _raw(key: String, required: bool) -> Variant:
	if not source.has(key):
		if required:
			fail("campo obrigatório '%s' ausente" % key)
		return null
	return source[key]
