class_name StageCoast
extends RefCounted
## The sea side of coastal stages: beach dressing, boats and lighthouses.

var stage: Stage


func _init(for_stage: Stage) -> void:
	stage = for_stage


func is_coastal() -> bool:
	return stage.def.has("coast")


func sea_color() -> Color:
	var c := Color("#4f86a8") if stage.wx.get("kind", "dry") == "dry" else Color("#557886")
	return c if stage.tod == 0 else (c.darkened(0.3) if stage.tod == 1 else c.darkened(0.85))


## Surf lines along the shore, boats on the water, a lighthouse on the headlands and, at the
## harbour, stone quays with moored fishing boats near the start.
func _make_coast_dressing() -> void:
	var tr := stage.track.terrain
	var cst: Dictionary = stage.def["coast"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def["seed"]) + 404
	var b := PaperKit.Builder.new(int(stage.def["seed"]))
	var lay := Basis(Vector3.RIGHT, -PI * 0.5)
	var surf := Color("#eef2ee")
	var shore: Array = []      # sea cells touching land, near enough to the road to be seen
	var open_sea: Array = []
	for z in range(1, tr.nz - 1):
		for x in range(1, tr.nx - 1):
			var k := z * tr.nx + x
			if tr.sea[k] != 1 or tr._mind[k] > stage.track.width * 0.5 + 260.0:
				continue
			var p := Vector2(tr.origin.x + x * tr.cell, tr.origin.y + z * tr.cell)
			if tr.sea[k - 1] == 0 or tr.sea[k + 1] == 0 or tr.sea[k - tr.nx] == 0 or tr.sea[k + tr.nx] == 0:
				shore.append(p)
			elif tr._mind[k] > 40.0:
				open_sea.append(p)
	# Surf: short pale cut strips hugging the shoreline.
	for p in shore:
		if rng.randf() < 0.55:
			var yaw := rng.randf() * TAU
			b.card(PaperKit.rrect(rng.randf_range(2.5, 5.5), 0.45, 0.2, 0, -0.22), Transform3D(Basis(Vector3.UP, yaw) * lay, Vector3(p.x + rng.randf_range(-2, 2), tr.sea_y + 0.05, p.y + rng.randf_range(-2, 2))), surf, {"thick": 0.02, "edge": 0.0, "lip": 0.0, "sides": false})
	# Wave dashes further out.
	for i in mini(open_sea.size(), 260):
		var p: Vector2 = open_sea[rng.randi() % open_sea.size()]
		b.card(PaperKit.rrect(rng.randf_range(1.5, 3.5), 0.22, 0.1, 0, -0.11), Transform3D(Basis(Vector3.UP, 0.5) * lay, Vector3(p.x + rng.randf_range(-3, 3), tr.sea_y + 0.04, p.y + rng.randf_range(-3, 3))), sea_color().lightened(0.25), {"thick": 0.02, "edge": 0.0, "lip": 0.0, "sides": false})
	# Boats out on the water.
	var station := 75.0
	while station < stage.track.finish_s:
		var i := stage.track.index_at(station)
		var placed := false
		for offset: float in [38.0, 50.0, 64.0, 80.0]:
			for side: float in [-1.0, 1.0]:
				var p := stage.track.pts[i] + stage.track.nrm[i] * offset * side
				if _boat_fits(p):
					_boat(b, Vector3(p.x, tr.sea_y, p.y), rng.randf() * TAU, rng, rng.randf() < 0.56)
					placed = true
					break
			if placed:
				break
		station += rng.randf_range(230.0, 410.0) if placed else 45.0
	# Lighthouses on headlands: land cells beside the sea, well clear of the road.
	if cst.get("lighthouse", false):
		var placed: Array = []
		shore.shuffle()
		for p in shore:
			if placed.size() >= maxi(1, int(stage.track.length / 4000.0)):
				break
			if stage.track.clearance(p) < 40.0:
				continue
			var land := Vector2.ZERO
			var found := false
			for d in [Vector2(tr.cell, 0), Vector2(-tr.cell, 0), Vector2(0, tr.cell), Vector2(0, -tr.cell)]:
				if tr.supports_prop(p + d * 2.0,3.0):
					land = p + d * 2.0
					found = true
					break
			if not found or stage.track.clearance(land) < 35.0:
				continue
			var far_enough := true
			for q in placed:
				if q.distance_to(land) < 900.0:
					far_enough = false
			if far_enough:
				placed.append(land)
				_lighthouse(b, Vector3(land.x, tr.height(land), land.y))
	# Harbour: quays and moored boats near the start of the stage.
	if cst.get("harbour", false):
		var start := stage.track.pts[0]
		shore.sort_custom(func(a, c): return a.distance_to(start) < c.distance_to(start))
		var quays := 0
		var used: Array = []
		for p in shore:
			if quays >= 3:
				break
			var ok := true
			for q in used:
				if q.distance_to(p) < 45.0:
					ok = false
			if not ok:
				continue
			# Point the quay from the land out to sea.
			var out := Vector2.ZERO
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				if tr.is_sea(p + d * tr.cell * 3.0):
					out += d
			if out.length() < 0.5:
				continue
			out = out.normalized()
			used.append(p)
			quays += 1
			var yaw := atan2(out.x, out.y)
			var qb := Basis(Vector3.UP, yaw)
			var qc := Vector3(p.x, tr.sea_y, p.y) + Vector3(out.x, 0, out.y) * 6.0
			b.box(Vector3(0, 0.4, 0), Vector3(4.0, 2.2, 26.0), Transform3D(qb, qc), Color("#b8b2a4"), Color("#cfc8b8"))
			for k in 4:
				var bollard := qc + qb * Vector3(1.6, 1.7, -9.0 + k * 6.0)
				b.box(bollard, Vector3(0.3, 0.5, 0.3), Transform3D(), Color("#3a3a40"))
			for side in [-1.0, 1.0]:
				for k in 2:
					var bp := qc + qb * Vector3(side * 4.4, 0.0, -6.0 + k * 9.0)
					if not _boat_fits(Vector2(bp.x, bp.z)):
						continue
					_boat(b, bp, yaw + rng.randf_range(-0.1, 0.1), rng, false)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)


func _boat_fits(p: Vector2) -> bool:
	for point: Vector2 in [Vector2.ZERO, Vector2(-4, -4), Vector2(-4, 4), Vector2(4, -4), Vector2(4, 4)]:
		if not stage.track.terrain.is_sea(p + point) or stage.track.terrain.height(p + point) >= stage.track.terrain.sea_y:
			return false
	return true


## A little paper fishing boat (or sailing dinghy) sitting on the water.
func _boat(b: PaperKit.Builder, at: Vector3, yaw: float, rng: RandomNumberGenerator, sail: bool) -> void:
	var cols := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a"), Color("#ece6d8")]
	var hull: Color = cols[rng.randi() % cols.size()]
	var L := rng.randf_range(4.5, 7.0)
	var bas := Basis(Vector3.UP, yaw)
	var boat := Transform3D(bas, at)
	var xf := Transform3D(bas * Basis(Vector3.UP, PI * 0.5), at)
	# Hull: a side-profile prism (bow raked up), extruded across the beam.
	var prof := PackedVector2Array([Vector2(-L * 0.5, 0.75), Vector2(-L * 0.42, -0.15), Vector2(L * 0.3, -0.15), Vector2(L * 0.5, 0.95)])
	b.card(prof, xf, hull, {"thick": 1.9, "edge": 0.06, "lip": 0.1, "back": hull})
	b.box(Vector3(0, 0.8, 0), Vector3(1.6, 0.06, L * 0.85), boat, Color("#d8c8a8"))
	if sail:
		b.box(Vector3(0, 3.0, 0.3), Vector3(0.1, 4.4, 0.1), boat, Color("#6e5038"))
		var sp := PackedVector2Array([Vector2(0, 1.2), Vector2(0, 5.0), Vector2(-L * 0.4, 1.3)])
		b.card(sp, Transform3D(bas * Basis(Vector3.UP, PI * 0.5), at + bas * Vector3(0, 0, 0.3)), Color("#f4efe2"), {"thick": 0.02, "edge": 0.03, "lip": 0.0})
		var jib := PackedVector2Array([Vector2(0.18, 1.25), Vector2(0.18, 4.7), Vector2(L * 0.36, 1.45)])
		b.card(jib, xf.translated_local(Vector3(0, 0, 0.04)), hull.lightened(0.2), {"thick": 0.02, "edge": 0.025, "lip": 0.0})
	else:
		# Wheelhouse and a short mast.
		b.box(Vector3(0, 1.45, -L * 0.1), Vector3(1.3, 1.3, 1.5), boat, Color("#ece6d8"), Color("#4a5a6a"))
		b.box(Vector3(0, 1.6, -L * 0.1 - 0.76), Vector3(0.9, 0.4, 0.02), boat, Color("#2a3440"))
		b.box(Vector3(0, 2.6, L * 0.2), Vector3(0.08, 2.6, 0.08), boat, Color("#6e5038"))


## A striped lighthouse with a lamp room.
func _lighthouse(b: PaperKit.Builder, at: Vector3) -> void:
	var sides := 8
	for band in 6:
		var y0 := band * 2.6
		var r0 := 2.4 - band * 0.22
		var r1 := 2.4 - (band + 1) * 0.22
		var col := Color("#c8553d") if band % 2 == 1 else Color("#f1ece2")
		for k in sides:
			var a0 := float(k) / sides * TAU
			var a1 := float(k + 1) / sides * TAU
			b.slab(at + Vector3(cos(a0) * r0, y0, sin(a0) * r0), at + Vector3(cos(a1) * r0, y0, sin(a1) * r0),
				at + Vector3(cos(a1) * r1, y0 + 2.6, sin(a1) * r1), at + Vector3(cos(a0) * r1, y0 + 2.6, sin(a0) * r1), 0.08, col)
	var top := at + Vector3(0, 15.6, 0)
	b.box(top + Vector3(0, 0.15, 0), Vector3(3.6, 0.3, 3.6), Transform3D(), Color("#3a3a40"))
	b.box(top + Vector3(0, 1.1, 0), Vector3(1.8, 1.6, 1.8), Transform3D(), Color("#ffe9a8"), Color(-1, 0, 0), stage.tod > 0)
	b.box(top + Vector3(0, 2.2, 0), Vector3(2.2, 0.6, 2.2), Transform3D(), Color("#3a3a40"))
	b.box(at + Vector3(3.2, 1.4, 0), Vector3(4.0, 2.8, 3.2), Transform3D(), Color("#f1ece2"), Color("#4a5a6a"))
	# At dusk and night the lamp room is a glowing core with a beam sweeping round the sea and coast.
	if stage.tod > 0 or stage.changing_light():
		var core := LightHalo.make(Color("#ffe9a8"), 7.0, 1.0)
		core.position = top + Vector3(0, 1.1, 0)
		stage.add_child(core)
		_lit_beacons.append(core)
		var sweep := Node3D.new()
		sweep.position = top + Vector3(0, 1.1, 0)
		stage.add_child(sweep)
		for side in [0.0, PI]:
			var beam := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 9.0
			cm.bottom_radius = 0.3
			cm.height = 150.0
			cm.radial_segments = 10
			cm.rings = 1
			cm.cap_top = false
			cm.cap_bottom = false
			beam.mesh = cm
			var bm := ShaderMaterial.new()
			bm.shader = preload("res://shaders/beam_cone.gdshader")
			bm.set_shader_parameter("col", Vector3(1.0, 0.92, 0.65))
			bm.set_shader_parameter("k", 0.55)
			beam.material_override = bm
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var arm := Node3D.new()
			arm.rotation.y = side
			sweep.add_child(arm)
			beam.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			beam.position = Vector3(0, 0, 75.0)
			arm.add_child(beam)
		stage._beacons.append(sweep)


var _lit_beacons: Array = []
