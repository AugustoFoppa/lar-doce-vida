class_name CharacterHair
extends RefCounted
## Cabelo (massa esculpida no Blender, ver CharacterAssets) e acessórios.

## Penteados volumosos: chapéu e laço ficam mais para cima.
const BIG: Array[String] = ["afro", "curly", "curly_long", "box_braids", "dreads", "double_bun", "quiff", "spiky"]
## [posição, raio] dos prendedores coloridos.
const TIES: Dictionary[String, Array] = {
	"ponytail": [[Vector3(0, 0.035, -0.122), 0.027]], "high_pony": [[Vector3(0, 0.138, -0.082), 0.03]],
	"pigtails": [[Vector3(-0.106, -0.01, -0.035), 0.025], [Vector3(0.106, -0.01, -0.035), 0.025]],
	"braid": [[Vector3(0.03, -0.292, -0.11), 0.02]],
}


static func build(head: Node3D, a: CharacterAppearance, color: Color) -> void:
	var style: String = a.hair_style
	if style == "bald":
		return
	var streak: Color = a.hair_color2 if a.streaks else Color(0, 0, 0, 0)
	var mesh: ArrayMesh = CharacterAssets.hair(style, color, streak)
	if mesh == null:
		return
	_part(head, mesh, CharacterAssets.hair_material(color)).name = "hair"
	for tie: Array in TIES.get(style, []):
		_part(head, ShapeFactory.sphere(float(tie[1]), float(tie[1]) * 1.3), ShapeFactory.person(a.top_color), tie[0])


static func accessory(head: Node3D, a: CharacterAppearance) -> void:
	var big: bool = a.hair_style in BIG
	var z: float = CharacterHead.front_z(CharacterHead.EYE_X, CharacterHead.EYE_Y)
	if a.accessory in ["hat", "cap", "beanie"]:
		# Chapéus vestem por cima do volume do cabelo.
		var holder := Node3D.new()
		holder.scale = Vector3(1.16, 1.07, 1.16)
		holder.position = Vector3(0, 0.004, -0.002)
		head.add_child(holder)
		head = holder
	match a.accessory:
		"glasses", "sunglasses":
			var frame: Material = ShapeFactory.person(Color("#3a2a24"), 0.0015)
			for side: int in [-1, 1]:
				var rim := TorusMesh.new()
				rim.inner_radius = 0.021
				rim.outer_radius = 0.0255
				var ring: MeshInstance3D = _part(head, rim, frame, Vector3(side * 0.038, CharacterHead.EYE_Y - 0.001, z + 0.016))
				ring.rotation = Vector3(PI * 0.5, 0, 0)
				ring.rotation.y = side * 0.18
				if a.accessory == "sunglasses":
					var lens: MeshInstance3D = _part(head, ShapeFactory.cylinder(0.022, 0.022, 0.004), ShapeFactory.person(Color("#2f4250"), 0.0),
							ring.position)
					lens.rotation = ring.rotation
				_part(head, ShapeFactory.tube(PackedVector3Array([Vector3(side * 0.062, -0.002, z + 0.012), Vector3(side * 0.094, 0.0, 0.045),
						Vector3(side * 0.096, -0.014, -0.012)]), PackedFloat32Array([0.0025, 0.0025, 0.0025]), 1.0, Vector3.ZERO, 5), frame)
			_part(head, ShapeFactory.rounded_box(Vector3(0.022, 0.005, 0.005), 0.002), frame, Vector3(0, CharacterHead.EYE_Y + 0.006, z + 0.022))
		"bow":
			var ribbon: Color = Color("#e2668a") if a.top_color.to_html(false) != "f4a6b8" else Color("#c8553d")
			var at := Vector3(0.075, 0.12 + (0.05 if big else 0.0), 0.04)
			for side: int in [-1, 1]:
				var wing: MeshInstance3D = _part(head, ShapeFactory.sphere(0.03), ShapeFactory.person(ribbon), at + Vector3(side * 0.028, 0, 0))
				wing.scale = Vector3(1.15, 0.75, 0.45)
				wing.rotation.z = -0.4 + side * 0.25
			_part(head, ShapeFactory.sphere(0.014), ShapeFactory.person(ribbon.darkened(0.2)), at + Vector3(0, 0, 0.008))
		"flower":
			var at := Vector3(0.098, 0.062 + (0.05 if big else 0.0), 0.062)
			for i: int in 5:
				var angle: float = TAU * i / 5.0
				_part(head, ShapeFactory.sphere(0.018), ShapeFactory.person(Color("#fff4e2"), 0.003),
						at + Vector3(cos(angle) * 0.02, sin(angle) * 0.02, 0))
			_part(head, ShapeFactory.sphere(0.013), ShapeFactory.person(Color("#f2b63c"), 0.003), at + Vector3(0, 0, 0.014))
		"hat":
			var straw: Material = ShapeFactory.person(Color("#e0b46c"), 0.004, "linen")
			var lift: float = 0.07 if big else 0.0
			_part(head, ShapeFactory.cylinder(0.19, 0.195, 0.012), straw, Vector3(0, 0.098 + lift, -0.015)).rotation.x = -0.12
			_part(head, ShapeFactory.loft([[0.096, 0.108, 0.108, 0.118], [0.155, 0.095, 0.095, 0.105], [0.18, 0.06, 0.06, 0.07]]), straw,
					Vector3(0, lift, -0.008))
			_part(head, ShapeFactory.loft([[0.1, 0.112, 0.112, 0.122], [0.128, 0.104, 0.104, 0.114]]), ShapeFactory.person(a.top_color),
					Vector3(0, lift, -0.008))
		"cap":
			var cloth: Color = a.top_color.darkened(0.1)
			var lift: float = 0.06 if big else 0.0
			_part(head, ShapeFactory.loft([[0.062, 0.114, 0.114, 0.126], [0.11, 0.1, 0.1, 0.114], [0.145, 0.066, 0.066, 0.08],
					[0.16, 0.012, 0.012, 0.012]]), ShapeFactory.person(cloth), Vector3(0, lift, -0.006))
			var brim: MeshInstance3D = _part(head, ShapeFactory.sphere(0.07, 0.016), ShapeFactory.person(cloth.darkened(0.2)),
					Vector3(0, 0.072 + lift, 0.115))
			brim.scale = Vector3(1.2, 1.0, 1.0)
		"headphones":
			var shell: Material = ShapeFactory.person(Color("#4a4458"), 0.0025)
			var pad: Material = ShapeFactory.person(a.top_color, 0.002)
			var lift: float = 0.035 if big else 0.0
			var band := PackedVector3Array()
			for i: int in 7:
				var angle: float = PI * i / 6.0
				band.append(Vector3(-cos(angle) * (0.108 + lift * 0.5), -0.004 + sin(angle) * (0.152 + lift), -0.012))
			_part(head, ShapeFactory.tube(band, PackedFloat32Array([0.008, 0.009, 0.01, 0.01, 0.01, 0.009, 0.008]), 0.6, Vector3.ZERO, 8), shell)
			for side: int in [-1, 1]:
				var cup: MeshInstance3D = _part(head, ShapeFactory.sphere(0.034), pad, Vector3(side * 0.103, -0.012, -0.008))
				cup.scale = Vector3(0.6, 1.1, 1.0)
		"headband", "bandana":
			var wide: float = 0.011 if a.accessory == "headband" else 0.02
			var cloth: Color = a.top_color.darkened(0.15) if a.accessory == "headband" else Color("#c8553d")
			var ring := PackedVector3Array()
			var lift: float = 0.052 if big else 0.034
			for i: int in 17:
				var angle: float = TAU * i / 16.0
				var y: float = 0.062 + cos(angle) * 0.032
				var p: Vector3 = CharacterHead.surface(angle, y, lift)
				ring.append(p)
			var widths := PackedFloat32Array()
			widths.resize(ring.size())
			widths.fill(wide)
			_part(head, ShapeFactory.tube(ring, widths, 0.3, Vector3(0, 0.05, 0), 6), ShapeFactory.person(cloth, 0.0025))
			if a.accessory == "bandana":
				var knot: MeshInstance3D = _part(head, ShapeFactory.sphere(0.022), ShapeFactory.person(cloth), Vector3(0, 0.03, -0.12 - lift * 0.5))
				knot.scale = Vector3(1.5, 0.9, 0.8)
		"beanie":
			var wool: Color = a.top_color.lerp(Color("#3f8f7b"), 0.5)
			var lift: float = 0.04 if big else 0.0
			_part(head, ShapeFactory.loft([[0.058, 0.118, 0.116, 0.128], [0.11, 0.11, 0.108, 0.122], [0.15, 0.078, 0.078, 0.092],
					[0.17, 0.014, 0.014, 0.016]]), ShapeFactory.person(wool, 0.004, "knit"), Vector3(0, lift, -0.008))
			_part(head, ShapeFactory.loft([[0.052, 0.122, 0.12, 0.132], [0.078, 0.122, 0.12, 0.132]]),
					ShapeFactory.person(wool.darkened(0.2)), Vector3(0, lift, -0.008))
		"flower_crown":
			var colors: Array[Color] = [Color("#fff4e2"), Color("#f4a6b8"), Color("#f2b63c"), Color("#8ecae6")]
			var lift: float = 0.052 if big else 0.032
			for i: int in 16:
				var angle: float = TAU * i / 16.0
				var p: Vector3 = CharacterHead.surface(angle, 0.076 + cos(angle) * 0.02, lift)
				_part(head, ShapeFactory.sphere(0.019), ShapeFactory.person(colors[i % 4], 0.002), p)
				_part(head, ShapeFactory.sphere(0.011), ShapeFactory.person(Color("#56714a"), 0.0), p + Vector3(0, -0.016, 0))
		"earrings":
			for side: int in [-1, 1]:
				var hoop := TorusMesh.new()
				hoop.inner_radius = 0.011
				hoop.outer_radius = 0.015
				_part(head, hoop, ShapeFactory.person(Color("#f2c14e"), 0.0015), Vector3(side * 0.097, -0.047, 0.0)).rotation.z = PI * 0.5


static func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
