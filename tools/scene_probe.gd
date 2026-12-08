extends Node
## Builds the first rallycross circuit and photographs the trackside props from the road.
##   OUT=/tmp/probe xvfb-run godot --rendering-driver opengl3 --path . res://tools/scene_probe.tscn
## Writes <OUT>/tower.png, grandstand.png, floodlight.png.

func _ready() -> void:
	_run()


func _run() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/scene-probe"
	DirAccess.make_dir_recursive_absolute(out)
	var def := {}
	for s: Dictionary in Catalog.stages():
		if s.has("rx"):
			def = s
			break
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 900)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, 0)
	var t: Track = stage.track
	var shots := {"tower": 46.0, "floodlight": t.length * 0.5 / 3.0, "grandstand": 0.0}
	if stage.rx_props != null:
		for band: Array in def.rx.get("bank", []):
			if float(band[2]) > 0.05:
				shots["grandstand"] = (float(band[0]) + float(band[1])) * 0.5 * t.length
				break
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 800
	vp.add_child(cam)
	cam.current = true
	for k: String in shots:
		var s: float = shots[k]
		var j := t.index_at(s)
		var side := 1.0 if k != "floodlight" else 1.0
		var target: Vector3 = Vector3(t.pts[j].x, t.road_h_i(j), t.pts[j].y) + Vector3(t.nrm[j].x, 0, t.nrm[j].y) * (16.0 if k == "tower" else 13.0)
		var height := 4.0 if k == "tower" else (14.0 if k == "floodlight" else 3.0)
		var back := 30.0 if k != "floodlight" else 36.0
		cam.global_position = Vector3(t.pts[j].x, t.road_h_i(j) + 3.0, t.pts[j].y) - Vector3(t.nrm[j].x, 0, t.nrm[j].y) * 8.0 - Vector3(t.tang[j].x, 0, t.tang[j].y) * (back * 0.5)
		cam.look_at(target + Vector3(0, height, 0))
		for _f in 8:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		vp.get_texture().get_image().save_png("%s/%s.png" % [out, k])
		print("SHOT ", k)
	get_tree().quit()
