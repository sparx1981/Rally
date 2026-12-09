extends Node
## Renders the three tyre types on procedural wheels.
##   OUT=/tmp/tyre xvfb-run godot --rendering-driver opengl3 --path . res://tools/tyre_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/tyre"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(1500, 500)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#c9d3da")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#f4eee4")
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-40), deg_to_rad(40), 0)
	vp.add_child(key)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/paper.gdshader")
	mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var x := -1.0
	for kind in ["tarmac", "gravel", "snow"]:
		CarModel.tyre_kind = kind
		var m := CarModel._wheel_mesh(Color("#c8553d"), 0.36, 0.3, "rally1")
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.position = Vector3(x, 0.36, 0)
		mi.rotation = Vector3(0.25, 0.9, 0)
		vp.add_child(mi)
		x += 1.0
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.9, 2.6)
	vp.add_child(cam)
	cam.look_at(Vector3(0, 0.4, 0))
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "/tyre.png")
	get_tree().quit()
