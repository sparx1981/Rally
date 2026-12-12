extends "res://scripts/main.gd"
## Run with --fixed-fps 30 --resolution 1600x900 res://tools/pilot_baseline.tscn --
## --shot=../previews/pilot.png --stage=115 --car=18 --camera=4 --at=68 --preset=ultra
func _run_shot() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../previews"))
	Game.stage_index = _shot.get("stage",115)
	await _start_race()
	for frame in 12:
		await get_tree().process_frame
	get_tree().paused = true
	var pilot = race.player
	var ck = pilot._cockpit
	for quality in ["ultra","high","medium","low"]:
		Settings.apply_preset(quality)
		print(quality)
		var tris := 0
		var surfaces := 0
		var mats := {}
		for mesh_node in ck.root.find_children("*","MeshInstance3D",true,false):
			if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): continue
			tris += mesh_node.mesh.get_faces().size()/3
			for si in mesh_node.mesh.get_surface_count():
				surfaces += 1
				mats[mesh_node.get_active_material(si)] = true
		var cam = pilot.get_viewport().get_camera_3d()
		print("BASE ",pilot.stats.id," ",tris," surfaces ",surfaces," mats ",mats.size()," cam ",cam.fov," near ",cam.near)
		for angle in [70,58]:
			cam.fov = angle
			for dir in [-1,0,1]:
				ck.wheel.rotation.z = dir * 1.6
				for j in 2: pilot._wheels[j].rotation.y = -dir * 0.45
				CarModel.update_rig(ck.rig,ck.wheel,0.0)
				for k in 4: await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("../previews/finish_%s_%d_%d.png" % [quality,angle,dir])
				if angle==70 and dir==0 and quality=="ultra":
					var inv = pilot._body.global_transform.affine_inverse()
					var shot_cam = inv * cam.global_transform
					var snapshot = {"camera":[str(shot_cam.origin),str(shot_cam.basis.y),str(-shot_cam.basis.z)],"parts":[]}
					for part in pilot._model.root.find_children("*","MeshInstance3D",true,false):
						if not part.is_visible_in_tree() or not part.mesh: continue
						var xf = inv * part.global_transform
						for surface in part.mesh.get_surface_count():
							var arrays = part.mesh.surface_get_arrays(surface)
							var verts: PackedVector3Array = xf * arrays[Mesh.ARRAY_VERTEX]
							var idx = arrays[Mesh.ARRAY_INDEX]
							snapshot.parts.append([part.name,Array(verts.to_byte_array().to_float32_array()),Array(idx) if idx!=null else range(verts.size())])
					FileAccess.open("../previews/pose.json",FileAccess.WRITE).store_string(JSON.stringify(snapshot))
	get_tree().quit()
