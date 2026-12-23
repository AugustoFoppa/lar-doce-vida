extends Node
## Música e efeitos de assets/audio (gerados por tools/gen_audio.py, obra
## própria) e vozes sintetizadas na hora pelo Synth.
## Volumes separados em user://settings.cfg.

const FOLDER := "res://assets/audio/%s.wav"
const DEFAULTS: Dictionary[String, float] = {"music": 0.5, "sfx": 0.8, "voice": 0.7}

## Último som pedido (para os testes).
var last_played: String = ""
var station: String = ""

var _players: Dictionary[String, AudioStreamPlayer] = {}
var _cache: Dictionary[String, AudioStreamWAV] = {}
var _last_time: Dictionary[String, int] = {}
var _parties: Dictionary[int, int] = {}
## Sem dispositivo de som (headless) nada toca: não há quem ouça, e um som
## ainda tocando ao fechar deixava o recurso preso no servidor de áudio.
var _silent: bool = false
var _next_ambient: int = 0
var _next_step: int = 0
var _funds: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_silent = DisplayServer.get_name() == "headless"
	for kind: String in DEFAULTS:
		var player := AudioStreamPlayer.new()
		player.max_polyphony = 8 if kind != "music" else 1
		add_child(player)
		_players[kind] = player
		player.volume_linear = volume(kind)
	get_tree().node_added.connect(_on_node_added)
	EventBus.level_up.connect(func(_uid: int, _skill: String) -> void: play("level_up"))
	EventBus.interaction_started.connect(_on_interaction)
	EventBus.notification_posted.connect(func(_text: String) -> void: play("notify"))
	EventBus.world_loaded.connect(func() -> void:
		_parties.clear()
		_funds = -1)
	SimWorld.sim.visitors.doorbell_rang.connect(func(_uid: int) -> void: play("doorbell"))
	SimWorld.sim.buff_added.connect(func(_uid: int, buff: String) -> void:
		if buff == "buff.in_love":
			play("heart")
		elif buff == "buff.party_joy":
			play("applause"))
	EventBus.game_saved.connect(func(_slot: String) -> void: play("save"))


func _exit_tree() -> void:
	stop_all()
	_cache.clear()


func stop_all() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()
		player.stream = null


## Fecha o jogo depois que o servidor de áudio solta o que estava tocando
## (parar só vale no próximo ciclo de mixagem).
func quit_game() -> void:
	set_process(false)
	stop_all()
	await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit()


func volume(kind: String) -> float:
	return float(Settings.get_value("audio", kind + "_volume", DEFAULTS[kind]))


func set_volume(kind: String, value: float) -> void:
	Settings.set_value("audio", kind + "_volume", value)
	_players[kind].volume_linear = value


func play(id: String) -> void:
	var recipe: Dictionary = (_config().get("sounds", {}) as Dictionary).get(id, {})
	var file: bool = id in (_config().get("files", []) as Array)
	if recipe.is_empty() and not file:
		push_warning("AudioManager: som desconhecido '%s'" % id)
		return
	# Na velocidade ultra os mesmos sons não se atropelam.
	var now: int = Time.get_ticks_msec()
	if now - _last_time.get(id, -100000) < int(float(_config().get("min_interval", 0.25)) * 1000.0):
		return
	_last_time[id] = now
	last_played = id
	if not _cache.has(id):
		_cache[id] = load(FOLDER % id) as AudioStreamWAV if file else Synth.sfx(recipe)
	_start("sfx", _cache[id])


## Música gravada em laço (ou a sintetizada, se não houver arquivo).
func stream_of(name_: String) -> AudioStreamWAV:
	var file: String = str((_config().get("stations", {}) as Dictionary).get(name_, ""))
	if not file.is_empty() and ResourceLoader.exists(FOLDER % file):
		var stream := (load(FOLDER % file) as AudioStreamWAV).duplicate() as AudioStreamWAV
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		return stream
	var data: Dictionary = (_config().get("music", {}) as Dictionary).get(name_, {})
	return null if data.is_empty() else Synth.music(data)


## Uma fala no idioma inventado, com a altura de voz de quem fala.
func speak(who: ResidentState, text: String) -> void:
	var voice: Dictionary = _config().get("voice", {})
	var pitches: Dictionary = voice.get("pitch", {})
	var key: String = who.age
	if not pitches.has(key):
		key = ("elder_" if who.age == "elder" else "adult_") + who.gender
	var pitch: float = float(pitches.get(key, 220)) * (1.0 + (who.uid % 7 - 3) * 0.025)
	last_played = "voice"
	_start("voice", Synth.speech(text, pitch, float(voice.get("syllable", 0.11)), float(voice.get("volume", 0.4))))


func set_station(name_: String) -> void:
	if name_ == station:
		return
	station = name_
	if _silent:
		return
	if not _cache.has("music." + name_):
		_cache["music." + name_] = stream_of(name_)
	_players["music"].stream = _cache["music." + name_]
	_players["music"].play()


func _start(kind: String, stream: AudioStream) -> void:
	var player: AudioStreamPlayer = _players[kind]
	if _silent or player.volume_linear <= 0.0:
		return
	player.stream = stream
	player.play()


func _process(_delta: float) -> void:
	var sim: WorldSim = SimWorld.sim
	var night: bool = sim.hour() >= 20 or sim.hour() < 6
	var next: String = ("night" if night else "day") if GameState.mode == GameState.Mode.LIVE else "menu"
	if GameState.at_title:
		next = "menu"
	else:
		_ambience(sim, night)
	for who: ResidentState in sim.residents.values():
		var action: SimAction = who.current()
		if action != null and action.phase == SimAction.Phase.PERFORMING and who.off_lot.is_empty() \
				and action.interaction_id in (_config().get("party_interactions", []) as Array):
			next = "party"
		if who.party_until > sim.minute and _parties.get(who.uid, 0) != who.party_until:
			_parties[who.uid] = who.party_until
			play("birthday")
	if sim.parties.running():
		next = "party"
	set_station(next)
	# Dinheiro entrando no meio do jogo tilinta.
	if _funds >= 0 and sim.funds > _funds and GameState.mode == GameState.Mode.LIVE:
		play("coin")
	_funds = sim.funds


## Chuva, passarinhos e os passos de quem está selecionado.
func _ambience(sim: WorldSim, night: bool) -> void:
	var now: int = Time.get_ticks_msec()
	if GameClock.speed_index == 0 or GameState.mode != GameState.Mode.LIVE:
		return
	if now >= _next_ambient:
		if sim.climate.sky() == "rain":
			_next_ambient = now + 3000
			play("rain")
		else:
			_next_ambient = now + 25000 + (sim.minute % 17) * 1000
			if not night and sim.climate.sky() == "sunny":
				play("birds")
	var who: ResidentState = sim.residents.get(GameState.selected_uid)
	if who != null and who.off_lot.is_empty() and who.trail.size() > 1 and GameClock.speed_index == 1 and now >= _next_step \
			and who.trail[0].distance_to(who.trail[who.trail.size() - 1]) > 0.05:
		_next_step = now + 430
		play("steps")


func _on_interaction(_uid: int, interaction_id: String) -> void:
	var def: InteractionDef = ContentDB.library.interactions.get(interaction_id)
	if def == null:
		return
	var sounds: Dictionary = _config().get("anim_sounds", {})
	if sounds.has(String(def.anim)):
		play(str(sounds[String(def.anim)]))


## Todo botão do jogo faz um clique.
func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button != null and not button.pressed.is_connected(_click):
		button.pressed.connect(_click)


func _click() -> void:
	play("click")


func _config() -> Dictionary:
	return ContentDB.library.configs.get("config.audio", {})
