extends Node
## Renders a car with its helmeted crew visible through the windows: OUT=/tmp/x xvfb-run godot --rendering-driver opengl3 --path . res://tools/crew_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/crew"
	DirAccess.make_dir_recursive_absolute(out)
	var cat := Catalog.cars()
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 900)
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
	key.rotation = Vector3(deg_to_rad(-45), deg_to_rad(150), 0)
	vp.add_child(key)
	var idx := 0
	for i in cat.size():
		if String(cat[i]["id"]) == "stiletto":
			idx = i
	var m := CarModel.build(cat[idx], idx + 1, mat)
	vp.add_child(m["root"])
	var hp: Vector3 = m["head"]
	for k in 2:
		var mesh := PropLib.tint_map("driver_bust", {Color("#ff00ff"): Color(cat[idx]["accent"]).darkened(0.35), Color("#ffff00"): Color("#efe9dc")})
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(hp.x * (1.0 if k == 0 else -1.0), hp.y - 0.54, hp.z - 0.06)
		mi.scale = Vector3.ONE * 0.9
		(m["body"] as Node3D).add_child(mi)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(-3.2, 1.6, 1.6), Vector3(0, 0.5, 0))
	cam.current = true
	for k in 6:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png(out + "/crew.png")
	get_tree().quit()
