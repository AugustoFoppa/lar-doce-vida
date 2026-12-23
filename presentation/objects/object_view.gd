class_name ObjectView
extends Node3D
## Visual de um objeto colocado: GLB de "model" se existir, senão as "parts".

var uid: int

var _active: bool = false
var _effect: CPUParticles3D
var _screens: Array[MeshInstance3D] = []
var _def: ObjectDef


## `foliage` (opaco) repinta as folhas das plantas do jardim conforme a estação.
static func create(def: ObjectDef, state: ObjectState, foliage: Color = Color.TRANSPARENT) -> ObjectView:
	var view := ObjectView.new()
	view.uid = state.uid
	view._def = def
	view.name = "%s_%d" % [def.id.replace(".", "_"), state.uid]
	view.position = state.world_center()
	view.rotation.y = state.rotation_radians()
	MeshCache.fill("obj:%s:%d" % [def.id, state.color], view, view.build.bind(def, state.color))
	if not def.on_wall and def.blocks and not "stairs" in def.tags:
		view.add_child(ContactShadow.create(Vector2(def.footprint) * 1.12))
	if foliage.a > 0.0 and def.category == "garden":
		view._paint_leaves(foliage)
	return view


func _paint_leaves(foliage: Color) -> void:
	for node: Node in get_children():
		var mesh := node as MeshInstance3D
		if mesh == null:
			continue
		var color: Color = (mesh.material_override as StandardMaterial3D).albedo_color
		if color.h > 0.2 and color.h < 0.45 and color.s > 0.25:
			mesh.material_override = ShapeFactory.material(Color.from_hsv(foliage.h, foliage.s,
					clampf(foliage.v * color.v / 0.65, 0.0, 1.0)))


func build(def: ObjectDef, color: int = 0) -> void:
	if not def.model.is_empty() and ResourceLoader.exists(def.model):
		var scene := load(def.model) as PackedScene
		if scene != null:
			var model := scene.instantiate() as Node3D
			model.scale = Vector3.ONE * def.model_scale
			add_child(model)
			return
		push_warning("ObjectView: modelo inválido em %s" % def.model)
	for part: Dictionary in tinted(def, color):
		if str(part["shape"]) == "prop":
			var prop: Node3D = Props.create(part)
			prop.position = part["pos"]
			prop.rotation = Vector3(deg_to_rad(part["tilt"]), deg_to_rad(part["rot"]), 0)
			add_child(prop)
		else:
			var node: MeshInstance3D = _build_part(part)
			# Telas piscam: ficam fora da junção de malhas.
			var shade: Color = part["color"]
			if ("tv" in def.tags or "computer" in def.tags) and shade.b > 0.8 and shade.r < 0.75:
				node.set_meta(&"keep", true)
			add_child(node)
	Props.merge(self)


## As cores que o objeto aceita além da original.
static func variants(def: ObjectDef) -> Array:
	if not def.colors.is_empty() or not def.variants.is_empty():
		return def.colors
	return (ContentDB.library.configs.get("config.colors", {}) as Dictionary).get("variants", [])


## A cor principal (a da peça maior).
static func main_color(def: ObjectDef) -> Color:
	for part: Dictionary in def.parts:
		if part["tint"] == 1.0:
			return part["color"]
	var best := Color.WHITE
	var volume: float = -1.0
	for part: Dictionary in def.parts:
		var size: Vector3 = part["size"]
		if size.x * size.y * size.z > volume:
			volume = size.x * size.y * size.z
			best = part["color"]
	return best


## Troca a cor principal (e os tons parecidos) pela variação escolhida.
static func tinted(def: ObjectDef, index: int) -> Array[Dictionary]:
	var choices: Array = variants(def)
	if index <= 0 or index > choices.size():
		return def.parts
	var target := Color(str(choices[index - 1]))
	var result: Array[Dictionary] = []
	# Objetos que marcam as peças pintáveis ("tint"); os antigos vão pela cor principal.
	if def.parts.any(func(p: Dictionary) -> bool: return p["tint"] > 0.0):
		for part: Dictionary in def.parts:
			var copy: Dictionary = part.duplicate()
			if part["tint"] > 0.0:
				copy["color"] = Color.from_hsv(target.h, target.s, clampf(target.v * float(part["tint"]), 0.0, 1.0),
						(part["color"] as Color).a)
			result.append(copy)
		return result
	var base: Color = main_color(def)
	for part: Dictionary in def.parts:
		var color: Color = part["color"]
		var close: bool = absf(color.r - base.r) + absf(color.g - base.g) + absf(color.b - base.b) < 0.12 \
				or (base.s > 0.2 and color.s > 0.2 and absf(color.h - base.h) < 0.035)
		if close:
			var copy: Dictionary = part.duplicate()
			copy["color"] = Color.from_hsv(target.h, target.s,
					clampf(target.v * color.v / maxf(base.v, 0.05), 0.0, 1.0), color.a)
			result.append(copy)
		else:
			result.append(part)
	return result


## Vida enquanto está em uso: a tela pisca, o chuveiro e a banheira soltam água.
func set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	if _effect == null and on and _def != null and ("shower" in _def.tags or "bath" in _def.tags or "water" in _def.tags):
		_effect = _water("shower" in _def.tags)
		add_child(_effect)
	if _effect != null:
		_effect.emitting = on
	if _def != null and ("tv" in _def.tags or "computer" in _def.tags):
		if _screens.is_empty():
			for node: Node in get_children():
				var mesh := node as MeshInstance3D
				if mesh != null and mesh.has_meta(&"keep"):
					var color: Color = (mesh.material_override as StandardMaterial3D).albedo_color
					if color.b > 0.8 and color.r < 0.75:
						_screens.append(mesh)
		for screen: MeshInstance3D in _screens:
			if not on:
				screen.material_override = ShapeFactory.material(Color("#9fdcff"), 0.3)
		set_process(on and not _screens.is_empty())


func _process(_delta: float) -> void:
	if not _active or _screens.is_empty():
		return
	var step: int = int(Time.get_ticks_msec() / 260.0)
	var color := Color.from_hsv(fposmod(0.55 + (step % 7) * 0.05, 1.0), 0.45, 0.95)
	for screen: MeshInstance3D in _screens:
		screen.material_override = ShapeFactory.material(color, 0.6)


func _water(high: bool) -> CPUParticles3D:
	var drops := CPUParticles3D.new()
	drops.amount = 40
	drops.lifetime = 0.6 if high else 1.2
	drops.mesh = ShapeFactory.sphere(0.018, 0.07 if high else 0.036)
	drops.material_override = ShapeFactory.material(Color(0.7, 0.88, 1.0, 0.8))
	drops.position = Vector3(0, 1.8, -0.1) if high else Vector3(0, 0.55, 0)
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(0.08, 0.02, 0.08) if high else Vector3(0.6, 0.02, 0.25)
	drops.direction = Vector3(0, -1, 0) if high else Vector3.UP
	drops.spread = 14.0
	drops.gravity = Vector3(0, -4.0, 0) if high else Vector3(0, 0.25, 0)
	drops.initial_velocity_min = 0.2 if high else 0.05
	drops.initial_velocity_max = 0.8 if high else 0.15
	return drops


## Caixa local que envolve o visual (para o clique).
func bounds() -> AABB:
	var box := AABB()
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.is_in_group(&"contact_shadow"):
			continue
		var part: AABB = mesh.transform * mesh.mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


func _build_part(part: Dictionary) -> MeshInstance3D:
	var size: Vector3 = part["size"]
	var mesh: Mesh
	match str(part["shape"]):
		"cylinder":
			# size = [diâmetro do topo, altura, diâmetro da base]
			mesh = ShapeFactory.cylinder(size.x * 0.5, size.z * 0.5, size.y)
		"sphere":
			mesh = ShapeFactory.sphere(size.x * 0.5, size.y)
		_:
			mesh = ShapeFactory.rounded_box(size, part["round"])
	return ShapeFactory.instance(mesh, part["color"], part["pos"], part["glow"])
