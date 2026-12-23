class_name FenceView
extends Node3D
## Um metro de cerca de madeira branca, ou o portão.

const WOOD := Color("#f4efe4")
const HEIGHT := 0.95


static func create(edge: Vector3i, style: String) -> FenceView:
	var view := FenceView.new()
	var center: Vector2 = LotEdges.center(edge)
	view.position = Vector3(center.x, 0, center.y)
	if edge.z == LotEdges.VERTICAL:
		view.rotation.y = PI * 0.5
	match style:
		"fence_rustic":
			view._rustic()
			return view
		"fence_iron":
			view._iron()
			return view
		"hedge":
			view._hedge(int(edge.x * 31 + edge.y))
			return view
	var gate: bool = style == "gate"
	view._box(Vector3(0.1, HEIGHT + 0.08, 0.1), Vector3(-0.5, (HEIGHT + 0.08) * 0.5, 0), WOOD)
	view._box(Vector3(0.1, HEIGHT + 0.08, 0.1), Vector3(0.5, (HEIGHT + 0.08) * 0.5, 0), WOOD)
	if gate:
		# Portão aberto, girando na dobradiça.
		var hinge := Node3D.new()
		hinge.position = Vector3(-0.45, 0, 0)
		hinge.rotation.y = deg_to_rad(-65)
		view.add_child(hinge)
		for y: float in [0.3, 0.72]:
			hinge.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.86, 0.08, 0.05), 0.02),
					Color("#a87a52"), Vector3(0.43, y, 0)))
		for i: int in 4:
			hinge.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.09, 0.78, 0.04), 0.02),
					Color("#c99a6b"), Vector3(0.1 + i * 0.22, 0.46, 0)))
	else:
		for y: float in [0.35, 0.7]:
			view._box(Vector3(1.0, 0.07, 0.04), Vector3(0, y, 0), WOOD)
		for x: float in [-0.25, 0.0, 0.25]:
			view._box(Vector3(0.11, HEIGHT - 0.1, 0.035), Vector3(x, (HEIGHT - 0.1) * 0.5 + 0.06, 0.03), WOOD)
	return view


func _rustic() -> void:
	const LOG := Color("#8A5A38")
	for x: float in [-0.5, 0.5]:
		add_child(ShapeFactory.instance(ShapeFactory.cylinder(0.055, 0.07, 1.0), LOG.darkened(0.12), Vector3(x, 0.5, 0)))
	for y: float in [0.42, 0.78]:
		var rail: MeshInstance3D = ShapeFactory.instance(ShapeFactory.cylinder(0.04, 0.045, 1.02), LOG, Vector3(0, y, 0))
		rail.rotation = Vector3(0, 0, PI * 0.5 + (0.03 if y > 0.5 else -0.035))
		add_child(rail)


func _iron() -> void:
	const IRON := Color("#2F333B")
	for x: float in [-0.5, 0.5]:
		_box(Vector3(0.07, 1.08, 0.07), Vector3(x, 0.54, 0), IRON)
		add_child(ShapeFactory.instance(ShapeFactory.sphere(0.055), IRON, Vector3(x, 1.12, 0)))
	for y: float in [0.18, 0.86]:
		_box(Vector3(1.0, 0.035, 0.035), Vector3(0, y, 0), IRON)
	for i: int in 7:
		var x: float = -0.375 + i * 0.125
		_box(Vector3(0.022, 0.95, 0.022), Vector3(x, 0.52, 0), IRON)
		add_child(ShapeFactory.instance(ShapeFactory.sphere(0.022, 0.07), IRON, Vector3(x, 1.02, 0)))


func _hedge(seed_value: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	_box(Vector3(1.0, 0.6, 0.32), Vector3(0, 0.32, 0), Color("#3F6E3C"))
	for i: int in 16:
		var at := Vector3(-0.42 + (i % 8) * 0.12, 0.6 + random.randf_range(-0.03, 0.05), random.randf_range(-0.09, 0.09))
		if i >= 8:
			at = Vector3(at.x, random.randf_range(0.2, 0.5), 0.13 if i % 2 == 0 else -0.13)
		add_child(ShapeFactory.instance(ShapeFactory.sphere(random.randf_range(0.09, 0.13)),
				Color("#4E8A45") if i % 3 else Color("#5c8f3f"), at))


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	add_child(ShapeFactory.instance(ShapeFactory.rounded_box(size, 0.015), color, at))
