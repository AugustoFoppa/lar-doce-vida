class_name BrokenMarks
extends Node3D
## Fumacinha e aviso em cima do que está quebrado.

var _marks: Dictionary[String, Node3D] = {}
var _time: float = 0.0


func sync(world: WorldSim, delta: float) -> void:
	_time += delta
	for key: String in _marks.keys():
		if not world.village.broken.has(key) or not world.lot.objects.has(key.to_int()):
			_marks[key].queue_free()
			_marks.erase(key)
	for key: String in world.village.broken:
		var state: ObjectState = world.lot.objects.get(key.to_int())
		if state == null:
			continue
		if not _marks.has(key):
			var mark := Node3D.new()
			for i: int in 3:
				mark.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.1 - i * 0.015), Color(0.45, 0.43, 0.45, 0.7),
						Vector3((i - 1) * 0.13, i * 0.15, 0)))
			var label := Label3D.new()
			label.text = "!"
			label.font_size = 110
			label.outline_size = 24
			label.pixel_size = 0.004
			label.modulate = Color("#c8553d")
			label.outline_modulate = Color("#fff4e2")
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.position.y = 0.6
			mark.add_child(label)
			add_child(mark)
			_marks[key] = mark
		var at: Vector3 = state.world_center() + Vector3(0, 1.3 + sin(_time * 3.0) * 0.06, 0)
		_marks[key].position = world.lot.grid.flat_to_view(at)
