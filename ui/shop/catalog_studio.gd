class_name CatalogStudio
extends RefCounted
## Miniaturas do catálogo: um palco pequeno por objeto e cor, desenhado uma vez.

const SIZE := 128
const MAX_CACHED := 160

static var _cache: Dictionary[String, SubViewport] = {}


## null sem janela (testes).
static func thumbnail(host: Node, def: ObjectDef, color: int) -> Texture2D:
	if DisplayServer.get_name() == "headless" or not host.is_inside_tree():
		return null
	var key: String = "%s:%d" % [def.id, color]
	if not _cache.has(key) or not is_instance_valid(_cache[key]):
		if _cache.size() >= MAX_CACHED:
			var oldest: String = _cache.keys()[0]
			if is_instance_valid(_cache[oldest]):
				_cache[oldest].queue_free()
			_cache.erase(oldest)
		_cache[key] = _studio(def, color)
		host.get_tree().root.add_child.call_deferred(_cache[key])
	return _cache[key].get_texture()


static func _studio(def: ObjectDef, color: int) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#A8B4D0")
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_color = Color("#FFE3B8")
	viewport.add_child(sun)
	var view := ObjectView.new()
	view.build(def, color)
	viewport.add_child(view)
	var box: AABB = view.bounds()
	var center: Vector3 = box.get_center()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(box.size.length() * 0.86, 0.4)
	var away: Vector3 = Vector3(0.55, 0.55, 1.0).normalized()
	camera.look_at_from_position(center + away * 6.0, center, Vector3.UP)
	viewport.add_child(camera)
	return viewport
