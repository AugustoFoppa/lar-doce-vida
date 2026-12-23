class_name ResidentState
extends RefCounted
## Estado de um morador. Só dados; as regras ficam em WorldSim.
## Posições em metros no plano do chão (Vector2: x = X do mundo, y = Z do mundo).

const VISIT_DOOR := "door"
const VISIT_INSIDE := "inside"
const VISIT_LEAVING := "leaving"
const VISIT_LOCAL := "local"  ## vizinho no lote que a família está visitando
const AGES: Array[String] = ["baby", "child", "teen", "young", "adult", "elder"]

var uid: int
var name: String
var age: String = "adult"
var gender: String = "x"  ## "f", "m" ou "x"
var traits: Array[String] = []
var aspiration: String = ""
## "" = mora aqui; senão é visita (VISIT_*).
var visit: String = ""
var visit_minutes: int = 0
var neighbor_id: String = ""
var appearance := CharacterAppearance.new()
var position := Vector2.ZERO
var facing: float = 0.0  ## radianos em torno de Y; 0 = +Z
## Caminho percorrido no último minuto (para a visualização não cortar paredes).
var trail := PackedVector2Array()
var needs: Dictionary[String, float] = {}
## id do buff -> minutos restantes (-1 = enquanto a condição valer)
var buffs: Dictionary[String, int] = {}
var queue: Array[SimAction] = []
var idle_minutes: int = 0
var last_interaction: String = ""
var emotion: String = "neutral"
## --- Progressão ---
var skills: Dictionary[String, float] = {}  ## id -> XP total
var career: String = ""
var career_level: int = 1
var performance: float = 50.0
var retired: bool = false
var leaving: String = ""  ## "work" ou "school": andando para fora do lote
var off_lot: String = ""  ## "work" ou "school": fora do lote
var away_until: int = 0  ## minuto em que volta
var left_tone: String = ""  ## humor com que saiu
var skip_day: int = -1  ## dia em que vai faltar
var grade: float = 50.0
var homework_day: int = -1
var counters: Dictionary[String, int] = {}
var wants: Array[Dictionary] = []  ## {"id", "done"}
var want_block: int = -1
var points: int = 0
var rewards: Array[String] = []
var goals_done: Array[int] = []
## --- Ciclo de vida ---
var age_days: int = 0  ## aniversários na fase atual
var party_until: int = 0  ## bolo na frente até este minuto
var pregnant_until: int = 0  ## 0 = sem bebê a caminho
var other_parent: int = 0


func current() -> SimAction:
	return queue[0] if not queue.is_empty() else null


func to_dict() -> Dictionary:
	var actions: Array = []
	for action: SimAction in queue:
		actions.append(action.to_dict())
	return {
		"uid": uid, "name": name, "appearance": appearance.to_dict(),
		"position": [position.x, position.y], "facing": WorldSim.exact(facing),
		"needs": needs.duplicate(), "buffs": buffs.duplicate(), "queue": actions,
		"idle_minutes": idle_minutes, "last_interaction": last_interaction, "emotion": emotion,
		"age": age, "gender": gender, "traits": traits.duplicate(), "aspiration": aspiration,
		"visit": visit, "visit_minutes": visit_minutes, "neighbor_id": neighbor_id,
		"skills": skills.duplicate(), "career": career, "career_level": career_level,
		"performance": performance, "retired": retired, "leaving": leaving, "off_lot": off_lot,
		"away_until": away_until, "left_tone": left_tone, "skip_day": skip_day, "grade": grade,
		"homework_day": homework_day, "counters": counters.duplicate(), "wants": wants.duplicate(true),
		"want_block": want_block, "points": points, "rewards": rewards.duplicate(), "goals_done": goals_done.duplicate(),
		"age_days": age_days, "party_until": party_until, "pregnant_until": pregnant_until,
		"other_parent": other_parent,
	}


## Os campos têm os tipos certos? (Um save mexido à mão não pode travar o jogo.)
static func is_valid_data(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var entry: Dictionary = data
	if not _numbers(entry.get("position"), 2) or not entry.get("queue", []) is Array:
		return false
	if not entry.get("wants", []) is Array or not entry.get("rewards", []) is Array or not entry.get("goals_done", []) is Array:
		return false
	for key: String in ["needs", "buffs", "skills", "counters"]:
		var table: Variant = entry.get(key, {})
		if not table is Dictionary or not (table as Dictionary).values().all(
				func(v: Variant) -> bool: return v is float or v is int):
			return false
	if not entry.get("appearance", {}) is Dictionary or not entry.get("traits", []) is Array:
		return false
	for action: Variant in entry.get("queue", []) as Array:
		if not action is Dictionary:
			return false
		var item: Dictionary = action
		if not _numbers(item.get("cell", [0, 0]), 2) or not _numbers(item.get("pose", [0, 0, 0, 0]), 4):
			return false
		var path: Variant = item.get("path", [])
		if not path is Array or not (path as Array).all(func(p: Variant) -> bool: return _numbers(p, 2)):
			return false
	return true


static func _numbers(value: Variant, count: int) -> bool:
	return value is Array and (value as Array).size() == count \
			and (value as Array).all(func(v: Variant) -> bool: return v is float or v is int)


static func from_dict(data: Dictionary) -> ResidentState:
	var resident := ResidentState.new()
	resident.uid = int(data.get("uid", 0))
	resident.name = str(data.get("name", "?"))
	resident.appearance = CharacterAppearance.from_dict(data.get("appearance", {}) as Dictionary)
	var saved: Array = data.get("position", [0, 0])
	resident.position = Vector2(float(saved[0]), float(saved[1]))
	resident.trail = PackedVector2Array([resident.position])
	resident.facing = float(data.get("facing", 0.0))
	var saved_needs: Dictionary = data.get("needs", {})
	for id: String in saved_needs:
		resident.needs[id] = float(saved_needs[id])
	var saved_buffs: Dictionary = data.get("buffs", {})
	for id: String in saved_buffs:
		resident.buffs[id] = int(saved_buffs[id])
	for entry: Variant in data.get("queue", []) as Array:
		resident.queue.append(SimAction.from_dict(entry as Dictionary))
	resident.idle_minutes = int(data.get("idle_minutes", 0))
	resident.last_interaction = str(data.get("last_interaction", ""))
	resident.emotion = str(data.get("emotion", "neutral"))
	var saved_age: String = str(data.get("age", "adult"))
	resident.age = saved_age if saved_age in AGES else "adult"
	resident.gender = str(data.get("gender", "x"))
	for id: Variant in data.get("traits", []) as Array:
		resident.traits.append(str(id))
	resident.aspiration = str(data.get("aspiration", ""))
	resident.visit = str(data.get("visit", ""))
	resident.visit_minutes = int(data.get("visit_minutes", 0))
	resident.neighbor_id = str(data.get("neighbor_id", ""))
	var saved_skills: Dictionary = data.get("skills", {})
	for id: String in saved_skills:
		resident.skills[id] = float(saved_skills[id])
	resident.career = str(data.get("career", ""))
	resident.career_level = maxi(int(data.get("career_level", 1)), 1)
	resident.performance = float(data.get("performance", 50.0))
	resident.retired = bool(data.get("retired", false))
	resident.leaving = str(data.get("leaving", ""))
	resident.off_lot = str(data.get("off_lot", ""))
	resident.away_until = int(data.get("away_until", 0))
	resident.left_tone = str(data.get("left_tone", ""))
	resident.skip_day = int(data.get("skip_day", -1))
	resident.grade = float(data.get("grade", 50.0))
	resident.homework_day = int(data.get("homework_day", -1))
	var saved_counters: Dictionary = data.get("counters", {})
	for id: String in saved_counters:
		resident.counters[id] = int(saved_counters[id])
	for entry: Variant in data.get("wants", []) as Array:
		if entry is Dictionary:
			resident.wants.append({"id": str((entry as Dictionary).get("id", "")),
					"done": bool((entry as Dictionary).get("done", false))})
	resident.want_block = int(data.get("want_block", -1))
	resident.points = int(data.get("points", 0))
	for id: Variant in data.get("rewards", []) as Array:
		resident.rewards.append(str(id))
	for index: Variant in data.get("goals_done", []) as Array:
		resident.goals_done.append(int(index))
	resident.age_days = int(data.get("age_days", 0))
	resident.party_until = int(data.get("party_until", 0))
	resident.pregnant_until = int(data.get("pregnant_until", 0))
	resident.other_parent = int(data.get("other_parent", 0))
	return resident
