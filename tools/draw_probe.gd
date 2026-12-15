extends "res://scripts/main.gd"
## Counts what the scene draws (draw calls by top-level node group). Run like light_cost with --stage=17 --tod=1 --wx=1 --cam=4
func _run_shot() -> void:
	Settings.apply_preset("high")
	Game.stage_index = int(_shot.get("stage", 17))
	Game.time_of_day = 1
	Game.weather_override = 1
	await _start_race()
	race.player.place_at(6000.0, 0.0)
	if race.camera:
		race.camera.force_view = 4
	for frame in 90:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var vp := get_viewport().get_viewport_rid()
	print("DP total draws=", RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	var counts := {}
	_walk(race, counts, "")
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	for k: String in keys.slice(0, 25):
		print("DP ", counts[k], "  ", k)
	get_tree().quit()


func _walk(n: Node, counts: Dictionary, group: String) -> void:
	for c in n.get_children():
		var g: String = group if group != "" else String(c.name)
		if c is Node3D and not (c as Node3D).visible:
			continue
		var add := 0
		if c is MeshInstance3D:
			add = (c as MeshInstance3D).get_surface_override_material_count()
			add = maxi(add, 1)
		elif c is MultiMeshInstance3D or c is GPUParticles3D or c is CPUParticles3D:
			add = 1
		if add > 0:
			counts[g + " (" + c.get_class() + ")"] = counts.get(g + " (" + c.get_class() + ")", 0) + add
		_walk(c, counts, g)
