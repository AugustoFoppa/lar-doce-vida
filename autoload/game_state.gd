extends Node
## Estado da interface: modo atual e personagem selecionado.

enum Mode { LIVE, BUY, BUILD, CAS, MAP }

var mode: Mode = Mode.LIVE
var selected_uid: int = 0

const WALL_NAMES: Array[String] = ["inteiras", "cortadas", "baixas"]
enum Walls { UP, CUTAWAY, DOWN }
var wall_mode: Walls = Walls.CUTAWAY
## Andar que a câmera mostra: 0 = térreo, 1 = primeiro andar.
var view_level: int = 0
## Menu inicial (ou dedicatória) na tela.
var at_title: bool = false


## Botão "Ver telhado" do modo obra.
var show_roof: bool = false


func cycle_wall_mode(step: int) -> void:
	wall_mode = posmod(wall_mode + step, WALL_NAMES.size()) as Walls


func set_mode(value: Mode) -> void:
	if value == mode:
		return
	mode = value
	EventBus.mode_changed.emit(mode)


func select(uid: int) -> void:
	if uid == selected_uid:
		return
	selected_uid = uid
	EventBus.selection_changed.emit(uid)
