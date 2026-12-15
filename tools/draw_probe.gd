extends "res://scripts/main.gd"
## Counts what the scene draws (draw calls by top-level node group). Run like light_cost with --stage=17 --tod=1 --wx=1 --cam=4
func _run_shot() -> void:
	Settings.apply_preset("high")
	Game.stage_index = int(_shot.get("stage", 17))
	Game.time_of_day = int(_arg_float("--tod=", 1.0))
	Game.weather_override = int(_arg_float("--wx=", 1.0))
	if OS.get_cmdline_user_args().has("--rxrace"):
		Game.mode = Game.Mode.RACE
		Settings.set_value("opponents", 5)
	await _start_race()
	if not OS.get_cmdline_user_args().has("--rxrace"):
		race.player.place_at(6000.0, 0.0)
	if race.camera:
		race.camera.force_view = int(_arg_float("--cam=", 4.0))
	for frame in 90:
		await get_tree().process_frame
	var tp := 0.0
	var tph := 0.0
	for frame in 120:
		await get_tree().process_frame
		tp += Performance.get_monitor(Performance.TIME_PROCESS)
		tph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("DP CPU process ms=", snappedf(tp / 120.0 * 1000.0, 0.01), " physics ms=", snappedf(tph / 120.0 * 1000.0, 0.01), " nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	await RenderingServer.frame_post_draw
	var vp := get_viewport().get_viewport_rid()
	print("DP total draws=", RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	print("DP PRIMS ", RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	var counts := {}
	_walk(race, counts, "", 0)
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	for k: String in keys.slice(0, 40):
		print("DP ", counts[k], "  ", k)
	get_tree().quit()


func _walk(n: Node, counts: Dictionary, group: String, depth: int) -> void:
	for c in n.get_children():
		var g: String = group
		if depth <= 1:
			g = (group + "/" if group != "" else "") + String(c.name).rstrip("0123456789@")
		if c is Node3D and not (c as Node3D).is_visible_in_tree():
			continue
		if c is Node3D and not (c as Node3D).visible:
			continue
		var add := 0
		if c is MeshInstance3D and group.begins_with("Stage/@MeshInstance"):
			var mi := c as MeshInstance3D
			var cam := get_viewport().get_camera_3d()
			var d := mi.global_position.distance_to(cam.global_position) if cam else 0.0
			if d < 160.0:
				var m: Material = mi.material_override
				var key := "near " + (m.get_class() + ":" + (str((m as ShaderMaterial).shader.resource_path.get_file()) if m is ShaderMaterial else str(m.resource_name)) if m else "nomat") + " surf=" + str(mi.mesh.get_surface_count() if mi.mesh else 0) + " shadow=" + str(mi.cast_shadow) + " vr=" + str(mi.visibility_range_end)
				counts[key] = counts.get(key, 0) + 1
		if c is MeshInstance3D:
			add = (c as MeshInstance3D).get_surface_override_material_count()
			add = maxi(add, 1)
		elif c is MultiMeshInstance3D or c is GPUParticles3D or c is CPUParticles3D:
			add = 1
		if add > 0:
			counts[g + " (" + c.get_class() + ")"] = counts.get(g + " (" + c.get_class() + ")", 0) + add
		_walk(c, counts, g, depth + 1)
