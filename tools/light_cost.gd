extends "res://scripts/main.gd"
## Headlight cost probe (software GL, so only relative numbers mean anything).
## Run: xvfb-run -a godot --rendering-driver opengl3 --resolution 960x540 --path . res://tools/light_cost.tscn -- --shot=x.png --stage=0 --tod=2
func _run_shot() -> void:
	Game.stage_index = int(_shot.get("stage", 0))
	Game.time_of_day = int(_shot.get("tod", 2))
	await _start_race()
	for frame in 30:
		await get_tree().process_frame
	var car = race.player
	if car._lights.is_empty():
		car.toggle_headlights()   # daylight stages build the lamps on demand
	var lights: Array = car._lights.duplicate()
	var spots: Array = []
	for l in lights:
		if l is SpotLight3D:
			spots.append(l)
	print("LC spots=", spots.size(), " shadowing=", spots.filter(func(s): return s.shadow_enabled).size(), " lights_total=", lights.size(), " cones=", car._beam_cones.size(), " halos=", car._halos.size(), " dust=", car._beam_dust != null)
	var base_shadow: Array = spots.map(func(s): return s.shadow_enabled)
	var base_energy: Array = spots.map(func(s): return s.light_energy)
	var omnis: Array = lights.filter(func(l): return l is OmniLight3D)
	print("LC omnis=", omnis.size())
	# 0 off, 1 as shipped, 2 cones single-sided, 3 one merged lamp, 4 no omni fill, 5 no cones, 6 no dust, 7 no halos/wash
	for cfg in [0, 1, 2, 3, 4, 5, 6, 7, 1, 0]:
		car._lights_override = 0 if cfg == 0 else 1
		car.set_headlight_level(race.stage.car_lamp_level())
		for i in spots.size():
			spots[i].shadow_enabled = base_shadow[i]
			spots[i].light_energy = base_energy[i]
			spots[i].visible = true
		for o in omnis:
			o.visible = cfg != 4
		var cone_mat: ShaderMaterial = car._beam_cone_mat
		if cone_mat != null:
			cone_mat.shader = load("res://shaders/beam_cone.gdshader") if cfg != 2 else load("res://shaders/beam_cone.gdshader")
		if cfg == 3 and spots.size() > 1:
			spots[1].visible = false
			spots[0].light_energy = base_energy[0] * 2.0
		for c in car._beam_cones:
			c.visible = cfg != 5 and cfg != 0
		if car._beam_dust:
			car._beam_dust.visible = cfg != 6 and cfg != 0
			car._beam_dust_extra.visible = cfg != 6 and cfg != 0
		for h in car._halos:
			h.visible = cfg != 7 and cfg != 0
		if car._wash_head:
			car._wash_head.visible = cfg != 7 and cfg != 0
		if car._wash_tail:
			car._wash_tail.visible = cfg != 7 and cfg != 0
		for f in 8:
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var n := 70
		for f in n:
			await get_tree().process_frame
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / n
		print("LC cfg=", cfg, " ms/frame=", "%.1f" % ms)
	get_tree().quit()
