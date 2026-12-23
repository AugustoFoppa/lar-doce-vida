class_name Ghost
extends Node3D
## Prévia translúcida (verde = pode, vermelho = não pode).

const OK_COLOR := Color(0.35, 0.85, 0.45, 0.55)
const BAD_COLOR := Color(0.95, 0.3, 0.25, 0.55)


func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()


## Objeto na posição, com as células do chão marcadas e um ponto em cada lugar de uso.
func show_object(def: ObjectDef, cell: Vector2i, rotation_steps: int, valid: bool) -> void:
	clear()
	var state := ObjectState.new()
	state.cell = cell
	state.rotation = rotation_steps
	state.footprint = def.footprint
	var color: Color = OK_COLOR if valid else BAD_COLOR
	var view: ObjectView = ObjectView.create(def, state)
	add_child(view)
	paint(view, color)
	for c: Vector2i in LotGrid.footprint_cells(cell, def.footprint, rotation_steps):
		add_tile(c, color)
	for slot: String in def.slots:
		var data: Dictionary = def.slots[slot]
		if str(data["kind"]) != "stand" or def.interactions.is_empty():
			continue
		var at: Vector3 = state.to_world(data["pos"])
		add_box(Vector3(at.x, 0.05, at.z), Vector3(0.3, 0.04, 0.3), Color(1, 1, 1, 0.75))


## Paredes em prévia.
func add_edge(edge: Vector3i, color: Color, height: float) -> void:
	var center: Vector2 = LotEdges.center(edge)
	var size := Vector3(1.02, height, 0.18) if edge.z == LotEdges.HORIZONTAL else Vector3(0.18, height, 1.02)
	add_box(Vector3(center.x, height * 0.5 + 0.02, center.y), size, color)


func add_tile(cell: Vector2i, color: Color) -> void:
	add_box(Vector3(cell.x + 0.5, 0.03, cell.y + 0.5), Vector3(0.96, 0.02, 0.96), Color(color, color.a * 0.7))


func add_box(at: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var node: MeshInstance3D = ShapeFactory.instance(box, color, at)
	paint(node, color)
	add_child(node)


static func paint(node: Node, color: Color) -> void:
	var mesh := node as MeshInstance3D
	if mesh != null:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		paint(child, color)
