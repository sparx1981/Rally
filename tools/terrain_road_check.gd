extends Node
## Reports where terrain pokes above the road surface (terrain through the track).
##   xvfb-run godot --rendering-driver opengl3 --path . res://tools/terrain_road_check.tscn   [LOC=<location id>]
func _ready() -> void:
	var want := OS.get_environment("LOC")
	for sd: Dictionary in Catalog.stages():
		if want != "" and String(sd["loc_id"]) != want:
			continue
		var st := Stage.new()
		add_child(st)
		st.build(sd)
		var tr = st.track
		var worst := -1e9
		var step_worst := 1e9
		var step_s := 0.0
		var ws := 0.0
		var wl := 0.0
		var cnt := 0
		var bins := {}
		var s := 0.0
		while s < tr.dist[-1]:
			var i: int = tr.index_at(s)
			if tr.tunnel_at(s, 2.0) or tr.on_stacked_span(s):
				s += 1.0
				continue
			var hw: float = tr.road_half_width(s)
			var l := -hw - 6.0
			while l <= hw + 6.0:
				var q: Vector2 = tr.pts[i] + tr.nrm[i] * l
				var inside: bool = absf(l) <= hw
				var d: float = _tri(tr.terrain, q) - (Stage.ROAD_Y + tr.road_h(s) + clampf(l, -hw, hw) * tr.bank_slope(i) + 0.02)
				if not inside and absf(l) <= hw + 8.0 and d < step_worst:
					step_worst = d
					step_s = s
				if inside and d > worst:
					worst = d
					ws = s
					wl = l
				if inside and d > 0.05:
					cnt += 1
					bins[int(s / 25.0) * 25] = maxf(d, bins.get(int(s / 25.0) * 25, 0.0))
				l += 1.0
			s += 1.0
		if OS.get_environment("S") != "":
			var s0 := float(OS.get_environment("S"))
			var i0: int = tr.index_at(s0)
			print("DBG cell=", tr.terrain.cell, " hw=", tr.road_half_width(s0), " roadh=", tr.road_h(s0), " bank=", tr.bank_slope(i0), " tunnel=", tr.tunnel_at(s0, 2.0))
			for di in range(-6, 7):
				var ii: int = i0 + di
				print("DBG i=%d dist=%.1f elev=%.2f heights=%.2f road_h=%.2f pt=%s" % [ii, tr.dist[ii], tr.elev[ii], tr.heights[ii], tr.road_h(tr.dist[ii]), tr.pts[ii]])
			for ll in range(-8, 9):
				var qq: Vector2 = tr.pts[i0] + tr.nrm[i0] * float(ll)
				print("DBG lat=%d terrain=%.2f road=%.2f d=%.2f" % [ll, _tri(tr.terrain, qq), Stage.ROAD_Y + tr.road_h(s0) + ll * tr.bank_slope(i0), _tri(tr.terrain, qq) - (Stage.ROAD_Y + tr.road_h(s0) + ll * tr.bank_slope(i0))])
		print("TRC ", sd["loc_id"], " ", sd.get("name", ""), " worst=%.2f at s=%.0f lat=%.1f  pokes=%d  shoulder_min=%.2f at s=%.0f" % [worst, ws, wl, cnt, step_worst, step_s])
		var ks: Array = bins.keys()
		ks.sort()
		var line := ""
		for kk in ks:
			line += "%d:%.2f " % [kk, bins[kk]]
		print("TRB ", line.substr(0, 700))
		st.free()
	get_tree().quit()


## Terrain height exactly as the mesh draws it: each cell is split along the (x+1,z)-(x,z+1) diagonal.
func _tri(t, p: Vector2) -> float:
	var fx := clampf((p.x - t.origin.x) / t.cell, 0.0, t.nx - 1.001)
	var fz := clampf((p.y - t.origin.y) / t.cell, 0.0, t.nz - 1.001)
	var x := int(fx)
	var z := int(fz)
	var u := fx - x
	var v := fz - z
	var k: int = z * t.nx + x
	var h00: float = t.h[k]
	var h10: float = t.h[k + 1]
	var h01: float = t.h[k + t.nx]
	var h11: float = t.h[k + t.nx + 1]
	if u + v <= 1.0:
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)
