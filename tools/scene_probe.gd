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
	var want := OS.get_environment("LOC")
	Settings.data["preset"] = OS.get_environment("PRESET") if OS.get_environment("PRESET") != "" else "high"
	for s: Dictionary in Catalog.stages():
		if want != "" and str(s.get("loc_id", "")) == want:
			def = s
			break
		if want == "" and s.has("rx"):
			def = s
			break
	if want != "":
		await _scenic(def, out)
		return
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


## LOC=harbour: print which building types the location's library holds and photograph the roadside at a few stations.
func _scenic(def: Dictionary, out: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 800)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	Settings.set_value("popups", false)
	var stage := Stage.new()
	vp.add_child(stage)
	stage.build(def, 0)
	var found := []
	for k in stage.scenery.lib.keys():
		if k in Pieces.BUILDINGS:
			found.append(k)
	print("BUILDINGS ", def.loc_id, " ", found)
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 600
	vp.add_child(cam)
	cam.current = true
	var shots := 0
	var done := {}
	for pl: Dictionary in stage.scenery.placements:
		var kind: String = pl.kind
		if not kind in Pieces.BUILDINGS or done.has(kind):
			continue
		done[kind] = true
		var pos: Vector2 = pl.pos
		var away := Vector2(sin(float(pl.out_yaw)), cos(float(pl.out_yaw)))
		var cp := pos - away * 20.0
		stage.scenery._stream(pos, true)
		var gy: float = stage.track.terrain.height(pos)
		cam.global_position = Vector3(cp.x, maxf(stage.track.terrain.height(cp), gy) + 9.0, cp.y)
		cam.look_at(Vector3(pos.x, gy + 2.5, pos.y))
		for _f in 10:
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		vp.get_texture().get_image().save_png("%s/%s_%s.png" % [out, def.loc_id, kind])
		print("SHOT ", kind)
	var seen_bar := {}
	for bar: Dictionary in stage.track.barriers:
		var bk: String = bar["kind"]
		if not bk in ["fence", "wall"]:
			continue
		var variant_key: String = bk + str(int(float(bar["s0"]) * 0.37 + float(bar["side"]) * 3.0) % 5 if bk == "fence" else int(float(bar["s0"]) / 40.0) % 2)
		if seen_bar.has(variant_key) or seen_bar.size() >= 6:
			continue
		seen_bar[variant_key] = true
		var sm: float = float(bar["s0"]) + 8.0
		var ib := stage.track.index_at(sm)
		var sd: float = bar["side"]
		var wallp: Vector2 = stage.track.pts[ib] + stage.track.nrm[ib] * sd * stage.track.barrier_wall(bar, sm)
		stage.scenery._stream(wallp, true)
		var tgv: Vector2 = stage.track.tang[ib]
		var camp: Vector2 = wallp - stage.track.nrm[ib] * sd * 2.6 - tgv * 5.0
		var gy2: float = stage.track.elev[ib]
		cam.global_position = Vector3(camp.x, gy2 + 1.5, camp.y)
		cam.look_at(Vector3(wallp.x + tgv.x * 4.0, gy2 + 0.5, wallp.y + tgv.y * 4.0))
		for _f in 10:
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		vp.get_texture().get_image().save_png("%s/%s_%s.png" % [out, def.loc_id, variant_key])
		print("SHOT ", variant_key)
	var bn := 0
	for br: Dictionary in stage.track.bridges:
		if bn >= 2:
			break
		var mid: Vector2 = ((br["a"] as Vector2) + (br["b"] as Vector2)) * 0.5
		var ci: int = br["i"]
		var nrm: Vector2 = stage.track.nrm[ci]
		var tg: Vector2 = stage.track.tang[ci]
		var cp: Vector2 = stage.track.pts[ci] - tg * (float(br["half"]) + 16.0) + nrm * 9.0
		mid = stage.track.pts[ci]
		stage.scenery._stream(mid, true)
		var by: float = stage.track.road_h_i(ci)
		cam.global_position = Vector3(cp.x, by + 7.0, cp.y)
		cam.look_at(Vector3(mid.x, by + 2.0, mid.y))
		for _f in 10:
			await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		vp.get_texture().get_image().save_png("%s/%s_bridge_%d.png" % [out, def.loc_id, bn])
		print("SHOT bridge ", br["kind"])
		bn += 1
	get_tree().quit()
