class_name CareerDef
extends RefCounted
## Carreira (data/careers): cinco cargos, horário e salário base por dia.

var id: String
var display_name: String
var titles: Array[String] = []
var start_hour: int
var end_hour: int
var days: int  ## dias de trabalho no começo de cada semana de 7
var base_pay: int
var skill: String
var pay_bonus_per_level: float  ## salário a mais por nível da habilidade
var uniform: Dictionary  ## roupa de trabalho ({"top", "bottom", "shoes", cores})


static func from_dict(reader: DictReader) -> CareerDef:
	var def := CareerDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	for title: Variant in reader.list("titles"):
		def.titles.append(str(title))
	def.start_hour = reader.integer("start_hour", 9, true)
	def.end_hour = reader.integer("end_hour", 17, true)
	def.days = reader.integer("days", 5, true)
	def.base_pay = reader.integer("base_pay", 0, true)
	def.skill = reader.text("skill", "", true)
	def.pay_bonus_per_level = reader.number("pay_bonus_per_level")
	def.uniform = reader.dict("uniform")
	if def.titles.is_empty() or def.end_hour <= def.start_hour:
		reader.fail("precisa de cargos e de um horário que termine depois de começar")
	return def
