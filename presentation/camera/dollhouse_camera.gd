class_name DollhouseCamera
extends Node3D
## Câmera "casa de bonecas": orbita um ponto no chão. O zoom muda também a
## inclinação (longe = mais de cima). Mover: WASD/setas. Girar: Q/E (45°) ou
## arrastar com o botão do meio ou direito. Zoom: roda do mouse.

const MIN_DISTANCE := 5.0
const MAX_DISTANCE := 30.0
const DEFAULT_DISTANCE := 14.0
const MIN_PITCH := 35.0
const DEFAULT_PITCH := 50.0
const MAX_PITCH := 70.0
const ZOOM_STEP := 1.12
const PAN_SPEED := 10.0  ## metros por segundo
const ROTATE_STEP := 45.0  ## graus por toque em Q/E
const DRAG_SENSITIVITY := 0.35  ## graus por pixel
const SMOOTHING := 12.0

var target := Vector3.ZERO
var yaw_degrees: float = 30.0
var distance: float = DEFAULT_DISTANCE
var bounds := Rect2(0, 0, 20, 15)
## Altura do andar que está sendo olhado.
var floor_height: float = 0.0
## Multiplicador das opções.
var speed: float = 1.0

var camera := Camera3D.new()
var _shown_target := Vector3.ZERO
var _shown_yaw: float = 30.0
var _shown_distance: float = DEFAULT_DISTANCE
var _dragging: bool = false


func _init() -> void:
	camera.fov = 45.0
	add_child(camera)


func _ready() -> void:
	camera.current = true
	snap()


func frame(p_target: Vector3, p_distance: float, p_yaw: float) -> void:
	target = p_target
	distance = p_distance
	yaw_degrees = p_yaw
	_clamp()
	snap()


## Aplica o destino imediatamente, sem suavização.
func snap() -> void:
	_shown_target = target
	_shown_yaw = yaw_degrees
	_shown_distance = distance
	_apply()


func zoom(steps: int) -> void:
	distance *= pow(ZOOM_STEP, steps)
	_clamp()


func rotate_by(degrees: float) -> void:
	yaw_degrees += degrees


## Move no plano do chão; x = direita da tela, y = para trás (em direção à câmera).
func pan(screen_direction: Vector2, amount: float) -> void:
	var offset := Vector3(screen_direction.x, 0, screen_direction.y).rotated(Vector3.UP, deg_to_rad(yaw_degrees))
	target += offset * amount
	_clamp()


func pitch_for(p_distance: float) -> float:
	if p_distance <= DEFAULT_DISTANCE:
		return remap(p_distance, MIN_DISTANCE, DEFAULT_DISTANCE, MIN_PITCH, DEFAULT_PITCH)
	return remap(p_distance, DEFAULT_DISTANCE, MAX_DISTANCE, DEFAULT_PITCH, MAX_PITCH)


func _process(delta: float) -> void:
	# Quem está digitando na busca não move a câmera.
	if get_viewport().gui_get_focus_owner() is LineEdit:
		_apply()
		return
	var move: Vector2 = Input.get_vector(&"camera_left", &"camera_right", &"camera_forward", &"camera_back")
	if move != Vector2.ZERO:
		pan(move, PAN_SPEED * speed * delta)
	if Input.is_action_just_pressed(&"camera_rotate_left"):
		rotate_by(-ROTATE_STEP)
	if Input.is_action_just_pressed(&"camera_rotate_right"):
		rotate_by(ROTATE_STEP)
	var weight: float = 1.0 - exp(-SMOOTHING * delta)
	_shown_target = _shown_target.lerp(target, weight)
	_shown_yaw = lerpf(_shown_yaw, yaw_degrees, weight)
	_shown_distance = lerpf(_shown_distance, distance, weight)
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_dragging = button.pressed
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1)
	elif event is InputEventMouseMotion and _dragging:
		rotate_by(-(event as InputEventMouseMotion).relative.x * DRAG_SENSITIVITY)


func _clamp() -> void:
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	target.x = clampf(target.x, bounds.position.x, bounds.end.x)
	target.z = clampf(target.z, bounds.position.y, bounds.end.y)


func _apply() -> void:
	var pitch: float = deg_to_rad(pitch_for(_shown_distance))
	var offset := Vector3(0, sin(pitch), cos(pitch)) * _shown_distance
	camera.position = _shown_target + offset.rotated(Vector3.UP, deg_to_rad(_shown_yaw)) + Vector3(0, floor_height, 0)
	camera.rotation = Vector3(-pitch, deg_to_rad(_shown_yaw), 0)
