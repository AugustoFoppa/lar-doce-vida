class_name FamilyTree
extends Control
## A árvore: uma linha por geração, linhas de casal e de filhos.

signal person_clicked(uid: int)

const NODE := Vector2(112, 112)
const GAP := Vector2(14, 28)

var _links: Array[PackedVector2Array] = []
var _couples: Array[PackedVector2Array] = []


func build(legacy: LegacyService) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_links.clear()
	_couples.clear()
	var rows: Dictionary = {}
	for key: String in legacy.book:
		var level: int = int(legacy.book[key]["generation"])
		if not rows.has(level):
			rows[level] = []
		(rows[level] as Array).append(int(legacy.book[key]["uid"]))
	var levels: Array = rows.keys()
	levels.sort()
	var spots: Dictionary = {}
	var width: float = 0.0
	for row: int in levels.size():
		var ordered: Array[int] = []
		# Casais lado a lado.
		for uid: int in rows[levels[row]]:
			if uid in ordered:
				continue
			ordered.append(uid)
			var partner: int = int(legacy.entry(uid).get("partner", 0))
			if partner in (rows[levels[row]] as Array) and not partner in ordered:
				ordered.append(partner)
		for i: int in ordered.size():
			var at := Vector2(i * (NODE.x + GAP.x), row * (NODE.y + GAP.y))
			spots[ordered[i]] = at
			add_child(_node(legacy, ordered[i], at))
			width = maxf(width, at.x + NODE.x)
	for uid: int in spots:
		var entry: Dictionary = legacy.entry(uid)
		var here: Vector2 = spots[uid]
		var partner: int = int(entry.get("partner", 0))
		if spots.has(partner) and uid < partner:
			_couples.append(PackedVector2Array([here + Vector2(NODE.x * 0.5, NODE.y * 0.4), (spots[partner] as Vector2) + Vector2(NODE.x * 0.5, NODE.y * 0.4)]))
		for parent: int in entry.get("parents", []) as Array:
			if not spots.has(parent):
				continue
			var top: Vector2 = (spots[parent] as Vector2) + Vector2(NODE.x * 0.5, NODE.y)
			var bottom: Vector2 = here + Vector2(NODE.x * 0.5, 0)
			var middle: float = bottom.y - GAP.y * 0.5
			_links.append(PackedVector2Array([top, Vector2(top.x, middle), Vector2(bottom.x, middle), bottom]))
	custom_minimum_size = Vector2(width, maxf(levels.size() * (NODE.y + GAP.y) - GAP.y, 0.0))
	queue_redraw()


func _node(legacy: LegacyService, uid: int, at: Vector2) -> Button:
	var entry: Dictionary = legacy.entry(uid)
	var heir: bool = uid == legacy.heir_uid
	var memory: bool = str(entry["status"]) == "memory"
	var button: Button = UiTheme.button("")
	button.name = "person_%d" % uid
	button.position = at
	button.size = NODE
	button.pressed.connect(func() -> void: person_clicked.emit.call_deferred(uid))
	if heir:
		button.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.HONEY.lightened(0.35), 12, 3, 6))
	elif memory:
		button.add_theme_stylebox_override("normal", UiTheme.box(Color("#d9c4a3"), 12, 2, 6))
	var picture := TextureRect.new()
	picture.texture = PortraitStudio.portrait(self if is_inside_tree() else get_parent(),
			CharacterAppearance.from_dict(entry.get("appearance", {}) as Dictionary), str(entry.get("age", "adult")), "positive")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = Vector2(22, 4)
	picture.size = Vector2(68, 68)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if memory:
		picture.modulate = Color("#c9a57a")
	button.add_child(picture)
	var status: String = {"home": "", "moved": "na vila", "memory": "lembrança"}[str(entry["status"])]
	var lines: Array[String] = [str(entry["name"]), "✿ %s ✿" % {"f": "herdeira", "m": "herdeiro"}.get(str(entry.get("gender", "")), "da vez") if heir else status]
	for i: int in lines.size():
		var label: Label = UiTheme.label(lines[i], 14 if i == 0 else 11, UiTheme.COCOA if i == 0 else UiTheme.WINE)
		label.position = Vector2(0, 74 + i * 18)
		label.size = Vector2(NODE.x, 18)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(label)
	return button


func _draw() -> void:
	for line: PackedVector2Array in _links:
		draw_polyline(line, UiTheme.COCOA, 2.0, true)
	for line: PackedVector2Array in _couples:
		draw_polyline(line, UiTheme.TERRACOTTA, 3.0, true)
