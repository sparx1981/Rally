class_name StageRoadside
extends RefCounted
## Things standing beside or over the road: sponsor arches, start and finish gantries, marker posts, painted markings,
## verge detail, marshal posts, grandstands and the service park.

var stage: Stage
var arch_stations: Array = []
static var ARCH_STYLE := 2   # night lighting: 0 none, 1 glowing name and trim, 2 LED underside and base glow, 3 floodlit


func _init(for_stage: Stage) -> void:
	stage = for_stage


## Solid footings for an arch or gantry: the legs stop the car like any other solid prop.
func _arch_leg_solids(base: Vector2, nrm: Vector2, leg_offset: float, r: float, kind := "arch") -> void:
	for sx: float in [-1.0, 1.0]:
		var q := base + nrm * sx * leg_offset
		var cell := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		if not stage.scenery.obstacles.has(cell):
			stage.scenery.obstacles[cell] = []
		stage.scenery.obstacles[cell].append([q.x, q.y, r, -1, false, kind])


## Sponsor arches spanning the road (like the slot-car track arches): a black tyre-band arch with yellow side
## trim and the sponsor's name across the front. A few per stage, on straight clear stretches.
func _make_sponsor_arches() -> void:
	var want := 3
	var picked: Array = []
	var s := stage.track.start_s + 90.0
	var cands: Array = []
	while s < stage.track.finish_s - 60.0:
		var ok := stage.track.bridge_at(s, 45).is_empty() and _clear_of_crossing(s, 16.0) == s
		for f: Dictionary in stage.track.features:
			if absf(float(f.get("s", -999.0)) - s) < 60.0:
				ok = false
		if ok and not stage.track.joker.is_empty() and s > float(stage.track.joker.s0) - 40.0 and s < float(stage.track.joker.s1) + 40.0:
			ok = false
		if ok and stage.track.rx and absf(fposmod(s, stage.track.length)) < 120.0:
			ok = false
		if ok:
			var k := 0.0
			for off in range(-3, 4):
				k += absf(float(stage.track.curv[stage.track.index_at(s + off * 5.0)]))
			cands.append([k, s])
		s += 10.0
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c: Array in cands:
		var far := true
		var cp := stage.track.point_at(float(c[1]))
		for q: float in picked:
			var dq := absf(q - float(c[1]))
			if stage.track.circuit:
				dq = minf(dq, stage.track.length - dq)
			# Far apart along the lap and not close together on the map (a switchback can fold the road back).
			if dq < 220.0 or stage.track.point_at(q).distance_to(cp) < 170.0:
				far = false
		if far:
			picked.append(float(c[1]))
		if picked.size() >= want:
			break
	var b := PaperKit.Builder.new(303)
	var n := 0
	arch_stations = picked.duplicate()
	for st: float in picked:
		var i := stage.track.index_at(st)
		var hw := stage.track.road_half_width(st) + 3.5
		var tan2 := stage.track.tang[i]
		var base := stage.track.pts[i]
		var nrm2 := stage.track.nrm[i]
		var y0 := stage.track.road_h_i(i)
		var height := 6.6
		var segs := 14
		var band := 1.5
		var depth := 1.1
		var black := PaperKit.lin(Color("#26262b"), 1.0)
		var black2 := PaperKit.lin(Color("#34343a"), 1.0)
		var night_arch := stage.tod > 0 and ARCH_STYLE >= 1
		var yellow := PaperKit.lin(Color("#f2c630"), 0.0 if night_arch else 1.0)
		var fwd3 := Vector3(tan2.x, 0.0, tan2.y)
		var side3 := Vector3(nrm2.x, 0.0, nrm2.y)
		var base3 := Vector3(base.x, y0, base.y)
		_arch_leg_solids(base, nrm2, hw - band * 0.5, 1.1)
		for q in segs:
			var a0 := PI * float(q) / segs
			var a1 := PI * float(q + 1) / segs
			var o0 := base3 + side3 * cos(a0) * hw + Vector3(0, sin(a0) * height, 0)
			var o1 := base3 + side3 * cos(a1) * hw + Vector3(0, sin(a1) * height, 0)
			var i0 := base3 + side3 * cos(a0) * (hw - band) + Vector3(0, sin(a0) * (height - band), 0)
			var i1 := base3 + side3 * cos(a1) * (hw - band) + Vector3(0, sin(a1) * (height - band), 0)
			var df := fwd3 * depth * 0.5
			var col := black if q % 2 == 0 else black2
			# front and back faces, outer and inner surfaces
			b.quad(o0 + df, o1 + df, i1 + df, i0 + df, fwd3, col)
			b.quad(o1 - df, o0 - df, i0 - df, i1 - df, -fwd3, col)
			var am := (a0 + a1) * 0.5
			var up := (side3 * cos(am) + Vector3.UP * sin(am)).normalized()
			b.quad(o0 - df, o1 - df, o1 + df, o0 + df, up, col)
			b.quad(i1 - df, i0 - df, i0 + df, i1 + df, -up, col)
			# yellow trim fins along both edges of the outer face
			var fin := up * 0.12
			for sgn: float in [-1.0, 1.0]:
				var d2 := df * sgn
				b.quad(o0 + d2, o1 + d2, o1 + d2 + fin, o0 + d2 + fin, fwd3 * sgn, yellow)
		# feet
		for sx: float in [-1.0, 1.0]:
			b.box(base3 + side3 * sx * (hw - band * 0.5) + Vector3(0, 0.15, 0), Vector3(band + 0.4, 0.3, depth + 0.5), Transform3D(), Color("#1a1a1d"))
		# On a viaduct the feet stand beyond the deck: carry them on a shelf from the deck edge and a pier down to the ground.
		var arch_xf := Transform3D(Basis(Vector3.UP, stage.track.heading_at(i)), base3)
		var shelf_c := Color("#a9a49a")
		for sx: float in [-1.0, 1.0]:
			var foot_xz := base + nrm2 * sx * (hw - band * 0.5)
			var ground := stage.track.terrain.height(foot_xz) if stage.track.terrain else y0
			if y0 - ground > 1.2:
				var inner := hw - 3.5
				var mid := (inner + hw) * 0.5
				b.box(Vector3(sx * mid, -0.2, 0), Vector3(hw - inner + 0.4, 0.5, depth + 1.4), arch_xf, shelf_c)
				b.box(Vector3(sx * (hw - band * 0.5), -(y0 - ground) * 0.5 - 0.3, 0), Vector3(1.5, y0 - ground - 0.4, 1.5), arch_xf, shelf_c)
		var sp: Array = Pieces.SPONSORS[(n + int(stage.def.seed)) % Pieces.SPONSORS.size()]
		var word := String(sp[0]).to_upper()
		var rxm := hw - band * 0.5
		var rym := height - band * 0.5
		# Letter widths (metres) so the word can be laid along the arch.
		var widths: Array = []
		var total := 0.0
		for ch in word:
			var wch := Pieces.text_width(String(ch), 72) * (0.0105 / 0.009) * 1.08 + 0.04
			widths.append(wch)
			total += wch
		for fb: float in [1.0, -1.0]:
			var dirn := 1.0 if fb > 0.0 else -1.0   # reading direction along increasing/decreasing angle
			var consumed := 0.0
			for li in word.length():
				var centre_o: float = consumed + float(widths[li]) * 0.5 - total * 0.5
				consumed += float(widths[li])
				# Angle at arc distance centre_o from the apex (small steps of the ellipse).
				var ang := PI * 0.5
				var rem := absf(centre_o)
				var sgn := 1.0 if centre_o >= 0.0 else -1.0
				while rem > 0.0:
					var dsda := sqrt(pow(rxm * sin(ang), 2.0) + pow(rym * cos(ang), 2.0))
					var stp := minf(rem, dsda * 0.02)
					ang += sgn * dirn * (stp / dsda)
					rem -= stp
				var lpos := base3 + side3 * cos(ang) * rxm + Vector3(0, sin(ang) * rym, 0)
				var tangent := (-side3 * sin(ang) * rxm + Vector3.UP * cos(ang) * rym).normalized() * dirn
				var zf := fwd3 * fb
				var xdir := tangent
				var ydir := zf.cross(xdir).normalized()
				var label := Label3D.new()
				label.text = String(word[li])
				label.font_size = 72
				label.pixel_size = 0.0105
				label.modulate = Color("#fff2c8") if night_arch else Color("#f4efe4")
				label.outline_size = 0
				label.double_sided = false
				label.shaded = false
				label.transform = Transform3D(Basis(xdir, ydir, zf), lpos + zf * (depth * 0.5 + 0.03))
				stage.add_child(label)
		# Night lighting variants.
		if stage.tod > 0 and ARCH_STYLE >= 1:
			var apex := base3 + Vector3(0, height - band * 0.5, 0)
			var warm := Color("#ffd9a0")
			if ARCH_STYLE == 1:
				var hz := LightHalo.make(warm, 4.5, 0.55)
				stage.add_child(hz)
				hz.global_position = apex + fwd3 * 0.8
			elif ARCH_STYLE == 2:
				# LED strip under the arch (a row of glowing dots) and a pool of light on the road beneath.
				for q in 16:
					var aa := PI * (float(q) + 0.5) / 16.0
					var dot := LightHalo.make(Color("#ffe2a8"), 0.9, 0.9)
					stage.add_child(dot)
					dot.global_position = base3 + side3 * cos(aa) * (hw - band) + Vector3(0, sin(aa) * (height - band) - 0.1, 0)
				var pool := LightHalo.street(Color("#ffd9a0"), height - band, hw * 0.75, 0.55)
				stage.add_child(pool)
				pool.global_position = base3 + Vector3(0, height - band, 0)
				# A real light as well, so the cars passing underneath are lit by the strip and not only the road.
				var under := OmniLight3D.new()
				under.light_color = Color("#ffd9a0")
				under.light_energy = 1.6
				under.omni_range = height * 1.7 + 3.0
				under.omni_attenuation = 1.3
				under.shadow_enabled = false
				Stage.fade_far_light(under, 60.0, 15.0)
				stage.add_child(under)
				under.global_position = base3 + Vector3(0, height - band - 0.6, 0)
			else:
				# Floodlit from the feet: a lamp each side throwing warm light up the arch.
				for sx: float in [-1.0, 1.0]:
					var foot := base3 + side3 * sx * (hw - band * 0.5) + fwd3 * 1.2 + Vector3(0, 0.3, 0)
					var lamp := OmniLight3D.new()
					lamp.light_color = warm
					lamp.light_energy = 2.2
					lamp.omni_range = height
					lamp.position = foot + Vector3(0, 0.6, 0)
					Stage.fade_far_light(lamp, 60.0, 15.0)
					stage.add_child(lamp)
					var gl := LightHalo.make(warm, 2.2, 0.9)
					stage.add_child(gl)
					gl.global_position = foot
		n += 1
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)


func _rp(st: float, lat: float, lift: float) -> Vector3:
	var i := stage.track.index_at(st)
	var p := stage.track.point_at(st) + stage.track.nrm[i] * lat
	return Vector3(p.x, Stage.ROAD_Y + stage.track.road_h(st) + lat * stage.track.bank_at(st) + lift, p.y)


func _paint(b: PaperKit.Builder, s0: float, s1: float, l0: float, l1: float, col: Color, lift := 0.048) -> void:
	# Painted lines wear: cut into small cells that each fade towards the road colour, with a few chipped away entirely
	# (more where cars drive, along the middle of the road). Dark paint (the chequers) stays crisp.
	if col.get_luminance() < 0.5 or Settings.fx_level() < 1:
		b.quad(_rp(s0, l0, lift), _rp(s1, l0, lift), _rp(s1, l1, lift), _rp(s0, l1, lift), Vector3.UP, col)
		return
	var road_c := PaperKit.lin(Color(stage.def["pal"]["road"]), 1.0).lerp(Color(0.45, 0.45, 0.45), 0.5)
	var ns := maxi(int(ceilf((s1 - s0) / 0.5)), 1)
	var nl := maxi(int(ceilf((l1 - l0) / 0.5)), 1)
	for i in ns:
		for j in nl:
			var a0 := lerpf(s0, s1, float(i) / ns)
			var a1 := lerpf(s0, s1, float(i + 1) / ns)
			var m0 := lerpf(l0, l1, float(j) / nl)
			var m1 := lerpf(l0, l1, float(j + 1) / nl)
			var h := fposmod(sin(a0 * 12.9898 + m0 * 78.233 + float(stage.def.seed % 97)) * 43758.5453, 1.0)
			var wear := h * h
			if wear > 0.9 and ns * nl > 3:
				continue
			b.quad(_rp(a0, m0, lift), _rp(a1, m0, lift), _rp(a1, m1, lift), _rp(a0, m1, lift), Vector3.UP, col.lerp(road_c, wear * 0.55))


## Circuits: a chequered start line, painted grid boxes, and white dashes and direction arrows on tarmac straights.
func _make_road_markings() -> void:
	if not stage.track.rx:
		return
	var white := PaperKit.lin(Color("#f4f0e4"), 1.0)
	var black := PaperKit.lin(Color("#2b2b2e"), 1.0)
	var b := PaperKit.Builder.new(404)
	var tarmac_only := func(st: float) -> bool:
		var pt: Dictionary = stage.track.patch_at(st, 0.0)
		return pt.is_empty() or str(pt.get("kind", "tarmac")) == "tarmac"
	# Start/finish line: a chequered strip two squares deep.
	var hw0 := stage.track.road_half_width(0.0) - 0.2
	var cells := 16
	for c in cells:
		for row in 2:
			var l0 := lerpf(-hw0, hw0, float(c) / cells)
			var l1 := lerpf(-hw0, hw0, float(c + 1) / cells)
			_paint(b, float(row) * 0.6, float(row + 1) * 0.6, l0, l1, white if (c + row) % 2 == 0 else black)
	# Grid boxes behind the line, where the cars actually stand.
	for row in 6:
		for col in 2:
			var s_c := fposmod(-5.0 - float(row) * 12.5 - (6.25 if col == 0 else 0.0), stage.track.length)
			var lat_c := -2.7 if col == 0 else 2.7
			var half_l := 2.3
			var half_w := 1.15
			var e := 0.1
			_paint(b, s_c - half_l, s_c + half_l, lat_c - half_w, lat_c - half_w + e, white)
			_paint(b, s_c - half_l, s_c + half_l, lat_c + half_w - e, lat_c + half_w, white)
			_paint(b, s_c - half_l, s_c - half_l + e, lat_c - half_w, lat_c + half_w, white)
	# Dashes down the middle of tarmac straights.
	var sd := 40.0
	while sd < stage.track.length - 40.0:
		var k := 0.0
		for off in range(-1, 3):
			k += absf(float(stage.track.curv[stage.track.index_at(sd + off * 4.0)]))
		var in_joker := not stage.track.joker.is_empty() and sd > float(stage.track.joker.s0) - 30.0 and sd < float(stage.track.joker.s1) + 30.0
		if k < 0.012 and tarmac_only.call(sd) and tarmac_only.call(sd + 3.0) and not stage.track.on_stacked_span(sd) and not in_joker:
			_paint(b, sd, sd + 3.0, -0.12, 0.12, white)
		sd += 9.0
	# Direction arrows before corners.
	for c: Dictionary in stage.track.corners:
		var sa := float(c.s0) - 45.0
		if sa < 20.0 or not tarmac_only.call(sa):
			continue
		var turn := _turn_sign_marker(int(c.apex))
		for k2 in 3:
			var ss := sa - float(k2) * 6.0
			var lat_a := -turn * (stage.track.road_half_width(ss) * 0.4)
			_paint(b, ss, ss + 2.6, lat_a - 0.4, lat_a + 0.4, white)
			b.quad(_rp(ss + 2.6, lat_a - 1.0, 0.048), _rp(ss + 4.2, lat_a, 0.048), _rp(ss + 2.6, lat_a + 1.0, 0.048), _rp(ss + 2.6, lat_a + 1.0, 0.048), Vector3.UP, white)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(mi)


func _turn_sign_marker(i: int) -> float:
	var a := stage.track.tang[maxi(i - 6, 0)]
	var c := stage.track.tang[mini(i + 6, stage.track.tang.size() - 1)]
	return signf(a.x * c.y - a.y * c.x)


## Rally stages: crumbling road edge with scattered chips, and grass tufts and gravel spilling onto the verge.
func _make_verge_detail() -> void:
	if stage.track.rx:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def.seed) * 3 + 41
	var road := Color(stage.def["pal"]["road"])
	var grass := Color(stage.def["pal"]["f_mid"]) if stage.def["pal"].has("f_mid") else Color("#6f9a4e")
	var s := stage.track.start_s + 6.0
	var piece_start := s
	var count := 0
	var b := PaperKit.Builder.new(505)
	while s < stage.track.finish_s - 6.0:
		if stage.track.bridge_at(s, 8).is_empty():
			for side: float in [-1.0, 1.0]:
				if not stage.track.has_road_shoulder(s, side) or not stage.track.barriers_at(s, side).is_empty():
					continue
				for piece in 2:
					var at := s + rng.randf_range(-2.0, 2.0)
					var i := stage.track.index_at(at)
					var off := rng.randf_range(-0.18, 0.6) if piece == 0 else rng.randf_range(0.12, stage.track.shoulder_width(at, side) * 0.80)
					var lat := (stage.track.road_half_width(at) + off) * side
					var base := stage.track.pts[i] + stage.track.nrm[i] * lat
					var road_lift := Stage.ROAD_Y * (1.0 - smoothstep(0.0, stage.track.shoulder_width(at, side), off))
					var y := stage.track.surface_height(base, at, lat) + road_lift
					var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(base.x, y, base.y))
					if piece == 0 or rng.randf() < 0.2:
						var sz := rng.randf_range(0.08, 0.3) * (1.0 - off * 0.12)
						b.box(Vector3(0, sz * 0.3, 0), Vector3(sz * 1.4, sz * 0.6, sz), xf, road.darkened(rng.randf_range(0.0, 0.3)).lerp(Color("#8d8a82"), rng.randf() * 0.5))
					if piece == 1 and rng.randf() < 0.7:
						# grass clump: more and taller blades the further it sits from the tarmac
						var nb := 3 + int(off)
						for blade in nb:
							var bh := 0.2 + rng.randf() * 0.14 + off * 0.07
							var bx := Transform3D(Basis(Vector3.UP, blade * 1.1), Vector3.ZERO)
							b.box(Vector3((blade - nb * 0.5) * 0.05, bh * 0.5, 0), Vector3(0.035, bh, 0.035), xf * bx * Transform3D(Basis(Vector3.BACK, (blade - nb * 0.5) * 0.3), Vector3.ZERO), grass.lerp(Color("#c9b878"), rng.randf() * 0.4))
						if rng.randf() < 0.12:   # the odd wildflower
							b.box(Vector3(0.04, 0.34 + off * 0.05, 0), Vector3(0.06, 0.06, 0.06), xf, [Color("#e8d04a"), Color("#d56fa0"), Color("#f2efe4")][rng.randi() % 3])
				count += 1
		s += rng.randf_range(3.0, 6.0)
		# Kept short: a piece is hidden by the distance to its middle, so a long one vanished while the car was beside its end.
		if s > piece_start + 90.0 and not b.v.is_empty():
			piece_start = s
			var mi := MeshInstance3D.new()
			mi.mesh = b.mesh()
			mi.material_override = stage.paper_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 120.0
			stage.add_child(mi)
			b = PaperKit.Builder.new(505 + count)
	var last := MeshInstance3D.new()
	last.mesh = b.mesh()
	last.material_override = stage.paper_mat
	last.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	last.visibility_range_end = 120.0
	stage.add_child(last)


## Reflector posts close to the road edge, alternating sides every ~20 m: nearby fast-moving objects are what
## makes speed readable. (Circuits already have walls.)
func _make_markers() -> void:
	if stage.track.rx:
		return
	var b := PaperKit.Builder.new(77)
	var cream := Color("#efe8d6")
	var red := Color("#c8553d")
	var side := 1.0
	var s := stage.track.start_s + 14.0
	var count := 0
	while s < stage.track.finish_s - 10.0:
		var i := stage.track.index_at(s)
		if stage.track.barriers_at(s, side).is_empty() and stage.track.bridge_at(s, 10).is_empty() and not stage.track.on_stacked_span(s):
			var p: Vector2 = stage.track.pts[i] + stage.track.nrm[i] * side * (stage.track.road_half_width(s) + 1.1)
			var y := (stage.track.terrain.height(p) if stage.track.terrain else stage.track.elev[i]) + 0.0
			var xf := Transform3D(Basis(Vector3.UP, stage.track.heading_at(i)), Vector3(p.x, y, p.y))
			b.box(Vector3(0, 0.45, 0), Vector3(0.11, 0.9, 0.11), xf, cream)
			b.box(Vector3(0, 0.78, 0), Vector3(0.12, 0.16, 0.12), xf, red)
			b.box(Vector3(0, 0.9, 0), Vector3(0.09, 0.03, 0.09), xf, Color("#2b2b2e"))
			count += 1
			if count % 10 == 0:   # about 200 m of road: longer runs vanished while the car was beside their ends
				var mi := MeshInstance3D.new()
				mi.mesh = b.mesh()
				mi.material_override = stage.paper_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 200.0
				stage.add_child(mi)
				b = PaperKit.Builder.new(77 + count)
		side = -side
		s += 20.0
	var last := MeshInstance3D.new()
	last.mesh = b.mesh()
	last.material_override = stage.paper_mat
	last.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	last.visibility_range_end = 200.0
	stage.add_child(last)


## Slides a station out of the stacked crossing (both its roads, with a margin) so arches and banners never stand under or inside the bridge.
func _clear_of_crossing(s: float, margin := 14.0) -> float:
	if stage.track.stacked_crossing.is_empty():
		return s
	var half: float = float(stage.track.stacked_crossing.half) + margin
	for key in ["lower", "upper"]:
		var c: float = stage.track.stacked_crossing[key]
		if absf(s - c) < half:
			return c + (half if s >= c else -half)
	return s


func _make_gantries() -> void:
	if stage.track.rx:
		return   # circuits have their own braced start gantry (RxProps); a second arch would double up
	var timing_lines := [[stage.track.start_s, false]] if stage.track.circuit else [[stage.track.start_s, false], [stage.track.finish_s, true]]
	for pair in timing_lines:
		var s_line: float = pair[0]
		var s: float = _clear_of_crossing(s_line)
		var i := stage.track.index_at(s)
		var p := stage.track.pts[i]
		var mi := MeshInstance3D.new()
		mi.mesh = Pieces.arch(stage.track.road_half_width(s) * 2.0 + 1.4, pair[1])
		mi.material_override = stage.paper_mat
		mi.position = Vector3(p.x, stage.track.elev[i], p.y)
		mi.rotation.y = stage.track.heading_at(i)
		stage.add_child(mi)
		_arch_leg_solids(p, stage.track.nrm[i], stage.track.road_half_width(s) + 0.7, 0.9, "gantry")
		_marshal_post(s, "finish" if pair[1] else "start")
		# Painted line across the road.
		var line := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(stage.track.road_half_width(s) * 2.0, 0.01, 0.5)
		line.mesh = bm
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("#efe3c8")
		lm.roughness = 1.0
		lm.metallic_specular = 0.0
		line.material_override = lm
		var il := stage.track.index_at(s_line)
		line.position = Vector3(stage.track.pts[il].x, stage.track.road_h_i(il) + Stage.ROAD_Y + 0.006, stage.track.pts[il].y)
		line.rotation.y = stage.track.heading_at(il)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(line)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(stage.def.seed) + i
		for row in 3:
			var approach := s + (row+1)*6.0 * (-1.0 if pair[1] else 1.0)
			var j := stage.track.index_at(approach)
			for side: float in [-1,1]:
				var xy := stage.track.pts[j] + stage.track.nrm[j]*side*(stage.track.width*0.5+1.4)
				if not stage.track.terrain.supports_prop(xy, 1.0):
					continue
				var flag := MeshInstance3D.new()
				flag.mesh = Pieces.feather_flag(rng).mesh
				flag.material_override = stage.paper_mat
				flag.position = Vector3(xy.x, stage.track.terrain.height(xy), xy.y)
				flag.rotation.y = stage.track.heading_at(j) + PI
				stage.add_child(flag)
		var j := stage.track.index_at(_clear_of_crossing(s + (-30 if pair[1] else 30)))
		var portal := MeshInstance3D.new()
		portal.mesh = Pieces.split_gantry(stage.track.width+4.0)
		portal.position = Vector3(stage.track.pts[j].x,stage.track.road_h_i(j),stage.track.pts[j].y)
		portal.rotation.y = stage.track.heading_at(j)
		portal.material_override = stage.paper_mat
		stage.add_child(portal)
		var sponsor := Label3D.new()
		sponsor.text = "Polyform Studio" if pair[1] else "Paper Rally"
		sponsor.font_size = 64
		sponsor.pixel_size = 0.011
		sponsor.position = Vector3(0,4.5,-0.18)
		sponsor.rotation.y = PI
		portal.add_child(sponsor)
	# Intermediate split banners on clear sections of the organised road rallies.
	if stage.def["loc_id"] in ["meadow", "harbour", "alpine", "autumn"]:
		for fraction: float in [0.34, 0.69]:
			var split := stage.track.length * fraction
			for attempt in 16:
				var idx := stage.track.index_at(split)
				var at := stage.track.pts[idx]
				if stage.track.bridge_at(split, 20).is_empty() and _clear_of_crossing(split, 8.0) == split and not stage.track.overlaps_water(at, stage.track.width) and absf(stage.track.heights[idx]) < 0.1 and stage.track.feature_at(split, "chicane", 20).is_empty():
					var gantry := MeshInstance3D.new()
					gantry.mesh = Pieces.split_gantry(stage.track.width + 4.0)
					gantry.material_override = stage.paper_mat
					gantry.position = Vector3(at.x, stage.track.road_h_i(idx), at.y)
					gantry.rotation.y = stage.track.heading_at(idx)
					stage.add_child(gantry)
					var sign_text := Label3D.new()
					sign_text.text = "SPLIT  1" if fraction < 0.5 else "SPLIT  2"
					sign_text.font_size = 64
					sign_text.pixel_size = 0.011
					sign_text.modulate = PaperKit.CREAM
					sign_text.outline_size = 0
					sign_text.position = Vector3(0, 4.5, -0.18)
					sign_text.rotation.y = PI
					gantry.add_child(sign_text)
					_marshal_post(split,"split")
					break
				split += 10.0


## Parc fermé layout: the lot covers the last stretch of road past the flying finish.
const PARC_BACK := 16.0          # lot centre, metres before the road's end
const PARC_LATS := [-10.0, 10.0, -5.0, 5.0]


## Centre of the parc fermé lot.
func parc_center() -> Vector2:
	return stage.track.point_at(stage.track.length - PARC_BACK)


## Parking bay k (in order of arrival): [stop distance along the road, lateral offset].
static func parc_bay(length: float, k: int) -> Array:
	return [length - 8.0 - (k / 4) * 7.0, PARC_LATS[k % 4]]


## Parc fermé: a flat gravel lot where the road ends, with marked parking bays, service gazebos and
## vans, a PARC FERMÉ gantry, and spectators behind tape.
func _make_parc_ferme() -> void:
	var c := parc_center()
	var i := stage.track.index_at(stage.track.length - PARC_BACK)
	var hd := stage.track.heading_at(i)
	var y := stage.track.road_h_i(i)
	var root := Node3D.new()
	root.position = Vector3(c.x, y, c.y)
	root.rotation.y = hd
	stage.add_child(root)
	var b := PaperKit.Builder.new(int(stage.def["seed"]))
	var lay := Basis(Vector3.RIGHT, -PI * 0.5)
	var gravel: Color = Color(stage.def["pal"]["road"]).lightened(0.12)
	# Gravel lot (local +z = direction of travel).
	b.card(PaperKit.rrect(34.0, 36.0, 2.0, 0, -18.0), Transform3D(lay, Vector3(0, Stage.ROAD_Y - 0.02, 0)), gravel, {"thick": 0.06, "edge": 0.08, "lip": 0.1})
	# Bay lines for two rows of four.
	for row in 2:
		var zc := 8.0 - row * 7.0
		for lx in [-12.5, -7.5, -2.5, 2.5, 7.5, 12.5]:
			b.box(Vector3(lx, Stage.ROAD_Y + 0.05, zc), Vector3(0.16, 0.02, 5.2), Transform3D(), PaperKit.CREAM)
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(side * 7.5, Stage.ROAD_Y + 0.05, zc + 2.6), Vector3(10.0, 0.02, 0.16), Transform3D(), PaperKit.CREAM)
	# Service gazebos past the end of the road, each with a van and a tyre stack.
	var cols := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a")]
	for k in 4:
		var gx := -13.5 + k * 9.0
		var gz := 22.0
		for px in [-1.4, 1.4]:
			for pz in [-1.4, 1.4]:
				b.box(Vector3(gx + px, 1.25, gz + pz), Vector3(0.08, 2.5, 0.08), Transform3D(), Color("#d8d4cc"))
		var cc: Color = cols[k]
		b.slab(Vector3(gx - 1.7, 2.5, gz - 1.7), Vector3(gx + 1.7, 2.5, gz - 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc)
		b.slab(Vector3(gx + 1.7, 2.5, gz + 1.7), Vector3(gx - 1.7, 2.5, gz + 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc.darkened(0.12))
		b.slab(Vector3(gx + 1.7, 2.5, gz - 1.7), Vector3(gx + 1.7, 2.5, gz + 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc.lightened(0.1))
		b.slab(Vector3(gx - 1.7, 2.5, gz + 1.7), Vector3(gx - 1.7, 2.5, gz - 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc.lightened(0.05))
		b.box(Vector3(gx - 0.6, 0.45, gz), Vector3(1.6, 0.9, 0.7), Transform3D(), Color("#8a6a48"))
		b.box(Vector3(gx + 0.4, 1.15, gz + 5.2), Vector3(2.1, 2.3, 4.8), Transform3D(), PaperKit.CREAM, Color("#d8d4cc"))
		b.box(Vector3(gx + 0.4, 1.0, gz + 2.79), Vector3(2.12, 0.35, 0.02), Transform3D(), cc)
		for t in 3:
			b.box(Vector3(gx + 1.2, 0.15 + t * 0.3, gz - 0.9), Vector3(0.7, 0.28, 0.7), Transform3D(), Color("#2b2420"))
	# Tape lines down both sides with spectators behind them.
	for side: float in [-1.0, 1.0]:
		for z in range(-16, 18, 4):
			b.box(Vector3(side * 16.5, 0.5, z), Vector3(0.06, 1.0, 0.06), Transform3D(), Color("#d8d4cc"))
		b.box(Vector3(side * 16.5, 0.9, 0.0), Vector3(0.02, 0.08, 32.0), Transform3D(), Color("#e8b04a"))
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	root.add_child(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def["seed"]) + 77
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var crowd: Dictionary = Pieces.spectators(stage.def["pal"], rng)
			var smi := MeshInstance3D.new()
			smi.mesh = crowd["mesh"]
			smi.material_override = stage.paper_mat
			smi.position = Vector3(side * (18.0 + rng.randf() * 1.0), 0.0, -12.0 + k * 6.5 + rng.randf() * 1.5)
			smi.rotation.y = -side * PI * 0.5
			root.add_child(smi)
			stage._crowd.append([smi, smi.position.y, rng.randf() * TAU, false])
	# PARC FERMÉ gantry over the entrance, lettered on both faces.
	var gate := MeshInstance3D.new()
	gate.mesh = Pieces.arch(stage.track.width + 3.0, false)
	gate.material_override = stage.paper_mat
	gate.position = Vector3(0, 0, -17.0)
	root.add_child(gate)
	for face in [0, 1]:
		var l := Label3D.new()
		l.text = "PARC FERMÉ"
		l.font = PaperTheme.font()
		l.font_size = 96
		l.pixel_size = 0.01
		l.modulate = Color("#2b2b2b")
		l.outline_size = 0
		l.shaded = true
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.position = Vector3(0, 5.15, -17.0 + (0.09 if face == 1 else -0.09))
		l.rotation.y = 0.0 if face == 1 else PI
		root.add_child(l)
	parc_root = root


var parc_root: Node3D


func _marshal_post(s: float, role: String) -> void:
	var i := stage.track.index_at(s)
	var preferred := -1.0 if role == "finish" else 1.0
	var side := preferred
	var xy := Vector2.ZERO
	var supported := false
	var stations := PackedFloat32Array([0.0])
	for distance in range(4, 49, 4):
		stations.append(-distance)
		stations.append(distance)
	for offset in stations:
		i = stage.track.index_at(clampf(s + offset, 0.0, stage.track.dist[-1]))
		for setback: float in [4.2, 2.8, 6.5, 9.0, 12.0]:
			for bank: float in [preferred, -preferred]:
				xy = stage.track.pts[i] + stage.track.nrm[i] * bank * (stage.track.width * 0.5 + setback)
				if stage.track.terrain.supports_prop(xy, 2.0) and not stage.track.overlaps_water(xy, 2.0):
					side = bank
					supported = true
					break
			if supported:
				break
		if supported:
			break
	if not supported:
		return
	var b := PaperKit.Builder.new(i)
	var frame := Transform3D.IDENTITY
	var cover := Vector3(side*1.0,0.48,0)
	var steel := Color("#505c61")
	b.box(cover,Vector3(0.4,0.96,3.1),frame,Color("#a99c83"))
	var tripod := Vector3(side*0.42,1.28,-0.8)
	for k in 3:
		var dir := Vector2.from_angle(k*TAU/3)
		stage._structural_member(b,tripod,Vector3(tripod.x+dir.x*0.4,0,tripod.z+dir.y*0.4),0.055,0.055,steel)
	b.box(tripod+Vector3.UP*0.12,Vector3(0.31,0.27,0.33),frame,steel)
	for coil in 3:
		var xf := Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3(0.84,0.06+coil*0.06,-1.1))
		b.card(PaperKit.circle(0.27,0,0,12),xf,steel,{"thick":0.035})
		b.card(PaperKit.circle(0.17,0,0,12),xf.translated_local(Vector3.BACK*0.025),StageBridges.STONE_DARK,{"thick":0.015})
	for k in 3:
		b.box(Vector3(0.85,0.37,0.55+k*0.14),Vector3(0.68,0.09,0.12),frame,PaperKit.CREAM if k%2 else Color("#bf6b49"))
	var person := Vector3(0,0,0.32)
	var skin: Color = Pieces.SKIN[i % Pieces.SKIN.size()]
	var fig := PropLib.tint_map("marshal_" + ("start" if role == "start" else ("finish" if role == "finish" else "stand")), {Color("#ff8000"): skin})
	if fig != null:
		b.add_mesh(fig, Transform3D(Basis(), person))
	else:
		for leg: float in [-0.12,0.12]:
			b.box(person+Vector3(leg,0.39,0),Vector3(0.15,0.76,0.21),frame,steel)
		b.box(person+Vector3.UP*1.06,Vector3(0.49,0.64,0.28),frame,Color("#d58344"))
		b.box(person+Vector3.UP*1.03,Vector3(0.51,0.08,0.29),frame,PaperKit.CREAM)
		b.box(person+Vector3.UP*1.54,Vector3(0.27,0.32,0.24),frame,Color("#ae8369"))
		b.box(person+Vector3.UP*1.71,Vector3(0.31,0.10,0.31),frame,steel)
		var hand := person+Vector3(-0.39,1.6 if role=="start" else 1.08,0.21)
		stage._structural_member(b,person+Vector3(-0.22,1.30,0),hand,0.14,0.14,Color("#b47244"))
		stage._structural_member(b,person+Vector3(0.22,1.30,0),person+Vector3(0.16,1.04,0.23),0.13,0.13,Color("#b47244"))
		if role == "start":
			b.box(hand+Vector3.UP*0.2,Vector3(0.038,0.48,0.038),frame,steel)
			b.box(hand+Vector3(0.13,0.4,0),Vector3(0.26,0.21,0.035),frame,Color("#72935a"))
		elif role == "finish":
			b.box(hand,Vector3(0.32,0.08,0.38),frame,PaperKit.CREAM)
		else:
			b.box(hand,Vector3(0.09,0.23,0.1),frame,steel)
	var mi := MeshInstance3D.new()
	mi.name = "Marshal_"+role
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.position = Vector3(xy.x,stage.track.terrain.height(xy),xy.y)
	mi.rotation.y = stage.track.heading_at(i)
	mi.visibility_range_end = 135
	stage.add_child(mi)
	stage._hinge(mi, xy, stage.track.nrm[i] * side, 0.35)
	stage.scenery.fixed_supports.append(Vector3(xy.x,xy.y,1.55))


## Route-based rock forms reinforce the three printed terrain sections.
func _make_gorge_outcrops() -> void:
	if stage.def.loc_id != "gorge":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def.seed) + 83
	for chapter in 3:
		for cluster in 3:
			var fraction := (float(chapter) + 0.30 + 0.22 * cluster) / 3.0
			var i := stage.track.index_at(stage.track.finish_s * fraction)
			var b := PaperKit.Builder.new(i)
			var base := stage.track.pts[i]
			for sign_v: float in [1.0, -1.0]:
				for slab in 8:
					var at := base + stage.track.nrm[i] * sign_v * rng.randf_range(11.0, 24.0) + stage.track.tang[i] * rng.randf_range(-14, 14)
					if stage.track.clearance(at) < 9.5 or stage.track.overlaps_water(at, 2.8):
						continue
					var y := stage.track.terrain.height(at)
					var width := rng.randf_range(1.1, 2.8)
					var height := rng.randf_range(1.5, 3.4) if chapter == 1 else rng.randf_range(0.35, 1.65)
					if height > 1.1:
						stage.scenery.fixed_supports.append(Vector3(at.x, at.y, width * 0.54))
					var ink := [Color("#ae8968"), Color("#55515f"), Color("#d5c4aa")][chapter] as Color
					var lean := rng.randf_range(-0.30, 0.30)
					var tilt := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.FORWARD, lean)
					var origin := Vector3(at.x-base.x, y + height*0.29, at.y-base.y)
					b.box(Vector3.ZERO, Vector3(width, height, 0.65 if chapter == 1 else width * 0.62), Transform3D(tilt, origin), ink.lightened(rng.randf_range(-0.12, 0.08)))
					if chapter == 2:
						b.box(Vector3.UP * height * 0.29, Vector3(width * 0.95, 0.12, width * 0.66), Transform3D(tilt, origin), Color("#efe0c7"))
			var outcrop := MeshInstance3D.new()
			outcrop.mesh = b.mesh()
			outcrop.material_override = stage.paper_mat
			outcrop.position = Vector3(base.x, 0, base.y)
			outcrop.visibility_range_end = 190.0
			stage.add_child(outcrop)


func _make_circuit_stands() -> void:
	if stage.def.get("rx", {}).get("stadium", false):
		return
	var b := PaperKit.Builder.new(47)
	for station: float in [16.0, 47.0]:
		var i := stage.track.index_at(station)
		# Stands go on the left verge, unless the Joker lane runs along that side there (reversed circuits): then on the right.
		var sd := -1.0
		if not stage.track.joker.is_empty() and float(stage.track.joker.side) < 0.0 and station > float(stage.track.joker.s0) - 40.0 and station < float(stage.track.joker.s1) + 40.0:
			sd = 1.0
		var p := stage.track.pts[i] + stage.track.nrm[i] * sd * (stage.track.width * 0.5 + 8.0)
		var xf := Transform3D(Basis(Vector3.UP, stage.track.heading_at(i) + sd * PI * 0.5),
			Vector3(p.x, stage.track.terrain.height(p) - 0.35, p.y))
		var stand_basis := (xf.basis * Basis(Vector3.UP, PI)) * Basis.from_scale(Vector3.ONE * 0.96)
		var stand_xf := Transform3D(stand_basis, xf * Vector3(0.0, 0.0, 2.25))
		if PropLib.place(stage, "grandstand", stand_xf, stage.paper_mat) != null:
			continue
		var frame := Color("#736456")
		b.box(Vector3(0, 0.45, 0), Vector3(24.0, 1.8, 6.8), xf, frame)
		for tier in 5:
			var h := 1.42 + tier * 0.45
			b.box(Vector3(0, h - 0.6, 2.35 - tier * 1.08), Vector3(23.5, 1.2, 1.15), xf, Color("#b49d7e"))
			for seat in 31:
				if absi(seat-15)<=1 or (tier * 13 + seat * 7) % 9 < 3:
					continue
				var col: Color = [Color("#c8553d"), Color("#2f8a8a"), Color("#e8b04a"), Color("#526d9d")][(tier + seat) % 4]
				var at := Vector3((seat - 15) * 0.71, h + 0.32, 2.35 - tier * 1.08)
				b.box(at, Vector3(0.28, 0.54, 0.26), xf, col)
				b.box(at + Vector3.UP * 0.35, Vector3(0.18, 0.18, 0.19), xf, Color("#d7ab82"))
			b.box(Vector3(0,h+.025,2.78-tier*1.08),Vector3(1.58,.05,.10),xf,Color("#d5a752"))
		for flank: float in [-1,1]:
			for post in 5:
				var foot := Vector3(flank*.93,1.42+post*.45,2.35-post*1.08)
				b.box(foot+Vector3.UP*.48,Vector3(.064,.96,.064),xf,frame)
			stage._structural_member(b,xf*Vector3(flank*.93,2.38,2.35),xf*Vector3(flank*.93,4.18,-1.97),.064,.064,frame)
		for x: float in [-11.5, 0.0, 11.5]:
			b.box(Vector3(x, 2.65, -2.8), Vector3(0.21, 6.0, 0.24), xf, frame)
		b.box(Vector3(0, 5.64, -0.38), Vector3(24.8, 0.20, 6.3), xf, Color("#a64b37"))
		b.box(Vector3(0, 5.43, 2.7), Vector3(24.8, 0.35, 0.19), xf, Color("#e6c68e"))
	var fallback := b.mesh()
	if fallback.get_surface_count() == 0:
		return
	var stand := MeshInstance3D.new()
	stand.mesh = fallback
	stand.material_override = stage.paper_mat
	stage.add_child(stand)
	stage._crowd.append([stand, 1.0, randf() * TAU, true])


## A pier or cross beam must never pass through another stretch of road: where a raised road crosses over a lower one
## (a corkscrew's turns, the lap's exit over its entry) the deck is left to span the gap.
func _pier_blocked(s: float, left: Vector2, right: Vector2, deck_c: float) -> bool:
	var n := stage.track.pts.size()
	for j in range(0, n, 2):
		if absf(stage.track.dist[j] - s) < 40.0:
			continue   # the same road
		var reach := stage.track.road_half_width(stage.track.dist[j]) + 1.8
		var hj := stage.track.road_h_i(j)
		if hj > deck_c - 0.8 or hj < stage.track.terrain.height(stage.track.pts[j]) - 1.0:
			continue
		for q: Vector2 in [left, right, (left + right) * 0.5]:
			if stage.track.pts[j].distance_to(q) < reach:
				return true
	return false


## Rallycross: concrete piers and a cross beam under any stretch of road that stands clear of the ground,
## so no deck or ramp appears to float.
func _rx_supports() -> void:
	var b := PaperKit.Builder.new(4242)
	var concrete := Color("#a9a49a")
	var count := 0
	var s := 8.0
	while s < stage.track.length - 8.0:
		if not stage.track.on_stacked_span(s, 2.0):
			var i := stage.track.index_at(s)
			var hw := stage.track.road_half_width(s)
			var deck_c := stage.track.road_h_i(i)
			var floor_c := stage.track.terrain.height(stage.track.pts[i])
			if deck_c - floor_c > 1.8:
				var left := stage.track.pts[i] - stage.track.nrm[i] * (hw - 1.4)
				var right := stage.track.pts[i] + stage.track.nrm[i] * (hw - 1.4)
				if _pier_blocked(s, left, right, deck_c):
					s += 12.0
					continue
				for q: Vector2 in [left, right]:
					var lat := (q - stage.track.pts[i]).dot(stage.track.nrm[i])
					var top := deck_c + lat * stage.track.bank_slope(i) - 0.5
					var bottom := minf(stage.track.terrain.height(q), top - 0.5) - 0.3
					stage._structural_member(b, Vector3(q.x, bottom, q.y), Vector3(q.x, top, q.y), 1.1, 1.1, concrete)
				# The cross beam follows the road's tilt: a level beam under a banked deck pokes up through the low side.
				var tilt := stage.track.bank_slope(i) * (hw - 1.4)
				stage._structural_member(b, Vector3(left.x, deck_c - tilt - 0.9, left.y), Vector3(right.x, deck_c + tilt - 0.9, right.y), 0.8, 0.8, concrete)
				count += 1
		s += 12.0
	if count == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "RxSupports"
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	stage.add_child(mi)
