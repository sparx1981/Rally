extends Node
## Run at --fixed-fps 60. Preset overrides are in-memory only.
func _ready() -> void:
	var out := OS.get_environment("OUT")
	if out.is_empty():
		out = "user://plumes"
	DirAccess.make_dir_recursive_absolute(out)
	for preset in ["ultra","low","medium","high"]:
		Settings.data.merge(Settings.PRESETS[preset],true)
		Settings.data.preset = preset
		Settings.data.base_preset = preset
		for id in ([24,0,114] if preset == "ultra" else [24]):
			var stage := Stage.new()
			add_child(stage)
			stage.build(Catalog.stages()[id],2 if id == 114 else 0)
			var t := stage.track
			var car := Car.new()
			car.is_player = true
			stage.add_child(car)
			car.setup(Catalog.cars()[0],1,stage,stage.car_material())
			var cam := Camera3D.new()
			stage.add_child(cam)
			cam.current = true
			cam.fov = 52.
			var start := t.start_s + 65.
			for tick in 24:
				stage.scenery.update(t.point_at(start),200.,.1)
			car.place_at(start,0.)
			car.frozen = false
			for frame in 85:
				car.place_at(start+frame*.29,0.)
				car.vel = car.fwd()*17.4
				car.v_long = 17.4
				car.throttle = .7
				car._sample_wheels(.016)
				car.slip = .6
				car.service_brake = .6 if frame > 45 else 0.
				if id == 114 and frame == 45:
					car.enable_lights(true,true)
					car.set_headlight_level(1.)
				car._sync_visual(.016)
				cam.position = car.position-car.fwd3()*8.+Vector3.UP*2.+car.right_axis3()*3.
				cam.look_at(car.position+Vector3.UP*.6)
				await RenderingServer.frame_post_draw
				if frame in [44,84]:
					print(preset," ",id," ",car._contacts," ",car.wheel_load)
					get_viewport().get_texture().get_image().save_jpg(out+"/%s_%d_%d.jpg"%[preset,id,frame],.94)
			car.wheel_surface = PackedStringArray(["mud","deep snow","gravel","ford"])
			car.wheel_load.fill(.25)
			car._update_plumes()
			print("MIXED ",car._contacts)
			for i in 4:
				print(i," ",car._active_puffs[i].color)
			assert(car._contacts == PackedStringArray(["mud","deep snow","gravel","water"]))
			assert(car._active_puffs[1].color.b > .95 and car._active_puffs[1].color.r > .9)
			car.landing_burst(.75)
			car.airborne = true
			car._update_plumes()
			assert(car._active_puffs.count(null) == 4)
			if id == 0:
				stage._apply_lighting(1.)
				cam.position.y += 24.
				var sun := stage.key_light.global_basis.z
				for angle in [-.25,0.,.25]:
					cam.look_at(cam.position+sun.rotated(Vector3.UP,angle))
					for j in 4:
						await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_jpg(out+"/sky_"+str(angle)+".jpg",.94)
			stage.free()
	get_tree().quit()
