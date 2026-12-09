extends Node
## Close-ups of the road's surface patches (mud, gravel, ice ...) to check how they blend into the road.
##   LOC=moor TOD=0 OUT=/tmp/patch xvfb-run godot --rendering-driver opengl3 --path . res://tools/patch_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/patch"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data["preset"] = "high"
	var loc := OS.get_environment("LOC") if OS.get_environment("LOC") != "" else "moor"
	var def := {}
	for s: Dictionary in Catalog.stages():
		if str(s.get("loc_id", "")) == loc:
			def = s
			break
	if OS.get_environment("STAGE") != "":
		def = Catalog.stages()[int(OS.get_environment("STAGE"))]
		loc = "stage" + OS.get_environment("STAGE")
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 800)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, 0)
	var t: Track = stage.track
	print("patches: ", t.patches.size())
	var cam := Camera3D.new()
	cam.far = 600
	cam.fov = 65
	vp.add_child(cam)
	cam.current = true
	var k := 0
	for pt: Dictionary in t.patches:
		if k >= 2:
			break
		var sm := (float(pt.s0) + float(pt.s1)) * 0.5
		print(pt.kind, " s=", pt.s0, "..", pt.s1, " lat=", pt.lat0, "..", pt.lat1)
		var st := float(pt.s0) - (float(OS.get_environment("BACK")) if OS.get_environment("BACK") != "" else 12.0)
		var i := t.index_at(st)
		var j := t.index_at(sm)
		cam.global_position = Vector3(t.pts[i].x, t.road_h_i(i) + (float(OS.get_environment("H")) if OS.get_environment("H") != "" else 3.2), t.pts[i].y)
		cam.look_at(Vector3(t.pts[j].x, t.road_h_i(j), t.pts[j].y))
		for _f in 8:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		vp.get_texture().get_image().save_png("%s/%s_%d.png" % [out, loc, k])
		k += 1
	get_tree().quit()
