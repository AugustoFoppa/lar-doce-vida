extends Node
## Opções do jogador (user://settings.cfg) e registro dos atalhos de teclado.

const PATH := "user://settings.cfg"
const RESOLUTIONS: Array[String] = ["1280x720", "1600x900", "1920x1080"]
const SHADOWS: Array[String] = ["off", "low", "high"]

## Avisa as telas que alguma opção mudou.
signal changed()

var _config := ConfigFile.new()


func _ready() -> void:
	InputActions.ensure_registered()
	if FileAccess.file_exists(PATH):
		var err: Error = _config.load(PATH)
		if err != OK:
			push_warning("Settings: não foi possível ler %s (erro %d)" % [PATH, err])
	apply_display()


func get_value(section: String, key: String, default: Variant) -> Variant:
	return _config.get_value(section, key, default)


func set_value(section: String, key: String, value: Variant) -> void:
	_config.set_value(section, key, value)


## Guarda no disco, aplica a tela e avisa.
func option(section: String, key: String, value: Variant) -> void:
	set_value(section, key, value)
	save_settings()
	if section == "display":
		apply_display()
	changed.emit()


func save_settings() -> Error:
	return _config.save(PATH)


## Tamanho da interface, de 90% a 130%.
func ui_scale() -> float:
	return clampf(float(get_value("display", "ui_scale", 1.0)), 0.9, 1.3)


## Efeitos caros (sombra de contato, brilho, partículas).
func pretty() -> bool:
	return str(get_value("display", "quality", "pretty")) != "light"


func apply_display() -> void:
	if is_inside_tree():
		get_tree().root.content_scale_factor = ui_scale()
	if DisplayServer.get_name() == "headless" or not _config.has_section("display"):
		return
	var full: bool = bool(get_value("display", "fullscreen", false))
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	if not full:
		var parts: PackedStringArray = str(get_value("display", "resolution", RESOLUTIONS[0])).split("x")
		if parts.size() == 2:
			DisplayServer.window_set_size(Vector2i(int(parts[0]), int(parts[1])))


func reduce_motion() -> bool:
	return bool(get_value("display", "reduce_motion", false))
