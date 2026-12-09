extends Node
## Car on the Timberline bridge deck, chase camera.  PRESET=ultra WEATHER=rain_mist STAGE=46 OUT=dir
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/dc"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data["preset"] = OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "ultra"
	var def: Dictionary = Catalog.stages()[int(OS.get_environment("STAGE"))].duplicate()
	if OS.get_environment("WEATHER") != "":
		def["weather"] = OS.get_environment("WEATHER")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 560)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, int(OS.get_environment("TOD")) if OS.get_environment("TOD") != "" else 0)
	stage.advance_lighting(0.0)
	var t: Track = stage.track
	var mat: ShaderMaterial = stage.car_material() if stage.has_method("car_material") else ShaderMaterial.new()
	if mat.shader == null:
		mat.shader = preload("res://shaders/paper.gdshader")
		mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var cars := Catalog.cars()
	var m := CarModel.build(cars[0], 1, mat)
	var root: Node3D = m["root"]
	vp.add_child(root)
	var cam := Camera3D.new()
	cam.fov = 40
	cam.far = 420
	vp.add_child(cam)
	cam.current = true
	var st: float = float(OS.get_environment("ST")) if OS.get_environment("ST") != "" else (t.stacked_crossing.upper if not t.stacked_crossing.is_empty() else 300.0)
	var lat_m := float(OS.get_environment("LAT")) if OS.get_environment("LAT") != "" else 0.0
	for pass_i in 3:
		var s: float = st + [-12.0, 0.0, 14.0][pass_i]
		var i := t.index_at(s)
		var q2: Vector2 = t.pts[i] + t.nrm[i] * lat_m
		var p := Vector3(q2.x, t.surface_height(q2, s, lat_m) + 0.3, q2.y)
		var fwd := Vector3(t.tang[i].x, 0, t.tang[i].y)
		root.global_position = p
		root.look_at(p + fwd)
		cam.global_position = p - fwd * 13.0 + Vector3(0, float(OS.get_environment("CAMH")) if OS.get_environment("CAMH") != "" else 6.0, 0)
		cam.look_at(p + fwd * 3.0)
		for k in 30:
			stage.update(0.016, p, 100.0, s, cam, p.y)
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		vp.get_texture().get_image().save_png("%s/dc%d.png" % [out, pass_i])
	get_tree().quit()
