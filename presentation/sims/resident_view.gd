class_name ResidentView
extends Node3D
## Reflete um ResidentState: anda pelo caminho do último minuto (interpolado),
## faz a pose da ação e mostra coração de seleção, "Zz", nuvem e poça.

const HEART_GOOD := Color("#81b29a")
const HEART_MID := Color("#f2c14e")
const HEART_BAD := Color("#c8553d")
const TURN_SPEED := 12.0
const MAX_ANIMATION_SPEED := 3.5  ## no ultra, mais que isso vira tremedeira

var uid: int
var rig: CharacterRig
## No modo foto a vista congela: a simulação não muda, só a pose.
var photo: bool = false
var _occasion: String = "daily"
var _look: String = ""  ## aparência desenhada (para refazer só quando muda)
## Grade do lote atual, para saber o andar (a cena preenche).
var grid: LotGrid

var _heart := Node3D.new()
var _heart_fill := Sprite3D.new()
var _sleep_label := Label3D.new()
var _cloud := Node3D.new()
var _puddle: MeshInstance3D
var _balloon := Sprite3D.new()
var _speech := Label3D.new()
var _time: float = 0.0
var _shadow: MeshInstance3D
var _steam := Node3D.new()
var _spoken: int = 0  ## última fala que já teve som
var _thought: String = ""
var _thought_until: int = 0
var _next_thought: int = 0
var _baby: Node3D
var _basket: Node3D
var _cry := Label3D.new()
var _cake: Node3D
var _warm: Array[Node3D] = []
var _umbrella: Node3D
var _love := Label3D.new()


func _init(state: ResidentState, age_scale: float = 1.0) -> void:
	uid = state.uid
	name = "resident_%d" % uid
	rig = CharacterRig.new(state.appearance)
	rig.set_age_scale(age_scale)
	_build_balloon()
	add_child(rig)
	_shadow = ContactShadow.create(Vector2(0.75, 0.75), 0.02)
	add_child(_shadow)
	_build_heart()
	_sleep_label.text = "Zz"
	_sleep_label.font_size = 72
	_sleep_label.outline_size = 16
	_sleep_label.pixel_size = 0.005
	_sleep_label.modulate = Color("#fff4e2")
	_sleep_label.outline_modulate = Color("#4a342e")
	_sleep_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sleep_label.no_depth_test = true
	add_child(_sleep_label)
	for i: int in 5:
		var puff := ShapeFactory.instance(ShapeFactory.sphere(0.1 + 0.02 * (i % 3)), Color(0.55, 0.62, 0.35, 0.75),
				Vector3(cos(i * 1.26) * 0.22, 0.06 * (i % 2), sin(i * 1.26) * 0.22))
		_cloud.add_child(puff)
	add_child(_cloud)
	_puddle = ShapeFactory.instance(ShapeFactory.cylinder(0.42, 0.42, 0.012), Color(0.95, 0.85, 0.3, 0.8), Vector3(0, 0.02, 0))
	add_child(_puddle)
	for i: int in 3:
		_steam.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.07), Color(1, 1, 1, 0.55), Vector3.ZERO))
	_steam.visible = false
	add_child(_steam)
	_setup_label(_cry, "Buáá!", 64, Color("#c8553d"))
	_setup_label(_love, "♥ ♥ ♥", 120, Color("#e2668a"))
	position = Vector3(state.position.x, 0, state.position.y)
	rotation.y = 0.0
	rig.rotation.y = state.facing


## `alpha` = fração do minuto em curso; `speed` = minutos de jogo por segundo.
func sync(state: ResidentState, content: ContentLibrary, alpha: float, speed: float, delta: float, selected: bool) -> void:
	if photo:
		return
	var creator: Dictionary = content.configs.get("config.creator", {})
	var ages: Dictionary = creator.get("age_scale", {})
	rig.set_age(state.age, float(ages.get(state.age, 1.0)), state.pregnant_until > 0)
	_dress(state, content)
	var action: SimAction = state.current()
	var def: InteractionDef = null
	if action != null:
		def = content.interactions[action.interaction_id]
	var animation: StringName = &"idle"
	var at: Vector2 = state.position
	var walking: Variant = null
	var height: float = 0.0
	var facing: float = state.facing
	var performing: bool = false
	if _length(state.trail) > 0.01:
		animation = &"walk"
		var step: Array = _along(state.trail, alpha)
		walking = step[0]
		facing = step[1]
	elif action != null and action.phase == SimAction.Phase.PERFORMING:
		performing = true
		animation = action.anim
		at = action.pose_position
		facing = action.pose_facing
		if animation in [&"sit", &"eat"]:
			rig.seat_height = action.pose_height
		elif animation == &"sleep":
			rig.bed_height = action.pose_height
		else:
			height = action.pose_height
	position = _world(at, height) if walking == null else walking as Vector3
	_shadow.visible = height < 0.2 and not animation in [&"sleep", &"sit", &"eat"]
	rig.speed_scale = minf(speed, MAX_ANIMATION_SPEED)
	if rig.animation != animation:
		# Pausado não há transição: troca direto.
		rig.play(animation, speed == 0.0)
	var weight: float = 1.0 if speed == 0.0 else 1.0 - exp(-TURN_SPEED * delta)
	rig.rotation.y = lerp_angle(rig.rotation.y, facing, weight)
	_time += delta * minf(speed, MAX_ANIMATION_SPEED)
	_update_marks(state, content, def if performing else null, animation, selected)
	_update_balloon(state, content, performing)
	_update_life(state, content, performing and def.pair)


## Troca de roupa conforme a ocasião (e quando a aparência é editada).
func _dress(state: ResidentState, content: ContentLibrary) -> void:
	_occasion = Occasion.current(SimWorld.sim, state)
	var look: CharacterAppearance = Occasion.look(content, state, _occasion)
	var key: String = var_to_str(look.to_dict())
	if key == _look:
		return
	_look = key
	_warm.clear()  # gorro e cachecol estavam presos no corpo antigo
	rig.set_appearance(look)


func _setup_label(label: Label3D, text: String, size: int, color: Color) -> void:
	label.text = text
	label.font_size = size
	label.outline_size = 18
	label.pixel_size = 0.005
	label.modulate = color
	label.outline_modulate = Color("#fff4e2")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.visible = false
	add_child(label)


## Bebê, bolo de aniversário e o momento a dois (só corações).
func _update_life(state: ResidentState, content: ContentLibrary, private_moment: bool) -> void:
	var is_baby: bool = state.age == "baby"
	rig.visible = not is_baby and not private_moment
	if private_moment:
		_sleep_label.visible = false
	_love.visible = private_moment
	_love.position = Vector3(0, 1.3 + sin(_time * 3.0) * 0.12, 0)
	if is_baby and _baby == null:
		_build_baby(state.appearance)
	if _baby != null:
		_baby.visible = is_baby
	var life: Dictionary = content.configs.get("config.lifecycle", {})
	var cry_below: float = float((life.get("baby", {}) as Dictionary).get("cry_below", 30))
	var crying: bool = is_baby and ["need.hunger", "need.hygiene", "need.social"].any(
			func(id: String) -> bool: return state.needs[id] < cry_below)
	_cry.visible = crying
	_cry.position = Vector3(0, 1.6 + absf(sin(_time * 5.0)) * 0.08, 0)


## Gorro e cachecol no frio; guarda-chuva na chuva.
func set_weather_gear(cold: bool, rain: bool) -> void:
	cold = cold and rig.animation != &"sleep" and (_baby == null or not _baby.visible)
	if cold and (_warm.is_empty() or not is_instance_valid(_warm[0])):
		_warm = _build_warm()
	for piece: Node3D in _warm:
		if is_instance_valid(piece):
			piece.visible = cold
	rain = rain and not rig.animation in [&"sleep", &"jump"]
	if rain and _umbrella == null:
		_umbrella = Node3D.new()
		var color := Color.from_hsv(fposmod(uid * 0.37, 1.0), 0.55, 0.9)
		_umbrella.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.015, 0.015, 0.9), Color("#4a342e"), Vector3(0, -0.4, 0)))
		_umbrella.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.03, 0.46, 0.2), color, Vector3(0, 0.1, 0)))
		_umbrella.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.035), Color("#fff4e2"), Vector3(0, 0.24, 0)))
		add_child(_umbrella)
	if _umbrella != null:
		_umbrella.visible = rain
		_umbrella.position = Vector3(0.14, 1.98 * rig.scale.y, 0)


func _build_warm() -> Array[Node3D]:
	var color := Color.from_hsv(fposmod(uid * 0.61, 1.0), 0.6, 0.8)
	var head: Node3D = rig.joint(&"head")
	var neck: Node3D = rig.joint(&"neck")
	var beanie := Node3D.new()
	var r: float = CharacterRig.HEAD_RADIUS
	var dome := ShapeFactory.instance(ShapeFactory.sphere(r + 0.035, r * 1.5), color, Vector3(0, r * 0.62, -0.02))
	beanie.add_child(dome)
	beanie.add_child(ShapeFactory.instance(ShapeFactory.cylinder(r + 0.035, r + 0.035, 0.07), color.darkened(0.2), Vector3(0, r * 0.55, -0.02)))
	beanie.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.065), Color("#fff4e2"), Vector3(0, r * 1.45, -0.02)))
	head.add_child(beanie)
	var scarf := Node3D.new()
	scarf.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.13, 0.15, 0.09), color, Vector3(0, 0.02, 0)))
	scarf.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.09, 0.26, 0.04), 0.015), color, Vector3(0.06, -0.12, 0.13)))
	neck.add_child(scarf)
	return [beanie, scarf]


## Chamado pela cena: onde o bebê está deitado e se há berço.
func place_baby(in_crib: bool, facing: float) -> void:
	if _baby == null:
		return
	_basket.visible = not in_crib
	_baby.position.y = 0.45 if in_crib else 0.0
	_baby.rotation.y = facing


## Bolinho com vela na frente de quem faz aniversário.
func show_cake(on: bool) -> void:
	if on and _cake == null:
		_cake = Node3D.new()
		_cake.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.05, 0.14, 0.55), Color("#a87a52"), Vector3(0, 0.27, 0)))
		_cake.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.24, 0.24, 0.14), Color("#f4a6b8"), Vector3(0, 0.62, 0)))
		_cake.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.25, 0.25, 0.04), Color("#fff4e2"), Vector3(0, 0.71, 0)))
		_cake.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.018, 0.018, 0.14), Color("#8ecae6"), Vector3(0, 0.8, 0)))
		_cake.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.035, 0.08), Color("#ffd23c"), Vector3(0, 0.9, 0)))
		add_child(_cake)
	if _cake != null:
		_cake.visible = on
		_cake.position = Vector3(sin(rig.rotation.y), 0, cos(rig.rotation.y)) * 0.55


func _build_baby(look: CharacterAppearance) -> void:
	_baby = Node3D.new()
	add_child(_baby)
	_basket = Node3D.new()
	_basket.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.52, 0.2, 0.78), 0.09), Color("#c99a6b"), Vector3(0, 0.1, 0)))
	_basket.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.44, 0.04, 0.7), 0.02), Color("#fff4e2"), Vector3(0, 0.21, 0)))
	_baby.add_child(_basket)
	var blanket := ShapeFactory.instance(ShapeFactory.capsule(0.14, 0.48), look.top_color, Vector3(0, 0.3, 0.1))
	blanket.rotation.x = PI * 0.5
	_baby.add_child(blanket)
	_baby.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.13), look.skin_color, Vector3(0, 0.34, -0.22)))
	_baby.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.06, 0.07), look.hair_color, Vector3(0, 0.45, -0.25)))
	for side: int in [-1, 1]:
		_baby.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.018), look.eye_color, Vector3(side * 0.045, 0.46, -0.17)))
	_baby.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.014), Color("#c4565f"), Vector3(0, 0.45, -0.115)))


## Caixa (mundo) para o clique.
func click_box() -> AABB:
	if _baby != null and _baby.visible:
		return AABB(position + Vector3(-0.35, 0.2, -0.45), Vector3(0.7, 0.7, 0.9))
	if rig.animation == &"sleep":
		return AABB(position + Vector3(-0.55, rig.bed_height - 0.05, -0.9), Vector3(1.1, 0.55, 1.8))
	return AABB(position + Vector3(-0.32, 0.0, -0.32), Vector3(0.64, 1.75, 0.64))


func _update_marks(state: ResidentState, content: ContentLibrary, def: InteractionDef, animation: StringName, selected: bool) -> void:
	var head: float = 2.05 * rig.scale.y
	if animation == &"sleep":
		head = rig.bed_height + 0.95
	elif animation in [&"sit", &"eat"]:
		head = 1.85
	if state.age == "baby":
		head = 1.15
	_heart.visible = selected
	_heart.position = Vector3(0, head + 0.03 + sin(_time * 3.0) * 0.04, 0)
	_heart_fill.modulate = Color(_heart_color(state, content), 0.72)
	_sleep_label.visible = animation == &"sleep"
	_sleep_label.position = Vector3(0.35, head - 0.25 + sin(_time * 2.0) * 0.06, 0)
	var stinky: bool = false
	for id: String in content.needs:
		stinky = stinky or (content.needs[id].zero_flag == "stinky" and state.needs[id] <= content.needs[id].min_value)
	_cloud.visible = stinky
	_cloud.position = Vector3(0, head - 0.25, 0)
	_cloud.rotation.y = -_time
	_puddle.visible = def != null and def.fx == "puddle"
	# Fumacinha da comida no fogão, à frente de quem cozinha.
	_steam.visible = def != null and def.fx == "steam"
	if _steam.visible:
		var front := Vector3(sin(state.facing), 0, cos(state.facing)) * 0.65
		for i: int in _steam.get_child_count():
			var rise: float = fposmod(_time * 0.5 + i / 3.0, 1.0)
			var puff := _steam.get_child(i) as MeshInstance3D
			puff.position = front + Vector3(sin(_time * 2.0 + i * 2.1) * 0.08, 1.1 + rise * 0.8, 0)
			puff.scale = Vector3.ONE * (0.5 + rise)
	var emotions: Dictionary = (content.configs.get("config.mood", {}) as Dictionary).get("emotions", {})
	var mood: Dictionary = emotions.get(state.emotion, {})
	var face: Dictionary = (mood.get("face", {}) as Dictionary).duplicate()
	face["slouch"] = mood.get("slouch", 0.0)
	rig.set_expression(face if animation != &"sleep" else {"mouth": "own", "eye_open": 0.12})


func _build_balloon() -> void:
	_balloon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_balloon.pixel_size = 0.0062
	_balloon.no_depth_test = true
	_balloon.shaded = false
	_balloon.render_priority = 4
	_balloon.visible = false
	add_child(_balloon)
	_speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_speech.pixel_size = 0.0045
	_speech.font_size = 44
	_speech.outline_size = 14
	_speech.modulate = Color("#4a342e")
	_speech.outline_modulate = Color("#fff4e2")
	_speech.no_depth_test = true
	_speech.render_priority = 5
	_speech.outline_render_priority = 4
	_speech.visible = false
	add_child(_speech)


## Quem fala alterna a cada 2 minutos; no fim, quem ouviu mostra o que achou.
func _update_balloon(state: ResidentState, content: ContentLibrary, performing: bool) -> void:
	var action: SimAction = state.current()
	_balloon.visible = false
	_speech.visible = false
	if not performing or action == null or action.topic.is_empty() or not content.socials.has(action.topic):
		_think(state, content, action)
		return
	var social: SocialDef = content.socials[action.topic]
	var listener: bool = action.interaction_id == ActionRunner.REPLY
	var closing: bool = action.elapsed >= action.duration - 3
	@warning_ignore("integer_division")
	var turn: int = action.elapsed / 2
	var speaking: bool = (turn % 2 == 1) == listener
	var icon: String = social.icon
	if closing:
		speaking = listener
		icon = ("heart" if social.romantic else "smile") if action.outcome > 0 else "storm"
	if not speaking:
		return
	var head: float = 2.05 * rig.scale.y + 0.74
	_balloon.texture = IconFactory.balloon(icon)
	_balloon.position = Vector3(0, head + sin(_time * 4.0) * 0.03, 0)
	_balloon.visible = true
	if not closing:
		_speech.text = lumes(content, mini(uid, action.uid) * 31 + turn * 7 + uid)
		_speech.position = Vector3(0, head + 0.62, 0)
		_speech.visible = true
		var key: int = action.uid * 1000 + turn
		if key != _spoken:
			_spoken = key
			AudioManager.speak(state, _speech.text)


## Balão de pensamento: um por vez, por alguns segundos, com pausa entre eles.
## Mostra a necessidade que aperta, o desejo atual ou o que a emoção pede.
func _think(state: ResidentState, content: ContentLibrary, action: SimAction) -> void:
	if not state.visit.is_empty() or state.age == "baby" or (action != null and action.anim == &"sleep"):
		return
	var mood: Dictionary = content.configs.get("config.mood", {})
	var now: int = Time.get_ticks_msec()
	var minute: int = SimWorld.sim.minute
	if now >= _thought_until and minute >= _next_thought:
		var icon: String = thought_icon(state, content, minute)
		if icon.is_empty():
			return
		_thought = icon
		_thought_until = now + int(float(mood.get("thought_seconds", 4.0)) * 1000.0)
		_next_thought = minute + int(mood.get("thought_interval_minutes", 30))
	if now >= _thought_until or _thought.is_empty():
		return
	_balloon.texture = IconFactory.balloon(_thought)
	_balloon.position = Vector3(0, 2.05 * rig.scale.y + 0.74, 0)
	_balloon.visible = true


## "" se não há nada em que pensar agora.
static func thought_icon(state: ResidentState, content: ContentLibrary, minute: int) -> String:
	var limit: float = float((content.configs.get("config.mood", {}) as Dictionary).get("thought_below", 30))
	var worst: String = ""
	for id: String in state.needs:
		if state.needs[id] < limit and (worst.is_empty() or state.needs[id] < state.needs[worst]):
			worst = id
	if not worst.is_empty():
		return worst
	@warning_ignore("integer_division")
	var turn: int = (minute / 30 + state.uid) % 3
	if turn == 0 and not state.wants.is_empty():
		return "star"
	if turn == 1:
		return str({"in_love": "heart", "sad": "storm", "happy": "smile", "tense": "storm", "energized": "laugh",
				"embarrassed": "whisper", "tired": "need.energy"}.get(state.emotion, ""))
	return ""


## Uma frase curta no idioma inventado (sempre a mesma para a mesma chave).
static func lumes(content: ContentLibrary, key: int) -> String:
	var settings: Dictionary = content.configs.get("config.social", {})
	var syllables: Array = settings.get("syllables", ["la"])
	var random := RandomNumberGenerator.new()
	random.seed = key
	var words: Array[String] = []
	for word: int in random.randi_range(1, 2):
		var text: String = ""
		for part: int in random.randi_range(2, 3):
			text += str(syllables[random.randi_range(0, syllables.size() - 1)])
		words.append(text)
	var sentence: String = " ".join(words)
	return sentence.left(1).to_upper() + sentence.substr(1) \
			+ ["!", "?", "...", "!"][random.randi_range(0, 3)]


## Verde → amarelo → vermelho conforme o humor.
func _heart_color(state: ResidentState, content: ContentLibrary) -> Color:
	var mood: Dictionary = content.configs.get("config.mood", {})
	var emotions: Dictionary = mood.get("emotions", {})
	var tone: String = str((emotions.get(state.emotion, {}) as Dictionary).get("tone", "neutral"))
	var value: float = BuffSystem.average_need(state) / 100.0
	if tone == "bad":
		value = minf(value, 0.4)
	if value >= 0.5:
		return HEART_MID.lerp(HEART_GOOD, clampf((value - 0.5) * 4.0, 0.0, 1.0))
	return HEART_BAD.lerp(HEART_MID, clampf((value - 0.2) * 3.3, 0.0, 1.0))


## Coração desenhado por código, sempre virado para a câmera (contorno + miolo colorido).
func _build_heart() -> void:
	var outline := Sprite3D.new()
	outline.texture = _heart_texture(1.0)
	outline.modulate = Color(UiTheme.COCOA, 0.55)
	outline.render_priority = 0
	_heart_fill.texture = _heart_texture(0.78)
	_heart_fill.render_priority = 1
	for sprite: Sprite3D in [outline, _heart_fill]:
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.pixel_size = 0.0025
		sprite.no_depth_test = true
		sprite.shaded = false
		_heart.add_child(sprite)
	add_child(_heart)


## Imagem branca com a forma x² + (y − √|x|)² ≤ raio².
static func _heart_texture(scale_factor: float) -> ImageTexture:
	var size: int = 64
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for px: int in size:
		for py: int in size:
			var covered: int = 0
			for sample: int in 4:
				var x: float = ((px + 0.25 + 0.5 * (sample % 2)) / size * 2.0 - 1.0) * 1.25 / scale_factor
				@warning_ignore("integer_division")
				var y: float = (1.0 - (py + 0.25 + 0.5 * (sample / 2)) / size * 2.0) * 1.25 / scale_factor + 0.12
				var k: float = y - sqrt(absf(x)) * 0.72
				if x * x + k * k <= 1.0:
					covered += 1
			image.set_pixel(px, py, Color(1, 1, 1, covered / 4.0))
	return ImageTexture.create_from_image(image)


func _world(at: Vector2, height: float) -> Vector3:
	var point := Vector3(at.x, height, at.y)
	return point if grid == null else grid.flat_to_view(point)


const STAIR_LENGTH := 4.0


## Trecho do caminho; a escada conta como o seu comprimento, não o salto na grade.
func _piece(a: Vector2, b: Vector2) -> float:
	if grid != null and grid.level_of_point(a) != grid.level_of_point(b):
		return STAIR_LENGTH
	return a.distance_to(b)


func _length(trail: PackedVector2Array) -> float:
	var total: float = 0.0
	for i: int in trail.size() - 1:
		total += _piece(trail[i], trail[i + 1])
	return total


## [posição, direção] na fração `alpha` do caminho.
func _along(trail: PackedVector2Array, alpha: float) -> Array:
	var remaining: float = _length(trail) * clampf(alpha, 0.0, 1.0)
	var facing: float = 0.0
	for i: int in trail.size() - 1:
		var piece: float = _piece(trail[i], trail[i + 1])
		if piece <= 0.001:
			continue
		var from: Vector3 = _world(trail[i], 0.0)
		var to: Vector3 = _world(trail[i + 1], 0.0)
		facing = atan2(to.x - from.x, to.z - from.z)
		if remaining <= piece:
			return [from.lerp(to, remaining / piece), facing]
		remaining -= piece
	return [_world(trail[trail.size() - 1], 0.0), facing]


## Entra e sai da foto: esconde marcas e balões; ao sair a vista volta sozinha.
func set_photo(on: bool) -> void:
	photo = on
	rig.speed_scale = 0.0
	if on:
		for mark: Node3D in [_heart, _sleep_label, _balloon, _speech, _cloud, _cry, _love, _steam]:
			mark.visible = false


func strike_pose(pose: StringName, face: Dictionary) -> void:
	rig.speed_scale = 1.0
	rig.set_expression(face)
	rig.play(pose, true)


## Vira o corpo (graus em torno de Y; 0 = +Z).
func turn_to(radians: float) -> void:
	rig.rotation.y = radians

