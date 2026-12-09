extends Node
## Photographs the stacked crossing from above at three car positions to check the cutaway fade.
##   WHICH=eight|stacked OUT=/tmp/cut xvfb-run godot --rendering-driver opengl3 --path . res://tools/cutaway_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/cutaway"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data["preset"] = "high"
	var want := OS.get_environment("WHICH") if OS.get_environment("WHICH") != "" else "eight"
	var def := {}
	for s: Dictionary in Catalog.stages():
		if (want == "stacked" and s.get("stacked", false)) or (want == "eight" and str(s.get("id", "")) == "sandstone_arena"):
			def = s
			break
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 800)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, 0)
	var t: Track = stage.track
	print("stage ", def.get("id"), " stacked=", not t.stacked_crossing.is_empty(), " fade shader ok=", stage.fade_paper_mat().shader.code.contains("uniform float fade"))
	var lower: float = t.stacked_crossing.lower
	var j := t.index_at(lower)
	var centre := Vector3(t.pts[j].x, t.road_h_i(j), t.pts[j].y)
	var cam := Camera3D.new()
	cam.far = 800
	vp.add_child(cam)
	cam.current = true
	cam.global_position = centre + Vector3(0, 22, 14)
	cam.look_at(centre)
	for off in [-40.0, -26.0, -18.0, 0.0]:
		stage.update_tunnel_roof(cam, lower + off)
		for _f in 6:
			await get_tree().process_frame
		await get_tree().create_timer(0.2).timeout
		vp.get_texture().get_image().save_png("%s/cut_%d.png" % [out, int(off)])
	get_tree().quit()
