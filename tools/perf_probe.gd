extends "res://scripts/main.gd"
## Perf probe: --preset= --stage= --tod= --wx= --cam= ; stays at the start line, reports frame ms / draws / prims.
func _run_shot() -> void:
	var args := OS.get_cmdline_user_args()
	var pre := "ultra"
	for a in args:
		if a.begins_with("--preset="):
			pre = a.substr(9)
	Settings.apply_preset(pre)
	for a in args:   # --set=key=value (true/false/number) overrides a setting after the preset
		if a.begins_with("--set="):
			var kv := a.substr(6).split("=")
			if kv.size() == 2:
				var v: Variant = (kv[1] == "true") if kv[1] in ["true", "false"] else float(kv[1])
				Settings.set_value(kv[0], v)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Game.stage_index = int(_shot.get("stage", 102))
	for a in args:   # --rx=<circuit id> picks a rallycross circuit by id
		if a.begins_with("--rx="):
			for si in Catalog.stages().size():
				if str(Catalog.stages()[si].get("id", "")) == a.substr(5):
					Game.stage_index = si
	Game.time_of_day = int(_arg_float("--tod=", 1.0))
	Game.weather_override = int(_arg_float("--wx=", 2.0))
	print("PP loading")
	await _start_race()
	print("PP loaded")
	if race.camera:
		race.camera.force_view = int(_arg_float("--cam=", 4.0))
	for frame in (25 if not OS.get_cmdline_user_args().has("--png") else 90):
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var n := 20
	var proc := 0.0
	var phys := 0.0
	for frame in n:
		await get_tree().process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("PP script_process_ms=%.2f script_physics_ms=%.2f" % [proc / n * 1000.0, phys / n * 1000.0])
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / n
	await RenderingServer.frame_post_draw
	var vp := get_viewport().get_viewport_rid()
	var draws := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var sdraws := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var sprims := RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var lights := 0
	var groups := {}
	for l in get_tree().root.find_children("*", "Light3D", true, false):
		if (l as Light3D).is_visible_in_tree():
			lights += 1
			var gk := "%s <- %s%s" % [l.get_class(), str(l.get_parent().get_class()), "" if (l as Light3D).light_cull_mask != 0 else " (cull 0)"]
			groups[gk] = int(groups.get(gk, 0)) + 1
	if OS.get_cmdline_user_args().has("--lightgroups"):
		print("PP lightgroups ", groups, " fixtures=", Stage._fixture_lights.size())
	print("PP preset=%s frame_ms=%.2f draws=%d prims=%d shadow_draws=%d shadow_prims=%d nodes=%d lights=%d" % [pre, ms, draws, prims, sdraws, sprims, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), lights])
	for vp_node: Node in get_tree().root.find_children("*", "SubViewport", true, false):
		var sv := vp_node as SubViewport
		var rid := sv.get_viewport_rid()
		print("PP subviewport %s size=%s update=%d draws=%d shadow_prims=%d" % [str(sv.get_path()).right(60), str(sv.size), sv.render_target_update_mode,
			RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	if race and race.player and not race.player._cockpit.is_empty():
		var croot: Node = race.player._cockpit["root"]
		var n_inst := 0
		var n_surf := 0
		var n_shadow := 0
		for g: Node in croot.find_children("*", "GeometryInstance3D", true, false):
			var gi := g as GeometryInstance3D
			if not gi.is_visible_in_tree():
				continue
			n_inst += 1
			if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				n_shadow += 1
				print("PP caster %s %s aabb=%s" % [gi.get_class(), gi.name, str(gi.get_aabb().size)])
			if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
				n_surf += (gi as MeshInstance3D).mesh.get_surface_count()
			elif gi is MultiMeshInstance3D:
				n_surf += 1
		print("PP cockpit instances=%d surfaces=%d shadow_casters=%d lights=%d" % [n_inst, n_surf, n_shadow, croot.find_children("*", "Light3D", true, false).size()])
		var car_inst := 0
		for g: Node in race.player.find_children("*", "GeometryInstance3D", true, false):
			if (g as GeometryInstance3D).is_visible_in_tree():
				car_inst += 1
		print("PP whole car visible instances=%d" % car_inst)
	var mrid := get_viewport().get_viewport_rid()
	print("PP main viewport draws=%d shadow_prims=%d" % [RenderingServer.viewport_get_render_info(mrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(mrid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	for l: Node in get_tree().root.find_children("*", "Light3D", true, false):
		var lt := l as Light3D
		if lt.shadow_enabled and lt.is_visible_in_tree():
			print("PP shadowed light %s %s layers=%d" % [lt.get_class(), str(lt.get_path()).right(50), lt.layers])
	if _shot.has("path") and OS.get_cmdline_user_args().has("--png"):
		get_viewport().get_texture().get_image().save_png(_shot["path"])
	get_tree().quit()
