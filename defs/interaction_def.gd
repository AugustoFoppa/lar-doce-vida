class_name InteractionDef
extends RefCounted
## Uma ação possível (data/interactions/*.json). Objetos listam os ids em "interactions".
##
## target: "object" (padrão), "floor" (vai até uma célula), "self" (onde estiver)
## ou "resident" (conversa).

var id: String
var display_name: String
var target: String
var slots: Array[String] = []
var anim: StringName
var asleep: bool
var autonomous: bool
var idle: bool  ## só quando não há nada melhor a fazer
var cancellable: bool
var tags: Array[String] = []
var per_minute: Dictionary[String, float] = {}
var advertisements: Dictionary[String, float] = {}
var until_full: String
var delay_minutes: int  ## minutos de preparo antes dos ganhos (cozinhar)
var min_minutes: int
var max_minutes: int
var hour_multipliers: Array[Dictionary] = []
var wake: Dictionary
var require_below: Dictionary
## {"need", "value"}: sozinho, o morador só escolhe se a necessidade estiver acima.
var auto_above: Dictionary
var seat_search: Dictionary
## {"from", "to", "need", "below"}: sozinho, só escolhe nesse horário ou com a necessidade crítica.
var auto_hours: Dictionary
## {necessidade: valor}: antes de começar sozinho, resolve a que estiver abaixo.
var prepare_needs: Dictionary
## {"from", "to"}: nesse horário a barra cheia não encerra a ação (uma noite = um sono).
var sleep_through: Dictionary
## Só é opção autônoma quando nenhuma "fallback_for" estiver disponível.
var fallback_for: String
## efeito visual enquanto executa (ex.: "puddle")
var fx: String
var effects_on_start: Array[Dictionary] = []
var effects_on_finish: Array[Dictionary] = []
var pair: bool  ## o par (namorado ou cônjuge) participa junto
var skill: String  ## habilidade que treina enquanto executa (data/skills)
## Idades que podem fazer; vazio = todas (menos bebês).
var ages: Array[String] = []
var weather: String  ## só com "rain", "snow" ou "warm"; "" = sempre
var chore: float  ## vale essa pontuação mesmo sem anunciar necessidade (limpar)
## Enfeite: não exige lugar de uso livre para colocar o objeto.
var optional_access: bool
var hours: Dictionary  ## {"from", "to"}: só nesse horário, mesmo por ordem
var toggles_light: bool  ## acende ou apaga o objeto ao terminar
var changes_clothes: bool
var outfit: String  ## roupa enquanto faz ("sleep", "swim", "exercise")
var edits_look: bool  ## abre a edição de aparência ao terminar
var price: int  ## cobrado da família ao começar (café, bolo)


static func from_dict(reader: DictReader) -> InteractionDef:
	var def := InteractionDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.target = reader.text("target", "object")
	for slot: Variant in reader.list("slots"):
		def.slots.append(str(slot))
	def.anim = StringName(reader.text("anim", "idle"))
	def.asleep = reader.flag("asleep")
	def.price = reader.integer("price")
	def.optional_access = reader.flag("optional_access")
	def.hours = reader.dict("hours")
	def.toggles_light = reader.flag("toggles_light")
	def.changes_clothes = reader.flag("changes_clothes")
	def.outfit = reader.text("outfit")
	def.edits_look = reader.flag("edits_look")
	def.weather = reader.text("weather")
	def.chore = reader.number("chore", 0.0)
	def.autonomous = reader.flag("autonomous", true)
	def.idle = reader.flag("idle")
	def.cancellable = reader.flag("cancellable", true)
	for tag: Variant in reader.list("tags"):
		def.tags.append(str(tag))
	def.per_minute = _numbers_by_id(reader, "per_minute")
	def.advertisements = _numbers_by_id(reader, "advertisements")
	def.until_full = reader.text("until_full")
	def.delay_minutes = reader.integer("delay_minutes")
	def.max_minutes = reader.integer("max_minutes", 0, true)
	def.min_minutes = reader.integer("min_minutes", def.max_minutes)
	for entry: Variant in reader.list("hour_multipliers"):
		if entry is Dictionary:
			def.hour_multipliers.append(entry)
	def.wake = reader.dict("wake")
	def.require_below = reader.dict("require_below")
	def.auto_above = reader.dict("auto_above")
	def.seat_search = reader.dict("seat_search")
	def.auto_hours = reader.dict("auto_hours")
	def.prepare_needs = reader.dict("prepare_needs")
	def.sleep_through = reader.dict("sleep_through")
	def.fallback_for = reader.text("fallback_for")
	def.fx = reader.text("fx")
	def.skill = reader.text("skill")
	def.pair = reader.flag("pair")
	for age: Variant in reader.list("ages"):
		def.ages.append(str(age))
	for entry: Variant in reader.list("effects_on_start"):
		if entry is Dictionary:
			def.effects_on_start.append(entry)
	for entry: Variant in reader.list("effects_on_finish"):
		if entry is Dictionary:
			def.effects_on_finish.append(entry)
	if not def.target in ["object", "floor", "self", "resident", "baby", "pet", "food"]:
		reader.fail("'target' deve ser object, floor, self, resident, baby, pet ou food")
	if def.target == "object" and def.slots.is_empty():
		reader.fail("interação com objeto precisa de 'slots'")
	if def.min_minutes > def.max_minutes:
		reader.fail("'min_minutes' maior que 'max_minutes'")
	return def


## Peso por hora do dia (ex.: dormir vale mais à noite). Faixas podem virar a meia-noite.
func hour_multiplier(hour: int) -> float:
	for entry: Dictionary in hour_multipliers:
		var from: int = int(entry.get("from", 0))
		var to: int = int(entry.get("to", 24))
		if in_hours(hour, from, to):
			return float(entry.get("mult", 1.0))
	return 1.0


## A hora está na faixa [from, to)? A faixa pode virar a meia-noite.
static func in_hours(hour: int, from: int, to: int) -> bool:
	return hour >= from and hour < to if from <= to else hour >= from or hour < to


static func _numbers_by_id(reader: DictReader, key: String) -> Dictionary[String, float]:
	var result: Dictionary[String, float] = {}
	var raw: Dictionary = reader.dict(key)
	for id_value: Variant in raw:
		var value: Variant = raw[id_value]
		if value is float or value is int:
			result[str(id_value)] = float(value)
		else:
			reader.fail("'%s.%s' deve ser número" % [key, id_value])
	return result
