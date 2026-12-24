class_name StageRoad
extends RefCounted
## The road itself: its surface, the helix structure under a stacked road, rallycross surfaces, kerbs, puddles, patches and
## roadside hazards. Built once by Stage, which keeps the shared materials and lights.

var stage: Stage
var _road_chunks: Array = []   # {mi, arr, i0, i1}: kept so the verge blend can be switched off where buildings crowd the road
const ROAD_VERTICES_PER_ROW := 14   # 0-1 top, 2-5 skirts, 6-11 shoulders, 12-13 underside


func _init(for_stage: Stage) -> void:
	stage = for_stage


## A corkscrew's supports: a stout central column with a radial beam under each raised turn, reaching the inner edge of the deck.
func _make_helix_structure() -> void:
	if stage.track.helix.is_empty():
		return
	var c: Vector2 = stage.track.helix.center
	var i0 := int(stage.track.helix.i0)
	var i1 := int(stage.track.helix.i1)
	var base_y := INF
	var top_y := -INF
	for i in range(i0, i1 + 1):
		base_y = minf(base_y, stage.track.road_h_i(i))
		top_y = maxf(top_y, stage.track.road_h_i(i))
	var ground := stage.track.terrain.height(c)
	var b := PaperKit.Builder.new(11)
	var concrete := Color("#c4bdae")
	var dark := Color("#8f887a")
	var col_h := top_y + Stage.ROAD_Y - ground + 2.5
	for k in 4:
		var xf := Transform3D(Basis(Vector3.UP, float(k) * PI / 8.0), Vector3(c.x, ground, c.y))
		b.box(Vector3(0, col_h * 0.5, 0), Vector3(8.4, col_h, 8.4), xf, concrete)
	for lvl in range(1, 4):
		var y_band := base_y + 8.4 * float(lvl) - 1.1
		if y_band > top_y + 1.0:
			break
		for k in 2:
			var xf2 := Transform3D(Basis(Vector3.UP, float(k) * PI / 4.0), Vector3(c.x, y_band, c.y))
			b.box(Vector3.ZERO, Vector3(10.4, 0.7, 10.4), xf2, dark)
	for i in range(i0, i1 + 1, 5):
		var hy := stage.track.road_h_i(i)
		if hy < base_y + 3.5:
			continue
		var out := stage.track.pts[i] - c
		var r := out.length()
		if r < 6.0:
			continue
		var dir := out / r
		var inner := r - stage.track.road_half_width(stage.track.dist[i]) + 0.4
		var length := inner - 4.0
		if length < 1.0:
			continue
		var mid := c + dir * (4.0 + length * 0.5)
		var rib := Transform3D(Basis(Vector3.UP, -atan2(dir.y, dir.x)), Vector3(mid.x, Stage.ROAD_Y + hy - 1.55, mid.y))
		b.box(Vector3.ZERO, Vector3(length, 1.1, 1.7), rib, concrete)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.worn_material("rust")
	stage.add_child(mi)


func _make_road() -> void:
	var n := stage.track.pts.size()
	var chunk := 60
	var i0 := 0
	var stack_start := -1
	var stack_end := -1
	if not stage.track.stacked_crossing.is_empty():
		var middle: float = stage.track.stacked_crossing.upper
		var half: float = stage.track.stacked_crossing.half
		stack_start = stage.track.index_at(middle-half)
		stack_end = stage.track.index_at(middle+half)
	var hx0 := int(stage.track.helix.i0) if not stage.track.helix.is_empty() else -1
	var hx1 := int(stage.track.helix.i1) if not stage.track.helix.is_empty() else -1
	while i0 < n - 1:
		var i1 := mini(i0 + (12 if (hx0 >= 0 and i0 >= hx0 and i0 < hx1) else chunk), n - 1)   # short chunks in a corkscrew: one turn's road can hide separately
		if hx0 > i0 and hx0 < i1:
			i1 = hx0
		if hx1 > i0 and hx1 < i1:
			i1 = hx1
		if stack_start > i0 and stack_start < i1:
			i1 = stack_start
		elif i0 == stack_start:
			i1 = stack_end
		if i1 <= i0:
			push_warning("road chunk range is empty (%d..%d); stopping the road build" % [i0, i1])
			break   # never loop forever on a bad span
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		var idx := PackedInt32Array()
		var shoulder_idx := PackedInt32Array()
		var lifted := {}   # row -> the road stands clear of the ground here, so its underside can be seen
		for i in range(i0, i1 + 1):
			var p := stage.track.pts[i]
			var hw := stage.track.road_half_width(stage.track.dist[i])
			var l := p + stage.track.nrm[i] * hw
			var r := p - stage.track.nrm[i] * hw
			var vv := stage.track.dist[i] / stage.track.width
			var base := v.size()
			var hy = Stage.ROAD_Y + stage.track.road_h_i(i)
			var slope = (stage.track.road_h_i(mini(i + 1, n - 1)) - stage.track.road_h_i(maxi(i - 1, 0))) / (2.0 * Track.STEP)
			var bank := stage.track.bank_slope(i)
			var tilt := bank * hw   # banked roads rise on one edge and fall on the other
			var low = minf(stage.track.elev[i] - 0.6, hy - absf(tilt) - 0.6)
			var tn := Vector3(-slope * stage.track.tang[i].x - bank * stage.track.nrm[i].x, 1.0, -slope * stage.track.tang[i].y - bank * stage.track.nrm[i].y).normalized()
			# top-left, top-right, then the side skirts (a built paper ramp where the road rises)
			v.append(Vector3(l.x, hy + tilt, l.y)); nn.append(tn); uv.append(Vector2(0, vv)); col.append(Color.WHITE)
			v.append(Vector3(r.x, hy - tilt, r.y)); nn.append(tn); uv.append(Vector2(1, vv)); col.append(Color.WHITE)
			var on := Vector3(stage.track.nrm[i].x, 0, stage.track.nrm[i].y)
			v.append(Vector3(l.x, hy + tilt, l.y)); nn.append(on); uv.append(Vector2(0, vv)); col.append(Color.BLACK)
			v.append(Vector3(l.x, low, l.y)); nn.append(on); uv.append(Vector2(0, vv)); col.append(Color.BLACK)
			v.append(Vector3(r.x, hy - tilt, r.y)); nn.append(-on); uv.append(Vector2(1, vv)); col.append(Color.BLACK)
			v.append(Vector3(r.x, low, r.y)); nn.append(-on); uv.append(Vector2(1, vv)); col.append(Color.BLACK)
			for side: float in [1.0, -1.0]:
				var reach := stage.track.shoulder_width(stage.track.dist[i], side)
				for band: float in [0.0, 0.43, 1.0]:
					var lat := side * (hw + reach * band)
					var xy := p + stage.track.nrm[i] * lat
					var height := stage.track.shoulder_height(xy, stage.track.dist[i], lat) + lerpf(Stage.ROAD_Y, 0.012, band)
					v.append(Vector3(xy.x, height, xy.y))
					var ground_normal := stage.track.terrain.normal_at(xy)
					nn.append(tn.lerp(ground_normal, band).normalized())
					uv.append(Vector2(band, vv))
					col.append(Color(stage.track.dist[i] / stage.track.dist[-1], 1, 0))
			# The underside of a raised road (a corkscrew turn, a ramp): seen from below, from the cockpit, it must not be open sky.
			v.append(Vector3(l.x, low, l.y)); nn.append(Vector3(0, 0.55, 0).normalized()); uv.append(Vector2(0, vv)); col.append(Color.BLACK)
			v.append(Vector3(r.x, low, r.y)); nn.append(Vector3(0, 0.55, 0).normalized()); uv.append(Vector2(1, vv)); col.append(Color.BLACK)
			lifted[i] = hy - absf(tilt) - stage.track.terrain.height(p) > 0.9
			if i > i0:
				var pb := base - ROAD_VERTICES_PER_ROW
				_quad_idx(idx, v, pb + 0, pb + 1, base + 1, base + 0, Vector3.UP)
				# The bridge mesh already supplies its fascia and underside.
				if i0 != stack_start:
					_quad_idx(idx, v, pb + 2, base + 2, base + 3, pb + 3, on)
					_quad_idx(idx, v, pb + 4, pb + 5, base + 5, base + 4, -on)
					if lifted[i] and lifted[i - 1]:
						_quad_idx(idx, v, pb + 12, pb + 13, base + 13, base + 12, Vector3.DOWN)
				for side: float in [1.0, -1.0]:
					if not stage.track.has_road_shoulder(stage.track.dist[i], side) or not stage.track.has_road_shoulder(stage.track.dist[i - 1], side):
						continue
					var row := 6 if side > 0.0 else 9
					for band in range(row, row + 2):
						_quad_idx(shoulder_idx, v, pb + band, pb + band + 1, base + band + 1, base + band, Vector3.UP)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var mi := MeshInstance3D.new()
		var material := stage.fade_road_mat() if i0 == stack_start else stage.road_mat
		mi.mesh = _road_mesh(arr, material, shoulder_idx)
		_road_chunks.append({"mi": mi, "arr": arr, "i0": i0, "i1": i1, "material": material, "shoulders": shoulder_idx})
		if hx0 >= 0 and i0 >= hx0 and i1 <= hx1:
			stage._helix_chunks.append(stage._fade_entry(mi, stage.track.road_h_i((i0 + i1) / 2), [material, stage.ground_mat] if not shoulder_idx.is_empty() else [material], false, false))
		Stage.terrain_cast(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mi)
		if i0 == stack_start:
			stage._stacked_road = mi
			Stage.terrain_cast(mi)
		i0 = i1


## The soft road edge (grit and verge colour creeping in) only belongs in open country: where houses, barns and
## other buildings crowd the road the edge stays crisp. Written into the green channel of the road's top vertices.
func _apply_verge_openness() -> void:
	var n := stage.track.pts.size()
	var crowd := PackedFloat32Array()
	crowd.resize(n)
	var reach := int(42.0 / Track.STEP)
	for pl in stage.scenery.placements:
		var k := str(pl["kind"])
		if not (k in ["house", "barn", "cabin"] or k in Pieces.BUILDINGS):
			continue
		var ic := stage.track.index_at(float(pl["s"]))
		# Distant farmhouses and hillside villages do not define a kerb.
		if stage.track.pts[ic].distance_to(pl.pos) > stage.track.road_half_width(stage.track.dist[ic]) + 13.0:
			continue
		for j in range(maxi(0, ic - reach), mini(n, ic + reach + 1)):
			crowd[j] += 1.0 - float(absi(j - ic)) / float(reach + 1)
	for ch in _road_chunks:
		var arr: Array = ch["arr"]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for i in range(int(ch["i0"]), int(ch["i1"]) + 1):
			var base := (i - int(ch["i0"])) * ROAD_VERTICES_PER_ROW
			var open := 1.0 - smoothstep(1.5, 3.5, crowd[i])
			if not stage.track.bridge_at(stage.track.dist[i], 0.).is_empty() or stage.track.on_stacked_span(stage.track.dist[i]):
				open = 0.
			col[base] = Color(1, open, 1, 1)
			col[base + 1] = Color(1, open, 1, 1)
		arr[Mesh.ARRAY_COLOR] = col
		(ch["mi"] as MeshInstance3D).mesh = _road_mesh(arr, ch["material"], ch["shoulders"])
	_road_chunks.clear()


func _road_mesh(arr: Array, material: ShaderMaterial, shoulder_idx: PackedInt32Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, material)
	if not shoulder_idx.is_empty():
		var shoulder := arr.duplicate()
		shoulder[Mesh.ARRAY_INDEX] = shoulder_idx
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shoulder)
		m.surface_set_material(1, stage.ground_mat)
	return m


func _quad_idx(idx: PackedInt32Array, v: PackedVector3Array, a: int, b: int, c: int, d: int, want: Vector3) -> void:
	var flip := (v[b] - v[a]).cross(v[c] - v[a]).dot(want) > 0.0
	if flip:
		idx.append_array([a, c, b, a, d, c])
	else:
		idx.append_array([a, b, c, a, c, d])


## Rallycross surface sectors (chalk, clay, granite ...) laid over the tarmac, the Joker lane and kerbs.
func _make_rx_surfaces() -> void:
	for pt in stage.track.patches:
		if not pt.get("rx", false) or pt.kind == "tarmac":
			continue
		if pt.lat0 > 0.0 or pt.lat1 < 0.0:
			continue   # the Joker lane surface is drawn with the lane
		_surface_strip(float(pt.s0), float(pt.s1), Color(Rallycross.SURFACES[pt.kind].color), str(pt.kind))
		_surface_relief(float(pt.s0), float(pt.s1), Color(Rallycross.SURFACES[pt.kind].color), str(pt.kind))
	if not stage.track.joker.is_empty():
		_make_joker_lane()
	_tarmac_wear()
	_make_kerbs()


## A coloured strip over the whole road width for one sector. The ends fade over a few metres, and
## two darker racing grooves run down it.
func _surface_strip(s0: float, s1: float, col: Color, kind: String) -> void:
	var i0 := stage.track.index_at(s0)
	var i1 := stage.track.index_at(s1)
	var chunk := 40
	var i := i0
	while i < i1:
		var j := mini(i + chunk, i1)
		var b := PaperKit.Builder.new(i)
		var uv := PackedVector2Array()
		for k in range(i, j):
			var d0 := minf(stage.track.dist[k] - s0, s1 - stage.track.dist[k])
			var d1 := minf(stage.track.dist[k + 1] - s0, s1 - stage.track.dist[k + 1])
			var f0 := clampf(d0 / 30.0, 0.0, 1.0)
			var f1 := clampf(d1 / 30.0, 0.0, 1.0)
			var cm0 := PaperKit.lin(col, f0)
			var cm1 := PaperKit.lin(col, f1)
			var hw0 := stage.track.road_half_width(stage.track.dist[k])
			var hw1 := stage.track.road_half_width(stage.track.dist[k + 1])
			# Match the road's full-width triangles exactly. Subdividing a twisted,
			# banked quad created intersecting planes and moving grey islands.
			var stops := [-1.0, 1.0]
			var cols0 := [cm0]
			var cols1 := [cm1]
			for q in 1:
				var a0 := _road_point(k, stops[q] * hw0, 0.045)
				var a1 := _road_point(k + 1, stops[q] * hw1, 0.045)
				var b0 := _road_point(k, stops[q + 1] * hw0, 0.045)
				var b1 := _road_point(k + 1, stops[q + 1] * hw1, 0.045)
				# Lit like the road under it: the quad's own slope and bank, not a flat up (on a ramp or crest a flat normal made the
				# overlay come out far darker or lighter than the road beside it).
				var qn := (a1 - a0).cross(b0 - a0)
				if qn.y < 0.0:
					qn = -qn
				qn = qn.normalized() if qn.length() > 0.0001 else Vector3.UP
				var first := b.v.size()
				b.quad4(a0, a1, b1, b0, qn, cols0[q], cols1[q], cols1[q], cols0[q])
				for vertex in range(first,b.v.size()):
					var left := b.v[vertex] == a0 or b.v[vertex] == a1
					uv.append(Vector2(0. if left else 1., 1. if stage._natural_road() else 0.))
		var mi := MeshInstance3D.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.v
		arrays[Mesh.ARRAY_NORMAL] = b.n
		arrays[Mesh.ARRAY_COLOR] = b.c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		var strip := ArrayMesh.new()
		strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = strip
		mi.material_override = stage.patch_material(kind)
		if not stage.track.stacked_crossing.is_empty():
			# An overlay lying on the upper deck dissolves with it, or it would hide the car passing underneath.
			var up: float = stage.track.stacked_crossing.upper
			var hf: float = stage.track.stacked_crossing.half + 4.0
			if stage.track.dist[j] > up - hf and stage.track.dist[i] < up + hf:
				mi.material_override = stage.fade_patch_mat(kind)
		Stage.terrain_cast(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mi)
		i = j


## Cheap relief for loose sectors (no per-pixel work): loose berms along both shoulders, scattered stones and,
## on mud, dark puddles. It is all plain geometry in the one paper material.
func _surface_relief(s0: float, s1: float, col: Color, kind: String) -> void:
	if kind in ["tarmac", "ford"] or Settings.fx_level() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s0 * 7.0) + kind.hash()
	var b := PaperKit.Builder.new(int(s0) + 3)
	var soft := PaperKit.Builder.new(int(s0) + 5)   # flat soft-edged pieces (berms, rut lips, puddles): alpha-blended by the patch shader
	var i0 := stage.track.index_at(s0)
	var i1 := stage.track.index_at(s1)
	var light_c := col.lightened(0.16)
	var dark_c := col.darkened(0.22)
	var hmax: float = float({"sand": 0.045, "mud": 0.07, "snow": 0.16, "chalk": 0.07, "fine_gravel": 0.07}.get(kind, 0.09))
	for k in range(i0, i1):
		if stage.track.on_stacked_span(stage.track.dist[k], 1.5):
			continue   # the bridge deck dissolves as a whole: loose berms on it would stay behind as floating strips
		var d0 := minf(stage.track.dist[k] - s0, s1 - stage.track.dist[k])
		var d1 := minf(stage.track.dist[k + 1] - s0, s1 - stage.track.dist[k + 1])
		var f0 := clampf(d0 / 8.0, 0.0, 1.0)
		var f1 := clampf(d1 / 8.0, 0.0, 1.0)
		var hw0 := stage.track.road_half_width(stage.track.dist[k]) - 0.15
		var hw1 := stage.track.road_half_width(stage.track.dist[k + 1]) - 0.15
		# A berm that wanders a little in height, so it reads as heaped loose material.
		var w0 := 0.7 + 0.5 * absf(sin(stage.track.dist[k] * 0.37 + s0))
		var w1 := 0.7 + 0.5 * absf(sin(stage.track.dist[k + 1] * 0.37 + s0))
		for side: float in [-1.0, 1.0]:
			var a0 := _road_point(k, side * hw0 * 0.78, 0.045)
			var a1 := _road_point(k + 1, side * hw1 * 0.78, 0.045)
			var c0 := _road_point(k, side * hw0 * 0.88, 0.045 + hmax * f0 * w0)
			var c1 := _road_point(k + 1, side * hw1 * 0.88, 0.045 + hmax * f1 * w1)
			var e0 := _road_point(k, side * hw0 * 0.99, 0.045)
			var e1 := _road_point(k + 1, side * hw1 * 0.99, 0.045)
			# The inner edge of the berm is transparent, so it rises out of the surface instead of starting on a line.
			var fk0 := minf(f0 * 1.6, 1.0)
			var fk1 := minf(f1 * 1.6, 1.0)
			soft.quad4(a0, a1, c1, c0, Vector3.UP, PaperKit.lin(light_c, 0.0), PaperKit.lin(light_c, 0.0), PaperKit.lin(light_c, fk1), PaperKit.lin(light_c, fk0))
			soft.quad4(c0, c1, e1, e0, Vector3.UP, PaperKit.lin(dark_c, fk0), PaperKit.lin(dark_c, fk1), PaperKit.lin(dark_c, fk1 * 0.7), PaperKit.lin(dark_c, fk0 * 0.7))
	# Deep ruts in mud and snow: a raised lip along each side of both wheel tracks, and (on circuits) darker
	# worn grooves that appear as laps pass.
	if kind in ["mud", "snow"]:
		var lip_col := PaperKit.lin(col.darkened(0.1) if kind == "mud" else col.lightened(0.04), 1.0)   # (alpha set per corner below)
		var rut_wear := [PaperKit.Builder.new(int(s0) + 9), PaperKit.Builder.new(int(s0) + 10)]
		for k in range(i0, i1):
			var fk0 := clampf(minf(stage.track.dist[k] - s0, s1 - stage.track.dist[k]) / 6.0, 0.0, 1.0)
			var fk1 := clampf(minf(stage.track.dist[k + 1] - s0, s1 - stage.track.dist[k + 1]) / 6.0, 0.0, 1.0)
			var hwk0 := stage.track.road_half_width(stage.track.dist[k]) - 0.15
			var hwk1 := stage.track.road_half_width(stage.track.dist[k + 1]) - 0.15
			for rut: float in [-0.37, 0.37]:
				for edge: float in [-0.3, 0.3]:
					var la0 := rut * hwk0 + edge
					var la1 := rut * hwk1 + edge
					var lip_h := 0.055 * fk0
					var lip_h2 := 0.055 * fk1
					var q0 := _road_point(k, la0 - 0.09, 0.045)
					var q1 := _road_point(k + 1, la1 - 0.09, 0.045)
					var q2 := _road_point(k + 1, la1, 0.045 + lip_h2)
					var q3 := _road_point(k, la0, 0.045 + lip_h)
					var q4 := _road_point(k + 1, la1 + 0.09, 0.045)
					var q5 := _road_point(k, la0 + 0.09, 0.045)
					var lc_edge := Color(lip_col.r, lip_col.g, lip_col.b, 0.0)
					var lc_top := Color(lip_col.r, lip_col.g, lip_col.b, fk0)
					var lc_top2 := Color(lip_col.r, lip_col.g, lip_col.b, fk1)
					soft.quad4(q0, q1, q2, q3, Vector3.UP, lc_edge, lc_edge, lc_top2, lc_top)
					soft.quad4(q3, q2, q4, q5, Vector3.UP, lc_top, lc_top2, lc_edge, lc_edge)
				if stage.track.circuit:
					for lvl in 2:
						var wb: PaperKit.Builder = rut_wear[lvl]
						var wd := 0.32 + 0.12 * lvl
						var w0 := rut * hwk0
						var w1 := rut * hwk1
						var dark_w := PaperKit.lin(col.darkened(0.38), 1.0)
						wb.quad(_road_point(k, w0 - wd, 0.049), _road_point(k + 1, w1 - wd, 0.049),
							_road_point(k + 1, w1 + wd, 0.049), _road_point(k, w0 + wd, 0.049), Vector3.UP, dark_w)
		if stage.track.circuit:
			for lvl in 2:
				var wm := MeshInstance3D.new()
				wm.mesh = (rut_wear[lvl] as PaperKit.Builder).mesh()
				wm.material_override = stage.paper_mat
				wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wm.visible = false
				stage.add_child(wm)
				stage._wear.append([2 if lvl == 0 else 4, wm])
	# Stones and clods, gathering toward the shoulders where tyres throw them.
	var s := s0 + 3.0
	while s < s1 - 3.0 and kind != "snow":
		var i := stage.track.index_at(s)
		var hw := stage.track.road_half_width(s) - 0.3
		if stage.track.on_stacked_span(s, 1.5):
			s += 2.6
			continue
		for q in 4:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var lat := side * hw * lerpf(0.15, 0.97, pow(rng.randf(), 0.55))
			var size := rng.randf_range(0.09, 0.26)
			var pos := _road_point(i, lat, 0.045 + size * 0.3)
			var tone := col.darkened(rng.randf_range(-0.1, 0.35))
			b.box(Vector3.ZERO, Vector3(size * rng.randf_range(0.8, 1.5), size * 0.6, size * rng.randf_range(0.8, 1.4)),
				Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos), tone)
		s += 2.6
	if kind == "mud":
		var sp := s0 + 6.0
		while sp < s1 - 8.0:
			if stage.track.on_stacked_span(sp, 8.0):
				sp += 12.0
				continue
			var lat_m := rng.randf_range(-0.6, 0.6) * (stage.track.road_half_width(sp) - 1.0)
			var len_m := rng.randf_range(3.0, 7.0)
			var wid := rng.randf_range(1.0, 2.4)
			var pud := PaperKit.lin(col.darkened(0.38), 0.85)
			var rim := Color(pud.r, pud.g, pud.b, 0.0)
			# A puddle is a ragged blob that is darkest at its heart, not a rectangle.
			var ring: Array[Vector3] = []
			for ang in 12:
				var th := TAU * float(ang) / 12.0
				var jit := 0.8 + 0.4 * fposmod(sin(float(ang) * 7.3 + sp) * 43.7, 1.0)
				ring.append(_road_point(stage.track.index_at(sp + len_m * 0.5 + sin(th) * len_m * 0.5 * jit), lat_m + cos(th) * wid * 0.5 * jit, 0.05))
			var heart := _road_point(stage.track.index_at(sp + len_m * 0.5), lat_m, 0.05)
			for ang in 12:
				soft.tri3(heart, ring[ang], ring[(ang + 1) % 12], Vector3.UP, pud, rim, rim)
			sp += rng.randf_range(10.0, 22.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)
	var smi := MeshInstance3D.new()
	smi.mesh = soft.mesh()
	smi.material_override = stage.patch_material(kind)
	Stage.terrain_cast(smi)
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(smi)


## Tarmac wear: thin cracks scattered round the lap (geometry only).
func _tarmac_wear() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def.seed) * 13 + 5
	var b := PaperKit.Builder.new(41)
	var crack_col := PaperKit.lin(Color(Rallycross.SURFACES["tarmac"].color).darkened(0.38), 1.0)
	var s := 24.0
	while s < stage.track.length - 24.0:
		var pt: Dictionary = stage.track.patch_at(s, 0.0)
		var tarmac_here: bool = pt.is_empty() or str(pt.get("kind", "tarmac")) == "tarmac"
		if tarmac_here and not stage.track.on_stacked_span(s):
			var hw := stage.track.road_half_width(s) - 1.0
			if rng.randf() < 0.5:
				# A crack: a short zig-zag of thin strips.
				var lat_c := rng.randf_range(-0.8, 0.8) * hw
				var step_c := rng.randf_range(0.5, 1.1)
				var cur := lat_c
				var ss := s
				for seg in 5:
					var nxt := cur + rng.randf_range(-0.6, 0.6)
					var ia := stage.track.index_at(ss)
					var ib := stage.track.index_at(ss + step_c)
					b.quad(_road_point(ia, cur - 0.02, 0.037), _road_point(ib, nxt - 0.02, 0.037),
						_road_point(ib, nxt + 0.02, 0.037), _road_point(ia, cur + 0.02, 0.037), Vector3.UP, crack_col)
					cur = nxt
					ss += step_c
		s += rng.randf_range(12.0, 30.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)


## World point at a lateral offset from the centre line, following altitude and banking.
func _road_point(i: int, lat: float, lift: float) -> Vector3:
	var p := stage.track.pts[i] + stage.track.nrm[i] * lat
	return Vector3(p.x, Stage.ROAD_Y + stage.track.road_h_i(i) + lat * stage.track.bank_slope(i) + lift, p.y)


## The Joker lane: its own paper road beside the main one, with skirts down to the ground.
func _make_joker_lane() -> void:
	var jk := stage.track.joker
	var col := Color(Rallycross.SURFACES[jk.surf].color)
	var side_col := PaperKit.lin(col.darkened(0.45), 1.0)
	var top := PaperKit.lin(col, 1.0)
	var groove := PaperKit.lin(col.darkened(0.09), 1.0)
	var b := PaperKit.Builder.new(91)
	var finish := PaperKit.Builder.new(92)
	var side := float(jk.side)
	for k in range(int(jk.i0), int(jk.i1)):
		var inner0 := side * float(jk.lo[k])
		var inner1 := side * float(jk.lo[k + 1])
		var outer0 := side * float(jk.hi[k])
		var outer1 := side * float(jk.hi[k + 1])
		var edge0 := _road_point(k, side * stage.track.widths[k] * 0.5, 0)
		var edge1 := _road_point(k + 1, side * stage.track.widths[k + 1] * 0.5, 0)
		var in0 := _road_point(k, inner0, 0)
		var in1 := _road_point(k + 1, inner1, 0)
		var out0 := _road_point(k, outer0, 0)
		var out1 := _road_point(k + 1, outer1, 0)
		b.quad(edge0, edge1, in1, in0, Vector3.UP, groove)
		b.quad(in0, in1, out1, out0, Vector3.UP, top)
		var normal := (out1 - in0).cross(out0 - in1).normalized()
		if normal.y < 0:
			normal = -normal
		var lift := Vector3.UP * 0.035
		finish.quad(in0 + lift, in1 + lift, out1 + lift, out0 + lift, normal, top)
		var toe0 := _road_point(k, outer0 + side * 1.8, 0)
		var toe1 := _road_point(k + 1, outer1 + side * 1.8, 0)
		toe0.y = stage.track.terrain.height(Vector2(toe0.x, toe0.z))
		toe1.y = stage.track.terrain.height(Vector2(toe1.x, toe1.z))
		b.quad(out0, out1, toe1, toe0, Vector3.UP, side_col)
	for builder: PaperKit.Builder in [b, finish]:
		var mi := MeshInstance3D.new()
		mi.mesh = builder.mesh()
		mi.material_override = stage.paper_mat if builder == b else stage.patch_material(str(jk.surf))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mi)


var _kerb_spans := PackedVector2Array()   # where the kerbs run, metres along the lap


## Is a wheel of this car on a rumble strip?
func on_kerb(car: Car) -> bool:
	for span in _kerb_spans:
		if car.s > span.x and car.s < span.y:
			var in_from_edge := stage.track.road_half_width(car.s) - (absf(car.lat) + car.half_wid - 0.15)
			return in_from_edge < 1.15 and in_from_edge > -1.4
	return false


## Rumble strips on the inside of the marked corners: raised, domed red and white blocks with their own
## end faces and a darker edge, standing proud of the tarmac like real rumble kerbs.
func _make_kerbs() -> void:
	_kerb_spans.clear()
	var b := PaperKit.Builder.new(33)
	var made := false
	for range_f: Array in stage.def.rx.get("kerbs", []):
		var s0 := float(range_f[0]) * stage.track.length
		var s1 := float(range_f[1]) * stage.track.length
		_kerb_spans.append(Vector2(s0, s1))
		var k := s0
		var n := 0
		while k < s1:
			var i := stage.track.index_at(k)
			var i2 := stage.track.index_at(k + 2.0)
			var base := Color("#c8553d") if n % 2 == 0 else PaperKit.CREAM
			var top := PaperKit.lin(base, 1.0)
			var face := PaperKit.lin(base.darkened(0.22), 1.0)
			for side in [-1.0, 1.0]:
				var hw := stage.track.road_half_width(k)
				var hw2 := stage.track.road_half_width(k + 2.0)
				# Profile across the strip: flush at the inner edge, a ridge in the middle, a lower rounded lip outside.
				var offs := [1.15, 0.65, 0.12]
				var lifts := [0.02, 0.14, 0.07]
				var p0: Array[Vector3] = []
				var p1: Array[Vector3] = []
				for q in 3:
					p0.append(_road_point(i, side * (hw - offs[q]), lifts[q]))
					p1.append(_road_point(i2, side * (hw2 - offs[q]), lifts[q]))
				# Two sloped top faces (inner flank and outer flank).
				b.quad(p0[0], p1[0], p1[1], p0[1], Vector3.UP, top)
				b.quad(p0[1], p1[1], p1[2], p0[2], Vector3.UP, top)
				# Outer lip face down to the road, and the two end faces that give each block its depth.
				var down0 := _road_point(i, side * (hw - offs[2]), 0.0)
				var down1 := _road_point(i2, side * (hw2 - offs[2]), 0.0)
				b.quad(p0[2], p1[2], down1, down0, Vector3(side, 0, 0), face)
				var inner0 := _road_point(i, side * (hw - offs[0]), 0.0)
				var mid0 := _road_point(i, side * (hw - offs[1]), 0.0)
				var inner1 := _road_point(i2, side * (hw2 - offs[0]), 0.0)
				var mid1 := _road_point(i2, side * (hw2 - offs[1]), 0.0)
				b.quad(inner0, p0[0], p0[1], mid0, Vector3(0, 0, -1), face)
				b.quad(mid0, p0[1], p0[2], down0, Vector3(0, 0, -1), face)
				b.quad(p1[0], inner1, mid1, p1[1], Vector3(0, 0, 1), face)
				b.quad(p1[1], mid1, down1, p1[2], Vector3(0, 0, 1), face)
				made = true
			k += 2.0
			n += 1
	if made:
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = stage.paper_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mi)


## A round fade from solid to fully clear at the edge of the square it is drawn on. (The glow texture used before kept full
## opacity and only darkened its colour, so its edge showed as a dark square on the road.)
static var _disc_tex: GradientTexture2D


static func _soft_disc() -> GradientTexture2D:
	if _disc_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_disc_tex = GradientTexture2D.new()
		_disc_tex.gradient = g
		_disc_tex.fill = GradientTexture2D.FILL_RADIAL
		_disc_tex.fill_from = Vector2(0.5, 0.5)
		_disc_tex.fill_to = Vector2(1.0, 0.5)
		_disc_tex.width = 128
		_disc_tex.height = 128
	return _disc_tex


func _make_puddles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def["seed"]) + 99
	var meshes: Array = []
	for i in 3:
		meshes.append(Pieces.puddle(rng))
	for pd in stage.scenery.puddles:
		var p: Vector2 = pd[0]
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[rng.randi() % meshes.size()]
		mi.material_override = stage.paper_mat
		var ps: float = stage.track.project(p, stage.track.nearest_global(p))[1]
		mi.position = Vector3(p.x, stage.track.road_h(ps) + Stage.ROAD_Y + 0.012, p.y)
		var tangent := stage.track.tang[stage.track.index_at(ps)]
		var slope := (stage.track.road_h(ps + 1.0) - stage.track.road_h(ps - 1.0)) * 0.5
		var normal := Vector3(-tangent.x * slope, 1.0, -tangent.y * slope).normalized()
		mi.basis = Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rng.randf() * TAU)
		var sc: float = pd[1] / 1.5
		mi.scale = Vector3(sc, 1.0, sc)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = float(Settings.g("draw_distance"))
		stage.add_child(mi)
		stage._puddle_pts.append(mi)
		if Settings.fx_level() >= 1:
			# A feathered wet margin round the printed puddle, so its edge melts into the road instead of ending in a cut line.
			var rim := MeshInstance3D.new()
			var rq := QuadMesh.new()
			rq.size = Vector2(5.4, 5.4)
			var rm := StandardMaterial3D.new()
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.albedo_texture = _soft_disc()
			rm.albedo_color = Color(0.20, 0.24, 0.27, 0.55)
			rm.cull_mode = BaseMaterial3D.CULL_DISABLED
			rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			rm.roughness = 1.0
			rim.mesh = rq
			rim.material_override = rm
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rim.rotation = Vector3(-PI * 0.5, 0, 0)
			rim.position = Vector3(0, -0.006, 0)
			mi.add_child(rim)


func patch_color(label: String) -> Color:
	var base_road := Color(stage.def.pal.road)
	return {"gravel": base_road.lightened(0.18), "mud": Color("#86694c"), "ice": Color("#c9dcea"), "deep snow": Color("#f4f5f8"), "bare road": Color("#66625b")}[label]


## Visuals for the hazards: water splashes, chicane bales (solid), surface patches, ramp struts.
func _make_hazards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def["seed"]) + 501
	for f in stage.track.features:
		var i: int = f.get("i", stage.track.index_at(f["s"]))
		var p := stage.track.pts[i]
		var hd := stage.track.heading_at(i)
		match f["type"]:
			"splash":
				var wl := float(f.reach)
				var lie := Transform3D(Basis(Vector3.UP, hd + PI * 0.5), Vector3(p.x, float(f["water_y"]), p.y))
				var stream := stage.bridge_parts._water_sheet(lie, wl * 2.0, 3.6, Color("#7895a4"), i, f)
				stage.add_child(stream)
				stage.bridge_parts._ford_shores(stream, wl * 2.0, i)
			"jump", "crest":
				# Posts under the ramp edges so it reads as a built paper ramp.
				for s_off in range(int(f["s0"]) + 2, int(f["s1"]), 3):
					var j := stage.track.index_at(s_off)
					var h := stage.track.heights[j]
					if h < 0.25:
						continue
					for side in [1.0, -1.0]:
						var q = stage.track.pts[j] + stage.track.nrm[j] * side * (stage.track.road_half_width(s_off) - 0.15)
						var post := MeshInstance3D.new()
						var bm := BoxMesh.new()
						bm.size = Vector3(0.18, h, 0.18)
						post.mesh = bm
						post.material_override = _flat_mat(Color("#6a4a32"))
						bm.size = Vector3(0.18, h + 0.6, 0.18)
						post.position = Vector3(q.x, stage.track.elev[j] - 0.6 + (h + 0.6) * 0.5, q.y)
						stage.add_child(post)
	for pt in stage.track.patches:
		if pt.get("rx", false) or DevArgs.has("--nopatch"):
			continue   # rallycross sectors are drawn by _make_rx_surfaces
		var b := PaperKit.Builder.new(rng.randi())
		var len_s: float = float(pt["s1"]) - float(pt["s0"])
		var col := patch_color(pt.kind)
		# A patch fades into the road instead of starting on a line: along its ends over about 14 m, and across any edge that
		# is not the road's own edge over about 1.8 m. Every corner carries its own alpha; the patch shader frays it with noise.
		var half_w := stage.track.width * 0.5
		var muddy: bool = pt.kind == "mud"
		var steps := maxi(2, ceili(len_s / (.65 if muddy else 2.)))
		var cols_n := maxi(2, ceili((float(pt.lat1) - float(pt.lat0)) / (.17 if muddy else 1.3)))
		var weight := func(sv: float, lv: float) -> float:
			var w := clampf(minf(sv - float(pt.s0), float(pt.s1) - sv) / 14.0, 0.0, 1.0)
			if float(pt.lat0) > -half_w + 0.05:
				w = minf(w, smoothstep(0.0, 1.8, lv - float(pt.lat0)))
			if float(pt.lat1) < half_w - 0.05:
				w = minf(w, smoothstep(0.0, 1.8, float(pt.lat1) - lv))
			return w
		for k in steps:
			var s_a := lerpf(pt.s0, pt.s1, k / float(steps))
			var s_b := lerpf(pt.s0, pt.s1, (k + 1) / float(steps))
			var na := stage.track.nrm[stage.track.index_at(s_a)]
			var nb := stage.track.nrm[stage.track.index_at(s_b)]
			var pa := stage.track.point_at(s_a)
			var pb := stage.track.point_at(s_b)
			var y_a := stage.track.road_h(s_a) + Stage.ROAD_Y + 0.027
			var y_b := stage.track.road_h(s_b) + Stage.ROAD_Y + 0.027
			for c in cols_n:
				var l0 := lerpf(pt.lat0, pt.lat1, c / float(cols_n))
				var l1 := lerpf(pt.lat0, pt.lat1, (c + 1) / float(cols_n))
				var w00: float = weight.call(s_a, l0)
				var w01: float = weight.call(s_a, l1)
				var w10: float = weight.call(s_b, l0)
				var w11: float = weight.call(s_b, l1)
				if maxf(maxf(w00, w01), maxf(w10, w11)) < 0.03:
					continue
				var q0 := pa + na * l0
				var q1 := pa + na * l1
				var q2 := pb + nb * l1
				var q3 := pb + nb * l0
				var a0 := Vector3(q0.x,y_a+l0*stage.track.bank_at(s_a),q0.y)
				var a1 := Vector3(q1.x,y_a+l1*stage.track.bank_at(s_a),q1.y)
				var b0 := Vector3(q3.x,y_b+l0*stage.track.bank_at(s_b),q3.y)
				var b1 := Vector3(q2.x,y_b+l1*stage.track.bank_at(s_b),q2.y)
				if muddy:
					a0.y += w00*Track.rut_height(s_a,l0)
					a1.y += w01*Track.rut_height(s_a,l1)
					b0.y += w10*Track.rut_height(s_b,l0)
					b1.y += w11*Track.rut_height(s_b,l1)
				var norm := (b0-a0).cross(a1-a0).normalized()
				b.quad4(a0,b0,b1,a1,norm if norm.y>0 else -norm,
					PaperKit.lin(col,w00),PaperKit.lin(col,w10),PaperKit.lin(col,w11),PaperKit.lin(col,w01))
				var wm: float = weight.call((s_a + s_b) * 0.5, (l0 + l1) * 0.5)
				if wm > 0.9 and pt.kind == "ice" and k % 4 == 2 and c == cols_n / 2:
					var ia := pa + na * lerpf(pt.lat0, pt.lat1, 0.27)
					var ib := pb + nb * lerpf(pt.lat0, pt.lat1, 0.46)
					var slim := Vector3(na.x, 0, na.y) * 0.045
					b.quad(Vector3(ia.x, y_a + 0.009, ia.y) - slim, Vector3(ia.x, y_a + 0.009, ia.y) + slim, Vector3(ib.x, y_b + 0.009, ib.y) + slim, Vector3(ib.x, y_b + 0.009, ib.y) - slim, Vector3.UP, PaperKit.lin(Color("#e0ebee"), 0.6))
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = stage.patch_material(str(pt["kind"]))
		Stage.terrain_cast(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mi)
		var relief_kind: String = {"gravel": "fine_gravel", "mud": "mud", "deep snow": "snow"}.get(str(pt["kind"]), "")
		if relief_kind != "":
			_surface_relief(float(pt["s0"]), float(pt["s1"]), col, relief_kind)


var _flat_mats := {}


func _flat_mat(c: Color) -> Material:
	if not _flat_mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		m.metallic_specular = 0.0
		_flat_mats[c] = m
	return _flat_mats[c]
