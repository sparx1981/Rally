extends Node
## Lays armco, jersey and wire fence sections along a bend with the road on one side, to check which way they face.
##   OUT=/tmp/bar xvfb-run godot --rendering-driver opengl3 --path . res://tools/bar_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/bar"
	DirAccess.make_dir_recursive_absolute(out)
	var st := Stage.new()
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 800)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/paper.gdshader")
	mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9fb8c8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#f4eee4")
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	vp.add_child(key)
	# Road runs along +x at z = 0; barriers stand at z = +3 and the outside is +z.
	var road := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 7)
	road.mesh = pm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color("#a08a66")
	road.material_override = rm
	vp.add_child(road)
	var rows := [["armco", 4.0, 3.0], ["jersey", 3.0, 6.5], ["fence", 4.0, 10.0]]
	for row in rows:
		var b := PaperKit.Builder.new(1)
		var L: float = row[1]
		var zz: float = row[2]
		var mesh: ArrayMesh = null
		match row[0]:
			"armco": mesh = st.barrier_parts._bar_mesh("armco_seg")
			"jersey": mesh = st.barrier_parts._bar_mesh("jersey_seg", Color("#c8553d"))
			"fence": mesh = st.barrier_parts._bar_mesh("wire_fence_seg")
		for k in 5:
			var p0 := Vector2(-10.0 + k * L, zz)
			var p1 := Vector2(-10.0 + (k + 1) * L, zz)
			b.add_mesh(mesh, st.barrier_parts._bar_xf(p0, p1, 0.0, 0.0, Vector2(0, 1), L))
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = mat
		vp.add_child(mi)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(-4, 3.2, -9), Vector3(0, 0.5, 5))
	cam.current = true
	for i in 6:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(out + "/bar.png")
	get_tree().quit()
