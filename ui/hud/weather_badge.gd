class_name WeatherBadge
extends Button
## Estação, tempo e temperatura ao lado do relógio. O clique mostra a previsão.

const SEASON_COLORS: Dictionary[String, Color] = {"spring": Color("#f4a6b8"), "summer": Color("#f2c14e"),
		"autumn": Color("#e07f2f"), "winter": Color("#8ecae6")}

var _popup := PopupPanel.new()
var _forecast: Label
var _weather: Dictionary = {}


func _init() -> void:
	name = "weather_badge"
	focus_mode = Control.FOCUS_NONE
	add_theme_font_size_override("font_size", 12)
	custom_minimum_size = Vector2(70, 24)


func _ready() -> void:
	_popup.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, 12, 2, 12))
	_forecast = UiTheme.label("", 15)
	_popup.add_child(_forecast)
	add_child(_popup)
	pressed.connect(_show_forecast)


func _process(_delta: float) -> void:
	var climate: Climate = SimWorld.sim.climate
	var now: Dictionary = climate.today()
	if now != _weather:
		_weather = now
		text = "     %d°" % int(now["temp"])
		tooltip_text = describe(climate, SimWorld.sim.day())
		queue_redraw()


static func describe(climate: Climate, day: int) -> String:
	var weather: Dictionary = climate.weather(day)
	var text: String = "%s, dia %d • %s, %d °C" % [climate.season_data(day)["name"], climate.day_of_season(day),
			climate.rules()["sky_names"][weather["sky"]], int(weather["temp"])]
	var holiday: Dictionary = climate.holiday(day)
	if not holiday.is_empty():
		text += " • " + str(holiday["name"])
	return text


func _show_forecast() -> void:
	var day: int = SimWorld.sim.day()
	_forecast.text = "Hoje: %s\nAmanhã: %s" % [describe(SimWorld.sim.climate, day), describe(SimWorld.sim.climate, day + 1)]
	_popup.reset_size()
	var at: Vector2 = get_screen_position()
	_popup.popup(Rect2i(Vector2i(int(at.x) - 260, int(at.y) - 66), Vector2i(360, 56)))


## Bolinha da estação com o desenho do tempo.
func _draw() -> void:
	if _weather.is_empty():
		return
	var center := Vector2(14, size.y * 0.5)
	draw_circle(center, 9.0, SEASON_COLORS.get(str(_weather["season"]), Color.GRAY))
	draw_arc(center, 9.0, 0.0, TAU, 24, UiTheme.COCOA, 1.5)
	match str(_weather["sky"]):
		"sunny":
			draw_circle(center, 5.0, Color("#fff4e2"))
			for i: int in 8:
				var ray: Vector2 = Vector2.from_angle(i * TAU / 8.0)
				draw_line(center + ray * 7.0, center + ray * 10.5, Color("#fff4e2"), 2.0)
		"snow":
			for i: int in 3:
				var ray: Vector2 = Vector2.from_angle(i * TAU / 6.0) * 9.0
				draw_line(center - ray, center + ray, Color.WHITE, 2.0)
		_:
			for blob: Vector3 in [Vector3(-4, -1, 4.5), Vector3(2, -3, 5.5), Vector3(5, 0, 3.5)]:
				draw_circle(center + Vector2(blob.x, blob.y), blob.z, Color.WHITE)
			if str(_weather["sky"]) == "rain":
				for i: int in 3:
					var x: float = center.x - 5.0 + i * 5.0
					draw_line(Vector2(x, center.y + 5), Vector2(x - 2, center.y + 10), Color("#3f5f8a"), 2.0)
