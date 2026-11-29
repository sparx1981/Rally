class_name Motes
extends CPUParticles3D
## Windborne dust, pollen and seeds drifting through the air around the camera, catching the sun. Particles stay in the
## world while the camera moves, so they stream past as the car drives. A fixed pool, recycled around the camera.

func setup(cam: Node3D, tint: Color) -> void:
	amount = 260
	lifetime = 6.0
	preprocess = 6.0
	local_coords = false
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(16.0, 3.0, 22.0)
	direction = Vector3(1, 0.15, 0.3)
	spread = 70.0
	initial_velocity_min = 0.6
	initial_velocity_max = 1.7
	gravity = Vector3(0, 0.03, 0)
	scale_amount_min = 0.5
	scale_amount_max = 1.5
	var qm := QuadMesh.new()
	qm.size = Vector2(0.11, 0.11)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(tint.r, tint.g, tint.b, 0.85)
	m.disable_fog = true
	m.vertex_color_use_as_albedo = false
	qm.material = m
	mesh = qm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(0, 1.0, -12.0)
	cam.add_child(self)
