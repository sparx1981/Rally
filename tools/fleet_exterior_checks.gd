extends "res://scripts/main.gd"
## Deterministic fleet fixture. The driving and lighting checks run separately.
func _run_shot() -> void:
	var tier := OS.get_environment("FLEET_TIER")
	for k in Settings.PRESETS[tier]:
		Settings.data[k] = Settings.PRESETS[tier][k]
	Settings.data["preset"] = tier
	Settings.data["base_preset"] = tier
	Settings.apply()
	Game.stage_index = 114
	Game.no_save = true
	_shot["autopilot"] = true
	await _start_race()
	for i in 6:
		await get_tree().process_frame
	_paused = true  # Prevent focus loss from opening the pause menu during capture.
	get_tree().paused = true
	race._hud_layer.hide()
	race.player.visible = false
	var folder := OS.get_environment("FLEET_OUT")+"/"+tier
	DirAccess.make_dir_recursive_absolute(folder)
	var failures := 0
	for spec in Catalog.cars():
		var car := Car.new()
		car.is_player = true
		race.add_child(car)
		car.setup(spec,1,race.stage,race.stage.car_material())
		car.place_at(38,0)
		car.frozen = false
		car.dirt = .5
		car.service_brake = .8
		car._sync_visual(.12)
		var pilot: bool = spec.id == "sandhopper"
		var kit = car._body.get_node("SandhopperChassis" if pilot else "FleetChassis")
		var mat: ShaderMaterial = kit.material_override
		var tex: Texture2D = mat.get_shader_parameter("hopper_color")
		var ok: bool = tex.get_width() == {"low":512,"medium":1024,"high":1024,"ultra":2048}[tier]
		ok = ok and ("fleet" in tex.resource_path) != pilot and kit.hubs.size()==4
		ok = ok and is_equal_approx(float(mat.get_shader_parameter("dirt")),.5)
		ok = ok and car._brake_lamps[0].visible
		var tris: int = kit.mesh.get_faces().size()/3
		for hub in kit.hubs:
			tris += hub.mesh.get_faces().size()/3
			ok = ok and signf(hub.get_parent().get_parent().position.x)==signf(hub.basis.x.x)
		if spec.style in ["sandrail","scorpion"]:
			ok = ok and car._model.fans.size()==2
			var angle: float = car._fan_angle
			car._sync_visual(.04)
			ok = ok and car._fan_angle != angle
		car.cockpit(true)
		var open_cage: bool = spec.style in ["buggy","scorpion","sandrail"]
		ok = ok and kit.visible == open_cage
		for i in 4:
			var exposed: bool = open_cage or (i<2 and str(spec.style).begins_with("concept_"))
			ok = ok and kit.hubs[i].is_visible_in_tree()==exposed
		if tier=="ultra" and (open_cage or str(spec.style).begins_with("concept_")):
			race.camera.global_transform = car.eye_transform()
			race.camera.fov = 58
			for j in 3:
				await RenderingServer.frame_post_draw
			ok = get_viewport().get_texture().get_image().save_jpg(folder+"/"+spec.id+"_seat.jpg",.94)==OK and ok
		car.cockpit(false)
		ok = ok and kit.visible
		race.camera.position = car.to_global(Vector3(-1.55,1.68,-6.55))
		race.camera.look_at(car.to_global(Vector3(0,.79,0)))
		race.camera.fov = 30
		for j in 3:
			await RenderingServer.frame_post_draw
		ok = get_viewport().get_texture().get_image().save_jpg(folder+"/"+spec.id+".jpg",.94)==OK and ok
		print("FLEET ",spec.id," ",tier," ",tris," ",ok)
		if not ok:
			failures += 1
		car.free()
	print("FAILURES ",failures)
	get_tree().quit(1 if failures else 0)
