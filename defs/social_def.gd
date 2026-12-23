class_name SocialDef
extends RefCounted
## Uma interação social (data/social/*.json). Cada uma também vira uma
## InteractionDef com alvo "resident", para a fila e o save funcionarem igual.

var id: String
var display_name: String
var friendship: float
var romance: float
var social: float  ## total de Social que os dois ganham
var fun: float
var chance: float  ## 0..1, antes da amizade
var romantic: bool  ## só adultos sem parentesco
var friendly: bool  ## o morador faz sozinho
var icon: String  ## ícone do balão
var weight: float  ## peso na escolha autônoma
var requires: Dictionary  ## friendship_at_least, friendship_below, romance_at_least, bond, bonds, skill, target_emotion, radio
var bond_result: String  ## "dating" ou "married" quando aceito
var price: int  ## presente: cobrado da família


static func from_dict(reader: DictReader) -> SocialDef:
	var def := SocialDef.new()
	def.id = reader.text("id", "", true)
	def.display_name = reader.text("display_name", "", true)
	def.friendship = reader.number("friendship")
	def.romance = reader.number("romance")
	def.social = reader.number("social")
	def.fun = reader.number("fun")
	def.chance = reader.number("chance", 1.0, true)
	def.romantic = reader.flag("romantic")
	def.friendly = reader.flag("friendly", true)
	def.icon = reader.text("icon", "chat")
	def.weight = reader.number("weight", 1.0)
	def.requires = reader.dict("requires")
	def.bond_result = reader.text("bond_result")
	def.price = reader.integer("price")
	return def
