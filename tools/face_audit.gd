extends SceneTree
## Counts triangles per scenery kind and how many are never seen: downward faces near the ground,
## and back-to-back duplicate faces. Run: godot --headless --path . -s res://tools/face_audit.gd
func _init() -> void:
	var stages: Array = Catalog.stages()
	var seen := {}
	var tot_tri := 0
	var tot_down := 0
	var rows: Array = []
	for si in [0, 17, 40]:
		if si >= stages.size():
			continue
		var sd: Dictionary = stages[si]
		var pal: Dictionary = sd["pal"]
		for k: String in (sd["kinds"] as Dictionary).keys():
			if seen.has(k):
				continue
			seen[k] = true
			var made: Dictionary = Pieces.make(k, pal, 7, 0, str(sd["loc_id"]))
			var m: Mesh = made.get("mesh")
			if m == null or m.get_surface_count() == 0:
				continue
			var arr: Array = m.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var tris: int = v.size() / 3
			var down := 0
			for t in tris:
				var c: Vector3 = (v[t * 3] + v[t * 3 + 1] + v[t * 3 + 2]) / 3.0
				if n[t * 3].y < -0.9 and c.y < 0.25:
					down += 1
			var far_m: Mesh = Pieces.far_mesh(k, pal, made)
			var ftris := 0
			if far_m != null and far_m.get_surface_count() > 0:
				ftris = (far_m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			PaperKit.Builder.lite = true
			var lite_made: Dictionary = Pieces.make(k, pal, 7, 0, str(sd["loc_id"]))
			PaperKit.Builder.lite = false
			var ltris := (( (lite_made["mesh"] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]) as PackedVector3Array).size() / 3
			rows.append([k, tris, down, ftris, ltris])
			tot_tri += tris
			tot_down += down
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for r: Array in rows:
		print("FA %-18s tris=%5d  ground-facing=%3d far=%5d lite=%5d" % [r[0], r[1], r[2], r[3], r[4]])
	print("FA TOTAL tris=", tot_tri, " ground-facing=", tot_down)
	quit()
