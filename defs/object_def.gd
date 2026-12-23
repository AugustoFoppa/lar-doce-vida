class_name ObjectDef
extends RefCounted
## Definição de um objeto do catálogo (data/objects/*.json).
##
## Visual: se "model" apontar para um GLB existente ele é usado; senão o objeto é
## montado com as formas geométricas de "parts". A frente do objeto é +Z.

var id: String
var display_name: String
var category: String
var price: int
var footprint: Vector2i
var blocks: bool
var on_wall: bool  ## precisa de parede atrás (quadros)
var ambience: int  ## quanto enfeita o cômodo
var quality: float  ## multiplica ganhos por minuto e anúncios
var model: String
var model_scale: float
var parts: Array[Dictionary] = []
## variações de cor próprias; vazio = as de config.colors
var colors: Array = []
## conjunto de config.palettes, ex.: "F6" (6 cores contando a original); "1" = sem variante
var variants: String = ""
var unlock: String = ""  ## aspiração que libera a compra; "" = sempre à venda
var on_ceiling: bool  ## lustre: não ocupa o chão
## nome -> {"pos": Vector3, "facing": float (graus), "kind": String}
var slots: Dictionary[String, Dictionary] = {}
var tags: Array[String] = []
## ids de data/interactions
var interactions: Array[String] = []


static func from_dict(reader: DictReader) -> ObjectDef:
	var def := ObjectDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.category = reader.text("category")
	def.price = reader.integer("price")
	def.unlock = reader.text("unlock")
	var size: Array[float] = reader.numbers("footprint", 2, [1.0, 1.0], true)
	def.footprint = Vector2i(int(size[0]), int(size[1]))
	if def.footprint.x < 1 or def.footprint.y < 1:
		reader.fail("'footprint' deve ser pelo menos [1, 1]")
	def.on_wall = reader.flag("on_wall")
	def.on_ceiling = reader.flag("on_ceiling")
	def.blocks = reader.flag("blocks", not def.on_wall and not def.on_ceiling)
	def.variants = reader.text("variants")
	def.ambience = reader.integer("ambience")
	def.quality = reader.number("quality", 1.0)
	def.model = reader.text("model")
	def.model_scale = reader.number("model_scale", 1.0)
	def.colors = reader.list("colors")
	for tag: Variant in reader.list("tags"):
		def.tags.append(str(tag))
	for interaction: Variant in reader.list("interactions"):
		def.interactions.append(str(interaction))
	for part: Variant in reader.list("parts"):
		if part is Dictionary:
			def.parts.append(_parse_part(DictReader.new(part, reader.context + " (parts)", reader.errors)))
		else:
			reader.fail("cada item de 'parts' deve ser um objeto")
	for slot: Variant in reader.list("slots"):
		if not slot is Dictionary:
			reader.fail("cada item de 'slots' deve ser um objeto")
			continue
		var slot_reader := DictReader.new(slot, reader.context + " (slots)", reader.errors)
		var pos: Array[float] = slot_reader.numbers("pos", 3, [0.0, 0.0, 0.0], true)
		def.slots[slot_reader.text("name", "", true)] = {
			"pos": Vector3(pos[0], pos[1], pos[2]),
			"facing": slot_reader.number("facing"),
			"kind": slot_reader.text("kind", "stand"),
		}
	if def.parts.is_empty() and def.model.is_empty():
		reader.fail("precisa de 'model' ou 'parts'")
	return def


## Objetos de camadas diferentes podem dividir a mesma célula.
func layer() -> StringName:
	if on_wall:
		return &"wall"
	if on_ceiling:
		return &"ceiling"
	return &"solid" if blocks else &"floor"


static func _parse_part(reader: DictReader) -> Dictionary:
	var shape: String = reader.text("shape", "prop" if not reader.text("prop").is_empty() else "box")
	if not shape in ["box", "cylinder", "sphere", "prop"]:
		reader.fail("forma desconhecida '%s' (use box, cylinder ou sphere)" % shape)
	var size: Array[float] = reader.numbers("size", 3, [0.5, 0.5, 0.5], true)
	var pos: Array[float] = reader.numbers("pos", 3, [0.0, 0.0, 0.0], true)
	return {
		"shape": shape,
		"size": Vector3(size[0], size[1], size[2]),
		"pos": Vector3(pos[0], pos[1], pos[2]),
		"color": Color.from_string(reader.text("color", "#cccccc"), Color.MAGENTA),
		"round": reader.number("round", 0.03),
		"glow": reader.number("glow", 0.0),
		# Peças decorativas (presentation/objects/props.gd).
		"prop": reader.text("prop"),
		"color2": Color.from_string(reader.text("color2", "#f1e6cf"), Color.MAGENTA),
		"style": reader.text("style", "linen"),
		"seed": reader.integer("seed", 1),
		"rot": reader.number("rot", 0.0),
		"tilt": reader.number("tilt", 0.0),
		# > 0: peça na cor da variação, vezes este brilho (1 = igual).
		"tint": reader.number("tint", 0.0),
	}
