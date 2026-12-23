class_name BuildDef
extends RefCounted
## Item de construção: piso (data/floors), pintura (data/paints) ou porta/janela
## (data/openings). `price` é por m² (piso), por face (pintura) ou por peça.

var id: String
var display_name: String
var price: int
var color: Color
var color2: Color
## plain, stripes, flowers, tiles, planks, speckle
var pattern: String
## pintura com barrado de 0,90 m em tom mais escuro
var wainscot: bool
## Só para aberturas: "door" ou "window".
var kind: String
var glass: bool
var hidden: bool  ## fora da paleta de construção (piso gasto de reforma)
var sill: float  ## janela: altura do peitoril
var head: float  ## altura do topo do vão
## Aberturas: "", "arch", "sliding", "round", "tilt" ou "shutter".
var style: String


static func from_dict(reader: DictReader) -> BuildDef:
	var def := BuildDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.price = reader.integer("price", 0, true)
	def.color = Color.from_string(reader.text("color", "#cccccc"), Color.MAGENTA)
	def.color2 = Color.from_string(reader.text("color2", "#ffffff"), Color.WHITE)
	def.pattern = reader.text("pattern", "plain")
	def.wainscot = reader.flag("wainscot")
	def.kind = reader.text("kind")
	def.glass = reader.flag("glass")
	def.hidden = reader.flag("hidden")
	def.sill = reader.number("sill", 0.0)
	def.head = reader.number("head", 2.2)
	def.style = reader.text("style")
	if def.price < 0:
		reader.fail("'price' não pode ser negativo")
	if not def.pattern in ["plain", "stripes", "flowers", "tiles", "planks", "speckle", "caquinho", "hydraulic", "herringbone", "cobble", "checker", "brick", "diamonds", "dots",
			"parquet", "porcelain", "concrete", "deck", "gravel", "water", "panel", "mosaic", "pinstripes", "leaves"]:
		reader.fail("padrão desconhecido '%s'" % def.pattern)
	if def.id.begins_with("opening.") and not def.kind in ["door", "window"]:
		reader.fail("'kind' deve ser door ou window")
	return def
