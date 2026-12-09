extends Node
## Overhead shots of a stage at given track stations, to check how surface sectors blend.
##   STAGE=46 STATIONS=200,215,730,745 HEIGHT=22 OUT=/tmp/sec xvfb-run godot --rendering-driver opengl3 --path . res://tools/sector_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/sec"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data["preset"] = OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high"
	var def: Dictionary = Catalog.stages()[int(OS.get_environment("STAGE"))].duplicate()
	if OS.get_environment("WEATHER") != "":
		def["weather"] = OS.get_environment("WEATHER")
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 640)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, int(OS.get_environment("TOD")) if OS.get_environment("TOD") != "" else 0)
	var t: Track = stage.track
	var cam := Camera3D.new()
	cam.far = 600
	cam.fov = 55
	vp.add_child(cam)
	cam.current = true
	var hgt := float(OS.get_environment("HEIGHT")) if OS.get_environment("HEIGHT") != "" else 22.0
	for st in OS.get_environment("STATIONS").split(","):
		var s := float(st)
		var i := t.index_at(s)
		var j := t.index_at(s + 14.0)
		var p := Vector3(t.pts[i].x, t.road_h_i(i) + hgt, t.pts[i].y)
		var look := Vector3(t.pts[j].x, t.road_h_i(j), t.pts[j].y)
		stage.scenery._stream(Vector2(p.x, p.z)) if stage.scenery.has_method("_stream") else null
		cam.global_position = p - (look - p).normalized() * 0.0
		cam.look_at(look + Vector3(0, 0, 0))
		for _f in 8:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		vp.get_texture().get_image().save_png("%s/s%d_%d.png" % [out, int(OS.get_environment("STAGE")), int(s)])
	get_tree().quit()
