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
	var modes := ["drive", "dash", "seat"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--modes="):
			modes = a.substr(8).split(",")
	for id in ids:
		var idx := -1
		for i in catalog.size():
			if String(catalog[i]["id"]) == id:
				idx = i
		if idx < 0:
			print("NO CAR ", id)
			continue
		for mode in modes:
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
			var lk := float(OS.get_environment("LEVER")) if OS.get_environment("LEVER") != "" else 0.0
			(ck["wheel"] as Node3D).rotation.z = deg_to_rad(float(OS.get_environment("STEER")))
			CarModel.update_rig(ck["rig"], ck["wheel"], lk)
			var head: Vector3 = m["head"]
			var cam := Camera3D.new()
			vp.add_child(cam)
			if mode == "drive":
				cam.fov = 58
				cam.transform = CarModel.cockpit_eye(head, (ck["wheel"] as Node3D).position)
			elif mode == "dash":
				# Over the driver's shoulder for a wide look at the wheel, binnacle and fascia.
				cam.fov = 95
				cam.look_at_from_position(head + Vector3(-0.04, 0.14, -0.18), head + Vector3(0.0, -0.3, 0.6))
			elif mode == "top":
				# Plan view with the body shell hidden; a red marker sits at the in-game eye.
				for ch in (m["body"] as Node3D).get_children():
					if ch is MeshInstance3D and ch != ck["root"]:
						(ch as MeshInstance3D).visible = false
				var mk := MeshInstance3D.new()
				var sph := SphereMesh.new()
				sph.radius = 0.05
				sph.height = 0.1
				mk.mesh = sph
				mk.position = head + Vector3(0.0, 0.018, -0.16)
				var mm := StandardMaterial3D.new()
				mm.albedo_color = Color.RED
				mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mk.material_override = mm
				(m["body"] as Node3D).add_child(mk)
				cam.fov = 45
				cam.look_at_from_position(Vector3(0.0, head.y + 4.0, head.z + 0.01), Vector3(0.0, head.y, head.z))
			else:
				# From the dash back at the driver's seat, cover and door card.
				cam.fov = 70
				cam.look_at_from_position(Vector3(-head.x * 0.3, head.y - 0.02, head.z + 0.5), Vector3(head.x, head.y - 0.3, head.z - 0.25))
			cam.current = true
			# Same as Car.cockpit(): the exterior shell and wheels are hidden in the cockpit view (open buggies keep them).
			if mode != "top" and String(catalog[idx]["style"]) != "buggy":
				for part: Node in (m["body"] as Node3D).get_children():
					if part is MeshInstance3D:
						part.visible = false
				for w in m["wheels"]:
					(w as Node3D).visible = false
			if OS.get_environment("HIDEBODY") != "":
				var k2 := 0
				for n in (m["root"] as Node).find_children("*", "MeshInstance3D", true, false):
					if n.get_parent() == ck["root"] or ck["root"].is_ancestor_of(n):
						continue
					print("BODYMESH ", k2, " ", n.get_path(), " ", (n as MeshInstance3D).get_aabb())
					if str(k2) in OS.get_environment("HIDEBODY").split(","):
						(n as MeshInstance3D).visible = false
					k2 += 1
			var hide_i := OS.get_environment("HIDE")
			if hide_i != "":
				var k := 0
				for n in (ck["root"] as Node).find_children("*", "MeshInstance3D", true, false):
					if str(k) in hide_i.split(","):
						(n as MeshInstance3D).visible = false
					k += 1
				print("COUNT ", k)
			if mode == "drive":
				var eye := cam.global_position
				var probe := AABB(eye + Vector3(-0.25, -0.25, 0.0), Vector3(0.5, 0.5, 0.6))
				for n in vp.find_children("*", "MeshInstance3D", true, false):
					var mi := n as MeshInstance3D
					var bb := mi.global_transform * mi.get_aabb()
					if bb.intersects(probe):
						print("NEAR ", mi.get_parent().name, "/", mi.name, " ", bb, " eye=", eye, " head=", head)
			for _f in 8:
				await get_tree().process_frame
			await get_tree().create_timer(0.3).timeout
			vp.get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, mode])
			print("RENDER ", id, " ", mode)
			vp.queue_free()
	get_tree().quit()
