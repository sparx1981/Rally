extends Node

func _ready() -> void:
	var out := OS.get_environment("EDGE_OUT")
	if out.is_empty():
		out = "user://surface_review"
	DirAccess.make_dir_recursive_absolute(out)
	for id in [0,4,8,12,24,16]:
		var stage := Stage.new()
		add_child(stage)
		stage.build(Catalog.stages()[id],0)
		var cam := Camera3D.new()
		stage.add_child(cam)
		cam.current = true
		cam.fov = 65
		var t := stage.track
		var targets := {}
		if id == 0:
			targets.sky = t.index_at(220.)
			for br in t.bridges:
				targets.bridge = br.i
				break
		for f in t.features:
			if f.type == "splash":
				targets.ford = f.i
				break
		for pt in t.patches:
			if pt.kind in ["mud","gravel"]:
				targets[pt.kind] = t.index_at((pt.s0+pt.s1)*.5)
		if id in [4,24]:
			for i in range(t.index_at(t.start_s+50.),t.index_at(t.finish_s)):
				if stage.edge_banks._bank_clear(t.dist[i],1) and stage.edge_banks._bank_row(i,1)[4].y-t.road_h(t.dist[i])>.21:
					targets.bank = i
					break
		var litter := stage.leaf_litter
		if litter and litter._cells.size():
			targets.leaves = t.index_at(litter._cells.values()[0][0].station)
		for label in targets:
			var ix: int = targets[label]
			var pos := t.pts[ix]
			var s := t.dist[ix]
			for tick in 25:
				stage.scenery.update(pos,200.,.1)
			var base := Vector3(pos.x,t.road_h(s),pos.y)
			var side := Vector3(t.nrm[ix].x,0,t.nrm[ix].y)
			var ahead := Vector3(t.tang[ix].x,0,t.tang[ix].y)
			var key := out+"/%d_%s"%[id,label]
			cam.position = base-ahead*3.+Vector3.UP*1.7
			cam.look_at(base)
			match label:
				"bank":
					base = stage.edge_banks._bank_row(ix,1)[4]
					cam.position = base-side*2.-ahead*2.+Vector3.UP*.9
					cam.look_at(base)
					await shot(key)
					for offset in range(-3,4):
						stage.edge_banks.compact_snow_bank(s+offset,t.road_half_width(s)+.85,16.)
					stage.edge_banks.refresh_snow_banks()
					print(key," compression ",base.y-stage.edge_banks._bank_row(ix,1)[4].y)
					await shot(key+"_cut")
				"leaves":
					var d = litter._cells.values()[0][0]
					base.x = d.origin.x
					base.z = d.origin.y
					cam.position = base-ahead*3.+Vector3.UP*1.2
					cam.look_at(base+Vector3.UP*.35)
					await shot(key)
					litter.disturb(d.origin-d.tang*3.,d.origin+d.tang*2.,d.station,d.tang*22.,1.)
					for frame in 15:
						litter.advance(1./60.)
					print(key," airborne ",litter._moving_count)
					await shot(key+"_wake")
					for frame in 300:
						litter.advance(1./60.)
					print(key," remaining ",litter._moving_count)
				"sky":
					cam.look_at(base+ahead*25.+Vector3.UP*3.)
					for phase in [0.,1.,2.,0.]:
						stage._apply_lighting(phase)
						await shot(key+str(phase))
				"bridge","ford":
					cam.position = base-ahead*17.+Vector3.UP*4.
					cam.look_at(base)
					await shot(key)
					cam.position = base-ahead*7.+Vector3.UP*5.
					cam.look_at(base+side*10.)
					await shot(key+"_side")
				_:
					await shot(key)
		stage.free()
	get_tree().quit()


func shot(path: String) -> void:
	for frame in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path+".jpg",.95)
