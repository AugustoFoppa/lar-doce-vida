class_name CharacterPreview
extends SubViewportContainer
## O personagem em 3D, num palco próprio. Arraste para girar.

var rig := CharacterRig.new()

var _viewport := SubViewport.new()
var _turntable := Node3D.new()
var _camera := Camera3D.new()
var _face: bool = false
var _dragging: bool = false
var _spin: float = 0.35


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e9e2f0")
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 32, 0)
	sun.light_color = Color("#fff1dc")
	sun.light_energy = 0.82
	sun.shadow_enabled = true
	_viewport.add_child(sun)
	_camera.fov = 30.0
	_viewport.add_child(_camera)
	_viewport.add_child(_turntable)
	_turntable.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.72, 0.78, 0.08), Color("#f2cc8f"), Vector3(0, -0.045, 0)))
	_turntable.add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.55, 0.55, 0.012), Color("#f4a6b8"), Vector3(0, 0.0, 0)))
	_turntable.add_child(rig)
	rig.play(&"idle", true)
	_turntable.rotation.y = _spin
	_frame()


func show_member(member: Dictionary, age_scale: float) -> void:
	rig.age_scale = age_scale
	rig.set_appearance(CharacterAppearance.from_dict(member.get("appearance", {}) as Dictionary))
	_frame()


## Alterna entre corpo inteiro e rosto.
func focus_face(value: bool) -> void:
	_face = value
	_frame()


func turn(radians: float) -> void:
	_spin = wrapf(_spin + radians, -PI, PI)
	_turntable.rotation.y = _spin


func _frame() -> void:
	var height: float = rig.head_height()
	var look := Vector3(0, height - 0.04, 0) if _face else Vector3(0, 0.9, 0)
	var distance: float = 1.05 if _face else 3.9
	_camera.position = look + Vector3(0, 0.04 if _face else 0.45, distance)
	_camera.look_at_from_position(_camera.position, look, Vector3.UP)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_dragging = button.pressed
		accept_event()
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		turn(motion.relative.x * 0.012)
		accept_event()
