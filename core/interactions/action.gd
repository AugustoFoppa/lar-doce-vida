class_name SimAction
extends RefCounted
## Um item da fila de um morador e o seu andamento. Só dados.

enum Source { PLAYER, AUTO, FORCED }
enum Phase { QUEUED, ROUTING, WAITING, PERFORMING }

var uid: int
var interaction_id: String
var target_uid: int = 0  ## objeto, ou o outro morador numa conversa
var link_uid: int = 0  ## ação do outro lado da conversa
var topic: String = ""  ## conversa: qual é o assunto (id social), nos dois lados
var outcome: int = 0  ## conversa: 1 aceitou, -1 recusou, 0 ainda não se sabe
var partner_uid: int = 0  ## quem participa junto (ação a dois numa cama)
var guest_uid: int = 0  ## quem está sendo convidado por telefone
var amount: int = 0  ## cozinhar: porções; comer: fome que o prato mata
var cell := Vector2i.ZERO  ## destino de ações no chão
var source: Source = Source.PLAYER
var phase: Phase = Phase.QUEUED
var path := PackedVector2Array()
var path_index: int = 0
var route_minutes: int = 0
var elapsed: int = 0
var duration: int = 0
## Slot reservado (objeto e nome); 0 = nenhum.
var slot_uid: int = 0
var slot_name: String = ""
## Onde e como o corpo fica enquanto executa.
var pose_position := Vector2.ZERO
var pose_height: float = 0.0
var pose_facing: float = 0.0
var anim: StringName = &"idle"


func to_dict() -> Dictionary:
	var points: Array = []
	for point: Vector2 in path:
		points.append([point.x, point.y])
	return {
		"uid": uid, "interaction": interaction_id, "target": target_uid,
		"cell": [cell.x, cell.y], "source": source, "phase": phase,
		"path": points, "path_index": path_index, "route_minutes": route_minutes,
		"elapsed": elapsed, "duration": duration,
		"slot_uid": slot_uid, "slot_name": slot_name,
		"pose": [pose_position.x, pose_position.y, pose_height, pose_facing],
		"anim": String(anim), "link": link_uid, "outcome": outcome, "guest": guest_uid, "partner": partner_uid, "topic": topic, "amount": amount,
	}


static func from_dict(data: Dictionary) -> SimAction:
	var action := SimAction.new()
	action.uid = int(data.get("uid", 0))
	action.interaction_id = str(data.get("interaction", ""))
	action.target_uid = int(data.get("target", 0))
	var saved_cell: Array = data.get("cell", [0, 0])
	action.cell = Vector2i(int(saved_cell[0]), int(saved_cell[1]))
	action.source = int(data.get("source", 0)) as Source
	action.phase = int(data.get("phase", 0)) as Phase
	for point: Variant in data.get("path", []) as Array:
		var pair: Array = point
		action.path.append(Vector2(float(pair[0]), float(pair[1])))
	action.path_index = int(data.get("path_index", 0))
	action.route_minutes = int(data.get("route_minutes", 0))
	action.elapsed = int(data.get("elapsed", 0))
	action.duration = int(data.get("duration", 0))
	action.slot_uid = int(data.get("slot_uid", 0))
	action.slot_name = str(data.get("slot_name", ""))
	var pose: Array = data.get("pose", [0, 0, 0, 0])
	action.pose_position = Vector2(float(pose[0]), float(pose[1]))
	action.pose_height = float(pose[2])
	action.pose_facing = float(pose[3])
	action.anim = StringName(str(data.get("anim", "idle")))
	action.link_uid = int(data.get("link", 0))
	action.outcome = int(data.get("outcome", 0))
	action.guest_uid = int(data.get("guest", 0))
	action.partner_uid = int(data.get("partner", 0))
	action.topic = str(data.get("topic", ""))
	action.amount = int(data.get("amount", 0))
	return action
