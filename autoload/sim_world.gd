extends Node
## Casca global em volta do núcleo (WorldSim): repassa sinais ao EventBus.

var sim: WorldSim
var ticks_processed: int = 0

var world_seed: int:
	get:
		return sim.world_seed
var rng: RandomNumberGenerator:
	get:
		return sim.rng
var active_lot: LotState:
	get:
		return sim.lot


func _ready() -> void:
	sim = WorldSim.new(ContentDB.library)
	sim.notified.connect(func(text: String) -> void: EventBus.notification_posted.emit(text))
	sim.action_started.connect(func(uid: int, id: String) -> void: EventBus.interaction_started.emit(uid, id))
	sim.action_finished.connect(func(uid: int, id: String, _done: bool) -> void: EventBus.interaction_finished.emit(uid, id))
	sim.buff_added.connect(func(uid: int, id: String) -> void: EventBus.buff_added.emit(uid, id))
	sim.look_requested.connect(func(uid: int) -> void: EventBus.look_requested.emit(uid))
	sim.leveled_up.connect(func(uid: int, id: String) -> void: EventBus.level_up.emit(uid, id))
	sim.challenge.completed.connect(MedalStore.record)
	Settings.changed.connect(_apply_options)
	new_world(randi())


func new_world(seed_value: int, lot_id: String = "", household: Dictionary = {},
		challenge_id: String = "") -> void:
	ticks_processed = 0
	for message: String in sim.new_world(seed_value, lot_id, household, challenge_id):
		push_error("SimWorld: " + message)
	_apply_options()
	EventBus.world_loaded.emit()


## Pipeline de 1 minuto de jogo (doc 10, seção 8.3).
func tick(minute: int) -> void:
	ticks_processed += 1
	sim.tick(minute)


func to_dict() -> Dictionary:
	return sim.to_dict()


## `before_signal` roda depois de carregar e antes de avisar as telas.
func load_dict(data: Dictionary, before_signal: Callable = Callable()) -> Array[String]:
	var errors: Array[String] = sim.load_dict(data)
	if errors.is_empty():
		_apply_options()
		if before_signal.is_valid():
			before_signal.call()
		EventBus.world_loaded.emit()
	return errors


func _apply_options() -> void:
	sim.stories.frequency = ["many", "normal", "few", "none"][clampi(int(Settings.get_value("game", "stories", 1)), 0, 3)]
