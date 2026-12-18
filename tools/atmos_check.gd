extends Node
## Photographs a stage from a chase-style camera to check fog banks, sun shafts and cloud shadows.
##   LOC=moor TOD=0 WEATHER=-1 OUT=/tmp/atm xvfb-run godot --rendering-driver opengl3 --path . res://tools/atmos_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/atm"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.data["preset"] = "high"
	var loc := OS.get_environment("LOC") if OS.get_environment("LOC") != "" else "moor"
	var tod := int(OS.get_environment("TOD")) if OS.get_environment("TOD") != "" else 0
	var def := {}
	for s: Dictionary in Catalog.stages():
		if str(s.get("loc_id", "")) == loc:
			def = s
			break
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 800)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, tod)
	print("stage ", def.get("id"), " fog=", stage.get_node_or_null("FogBanks") != null, " shafts=", stage.get_node_or_null("SunShafts") != null)
	var t: Track = stage.track
	var fb := stage.get_node_or_null("FogBanks")
	if fb != null:
		print("fog patches: ", (fb as MultiMeshInstance3D).multimesh.instance_count)
		if OS.get_environment("FOGBOOST") != "":
			((fb as MultiMeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("density", float(OS.get_environment("FOGBOOST")))
	var cam := Camera3D.new()
	cam.far = 900
	cam.fov = 65
	vp.add_child(cam)
	cam.current = true
	var k := 0
	for frac in [0.25, 0.6]:
		var i := t.index_at(t.length * frac)
		var hgt := float(OS.get_environment("HEIGHT")) if OS.get_environment("HEIGHT") != "" else 3.0
		var back := float(OS.get_environment("BACK")) if OS.get_environment("BACK") != "" else 0.0
		var jb := t.index_at(maxf(t.length * frac - back, 0.0))
		var p := Vector3(t.pts[jb].x, t.road_h_i(i) + hgt, t.pts[jb].y)
		var j := t.index_at(t.length * frac + 25.0)
		var ahead := Vector3(t.pts[j].x, t.road_h_i(j) + 1.0, t.pts[j].y)
		stage.scenery.update_stream_for_test(Vector2(p.x, p.z)) if stage.scenery.has_method("update_stream_for_test") else stage.scenery._stream(Vector2(p.x, p.z), true)
		stage.scenery.update_chimneys(Vector2(p.x, p.z), 100.0)
		cam.global_position = p
		cam.look_at(ahead)
		for _f in 8:
			await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
		vp.get_texture().get_image().save_png("%s/%s_t%d_%d.png" % [out, loc, tod, k])
		k += 1
	get_tree().quit()
