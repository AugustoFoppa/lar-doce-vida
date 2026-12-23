class_name OptionsPanel
extends VBoxContainer
## Controles da tela de opções. Tudo é salvo na hora em user://settings.cfg;
## autonomia, envelhecimento e despedida valem também para a partida aberta.

var in_game: bool = false

var _grid := GridContainer.new()


func _init(p_in_game: bool) -> void:
	in_game = p_in_game


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 6)
	add_child(_grid)
	_check("fullscreen", "Tela cheia", bool(Settings.get_value("display", "fullscreen", false)),
			func(on: bool) -> void: Settings.option("display", "fullscreen", on))
	_choice("resolution", "Resolução", Settings.RESOLUTIONS,
			maxi(Settings.RESOLUTIONS.find(str(Settings.get_value("display", "resolution", "1280x720"))), 0),
			func(i: int) -> void: Settings.option("display", "resolution", Settings.RESOLUTIONS[i]))
	_choice("shadows", "Sombras", ["Desligadas", "Baixas", "Altas"],
			maxi(Settings.SHADOWS.find(str(Settings.get_value("display", "shadows", "high"))), 0),
			func(i: int) -> void: Settings.option("display", "shadows", Settings.SHADOWS[i]))
	_slider("camera_speed", "Velocidade da câmera", float(Settings.get_value("game", "camera_speed", 1.0)), 0.5, 2.0,
			func(value: float) -> void: Settings.option("game", "camera_speed", value))
	_slider("music_volume", "Música", AudioManager.volume("music"), 0.0, 1.0,
			func(value: float) -> void: _volume("music", value))
	_slider("sfx_volume", "Efeitos", AudioManager.volume("sfx"), 0.0, 1.0,
			func(value: float) -> void: _volume("sfx", value))
	_slider("voice_volume", "Vozes", AudioManager.volume("voice"), 0.0, 1.0,
			func(value: float) -> void: _volume("voice", value))
	var sim: WorldSim = SimWorld.sim
	_choice("autonomy", "Autonomia", ["Desligada", "Só necessidades", "Total"],
			clampi(int(sim.autonomy_level) if in_game else int(Settings.get_value("game", "autonomy", 2)), 0, 2),
			func(i: int) -> void:
				Settings.option("game", "autonomy", i)
				if in_game:
					sim.autonomy_level = i as WorldSim.Autonomy)
	_check("aging", "Envelhecimento",
			sim.life.aging if in_game else bool(Settings.get_value("game", "aging", true)),
			func(on: bool) -> void:
				Settings.option("game", "aging", on)
				if in_game:
					sim.life.aging = on)
	_check("death", "Despedida por velhice",
			sim.life.death if in_game else bool(Settings.get_value("game", "death", false)),
			func(on: bool) -> void:
				Settings.option("game", "death", on)
				if in_game:
					sim.life.death = on)
	var lengths: Array = ContentDB.config("config.seasons")["length_options"]
	var length: int = sim.climate.season_length if in_game else int(Settings.get_value("game", "season_length", lengths[0]))
	_choice("season_length", "Estações", lengths.map(func(v: Variant) -> String: return "%d dias" % int(v)),
			maxi(lengths.map(func(v: Variant) -> int: return int(v)).find(length), 0),
			func(i: int) -> void:
				Settings.option("game", "season_length", int(lengths[i]))
				if in_game:
					sim.climate.season_length = int(lengths[i]))
	var order: Array = [""]
	order.append_array(ContentDB.config("config.seasons")["order"])
	var locked: String = sim.climate.locked if in_game else str(Settings.get_value("game", "season_lock", ""))
	_choice("season_lock", "Estação fixa", order.map(func(id: Variant) -> String:
				return "O ano passa" if id == "" else str(ContentDB.config("config.seasons")["seasons"][id]["name"])),
			maxi(order.find(locked), 0),
			func(i: int) -> void:
				Settings.option("game", "season_lock", str(order[i]))
				if in_game:
					sim.climate.locked = str(order[i]))
	_choice("stories", "Acontecimentos", ["Muitos", "Normais", "Poucos", "Nenhum"],
			clampi(int(Settings.get_value("game", "stories", 1)), 0, 3),
			func(i: int) -> void: Settings.option("game", "stories", i))
	_choice("autosave", "Salvar sozinho", ["Desligado", "Toda manhã", "A cada 5 min"], SaveManager.autosave_mode(),
			func(i: int) -> void: Settings.option("game", "autosave_mode", i))
	_choice("quality", "Visual", ["Leve", "Caprichado"], 1 if Settings.pretty() else 0,
			func(i: int) -> void: Settings.option("display", "quality", "pretty" if i == 1 else "light"))
	var scales: Array[float] = [0.9, 1.0, 1.1, 1.2, 1.3]
	_choice("ui_scale", "Tamanho da interface", scales.map(func(v: float) -> String: return "%d%%" % roundi(v * 100.0)),
			maxi(scales.find(snappedf(Settings.ui_scale(), 0.1)), 0),
			func(i: int) -> void: Settings.option("display", "ui_scale", scales[i]))
	_check("reduce_motion", "Menos animações", Settings.reduce_motion(),
			func(on: bool) -> void: Settings.option("display", "reduce_motion", on))


func _volume(kind: String, value: float) -> void:
	AudioManager.set_volume(kind, value)
	Settings.save_settings()


func _row(text: String, control: Control, id: String) -> void:
	_grid.add_child(UiTheme.label(text, 16))
	control.name = id
	control.custom_minimum_size.x = 190
	_grid.add_child(control)


func _check(id: String, text: String, value: bool, action: Callable) -> void:
	var box := CheckButton.new()
	box.button_pressed = value
	box.toggled.connect(action)
	_row(text, box, id)


func _choice(id: String, text: String, items: Array, selected: int, action: Callable) -> void:
	var list := OptionButton.new()
	for item: Variant in items:
		list.add_item(str(item))
	list.selected = selected
	list.item_selected.connect(action)
	_row(text, list, id)


func _slider(id: String, text: String, value: float, from: float, to: float, action: Callable) -> void:
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = 0.05
	slider.value = value
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(action)
	_row(text, slider, id)
