class_name DayNight
extends Node
## Luz do dia conforme a hora do jogo (data/config/art.json): cor, força e
## altura do sol (lua à noite), luz ambiente, céu, lâmpadas e janelas.

var sun: DirectionalLight3D
var fill: DirectionalLight3D  ## sem sombra, segue a força do sol
var environment: Environment
var lot_view: LotView

var _sky: ProceduralSkyMaterial
var _last_key: int = -1
## Só para a foto: hora (>= 0) e céu escolhidos; não mexem na simulação.
var hour_override: float = -1.0
var sky_override: String = ""
var overridden: bool = false


## Valores interpolados na hora (0 a 24).
static func sample(keys: Array, hour: float) -> Dictionary:
	for i: int in keys.size() - 1:
		var a: Dictionary = keys[i]
		var b: Dictionary = keys[i + 1]
		if hour >= float(a["hour"]) and hour <= float(b["hour"]):
			var t: float = (hour - float(a["hour"])) / maxf(float(b["hour"]) - float(a["hour"]), 0.001)
			var result: Dictionary = {}
			for key: String in ["sun", "ambient", "sky", "horizon"]:
				result[key] = Color(str(a[key])).lerp(Color(str(b[key])), t)
			for key: String in ["sun_energy", "ambient_energy", "lamps", "elevation"]:
				result[key] = lerpf(float(a[key]), float(b[key]), t)
			return result
	return {}


## O sol nasce de um lado (−60°) e se põe do outro (+60°).
static func azimuth(hour: float) -> float:
	if hour >= 5.0 and hour <= 20.0:
		return clampf(lerpf(-60.0, 60.0, (hour - 6.0) / 12.0), -70.0, 70.0)
	return lerpf(-45.0, 25.0, fposmod(hour - 20.0, 24.0) / 9.0)


func setup_sky() -> void:
	_sky = ProceduralSkyMaterial.new()
	_sky.sun_angle_max = 0.0
	_sky.sky_curve = 0.12
	_sky.ground_curve = 0.05
	_sky.sky_cover = _clouds()
	_sky.sky_cover_modulate = Color(1, 0.97, 0.93, 0.75)
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED


func _process(_delta: float) -> void:
	var art: Dictionary = ContentDB.config("config.art")
	var climate: Climate = SimWorld.sim.climate
	var hour: float = fposmod(SimWorld.sim.minute, 1440.0) / 60.0
	var sky: String = sky_override if overridden else climate.sky()
	if overridden and hour_override >= 0.0:
		hour = hour_override
	# Verão tem dia comprido; inverno, curto.
	var shift: float = float(climate.season_data(SimWorld.sim.day()).get("day_shift", 0.0))
	var key: int = hash("%d:%.2f:%s" % [SimWorld.sim.minute, hour, sky])
	if key == _last_key:
		return
	_last_key = key
	var light: Dictionary = sample(art.get("keys", []), clampf(hour + shift if hour < 12.0 else hour - shift, 0.0, 24.0))
	if light.is_empty():
		return
	var cloud: Dictionary = (art.get("skies", {}) as Dictionary).get(sky, {})
	if not cloud.is_empty():
		light["sun_energy"] = float(light["sun_energy"]) * float(cloud["sun_factor"])
		for name_: String in ["sky", "horizon"]:
			light[name_] = (light[name_] as Color).lerp(Color(str(cloud["sky"])) * (light[name_] as Color).v, float(cloud["mix"]))
	sun.light_color = light["sun"]
	sun.light_energy = light["sun_energy"]
	# O sol vem de trás da casa: entra pelas janelas e desenha o piso.
	sun.rotation_degrees = Vector3(-float(light["elevation"]), 200.0 + azimuth(hour) * 0.7, 0.0)
	if fill != null:
		var data: Dictionary = art.get("fill", {})
		fill.light_color = Color(str(data.get("color", "#FFE9D2")))
		fill.light_energy = float(data.get("energy", 0.25)) * clampf(float(light["sun_energy"]), 0.0, 1.0)
	environment.ambient_light_color = light["ambient"]
	environment.ambient_light_energy = light["ambient_energy"]
	var horizon: Color = light["horizon"]
	if _sky != null:
		_sky.sky_top_color = light["sky"]
		_sky.sky_horizon_color = horizon
		_sky.ground_horizon_color = horizon
		_sky.ground_bottom_color = horizon
	environment.background_color = horizon
	environment.fog_light_color = horizon
	lot_view.set_lamps(light["lamps"])
	WallView.set_window_glow(Color(str(art.get("window_glow", "#FFD98A"))), float(light["lamps"]))


## Nuvens fofas geradas por ruído (só a parte de cima do céu).
static func _clouds() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var image := Image.create(512, 256, false, Image.FORMAT_RGBA8)
	for y: int in 256:
		for x: int in 512:
			# Amostra num cilindro para a emenda não aparecer.
			var a: float = TAU * x / 512.0
			var n: float = noise.get_noise_3d(cos(a) * 110.0, y * 2.6, sin(a) * 110.0)
			var alpha: float = smoothstep(0.02, 0.38, n) * smoothstep(127.0, 112.0, float(y))
			image.set_pixel(x, y, Color(alpha, alpha, alpha, alpha))
	return ImageTexture.create_from_image(image)
