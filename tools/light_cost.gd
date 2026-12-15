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
	var results := {}
	# 0 off, 1 on, 2 on without beam shadows, 3 no cones, 4 no halos/wash, 5 no dust, 6 spots only dark, 7 only shadow spots, 8 everything cheap
	for cfg in [0, 1, 0, 1]:
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		for i in spots.size():
			spots[i].spot_range = 72.0
			spots[i].visible = true
		car._lights_override = 1
		if cfg == 0:
			car._lights_override = 0
		car.set_headlight_level(race.stage.car_lamp_level())
		for i in spots.size():
			spots[i].shadow_enabled = base_shadow[i] and cfg != 2 and cfg != 8
			if cfg == 9 and i > 0:
				spots[i].shadow_enabled = false   # one shadow caster
			if cfg == 13:
				spots[i].spot_range = 45.0
			if cfg == 15 and i > 0:
				spots[i].shadow_enabled = false
				spots[i].spot_range = 50.0
			if cfg == 6:
				spots[i].visible = false
		if cfg == 3 or cfg == 8:
			for c in car._beam_cones:
				c.visible = false
		if cfg == 4 or cfg == 8:
			for h in car._halos:
				h.visible = false
			if car._wash_head:
				car._wash_head.visible = false
			if car._wash_tail:
				car._wash_tail.visible = false
		if cfg == 5 or cfg == 8:
			if car._beam_dust:
				car._beam_dust.visible = false
				car._beam_dust_extra.visible = false
		if cfg == 14:
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		if cfg == 16:
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		var vp := get_viewport()
		vp.positional_shadow_atlas_size = 4096
		vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
		if cfg == 12:
			vp.positional_shadow_atlas_size = 4096
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_DISABLED
		for f in 8:
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var n := 40
		for f in n:
			await get_tree().process_frame
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / n
		print("LC cfg=", cfg, " ms/frame=", "%.1f" % ms)
	get_tree().quit()
