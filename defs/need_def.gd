class_name NeedDef
extends RefCounted
## Definição de uma necessidade (data/needs/*.json).

var id: String
var display_name: String
var min_value: float
var max_value: float
var start_value: float
var decay_per_hour: float
var color: Color
var order: int
var sleep_decay_mult: float
## {"action": id, "effects": [...], "message": "%s ..."} ao chegar a zero.
var on_zero: Dictionary
## Em zero, só aceita interações com uma destas tags.
var restrict_tags_at_zero: Array[String] = []
## Marca visual enquanto está em zero (ex.: "stinky").
var zero_flag: String


static func from_dict(reader: DictReader) -> NeedDef:
	var def := NeedDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.min_value = reader.number("min", 0.0)
	def.max_value = reader.number("max", 100.0)
	def.start_value = reader.number("start", def.max_value, true)
	def.decay_per_hour = reader.number("decay_per_hour", 0.0, true)
	def.color = Color.from_string(reader.text("color", "#ffffff"), Color.WHITE)
	def.order = reader.integer("order")
	def.sleep_decay_mult = reader.number("sleep_decay_mult", 1.0)
	def.on_zero = reader.dict("on_zero")
	for tag: Variant in reader.list("restrict_tags_at_zero"):
		def.restrict_tags_at_zero.append(str(tag))
	def.zero_flag = reader.text("zero_flag")
	if def.min_value >= def.max_value:
		reader.fail("'min' deve ser menor que 'max'")
	if def.start_value < def.min_value or def.start_value > def.max_value:
		reader.fail("'start' fora do intervalo min..max")
	if def.decay_per_hour < 0.0:
		reader.fail("'decay_per_hour' não pode ser negativo")
	return def
