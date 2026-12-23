class_name CharacterRig
extends Node3D
## Personagem procedural: malhas simples com articulações, animadas por código.
##
## A origem fica no chão, entre os pés; a frente é +Z. Poses:
## - sit / eat: o quadril vai para `seat_height` (ponha a origem sobre o assento);
## - sleep: deita de costas centrado na origem, cabeça para -Z, a `bed_height`.

const ANIMATIONS: Array[StringName] = [&"idle", &"walk", &"sit", &"sleep", &"eat", &"use", &"jump",
		&"snack", &"talk", &"phone", &"wash", &"dance", &"swim",
		&"wave", &"clap", &"laugh", &"hug", &"cheer", &"read", &"paint", &"floor", &"sad", &"angry"]
const BLEND_SPEED := 9.0

const THIGH := 0.44
const SHIN := 0.44
const TORSO := 0.47
const UPPER_ARM := 0.29
const FOREARM := 0.26
const HEAD_RADIUS := 0.11
const BASE_SCALE := 0.95  ## deixa o adulto (height 1.0) com ~1,70 m
const HIP_HEIGHT := THIGH + SHIN + 0.07

var appearance := CharacterAppearance.new()
var animation: StringName = &"idle"
var seat_height: float = 0.46
var bed_height: float = 0.55
var speed_scale: float = 1.0
## Tamanho conforme a idade (criança é menor e tem a cabeça maior).
var age_scale: float = 1.0
## Idade: muda proporções, cabelo e postura.
var age_group: String = "adult"
var pregnant: bool = false
## Expressão atual: {mouth, brow_tilt, brow_lift, eye_open} (config.mood).
var face: Dictionary = {}

var _brows: Array[MeshInstance3D] = []
var _eyes: Array[Node3D] = []
var _mouth: Node3D

var _time: float = 0.0
var _body: Node3D
var _joints: Dictionary[StringName, Node3D] = {}
var _food: MeshInstance3D
var _handset: MeshInstance3D
var _bends: Array[Dictionary] = []  ## membros com pele (CharacterBody)
var _hand_open: Node3D
var _hand_hold: Node3D
var _pose: Dictionary[StringName, Vector3] = {}
var _blink_in: float = 2.0
var _lids: float = 0.0  ## tempo que falta com os olhos fechados


func _init(p_appearance: CharacterAppearance = null) -> void:
	if p_appearance != null:
		appearance = p_appearance
	_build()


func set_age_scale(value: float) -> void:
	if not is_equal_approx(value, age_scale):
		age_scale = value
		_build()


## Visual da idade (e a barriga de quem espera um bebê).
func set_age(group: String, scale_value: float, expecting: bool = false) -> void:
	if group == age_group and is_equal_approx(scale_value, age_scale) and expecting == pregnant:
		return
	age_group = group
	age_scale = scale_value
	pregnant = expecting
	_build()


## Idosos têm o cabelo grisalho.
func hair_color() -> Color:
	if age_group == "elder":
		return appearance.hair_color.lerp(Color("#e4e0da"), 0.82)
	return appearance.hair_color


## Reconstrói o personagem (criador de personagem, troca de roupa).
func set_appearance(value: CharacterAppearance) -> void:
	appearance = value
	_build()


## Muda sobrancelhas, olhos e boca conforme a emoção.
func set_expression(value: Dictionary) -> void:
	if value == face:
		return
	face = value
	_apply_expression()


func _apply_expression() -> void:
	if _mouth == null:
		return
	var tilt: float = float(face.get("brow_tilt", 0.0))
	var lift: float = float(face.get("brow_lift", 0.0))
	for i: int in _brows.size():
		var side: float = -1.0 if i == 0 else 1.0
		_brows[i].position.y = float(_brows[i].get_meta("base_y")) + lift * 0.45
		# Inclinação positiva levanta a ponta de dentro (tristeza).
		_brows[i].rotation.z = -side * tilt * 0.7
	for eye: Node3D in _eyes:
		_open_eye(eye, float(face.get("eye_open", 1.0)))
	for child: Node in _mouth.get_children():
		_mouth.remove_child(child)
		child.free()
	CharacterHead.mouth(_mouth, appearance, str(face.get("mouth", "own")))


func play(name_: StringName, instant: bool = false) -> void:
	if not name_ in ANIMATIONS:
		push_warning("CharacterRig: animação desconhecida '%s'" % name_)
		return
	animation = name_
	_update_props()
	if instant:
		_apply(1.0)


func advance(delta: float) -> void:
	_time += delta * speed_scale
	_apply(1.0 - exp(-BLEND_SPEED * delta * maxf(speed_scale, 0.0)))


func joint(joint_name: StringName) -> Node3D:
	return _joints.get(joint_name)


func _process(delta: float) -> void:
	advance(delta)
	_blink(delta)


## Pisca a cada 3 a 6 segundos.
func _blink(delta: float) -> void:
	var open: float = float(face.get("eye_open", 1.0))
	if _lids > 0.0:
		_lids -= delta
		if _lids <= 0.0:
			for eye: Node3D in _eyes:
				_open_eye(eye, open)
		return
	_blink_in -= delta
	if _blink_in > 0.0 or open < 0.3:
		return
	_blink_in = 3.0 + fposmod(_time * 7.31 + appearance.height * 17.0, 3.0)
	_lids = 0.11
	for eye: Node3D in _eyes:
		_open_eye(eye, 0.12)


## A escala em x guarda o tamanho dos olhos; a altura é ela vezes a abertura.
func _open_eye(eye: Node3D, amount: float) -> void:
	eye.scale.y = amount * eye.scale.x


func _build() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_joints.clear()
	_pose.clear()
	_body = Node3D.new()
	add_child(_body)
	var a: CharacterAppearance = appearance
	var w: float = a.width * float({"teen": 0.92, "child": 0.95}.get(age_group, 1.0))

	var hips := _add_joint(&"hips", _body, Vector3(0, HIP_HEIGHT, 0))
	var torso := _add_joint(&"torso", hips, Vector3(0, 0.07, 0))
	var neck := _add_joint(&"neck", torso, Vector3(0, TORSO, 0))
	var head_scale: float = float({"child": 1.42, "teen": 1.1}.get(age_group, 0.975)) * (1.0 + 0.07 * a.slider("head"))
	var head := _add_joint(&"head", neck, Vector3(0, 0.05 + CharacterHead.CHIN * 0.9 * head_scale, 0.008))
	head.scale = Vector3.ONE * head_scale
	for side: int in [1, -1]:  # 1 = esquerda (+X), -1 = direita
		var suffix: String = "_l" if side > 0 else "_r"
		var shoulder := _add_joint(&"shoulder" + suffix, torso, Vector3(side * (0.158 * w * (1.0 + 0.13 * a.slider("shoulders")) + 0.012), TORSO - 0.085, -0.005))
		_add_joint(&"elbow" + suffix, shoulder, Vector3(0, -UPPER_ARM, 0))
		var leg := _add_joint(&"hip" + suffix, hips, Vector3(side * 0.078 * w * (1.0 + 0.14 * a.slider("hips")), -0.005, 0))
		_add_joint(&"knee" + suffix, leg, Vector3(0, -THIGH, 0))

	_bends = CharacterBody.build(_joints, a, w, pregnant)
	_brows.clear()
	_eyes.clear()
	CharacterHead.build(head, a, hair_color(), age_group, _brows, _eyes)
	_mouth = Node3D.new()
	head.add_child(_mouth)
	CharacterHead.mouth(_mouth, a, "own")
	if not face.is_empty():
		_apply_expression()

	for side: int in [1, -1]:
		var elbow: Node3D = _joints[&"elbow_l" if side > 0 else &"elbow_r"]
		var open_hand: Node3D = _hand(elbow, a, side, "hand", sqrt(w))
		if side < 0:
			_hand_open = open_hand
			_hand_hold = _hand(elbow, a, side, "hand_hold", sqrt(w))
	# O que se segura fica na palma da mão direita, entre os dedos.
	_food = _mesh(_joints[&"elbow_r"], ShapeFactory.sphere(0.033, 0.052), Color("#e8a53c"), Vector3(0.028, -FOREARM - 0.06, 0.004))
	_handset = _mesh(_joints[&"elbow_r"], ShapeFactory.rounded_box(Vector3(0.03, 0.12, 0.052), 0.012), Color("#c8553d"),
			Vector3(0.024, -FOREARM - 0.062, 0.006))
	_update_props()
	scale = Vector3.ONE * a.height * BASE_SCALE * age_scale
	_apply(1.0)


## Altura do centro da cabeça, em metros de mundo (retratos e criador).
func head_height() -> float:
	return (HIP_HEIGHT + 0.07 + TORSO + 0.05 + CharacterHead.CHIN) * scale.y


func _update_props() -> void:
	_food.visible = animation == &"eat" or animation == &"snack"
	_handset.visible = animation == &"phone"
	_hand_hold.visible = _food.visible or _handset.visible
	_hand_open.visible = not _hand_hold.visible


func _hand(elbow: Node3D, a: CharacterAppearance, side: int, mesh_name: String, w: float) -> Node3D:
	var node := MeshInstance3D.new()
	node.name = mesh_name
	node.mesh = CharacterAssets.mesh(mesh_name)
	node.material_override = ShapeFactory.person(a.skin_color, 0.003)
	node.position = Vector3(0, -FOREARM, 0)
	# A malha é a mão esquerda (palma para -X); a direita é o espelho.
	node.scale = Vector3(side * w, 1.0, w)
	elbow.add_child(node)
	return node

func _add_joint(joint_name: StringName, parent: Node3D, position_: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = String(joint_name)
	node.position = position_
	parent.add_child(node)
	_joints[joint_name] = node
	return node


func _mesh(parent: Node3D, mesh: Mesh, color: Color, position_: Vector3) -> MeshInstance3D:
	var node := ShapeFactory.instance(mesh, color, position_)
	parent.add_child(node)
	return node


## Mistura a pose atual com a pose alvo da animação.
func _apply(weight: float) -> void:
	var target: Dictionary[StringName, Vector3] = _target_pose()
	for key: StringName in target:
		var current: Vector3 = _pose.get(key, target[key])
		_pose[key] = current.lerp(target[key], weight)
	for key: StringName in _pose:
		match key:
			&"body_position":
				_body.position = _pose[key]
			&"body_rotation":
				_body.rotation = _pose[key]
			&"hips_position":
				_joints[&"hips"].position = _pose[key]
			_:
				_joints[key].rotation = _pose[key]
	for bend: Dictionary in _bends:
		(bend["skeleton"] as Skeleton3D).set_bone_pose_rotation(1, (bend["joint"] as Node3D).quaternion)
	var skirt := (_joints[&"hips"] as Node3D).get_node_or_null(^"skirt") as Node3D
	if skirt != null:
		# Só vale com as duas coxas para a frente (sentar); andando não mexe.
		var lift: float = minf(maxf((_joints[&"hip_l"] as Node3D).rotation.x, (_joints[&"hip_r"] as Node3D).rotation.x), 0.0)
		var sit: float = clampf(-lift / 1.4, 0.0, 1.0)
		var length: float = skirt.get_meta(&"length")
		skirt.rotation.x = lift * 0.88
		skirt.position.z = 0.03 * sit
		skirt.scale.y = lerpf(1.0, minf(1.0, 0.44 / length), sit)


## Poses que só o modo foto usa.
func _photo_pose(p: Dictionary[StringName, Vector3], t: float) -> void:
	var arms := func(shoulder: Vector3, elbow: Vector3) -> void:
		p[&"shoulder_l"] = shoulder
		p[&"shoulder_r"] = Vector3(shoulder.x, -shoulder.y, -shoulder.z)
		p[&"elbow_l"] = elbow
		p[&"elbow_r"] = Vector3(elbow.x, -elbow.y, -elbow.z)
	match animation:
		&"wave":
			p[&"shoulder_r"] = Vector3(-0.2, 0, -2.4)
			p[&"elbow_r"] = Vector3(-0.3, 0, -0.35 + sin(t * 8.0) * 0.4)
			p[&"head"] = Vector3(0, 0, -0.08)
		&"clap":
			arms.call(Vector3(-0.9, 0, 0.1), Vector3(-1.2, 0, -0.45 - absf(sin(t * 8.0)) * 0.25))
		&"laugh":
			p[&"torso"] = Vector3(-0.14 + sin(t * 10.0) * 0.03, 0, 0)
			p[&"head"] = Vector3(-0.28, 0, 0.06)
			arms.call(Vector3(-0.35, 0, 0.3), Vector3(-1.5, 0, -0.55))
		&"hug":
			arms.call(Vector3(-1.35, 0, 0.45), Vector3(-0.35, 0, -0.65))
			p[&"head"] = Vector3(0.05, 0, 0.12)
		&"cheer":
			p[&"body_position"] = Vector3(0, 0.06, 0)
			arms.call(Vector3(0, 0, 2.6), Vector3(-0.15, 0, 0.1))
			p[&"head"] = Vector3(-0.15, 0, 0)
		&"read":
			arms.call(Vector3(-0.55, 0, 0.08), Vector3(-1.5, 0, -0.4))
			p[&"head"] = Vector3(0.38, 0, 0)
		&"paint":
			p[&"shoulder_r"] = Vector3(-1.35, 0, -0.2)
			p[&"elbow_r"] = Vector3(-0.55, 0, 0)
			p[&"shoulder_l"] = Vector3(-0.45, 0, 0.3)
			p[&"elbow_l"] = Vector3(-1.2, 0, -0.4)
			p[&"head"] = Vector3(0.05, -0.15, 0.08)
		&"floor":
			p[&"hips_position"] = Vector3(0, 0.17, 0)
			p[&"hip_l"] = Vector3(-1.45, 0, 0.75)
			p[&"hip_r"] = Vector3(-1.45, 0, -0.75)
			p[&"knee_l"] = Vector3(2.35, 0, 0)
			p[&"knee_r"] = Vector3(2.35, 0, 0)
			arms.call(Vector3(-0.45, 0, 0.2), Vector3(-0.65, 0, -0.2))
		&"sad":
			p[&"torso"] = Vector3(0.22, 0, 0)
			p[&"head"] = Vector3(0.45, 0, 0.1)
			arms.call(Vector3(-0.15, 0, 0.06), Vector3(-0.05, 0, 0))
		&"angry":
			p[&"torso"] = Vector3(0.06, 0, 0)
			p[&"head"] = Vector3(0.1, sin(t * 7.0) * 0.08, 0)
			arms.call(Vector3(0.15, 0, 0.65), Vector3(-0.25, 0, -1.55))


## Ângulos em radianos. Em braços e pernas, X negativo leva para a frente;
## Z positivo abre o lado esquerdo e negativo abre o direito.
func _target_pose() -> Dictionary[StringName, Vector3]:
	var t: float = _time
	var breath: float = sin(t * 2.0)
	var p: Dictionary[StringName, Vector3] = {
		&"body_position": Vector3.ZERO, &"body_rotation": Vector3.ZERO,
		&"hips_position": Vector3(0, HIP_HEIGHT, 0),
		&"torso": Vector3(breath * 0.012, 0, 0), &"neck": Vector3.ZERO,
		&"head": Vector3(0, sin(t * 0.6) * 0.12, 0),
		&"shoulder_l": Vector3(breath * 0.02, 0, 0.12), &"shoulder_r": Vector3(breath * 0.02, 0, -0.12),
		&"elbow_l": Vector3(-0.12, 0, 0), &"elbow_r": Vector3(-0.12, 0, 0),
		&"hip_l": Vector3.ZERO, &"hip_r": Vector3.ZERO,
		&"knee_l": Vector3.ZERO, &"knee_r": Vector3.ZERO,
	}
	if animation == &"idle" or animation == &"talk":
		# Peso numa perna só: a pose parada fica menos dura.
		p[&"hips_position"] = Vector3(0.016, HIP_HEIGHT - 0.008, 0)
		p[&"hip_l"] = Vector3(0, 0, 0.012)
		p[&"hip_r"] = Vector3(-0.1, 0.1, -0.055)
		p[&"knee_r"] = Vector3(0.17, 0, 0)
	match animation:
		&"walk":
			var s: float = sin(t * 7.0)
			p[&"hips_position"] = Vector3(0, HIP_HEIGHT - 0.035 + absf(cos(t * 7.0)) * 0.035, 0)
			p[&"torso"] = Vector3(0.07, s * 0.08, 0)
			p[&"head"] = Vector3.ZERO
			p[&"hip_l"] = Vector3(-s * 0.6, 0, 0)
			p[&"hip_r"] = Vector3(s * 0.6, 0, 0)
			p[&"knee_l"] = Vector3(maxf(0.0, cos(t * 7.0)) * 0.9, 0, 0)
			p[&"knee_r"] = Vector3(maxf(0.0, -cos(t * 7.0)) * 0.9, 0, 0)
			p[&"shoulder_l"] = Vector3(s * 0.55, 0, 0.12)
			p[&"shoulder_r"] = Vector3(-s * 0.55, 0, -0.12)
			p[&"elbow_l"] = Vector3(-0.35, 0, 0)
			p[&"elbow_r"] = Vector3(-0.35, 0, 0)
		&"sit":
			_pose_seated(p)
			p[&"shoulder_l"] = Vector3(-0.45, 0, 0.1)
			p[&"shoulder_r"] = Vector3(-0.45, 0, -0.1)
			p[&"elbow_l"] = Vector3(-0.75, 0, -0.15)
			p[&"elbow_r"] = Vector3(-0.75, 0, 0.15)
		&"eat":
			_pose_seated(p)
			var bite: float = smoothstep(-0.4, 0.6, sin(t * 2.6))
			p[&"torso"] = Vector3(0.08, 0, 0)
			p[&"head"] = Vector3(0.06 + bite * 0.08, 0, 0)
			p[&"shoulder_l"] = Vector3(-0.55, 0, 0.1)
			p[&"elbow_l"] = Vector3(-0.85, 0, -0.3)
			p[&"shoulder_r"] = Vector3(lerpf(-0.45, -1.0, bite), 0, lerpf(-0.05, 0.3, bite))
			p[&"elbow_r"] = Vector3(lerpf(-1.0, -2.1, bite), 0, 0)
		&"snack":
			var bite_up: float = smoothstep(-0.4, 0.6, sin(t * 2.6))
			p[&"head"] = Vector3(0.04 + bite_up * 0.08, 0, 0)
			p[&"shoulder_r"] = Vector3(lerpf(-0.45, -1.0, bite_up), 0, lerpf(-0.05, 0.3, bite_up))
			p[&"elbow_r"] = Vector3(lerpf(-1.0, -2.1, bite_up), 0, 0)
		&"talk", &"phone":
			p[&"head"] = Vector3(sin(t * 2.3) * 0.06, sin(t * 0.9) * 0.2, -0.08)
			p[&"shoulder_r"] = Vector3(-0.55, 0, -0.15)
			p[&"elbow_r"] = Vector3(-2.35, 0, 0.1)
			p[&"shoulder_l"] = Vector3(-0.25 + sin(t * 3.0) * 0.15, 0, 0.2)
			p[&"elbow_l"] = Vector3(-0.9 + sin(t * 4.0) * 0.25, 0, 0)
		&"wash":
			p[&"torso"] = Vector3(0.02, sin(t * 1.5) * 0.25, 0)
			p[&"head"] = Vector3(-0.15, 0, sin(t * 3.0) * 0.1)
			p[&"shoulder_l"] = Vector3(-2.4 + sin(t * 7.0) * 0.18, 0, 0.35)
			p[&"shoulder_r"] = Vector3(-2.4 - sin(t * 7.0) * 0.18, 0, -0.35)
			p[&"elbow_l"] = Vector3(-1.2, 0, 0)
			p[&"elbow_r"] = Vector3(-1.2, 0, 0)
		&"sleep":
			var half_length: float = (HIP_HEIGHT + TORSO + HEAD_RADIUS * 2.0) * 0.5
			# A origem pode estar em qualquer altura; bed_height é em metros de mundo.
			p[&"body_position"] = Vector3(0, bed_height / scale.y + 0.14, half_length)
			p[&"body_rotation"] = Vector3(-PI * 0.5, 0, 0)
			p[&"torso"] = Vector3(sin(t * 1.4) * 0.025, 0, 0)
			p[&"head"] = Vector3(0, 0.25, 0.08)
			p[&"shoulder_l"] = Vector3(0.0, 0, 0.22)
			p[&"shoulder_r"] = Vector3(0.0, 0, -0.22)
			p[&"knee_l"] = Vector3(0.06, 0, 0)
		&"jump":
			var hop: float = absf(sin(t * 4.5))
			p[&"body_position"] = Vector3(0, hop * 0.28, 0)
			p[&"shoulder_l"] = Vector3(-0.3, 0, 0.5 + hop * 1.3)
			p[&"shoulder_r"] = Vector3(-0.3, 0, -0.5 - hop * 1.3)
			p[&"hip_l"] = Vector3(-(1.0 - hop) * 0.5, 0, 0)
			p[&"hip_r"] = Vector3(-(1.0 - hop) * 0.5, 0, 0)
			p[&"knee_l"] = Vector3((1.0 - hop) * 0.9, 0, 0)
			p[&"knee_r"] = Vector3((1.0 - hop) * 0.9, 0, 0)
		&"dance":
			var beat: float = sin(t * 6.0)
			p[&"body_position"] = Vector3(sin(t * 3.0) * 0.1, absf(beat) * 0.08, 0)
			p[&"torso"] = Vector3(0, sin(t * 3.0) * 0.4, sin(t * 3.0) * 0.12)
			p[&"head"] = Vector3(0, -sin(t * 3.0) * 0.2, beat * 0.08)
			p[&"shoulder_l"] = Vector3(-0.5 - beat * 0.5, 0, 0.9 + beat * 0.6)
			p[&"shoulder_r"] = Vector3(-0.5 + beat * 0.5, 0, -0.9 + beat * 0.6)
			p[&"elbow_l"] = Vector3(-1.2, 0, 0)
			p[&"elbow_r"] = Vector3(-1.2, 0, 0)
			p[&"knee_l"] = Vector3(maxf(beat, 0.0) * 0.5, 0, 0)
			p[&"knee_r"] = Vector3(maxf(-beat, 0.0) * 0.5, 0, 0)
		&"swim":
			# Na água até o peito, braçadas devagar (a origem fica abaixo do piso).
			p[&"body_position"] = Vector3(0, sin(t * 2.2) * 0.04, 0)
			p[&"torso"] = Vector3(0.22, sin(t * 2.6) * 0.18, 0)
			p[&"head"] = Vector3(-0.2, -sin(t * 2.6) * 0.15, 0)
			p[&"shoulder_l"] = Vector3(-1.3 + sin(t * 2.6) * 0.7, 0, 0.55 + cos(t * 2.6) * 0.3)
			p[&"shoulder_r"] = Vector3(-1.3 - sin(t * 2.6) * 0.7, 0, -0.55 + cos(t * 2.6) * 0.3)
			p[&"elbow_l"] = Vector3(-0.45, 0, 0)
			p[&"elbow_r"] = Vector3(-0.45, 0, 0)
		&"use":
			p[&"torso"] = Vector3(0.14, sin(t * 2.0) * 0.06, 0)
			p[&"head"] = Vector3(0.18, 0, 0)
			p[&"shoulder_l"] = Vector3(-0.75 + sin(t * 6.0) * 0.14, 0, 0.1)
			p[&"shoulder_r"] = Vector3(-0.75 - sin(t * 6.0) * 0.14, 0, -0.1)
			p[&"elbow_l"] = Vector3(-0.8 - sin(t * 6.0) * 0.2, 0, 0)
			p[&"elbow_r"] = Vector3(-0.8 + sin(t * 6.0) * 0.2, 0, 0)
	_photo_pose(p, t)
	# A emoção aparece no corpo: ombros caídos de tristeza e sono, peito aberto na alegria.
	var slouch: float = float(face.get("slouch", 0.0))
	if animation in [&"idle", &"walk", &"sit", &"use", &"talk"]:
		p[&"torso"] += Vector3(slouch, 0, 0)
		p[&"head"] += Vector3(slouch * 0.9, 0, 0)
	if age_group == "elder" and animation != &"sleep":
		p[&"torso"] += Vector3(0.2, 0, 0)
		p[&"head"] += Vector3(-0.14, 0, 0)
	return p


func _pose_seated(p: Dictionary[StringName, Vector3]) -> void:
	p[&"hips_position"] = Vector3(0, seat_height / scale.y + 0.07, 0)
	p[&"hip_l"] = Vector3(-1.53, 0, 0.04)
	p[&"hip_r"] = Vector3(-1.53, 0, -0.04)
	p[&"knee_l"] = Vector3(1.5, 0, 0)
	p[&"knee_r"] = Vector3(1.5, 0, 0)
