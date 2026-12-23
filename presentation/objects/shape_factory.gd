class_name ShapeFactory
extends RefCounted
## Malhas simples (com cantos arredondados) para móveis e personagens.

static var _materials: Dictionary[String, StandardMaterial3D] = {}
static var _boxes: Dictionary[Vector4, ArrayMesh] = {}


static func material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var key: String = "%s:%.2f" % [color.to_html(), glow]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.85
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		if color.a < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow > 0.0:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = glow
		else:
			# Pinceladas suaves: nada de cor completamente chapada.
			mat.albedo_texture = PaintedTextures.grain()
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3.ONE * 1.3
		_materials[key] = mat
	return _materials[key]


## Contorno: casco invertido um pouco maior, na cor escurecida.
static func outline(color: Color, width: float) -> StandardMaterial3D:
	var line: Color = Color(color.r * 0.42, color.g * 0.34, color.b * 0.34)
	var key: String = "line:%s:%.4f" % [line.to_html(), width]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = line
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
		mat.grow = true
		mat.grow_amount = width
		_materials[key] = mat
	return _materials[key]


## Material de gente (e bicho): luz em degraus suaves e contorno.
## `pattern` = estampa de PaintedTextures ("" = lisa); `line` = largura do contorno.
static func person(color: Color, line: float = 0.0055, pattern: String = "", second: Color = Color.WHITE) -> StandardMaterial3D:
	var key: String = "p:%s:%.4f:%s:%s" % [color.to_html(), line, pattern, second.to_html()]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.6
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		# Um resto de cor própria para a sombra não ficar cinza.
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.07
		if color.a < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if not pattern.is_empty():
			mat.albedo_color = Color.WHITE
			mat.albedo_texture = PaintedTextures.fabric(pattern, color, second)
			mat.uv1_triplanar = true
			mat.uv1_scale = Vector3.ONE * 3.3
		if line > 0.0:
			mat.next_pass = outline(color, line)
		_materials[key] = mat
	return _materials[key]


## Estofado, cortina e tapete: material de cenário com estampa (sem contorno).
static func cloth(color: Color, pattern: String, second: Color = Color.WHITE, scale: float = 2.0) -> StandardMaterial3D:
	var key: String = "c:%s:%s:%s:%.2f" % [color.to_html(), pattern, second.to_html(), scale]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.roughness = 0.95
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		mat.albedo_texture = PaintedTextures.fabric(pattern, color, second)
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE * scale
		_materials[key] = mat
	return _materials[key]


## Sólido por anéis: cada anel é [y, meia largura, frente, trás, centro x, centro z].
## `pleats` > 0 ondula a borda (pregas de saia e cortina).
## Com `bend_y`, os vértices ganham pesos de dois ossos (0 acima, 1 abaixo da
## junta), com transição de ± `blend`: braços e pernas dobram sem emenda.
static func loft(rings: Array, segments: int = 24, pleats: int = 0, pleat_depth: float = 0.0, bend_y: float = INF,
		blend: float = 0.06) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for ring: Array in rings:
		var cx: float = float(ring[4]) if ring.size() > 4 else 0.0
		var cz: float = float(ring[5]) if ring.size() > 5 else 0.0
		for s: int in segments:
			var a: float = TAU * s / segments
			var c: float = cos(a)
			var fold: float = 1.0 + (pleat_depth * sin(a * pleats) if pleats > 0 else 0.0)
			if bend_y != INF:
				_bone(tool, float(ring[0]), bend_y, blend)
			tool.add_vertex(Vector3(cx + sin(a) * float(ring[1]) * fold,
					float(ring[0]), cz + c * float(ring[2] if c >= 0.0 else ring[3]) * fold))
	var count: int = rings.size()
	for i: int in count - 1:
		for s: int in segments:
			var a: int = i * segments + s
			var b: int = i * segments + (s + 1) % segments
			for index: int in [a, a + segments, b, b, a + segments, b + segments]:
				tool.add_index(index)
	# Tampas.
	var base: int = count * segments
	for end: int in [0, count - 1]:
		var ring: Array = rings[end]
		if bend_y != INF:
			_bone(tool, float(ring[0]), bend_y, blend)
		tool.add_vertex(Vector3(float(ring[4]) if ring.size() > 4 else 0.0, float(ring[0]),
				float(ring[5]) if ring.size() > 5 else 0.0))
	for s: int in segments:
		var next: int = (s + 1) % segments
		for index: int in [base, s, next]:
			tool.add_index(index)
		var top: int = (count - 1) * segments
		for index: int in [base + 1, top + next, top + s]:
			tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


static func _bone(tool: SurfaceTool, y: float, bend_y: float, blend: float) -> void:
	var lower: float = clampf((bend_y + blend - y) / (2.0 * blend), 0.0, 1.0)
	tool.set_bones(PackedInt32Array([0, 1, 0, 0]))
	tool.set_weights(PackedFloat32Array([1.0 - lower, lower, 0.0, 0.0]))


## Tubo achatado e afilado ao longo de pontos (mechas, caules, alças).
## `widths` = meia largura em cada ponto; `flat` = espessura / largura;
## a face achatada olha para longe de `center`.
static func tube(points: PackedVector3Array, widths: PackedFloat32Array, flat: float = 0.5,
		center: Vector3 = Vector3.ZERO, segments: int = 8) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	# Curva suave entre os pontos dados.
	if points.size() > 2:
		var soft := PackedVector3Array()
		var thick := PackedFloat32Array()
		for i: int in points.size() - 1:
			var p0: Vector3 = points[maxi(i - 1, 0)]
			var p3: Vector3 = points[mini(i + 2, points.size() - 1)]
			for k: int in 3:
				var t: float = k / 3.0
				soft.append(points[i].cubic_interpolate(points[i + 1], p0, p3, t))
				thick.append(lerpf(widths[i], widths[i + 1], t))
		soft.append(points[points.size() - 1])
		thick.append(widths[widths.size() - 1])
		points = soft
		widths = thick
	var count: int = points.size()
	for i: int in count:
		var along: Vector3 = (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		var out: Vector3 = points[i] - center
		out = (out - along * out.dot(along)).normalized()
		if out.length_squared() < 0.5:
			out = along.cross(Vector3.RIGHT).normalized()
		var side: Vector3 = out.cross(along).normalized()
		for s: int in segments:
			var a: float = TAU * s / segments
			tool.add_vertex(points[i] + (side * sin(a) + out * cos(a) * flat) * widths[i])
	for i: int in count - 1:
		for s: int in segments:
			var a: int = i * segments + s
			var b: int = i * segments + (s + 1) % segments
			for index: int in [a, a + segments, b, b, a + segments, b + segments]:
				tool.add_index(index)
	var base: int = count * segments
	tool.add_vertex(points[0])
	tool.add_vertex(points[count - 1])
	for s: int in segments:
		var next: int = (s + 1) % segments
		for index: int in [base, s, next]:
			tool.add_index(index)
		var top: int = (count - 1) * segments
		for index: int in [base + 1, top + next, top + s]:
			tool.add_index(index)
	tool.generate_normals()
	return tool.commit()


static func instance(mesh: Mesh, color: Color, position: Vector3 = Vector3.ZERO, glow: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material(color, glow)
	node.position = position
	return node


static func sphere(radius: float, height: float = -1.0) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0 if height < 0.0 else height
	mesh.radial_segments = 24
	mesh.rings = 12
	return mesh


static func capsule(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(height, radius * 2.0)
	mesh.radial_segments = 16
	mesh.rings = 6
	return mesh


static func cylinder(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	return mesh


## Sólido de revolução: `profile` = pontos (raio, altura) de baixo para cima,
## `depth` achata em Z. Usado no tronco e nos membros dos personagens.
static func lathe(profile: PackedVector2Array, depth: float = 1.0, segments: int = 24) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = profile.size()
	for i: int in count:
		var before: Vector2 = profile[maxi(i - 1, 0)]
		var after: Vector2 = profile[mini(i + 1, count - 1)]
		var tangent: Vector2 = (after - before).normalized()
		for s: int in segments + 1:
			var angle: float = TAU * s / segments
			var dir := Vector3(sin(angle), 0, cos(angle))
			tool.set_normal(Vector3(dir.x * tangent.y, -tangent.x, dir.z * tangent.y / maxf(depth, 0.1)).normalized())
			tool.add_vertex(Vector3(dir.x * profile[i].x, profile[i].y, dir.z * profile[i].x * depth))
	var row: int = segments + 1
	for i: int in count - 1:
		for s: int in segments:
			var a: int = i * row + s
			for index: int in [a, a + row, a + 1, a + 1, a + row, a + row + 1]:
				tool.add_index(index)
	return tool.commit()


## Membro afinando: ponta de cima em y=0, de baixo em y=-length, ambas redondas.
static func limb(top: float, bottom: float, length: float) -> ArrayMesh:
	var profile := PackedVector2Array()
	for i: int in 5:
		var a: float = -PI * 0.5 + PI * 0.5 * i / 4.0
		profile.append(Vector2(cos(a) * bottom, -length + sin(a) * bottom))
	for i: int in 5:
		var a: float = PI * 0.5 * i / 4.0
		profile.append(Vector2(cos(a) * top, sin(a) * top))
	return lathe(profile, 1.0, 14)


## Calota de cabelo: esfera cortada por uma linha lisa (ângulo desde o topo, em
## graus, na frente, nos lados e atrás), com a borda virada para dentro.
static func hair_cap(radius: float, front: float, side: float, back: float, bulge: float = 0.0) -> ArrayMesh:
	const SEGMENTS := 40
	const RINGS := 14
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: int in RINGS + 3:
		for s: int in SEGMENTS + 1:
			var a: float = TAU * s / SEGMENTS
			var c: float = cos(a)
			var limit: float = deg_to_rad(lerpf(side, front, smoothstep(0.0, 0.85, c)) if c >= 0.0
					else lerpf(side, back, smoothstep(0.0, 0.9, -c)))
			var t: float = limit * minf(float(ring) / RINGS, 1.0)
			# Os dois anéis extras dobram a borda para dentro da cabeça.
			var tuck: float = maxf(float(ring - RINGS), 0.0) / 2.0
			var swell: float = 1.0 + bulge * maxf(c, 0.0) * sin(minf(t * 2.2, PI))
			var reach: float = radius * swell * (1.0 - 0.075 * tuck)
			t += deg_to_rad(2.0) * tuck
			var dir := Vector3(sin(a) * sin(t), cos(t), c * sin(t))
			tool.set_normal(dir)
			tool.add_vertex(dir * reach)
	var row: int = SEGMENTS + 1
	for ring: int in RINGS + 2:
		for s: int in SEGMENTS:
			var i: int = ring * row + s
			for index: int in [i, i + 1, i + row, i + 1, i + row + 1, i + row]:
				tool.add_index(index)
	return tool.commit()


## Caixa com cantos arredondados (raio limitado à metade do menor lado).
static func rounded_box(size: Vector3, radius: float) -> Mesh:
	var half: Vector3 = size * 0.5
	var r: float = minf(radius, minf(half.x, minf(half.y, half.z)))
	if r <= 0.001:
		var box := BoxMesh.new()
		box.size = size
		return box
	var key := Vector4(size.x, size.y, size.z, r)
	if _boxes.has(key):
		return _boxes[key]
	var inner: Vector3 = half - Vector3.ONE * r
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis: int in 3:
		for side: float in [-1.0, 1.0]:
			_add_face(tool, axis, side, half, inner, r)
	# Indexada: ao juntar malhas (Props.merge), uma sem índices some no meio das outras.
	tool.index()
	_boxes[key] = tool.commit()
	return _boxes[key]


static func _add_face(tool: SurfaceTool, axis: int, side: float, half: Vector3, inner: Vector3, r: float) -> void:
	var u_axis: int = (axis + 1) % 3
	var v_axis: int = (axis + 2) % 3
	var u_steps: Array[float] = _steps(half[u_axis], r)
	var v_steps: Array[float] = _steps(half[v_axis], r)
	for i: int in u_steps.size() - 1:
		for j: int in v_steps.size() - 1:
			var quad: Array[Vector2] = [
				Vector2(u_steps[i], v_steps[j]), Vector2(u_steps[i + 1], v_steps[j]),
				Vector2(u_steps[i + 1], v_steps[j + 1]), Vector2(u_steps[i], v_steps[j + 1]),
			]
			# Godot usa ordem horária para faces da frente.
			var order: PackedInt32Array = [0, 2, 1, 0, 3, 2]
			if side < 0.0:
				order = [0, 1, 2, 0, 2, 3]
			for k: int in order:
				var p := Vector3.ZERO
				p[axis] = half[axis] * side
				p[u_axis] = quad[k].x
				p[v_axis] = quad[k].y
				var core: Vector3 = p.clamp(-inner, inner)
				var normal: Vector3 = (p - core).normalized()
				tool.set_normal(normal)
				tool.add_vertex(core + normal * r)


static func _steps(half: float, r: float) -> Array[float]:
	var inner: float = half - r
	return [-half, -inner - r * 0.6, -inner, inner, inner + r * 0.6, half]
