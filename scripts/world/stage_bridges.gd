class_name StageBridges
extends RefCounted
## Bridges, the water and river banks under them, and the footbridges that cross over the road.

var stage: Stage
const BARRIER_LAT := 0.75   # metres outside the road edge


func _init(for_stage: Stage) -> void:
	stage = for_stage


const SHORE_DRESSED := 34.0   # metres either side of a ford that get stones and reeds
const CHANNEL_CUTS: Array[float] = [-1.0, -0.72, -0.38, 0.0, 0.38, 0.72, 1.0]   # columns of the water mesh, bank to bank
var _stream_mats := {}   # one material for each printed water colour


## The water of a stream, river or ford, placed at xf. Local Z follows the current. Every point carries the real depth of
## water beneath it, so the shader can thin the water out and tear its edge wherever the ground comes up to meet it.
func _water_sheet(xf: Transform3D, length: float, half_width: float, water: Color, seed_v: int, ford := {}) -> MeshInstance3D:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var cols := CHANNEL_CUTS.size()
	var road_half := stage.track.width * 0.5
	var z := -length * 0.5
	var wet_before := false
	while true:
		var breadth := half_width if ford.is_empty() else Track.ford_width(z, road_half)
		var row := v.size()
		var wet := false
		for cut in CHANNEL_CUTS:
			var x := Track.channel_x(z, cut, breadth, seed_v)
			var depth := _depth_at(xf * Vector3(x, 0.0, z), ford)
			wet = wet or depth > -0.3
			var drop := 0.0
			if not ford.is_empty() and absf(cut) == 1.0 and depth > 0.03:   # a ford's outer edge lies down on the ground, so it never hangs in the air
				drop = depth - 0.03
				depth = 0.03
			v.append(Vector3(x, -drop, z))
			uv.append(Vector2(cut, depth))
			uv2.append(Vector2(breadth, 0.0))
		if row > 0 and (wet or wet_before):   # skip the stretches that lie wholly under the land
			for j in cols - 1:
				idx.append_array([row - cols + j, row - cols + j + 1, row + j + 1, row - cols + j, row + j + 1, row + j])
		wet_before = wet
		if z >= length * 0.5:
			break
		# Short steps where the road and its shores cross, long ones down the open channel.
		z = minf(z + (1.2 if not ford.is_empty() and absf(z) < road_half + 14.0 else 3.5), length * 0.5)
	var up := PackedVector3Array()
	up.resize(v.size())
	up.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = up
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	if not idx.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _stream_mat(water)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = xf
	return mi


## Metres of water over the ground, or over the road where a ford crosses it.
func _depth_at(p: Vector3, ford: Dictionary) -> float:
	var q := Vector2(p.x, p.z)
	if not ford.is_empty():
		var hit := stage.track.project(q, int(ford["i"]))
		var lat := float(hit[2])
		if absf(lat) <= stage.track.width * 0.5:
			return p.y - stage.track.surface_height(q, float(hit[1]), lat) - Stage.ROAD_Y
	return p.y - stage.track.terrain.height(q)


func _stream_mat(water: Color) -> ShaderMaterial:
	if _stream_mats.has(water):
		return _stream_mats[water]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/stream.gdshader")
	mat.render_priority = 2   # after the road's surface overlays (priority 1), before the wake and spray (3 and 4)
	var deep := PaperKit.lin(water).darkened(0.12)
	var shallow := deep.lerp(Color(0.44, 0.76, 0.80), 0.62)
	var mid := deep.lerp(shallow, 0.42)
	mat.set_shader_parameter("deep", Vector3(deep.r, deep.g, deep.b))
	mat.set_shader_parameter("mid", Vector3(mid.r, mid.g, mid.b))
	mat.set_shader_parameter("shallow", Vector3(shallow.r, shallow.g, shallow.b))
	mat.set_shader_parameter("rain_k", 1.0 if stage.kind() == "rain" else 0.0)
	mat.set_shader_parameter("rich", 1.0 if Settings.fx_level() >= 2 else 0.0)
	stage._water_mats.append(mat)
	_stream_mats[water] = mat
	return mat


# Keep mesh edges and bank toes on exactly the same sampled curve.
func _riverbanks(sheet: MeshInstance3D, length: float, width: float, seed_v: int) -> void:
	var b := PaperKit.Builder.new(seed_v)
	var steps := maxi(2, ceili(length / 3.5))
	var mud := PaperKit.lin(Color(stage.def["pal"]["ground2"]).lerp(Color(stage.def["pal"]["stone"]), 0.30).darkened(0.34))
	var gravel := PaperKit.lin(Color(stage.def["pal"]["stone"]).lerp(Color(stage.def["pal"]["ground2"]), 0.42))
	var turf := PaperKit.Builder.new(seed_v)
	var colors := [mud, gravel]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for side: float in [-1.0, 1.0]:
		var last := PackedVector3Array()
		for i in steps + 1:
			var z := length * (float(i) / steps - 0.5)
			var edge := Track.channel_x(z, side, width, seed_v)
			var spread := .5 + .5*sin(z*.27 + seed_v + side)
			var outer := Vector3(edge + side * (5.1 + 1.7*spread), 0, z)
			var world := sheet.transform * outer
			outer.y = stage.track.terrain.height(Vector2(world.x, world.z)) - sheet.position.y - 0.15
			var taper := smoothstep(0.0, 5.0, length * 0.5 - absf(z))
			var ridge := (1.12 + 0.20 * sin(z * 0.43 + side)) * taper
			# Short gravel bars build up on one bank, tapering back into the flow.
			var shelf := pow(maxf(0, sin(z * 0.21 + seed_v % 9 + side * 2.0)), 3.0)
			var toe := edge - side * (0.13 + shelf * 1.35)
			var strand := edge + side * (0.48 - shelf * 1.1)
			var row := PackedVector3Array([Vector3(toe, -0.055, z), Vector3(strand, 0.13, z),
				Vector3(edge + side * (1.05 + .38*spread), maxf(ridge*.57, outer.y*.29), z),
				Vector3(edge + side * (2.15 + .85*spread), maxf(ridge, outer.y*.58), z),
				Vector3(edge + side * (3.28 + 1.2*spread), maxf(ridge*.78, outer.y*.82), z), outer])
			if not last.is_empty():
				for j in row.size()-1:
					var normal := (row[j] - last[j]).cross(last[j + 1] - last[j]).normalized()
					if normal.y < 0:
						normal = -normal
					if j >= 2:
						turf.quad(last[j], row[j], row[j + 1], last[j + 1], normal, Color.WHITE)
					else:
						b.quad(last[j], row[j], row[j + 1], last[j + 1], normal, colors[j])
			if shelf > 0.25 and i > 0 and i < steps:
				for k in 3:
					var stone_z := z + rng.randf_range(-0.65, 0.65)
					var x := strand + side * rng.randf_range(-0.22, 0.35)
					var pebble := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)), Vector3(x, 0.13, stone_z))
					var radius := rng.randf_range(0.10, 0.23)
					b.card(PaperKit.circle(radius, 0, 0, 6), pebble * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), Color(stage.def["pal"]["stone"]).lightened(rng.randf_range(0.02, 0.18)), {"thick": radius * 0.55, "lip": 0.0, "edge": 0.012})
			last = row
	var banks := MeshInstance3D.new()
	banks.mesh = b.mesh()
	banks.material_override = stage.paper_mat
	sheet.add_child(banks)
	var turf_mesh := MeshInstance3D.new()
	turf_mesh.mesh = turf.mesh()
	turf_mesh.material_override = stage.ground_mat
	Stage.terrain_cast(turf_mesh)
	sheet.add_child(turf_mesh)


## A ford needs no built-up bank, since its edge lies on the ground: only stones and reeds, on the stretch near the road.
func _ford_shores(sheet: MeshInstance3D, length: float, seed_v: int) -> void:
	var b := PaperKit.Builder.new(seed_v)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var reedy: bool = stage.kind() != "snow" and not str(stage.def["loc_id"]) in ["canyon", "gorge"] and Settings.fx_level() >= 1
	var clear := stage.track.width * 0.5 + 1.2
	var reach := minf(length * 0.5, SHORE_DRESSED)
	for side: float in [-1.0, 1.0]:
		var z := -reach
		while z < reach:
			z += rng.randf_range(1.2, 2.6)
			if absf(z) > clear and _bed(sheet.transform, Vector3(0.0, 0.0, z)) < -0.12:
				_dress_bank(b, rng, sheet.transform, Vector3(Track.channel_x(z, side, Track.ford_width(z, clear), seed_v), 0.0, z), side, reedy)
	var mesh := b.mesh()
	if mesh.get_surface_count() == 0:
		return
	var shores := MeshInstance3D.new()
	shores.mesh = mesh
	shores.material_override = stage.paper_mat
	shores.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shores.visibility_range_end = 110.0
	sheet.add_child(shores)


## Loose stones at the water's edge and clumps of cut-paper reeds behind them.
func _dress_bank(b: PaperKit.Builder, rng: RandomNumberGenerator, xf: Transform3D, at: Vector3, side: float, reedy: bool) -> void:
	var foot := at + Vector3(side * rng.randf_range(-0.7, 0.5), 0.0, rng.randf_range(-1.2, 1.2))
	foot.y = _bed(xf, foot)
	if foot.y > -0.6 and foot.y < 0.2 and rng.randf() < 0.75:
		for k in rng.randi_range(1, 3):
			var r := rng.randf_range(0.14, 0.34)
			var spot := foot + Vector3(rng.randf_range(-0.6, 0.6), r * 0.30, rng.randf_range(-0.6, 0.6))
			var lie := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5), spot)
			b.card(PaperKit.blob(r, 0.0, 0.0, 3, 0.16, rng.randi() % 999, 7), lie, Color(stage.def["pal"]["stone"]).lightened(rng.randf_range(0.05, 0.28)), {"thick": r * 0.8, "lip": 0.0, "edge": 0.012})
	if not reedy or rng.randf() > 0.42:
		return
	var clump := at + Vector3(side * rng.randf_range(0.1, 0.9), 0.0, rng.randf_range(-1.2, 1.2))
	clump.y = _bed(xf, clump)
	if clump.y < -0.6 or clump.y > 0.15:
		return
	for k in rng.randi_range(4, 7):
		var tall := rng.randf_range(0.7, 1.35)
		var root := clump + Vector3(rng.randf_range(-0.4, 0.4), -0.05, rng.randf_range(-0.4, 0.4))
		var turn := Basis(Vector3.UP, rng.randf() * PI) * Basis(Vector3.BACK, rng.randf_range(-0.28, 0.28))
		var ink := Color("#cdd59a") if rng.randf() < 0.6 else Color("#e2cf9c")
		b.card(PackedVector2Array([Vector2(-0.08, 0.0), Vector2(0.08, 0.0), Vector2(0.055, tall * 0.7), Vector2(0.0, tall)]), Transform3D(turn, root), ink, {"thick": 0.014, "lip": 0.0, "edge": 0.0})
		if k % 3 == 0:   # a brown head on some stems
			b.card(PaperKit.rect(0.12, 0.24, 0.0, tall * 0.82), Transform3D(turn, root), Color("#a67c5a"), {"thick": 0.07, "lip": 0.0, "edge": 0.0})


## Height of the ground above the water's surface, at a point given in the water sheet's own frame.
func _bed(xf: Transform3D, local: Vector3) -> float:
	return -_depth_at(xf * Vector3(local.x, 0.0, local.z), {})


## Bridges and their rivers.
func _make_bridges() -> void:
	for br in stage.track.bridges:
		var hw := stage.track.road_half_width(br.s) + (0.0 if br.kind == "stone" else BARRIER_LAT)
		var b := PaperKit.Builder.new(int(br["s"]))
		var sc: float = br["s"]
		var half: float = br["half"]
		var ci: int = br["i"]
		var wy: float = br["water_y"]
		var t2 := stage.track.tang[ci]
		var n2 := stage.track.nrm[ci]
		var c2 := stage.track.pts[ci]
		var a: Vector2 = br["a"]
		var e: Vector2 = br["b"]
		var mid := (a + e) * 0.5
		var along := e - a
		var water := Color("#5d8fae") if stage.def["weather"].begins_with("dry") else Color("#5b7f90")
		if not br.dry:
			var lie := Transform3D(Basis(Vector3.UP, atan2(along.x, along.y)), Vector3(mid.x, wy, mid.y))
			var river := _water_sheet(lie, along.length(), br.channel, water, int(sc))
			stage.add_child(river)
			_riverbanks(river, along.length(), br.channel, int(sc))
		# Local frame at the centre of the deck: x along the road, z across it, y up.
		var ybase := stage.track.road_h_i(ci) - 0.85 if br["kind"] == "stone" else stage.track.road_h_i(ci)
		var org := Vector3(c2.x, 0.0, c2.y)
		var fx := Vector3(t2.x, 0, t2.y)
		var fz := Vector3(n2.x, 0, n2.y)
		if br["kind"] == "stone":
			_stone_bridge(b, org, fx, fz, sc, half, hw, wy, ybase)
		elif br.kind in ["truss", "girder"]:
			_long_bridge(b, br, hw)
		else:
			_covered_bridge(b, org, fx, fz, sc, half, hw, wy, ybase)
		if br.get("stacked", false):
			# The deck follows the road's own height and banking, a hair below its surface, so the two are level.
			var steps := maxi(4, int(half * 2.0 / 3.0))
			var prev_a := Vector3.ZERO
			var prev_b := Vector3.ZERO
			for k in steps + 1:
				var sk := sc - half + half * 2.0 * k / float(steps)
				var ik := stage.track.index_at(sk)
				var yk := Stage.ROAD_Y + stage.track.road_h_i(ik) - 0.37
				var tilt_k := stage.track.bank_slope(ik) * hw
				var a_pt := stage.track.pts[ik] - stage.track.nrm[ik] * hw
				var b_pt := stage.track.pts[ik] + stage.track.nrm[ik] * hw
				var va := Vector3(a_pt.x, yk - tilt_k, a_pt.y)
				var vb := Vector3(b_pt.x, yk + tilt_k, b_pt.y)
				if k > 0:
					b.slab(prev_a, va, vb, prev_b, 0.6, Color("#66636b"))
				prev_a = va
				prev_b = vb
			# Concrete piers under both ends of the span, so the deck is plainly held up.
			for end_sign in [-1.0, 1.0]:
				var se: float = sc + end_sign * (half - 1.5)
				var ie := stage.track.index_at(se)
				for side_p in [-1.0, 1.0]:
					var q: Vector2 = stage.track.pts[ie] + stage.track.nrm[ie] * side_p * (hw - 0.9)
					var top: float = Stage.ROAD_Y + stage.track.road_h_i(ie) + stage.track.bank_slope(ie) * side_p * (hw - 0.9) - 0.7
					var bottom: float = stage.track.terrain.height(q) - 0.6
					if top - bottom > 0.8:
						b.box(Vector3.ZERO, Vector3(1.3, top - bottom, 1.3), Transform3D(Basis(), Vector3(q.x, (top + bottom) * 0.5, q.y)), Color("#a9a49a"))
				var ia := stage.track.pts[ie] - stage.track.nrm[ie] * (hw - 0.9)
				var ib := stage.track.pts[ie] + stage.track.nrm[ie] * (hw - 0.9)
				var yb := Stage.ROAD_Y + stage.track.road_h_i(ie) - 0.95
				b.box(Vector3.ZERO, Vector3(hw * 2.0, 0.7, 1.2), Transform3D(Basis(Vector3.UP, stage.track.heading_at(ie)), Vector3((ia.x + ib.x) * 0.5, yb, (ia.y + ib.y) * 0.5)), Color("#a9a49a"))
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = stage.fade_paper_mat() if br.get("stacked", false) else stage.paper_mat
		stage.add_child(mi)
		if br.get("stacked", false):
			mi.name = "StackedBridge"
			stage._stacked_deck = mi


const STONE := Color("#d3c9b6")
const STONE_DARK := Color("#ada08a")


func _stone_bridge(b: PaperKit.Builder, org: Vector3, fx: Vector3, fz: Vector3, sc: float, half: float, hw: float, wy: float, ybase: float) -> void:
	var L := half + 2.5
	var arch_a := half - 3.2
	var crown := stage.track.road_h(sc) - 0.75
	var spring := wy + 0.4
	for side: float in [-1.0, 1.0]:
		# The card's printed face is +z. On one side that points into the bridge, so that side is turned half way round
		# (mirroring the outline to match) and both faces end up dressed the same, facing out.
		var out_z := signf(fx.cross(Vector3.UP).dot(fz)) * side
		var flip := out_z < 0.0
		var mx := -1.0 if flip else 1.0
		# Spandrel face with the arch cut out of it.
		var poly := PackedVector2Array()
		var u := -L
		while u <= L + 0.01:
			poly.append(Vector2(u * mx, stage.track.road_h(sc + u) - 0.05))
			u += 1.0
		poly.append(Vector2(L * mx, wy - 1.2))
		poly.append(Vector2(arch_a * mx, wy - 1.2))
		for k in range(0, 13):
			var th := float(k) / 12.0 * PI
			poly.append(Vector2(cos(th) * arch_a * mx, spring + sin(th) * (crown - spring)))
		poly.append(Vector2(-arch_a * mx, wy - 1.2))
		poly.append(Vector2(-L * mx, wy - 1.2))
		var basis := Basis(fx, Vector3.UP, fx.cross(Vector3.UP))
		if flip:
			basis = Basis(-fx, Vector3.UP, -fx.cross(Vector3.UP))
		var xf := Transform3D(basis, org + fz * side * (hw + 0.25))
		b.card(poly, xf, STONE, {"thick": 0.5, "edge": 0.08, "lip": 0.12, "back": STONE})
		# Voussoirs: darker stones ringing the arch.
		for k in range(0, 11):
			var th0 := (float(k) + 0.1) / 11.0 * PI
			var th1 := (float(k) + 0.9) / 11.0 * PI
			var r0 := Vector2(arch_a, crown - spring)
			var r1 := Vector2(arch_a + 0.55, crown - spring + 0.55)
			var q := PackedVector2Array([
				Vector2(cos(th0) * r0.x * mx, spring + sin(th0) * r0.y), Vector2(cos(th0) * r1.x * mx, spring + sin(th0) * r1.y),
				Vector2(cos(th1) * r1.x * mx, spring + sin(th1) * r1.y), Vector2(cos(th1) * r0.x * mx, spring + sin(th1) * r0.y)])
			b.card(q, xf * Transform3D(Basis(), Vector3(0, 0, 0.27)), STONE_DARK, {"thick": 0.04, "edge": 0.03, "lip": 0.0})
		# Parapet wall and its coping, following the hump.
		var k2 := -L
		while k2 < L - 0.01:
			var k3 := minf(k2 + 1.5, L)
			var y0 := stage.track.road_h(sc + k2)
			var y1 := stage.track.road_h(sc + k3)
			var p0: Vector3 = org + fx * k2 + fz * side * hw
			var p1: Vector3 = org + fx * k3 + fz * side * hw
			b.slab(p0 + Vector3(0, y0 - 0.1, 0), p1 + Vector3(0, y1 - 0.1, 0), p1 + Vector3(0, y1 + 0.9, 0), p0 + Vector3(0, y0 + 0.9, 0), 0.42, STONE)
			b.slab(p0 + Vector3(0, y0 + 0.92, 0) - fz * side * 0.28, p1 + Vector3(0, y1 + 0.92, 0) - fz * side * 0.28, p1 + Vector3(0, y1 + 0.92, 0) + fz * side * 0.28, p0 + Vector3(0, y0 + 0.92, 0) + fz * side * 0.28, 0.1, STONE_DARK)
			k2 = k3
	# Arch soffit (the underside of the barrel vault).
	for k in range(0, 12):
		var th0 := float(k) / 12.0 * PI
		var th1 := float(k + 1) / 12.0 * PI
		var p0 := org + fx * cos(th0) * arch_a + Vector3(0, spring + sin(th0) * (crown - spring), 0)
		var p1 := org + fx * cos(th1) * arch_a + Vector3(0, spring + sin(th1) * (crown - spring), 0)
		b.slab(p0 - fz * (hw + 0.2), p1 - fz * (hw + 0.2), p1 + fz * (hw + 0.2), p0 + fz * (hw + 0.2), 0.08, STONE_DARK)
	# Abutment piers down into the water.
	for sgn: float in [-1.0, 1.0]:
		var pc: Vector3 = org + fx * sgn * (arch_a + 0.6)
		b.box(Vector3.ZERO, Vector3(1.6, 1.6, (hw + 0.6) * 2.0), Transform3D(Basis(fx, Vector3.UP, fx.cross(Vector3.UP)), pc + Vector3.UP*(wy-0.4)), STONE_DARK)


func _covered_bridge(b: PaperKit.Builder, org: Vector3, fx: Vector3, fz: Vector3, sc: float, half: float, hw: float, wy: float, ybase: float) -> void:
	var wood := Color("#b0663f")
	var wood_dark := Color("#875038")
	var roof := Color("#8a7a70")
	var y := stage.track.road_h(sc)
	var H := 4.2
	var bas := Basis(fx, Vector3.UP, fx.cross(Vector3.UP))
	# Side walls with a row of windows.
	for side: float in [-1.0, 1.0]:
		var wpos: Vector3 = org + fz * side * (hw + 0.15)
		var poly := PackedVector2Array([Vector2(-half, y - 0.4), Vector2(half, y - 0.4), Vector2(half, y + H), Vector2(-half, y + H)])
		var xf := Transform3D(bas, wpos)
		b.card(poly, xf, wood, {"thick": 0.16, "edge": 0.06, "lip": 0.1, "back": wood.darkened(0.15)})
		var u := -half + 2.5
		while u < half - 2.0:
			var win := PaperKit.rect(1.1, 0.7, u, y + 2.0)
			b.card(win, xf * Transform3D(Basis(), Vector3(0, 0, side * 0.1)), Color("#2a221c"), {"thick": 0.02, "edge": 0.0, "lip": 0.0})
			b.card(win, xf * Transform3D(Basis(), Vector3(0, 0, -side * 0.1)), Color("#2a221c"), {"thick": 0.02, "edge": 0.0, "lip": 0.0})
			u += 3.2
		# Vertical board battens.
		var v := -half + 0.8
		while v < half:
			b.box(wpos + fx * v + fz * side * 0.1 + Vector3(0, y + H * 0.5 - 0.2, 0), Vector3(0.12, H + 0.4, 0.05), Transform3D(bas, Vector3.ZERO), wood_dark)
			v += 1.6
	# Gable ends: portal openings big enough for the cars.
	var gw := hw + 0.45
	for sgn: float in [-1.0, 1.0]:
		var gpos: Vector3 = org + fx * sgn * half
		var gx := Basis(fz, Vector3.UP, fz.cross(Vector3.UP))
		var poly := PackedVector2Array([
			Vector2(-gw, y + H), Vector2(0, y + H + 2.2), Vector2(gw, y + H), Vector2(gw, y + H - 0.6),
			Vector2(gw - 0.6, y + H - 0.6), Vector2(gw - 0.6, y + H - 0.2), Vector2(-gw + 0.6, y + H - 0.2), Vector2(-gw + 0.6, y + H - 0.6), Vector2(-gw, y + H - 0.6)])
		b.card(poly, Transform3D(gx, gpos), wood_dark, {"thick": 0.16, "edge": 0.06, "lip": 0.1, "back": wood_dark})
	# Roof.
	var ov := 0.9
	for side: float in [-1.0, 1.0]:
		var e0: Vector3 = org + fz * side * (gw + 0.5) + Vector3(0, y + H - 0.3, 0)
		var r0 := org + Vector3(0, y + H + 2.25, 0)
		b.slab(e0 - fx * (half + ov), e0 + fx * (half + ov), r0 + fx * (half + ov), r0 - fx * (half + ov), 0.14, roof)
	# Stone abutments and timber trestles.
	for sgn: float in [-1.0, 1.0]:
		b.box(org + fx * sgn * (half - 1.0) + Vector3(0, (y + wy - 1.2) * 0.5, 0), Vector3(2.2, y - wy + 1.2, (hw + 0.6) * 2.0), Transform3D(bas, Vector3.ZERO), STONE_DARK)
	for u in [-half * 0.35, half * 0.35]:
		b.box(org + fx * u + Vector3(0, (y + wy - 1.0) * 0.5 - 0.3, 0), Vector3(0.5, y - wy + 0.4, (hw + 0.2) * 2.0), Transform3D(bas, Vector3.ZERO), wood_dark)
	# Deck underside.
	b.slab(org - fx * half - fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), org + fx * half - fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), org + fx * half + fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), org - fx * half + fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), 0.3, wood_dark)


func _long_bridge(b: PaperKit.Builder, br: Dictionary, hw: float) -> void:
	var paint := Color("#586e70") if br.kind == "truss" else Color("#835f4f")
	for side: float in [-1, 1]:
		for bay in 8:
			var ends: Array[Vector3] = []
			for k in [bay, bay + 1]:
				var s := float(br.s) + lerpf(-float(br.half), float(br.half), k / 8.0)
				var i := stage.track.index_at(s)
				var xy := stage.track.pts[i] + stage.track.nrm[i] * hw * side
				ends.append(Vector3(xy.x, stage.track.road_h_i(i), xy.y))
			var a := ends[0]
			var z := ends[1]
			var rise := Vector3.UP * (3.4 if br.kind == "truss" else 1.0)
			if br.kind == "truss" and PropLib.mesh("truss_bay_0") != null:
				# Blender-built riveted panel (chords, post, diagonal, gussets), stretched to this bay's length.
				var dir := a.direction_to(z)
				var basis := Basis.looking_at(dir, Vector3.UP) * Basis.from_scale(Vector3(1, 1, a.distance_to(z) / 5.5))
				var bay_mi := PropLib.place(stage, "truss_bay_%d" % (bay % 2), Transform3D(basis, a), stage.fade_paper_mat() if br.get("stacked", false) else stage.paper_mat)
				if bay_mi != null and br.get("stacked", false):
					stage._stacked_extras.append(bay_mi)
				if bay in [1, 7]:
					var bearing := Transform3D(Basis(Vector3.UP, atan2(z.x - a.x, z.z - a.z)), a)
					b.box(Vector3(0, -.84, 0), Vector3(.94, .18, 1.18), bearing, Color("#454449"))
					b.box(Vector3(0, -.98, 0), Vector3(1.22, .13, 1.42), bearing, STONE_DARK)
				if bay == 7:
					stage._structural_member(b, z, z + rise, 0.15, 0.16, Color("#a4412f"))
				if bay in [1, 7]:
					var footing_t := stage.track.terrain.height(Vector2(a.x, a.z)) - 1.6
					stage._structural_member(b, Vector3(a.x, minf(footing_t, a.y - 1.0), a.z), a, 1.45, 1.6, STONE_DARK)
				continue
			stage._structural_member(b, a - Vector3.UP*0.42, z - Vector3.UP*0.42, 0.38, 0.85, paint)
			stage._structural_member(b, a + rise, z + rise, 0.16, 0.19, paint)
			stage._structural_member(b, a, a + rise, 0.15, 0.16, paint)
			if br.kind == "truss":
				stage._structural_member(b, a + rise if bay % 2 else a, z if bay % 2 else z + rise, 0.14, 0.16, paint)
			var joint := Transform3D(Basis(Vector3.UP,atan2(z.x-a.x,z.z-a.z)),a)
			for height: float in [0.,rise.y]:
				b.box(Vector3(0,height,0),Vector3(.21,.32,.44),joint,paint.darkened(.14))
				for bolt: float in [-.14,.14]:
					b.box(Vector3(0,height,bolt),Vector3(.238,.041,.041),joint,Color("#a49d8e"))
			if bay in [1,7]:
				b.box(Vector3(0,-.84,0),Vector3(.94,.18,1.18),joint,Color("#454449"))
				b.box(Vector3(0,-.98,0),Vector3(1.22,.13,1.42),joint,STONE_DARK)
			if bay == 7:
				stage._structural_member(b, z, z + rise, 0.15, 0.16, paint)
			if bay in [1, 7]:
				var footing := stage.track.terrain.height(Vector2(a.x,a.z)) - 1.6
				stage._structural_member(b, Vector3(a.x, minf(footing, a.y-1.0), a.z), a, 1.45, 1.6, STONE_DARK)


func _overhead_crossing() -> void:
	var ski: bool = stage.def.loc_id == "alpine"
	var choice := -1
	var score := -INF
	var start_fraction := 0.38 if ski else 0.26
	var end_fraction := 0.64 if ski else 0.75
	for i in range(stage.track.index_at(stage.track.finish_s * start_fraction), stage.track.index_at(stage.track.finish_s * end_fraction), 5):
		var s := stage.track.dist[i]
		if not stage.track.bridge_at(s, 35).is_empty() or absf(stage.track.heights[i]) > 0.05 or stage.track.overlaps_water(stage.track.pts[i], 18):
			continue
		var slope := absf(stage.track.terrain.height(stage.track.pts[i]+stage.track.nrm[i]*19)-stage.track.terrain.height(stage.track.pts[i]-stage.track.nrm[i]*19))
		var rank := slope - 50.0*stage.track.curv_abs[i]
		if rank > score:
			choice = i
			score = rank
	if choice < 0:
		return
	var center := stage.track.pts[choice]
	var origin := Vector3(center.x,stage.track.road_h_i(choice),center.y)
	var t := stage.track.tang[choice]
	var span := Vector3(-t.y,0,t.x)
	var along := Vector3(t.x,0,t.y)
	var b := PaperKit.Builder.new(choice)
	var steel := Color("#576566")
	var half := 19.0 if ski else 12.0
	var deck := 10.0 if ski else 6.3
	if ski:
		stage.scenery.tower_approach = stage.track.point_at(stage.track.dist[choice]-48.0)
		stage.scenery.tower_position = center + stage.track.nrm[choice] * half
	for side: float in [-1,1]:
		var post := span * half * side
		var floor_y := stage.track.terrain.height(center+Vector2(post.x,post.z)) - origin.y
		if not ski:
			var toe := post + span*side*11.0
			var toe_y := stage.track.terrain.height(center+Vector2(toe.x,toe.z))-origin.y
			var lip := post + Vector3.UP*(deck-0.2)
			toe.y = toe_y
			b.slab(lip-along*2.25,lip+along*2.25,toe+along*2.25,toe-along*2.25,0.35,STONE_DARK)
			for edge: float in [-1,1]:
				b.slab(lip+along*edge*2.25,toe+along*edge*2.25,toe+along*edge*3.4-Vector3.UP,post+along*edge*3.4+Vector3.UP*(floor_y-1),0.15,STONE_DARK)
		for rail: float in [-1,1]:
			var base := post + along * rail * 1.6
			var xy := center + Vector2(base.x,base.z)
			stage.scenery.fixed_supports.append(Vector3(xy.x,xy.y,0.46 if ski else 0.95))
			stage._structural_member(b,base+Vector3.UP*(minf(floor_y,deck-1)-0.4),base+Vector3.UP*deck,0.32 if ski else 1.3,0.35 if ski else 1.4,steel)
		stage._structural_member(b,post-along*2.1+Vector3.UP*deck,post+along*2.1+Vector3.UP*deck,0.4,0.4,steel)
	for rail: float in [-1,1]:
		var offset := along*rail*1.6
		for section in 10:
			var a := lerpf(-half,half,section/10.0)
			var z := lerpf(-half,half,(section+1)/10.0)
			var left := span*a+offset+Vector3.UP*(deck - (1.1*(1.0-pow(a/half,2)) if ski else 0.0))
			var right := span*z+offset+Vector3.UP*(deck - (1.1*(1.0-pow(z/half,2)) if ski else 0.0))
			stage._structural_member(b,left,right,0.064 if ski else 0.32,0.064 if ski else 0.65,steel)
			if ski and section % 4 == (1 if rail<0 else 3):
				stage._structural_member(b,left,left-Vector3.UP*1.65,0.09,0.09,steel)
				stage._structural_member(b,left-Vector3.UP*1.65-along*0.75,left-Vector3.UP*1.65+along*0.75,0.62,0.15,Color("#b95443"))
				stage._structural_member(b,left-Vector3.UP*1.43-along*0.75-span*0.26,left-Vector3.UP*1.43+along*0.75-span*0.26,0.12,0.45,steel)
			elif not ski:
				for sleeper in 3:
					var at := left.lerp(right,sleeper/3.0)
					stage._structural_member(b,at-along*rail*1.6,at+along*rail*0.4,0.28,0.16,Color("#916e53"))
	var uphill := 1.0 if stage.track.terrain.height(center+Vector2(span.x,span.z)*half) > stage.track.terrain.height(center-Vector2(span.x,span.z)*half) else -1.0
	var at := span*half*uphill+along*4.6
	var xy := center+Vector2(at.x,at.z)
	at.y = stage.track.terrain.height(xy)-origin.y
	var frame := Transform3D(Basis(along,Vector3.UP,along.cross(Vector3.UP)),at)
	if ski:
		b.box(Vector3(0,1.18,0),Vector3(3.7,2.36,3.2),frame,Color("#a25d4d"))
		b.box(Vector3(0,2.47,0),Vector3(4.1,0.27,3.7),frame,PaperKit.CREAM)
		b.box(Vector3(0,1.48,-uphill*1.62),Vector3(1.32,0.92,0.09),frame,Color("#cbd6b7"))
		for k in 3:
			b.box(Vector3((k-1)*0.27,1.47+(k%2)*0.15,-uphill*1.68),Vector3(0.21,0.09,0.035),frame,Color("#4d807c"))
		for rail: float in [-1,1]:
			var pulley := span*uphill*half+along*rail*1.6+Vector3.UP*(deck-0.04)
			b.card(PaperKit.circle(0.43,0,0,12),Transform3D(frame.basis.rotated(Vector3.UP,PI/2),pulley),Color("#484f51"),{"thick":0.18})
		for k in 3:
			var q := at+along*(2.6+k*1.2)-span*uphill*1.0
			q.y = stage.track.terrain.height(center+Vector2(q.x,q.z))-origin.y
			stage._structural_member(b,q,q+Vector3.UP*1.0,0.09,0.09,steel)
			if k < 2:
				var next := q+along*1.2
				next.y = stage.track.terrain.height(center+Vector2(next.x,next.z))-origin.y
				stage._structural_member(b,q+Vector3.UP*0.82,next+Vector3.UP*0.82,0.055,0.055,Color("#aa6144"))
	else:
		# The disused platform and ballast follow the railway off the deck.
		for k in 12:
			var off := half+0.65+k*1.2
			var p := span*uphill*off
			var rail_xy := center+Vector2(p.x,p.z)
			var ground := stage.track.terrain.height(rail_xy)-origin.y
			if ground > deck+0.4 and stage.track.clearance(rail_xy)>stage.track.width*0.5+5.5:
				var cut := minf(ground,deck+0.4)
				stage.track.terrain.flatten_disc(rail_xy,2.15,origin.y+cut,2.5)
				ground = cut
			p.y = lerpf(deck,ground+0.18,smoothstep(half,half+11.0,off))
			var bed := Transform3D(frame.basis,p)
			b.box(Vector3.ZERO,Vector3(3.6,0.32,1.26),bed,STONE_DARK)
			b.box(Vector3(0,0.20,0),Vector3(2.4,0.13,0.24),bed,Color("#76604d"))
			for rail: float in [-0.78,0.78]:
				b.box(Vector3(rail,0.30,0),Vector3(0.09,0.13,1.28),bed,steel)
			if k < 7:
				b.box(Vector3(2.45,0.52,0),Vector3(1.8,0.9,1.25),bed,Color("#948678"))
				var landing := center+Vector2(p.x+along.x*2.45,p.z+along.z*2.45)
				stage.scenery.fixed_supports.append(Vector3(landing.x,landing.y,0.97))
	if ski:
		stage.scenery.fixed_supports.append(Vector3(xy.x,xy.y,2.1))
	var mi := MeshInstance3D.new()
	mi.name = "Chairlift" if ski else "RailOverpass"
	mi.mesh = b.mesh()
	mi.position = origin
	mi.material_override = stage.paper_mat
	stage.add_child(mi)
