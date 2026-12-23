class_name CharacterAppearance
extends RefCounted
## Aparência de um personagem (dados puros; usada pelo criador e pelo save).

const HAIR_STYLES: Array[String] = ["short", "long", "bun", "curly", "bald", "ponytail", "bob",
		"pigtails", "afro", "braid", "spiky", "pixie", "long_bob", "wavy", "curly_long", "double_bun",
		"low_bun", "box_braids", "dreads", "mohawk", "undercut", "quiff", "bangs", "high_pony"]
const TOPS: Array[String] = ["tshirt", "sweater", "tank", "shirt", "hoodie", "jacket", "stripes", "dress",
		"cropped", "sweatshirt", "striped_sweater", "blazer", "sport_tank", "floral_shirt", "pajama", "swimsuit"]
const BOTTOMS: Array[String] = ["pants", "jeans", "shorts", "skirt", "long_skirt", "leggings",
		"overalls", "bermuda", "cargo", "mini_skirt", "swim_briefs"]
const SHOES: Array[String] = ["sneakers", "boots", "sandals", "formal", "high_sneakers", "flats", "slippers", "barefoot"]
const ACCESSORIES: Array[String] = ["none", "glasses", "sunglasses", "bow", "flower", "hat", "cap", "earrings",
		"headphones", "headband", "scarf", "backpack", "watch", "bandana", "beanie", "flower_crown"]
const SKIN_MARKS: Array[String] = ["none", "freckles", "vitiligo", "beauty_mark"]
## Ajustes finos de rosto e corpo, de -1 a 1 (0 = o padrão).
const SLIDERS: Array[String] = ["head", "chin", "eye_size", "eye_distance", "eye_height", "brows",
		"nose_size", "mouth_width", "mouth_height", "ears", "shoulders", "hips"]
## Ocasiões com roupa própria; "daily" são os campos principais.
const OCCASIONS: Array[String] = ["daily", "work", "sleep", "exercise", "party", "swim"]
const OUTFIT_COLORS: Array[String] = ["top_color", "bottom_color", "shoe_color"]
const FACE_OPTIONS := 4  ## formatos de olhos, nariz e boca
const HEIGHT_RANGE := Vector2(0.6, 1.2)
const WIDTH_RANGE := Vector2(0.75, 1.4)

var skin_color := Color("#d9a07a")
var hair_color := Color("#4a2f22")
var top_color := Color("#e2665a")
var bottom_color := Color("#3f5f8a")
var shoe_color := Color("#33302e")
var eye_color := Color("#2b2320")
var hair_style: String = "short"
var top: String = "tshirt"
var bottom: String = "pants"
var shoes: String = "sneakers"
var accessory: String = "none"
var eyes: int = 0
var nose: int = 0
var mouth: int = 0
var height: float = 1.0  ## 1.0 = adulto de ~1,70 m
var width: float = 1.0
var streaks: bool = false  ## mechas numa segunda cor
var hair_color2 := Color("#d65f8e")
var skin_mark: String = "none"
var sliders: Dictionary[String, float] = {}
## ocasião -> {"top", "bottom", "shoes", "top_color", "bottom_color", "shoe_color"}
var outfits: Dictionary = {}


func slider(key: String) -> float:
	return sliders.get(key, 0.0)


## Cópia vestida para a ocasião: a roupa escolhida ou, na falta, a `fallback`.
func dressed(occasion: String, fallback: Dictionary = {}) -> CharacterAppearance:
	var copy: CharacterAppearance = CharacterAppearance.from_dict(to_dict())
	if occasion == "daily":
		return copy
	var spec: Dictionary = outfits.get(occasion, fallback)
	copy._wear(spec)
	return copy


func _wear(spec: Dictionary) -> void:
	top = _option(spec, "top", TOPS, top)
	bottom = _option(spec, "bottom", BOTTOMS, bottom)
	shoes = _option(spec, "shoes", SHOES, shoes)
	top_color = _color(spec, "top_color", top_color)
	bottom_color = _color(spec, "bottom_color", bottom_color)
	shoe_color = _color(spec, "shoe_color", shoe_color)


func to_dict() -> Dictionary:
	var data: Dictionary = {
		"skin_color": skin_color.to_html(false), "hair_color": hair_color.to_html(false),
		"top_color": top_color.to_html(false), "bottom_color": bottom_color.to_html(false),
		"shoe_color": shoe_color.to_html(false), "eye_color": eye_color.to_html(false),
		"hair_style": hair_style, "top": top, "bottom": bottom, "shoes": shoes, "accessory": accessory,
		"eyes": eyes, "nose": nose, "mouth": mouth, "height": height, "width": width,
	}
	# Só o que foi mudado: saves antigos continuam iguais ao serem gravados de novo.
	if streaks:
		data["streaks"] = true
		data["hair_color2"] = hair_color2.to_html(false)
	if skin_mark != "none":
		data["skin_mark"] = skin_mark
	if not sliders.is_empty():
		data["sliders"] = sliders.duplicate()
	if not outfits.is_empty():
		data["outfits"] = outfits.duplicate(true)
	return data


## Valores ausentes ou inválidos ficam no padrão.
static func from_dict(data: Dictionary) -> CharacterAppearance:
	var a := CharacterAppearance.new()
	a.skin_color = _color(data, "skin_color", a.skin_color)
	a.hair_color = _color(data, "hair_color", a.hair_color)
	a.top_color = _color(data, "top_color", a.top_color)
	a.bottom_color = _color(data, "bottom_color", a.bottom_color)
	a.shoe_color = _color(data, "shoe_color", a.shoe_color)
	a.eye_color = _color(data, "eye_color", a.eye_color)
	# Saves antigos tinham um só campo "outfit".
	match str(data.get("outfit", "")):
		"sweater":
			a.top = "sweater"
		"shorts":
			a.bottom = "shorts"
		"dress":
			a.top = "dress"
	a.hair_style = _option(data, "hair_style", HAIR_STYLES, a.hair_style)
	a.top = _option(data, "top", TOPS, a.top)
	a.bottom = _option(data, "bottom", BOTTOMS, a.bottom)
	a.shoes = _option(data, "shoes", SHOES, a.shoes)
	a.accessory = _option(data, "accessory", ACCESSORIES, a.accessory)
	a.eyes = clampi(int(data.get("eyes", 0)), 0, FACE_OPTIONS - 1)
	a.nose = clampi(int(data.get("nose", 0)), 0, FACE_OPTIONS - 1)
	a.mouth = clampi(int(data.get("mouth", 0)), 0, FACE_OPTIONS - 1)
	a.height = WorldSim.exact(clampf(float(data.get("height", 1.0)), HEIGHT_RANGE.x, HEIGHT_RANGE.y))
	a.width = WorldSim.exact(clampf(float(data.get("width", 1.0)), WIDTH_RANGE.x, WIDTH_RANGE.y))
	a.streaks = bool(data.get("streaks", false))
	a.hair_color2 = _color(data, "hair_color2", a.hair_color2)
	a.skin_mark = _option(data, "skin_mark", SKIN_MARKS, "none")
	var saved: Variant = data.get("sliders", {})
	if saved is Dictionary:
		for key: String in SLIDERS:
			var value: float = WorldSim.exact(clampf(float((saved as Dictionary).get(key, 0.0)), -1.0, 1.0))
			if value != 0.0:
				a.sliders[key] = value
	var wardrobe: Variant = data.get("outfits", {})
	if wardrobe is Dictionary:
		for occasion: String in OCCASIONS:
			var spec: Variant = (wardrobe as Dictionary).get(occasion)
			if occasion != "daily" and spec is Dictionary:
				a.outfits[occasion] = _clean_outfit(spec as Dictionary)
	return a


static func _clean_outfit(spec: Dictionary) -> Dictionary:
	var clean: Dictionary = {}
	for pair: Array in [["top", TOPS], ["bottom", BOTTOMS], ["shoes", SHOES]]:
		var value: String = str(spec.get(pair[0], ""))
		if value in (pair[1] as Array):
			clean[pair[0]] = value
	for key: String in OUTFIT_COLORS:
		if spec.has(key):
			clean[key] = str(spec[key])
	return clean


static func _option(data: Dictionary, key: String, allowed: Array[String], fallback: String) -> String:
	var value: String = str(data.get(key, fallback))
	return value if value in allowed else fallback


static func _color(data: Dictionary, key: String, fallback: Color) -> Color:
	return Color.from_string(str(data.get(key, "")), fallback)
