class_name BuffDef
extends RefCounted
## Efeito de humor (data/buffs/*.json). Com "condition" dura enquanto ela valer;
## com "duration_min" é aplicado por um evento e expira.

var id: String
var display_name: String
var emotion: String
var weight: int
var duration_min: int
var condition: Dictionary


static func from_dict(reader: DictReader) -> BuffDef:
	var def := BuffDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.emotion = reader.text("emotion", "", true)
	def.weight = reader.integer("weight", 1, true)
	def.duration_min = reader.integer("duration_min")
	def.condition = reader.dict("condition")
	if def.condition.is_empty() and def.duration_min <= 0:
		reader.fail("precisa de 'condition' ou 'duration_min'")
	return def
