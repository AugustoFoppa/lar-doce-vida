class_name SimClock
extends RefCounted
## Relógio do jogo sem nós: transforma segundos reais em ticks de 1 minuto de jogo.

const MINUTES_PER_HOUR := 60
const MINUTES_PER_DAY := 1440
const PAUSED := 0
const _EPSILON := 0.000001

## minutos de jogo por segundo real, por índice de velocidade
var speeds: Array[float] = [0.0, 1.0, 3.0, 6.0, 30.0]
var max_ticks_per_frame: int = 12
var absolute_minute: int = 0
var speed_index: int = 1

var _accumulator: float = 0.0


func configure(config: Dictionary) -> void:
	var configured: Variant = config.get("speeds")
	if configured is Array and not (configured as Array).is_empty():
		speeds.assign(configured as Array)
	max_ticks_per_frame = int(config.get("max_ticks_per_frame", max_ticks_per_frame))
	absolute_minute = int(config.get("start_minute", absolute_minute))


func set_speed(index: int) -> void:
	speed_index = clampi(index, 0, speeds.size() - 1)


## Consome tempo real e devolve quantos ticks o chamador deve executar.
func consume(delta: float) -> int:
	_accumulator += delta * speeds[speed_index]
	var ticks: int = mini(int(_accumulator + _EPSILON), max_ticks_per_frame)
	_accumulator = maxf(_accumulator - ticks, 0.0)
	if ticks == max_ticks_per_frame:
		_accumulator = minf(_accumulator, 1.0)  # descarta atraso excessivo
	return ticks


## Fração (0..1) do próximo minuto já decorrida; a visualização interpola com ela.
func fraction() -> float:
	return clampf(_accumulator, 0.0, 1.0)


## Avança um minuto de jogo.
func step() -> void:
	absolute_minute += 1


func reset(start_minute: int) -> void:
	absolute_minute = start_minute
	_accumulator = 0.0


func minute_of_hour() -> int:
	return absolute_minute % MINUTES_PER_HOUR


func hour() -> int:
	@warning_ignore("integer_division")
	return (absolute_minute % MINUTES_PER_DAY) / MINUTES_PER_HOUR


func day() -> int:
	@warning_ignore("integer_division")
	return absolute_minute / MINUTES_PER_DAY
