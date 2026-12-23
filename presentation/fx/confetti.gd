class_name Confetti
extends CPUParticles3D
## Um estouro de papeizinhos coloridos que some sozinho.


func _init() -> void:
	one_shot = true
	explosiveness = 0.9
	amount = 60
	lifetime = 1.8
	direction = Vector3.UP
	spread = 70.0
	initial_velocity_min = 1.0
	initial_velocity_max = 2.4
	gravity = Vector3(0, -3.0, 0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = material
	mesh = quad
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color("#e2665a"), Color("#f2b63c"), Color("#81b29a"), Color("#8ecae6"), Color("#7a5ba6")])
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	color_initial_ramp = ramp
	finished.connect(queue_free)
