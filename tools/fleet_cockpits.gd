extends "res://scripts/main.gd"
## Frozen race scene with the real car eye, steering rig and working instruments.
func _run_shot() -> void:
	Game.stage_index = _shot.get("stage",115)
	await _start_race()
	for i in 12:
		await get_tree().process_frame
	get_tree().paused = true
	race.player.visible = false
	var folder := OS.get_environment("FLEET_OUT")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for spec in Catalog.cars():
		if OS.get_environment("FLEET_TALL") == "1" and spec.id not in ["badger", "drover", "mule"]:
			continue
		if spec.id == "sandhopper":
			continue
		Settings.apply_preset("ultra")
		var car := Car.new()
		car.is_player = true
		race.add_child(car)
		car.setup(spec, 1, race.stage, race.stage.car_material())
		car.place_at(race.player.s, 0)
		car.mounted_view = true
		car.cockpit(true)
		car.acoustic_rpm = 5200
		car.gear = 3
		car._sync_visual(.6)
		race.camera.global_transform = car.eye_transform()
		var ck := car._cockpit
		var tiers := ["ultra"] if OS.get_environment("FLEET_QUICK")=="1" else ["ultra","high","medium","low"]
		for quality in tiers:
			Settings.apply_preset(quality)
			var tris := 0
			var surfaces := 0
			var mats := {}
			for part in ck.root.find_children("*","MeshInstance3D",true,false):
				if part.mesh == null or not part.is_visible_in_tree(): continue
				tris += part.mesh.get_faces().size()/3
				for si in part.mesh.get_surface_count():
					surfaces += 1
					mats[part.get_active_material(si)] = true
			print("CHECK ",spec.id," ",quality," ",tris," ",surfaces," ",mats.size())
			for pose in ([0,-1,1,2] if quality=="ultra" and tiers.size()>1 else [0]):
				race.camera.fov = 58 if pose else 70
				var turn: int = 0 if pose == 2 else pose
				ck.wheel.rotation.z = turn*1.6
				for j in 2:
					car._wheels[j].rotation.y = -turn*.45
				CarModel.update_rig(ck.rig,ck.wheel,0)
				for k in 3:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(folder+"/%s_%s_%d.jpg"%[spec.id,quality,pose],.95)
		car.free()
	get_tree().quit()
