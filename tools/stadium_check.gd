extends Node


func _ready() -> void:
	var checked := 0
	for i in Catalog.stages().size():
		var def: Dictionary = Catalog.stages()[i]
		if not def.get("rx", {}).get("stadium", false):
			continue
		var stage := Stage.new()
		add_child(stage)
		stage.build(def)
		var tr := stage.track
		var jumps := tr.features.filter(func(f): return f.type == "jump")
		var ok := tr.tunnels.size() == 4 and tr.bridges.size() == 3 and jumps.size() == 2
		ok = ok and tr.pts[0].distance_to(tr.pts[-1]) < 0.1 and maxf(absf(Array(tr.banks).min()), absf(Array(tr.banks).max())) >= 0.09 and stage._tunnel_roofs.size() == 4
		var crossing := tr.stacked_crossing
		if crossing.is_empty():
			get_tree().quit(1)
			return
		var separation := tr.road_h(crossing.upper) - tr.road_h(crossing.lower)
		print("Crossing ", crossing, " road height difference=", separation)
		ok = ok and separation >= 7.3 and tr.point_at(crossing.upper).distance_to(tr.point_at(crossing.lower)) < 3.0
		var bounds := tr.bounds()
		ok = ok and tr.length > 1850.0 and bounds.size.x < 315.0 and bounds.size.y < 173.0
		for bridge: Dictionary in tr.bridges:
			ok = ok and not tr.tunnel_at(bridge.s, bridge.half)
		for jump: Dictionary in jumps:
			ok = ok and not tr.tunnel_at(jump.s, 20) and tr.bridge_at(jump.s, 16).is_empty()
		print("Stadium ", i, " ", def.id, " length=", tr.length, " banks=", Array(tr.banks).max(), " facilities=", ok)
		if not ok:
			get_tree().quit(1)
			return
		checked += 1
		stage.free()
	get_tree().quit(0 if checked == 2 else 1)
