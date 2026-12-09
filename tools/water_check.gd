extends Node
## Renders the splash crown sheet and the wake foam over a water plane.
##   OUT=/tmp/water xvfb-run godot --rendering-driver opengl3 --path . res://tools/water_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/water"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 700)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9fb8c8")
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#5b7f90")
	pm.material = wm
	water.mesh = pm
	vp.add_child(water)
	# wake
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/wake_trail.gdshader")
	mat.set_shader_parameter("foam_tex", preload("res://assets/textures/fx_foam.png"))
	var arr := PackedVector4Array()
	for q in 28:
		arr.append(Vector4(0, 8.0 - q * 0.9, q * 0.22, 0.0))   # a straight run along z
	mat.set_shader_parameter("trail", arr)
	var wp := MeshInstance3D.new()
	var wq := PlaneMesh.new()
	wq.size = Vector2(40, 40)
	wp.mesh = wq
	wp.material_override = mat
	wp.position = Vector3(0, 0.05, 0)
	vp.add_child(wp)
	# crown
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 0.55
	cyl.height = 0.5
	cyl.radial_segments = 32
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1, 1, 1, 0.9)
	sm.albedo_texture = preload("res://assets/textures/fx_crown.png")
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cyl.material = sm
	var sh := MeshInstance3D.new()
	sh.mesh = cyl
	sh.position = Vector3(0, 0.45, 9.0)
	sh.scale = Vector3(1.9, 1.5, 1.9)
	vp.add_child(sh)
	var cam := Camera3D.new()
	cam.position = Vector3(3, 2.5, 13)
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.5, 9))
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "/water.png")
	get_tree().quit()
