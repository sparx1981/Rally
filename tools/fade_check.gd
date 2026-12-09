extends Node
## Prints whether the stacked-crossing deck fades when a high camera is over the lower pass.  STAGE=46
func _ready() -> void:
	Settings.data["preset"] = "high"
	var def: Dictionary = Catalog.stages()[int(OS.get_environment("STAGE"))]
	var stage := Stage.new()
	add_child(stage)
	stage.build(def, 0)
	var t: Track = stage.track
	print("stacked: ", t.stacked_crossing, " deck: ", stage._stacked_deck, " road: ", stage._stacked_road)
	if stage._stacked_deck == null:
		get_tree().quit()
		return
	var cam := Camera3D.new()
	add_child(cam)
	for st in [t.stacked_crossing.lower, t.stacked_crossing.upper, t.stacked_crossing.lower + 25.0]:
		var i := t.index_at(st)
		cam.global_position = Vector3(t.pts[i].x, t.road_h_i(i) + 18.0, t.pts[i].y)
		for k in 40:
			stage.update_tunnel_roof(cam, st)
		print("station ", st, " fade deck=", stage.fade_paper_mat().get_shader_parameter("fade"), " road=", stage.fade_road_mat().get_shader_parameter("fade"), " deck visible=", stage._stacked_deck.visible, " road visible=", stage._stacked_road.visible)
	get_tree().quit()
