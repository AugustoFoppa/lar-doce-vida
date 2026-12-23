extends Node
## Salva e carrega o jogo em JSON (nunca .tres). 8 slots manuais e 1 automático.

const SAVE_VERSION := 2
const AUTOSAVE_SECONDS := 300.0

var store := SaveStore.new()
## Ligado pela cena principal quando há uma partida de verdade em andamento.
var autosave_enabled: bool = false
## Slot do F5/F9.
var current_slot: String = ""
## A cena informa a câmera e a seleção para o save voltar na mesma cena.
var view_provider: Callable
## "view" do último save carregado.
var loaded_view: Dictionary = {}

var _saved_key: String = ""
var _since_auto: float = 0.0


func _ready() -> void:
	GameClock.day_changed.connect(func(_day: int) -> void:
		if autosave_enabled:
			autosave())


## 0 desligado, 1 a cada manhã (e ao sair), 2 também a cada 5 minutos.
func autosave_mode() -> int:
	var old: int = 1 if bool(Settings.get_value("game", "autosave", true)) else 0
	var value: Variant = Settings.get_value("game", "autosave_mode", old)
	return clampi(int(value) if value != null else old, 0, 2)


func _process(delta: float) -> void:
	if not autosave_enabled or autosave_mode() != 2:
		_since_auto = 0.0
		return
	_since_auto += delta
	if _since_auto >= AUTOSAVE_SECONDS:
		autosave()


func build_save_data() -> Dictionary:
	var names: Array[String] = []
	for resident: ResidentState in SimWorld.sim.household_members():
		names.append(resident.name)
	var view: Dictionary = view_provider.call() if view_provider.is_valid() else {}
	return {
		"save_version": SAVE_VERSION,
		"game_version": ProjectSettings.get_setting("application/config/version", "0"),
		"meta": {
			"family": "Casa de " + ", ".join(names) if SimWorld.sim.family_name.is_empty() \
					else "Família " + SimWorld.sim.family_name,
			"game_time": GameClock.time_text(),
			"saved_at": Time.get_datetime_string_from_system(false, true),
			"saved_unix": int(Time.get_unix_time_from_system()),
		},
		"clock": {"absolute_minute": GameClock.absolute_minute, "speed": GameClock.speed_index},
		"world": SimWorld.to_dict(),
		"view": view,
	}


## Começa uma partida nova, pausada no primeiro dia.
func new_game(seed_value: int, lot_id: String = "", household: Dictionary = {},
		challenge_id: String = "") -> void:
	loaded_view = {}
	current_slot = ""
	SimWorld.new_world(seed_value, lot_id, household, challenge_id)
	GameClock.clock.reset(SimWorld.sim.minute)
	GameClock.set_speed(0)
	_saved_key = ""


func save_slot(slot: String) -> Error:
	var error: Error = save_game(store.path(slot))
	if error == OK and slot != SaveStore.AUTO_SLOT:
		current_slot = slot
	if error == OK:
		EventBus.game_saved.emit(slot)
	return error


func load_slot(slot: String) -> String:
	var error: String = load_game(store.path(slot))
	if error.is_empty() and slot != SaveStore.AUTO_SLOT:
		current_slot = slot
	return error


func autosave() -> Error:
	_since_auto = 0.0
	if autosave_mode() == 0:
		return OK
	return save_slot(SaveStore.AUTO_SLOT)


func save_game(path: String) -> Error:
	var error: Error = SaveStore.write_atomic(path, build_save_data())
	if error == OK:
		_saved_key = _state_key()
	return error


## Há algo que se perderia ao sair?
func has_unsaved_changes() -> bool:
	return _saved_key != _state_key()


## Devolve "" em caso de sucesso ou uma mensagem de erro. Em erro nada muda.
func load_game(path: String) -> String:
	var result: Dictionary = SaveStore.read_file(path)
	var error: String = result["error"]
	if not error.is_empty():
		return error
	var errors: Array[String] = []
	var reader := DictReader.new(result["data"] as Dictionary, path.get_file(), errors)
	var version: int = reader.integer("save_version", 0, true)
	var clock_reader := DictReader.new(reader.dict("clock", true), reader.context, errors)
	var world_data: Dictionary = reader.dict("world", true)
	var view: Dictionary = reader.dict("view")
	if version > SAVE_VERSION:
		return "Este jogo salvo foi feito por uma versão mais nova do jogo."
	if errors.is_empty() and version < 1:
		return "Versão de jogo salvo desconhecida."
	# Migrações de versões antigas entram aqui, antes de aplicar os dados.
	var minute: int = clock_reader.integer("absolute_minute", 0, true)
	var speed: int = clock_reader.integer("speed", 1)
	if not errors.is_empty():
		return "Save inválido: " + "; ".join(errors)
	loaded_view = view
	errors = SimWorld.load_dict(world_data, func() -> void:
		GameClock.clock.reset(minute)
		GameClock.set_speed(speed))
	if not errors.is_empty():
		return "Save inválido: " + "; ".join(errors)
	_saved_key = _state_key()
	return ""


func _state_key() -> String:
	return "%d:%d:%d:%d" % [SimWorld.sim.lot.get_instance_id(), SimWorld.sim.lot.revision,
			SimWorld.sim.minute, SimWorld.sim.funds]
