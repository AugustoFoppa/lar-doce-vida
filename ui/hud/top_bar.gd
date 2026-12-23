class_name TopBar
extends HBoxContainer
## Botões de modo (F1–F3), dinheiro e ajuda rápida, no alto da tela.

const MODE_NAMES: Array[String] = ["Viver (F1)", "Comprar (F2)", "Construir (F3)"]
const MODE_ICONS: Array[String] = ["house", "cart", "brick"]
const HELP: Dictionary[int, String] = {
	GameState.Mode.LIVE: "Clique: agir  •  WASD: mover  •  Q/E: girar  •  Roda: zoom  •  P, 1–4: velocidade  •  Espaço/C: morador  •  F5/F9: salvar/carregar",
	GameState.Mode.BUY: "Escolha no catálogo e clique  •  , .: girar  •  Clique num objeto: mover  •  Delete: vender  •  Ctrl+Z/Y  •  Esc: sair",
	GameState.Mode.BUILD: "Arraste para construir  •  Shift: cômodo todo  •  Home/End: paredes  •  Ctrl+Z/Y  •  Esc: sair",
}

signal pets_requested()
signal events_requested()
signal album_requested()
signal diary_requested()
signal family_requested()
signal photo_requested()
signal help_requested()
signal challenge_requested()
signal gigs_requested()

var help: Label
var _pets: Button
var _events: Button
var _challenge: Button
var _gigs: Button
var _mode_buttons: Array[Button] = []
var _funds: Label
var _bills: Button
var _map: Button
var _home: Button
var _level: Button
var _family: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	for i: int in MODE_NAMES.size():
		var button: Button = UiTheme.button(MODE_NAMES[i].get_slice(" ", 0))
		button.tooltip_text = MODE_NAMES[i]
		button.toggle_mode = true
		button.icon = IconFactory.icon(MODE_ICONS[i], 16)
		button.pressed.connect(GameState.set_mode.bind(i))
		add_child(button)
		_mode_buttons.append(button)
	_map = UiTheme.button("Bairro")
	_map.name = "map_button"
	_map.pressed.connect(func() -> void: EventBus.map_requested.emit())
	add_child(_map)
	_home = UiTheme.button("Voltar para casa")
	_home.name = "home_button"
	_home.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY, 10, 2, 6))
	_home.pressed.connect(func() -> void: EventBus.go_home_requested.emit())
	add_child(_home)
	_pets = UiTheme.button("Bichos")
	_pets.name = "pets_button"
	_pets.pressed.connect(func() -> void: pets_requested.emit())
	add_child(_pets)
	_events = UiTheme.button("Eventos")
	_events.name = "events_button"
	_events.pressed.connect(func() -> void: events_requested.emit())
	add_child(_events)
	var album: Button = UiTheme.button("Álbum")
	album.name = "album_button"
	album.tooltip_text = "Coleções"
	album.pressed.connect(func() -> void: album_requested.emit())
	add_child(album)
	var diary: Button = UiTheme.button("Diário")
	diary.name = "diary_button"
	diary.tooltip_text = "As histórias da família"
	diary.pressed.connect(func() -> void: diary_requested.emit())
	add_child(diary)
	_family = UiTheme.button("Família")
	_family.name = "family_button"
	_family.tooltip_text = "Livro da família"
	_family.pressed.connect(func() -> void: family_requested.emit())
	add_child(_family)
	var shot: Button = UiTheme.button("Foto")
	shot.name = "photo_button"
	shot.tooltip_text = "Modo foto (F)"
	shot.pressed.connect(func() -> void: photo_requested.emit())
	add_child(shot)
	_gigs = UiTheme.button("Bicos")
	_gigs.name = "gigs_button"
	_gigs.tooltip_text = "Mural de bicos"
	_gigs.pressed.connect(func() -> void: gigs_requested.emit())
	add_child(_gigs)
	_challenge = UiTheme.button("Desafio")
	_challenge.name = "challenge_button"
	_challenge.pressed.connect(func() -> void: challenge_requested.emit())
	add_child(_challenge)
	_level = UiTheme.button("")
	_level.name = "level_button"
	_level.tooltip_text = "PageUp / PageDown"
	_level.pressed.connect(func() -> void: GameState.view_level = 1 - GameState.view_level)
	add_child(_level)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_funds = UiTheme.label("", 14)
	panel.add_child(_funds)
	add_child(panel)
	var help_button: Button = UiTheme.button("")
	help_button.name = "help_button"
	help_button.icon = IconFactory.icon("help", 16)
	help_button.tooltip_text = "Ajuda (F12)"
	help_button.pressed.connect(func() -> void: help_requested.emit())
	add_child(help_button)
	_bills = UiTheme.button("")
	_bills.name = "bills_button"
	_bills.pressed.connect(func() -> void: SimWorld.sim.economy.pay())
	add_child(_bills)


func _process(_delta: float) -> void:
	_family.visible = SimWorld.sim.legacy.active and GameState.mode == GameState.Mode.LIVE
	for i: int in _mode_buttons.size():
		_mode_buttons[i].set_pressed_no_signal(i == GameState.mode)
		_mode_buttons[i].disabled = i != GameState.Mode.LIVE and not SimWorld.sim.town.at_home()
	_home.visible = not SimWorld.sim.town.at_home()
	_pets.visible = not SimWorld.sim.pets.pets.is_empty()
	_events.visible = GameState.mode == GameState.Mode.LIVE and SimWorld.sim.town.at_home()
	_challenge.visible = SimWorld.sim.challenge.active()
	_gigs.visible = GameState.mode == GameState.Mode.LIVE
	_funds.text = money(SimWorld.sim.funds)
	_level.visible = GameState.mode != GameState.Mode.LIVE or GameState.view_level == 1 \
			or SimWorld.active_lot.has_upper()
	_level.text = "Andar: " + ("1º" if GameState.view_level == 1 else "térreo")
	var economy: Economy = SimWorld.sim.economy
	_bills.visible = economy.debt > 0
	_bills.text = "Pagar contas: %s%s" % [money(economy.debt), " (atrasadas!)" if economy.cut_off() else ""]
	if help != null:
		help.text = HELP.get(GameState.mode, "")


## "ƒ 20.000"
static func money(value: int) -> String:
	var digits: String = str(absi(value))
	var parts: Array[String] = []
	while digits.length() > 3:
		parts.push_front(digits.right(3))
		digits = digits.left(-3)
	parts.push_front(digits)
	return ("-ƒ " if value < 0 else "ƒ ") + ".".join(parts)
