class_name CharacterAssets
extends RefCounted
## Malhas feitas no Blender (tools/blender/make_characters.py): cabelos e mãos.
## A cor do cabelo vem pintada nos vértices: R = tom (x 0,7), G = mecha colorida.

const PATH := "res://assets/characters/%s.glb"
const TONE := 0.7

static var _source: Dictionary[String, Mesh] = {}
static var _painted: Dictionary[String, ArrayMesh] = {}


## A malha do arquivo, ou null se ele não existir.
static func mesh(name: String) -> Mesh:
	if not _source.has(name):
		var found: Mesh = null
		var scene: PackedScene = load(PATH % name) as PackedScene
		if scene != null:
			var root: Node = scene.instantiate()
			var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
			if root is MeshInstance3D:
				nodes.append(root)
			if not nodes.is_empty():
				found = (nodes[0] as MeshInstance3D).mesh
			root.free()
		_source[name] = found
	return _source[name]


## Cabelo já colorido. `streak` com alfa 0 = sem mechas.
static func hair(style: String, color: Color, streak: Color) -> ArrayMesh:
	var key: String = "%s:%s:%s" % [style, color.to_html(), streak.to_html()]
	if not _painted.has(key):
		var source: Mesh = mesh("hair_" + style)
		if source == null:
			return null
		var arrays: Array = source.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i: int in colors.size():
			var mark: Color = colors[i]
			var base: Color = streak if streak.a > 0.0 and mark.g > 0.5 else color
			var tone: float = mark.r / TONE
			# Clarear mistura com branco: cabelo preto também ganha brilho.
			var shaded: Color = base.lightened((tone - 1.0) * 0.28) if tone > 1.0 else base.darkened((1.0 - tone) * 1.5)
			colors[i] = Color(shaded, 1.0)
		arrays[Mesh.ARRAY_COLOR] = colors
		var built := ArrayMesh.new()
		built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_painted[key] = built
	return _painted[key]


static func hair_material(color: Color) -> StandardMaterial3D:
	var key: String = "hair:" + color.to_html()
	if not ShapeFactory._materials.has(key):
		var material: StandardMaterial3D = ShapeFactory.person(color, 0.0034).duplicate()
		material.albedo_color = Color.WHITE
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.95
		material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		material.emission_energy_multiplier = 0.04
		ShapeFactory._materials[key] = material
	return ShapeFactory._materials[key]
