class_name WeatherFx
extends Node3D
## Chuva, neve e folhas caindo, só em cima de onde é ao ar livre.

var kind: String = ""
var _key: String = ""
var _particles: CPUParticles3D


## `p_kind`: "rain", "snow", "leaves" ou "".
func show_weather(p_kind: String, lot: LotState, rooms: RoomMap) -> void:
	var key: String = "%s:%d:%d" % [p_kind, lot.get_instance_id(), lot.revision]
	if key == _key:
		return
	_key = key
	kind = p_kind
	if _particles != null:
		remove_child(_particles)
		_particles.queue_free()
		_particles = null
	if kind.is_empty():
		return
	var points := PackedVector3Array()
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var top: float = 3.0 if kind == "leaves" else 4.0
	# Pela perspectiva, o que cai rente à casa "entra" nas paredes cortadas.
	var margin: int = 4
	for y: int in range(-6, lot.grid.size.y + 6):
		for x: int in range(-6, lot.grid.size.x + 6):
			var cell := Vector2i(x, y)
			if _near_building(lot, rooms, cell, margin):
				continue
			points.append(Vector3(x + random.randf(), top + random.randf() * 0.6, y + random.randf()))
	_particles = CPUParticles3D.new()
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_particles.emission_points = points
	_particles.direction = Vector3.DOWN
	_particles.spread = 0.0
	_particles.gravity = Vector3.ZERO
	_particles.visibility_aabb = AABB(Vector3(-10, -1, -10), Vector3(60, 10, 60))
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var color := Color.WHITE
	match kind:
		"rain":
			_particles.amount = 900
			_particles.lifetime = 0.7
			_set_speed(8.0, 9.5)
			_particles.mesh = ShapeFactory.rounded_box(Vector3(0.006, 0.24, 0.006), 0.0)
			color = Color(0.75, 0.85, 1.0, 0.38)
		"snow":
			_particles.amount = 700
			_particles.lifetime = 5.0
			_set_speed(1.0, 1.3)
			_particles.spread = 12.0
			_particles.mesh = ShapeFactory.sphere(0.035)
		"leaves":
			_particles.amount = 90
			_particles.lifetime = 5.0
			_set_speed(0.55, 0.75)
			_particles.spread = 30.0
			_particles.mesh = ShapeFactory.cylinder(0.08, 0.08, 0.012)
			_particles.angle_max = 360.0
			color = Color("#e07f2f")
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_particles.material_override = material
	_particles.preprocess = _particles.lifetime
	add_child(_particles)


static func _near_building(lot: LotState, rooms: RoomMap, cell: Vector2i, margin: int) -> bool:
	for dy: int in range(-margin, margin + 1):
		for dx: int in range(-margin, margin + 1):
			var at: Vector2i = cell + Vector2i(dx, dy)
			if lot.grid.in_bounds(at) and rooms.room_at(at) != null:
				return true
	return false


func _set_speed(low: float, high: float) -> void:
	_particles.initial_velocity_min = low
	_particles.initial_velocity_max = high
