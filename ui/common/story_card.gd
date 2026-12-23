class_name StoryCard
extends CardPanel
## Cartão de um acontecimento: pausa o jogo até a escolha.

var _result: String = ""
var _result_title: String = ""
var _speed: int = 0


func _init() -> void:
	width = 480.0
	height = 250.0


func _ready() -> void:
	super()
	find_child("close", true, false).set("visible", false)


func _process(delta: float) -> void:
	var waiting: bool = not SimWorld.sim.stories.pending.is_empty()
	if GameState.mode == GameState.Mode.LIVE and waiting and not visible:
		_result = ""
		_speed = GameClock.speed_index
		open()
	elif visible and not waiting and _result.is_empty():
		visible = false
	if visible and GameClock.speed_index != 0:
		GameClock.set_speed(0)
	super(delta)


func _key() -> String:
	return "%s:%s:%d" % [SimWorld.sim.stories.pending, _result, SimWorld.sim.funds]


func _fill() -> void:
	var stories: StoryService = SimWorld.sim.stories
	if not _result.is_empty():
		set_title(_result_title)
		text(_result, 16)
		button("Continuar", "story_done", func() -> void:
			visible = false
			_result = ""
			GameClock.set_speed(_speed))
		return
	if stories.pending.is_empty():
		return
	var data: Dictionary = stories.data()
	set_title(str(data["title"]))
	text(stories.fill(str(data["text"])), 16)
	var choices: Array = data["choices"]
	for i: int in choices.size():
		var choice: Dictionary = choices[i]
		var cost: int = int(choice.get("cost", 0))
		var label: String = stories.fill(str(choice["label"])) + ("" if cost == 0 else "  (%s)" % TopBar.money(cost))
		var option: Button = button(label, "choice_%d" % i, func() -> void:
			_result_title = str(data["title"])
			_result = stories.choose(i)
			_last_key = "?")
		option.disabled = not stories.choice_refusal(i).is_empty()
		option.tooltip_text = stories.choice_refusal(i)
