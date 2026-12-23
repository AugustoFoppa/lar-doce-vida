class_name CharacterBody
extends RefCounted
## Corpo e roupa: sólidos por anéis presos nas articulações. Braços e pernas são
## uma malha só, com dois ossos (dobram sem emenda no cotovelo e no joelho); o
## rig copia a rotação do cotovelo/joelho para o osso de baixo.

const LONG_SLEEVES: Array[String] = ["sweater", "shirt", "hoodie", "jacket", "stripes", "sweatshirt",
		"striped_sweater", "blazer", "pajama"]
const NO_SLEEVES: Array[String] = ["tank", "sport_tank", "swimsuit"]
const LOOSE: Array[String] = ["sweater", "hoodie", "jacket", "sweatshirt", "striped_sweater", "pajama"]
const LIGHT := Color("#f6ead6")


## Devolve os membros com pele: [{"skeleton": Skeleton3D, "joint": Node3D}].
static func build(joints: Dictionary[StringName, Node3D], a: CharacterAppearance, w: float, pregnant: bool) -> Array[Dictionary]:
	var bends: Array[Dictionary] = []
	var is_dress: bool = a.top == "dress"
	var skirt: bool = is_dress or a.bottom in ["skirt", "long_skirt", "mini_skirt"]
	var skin: Material = ShapeFactory.person(a.skin_color)
	var top: Material = _top_material(a)
	var lower: Material = top if is_dress else _bottom_material(a)
	var torso: Node3D = joints[&"torso"]
	var hips: Node3D = joints[&"hips"]
	var loose: float = 1.07 if a.top in LOOSE else 1.0
	var broad: float = 1.0 + 0.13 * a.slider("shoulders")
	var wide_hips: float = 1.0 + 0.14 * a.slider("hips")

	# Bacia.
	_part(hips, ShapeFactory.loft(_scaled([
		[-0.095, 0.03, 0.03, 0.035], [-0.07, 0.105, 0.064, 0.075], [-0.03, 0.15, 0.09, 0.105],
		[0.02, 0.152, 0.093, 0.104], [0.07, 0.13, 0.085, 0.082], [0.115, 0.118, 0.079, 0.073],
	], w * wide_hips)), lower)
	# Tronco, da cintura à base do pescoço.
	var shape: Array = [
		[-0.015, 0.121, 0.082, 0.076], [0.07, 0.117, 0.083, 0.074], [0.16, 0.13, 0.093, 0.08],
		[0.24, 0.146, 0.11, 0.088], [0.31, 0.162, 0.106, 0.093], [0.37, 0.172, 0.09, 0.09],
		[0.415, 0.166, 0.072, 0.079], [0.447, 0.12, 0.059, 0.066], [0.478, 0.052, 0.046, 0.05],
	]
	for i: int in shape.size():
		var ring: Array = shape[i]
		if i <= 3:
			ring[1] *= loose * (wide_hips if i == 0 else 1.0)
			ring[2] *= loose
			ring[3] *= loose
		elif i <= 7:
			ring[1] *= broad
	if pregnant:
		for i: int in [0, 1, 2, 3]:
			shape[i][2] += [0.035, 0.09, 0.085, 0.03][i]
	if a.top == "cropped" and not pregnant:
		# Barriga de fora: pele até as costelas, a blusa por cima.
		_part(torso, ShapeFactory.loft(_scaled(shape.slice(0, 4), w), 28), skin)
		var upper: Array = shape.slice(2)
		upper[0] = [0.15, shape[2][1] * 1.06, shape[2][2] * 1.07, shape[2][3] * 1.07]
		_part(torso, ShapeFactory.loft(_scaled(upper, w), 28), top)
	else:
		_part(torso, ShapeFactory.loft(_scaled(shape, w), 28), top)
	# Pescoço.
	_part(joints[&"neck"], ShapeFactory.loft([
		[-0.04, 0.05, 0.046, 0.05], [0.0, 0.043, 0.042, 0.043], [0.07, 0.041, 0.043, 0.042], [0.11, 0.035, 0.035, 0.035],
	], 18), skin)

	for side: int in [1, -1]:
		var suffix: String = "_l" if side > 0 else "_r"
		bends.append(_arm(joints[&"shoulder" + suffix], joints[&"elbow" + suffix], a, side, skin, top, loose, sqrt(w)))
		bends.append(_leg(joints[&"hip" + suffix], joints[&"knee" + suffix], a, skin, lower, skirt, sqrt(w)))
		_shoe(joints[&"knee" + suffix], a, skin)

	if skirt:
		_skirt(hips, a, w * wide_hips, lower)
	_details(torso, hips, a, w, lower, top, skirt)
	_accessory(joints, a, w)
	return bends


static func _scaled(rings: Array, w: float) -> Array:
	var result: Array = []
	for ring: Array in rings:
		var copy: Array = ring.duplicate()
		copy[1] *= w
		copy[2] *= lerpf(1.0, w, 0.8)
		copy[3] *= lerpf(1.0, w, 0.8)
		result.append(copy)
	return result


static func _top_material(a: CharacterAppearance) -> Material:
	match a.top:
		"stripes":
			return ShapeFactory.person(a.top_color, 0.0055, "stripes", LIGHT)
		"striped_sweater":
			return ShapeFactory.person(a.top_color, 0.0055, "stripes", a.top_color.lerp(LIGHT, 0.75))
		"sweater":
			return ShapeFactory.person(a.top_color, 0.0055, "knit")
		"dress", "floral_shirt":
			return ShapeFactory.person(a.top_color, 0.0055, "floral", LIGHT)
		"shirt", "pajama":
			return ShapeFactory.person(a.top_color, 0.0055, "ticking", a.top_color.lerp(LIGHT, 0.45))
		"swimsuit":
			return ShapeFactory.person(a.top_color, 0.004)
	return ShapeFactory.person(a.top_color, 0.0055, "linen")


static func _bottom_material(a: CharacterAppearance) -> Material:
	var pattern: String = {"jeans": "denim", "overalls": "denim", "long_skirt": "floral", "skirt": "plaid",
			"mini_skirt": "plaid", "pants": "linen", "shorts": "linen", "bermuda": "linen", "cargo": "linen"}.get(a.bottom, "")
	if a.top == "pajama" and a.bottom == "pants":
		pattern = "ticking"
	return ShapeFactory.person(a.bottom_color, 0.0055, pattern, Color("#f1e6cf") if pattern != "ticking"
			else a.bottom_color.lerp(LIGHT, 0.45))


## Malha única presa a dois ossos: o de cima é a própria articulação.
static func _skinned(upper: Node3D, lower: Node3D, mesh: ArrayMesh, material: Material, length: float) -> Dictionary:
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("upper")
	skeleton.add_bone("lower")
	skeleton.set_bone_parent(1, 0)
	skeleton.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0, -length, 0)))
	skeleton.reset_bone_poses()
	upper.add_child(skeleton)
	var node: MeshInstance3D = _part(skeleton, mesh, material)
	node.skin = skeleton.create_skin_from_rest_transforms()
	node.skeleton = NodePath("..")
	return {"skeleton": skeleton, "joint": lower}


static func _arm(shoulder: Node3D, elbow: Node3D, a: CharacterAppearance, side: int, skin: Material, top: Material,
		loose: float, w: float) -> Dictionary:
	var x: float = -side * 0.008
	var bend: float = -CharacterRig.UPPER_ARM
	var long: bool = a.top in LONG_SLEEVES
	var k: float = w * loose
	var rings: Array
	if long:
		rings = [
			[-0.535, 0.026 * k, 0.026 * k, 0.026 * k], [-0.515, 0.031 * k, 0.031 * k, 0.031 * k],
			[-0.40, 0.036 * k, 0.036 * k, 0.037 * k], [-0.34, 0.0375 * k, 0.0375 * k, 0.039 * k],
			[-0.30, 0.036 * k, 0.036 * k, 0.038 * k], [-0.27, 0.036 * k, 0.036 * k, 0.038 * k],
			[-0.23, 0.037 * k, 0.037 * k, 0.039 * k], [-0.16, 0.039 * k, 0.039 * k, 0.041 * k],
			[-0.04, 0.05 * k, 0.05 * k, 0.05 * k], [0.01, 0.05 * k, 0.048 * k, 0.048 * k, x],
			[0.042, 0.022, 0.025, 0.025, x * 3.0],
		]
	else:
		rings = [
			[-0.565, 0.018, 0.021, 0.021], [-0.50, 0.022, 0.024, 0.024], [-0.40, 0.031 * w, 0.031 * w, 0.032 * w],
			[-0.34, 0.031 * w, 0.031 * w, 0.032 * w], [-0.30, 0.028 * w, 0.028 * w, 0.029 * w],
			[-0.27, 0.029 * w, 0.029 * w, 0.03 * w], [-0.22, 0.031 * w, 0.031 * w, 0.033 * w],
			[-0.16, 0.034 * w, 0.034 * w, 0.036 * w], [-0.04, 0.043 * w, 0.043 * w, 0.043 * w],
			[0.01, 0.044 * w, 0.042 * w, 0.042 * w, x], [0.038, 0.02, 0.022, 0.022, x * 3.0],
		]
	var bone: Dictionary = _skinned(shoulder, elbow, ShapeFactory.loft(rings, 16, 0, 0.0, bend, 0.055),
			top if long else skin, CharacterRig.UPPER_ARM)
	if long:
		# Punho.
		var cuff: Color = a.top_color.darkened(0.18)
		_part(elbow, ShapeFactory.cylinder(0.029 * k, 0.029 * k, 0.03), ShapeFactory.person(cuff, 0.004), Vector3(0, -0.236, 0))
	elif not a.top in NO_SLEEVES:
		_part(shoulder, ShapeFactory.loft([
			[-0.145, 0.043 * w, 0.043 * w, 0.045 * w], [-0.05, 0.05 * w, 0.05 * w, 0.05 * w],
			[0.012, 0.051 * w, 0.049 * w, 0.049 * w, x], [0.043, 0.023, 0.026, 0.026, x * 3.0],
		], 16), top)
		_part(shoulder, ShapeFactory.cylinder(0.044 * w, 0.044 * w, 0.014), ShapeFactory.person(a.top_color.darkened(0.16), 0.003),
				Vector3(0, -0.14, 0))
	return bone


static func _leg(hip: Node3D, knee: Node3D, a: CharacterAppearance, skin: Material, lower: Material, skirt: bool,
		w: float) -> Dictionary:
	var bare: bool = skirt or a.bottom in ["shorts", "bermuda", "swim_briefs"]
	var tight: float = 0.9 if a.bottom == "leggings" else (1.08 if a.bottom == "cargo" else 1.0)
	var rings: Array
	if bare:
		rings = [
			[-0.89, 0.028, 0.03, 0.03], [-0.82, 0.029, 0.03, 0.032], [-0.68, 0.041, 0.039, 0.053],
			[-0.58, 0.047, 0.043, 0.062], [-0.50, 0.045, 0.046, 0.045], [-0.44, 0.043, 0.046, 0.042],
			[-0.39, 0.046, 0.048, 0.047], [-0.30, 0.058, 0.058, 0.061], [-0.14, 0.072, 0.072, 0.077],
			[-0.02, 0.078, 0.081, 0.087], [0.04, 0.05, 0.06, 0.065],
		]
	else:
		var hem: float = {"jeans": 0.048, "pants": 0.053, "leggings": 0.033, "cargo": 0.056, "overalls": 0.054}.get(a.bottom, 0.05)
		rings = [
			[-0.865, hem, hem, hem], [-0.83, hem * 0.93, hem * 0.93, hem], [-0.69, 0.046, 0.046, 0.055],
			[-0.57, 0.049, 0.048, 0.06], [-0.50, 0.049, 0.051, 0.051], [-0.44, 0.05, 0.053, 0.05],
			[-0.38, 0.051, 0.052, 0.052], [-0.30, 0.059, 0.059, 0.062], [-0.14, 0.074, 0.074, 0.078],
			[-0.02, 0.079, 0.082, 0.088], [0.04, 0.05, 0.06, 0.065],
		]
	var bone: Dictionary = _skinned(hip, knee, ShapeFactory.loft(_scaled(rings, w * (1.0 if bare else tight)), 20, 0, 0.0,
			-CharacterRig.THIGH, 0.07), skin if bare else lower, CharacterRig.THIGH)
	if not skirt and a.bottom in ["shorts", "bermuda", "swim_briefs"]:
		var end: float = {"shorts": -0.26, "bermuda": -0.42, "swim_briefs": -0.07}[a.bottom]
		var cuff: Array = [end, 0.055, 0.056, 0.057] if end < -0.3 else [end, 0.069, 0.069, 0.073]
		_part(hip, ShapeFactory.loft(_scaled([cuff, [end * 0.62, 0.075, 0.075, 0.08], [end * 0.35, 0.08, 0.081, 0.086],
				[-0.02, 0.085, 0.088, 0.094], [0.045, 0.053, 0.063, 0.068]], w), 20), lower)
	if a.bottom == "cargo" and not skirt:
		_part(hip, ShapeFactory.rounded_box(Vector3(0.03, 0.11, 0.085), 0.012), ShapeFactory.person(a.bottom_color.darkened(0.14), 0.003),
				Vector3(signf(hip.position.x) * 0.068 * w, -0.27, 0))
	if not bare and a.bottom in ["jeans", "overalls"]:
		# Barra dobrada.
		_part(knee, ShapeFactory.cylinder(0.05 * w, 0.05 * w, 0.035), ShapeFactory.person(a.bottom_color.lightened(0.3), 0.004),
				Vector3(0, -0.405, 0))
	return bone


static func _shoe(knee: Node3D, a: CharacterAppearance, skin: Material) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0, -CharacterRig.SHIN - 0.02, 0)
	knee.add_child(holder)
	# Ao longo de Y; girado para Y virar "para a frente" e a frente do anel virar "para baixo".
	var shape := Node3D.new()
	shape.rotation.x = PI * 0.5
	holder.add_child(shape)
	var color: Material = ShapeFactory.person(a.shoe_color, 0.0045)
	var sole := Color("#f1eadd")
	var upper: Array = [[-0.066, 0.02, 0.012, 0.014], [-0.045, 0.043, 0.02, 0.045], [-0.01, 0.047, 0.022, 0.058],
			[0.035, 0.047, 0.022, 0.045], [0.09, 0.05, 0.022, 0.026], [0.135, 0.04, 0.02, 0.018], [0.152, 0.016, 0.01, 0.008]]
	var naked_foot: Array = [[-0.058, 0.018, 0.012, 0.004], [-0.04, 0.035, 0.018, 0.03], [0.02, 0.038, 0.018, 0.024],
			[0.09, 0.045, 0.018, 0.01], [0.145, 0.03, 0.016, 0.004]]
	match a.shoes:
		"barefoot":
			_part(shape, ShapeFactory.loft(naked_foot, 16), skin)
			return
		"sandals":
			_part(shape, ShapeFactory.loft(naked_foot, 16), skin)
			for z: float in [-0.005, 0.08]:
				_part(holder, ShapeFactory.cylinder(0.051, 0.051, 0.018), color, Vector3(0, -0.002, z), Vector3(PI * 0.5, 0, 0))
			sole = a.shoe_color.darkened(0.1)
		"flats":
			_part(shape, ShapeFactory.loft(naked_foot, 16), skin)
			_part(shape, ShapeFactory.loft([[-0.062, 0.022, 0.014, 0.008], [-0.04, 0.042, 0.02, 0.022], [0.02, 0.043, 0.022, 0.012],
					[0.09, 0.05, 0.022, 0.022], [0.14, 0.04, 0.02, 0.016], [0.155, 0.015, 0.01, 0.006]], 18), color)
			sole = a.shoe_color.darkened(0.35)
		"slippers":
			_part(shape, ShapeFactory.loft([[-0.07, 0.025, 0.02, 0.02], [-0.045, 0.052, 0.026, 0.045], [0.03, 0.058, 0.03, 0.045],
					[0.11, 0.064, 0.03, 0.048], [0.165, 0.03, 0.02, 0.02]], 18), color)
			_part(holder, ShapeFactory.sphere(0.022), ShapeFactory.person(LIGHT, 0.002), Vector3(0, 0.046, 0.11))
			sole = a.shoe_color.darkened(0.25)
		"formal":
			color = ShapeFactory.person(a.shoe_color.darkened(0.25), 0.0045)
			sole = a.shoe_color.darkened(0.5)
			_part(shape, ShapeFactory.loft(upper, 18), color)
		_:
			_part(shape, ShapeFactory.loft(upper, 18), color)
	_part(shape, ShapeFactory.loft([[-0.072, 0.02, 0.04, -0.012], [-0.045, 0.048, 0.044, -0.014],
			[0.03, 0.051, 0.044, -0.014], [0.095, 0.055, 0.044, -0.014], [0.14, 0.044, 0.042, -0.014],
			[0.162, 0.018, 0.034, -0.018]], 18), ShapeFactory.person(sole, 0.0045))
	if a.shoes == "boots":
		_part(knee, ShapeFactory.loft([[-0.45, 0.047, 0.05, 0.047], [-0.38, 0.047, 0.046, 0.047],
				[-0.3, 0.052, 0.05, 0.055]], 18), color)
	elif a.shoes in ["sneakers", "high_sneakers"]:
		var lace: Material = ShapeFactory.person(Color("#f7f2e8"), 0.0)
		for i: int in 3:
			_part(holder, ShapeFactory.rounded_box(Vector3(0.042, 0.006, 0.008), 0.003), lace,
					Vector3(0, 0.038 - i * 0.008, 0.03 + i * 0.023), Vector3(0.3, 0.0, 0.0))
		if a.shoes == "high_sneakers":
			_part(knee, ShapeFactory.loft([[-0.455, 0.047, 0.05, 0.047], [-0.385, 0.045, 0.046, 0.046]], 18), color)
			_part(knee, ShapeFactory.cylinder(0.048, 0.048, 0.012), lace, Vector3(0, -0.385, 0))


const SKIRT_PIVOT: float = 0.07


static func _skirt(hips: Node3D, a: CharacterAppearance, w: float, material: Material) -> void:
	var long: bool = a.bottom == "long_skirt" and a.top != "dress"
	var hem: float = -0.66 if long else (-0.36 if a.top == "dress" else (-0.2 if a.bottom == "mini_skirt" else -0.3))
	var wide: float = 0.215 if long else (0.19 if a.bottom == "mini_skirt" else 0.21)
	# Pivô na cintura: sentada, a saia acompanha as coxas (CharacterRig).
	var pivot := Node3D.new()
	pivot.name = "skirt"
	pivot.position = Vector3(0, SKIRT_PIVOT, 0)
	pivot.set_meta(&"length", SKIRT_PIVOT - hem)
	hips.add_child(pivot)
	var p: float = SKIRT_PIVOT
	_part(pivot, ShapeFactory.loft([
		[hem - p, wide * w, wide * 0.82 * w, wide * 0.82 * w], [hem * 0.55 - p, wide * 0.9 * w, 0.14 * w, 0.14 * w],
		[-0.03 - p, 0.163 * w, 0.107 * w, 0.115 * w], [0.05 - p, 0.142 * w, 0.096 * w, 0.092 * w],
		[0.115 - p, 0.124 * w, 0.085 * w, 0.079 * w],
	], 40, 10, 0.045), material)


## Gola, barra, botões, lapelas, bolsos, cinto e colar.
static func _details(torso: Node3D, hips: Node3D, a: CharacterAppearance, w: float, lower: Material, top: Material,
		skirt: bool) -> void:
	var front: float = 0.104 * lerpf(1.0, w, 0.8)
	var dark: Material = ShapeFactory.person(a.top_color.darkened(0.22), 0.0035)
	var metal: Material = ShapeFactory.person(Color("#e9b64c"), 0.0025)
	if a.top in ["shirt", "jacket", "dress", "blazer", "floral_shirt", "pajama"]:
		var collar: Color = LIGHT
		if a.top == "jacket" or a.top == "blazer":
			collar = a.top_color.darkened(0.25)
		var cloth: Material = ShapeFactory.person(collar, 0.0035)
		for side: int in [-1, 1]:
			_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.01, 0.452, 0.064), Vector3(side * 0.04, 0.428, 0.08),
					Vector3(side * 0.07, 0.4, 0.085)]), PackedFloat32Array([0.01, 0.024, 0.002]), 0.3, Vector3(0, 0.4, -0.1), 8), cloth)
	# Barra da blusa: separa visualmente a parte de cima da de baixo.
	if a.top in ["tshirt", "shirt", "floral_shirt", "pajama", "stripes", "jacket"]:
		_part(hips, ShapeFactory.loft([[0.05, 0.15 * w, 0.106 * w, 0.103 * w], [0.1, 0.136 * w, 0.096 * w, 0.092 * w]], 28),
				top if a.top != "tshirt" else ShapeFactory.person(a.top_color, 0.0035))
	elif a.top in ["sweater", "sweatshirt", "striped_sweater", "hoodie"]:
		_part(hips, ShapeFactory.loft([[0.04, 0.156 * w, 0.111 * w, 0.107 * w], [0.108, 0.141 * w, 0.099 * w, 0.095 * w]], 28), dark)
	match a.top:
		"shirt", "floral_shirt", "pajama":
			for i: int in 4:
				_part(torso, ShapeFactory.sphere(0.0085), ShapeFactory.person(LIGHT if a.top != "floral_shirt" else a.top_color.darkened(0.3), 0.002),
						Vector3(0, 0.37 - i * 0.085, front + 0.006 - (0.02 if i > 2 else 0.0) - (0.012 if i == 0 else 0.0)))
			if a.top == "pajama":
				_part(torso, ShapeFactory.rounded_box(Vector3(0.045, 0.045, 0.008), 0.004), dark, Vector3(0.07 * w, 0.29, front - 0.006),
						Vector3(0, 0.3, 0))
		"jacket", "blazer":
			_part(torso, ShapeFactory.loft([[0.16 if a.top == "blazer" else 0.0, 0.006 if a.top == "blazer" else 0.035, 0.012, 0.012, 0.0, 0.085],
					[0.22, 0.032, 0.012, 0.012, 0.0, 0.104], [0.34, 0.052, 0.012, 0.012, 0.0, 0.097],
					[0.43, 0.035, 0.012, 0.012, 0.0, 0.064]], 14), ShapeFactory.person(LIGHT, 0.003))
			if a.top == "blazer":
				for side: int in [-1, 1]:
					_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.045, 0.43, 0.075), Vector3(side * 0.055, 0.31, front + 0.006),
							Vector3(side * 0.008, 0.16, front - 0.002)]), PackedFloat32Array([0.012, 0.022, 0.004]), 0.25, Vector3(0, 0.3, -0.2), 8), dark)
				for i: int in 2:
					_part(torso, ShapeFactory.sphere(0.011), metal, Vector3(0.012, 0.13 - i * 0.07, front - 0.008))
				# Aba do paletó sobre o quadril.
				_part(hips, ShapeFactory.loft([[-0.02, 0.162 * w, 0.108 * w, 0.116 * w], [0.1, 0.133 * w, 0.09 * w, 0.085 * w]], 28), top)
		"hoodie":
			_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(-0.09, 0.42, 0.02), Vector3(-0.07, 0.43, -0.07),
					Vector3(0, 0.4, -0.105), Vector3(0.07, 0.43, -0.07), Vector3(0.09, 0.42, 0.02)]),
					PackedFloat32Array([0.012, 0.038, 0.055, 0.038, 0.012]), 0.75, Vector3(0, 0.45, 0), 10), dark)
			_part(torso, ShapeFactory.loft([[0.045, 0.085, 0.018, 0.018, 0.0, front - 0.024], [0.13, 0.065, 0.018, 0.018, 0.0, front - 0.016]], 14), dark)
			for side: int in [-1, 1]:
				_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.025, 0.43, 0.077), Vector3(side * 0.033, 0.3, front + 0.012)]),
						PackedFloat32Array([0.005, 0.005]), 1.0, Vector3(0, 0.3, -1), 6), ShapeFactory.person(LIGHT, 0.002))
		"tshirt", "stripes", "sweater", "striped_sweater", "sweatshirt", "cropped":
			_part(torso, ShapeFactory.cylinder(0.05, 0.056, 0.022), dark, Vector3(0, 0.462, 0.003))
			if a.top == "sweatshirt":
				_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(-0.04, 0.45, 0.06), Vector3(0, 0.405, front - 0.012),
						Vector3(0.04, 0.45, 0.06)]), PackedFloat32Array([0.005, 0.005, 0.005]), 0.5, Vector3(0, 0.4, -1), 6), dark)
		"tank", "sport_tank", "swimsuit":
			for side: int in [-1, 1]:
				_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.06, 0.4, 0.084), Vector3(side * 0.07, 0.455, 0.035),
						Vector3(side * 0.07, 0.455, -0.035), Vector3(side * 0.06, 0.4, -0.082)]),
						PackedFloat32Array([0.013, 0.013, 0.013, 0.013]), 0.35, Vector3(0, 0.35, 0), 6), dark)
			if a.top == "sport_tank":
				_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(-0.11 * w, 0.2, front - 0.02), Vector3(0, 0.19, front + 0.012),
						Vector3(0.11 * w, 0.2, front - 0.02)]), PackedFloat32Array([0.012, 0.014, 0.012]), 0.25, Vector3(0, 0.2, 0), 6),
						ShapeFactory.person(LIGHT, 0.0))
	if a.bottom == "overalls" and not skirt:
		_part(torso, ShapeFactory.loft([[-0.02, 0.124 * w, 0.09 * w, 0.083 * w], [0.1, 0.122 * w, 0.092 * w, 0.082 * w]], 28), lower)
		_part(torso, ShapeFactory.loft([[0.09, 0.085 * w, 0.014, 0.014, 0.0, front - 0.022], [0.17, 0.075 * w, 0.016, 0.016, 0.0, front - 0.008],
				[0.27, 0.062 * w, 0.016, 0.016, 0.0, front + 0.004]], 18), lower)
		for side: int in [-1, 1]:
			_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.055, 0.27, front + 0.012), Vector3(side * 0.07, 0.4, 0.096),
					Vector3(side * 0.072, 0.462, 0.02), Vector3(side * 0.05, 0.36, -0.096), Vector3(side * 0.03, 0.1, -0.084 * w)]),
					PackedFloat32Array([0.013, 0.013, 0.013, 0.013, 0.013]), 0.3, Vector3(0, 0.3, 0), 6), lower)
			_part(torso, ShapeFactory.sphere(0.012), metal, Vector3(side * 0.052, 0.262, front + 0.02))
	# Só com a blusa por dentro: sob uma barra o cinto disputaria o mesmo lugar.
	var waisted: bool = a.top in ["tank", "sport_tank", "cropped"]
	if waisted and a.bottom in ["jeans", "pants", "shorts", "cargo", "bermuda"] and a.top != "pajama":
		var belt: Material = ShapeFactory.person(Color("#6b4128"), 0.003)
		_part(hips, ShapeFactory.cylinder(0.122 * w, 0.124 * w, 0.03), belt, Vector3(0, 0.1, 0.002), Vector3.ZERO, Vector3(1, 1, 0.66))
		_part(hips, ShapeFactory.rounded_box(Vector3(0.03, 0.026, 0.008), 0.003), metal, Vector3(0, 0.1, 0.083 * w))
	if a.bottom in ["jeans", "pants", "shorts", "cargo", "overalls", "bermuda"] and not skirt:
		for side: int in [-1, 1]:
			# Bolsos de trás.
			_part(hips, ShapeFactory.rounded_box(Vector3(0.062, 0.06, 0.012), 0.005), lower,
					Vector3(side * 0.062 * w, -0.005, -0.102 * w), Vector3(0.12, -side * 0.45, 0))
	if a.top == "dress":
		_part(hips, ShapeFactory.cylinder(0.122 * w, 0.124 * w, 0.03), ShapeFactory.person(a.top_color.darkened(0.3), 0.003),
				Vector3(0, 0.1, 0.002), Vector3.ZERO, Vector3(1, 1, 0.66))
	if a.top in ["tshirt", "tank", "dress", "cropped"] and a.accessory != "scarf":
		# Colar com pingente.
		_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(-0.038, 0.455, 0.045), Vector3(-0.02, 0.41, front - 0.02),
				Vector3(0, 0.39, front - 0.012), Vector3(0.02, 0.41, front - 0.02), Vector3(0.038, 0.455, 0.045)]),
				PackedFloat32Array([0.003, 0.003, 0.003, 0.003, 0.003]), 1.0, Vector3(0, 0.4, -1), 5), metal)
		_part(torso, ShapeFactory.sphere(0.009), metal, Vector3(0, 0.384, front - 0.008))


## Acessórios que vão no corpo (os de cabeça ficam em CharacterHair).
static func _accessory(joints: Dictionary[StringName, Node3D], a: CharacterAppearance, w: float) -> void:
	var torso: Node3D = joints[&"torso"]
	match a.accessory:
		"scarf":
			var wool: Color = a.top_color.lerp(Color("#f2b63c"), 0.6)
			var cloth: Material = ShapeFactory.person(wool, 0.004, "knit")
			_part(torso, ShapeFactory.loft([[0.425, 0.078, 0.082, 0.08], [0.465, 0.082, 0.086, 0.084], [0.505, 0.052, 0.056, 0.056]], 24), cloth)
			_part(torso, ShapeFactory.rounded_box(Vector3(0.062, 0.2, 0.026), 0.012), cloth, Vector3(0.045, 0.33, 0.106), Vector3(-0.12, 0, 0.06))
		"backpack":
			var canvas: Color = a.bottom_color.lerp(Color("#c8553d"), 0.7)
			_part(torso, ShapeFactory.rounded_box(Vector3(0.23 * w, 0.29, 0.11), 0.05), ShapeFactory.person(canvas, 0.0045),
					Vector3(0, 0.23, -0.145 * w))
			_part(torso, ShapeFactory.rounded_box(Vector3(0.17 * w, 0.11, 0.05), 0.025), ShapeFactory.person(canvas.darkened(0.2), 0.003),
					Vector3(0, 0.16, -0.2 * w))
			for side: int in [-1, 1]:
				_part(torso, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.085, 0.36, -0.105), Vector3(side * 0.1, 0.462, -0.01),
						Vector3(side * 0.095, 0.4, 0.092), Vector3(side * 0.115, 0.2, 0.08 * w)]),
						PackedFloat32Array([0.015, 0.015, 0.015, 0.012]), 0.35, Vector3(0, 0.3, 0), 6), ShapeFactory.person(canvas.darkened(0.3), 0.002))
		"watch":
			var elbow: Node3D = joints[&"elbow_l"]
			var at := Vector3(0, -CharacterRig.FOREARM + 0.025, 0)
			_part(elbow, ShapeFactory.cylinder(0.025, 0.025, 0.022), ShapeFactory.person(Color("#4a342e"), 0.002), at)
			_part(elbow, ShapeFactory.cylinder(0.018, 0.018, 0.01), ShapeFactory.person(Color("#e9b64c"), 0.002),
					at + Vector3(0.024, 0, 0), Vector3(0, 0, PI * 0.5))


static func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3 = Vector3.ZERO, turn: Vector3 = Vector3.ZERO,
		stretch: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	node.scale = stretch
	parent.add_child(node)
	return node
