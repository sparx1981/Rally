extends Node
## Lays pressed-track segments (snow / mud) to check the baked tread print.
##   OUT=/tmp/trail xvfb-run godot --rendering-driver opengl3 --path . res://tools/trail_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/trail"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 600)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9fb8c8")
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#8a6f4e")
	pm.material = gm
	ground.mesh = pm
	vp.add_child(ground)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/tyre_marks.gdshader")
	mat.set_shader_parameter("snow", true)
	mat.set_shader_parameter("soft_col", Vector3(0.55, 0.43, 0.30))
	mat.set_shader_parameter("soft_trough", Vector3(0.62, 0.58, 0.55))
	mat.set_shader_parameter("tread_tex", preload("res://assets/textures/fx_tread.png"))
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	q.material = mat
	for side in [-0.9, 0.9]:
		for i in 24:
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.transform = Transform3D(Basis(Vector3(0.62, 0, 0), Vector3.UP, Vector3(0, 0, 0.5)), Vector3(side, 0.02, -6.0 + i * 0.5))
			vp.add_child(mi)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.2, 3.5)
	cam.look_at_from_position(cam.position, Vector3(0, 0, -2.5))
	vp.add_child(cam)
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "/trail.png")
	get_tree().quit()
