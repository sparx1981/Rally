extends Node
## Renders catalog cars with the game's own paper material onto a transparent background, for printed artwork (sponsor boards).
##   OUT=/tmp/cars godot --rendering-driver opengl3 --path . res://tools/car_render.tscn -- --cars=lince,vortex --yaw=-35 --pitch=10
## Writes <OUT>/<id>.png (1800x800, transparent). Needs a display (xvfb-run) because it renders.

func _ready() -> void:
	_run()


func _run() -> void:
	var ids := "lince,vortex,stiletto".split(",")
	var gloss := false
	var near := false         # --near: the player's own car, with the fine trim and no distance meshes
	var brake := false
	var dist := 7.4
	var yaw := -38.0
	var pitch := 9.0
	var pbr := false          # build the shader as the game does for baked cars (#define PBR_CARS) with the exterior flag (rim) on
	var detail := false       # --detail: also bind the SubCraft detail atlas (wear, mud, dust, scratches); implies --pbr
	var grime := 0.5
	var livery := 0
	var race_number := -1
	var fov := 24.0           # the game's chase cameras: Low chase is --dist=7.8 --pitch=10 --fov=62, Close chase 13 / 24 / 40
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/car-renders"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tier="):
			Settings.data["base_preset"] = a.substr(7)
		elif a.begins_with("--cars="):
			ids = a.substr(7).split(",")
		elif a.begins_with("--yaw="):
			yaw = float(a.substr(6))
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))   # camera distance in metres (the default 7.4 fills the frame; past 40 the baked cars switch to their LOD meshes)
		elif a == "--nolod":
			CarModel.lod_enabled = false   # compare with the generator's full-detail meshes at every distance
		elif a == "--brake":
			brake = true   # tip the wing flaps up as they are under braking
		elif a == "--pbr":
			pbr = true
		elif a == "--detail":
			pbr = true
			detail = true
		elif a.begins_with("--fov="):
			fov = float(a.substr(6))
		elif a.begins_with("--grime="):
			grime = float(a.substr(8))
		elif a.begins_with("--livery="):
			livery = clampi(int(a.substr(9)), 0, Catalog.LIVERY_NAMES.size() - 1)
		elif a.begins_with("--number="):
			race_number = int(a.substr(9))
		elif a == "--near":
			near = true
		elif a == "--gloss":
			gloss = true   # switch on what the stage sets for cars (rim light, clear coat) so material differences are visible
		elif a == "--procedural":
			CarModel.use_glb = false   # skip res://assets/cars/*.glb and render the generator's own model
		elif a.begins_with("--pitch="):
			pitch = float(a.substr(8))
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
		var vp := SubViewport.new()
		vp.size = Vector2i(1800, 800)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/paper.gdshader")
		mat.set_shader_parameter("fibre", Stage.fibre_tex())
		if pbr:
			var variant := Shader.new()
			variant.code = mat.shader.code.replace("//DEFINES", "#define PBR_CARS")
			mat.shader = variant
			mat.set_shader_parameter("fibre", Stage.fibre_tex())
			mat.set_shader_parameter("rim", 1.0)
			mat.set_shader_parameter("car_grime", grime)
			if detail:
				mat.set_shader_parameter("car_detail_tex", load("res://assets/cars/detail_atlas.png"))
				mat.set_shader_parameter("car_detail", 1.0)
				mat.set_shader_parameter("fleet_finish_maps", load("res://assets/cars/fleet_finish.png"))
				mat.set_shader_parameter("marten_finish_maps", load("res://assets/cars/marten_finish.png"))
				mat.set_shader_parameter("car_finish", 1.0)
		if gloss:
			mat.set_shader_parameter("rim", 1.0)
			mat.set_shader_parameter("car_paint", 1.0)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#f4eee4")
		env.ambient_light_energy = 0.3
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var key := DirectionalLight3D.new()
		key.light_color = Color("#fbeedd")
		key.light_energy = 0.6
		key.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-25), 0)
		key.shadow_enabled = true
		vp.add_child(key)
		var fill := DirectionalLight3D.new()
		fill.light_color = Color("#f2dcc2")
		fill.light_energy = 0.3
		fill.rotation = Vector3(deg_to_rad(-25), deg_to_rad(40), 0)
		vp.add_child(fill)
		var m := CarModel.build(Catalog.livery(catalog[idx], livery), idx + 1 if race_number < 0 else race_number, mat, near)
		var root: Node3D = m["root"]
		if id == "sandhopper" and OS.get_cmdline_user_args().has("--check-hopper"):
			_check_hopper(m)
		if brake:
			for flap: Node3D in m.get("flaps", []):
				flap.rotation.x = 0.55
		root.rotation.y = deg_to_rad(yaw)
		vp.add_child(root)
		var cam := Camera3D.new()
		cam.fov = fov
		vp.add_child(cam)
		var d := dist
		cam.position = Vector3(0, 0.8 + d * sin(deg_to_rad(pitch)), d * cos(deg_to_rad(pitch)))
		cam.look_at(Vector3(0, 0.55, 0))
		if d > 20.0 and fov == 24.0:
			cam.fov = 24.0 * 7.4 / d * 2.0   # keep the car readable when it is far away
		cam.current = true
		for _f in 6:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		vp.get_texture().get_image().save_png("%s/%s.png" % [out, id])
		print("RENDER ", id)
		vp.queue_free()
	get_tree().quit()


func _check_hopper(model: Dictionary) -> void:
	var original = Settings.g("base_preset")
	var kit: MeshInstance3D = model.body.get_node("SandhopperChassis")
	var counts := {"low":892, "medium":3932, "high":8964, "ultra":13828}
	for tier in counts:
		Settings.data["base_preset"] = tier
		Settings.changed.emit("preset")
		var triangles := kit.mesh.get_faces().size() / 3
		var tags: PackedVector2Array = kit.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		var classes := {}
		for tag in tags:
			classes[roundi(tag.y*10)] = true
		assert(classes.has(1) and classes.has(4))
		for wheel in model.wheels:
			var trim: MeshInstance3D = wheel.get_child(0).get_node("SandhopperTrim")
			assert(trim.visibility_range_end == kit.visibility_range_end)
			assert(is_equal_approx(signf(wheel.position.x), signf(trim.basis.x.x)))
			triangles += trim.mesh.get_faces().size() / 3
		print("Sandhopper ",tier," added triangles ",triangles," material classes ",classes.keys())
		assert(triangles == counts[tier])
	Settings.data["base_preset"] = original
	Settings.changed.emit("preset")
