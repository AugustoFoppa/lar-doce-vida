class_name PetView
extends Node3D
## Cachorro ou gato feito de formas simples, animado por código. Frente = +Z.

var uid: int
var grid: LotGrid

var _body := Node3D.new()
var _head := Node3D.new()
var _tail := Node3D.new()
var _legs: Array[Node3D] = []
var _label := Label3D.new()
var _time: float = 0.0
var _cat: bool = false


var photo: bool = false


func _init(pet: PetState) -> void:
	uid = pet.uid
	name = "pet_%d" % uid
	_cat = pet.species == "cat"
	_build(pet.look())
	_label.font_size = 64
	_label.outline_size = 18
	_label.pixel_size = 0.0045
	_label.modulate = Color("#c8553d")
	_label.outline_modulate = Color("#fff4e2")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.visible = false
	add_child(_label)
	position = Vector3(pet.position.x, 0, pet.position.y)
	rotation.y = pet.facing


func _build(look: Dictionary) -> void:
	var color := Color(str(look["color"]))
	var spot := Color(str(look["spot"]))
	var sizes: Dictionary = (ContentDB.config("config.pets").get("sizes", {}) as Dictionary)
	var model := Node3D.new()
	model.scale = Vector3.ONE * float(sizes.get(look["size"], 1.0))
	add_child(model)
	model.add_child(_body)
	var girth: float = 0.15 if _cat else 0.19
	var trunk := _mesh(_body, ShapeFactory.capsule(girth, 0.6 if _cat else 0.66), color, Vector3(0, 0.36, 0))
	trunk.rotation.x = PI * 0.5
	var patch := _mesh(_body, ShapeFactory.sphere(girth * 0.85, girth * 0.9), spot, Vector3(0.03, 0.36 + girth * 0.66, -0.07))
	patch.scale = Vector3(0.9, 0.7, 1.15)
	_mesh(_body, ShapeFactory.sphere(girth * 0.72), spot.lerp(color, 0.15), Vector3(0, 0.33, 0.2))
	_body.add_child(_head)
	_head.position = Vector3(0, 0.6 if _cat else 0.62, 0.31)
	var r: float = 0.17 if _cat else 0.19
	_mesh(_head, ShapeFactory.sphere(r), color, Vector3.ZERO)
	var muzzle: float = 0.07 if _cat else 0.095
	_mesh(_head, ShapeFactory.sphere(muzzle, muzzle * 1.6), spot, Vector3(0, -0.055, r * (0.82 if _cat else 0.9)))
	_mesh(_head, ShapeFactory.sphere(0.025 if _cat else 0.038), Color("#e2668a") if _cat else Color("#2d2d33"),
			Vector3(0, -0.02, r + (0.045 if _cat else 0.09)))
	for side: int in [-1, 1]:
		var eye := _mesh(_head, ShapeFactory.sphere(0.032, 0.075), Color("#2d2d33"), Vector3(side * 0.07, 0.045, r * 0.9))
		eye.scale.z = 0.7
		_mesh(_head, ShapeFactory.sphere(0.01), Color.WHITE, Vector3(side * 0.07 + 0.012, 0.062, r * 0.9 + 0.028))
		if _cat or look["ears"] == "pointy":
			var ear := _mesh(_head, ShapeFactory.cylinder(0.0, 0.075, 0.15), color, Vector3(side * 0.1, r * 0.95, -0.01))
			ear.rotation.z = -side * 0.3
			var inner := _mesh(_head, ShapeFactory.cylinder(0.0, 0.04, 0.09), Color("#f4a6b8"), Vector3(side * 0.1, r * 0.93, 0.035))
			inner.rotation.z = -side * 0.3
		else:
			var flop := _mesh(_head, ShapeFactory.sphere(0.085, 0.24), color.darkened(0.3), Vector3(side * (r + 0.015), 0.005, 0.0))
			flop.scale = Vector3(0.45, 1.0, 0.9)
			flop.rotation.z = side * 0.3
		if _cat:
			for k: int in 2:
				var whisker := _mesh(_head, ShapeFactory.rounded_box(Vector3(0.13, 0.006, 0.006), 0.002), Color("#fff4e2"),
						Vector3(side * 0.12, -0.045 - k * 0.028, r * 0.9))
				whisker.rotation.z = side * (0.12 - k * 0.28)
	if not _cat:
		# Mancha no olho e coleira.
		_mesh(_head, ShapeFactory.sphere(0.068), spot, Vector3(0.07, 0.05, r * 0.66))
	_mesh(_body, ShapeFactory.cylinder(0.125, 0.135, 0.045), Color("#e07a5f"), Vector3(0, 0.49, 0.27)).rotation.x = 0.55
	_mesh(_body, ShapeFactory.sphere(0.035), Color("#f2c14e"), Vector3(0, 0.43, 0.38))
	for z: float in [0.19, -0.2]:
		for side: int in [-1, 1]:
			var leg := Node3D.new()
			leg.position = Vector3(side * (0.09 if _cat else 0.12), 0.3, z)
			_body.add_child(leg)
			_mesh(leg, ShapeFactory.capsule(0.048 if _cat else 0.062, 0.3), color, Vector3(0, -0.15, 0))
			_mesh(leg, ShapeFactory.sphere(0.058 if _cat else 0.072, 0.07), spot, Vector3(0, -0.27, 0.02))
			_legs.append(leg)
	_body.add_child(_tail)
	_tail.position = Vector3(0, 0.45, -0.3)
	if _cat:
		_mesh(_tail, ShapeFactory.capsule(0.042, 0.44), color, Vector3(0, 0.17, -0.07)).rotation.x = -0.4
		_mesh(_tail, ShapeFactory.sphere(0.05), spot, Vector3(0, 0.37, -0.16))
	else:
		_mesh(_tail, ShapeFactory.capsule(0.055, 0.27), color, Vector3(0, 0.09, -0.07)).rotation.x = -0.75
		_mesh(_tail, ShapeFactory.sphere(0.06), spot, Vector3(0, 0.17, -0.15))


func _mesh(parent: Node3D, mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var node := ShapeFactory.instance(mesh, color, at)
	node.material_override = ShapeFactory.person(color, 0.004)
	parent.add_child(node)
	return node


func sync(pet: PetState, sim: WorldSim, alpha: float, speed: float, delta: float) -> void:
	if photo:
		_label.visible = false
		return
	var animation: String = sim.pets.animation_of(pet)
	var at := Vector3(pet.position.x, 0, pet.position.y)
	var facing: float = pet.facing
	if animation == "walk":
		var total: float = 0.0
		for i: int in pet.trail.size() - 1:
			total += pet.trail[i].distance_to(pet.trail[i + 1])
		var left: float = total * clampf(alpha, 0.0, 1.0)
		for i: int in pet.trail.size() - 1:
			var piece: float = pet.trail[i].distance_to(pet.trail[i + 1])
			if piece > 0.001:
				var step: Vector2 = pet.trail[i + 1] - pet.trail[i]
				facing = atan2(step.x, step.y)
				var point: Vector2 = pet.trail[i].lerp(pet.trail[i + 1], minf(left / piece, 1.0))
				at = Vector3(point.x, 0, point.y)
				if left <= piece:
					break
				left -= piece
		if total <= 0.001:
			animation = "idle"
	position = at if grid == null else grid.flat_to_view(at)
	# Em cima de um sofá, a soneca fica na altura do assento.
	var target: ObjectState = sim.lot.objects.get(pet.target_uid)
	if animation == "sleep" and target != null and target.def_id.begins_with("obj.sofa"):
		position.y += 0.42
	rotation.y = lerp_angle(rotation.y, facing, 1.0 if speed == 0.0 else 1.0 - exp(-10.0 * delta))
	_time += delta * minf(speed, 3.5)
	_pose(animation)
	_label.visible = sim.minute < pet.complain_until or animation == "sleep"
	_label.text = "Zz" if animation == "sleep" else str(ContentDB.config("config.pets")["species"][pet.species]["sound"])
	_label.position = Vector3(0, 1.1 + sin(_time * 3.0) * 0.05, 0)


func _pose(animation: String) -> void:
	_body.position = Vector3.ZERO
	_body.rotation = Vector3.ZERO
	_head.rotation = Vector3(0, sin(_time * 0.8) * 0.2, 0)
	_tail.rotation = Vector3(0, sin(_time * (3.0 if _cat else 9.0)) * 0.4, 0)
	for leg: Node3D in _legs:
		leg.rotation = Vector3.ZERO
		leg.scale = Vector3.ONE
	match animation:
		"walk":
			for i: int in _legs.size():
				_legs[i].rotation.x = sin(_time * 9.0 + (PI if i in [1, 2] else 0.0)) * 0.6
			_body.position.y = absf(cos(_time * 9.0)) * 0.025
		"sit":
			_body.rotation.x = -0.45
			_body.position = Vector3(0, -0.03, 0.02)
			_head.rotation.x = 0.4
			for i: int in [2, 3]:
				_legs[i].rotation.x = -1.0
				_legs[i].scale.y = 0.7
			for i: int in [0, 1]:
				_legs[i].rotation.x = 0.45
		"sleep":
			_body.position.y = -0.2
			_body.rotation.z = 0.12
			_head.rotation = Vector3(0.45, 0.5, 0)
			_head.position.y = 0.52
			for leg: Node3D in _legs:
				leg.scale.y = 0.35
			_tail.rotation = Vector3(-0.9, 0.8, 0)
		"eat":
			_body.rotation.x = 0.18
			_head.rotation = Vector3(0.6 + sin(_time * 8.0) * 0.12, 0, 0)
		"play":
			_body.position.y = absf(sin(_time * 6.0)) * 0.16
			_head.rotation.x = -0.2
	if animation != "sleep":
		_head.position.y = 0.6 if _cat else 0.62


func click_box() -> AABB:
	return AABB(position + Vector3(-0.35, 0.0, -0.4), Vector3(0.7, 0.85, 0.8))
