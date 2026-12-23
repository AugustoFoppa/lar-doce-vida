class_name SkillDef
extends RefCounted
## Habilidade (data/skills). Os bônus são por nível e todos opcionais.

var id: String
var display_name: String
var description: String
var order: int
var color: Color
var gain_need: String  ## necessidade que rende mais nas ações que treinam isto
var gain_per_level: float
var decay_need: String  ## necessidade que decai mais devagar
var decay_per_level: float
var acceptance_per_level: float  ## chance extra nas conversas
## {"minutes", "value_per_level", "counter", "message"}: treinar produz algo vendável.
var product: Dictionary


static func from_dict(reader: DictReader) -> SkillDef:
	var def := SkillDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.description = reader.text("description")
	def.order = reader.integer("order")
	def.color = Color.from_string(reader.text("color", "#81b29a"), Color.GRAY)
	def.gain_need = reader.text("gain_need")
	def.gain_per_level = reader.number("gain_per_level")
	def.decay_need = reader.text("decay_need")
	def.decay_per_level = reader.number("decay_per_level")
	def.acceptance_per_level = reader.number("acceptance_per_level")
	def.product = reader.dict("product")
	return def
