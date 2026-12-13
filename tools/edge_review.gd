extends Node

func _ready() -> void:
	var out := OS.get_environment("EDGE_OUT")
	if out.is_empty():
		out = "user://edge_review"
	DirAccess.make_dir_recursive_absolute(out)
	for id in [36,0,114,40,45,55]:
		var stage := Stage.new()
		add_child(stage)
		stage.build(Catalog.stages()[id],0)
		var cam := Camera3D.new()
		stage.add_child(cam)
		cam.current = true
		cam.fov = 65
		var t := stage.track
		var ix := t.index_at(250.)
		var sign_v := 1.
		if id == 36:
			for i in range(ix,t.pts.size()-30):
				if t.exposed_drop(i,1.) and t.exposed_drop(i+15,1.):
					ix = i
					break
		var pos := t.pts[ix]
		for tick in 25:
			stage.scenery.update(pos,200.,.1)
		var base := Vector3(pos.x,t.road_h(t.dist[ix]),pos.y)
		var outwards := Vector3(t.nrm[ix].x,0,t.nrm[ix].y)*sign_v
		var ahead := Vector3(t.tang[ix].x,0,t.tang[ix].y)
		for view in 3:
			cam.position = base + [Vector3.UP*1.7, outwards*36.+Vector3.UP*6.,outwards*7.+Vector3.UP*8.-ahead*10.][view]
			cam.look_at(base + [ahead*16.,outwards*13.-Vector3.UP*3.,ahead*6.][view])
			for frame in 4:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(out+"/%d_%d.jpg"%[id,view],.95)
		print("REVIEW ",stage.def.id," ",t.dist[ix])
		stage.free()
	get_tree().quit()
