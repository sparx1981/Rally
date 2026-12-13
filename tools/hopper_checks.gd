extends "res://scripts/main.gd"
## Live driving, followed by a frozen-view paired render-cost sample.
var folder: String
var failed := false

func verify(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func capture(label: String) -> void:
	var err := get_viewport().get_texture().get_image().save_jpg(folder+"/"+label+".jpg",.97)
	verify(err == OK,label)
	print("VIEW ", label, " s=",race.player.s," gear=",race.player.gear," speed=",race.player.speed()," fov=",race.camera.fov)

func _run_shot() -> void:
	var tier := OS.get_environment("HOPPER_TIER")
	folder = OS.get_environment("HOPPER_OUT")+"/"+tier+"_"+str(Game.time_of_day)
	DirAccess.make_dir_recursive_absolute(folder)
	for k in Settings.PRESETS[tier]:
		Settings.data[k] = Settings.PRESETS[tier][k]
	Settings.data["preset"] = tier
	Settings.data["base_preset"] = tier
	Settings.apply()
	Game.no_save = true
	Game.stage_index = 114
	var selected := OS.get_environment("FLEET_CAR")
	if selected != "":
		for i in Catalog.cars().size():
			if Catalog.cars()[i].id == selected:
				Game.car_index = i
				break
	_shot["autopilot"] = true
	await _start_race()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var car := race.player
	verify(selected=="" or car.stats.id==selected,"selected vehicle")
	var cage: bool = car.stats.style in ["scorpion","buggy","sandrail"]
	var kit = car._body.get_node("SandhopperChassis" if car.stats.id=="sandhopper" else "FleetChassis")
	var finish: ShaderMaterial = kit.material_override
	var tex: Texture2D = finish.get_shader_parameter("hopper_color")
	verify(tex.get_width() == {"low":512,"medium":1024,"high":1024,"ultra":2048}[tier],"texture")
	verify((finish.get_shader_parameter("hopper_detail") != null) == (tier in ["high","ultra"]),"detail")
	await frames(12)
	var spin: float = car._spin
	var step_index := 0
	for vi in [4,3,1,5,0,2,4,1]:
		Settings.data["cockpit_fov"] = 70.0 if step_index==0 else 58.0
		step_index += 1
		Settings.data["camera"] = vi
		await frames(12)
		verify(race.camera.view_index()==vi and race._cockpit_on==(vi==4),"camera")
		verify(kit.is_visible_in_tree()==(vi!=4 or cage) and kit.hubs.size()==4,"kit")
		for i in 4:
			var expected: bool = vi!=4 or cage or (i<2 and str(car.stats.style).begins_with("concept_"))
			verify(kit.hubs[i].is_visible_in_tree()==expected,"hub")
		capture("default" if step_index==1 else ("entry" if step_index==3 else "view"+str(vi)))
	verify(absf(car._spin-spin)>.01,"wheel motion")
	race.skip_to_s(81)
	await frames(6)
	capture("tunnel")
	race.skip_to_s(865)
	await frames(65)
	print("LOOSE ",car.dust_film," dirt=",car.dirt)
	capture("gravel")
	get_tree().paused = true
	car.dirt = 0
	car.dust_film = 0
	car._update_dirt(0)
	await frames(4)
	capture("clean")
	for state in ["brake","reverse"]:
		car.gear = 0 if state=="reverse" else 2
		car.service_brake = 1.0 if state=="brake" else 0.0
		car._update_rear_lamps()
		await frames(4)
		verify(car._rev_lamps[0].visible == (state=="reverse"),state)
		capture(state)
	car.gear = 2
	car._update_rear_lamps()
	car.dirt = .95
	car._update_dirt(0)
	verify(is_equal_approx(float(finish.get_shader_parameter("dirt")),.95),"mud")
	await frames(4)
	capture("mud")
	for active in [false,true,true,false]:
		kit.visible = active
		for hub in kit.hubs:
			hub.visible = active
		await frames(12)
		var start := Time.get_ticks_usec()
		await frames(60)
		print("COST ",tier," ",active," ",(Time.get_ticks_usec()-start)/60000.0," ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("RESULT ",tier," failed=",failed)
	get_tree().quit(1 if failed else 0)
