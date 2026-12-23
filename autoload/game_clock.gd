extends Node
## Relógio global. Toda a simulação avança por aqui (nunca por Engine.time_scale).

signal sim_tick(minute: int)
signal hour_changed(hour: int)
signal day_changed(day: int)

var clock := SimClock.new()

var absolute_minute: int:
	get:
		return clock.absolute_minute
var speed_index: int:
	get:
		return clock.speed_index


func _ready() -> void:
	clock.configure(ContentDB.config("config.time"))


func _process(delta: float) -> void:
	advance(delta)


## Executa os ticks correspondentes a `delta` segundos reais.
func advance(delta: float) -> void:
	for i: int in clock.consume(delta):
		step_minute()


## Avança exatamente um minuto de jogo (útil em testes e simulação acelerada).
func step_minute() -> void:
	clock.step()
	SimWorld.tick(clock.absolute_minute)
	sim_tick.emit(clock.absolute_minute)
	if clock.minute_of_hour() == 0:
		hour_changed.emit(clock.hour())
		if clock.hour() == 0:
			day_changed.emit(clock.day())
			EventBus.day_started.emit(clock.day())


func set_speed(index: int) -> void:
	var previous: int = clock.speed_index
	clock.set_speed(index)
	if clock.speed_index != previous:
		EventBus.clock_speed_changed.emit(clock.speed_index)


## Minutos de jogo por segundo real na velocidade atual (para animações).
func speed_factor() -> float:
	return clock.speeds[clock.speed_index]


func hour() -> int:
	return clock.hour()


func day() -> int:
	return clock.day()


func time_text() -> String:
	return "Dia %d, %02d:%02d" % [clock.day() + 1, clock.hour(), clock.minute_of_hour()]
