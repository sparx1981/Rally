extends Node
## Lamp pool, window spill and headlight beam pool over a dark road, to check the baked light textures.
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/pool")
	Settings.data["preset"] = "high"
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 700)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.03, 0.04, 0.08)
	vp.add_child(env)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.09, 0.09, 0.1)
	g.material_override = gm
	vp.add_child(g)
	var lamp := LightHalo.street(Color("#ffd9a8"), 3.6, 4.5, 0.9)
	lamp.position = Vector3(-8, 3.6, 0)
	vp.add_child(lamp)
	for k in 3:
		var sp := LightHalo.window_spill(3.4, k)
		sp.position = Vector3(8 + k * 4.0, 0.1, -2)
		vp.add_child(sp)
	var bp := LightHalo.beam_pool(Color("#ffe8c0"), 9.0, 22.0, 0.3)
	bp.position = Vector3(0, 0.05, -14)
	bp.rotation.y = PI
	vp.add_child(bp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 14, 16)
	cam.look_at(Vector3(0, 0, -6))
	for _f in 8:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png("/tmp/pool/pools.png")
	get_tree().quit()
