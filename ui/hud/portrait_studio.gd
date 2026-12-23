class_name PortraitStudio
extends RefCounted
## Retratos tirados do próprio boneco 3D: um palco pequeno por aparência,
## desenhado uma vez e guardado.

const SIZE := 96
const MAX_CACHED := 40

static var _cache: Dictionary[String, SubViewport] = {}


## Textura do retrato; null sem janela (testes).
static func portrait(host: Node, appearance: CharacterAppearance, age: String, mood: String) -> Texture2D:
	if DisplayServer.get_name() == "headless" or not host.is_inside_tree():
		return null
	var key: String = "%d|%s|%s" % [JSON.stringify(appearance.to_dict()).hash(), age, mood]
	if not _cache.has(key) or not is_instance_valid(_cache[key]):
		if _cache.size() >= MAX_CACHED:
			var oldest: String = _cache.keys()[0]
			if is_instance_valid(_cache[oldest]):
				_cache[oldest].queue_free()
			_cache.erase(oldest)
		_cache[key] = _studio(appearance, age, mood)
		host.get_tree().root.add_child.call_deferred(_cache[key])
	return _cache[key].get_texture()


static func _studio(appearance: CharacterAppearance, age: String, mood: String) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e9e2f0")
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 32, 0)
	sun.light_color = Color("#fff1dc")
	viewport.add_child(sun)
	var rig := CharacterRig.new(appearance)
	var scales: Dictionary = ContentDB.config("config.creator").get("age_scale", {})
	rig.set_age(age, float(scales.get(age, 1.0)))
	var moods: Dictionary = ContentDB.config("config.mood").get("emotions", {})
	for id: String in moods:
		if str((moods[id] as Dictionary).get("tone", "")) == mood:
			rig.set_expression((moods[id] as Dictionary).get("face", {}))
			break
	rig.set_process(false)
	rig.play(&"idle", true)
	viewport.add_child(rig)
	var head: float = rig.head_height()
	var camera := Camera3D.new()
	camera.fov = 18.0
	camera.position = Vector3(0.22, head + 0.02, 1.45)
	camera.look_at_from_position(camera.position, Vector3(0, head - 0.015, 0), Vector3.UP)
	viewport.add_child(camera)
	return viewport
