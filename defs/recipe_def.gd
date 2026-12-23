class_name RecipeDef
extends RefCounted
## Um prato (data/recipes/*.json). "cost" é a receita inteira; "hunger", por porção.

const LOOKS: Array[String] = ["plate", "bowl", "balls", "cake", "slice", "bread", "pot", "cup", "skewer", "stack"]
const MEALS: Array[String] = ["cafe", "almoco", "jantar", "lanche", "doce", "bebida"]

var id: String
var display_name: String
var level: int
var cost: int
var servings: int
var hunger: float
var prep: int  ## minutos de preparo
var meal: String
var look: String
var colors: Array[Color] = []


static func from_dict(reader: DictReader) -> RecipeDef:
	var def := RecipeDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("name", "", true)
	def.level = reader.integer("level", 1, true)
	def.cost = reader.integer("cost", 0, true)
	def.servings = reader.integer("servings", 1, true)
	def.hunger = reader.number("hunger", 0.0, true)
	def.prep = reader.integer("prep", 1, true)
	def.meal = reader.text("meal", "lanche", true)
	def.look = reader.text("look", "plate", true)
	for entry: Variant in reader.list("colors"):
		def.colors.append(Color.from_string(str(entry), Color.MAGENTA))
	if def.servings < 1 or def.cost <= 0 or def.colors.is_empty():
		reader.fail("receita precisa de porções, custo e cores")
	if not def.meal in MEALS:
		reader.fail("'meal' desconhecido '%s'" % def.meal)
	if not def.look in LOOKS:
		reader.fail("'look' desconhecido '%s'" % def.look)
	return def
