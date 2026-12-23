class_name WallView
extends Node3D
## Um trecho de parede de 1 m, inteiro ou cortado, com porta ou janela.
## Eixo local: X ao longo da parede; -Z é o lado "a", +Z o lado "b".

const FULL_HEIGHT := 2.7
const WAINSCOT := 0.9
const PARAPET := 0.3
const CUT_HEIGHT := 0.3
const THICKNESS := 0.12
const CORE := Color("#efe4d2")
const TRIM := Color("#B98A66")
const FOUNDATION := Color("#C9BBA8")
const GLASS := Color(0.66, 0.86, 0.95, 0.4)

var edge: Vector3i
var height: float

var _hinge: Node3D
var _open: float = 0.0
var _slide: float = 0.0  ## porta de correr: quanto a folha anda
var _outdoor: Array[bool] = [false, false]

static var _window_material: StandardMaterial3D
static var _house_material: StandardMaterial3D


## Vidro das janelas da casa: acende de noite.
static func window_material() -> StandardMaterial3D:
	if _window_material == null:
		_window_material = StandardMaterial3D.new()
		_window_material.albedo_color = GLASS
		_window_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_window_material.roughness = 0.2
	return _window_material


## Vidro das casas vizinhas (opaco).
static func house_window_material() -> StandardMaterial3D:
	if _house_material == null:
		_house_material = StandardMaterial3D.new()
		_house_material.albedo_color = Color("#A9D3E6")
		_house_material.roughness = 0.3
	return _house_material


static func set_window_glow(color: Color, strength: float) -> void:
	for material: StandardMaterial3D in [window_material(), house_window_material()]:
		material.emission_enabled = strength > 0.02
		material.emission = color
		material.emission_energy_multiplier = strength * 0.8
	window_material().albedo_color = GLASS.lerp(Color(color, 0.7), strength)


func has_door() -> bool:
	return _hinge != null


func swing(open: bool, delta: float) -> void:
	_open = move_toward(_open, 1.0 if open else 0.0, delta / 0.2)
	if _slide != 0.0:
		_hinge.position.x = smoothstep(0.0, 1.0, _open) * _slide
	else:
		_hinge.rotation.y = deg_to_rad(-88.0) * smoothstep(0.0, 1.0, _open)


## Vão em arco: cantos arredondados em degraus e um friso claro.
func _arch(opening: BuildDef, half: float, top: float) -> void:
	if height < opening.head:
		return
	const STEPS := 10
	for i: int in STEPS:
		var x0: float = -half + i * half * 2.0 / STEPS
		var middle: float = x0 + half / STEPS
		var drop: float = half - sqrt(maxf(half * half - middle * middle, 0.0))
		if drop > 0.01:
			_box(Vector3(half * 2.0 / STEPS, drop, THICKNESS + 0.002), Vector3(middle, top - drop * 0.5, 0), CORE)
		_box(Vector3(half * 2.0 / STEPS + 0.02, 0.05, THICKNESS + 0.03), Vector3(middle, top - drop - 0.01, 0), opening.color.darkened(0.12))
	for x: float in [-half, half]:
		_box(Vector3(0.05, top - half, THICKNESS + 0.03), Vector3(x, (top - half) * 0.5, 0), opening.color.darkened(0.12))


## Duas folhas de vidro num trilho; a da frente corre.
func _sliding(opening: BuildDef, half: float, top: float) -> void:
	for x: float in [-half, half]:
		_box(Vector3(0.05, top, THICKNESS + 0.04), Vector3(x, top * 0.5, 0), opening.color)
	if height > 1.5:
		_box(Vector3(half * 2.0 + 0.05, 0.08, THICKNESS + 0.06), Vector3(0, top, 0), opening.color.darkened(0.2))
	var tall: float = top - 0.06
	for leaf: int in 2:
		var holder := Node3D.new()
		add_child(holder)
		var center := Vector3(half * (-0.5 if leaf == 0 else 0.5), tall * 0.5, 0.025 if leaf == 0 else -0.025)
		var pane := BoxMesh.new()
		pane.size = Vector3(half - 0.02, tall, 0.015)
		var glass := MeshInstance3D.new()
		glass.mesh = pane
		glass.material_override = window_material()
		glass.position = center
		holder.add_child(glass)
		for x: float in [-half * 0.5 + 0.03, half * 0.5 - 0.03]:
			holder.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.05, tall, 0.035), 0.008),
					opening.color, center + Vector3(x, 0, 0)))
		for y: float in [-tall * 0.5 + 0.04, tall * 0.5 - 0.02]:
			holder.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(half, 0.06, 0.035), 0.008),
					opening.color, center + Vector3(0, y, 0)))
		if leaf == 0:
			_hinge = holder
			_slide = half * 0.92


## Vigia redonda: os cantos do vão são preenchidos com a parede.
func _round_window(opening: BuildDef, paints: Array[BuildDef], half: float, bottom: float, top: float) -> void:
	var center := Vector2(0, (bottom + top) * 0.5)
	var radius: float = minf(half, (top - bottom) * 0.5) * 0.96
	var glass_mesh := CylinderMesh.new()
	glass_mesh.top_radius = radius
	glass_mesh.bottom_radius = radius
	glass_mesh.height = 0.02
	glass_mesh.radial_segments = 32
	var glass := MeshInstance3D.new()
	glass.mesh = glass_mesh
	glass.material_override = window_material()
	glass.rotation.x = PI * 0.5
	glass.position = Vector3(center.x, center.y, 0)
	add_child(glass)
	const SLICES := 24
	for i: int in SLICES:
		var x: float = -half + (i + 0.5) * half * 2.0 / SLICES
		var reach: float = sqrt(maxf(radius * radius - x * x, 0.0))
		for span: Vector2 in [Vector2(bottom, center.y - reach), Vector2(center.y + reach, top)]:
			if span.y - span.x > 0.005:
				_piece(x - half / SLICES, x + half / SLICES, span.x, span.y, paints)
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.035
	ring.outer_radius = radius + 0.045
	ring.rings = 40
	for z: float in [-THICKNESS * 0.5, THICKNESS * 0.5]:
		var frame: MeshInstance3D = ShapeFactory.instance(ring, opening.color, Vector3(0, center.y, z))
		frame.rotation.x = PI * 0.5
		add_child(frame)
	_box(Vector3(radius * 2.0, 0.03, 0.05), Vector3(0, center.y, 0), opening.color)
	_box(Vector3(0.03, radius * 2.0, 0.05), Vector3(0, center.y, 0), opening.color)


## Folhas de veneziana abertas e floreira, do lado de fora.
func _shutters(opening: BuildDef, half: float, bottom: float, top: float) -> void:
	for side: int in 2:
		if not _outdoor[side]:
			continue
		var z: float = (THICKNESS * 0.5 + 0.03) * (1.0 if side == 1 else -1.0)
		var tall: float = top - bottom
		for x: float in [-half - 0.14, half + 0.14]:
			_box(Vector3(0.2, tall, 0.03), Vector3(x, bottom + tall * 0.5, z), opening.color)
			for i: int in 7:
				_box(Vector3(0.15, 0.04, 0.02), Vector3(x, bottom + 0.1 + i * (tall - 0.2) / 6.0, z * 1.14), opening.color.lightened(0.14))
		_box(Vector3(half * 2.0, 0.14, 0.18), Vector3(0, bottom - 0.1, z * 2.2), Color("#9c5b3b"))
		for i: int in 7:
			add_child(ShapeFactory.instance(ShapeFactory.sphere(0.07), Color("#4E8A45"),
					Vector3(-half + 0.08 + i * (half * 2.0 - 0.16) / 6.0, bottom - 0.01, z * 2.2)))
			add_child(ShapeFactory.instance(ShapeFactory.sphere(0.035), Color(["#d9574c", "#f2c14e", "#eea2bd"][i % 3]),
					Vector3(-half + 0.1 + i * (half * 2.0 - 0.2) / 6.0, bottom + 0.06, z * 2.3 + 0.02 * (i % 2))))


static func create(p_edge: Vector3i, p_height: float, paints: Array[BuildDef], opening: BuildDef,
		outdoor: Array[bool] = [false, false]) -> WallView:
	var view := WallView.new()
	view._outdoor = outdoor
	view.edge = p_edge
	view.height = p_height
	var center: Vector2 = LotEdges.center(p_edge)
	view.position = Vector3(center.x, 0, center.y)
	if p_edge.z == LotEdges.VERTICAL:
		view.rotation.y = PI * 0.5
	view._build(paints, opening)
	return view


## Caixa local, para clicar.
func bounds() -> AABB:
	return AABB(Vector3(-0.5, 0, -THICKNESS * 0.5), Vector3(1.0, height, THICKNESS))


func _build(paints: Array[BuildDef], opening: BuildDef) -> void:
	if opening == null:
		_piece(-0.5, 0.5, 0.0, height, paints)
		_cap(-0.5, 0.5, height)
		_skirting(-0.5, 0.5, paints)
		return
	var half: float = 0.42 if opening.kind == "door" or opening.sill < 0.9 else 0.3
	if opening.style == "tilt":
		half = 0.36
	var bottom: float = minf(opening.sill, height)
	var top: float = minf(opening.head, height)
	_piece(-0.5, -half, 0.0, height, paints)
	_piece(half, 0.5, 0.0, height, paints)
	_cap(-0.5, -half, height)
	_cap(half, 0.5, height)
	_skirting(-0.5, -half, paints)
	_skirting(half, 0.5, paints)
	if bottom > 0.0:
		_skirting(-half, half, paints)
		_piece(-half, half, 0.0, bottom, paints)
		_cap(-half, half, bottom)
	if height > opening.head:
		_piece(-half, half, opening.head, height, paints)
		_cap(-half, half, height)
	if opening.style == "arch":
		_arch(opening, half, top)
	elif opening.style == "sliding":
		_sliding(opening, half, top)
	elif opening.kind == "door":
		_door(opening, half, top)
	elif top > bottom and opening.style == "round":
		_round_window(opening, paints, half, bottom, top)
	elif top > bottom:
		_window(opening, half, bottom, top)
		if opening.style == "shutter":
			_shutters(opening, half, bottom, top)
		elif opening.style != "tilt" and height >= opening.head and opening.sill < 1.2:
			_curtains(opening, paints, half, top)


func _door(opening: BuildDef, half: float, top: float) -> void:
	for x: float in [-half, half]:
		_box(Vector3(0.05, top, THICKNESS + 0.04), Vector3(x, top * 0.5, 0), opening.color.darkened(0.15))
	if height > 1.5:
		_box(Vector3(half * 2.0, 0.07, THICKNESS + 0.04), Vector3(0, top, 0), opening.color.darkened(0.15))
	# Folha fechada; abre sozinha quando alguém chega (swing).
	var hinge := Node3D.new()
	hinge.position = Vector3(-half + 0.03, 0, THICKNESS * 0.2)
	add_child(hinge)
	_hinge = hinge
	var width: float = half * 2.0 - 0.06
	var leaf_height: float = top - 0.05
	var color: Color = GLASS if opening.glass else opening.color
	hinge.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(width, leaf_height, 0.05), 0.012),
			color, Vector3(width * 0.5, leaf_height * 0.5, 0)))
	if opening.glass:
		for x: float in [0.02, width - 0.02]:
			hinge.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(0.05, leaf_height, 0.06), 0.01),
					opening.color, Vector3(x, leaf_height * 0.5, 0)))
	elif leaf_height > 1.4:
		# Almofadas da madeira.
		for part: Vector2 in [Vector2(leaf_height * 0.72, leaf_height * 0.36), Vector2(leaf_height * 0.28, leaf_height * 0.36)]:
			for z: float in [-0.028, 0.028]:
				hinge.add_child(ShapeFactory.instance(ShapeFactory.rounded_box(Vector3(width * 0.62, part.y, 0.012), 0.005),
						opening.color.lightened(0.12), Vector3(width * 0.5, part.x, z)))
	if leaf_height > 1.0:
		for z: float in [-0.055, 0.055]:
			hinge.add_child(ShapeFactory.instance(ShapeFactory.sphere(0.04), Color("#F2CC8F"),
					Vector3(width - 0.11, 0.98, z)))


func _window(opening: BuildDef, half: float, bottom: float, top: float) -> void:
	var middle: float = (bottom + top) * 0.5
	var size: float = top - bottom
	var pane := BoxMesh.new()
	pane.size = Vector3(half * 2.0, size, 0.02)
	var glass := MeshInstance3D.new()
	glass.mesh = pane
	glass.material_override = window_material()
	glass.position = Vector3(0, middle, 0)
	add_child(glass)
	for x: float in [-half, 0.0, half]:
		_box(Vector3(0.04, size, THICKNESS + 0.03), Vector3(x, middle, 0), opening.color)
	_box(Vector3(half * 2.0 + 0.08, 0.05, THICKNESS + 0.1), Vector3(0, bottom, 0), opening.color)
	for x: float in [-half - 0.035, half + 0.035]:
		_box(Vector3(0.07, size + 0.08, THICKNESS + 0.035), Vector3(x, middle, 0), Color("#F4F1EA"))
	if height >= opening.head:
		_box(Vector3(half * 2.0 + 0.14, 0.07, THICKNESS + 0.05), Vector3(0, top + 0.035, 0), Color("#F4F1EA"))
	if height >= opening.head:
		_box(Vector3(half * 2.0, 0.05, THICKNESS + 0.03), Vector3(0, top, 0), opening.color)


## Cortina do lado de dentro, na cor que combina com a parede.
func _curtains(opening: BuildDef, paints: Array[BuildDef], half: float, top: float) -> void:
	for side: int in 2:
		if _outdoor[side]:
			continue
		var wall: Color = paints[side].color
		var dark: bool = wall.get_luminance() < 0.45
		var color: Color = Color("#e9dcc0") if dark else Color("#8a3f44") if wall.r > wall.b else Color("#c9a35a")
		var tall: float = top - maxf(opening.sill - 0.45, 0.05)
		var node: Node3D = Props.create({"prop": "curtain", "size": Vector3(half * 2.0 + 0.04, tall, 0.1),
				"color": color, "style": "ticking" if dark else "linen", "color2": color.darkened(0.2)})
		Props.merge(node)
		var out: float = 1.0 if side == 1 else -1.0
		node.position = Vector3(0, top + 0.1, out * THICKNESS * 0.5)
		if side == 0:
			node.rotation.y = PI
		add_child(node)


## Miolo mais uma face pintada de cada lado.
func _piece(x0: float, x1: float, y0: float, y1: float, paints: Array[BuildDef]) -> void:
	var width: float = x1 - x0
	var tall: float = y1 - y0
	var middle := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0)
	_box(Vector3(width, tall, THICKNESS - 0.004), middle, CORE)
	for side: int in 2:
		var quad := QuadMesh.new()
		quad.size = Vector2(width, tall)
		var face := MeshInstance3D.new()
		face.mesh = quad
		face.material_override = SurfaceMaterials.of(paints[side], Vector2(width, tall))
		var z: float = THICKNESS * 0.5 * (1.0 if side == 1 else -1.0)
		face.position = middle + Vector3(0, 0, z)
		if side == 0:
			face.rotation.y = PI
		add_child(face)
		var out: float = 1.0 if side == 1 else -1.0
		if paints[side].wainscot and y0 < WAINSCOT:
			var top: float = minf(y1, WAINSCOT)
			_box(Vector3(width, top - y0, 0.008), Vector3(middle.x, (y0 + top) * 0.5, z + out * 0.003), paints[side].color.darkened(0.14))
			if y1 > WAINSCOT:
				_box(Vector3(width, 0.04, 0.02), Vector3(middle.x, WAINSCOT, z + out * 0.006), Color("#F4F1EA"))
		# Platibanda com friso no alto da fachada.
		if _outdoor[side] and height >= FULL_HEIGHT and y1 >= FULL_HEIGHT - 0.01:
			_box(Vector3(width, PARAPET, 0.07), Vector3(middle.x, FULL_HEIGHT + PARAPET * 0.5 + 0.03, z - out * 0.015), paints[side].color)
			_box(Vector3(width, 0.06, 0.11), Vector3(middle.x, FULL_HEIGHT + 0.06, z), Color("#F4F1EA"))
			_box(Vector3(width, 0.05, 0.1), Vector3(middle.x, FULL_HEIGHT + PARAPET + 0.05, z - out * 0.015), Color("#F4F1EA"))


func _cap(x0: float, x1: float, y: float) -> void:
	_box(Vector3(x1 - x0, 0.045, THICKNESS + 0.035), Vector3((x0 + x1) * 0.5, y + 0.014, 0), TRIM)


## Rodapé por dentro; fundação de pedra por fora.
func _skirting(x0: float, x1: float, paints: Array[BuildDef]) -> void:
	for side: int in 2:
		var z: float = (THICKNESS * 0.5 + 0.006) * (1.0 if side == 1 else -1.0)
		var outside: bool = _outdoor[side]
		var tall: float = minf(0.14 if outside else 0.085, height)
		var color: Color = FOUNDATION if outside else paints[side].color.darkened(0.22)
		_box(Vector3(x1 - x0, tall, 0.016 if not outside else 0.04), Vector3((x0 + x1) * 0.5, tall * 0.5, z), color)


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	add_child(ShapeFactory.instance(box, color, at))
