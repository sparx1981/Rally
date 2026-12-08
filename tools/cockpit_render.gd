extends Node
## Renders car cockpits: the driver's eye view and an over-the-shoulder view with the body shell hidden.
##   OUT=/tmp/cockpits xvfb-run godot --rendering-driver opengl3 --path . res://tools/cockpit_render.tscn -- --cars=classic,stratos,evo,truck
## Writes <OUT>/<id>_drive.png and <OUT>/<id>_shoulder.png.

func _ready() -> void:
	_run()


func _run() -> void:
	var ids := "classic,stratos,evo,truck".split(",")
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/cockpit-renders"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cars="):
			ids = a.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var catalog := Catalog.cars()
	for id in ids:
		var idx := -1
		for i in catalog.size():
			if String(catalog[i]["id"]) == id:
				idx = i
		if idx < 0:
			print("NO CAR ", id)
			continue
		for mode in ["drive", "dash", "seat"]:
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
			env.ambient_light_energy = 0.55
			var we := WorldEnvironment.new()
			we.environment = env
			vp.add_child(we)
			var key := DirectionalLight3D.new()
			key.light_energy = 0.8
			key.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-25), 0)
			vp.add_child(key)
			var m := CarModel.build(catalog[idx], idx + 1, mat)
			var root: Node3D = m["root"]
			vp.add_child(root)
			var ck := CarModel.build_cockpit(catalog[idx], m, mat)
			(m["body"] as Node3D).add_child(ck["root"])
			var head: Vector3 = m["head"]
			var cam := Camera3D.new()
			vp.add_child(cam)
			if mode == "drive":
				cam.fov = 75
				cam.position = head
				cam.rotation.y = PI   # the car faces +z in its own frame; the camera looks down -z by default
				cam.rotation.x = -0.05
			elif mode == "dash":
				# Over the driver's shoulder for a wide look at the wheel, binnacle and fascia.
				cam.fov = 95
				cam.look_at_from_position(head + Vector3(-0.04, 0.14, -0.18), head + Vector3(0.0, -0.3, 0.6))
			else:
				# From the dash back at the driver's seat, cover and door card.
				cam.fov = 70
				cam.look_at_from_position(Vector3(-head.x * 0.3, head.y - 0.02, head.z + 0.5), Vector3(head.x, head.y - 0.3, head.z - 0.25))
			cam.current = true
			for _f in 8:
				await get_tree().process_frame
			await get_tree().create_timer(0.3).timeout
			vp.get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, mode])
			print("RENDER ", id, " ", mode)
			vp.queue_free()
	get_tree().quit()
