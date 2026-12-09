extends Node
## Renders the Timberline crossing from a chase-style camera with and without the fade.  STAGE=46 OUT=dir
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/fs"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data["preset"] = "high"
	var def: Dictionary = Catalog.stages()[int(OS.get_environment("STAGE"))]
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 560)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, 0)
	var t: Track = stage.track
	var cam := Camera3D.new()
	cam.fov = 30
	cam.far = 420
	vp.add_child(cam)
	cam.current = true
	for pass_i in 2:
		var st: float = t.stacked_crossing.lower if pass_i == 0 else t.stacked_crossing.lower - 40.0
		var i := t.index_at(st)
		var car := Vector3(t.pts[i].x, t.road_h_i(i), t.pts[i].y)
		var back := Vector3(0, sin(deg_to_rad(44.0)), cos(deg_to_rad(44.0))) * 50.0
		cam.global_position = car + back
		cam.look_at(car)
		for k in 30:
			stage.update_tunnel_roof(cam, st)
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		print("fade ", stage.fade_paper_mat().get_shader_parameter("fade"))
		vp.get_texture().get_image().save_png("%s/fade%d.png" % [out, pass_i])
	get_tree().quit()
