extends Node
## Renders scenery props (assets/props/*.glb) with the game's paper material.
##   OUT=/tmp/props xvfb-run godot --rendering-driver opengl3 --path . res://tools/prop_render.tscn -- --props=floodlight,grandstand [--yaw=-35] [--pitch=12] [--dist=30] [--h=6] [--night]
## --h = height of the look-at point; --dist = camera distance. Writes <OUT>/<prop>.png.

func _ready() -> void:
	_run()


func _run() -> void:
	var names := "floodlight,control_tower,grandstand,tyre_stack_red".split(",")
	var yaw := -35.0
	var pitch := 12.0
	var dist := 0.0
	var h := -1.0
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/prop-renders"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--props="):
			names = a.substr(8).split(",")
		elif a.begins_with("--yaw="):
			yaw = float(a.substr(6))
		elif a.begins_with("--pitch="):
			pitch = float(a.substr(8))
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a.begins_with("--h="):
			h = float(a.substr(4))
	DirAccess.make_dir_recursive_absolute(out)
	for n in names:
		var m := PropLib.mesh(n)
		if n == "crowd":
			var rg := RandomNumberGenerator.new()
			rg.seed = 7
			m = Pieces.spectators({"accent": Color("#c8553d"), "wood": Color("#8a6a48")}, rg)["mesh"]
		if m == null:
			print("NO PROP ", n)
			continue
		var vp := SubViewport.new()
		vp.size = Vector2i(1400, 1000)
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/paper.gdshader")
		mat.set_shader_parameter("fibre", Stage.fibre_tex())
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#bcd2e0")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#f4eee4")
		env.ambient_light_energy = 0.45
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var key := DirectionalLight3D.new()
		key.light_energy = 0.8
		key.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-25), 0)
		key.shadow_enabled = true
		vp.add_child(key)
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(200, 200)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color("#8a9a6a")
		ground.material_override = gm
		vp.add_child(ground)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		vp.add_child(mi)
		var bb := m.get_aabb()
		var size := bb.size.length()
		var d := dist if dist > 0.0 else size * 1.7
		var cy := h if h >= 0.0 else bb.get_center().y
		var cam := Camera3D.new()
		cam.fov = 30
		vp.add_child(cam)
		var yr := deg_to_rad(yaw)
		cam.position = Vector3(sin(yr) * d, cy + d * sin(deg_to_rad(pitch)), -cos(yr) * d)
		cam.look_at(Vector3(0, cy, 0))
		cam.current = true
		for _f in 6:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		vp.get_texture().get_image().save_png("%s/%s.png" % [out, n])
		print("RENDER ", n)
		vp.queue_free()
	get_tree().quit()
