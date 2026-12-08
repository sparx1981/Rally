class_name Motes
extends CPUParticles3D
## Windborne dust, pollen and seeds drifting through the air around the camera, catching the sun. Particles stay in the
## world while the camera moves, so they stream past as the car drives. A fixed pool, recycled around the camera.

func setup(cam: Node3D, tint: Color) -> void:
	amount = 200   # occasional specks, not a flurry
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
	scale_amount_min = 0.35
	scale_amount_max = 1.3
	var qm := QuadMesh.new()
	qm.size = Vector2(0.045, 0.045)   # dust-speck sized (was 0.16: the size of snowflakes)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(tint.r, tint.g, tint.b, 0.55)
	m.disable_fog = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gt.gradient = gr
	m.albedo_texture = gt   # soft round grains, not square chips
	qm.material = m
	mesh = qm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(0, 1.0, -12.0)
	cam.add_child(self)


## Spring: the same pool becomes drifting blossom petals, bigger, pinker and slowly falling.
func make_petals() -> void:
	amount = 150
	gravity = Vector3(0, -0.45, 0)
	initial_velocity_min = 0.3
	initial_velocity_max = 1.0
	scale_amount_min = 9.0   # petals keep their size on the smaller quad
	scale_amount_max = 17.0
	angle_min = 0.0
	angle_max = 360.0
	angular_velocity_min = -90.0
	angular_velocity_max = 90.0
	var pm := (mesh as QuadMesh).material as StandardMaterial3D
	pm.albedo_color = Color(1.0, 0.78, 0.88, 1.0)
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
