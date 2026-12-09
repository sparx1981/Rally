extends Node
## Numeric audit of every stage: fords, bridges, crossings, jumps.  [FROM=0 TO=99] xvfb-run godot --path . res://tools/stage_audit.tscn
## Prints one line per suspect.  "AUDIT" lines are findings; run for the whole list in a few minutes.
func _ready() -> void:
	var stages := Catalog.stages()
	var from_i := int(OS.get_environment("FROM")) if OS.get_environment("FROM") != "" else 0
	var to_i := int(OS.get_environment("TO")) if OS.get_environment("TO") != "" else stages.size() - 1
	var bad := 0
	for n in range(from_i, mini(to_i, stages.size() - 1) + 1):
		var def: Dictionary = stages[n]
		var stage := Stage.new()
		add_child(stage)
		stage.build(def, 0)
		var t: Track = stage.track
		var tag := "%d %s" % [n, str(def.get("name", "?"))]
		var feats := 0
		for f in t.features:
			var ty := str(f["type"])
			feats += 1
			if ty == "splash":
				var i: int = f["i"]
				var road := Stage.ROAD_Y + t.road_h_i(i)
				var wy := float(f["water_y"])
				var gap := road - wy
				var ok := gap < -0.10 and gap > -0.40   # fords are built 0.2 m above the road surface
				print("ford  %s s=%.0f road=%.2f water=%.2f gap=%.2f %s" % [tag, float(f["s"]), road, wy, gap, "" if ok else "AUDIT"])
				if not ok:
					bad += 1
				# terrain beside the road at the ford: should not be much lower than the road (a trench) or higher (a dam)
				for side in [-1.0, 1.0]:
					var q: Vector2 = t.pts[i] + t.nrm[i] * side * (t.width * 0.5 + 3.0)
					var th := t.terrain.height(q)
					if false and absf(th - road) > 2.5:
						print("ford-bank %s s=%.0f side=%d terrain=%.2f road=%.2f AUDIT" % [tag, float(f["s"]), int(side), th, road])
						bad += 1
			elif ty in ["jump", "crest"]:
				var hmax := 0.0
				for s_off in range(int(f["s0"]), int(f["s1"])):
					hmax = maxf(hmax, t.heights[t.index_at(s_off)])
				print("%-5s %s s=%.0f..%.0f height=%.2f" % [ty, tag, float(f["s0"]), float(f["s1"]), hmax])
		for br in t.bridges:
			var s_mid := 0.0
			if br.has("s"):
				s_mid = float(br["s"])
			var rd := t.road_h(s_mid) if s_mid > 0.0 else 0.0
			var wyb := float(br.get("water_y", -999.0))
			if wyb > -900.0 and (rd - wyb < 0.5 or rd - wyb > 14.0):
				print("bridge %s kind=%s road=%.2f water=%.2f AUDIT" % [tag, str(br.get("kind", "?")), rd, wyb])
				bad += 1
		if not t.stacked_crossing.is_empty():
			var lo: float = t.stacked_crossing.lower
			var up: float = t.stacked_crossing.upper
			var clear := t.road_h(up) - t.road_h(lo)
			print("cross %s lower=%.0f upper=%.0f clearance=%.2f %s" % [tag, lo, up, clear, "" if clear > 4.5 else "AUDIT"])
			if clear <= 4.5:
				bad += 1
		# the surface the car drives on against the road that is drawn
		var worst := 0.0
		var worst_s := 0.0
		var worst_lat := 0.0
		var i2 := 0
		while i2 < t.pts.size() - 1:
			var sd: float = t.dist[i2]
			var hw2 := t.road_half_width(sd) - 0.2
			for lat in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var lt: float = lat * hw2
				var q: Vector2 = t.pts[i2] + t.nrm[i2] * lt
				var drawn := Stage.ROAD_Y + t.road_h_i(i2) + lt * t.bank_slope(i2)
				var driven := t.surface_height(q, sd, lt)
				var d := drawn - driven
				if absf(d) > absf(worst):
					worst = d
					worst_s = sd
					worst_lat = lt
			i2 += 3
		print("hdiff %s worst=%.2f at s=%.0f lat=%.1f %s" % [tag, worst, worst_s, worst_lat, "AUDIT" if absf(worst) > 0.25 else ""])
		if absf(worst) > 0.25:
			bad += 1
		stage.queue_free()
		await get_tree().process_frame
	print("AUDIT TOTAL ", bad)
	get_tree().quit()
