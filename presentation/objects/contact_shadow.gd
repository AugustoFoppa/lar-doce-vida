class_name ContactShadow
extends RefCounted
## Sombra de contato: mancha escura e suave no chão, sob móveis e moradores.

static var _material: StandardMaterial3D


static func create(size: Vector2, height: float = 0.014) -> MeshInstance3D:
	var quad := PlaneMesh.new()
	quad.size = size
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.material_override = material()
	node.position.y = height
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group(&"contact_shadow")
	return node


static func material() -> StandardMaterial3D:
	if _material == null:
		var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		for y: int in 64:
			for x: int in 64:
				var p := Vector2(x + 0.5, y + 0.5) / 32.0 - Vector2.ONE
				# Quadrado arredondado: acompanha a forma dos móveis.
				var d: float = pow(pow(absf(p.x), 4.0) + pow(absf(p.y), 4.0), 0.25)
				image.set_pixel(x, y, Color(0.18, 0.12, 0.12, 0.34 * (1.0 - smoothstep(0.45, 1.0, d))))
		_material = StandardMaterial3D.new()
		_material.albedo_texture = ImageTexture.create_from_image(image)
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.render_priority = -1
	return _material
