class_name TraitDef
extends RefCounted
## Traço de personalidade ou aspiração (data/traits, data/aspirations).
## Só números: o que cada um muda é lido por TraitRules.

var id: String
var display_name: String
var description: String
var conflicts: Array[String] = []
var decay: Dictionary  ## necessidade -> multiplicador do decaimento
var ads: Dictionary  ## interação -> multiplicador do anúncio (vontade de fazer)
var acceptance: float  ## soma à chance quando este morador é quem tenta
var stranger_acceptance: float  ## soma à chance de aceitar quem ainda não conhece
var chance: Dictionary  ## conversa -> soma à chance
var friendship: Dictionary  ## conversa -> multiplicador de amizade
var romance: float = 1.0
var social_weight: Dictionary  ## conversa -> peso na escolha autônoma
var no_buffs: Array[String] = []
var flirts: bool
var quarrels: bool
var xp: Dictionary  ## habilidade -> multiplicador do ganho
var goals: Array[Dictionary] = []  ## metas (só aspirações)
var reward_object: String  ## objeto exclusivo liberado ao realizar a aspiração
var gain: Dictionary  ## necessidade -> multiplicador dos ganhos, onde `gain_where` valer
var gain_where: String  ## "home" (dentro de casa) ou "outdoor" (ao ar livre)
var decay_when: Dictionary  ## {"from", "to", "factors": {necessidade: multiplicador}}
var chore: float = 1.0  ## multiplica a vontade de arrumar
var extra_wants: int


static func from_dict(reader: DictReader) -> TraitDef:
	var def := TraitDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.description = reader.text("description", "", true)
	for entry: Variant in reader.list("conflicts"):
		def.conflicts.append(str(entry))
	def.decay = reader.dict("decay")
	def.ads = reader.dict("ads")
	def.acceptance = reader.number("acceptance")
	def.stranger_acceptance = reader.number("stranger_acceptance")
	def.chance = reader.dict("chance")
	def.friendship = reader.dict("friendship")
	def.romance = reader.number("romance", 1.0)
	def.social_weight = reader.dict("social_weight")
	for entry: Variant in reader.list("no_buffs"):
		def.no_buffs.append(str(entry))
	def.flirts = reader.flag("flirts")
	def.quarrels = reader.flag("quarrels")
	def.xp = reader.dict("xp")
	def.reward_object = reader.text("reward_object")
	def.gain = reader.dict("gain")
	def.gain_where = reader.text("gain_where")
	def.decay_when = reader.dict("decay_when")
	def.chore = reader.number("chore", 1.0)
	def.extra_wants = reader.integer("extra_wants")
	for goal: Variant in reader.list("goals"):
		if goal is Dictionary:
			def.goals.append(goal)
	return def
