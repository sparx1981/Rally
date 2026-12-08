extends Node
# Dev preview: every textured sponsor board, built through the real Pieces + Scenery decal path.
func _ready() -> void:
	_run()


func _run() -> void:
	var root_n := Node3D.new()
	add_child(root_n)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#c9d8e6")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment = e
	root_n.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 160, 0)
	root_n.add_child(sun)
	var sc := Scenery.new()
	root_n.add_child(sc)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var seen := {}
	var xi := 0
	for kind in ["billboard", "banner"]:
		seen.clear()
		for seed_v in 80:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_v
			var info: Dictionary = Pieces.billboard(rng) if kind == "billboard" else Pieces.banner(rng)
			var d: Array = info.get("decals", [])
			if d.is_empty():
				continue
			var key: String = d[0]["tex"]
			if seen.has(key):
				continue
			seen[key] = true
			var mi := MeshInstance3D.new()
			mi.mesh = info["mesh"]
			mi.material_override = mat
			mi.position = Vector3(xi * 6.6 if kind == "billboard" else (xi - 3) * 6.6, 0 if kind == "billboard" else -3.2, 0)
			root_n.add_child(mi)
			sc._make_decals(mi, info)
			xi += 1
		xi = 3 if kind == "billboard" else 0
	var cam := Camera3D.new()
	cam.position = Vector3(10, 1.5, 17)
	cam.look_at(Vector3(6.6, 0.0, 0))
	cam.fov = 50
	root_n.add_child(cam)
	cam.current = true
	await get_tree().create_timer(1.0).timeout
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT"))
	get_tree().quit()
