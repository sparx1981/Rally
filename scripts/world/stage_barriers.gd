class_name StageBarriers
extends RefCounted
## Everything that lines the road and can be hit: armco, tyre and straw walls, stone walls, rail fences and sponsor boards.

var stage: Stage
var debug_board: Array = []
var _bar_meshes := {}


func _init(for_stage: Stage) -> void:
	stage = for_stage


## A Blender barrier section (assets/props), optionally with its #ff00ff stripe repainted; null when the glb is unavailable.
func _bar_mesh(prop: String, paint := Color(0, 0, 0, 0)) -> ArrayMesh:
	var key := prop + paint.to_html()
	if not _bar_meshes.has(key):
		_bar_meshes[key] = PropLib.tinted(prop, paint) if paint.a > 0.0 else PropLib.mesh(prop)
	return _bar_meshes[key]


## Lay a section of length L (along local x, road side at -z) between two wall points, stretched to fit.
func _bar_xf(p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, length: float) -> Transform3D:
	var along := Vector3(p1.x - p0.x, y1 - y0, p1.y - p0.y)
	var seg_len := along.length()
	if seg_len < 0.05:
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	along /= seg_len
	var zdir := along.cross(Vector3.UP).normalized()
	if zdir.dot(Vector3(out.x, 0.0, out.y)) < 0.0:
		along = -along
		zdir = -zdir
	var ydir := zdir.cross(along).normalized()
	return Transform3D(Basis(along * (seg_len / length), ydir, zdir), Vector3((p0.x + p1.x) * 0.5, (y0 + y1) * 0.5, (p0.y + p1.y) * 0.5))


## Fill shallow cuts beneath the wall's footprint, including mid-segment dips between terrain cells.
func _barrier_footing(b: PaperKit.Builder, a: Vector2, z: Vector2, ya: float, yz: float, out: Vector2, width: float) -> void:
	var shade := PaperKit.lin(Color(stage.def.pal.ground).darkened(0.13))
	for side: float in [-1.0, 1.0]:
		var offset := out * width * side * 0.86
		var n := Vector3(out.x * side, 0.0, out.y * side)
		for j in 4:
			var u := j * 0.25
			var v := u + 0.25
			var p0 := a.lerp(z, u) + offset
			var p1 := a.lerp(z, v) + offset
			var h0 := lerpf(ya, yz, u) + 0.09
			var h1 := lerpf(ya, yz, v) + 0.09
			var low0 := minf(h0, stage.track.terrain.height(p0) - 0.08)
			var low1 := minf(h1, stage.track.terrain.height(p1) - 0.08)
			if maxf(h0 - low0, h1 - low1) < 0.105:
				continue
			# Footings only fill shallow cuts; a deck standing on piers must not get a curtain down to the floor.
			if minf(h0 - low0, h1 - low1) > 2.5:
				continue
			if side > 0. and maxf(h0-low0,h1-low1) > .16:
				var across := Vector3(offset.x,0,offset.y)*2.
				var top0 := Vector3(p0.x,h0,p0.y)
				var top1 := Vector3(p1.x,h1,p1.y)
				b.quad(top0,top1,top1-across,top0-across,Vector3.UP,shade)
			b.quad(Vector3(p0.x, low0, p0.y), Vector3(p1.x, low1, p1.y),
				Vector3(p1.x, h1, p1.y), Vector3(p0.x, h0, p0.y), n, shade)


## Armco (galvanised paper strip with a pressed groove on stubby posts) and post-and-rail fences.
func _make_barriers() -> void:
	var shadow_b := PaperKit.Builder.new(5)
	var board_b := PaperKit.Builder.new(6)
	var board_count := 0
	var next_board := 0.0
	for bar in stage.track.barriers:
		next_board = float(bar["s0"]) + 14.0
		var s0: float = bar["s0"]
		var s1: float = bar["s1"]
		var side: float = bar["side"]
		if bar["kind"] in ["parapet", "tunnel"]:
			continue   # drawn with its bridge
		var kind: String = bar["kind"]
		var armco: bool = kind == "armco"
		var fence_style := posmod(int(s0 * 0.37 + float(side) * 3.0), 6)   # 0 split rail, 1 pickets, 2 woven wattle, 3 round-log rails, 4 nailed planks, 5 wire (Blender)
		if fence_style == 5 and _bar_mesh("wire_fence_seg") == null:
			fence_style = 1
		var fragile: bool = kind == "fence" and fence_style != 5 and not bar.has("join_s")
		if fragile:
			bar.panels = []
		var next_gate := s0 + 40.0 + fmod(s0 * 1.3, 50.0)
		var s := s0
		while s < s1:
			var in_helix := not stage.track.helix.is_empty() and s >= float(stage.track.helix.s0) - 30.0 and s <= float(stage.track.helix.s1) + 30.0
			var s_end := minf(s + (20.0 if in_helix else 60.0), s1)   # a corkscrew's rails come in short pieces so a turn's rail can hide with its road
			var b := PaperKit.Builder.new(int(s))
			var armco_mesh: ArrayMesh = _bar_mesh("armco_seg") if armco else null
			var wire_mesh: ArrayMesh = _bar_mesh("wire_fence_seg") if kind == "fence" and fence_style == 5 else null
			var step := 2.0 if not (kind in ["tyre", "jersey", "island", "hedge"]) else 3.0
			if armco_mesh != null or wire_mesh != null:
				step = 4.0
			var hedge_st: SurfaceTool = null
			var hedge_mesh: Mesh = PropLib.mesh("hedge_seg") if kind == "hedge" else null
			if hedge_mesh != null:
				hedge_st = SurfaceTool.new()
				hedge_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var spans := []
			var k := s
			var post_every := 4.0 if armco else 3.0
			var next_post := k
			while k < s_end:
				var first_vertex := b.v.size()
				var sign_node: Node3D
				var k2 := minf(k + step, s_end)
				if kind in ["tyre", "jersey", "island", "hay"] and stage.track.on_stacked_span((k + k2) * 0.5):
					# The truss rails form the visible barrier along the upper deck.
					k = k2
					continue
				var i0 := stage.track.index_at(k)
				var i1 := stage.track.index_at(k2)
				# Rallycross walls are solid blocks: the collision line is their road-side face, so the block stands behind it.
				var thick: float = {"tyre": 0.5, "jersey": 0.3, "island": 0.5, "hay": 0.55}.get(kind, 0.0)
				var lat0 := side * (stage.track.barrier_wall(bar, k) + thick)
				var lat1 := side * (stage.track.barrier_wall(bar, k2) + thick)
				var p0 := stage.track.edge_point(k, lat0)
				var p1 := stage.track.edge_point(k2, lat1)
				if bar.has("join_s"):
					if is_equal_approx(k,bar.join_s):
						p0 = bar.join_point
					if is_equal_approx(k2,bar.join_s):
						p1 = bar.join_point
				var y0 := stage.track.surface_height(p0, k, lat0) - 0.065
				var y1 := stage.track.surface_height(p1, k2, lat1) - 0.065
				if bar.has("join_s"):
					y0 = lerpf(stage.track.road_h(k),y0,smoothstep(0.,5.,absf(k-bar.join_s)))
					y1 = lerpf(stage.track.road_h(k2),y1,smoothstep(0.,5.,absf(k2-bar.join_s)))
				if armco:
					# Armco protects the road edge, including beside excavated drops.
					y0 = maxf(y0, stage.track.road_h(k) + lat0 * stage.track.bank_at(k) - 0.065)
					y1 = maxf(y1, stage.track.road_h(k2) + lat1 * stage.track.bank_at(k2) - 0.065)
				# Seat the supports on actual terrain, including the downhill side
				# of the shoulder. Never fill an underpass with a foundation.
				if kind in ["armco","wall","fence","hedge"] and not stage.track.on_stacked_span((k+k2)*.5) and stage.track.bridge_at((k+k2)*.5,0.).is_empty():
					var footing_width := .32 if kind in ["wall","hedge"] else .13
					var out := stage.track.nrm[i0]*side
					var shift := out*.45 if hedge_st != null else Vector2.ZERO
					_barrier_footing(b,p0+shift,p1+shift,y0,y1,out,footing_width)
				if kind == "hedge":
					var along3 := Vector3(p1.x - p0.x, y1 - y0, p1.y - p0.y)
					var seg_len := along3.length()
					if hedge_st != null and seg_len > 0.1:
						along3 = along3 / seg_len
						var out2 := stage.track.nrm[i0] * side
						var hc := (p0 + p1) * 0.5 + out2 * 0.45
						var hb := Basis(along3 * (seg_len / 3.0), Vector3.UP, along3.cross(Vector3.UP).normalized())
						hedge_st.append_from(hedge_mesh, 0, Transform3D(hb, Vector3(hc.x, (y0 + y1) * 0.5 + 0.08, hc.y)))
					else:
						_rail_fence(b, p0, p1, y0, y1, stage.track.nrm[i0] * side, k, fence_style, k >= next_post, false)
				elif kind == "wall":
					var stoop_here := k >= next_gate and k - s0 > 10.0 and s1 - k > 10.0
					if stoop_here:
						next_gate = k + 110.0 + fmod(k * 2.3, 50.0)
					_stone_wall(b, p0, p1, y0, y1, stage.track.nrm[i0] * side, k, stoop_here)
				elif kind in ["tyre", "jersey", "island", "hay"]:
					_rx_wall(b, kind, p0, p1, y0, y1, stage.track.nrm[i0] * side, int(k / step))
					# Upper-deck walls sit on the bridge. A terrain footing here becomes a solid curtain across the underpass.
					if not stage.track.on_stacked_span(k) and not stage.track.on_stacked_span(k2):
						_barrier_footing(b, p0, p1, y0, y1, stage.track.nrm[i0] * side, thick)
					# Soft contact shadow on the road in front of the wall.
					var toward := -stage.track.nrm[i0] * side
					var toward1 := -stage.track.nrm[i1] * side
					var w_in := 0.35
					var w_out := 2.0 if kind != "hay" else 1.4
					var dark := Color(0.08, 0.06, 0.09, 0.62)
					var clear := Color(0.08, 0.06, 0.09, 0.0)
					var lift := 0.06
					shadow_b.quad4(
						Vector3(p0.x + toward.x * w_in, y0 + 0.1 + lift, p0.y + toward.y * w_in),
						Vector3(p1.x + toward1.x * w_in, y1 + 0.1 + lift, p1.y + toward1.y * w_in),
						Vector3(p1.x + toward1.x * w_out, y1 + 0.1 + lift, p1.y + toward1.y * w_out),
						Vector3(p0.x + toward.x * w_out, y0 + 0.1 + lift, p0.y + toward.y * w_out),
						Vector3.UP, dark, dark, clear, clear)
					# Sponsor boards on long straight runs.
					if kind in ["tyre", "jersey"] and k >= next_board and board_count < 70:
						var ahead := stage.track.index_at(minf(k + 12.0, s1))
						var behind := stage.track.index_at(maxf(k - 12.0, s0))
						if absf(wrapf(stage.track.heading_at(ahead) - stage.track.heading_at(behind), -PI, PI)) < 0.05 and s1 - s0 > 60.0:
							var sp: Array = Pieces.SPONSORS[(board_count + int(side) + 3) % Pieces.SPONSORS.size()]
							var mid := (p0 + p1) * 0.5
							var face := 0.5 if kind == "tyre" else 0.36
							var bc := Vector3(mid.x + toward.x * (face + 0.04), (y0 + y1) * 0.5 + (0.55 if kind == "tyre" else 0.5), mid.y + toward.y * (face + 0.04))
							_sponsor_board(board_b, bc, Vector2(toward.x, toward.y), sp, 0.72 if kind == "tyre" else 0.6)
							board_count += 1
							next_board = k + 30.0
				elif armco and armco_mesh != null:
					b.add_mesh(armco_mesh, _bar_xf(p0, p1, y0, y1, stage.track.nrm[i0] * side, 4.0))
					if in_helix:
						# A poured kerb under the rail on a raised turn: the rail sits on the deck edge instead of hovering over it.
						stage._structural_member(b, Vector3(p0.x, y0 + 0.12, p0.y), Vector3(p1.x, y1 + 0.12, p1.y), 0.5, 0.58, Color("#b3ad9f"))
				elif armco:
					RxProps.guardrail(b,p0,p1,y0,y1,-stage.track.nrm[i0]*side,-stage.track.nrm[i1]*side,k>=next_post)
				elif wire_mesh != null:
					b.add_mesh(wire_mesh, _bar_xf(p0, p1, y0, y1, stage.track.nrm[i0] * side, 4.0))
				else:
					var gate_here := k >= next_gate and k - s0 > 12.0 and s1 - k > 12.0
					if gate_here:
						next_gate = k + 150.0 + fmod(k * 1.7, 60.0)
					_rail_fence(b, p0, p1, y0, y1, stage.track.nrm[i0] * side, k, fence_style, k >= next_post, gate_here)
				if kind in ["armco", "fence"] and k >= next_board and board_count < 70 and s1 - s0 > 80.0:
					var ahead2 := stage.track.index_at(minf(k + 12.0, s1))
					var behind2 := stage.track.index_at(maxf(k - 12.0, s0))
					if absf(wrapf(stage.track.heading_at(ahead2) - stage.track.heading_at(behind2), -PI, PI)) < 0.04:
						var sp2: Array = Pieces.SPONSORS[(board_count + int(side) + 1) % Pieces.SPONSORS.size()]
						var mid2 := (p0 + p1) * 0.5
						var tw2 := -stage.track.nrm[i0] * side
						var bc2 := Vector3(mid2.x + tw2.x * 0.16, (y0 + y1) * 0.5 + (0.6 if kind == "armco" else 0.72), mid2.y + tw2.y * 0.16)
						_sponsor_board(b if fragile else board_b, bc2, Vector2(tw2.x, tw2.y), sp2, 0.5 if kind == "armco" else 0.62)
						board_count += 1
						if fragile:
							sign_node = stage.get_child(-1)
						next_board = k + 36.0
				if k >= next_post and (kind == "armco" or kind == "fence"):
					if armco and armco_mesh == null:   # fences draw their own posts
						var ph := 0.85
						var pp := p0 + stage.track.nrm[i0] * side * 0.08
						b.box(Vector3(pp.x, y0 + ph * 0.5 - 0.2, pp.y), Vector3(0.14, ph + 0.4, 0.14), Transform3D(), Color("#6d7174"))
					next_post += post_every
				if fragile:
					spans.append({"first": first_vertex, "end": b.v.size(), "sign": sign_node, "broken": false})
				k = k2
			var mi := MeshInstance3D.new()
			for span: Dictionary in spans:
				span.node = mi
				bar.panels.append(span)
			mi.mesh = hedge_st.commit() if hedge_st != null else b.mesh()
			if hedge_st != null and not b.v.is_empty():
				# The authored hedge and its generated footing use different vertex formats.
				mi.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.mesh().surface_get_arrays(0))
			var on_stack := not stage.track.stacked_crossing.is_empty() and s < float(stage.track.stacked_crossing.upper) + float(stage.track.stacked_crossing.half) + 4.0 and s_end > float(stage.track.stacked_crossing.upper) - float(stage.track.stacked_crossing.half) - 4.0
			mi.material_override = stage.fade_paper_mat() if on_stack else stage.paper_mat
			mi.position = Vector3.ZERO
			# Far fence, rail and wall sections drop out of view: they are thin lines by then.
			if kind in ["armco", "fence", "wall", "hedge"]:
				mi.visibility_range_end = 240.0 + 120.0 * Settings.fx_level()
				mi.visibility_range_end_margin = 20.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			stage.add_child(mi)
			if on_stack:
				stage._stacked_extras.append(mi)
			if in_helix and kind == "armco" and stage.track.on_stacked_span((s + s_end) * 0.5):
				stage._helix_chunks.append(stage._fade_entry(mi, stage.track.road_h((s + s_end) * 0.5), [mi.material_override], true, false))
			s = s_end

	var smi := MeshInstance3D.new()
	smi.mesh = shadow_b.mesh()
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smi.material_override = sm
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(smi)
	var bmi := MeshInstance3D.new()
	bmi.mesh = board_b.mesh()
	bmi.material_override = stage.paper_mat
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(bmi)


## A sponsor board hung on a barrier: a printed card facing the road with its name on it.
func _sponsor_board(b: PaperKit.Builder, centre: Vector3, toward: Vector2, sp: Array, height: float) -> void:
	var n3 := Vector3(toward.x, 0.0, toward.y).normalized()
	if debug_board.is_empty():
		debug_board = [centre, n3]
	var right := Vector3.UP.cross(n3).normalized()
	var art: String = Pieces.SPONSOR_ART.get(sp[0], "")
	var width := height * 4.0 if art != "" else clampf(Pieces.text_width(sp[0], 64) + 0.5, 2.2, 3.6)
	var basis := Basis(right, Vector3.UP, n3)
	var xf := Transform3D(basis, centre)
	b.card(PaperKit.rrect(width, height, 0.04, 0, -height * 0.5), xf, Color("#efe3c8") if art != "" else Color(sp[1]), {"thick": 0.04, "edge": 0.03, "lip": 0.0, "glow": stage.tod > 0})
	if art != "":
		# The sponsor's printed banner artwork (the same print as the roadside A-frames), laid on the card.
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width - 0.06, height - 0.04)
		q.mesh = qm
		q.material_override = Scenery.decal_material("res://assets/sponsors/%s_banner.png" % art)
		q.transform = Transform3D(basis, centre + n3 * 0.047)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visibility_range_end = 150.0
		stage.add_child(q)
		return
	var label := Label3D.new()
	label.text = String(sp[0])
	label.font_size = 64
	label.pixel_size = height * 0.5 / 64.0
	label.modulate = Color(sp[2])
	label.outline_size = 0
	label.double_sided = false
	label.transform = Transform3D(basis, centre + n3 * 0.05)
	stage.add_child(label)


## Rallycross edge walls: belted tyre stacks, FIA concrete with a catch fence, foam blocks, hay.
func _rx_wall(b: PaperKit.Builder, kind: String, p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, n: int) -> void:
	var dir := p1 - p0
	var seg := dir.length()
	if seg < 0.01:
		return
	var along := Vector3(dir.x, y1-y0, dir.y) / seg
	var frame := Transform3D(Basis(Vector3(dir.y,0,-dir.x)/seg, Vector3.UP, along),
			Vector3((p0.x + p1.x) * 0.5, (y0 + y1) * 0.5, (p0.y + p1.y) * 0.5))
	match kind:
		"tyre":
			var red_stack := _bar_mesh("tyre_stack_red")
			var white_stack := _bar_mesh("tyre_stack_white")
			var stacks := maxi(1,roundi(seg/.95))
			for k in stacks:
				var t := (k+.5)/stacks
				var xy := p0.lerp(p1,t)
				var pos := Vector3(xy.x,lerpf(y0,y1,t),xy.y)
				var ink := Color("#b45140") if (n+k)%2==0 else Color("#ccc5b6")
				if red_stack != null and white_stack != null:
					# Blender stacks, belted, stood on the wall line; the strap faces the road.
					b.add_mesh(red_stack if (n + k) % 2 == 0 else white_stack, Transform3D(Basis.looking_at(Vector3(out.x, 0.0, out.y), Vector3.UP), pos))
				else:
					RxProps.tyre_stack(b,pos,ink,Vector3(out.x,0,out.y))
		"jersey":
			var jersey := _bar_mesh("jersey_seg", Color("#c8553d") if n % 2 == 0 else Color("#3f6fa8"))
			if jersey != null:
				b.add_mesh(jersey, _bar_xf(p0, p1, y0, y1, out, 3.0))
			else:
				b.box(Vector3(0, 0.50, 0), Vector3(0.55, 1.0, seg + 0.02), frame, Color("#bfbab0"), Color("#d0cbc0"))
				b.box(Vector3(0, 0.12, 0), Vector3(0.75, 0.24, seg + 0.02), frame, Color("#aaa59b"))
			# Catch fence on posts above the block.
			if n % 2 == 0:
				b.box(Vector3(0, 1.75, 0), Vector3(0.07, 1.5, 0.07), frame, Color("#5a5d62"))
			b.box(Vector3(0, 2.2, 0), Vector3(0.04, 0.5, seg), frame, Color("#8d9298"))
			b.box(Vector3(0, 1.45, 0), Vector3(0.04, 0.5, seg), frame, Color("#8d9298"))
		"island":
			# Interlocking foam blocks, alternating red and white.
			b.box(Vector3(0, 0.55, 0), Vector3(1.0, 1.1, seg + 0.02), frame, Color("#c8553d") if n % 2 == 0 else PaperKit.CREAM)
		"hay":
			b.box(Vector3(0, 0.45, 0), Vector3(1.1, 0.9, seg + 0.02), frame, Color("#d6b45a"), Color("#e6c870"))
			b.box(Vector3(0, 0.45, 0), Vector3(1.12, 0.07, seg + 0.04), frame, Color("#b8963e"))


## Dry-stone wall: a rough grey core, irregular face stones in mixed tones on both faces, and a
## row of upright coping stones along the top (the classic British field wall).
func _stone_wall(b: PaperKit.Builder, p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, seed_s: float, stoop := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_s * 13.0) + 7
	# Dry-stone: mixed greys and honey stone, the odd lichen-green block.
	var tones := [Color("#a39b8c"), Color("#b7ae9c"), Color("#8f887b"), Color("#c3bba8"), Color("#9c9384"), Color("#7f8088"), Color("#b5a47c")]
	var lichen := Color("#8f9a6a")
	var dir := (p1 - p0)
	var seg := dir.length()
	if seg < 0.01:
		return
	var along := Vector3(dir.x, y1 - y0, dir.y) / seg
	var face := Vector3(-dir.y, 0, dir.x) / seg
	if face.dot(Vector3(out.x, 0, out.y)) > 0.0:
		face = -face
	var start := Vector3(p0.x, y0, p0.y)
	var frame := Transform3D(Basis(Vector3(dir.y, 0, -dir.x) / seg, Vector3.UP, along), start)
	b.box(Vector3(0, 0.40, seg * 0.5), Vector3(0.50, 0.86, seg + 0.015), frame, Color("#6f675c"))
	# Five staggered courses of uneven stones; each stands proud of the core by a different amount and the big
	# through-stones are taller, so the face reads as stacked rock rather than a regular brick pattern.
	var y_row := 0.015
	for row in 5:
		var row_h := rng.randf_range(0.15, 0.19)
		var u := 0.0
		while u < seg - 0.04:
			var w := minf(rng.randf_range(0.30, 0.92), seg - u)
			if u == 0.0 and row % 2 == 1:
				w *= 0.5
			var h := row_h * rng.randf_range(0.9, 1.3)
			var chip := minf(w * 0.18, rng.randf_range(0.04, 0.10))
			var col: Color = tones[rng.randi_range(0, tones.size() - 1)]
			if rng.randf() < 0.07:
				col = col.lerp(lichen, 0.6)
			for side: float in [-1.0, 1.0]:
				var n := face * side
				var proud := rng.randf_range(0.255, 0.30)
				var base := start + along * u + Vector3.UP * (y_row + rng.randf_range(-0.012, 0.012)) + n * proud
				var lo := base + along * 0.014
				var hi := base + along * (w - 0.014)
				var a := lo + Vector3.UP * (h - chip)
				var d := hi + Vector3.UP * (h - chip * 0.65)
				var crown_l := a + along * chip + Vector3.UP * chip - n * 0.02
				var crown_r := d - along * chip + Vector3.UP * (chip * 0.65) - n * 0.02
				b.quad(lo + along * chip * 0.4, hi - along * chip * 0.3, d, a, n, PaperKit.lin(col))
				b.quad(a, d, crown_r, crown_l, (n + Vector3.UP * 0.4).normalized(), PaperKit.lin(col.lightened(0.09)))
				# Shadowed gap under every stone, the joint that makes dry-stone read.
				b.quad(lo, hi, hi + Vector3.UP * 0.03, lo + Vector3.UP * 0.03, n, PaperKit.lin(col.darkened(0.42)))
			u += w
		y_row += row_h * 1.05
	# Top: upright "cockscomb" stones on edge in some runs, flat capstones in others.
	var upright := int(seed_s / 40.0) % 2 == 0
	var t := 0.0
	while t < seg - 0.04:
		var w := minf(rng.randf_range(0.18, 0.36) if upright else rng.randf_range(0.26, 0.46), seg - t)
		var cap := frame.translated_local(Vector3(0, y_row + 0.06, t + w * 0.5))
		var col: Color = tones[rng.randi_range(0, tones.size() - 1)]
		if upright:
			cap.basis = cap.basis * Basis(Vector3.FORWARD, rng.randf_range(-0.18, 0.18)) * Basis(Vector3.RIGHT, rng.randf_range(-0.10, 0.10))
			b.box(Vector3(0, rng.randf_range(0.0, 0.05), 0), Vector3(rng.randf_range(0.16, 0.24), rng.randf_range(0.26, 0.42), w * 0.9), cap, col, col.lightened(0.10))
		else:
			cap.basis = cap.basis * Basis(Vector3.FORWARD, rng.randf_range(-0.10, 0.10))
			b.box(Vector3.ZERO, Vector3(0.57, rng.randf_range(0.16, 0.26), w * 0.95), cap, col, col.lightened(0.09))
		t += w
	if stoop:
		# A tall gate stoop: one dressed stone standing proud of the wall end, with its drilled hinge hole.
		var post := frame.translated_local(Vector3(0, 0.80, 0.05))
		post.basis = post.basis * Basis(Vector3.FORWARD, 0.02)
		var pc := Color("#9a9a96")
		b.box(Vector3.ZERO, Vector3(0.34, 1.65, 0.24), post, pc, pc.lightened(0.12))
		b.box(Vector3(0.0, 0.25, 0.0), Vector3(0.36, 0.05, 0.26), post, Color("#8f9a6a"))
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(0, 0.4, 0), Vector3(0.36 if side > 0 else 0.35, 0.07, 0.07), post, Color("#3a3836"))


## Post-and-rail fencing, in five styles: 0 hewn split rail on mortised posts, 1 weathered pickets, 2 woven
## wattle on stakes, 3 round-log rails with a loose diagonal, 4 cartoon nailed planks with a broken section. `post` puts a post at the start of this segment; `gate` swaps the segment for a five-bar gate.
func _rail_fence(b: PaperKit.Builder, p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, seed_s: float, style: int, post: bool, gate: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_s * 17.0) + 3
	var dir := p1 - p0
	var seg := dir.length()
	if seg < 0.01:
		return
	var along := Vector3(dir.x, y1 - y0, dir.y) / seg
	var face := Vector3(-dir.y, 0, dir.x) / seg
	if face.dot(Vector3(out.x, 0, out.y)) > 0.0:
		face = -face   # face = toward the road
	var frame := Transform3D(Basis(Vector3(dir.y, 0, -dir.x) / seg, Vector3.UP, along), Vector3(p0.x, y0, p0.y))
	var woods := [Color("#b08a5c"), Color("#c09a68"), Color("#a07c52"), Color("#c8a674")]
	var grey := [Color("#c4a878"), Color("#b89c70"), Color("#d0b888"), Color("#a88e66")]
	var flip := face.dot(Vector3(frame.basis.x)) > 0.0
	var to_road := 1.0 if flip else -1.0   # local +x points toward the road when to_road = +1
	if gate:
		var gcol := Color("#b09068")
		for zz: float in [0.0, seg]:
			b.box(Vector3(0, 0.74, zz), Vector3(0.26, 1.50, 0.26), frame, woods[1].darkened(0.05), woods[1].lightened(0.12))
			b.box(Vector3(to_road * 0.12, 1.05, zz), Vector3(0.04, 0.1, 0.1), frame, Color("#3a3836"))   # hinge / latch iron
			b.box(Vector3(to_road * 0.12, 0.45, zz), Vector3(0.04, 0.1, 0.1), frame, Color("#3a3836"))
		for y: float in [0.28, 0.58, 0.88, 1.18]:
			b.box(Vector3(to_road * 0.05, y, seg * 0.5), Vector3(0.06, 0.1, seg - 0.2), frame, gcol)
		for k in 2:
			b.box(Vector3(to_road * 0.05, 0.4 + k * 0.6, seg * (0.25 + k * 0.5)), Vector3(0.06, 0.1, 0.1), frame, gcol.darkened(0.2))
		# diagonal brace and the two uprights at the free end
		var diag := Basis(Vector3.RIGHT, atan2(0.9, seg - 0.3))
		b.box(Vector3.ZERO, Vector3(0.06, 0.09, sqrt(pow(seg - 0.3, 2) + 0.81)), frame * Transform3D(diag, Vector3(to_road * 0.08, 0.73, seg * 0.5)), gcol.darkened(0.08))
		return
	if post:
		var lean := Basis(Vector3.FORWARD, rng.randf_range(-0.03, 0.03))
		var pt := frame * Transform3D(lean, Vector3(0, 0.55, 0))
		var wcol: Color = woods[rng.randi_range(0, 3)] if style != 2 else Color("#8a7458")
		var pw: float = [0.16, 0.10, 0.08, 0.17, 0.13][mini(style, 4)]
		var ph: float = [1.30, 1.15, 1.12, 1.35, 1.2][mini(style, 4)]
		if style == 4:
			pt = frame * Transform3D(Basis(Vector3.FORWARD, rng.randf_range(-0.10, 0.10)) * Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), Vector3(0, 0.55, 0))
			ph += rng.randf_range(-0.12, 0.1)
		b.box(Vector3.ZERO, Vector3(pw, ph, pw), pt, wcol, wcol.lightened(0.14))
		if style == 3:   # a second box turned 45 degrees makes the round log read as an octagon
			b.box(Vector3.ZERO, Vector3(pw, ph, pw), pt * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO), wcol, wcol.lightened(0.14))
		b.box(Vector3(0, ph * 0.5 + 0.02, 0), Vector3(pw * 0.75, 0.05, pw * 0.75), pt, wcol.lightened(0.18))   # bevelled top
		if style == 0:
			for y: float in [0.32, 0.72, 1.12]:   # mortise slots the rail ends sit in
				b.box(Vector3(to_road * pw * 0.5, y - 0.55, 0), Vector3(0.03, 0.12, 0.09), pt, wcol.darkened(0.55))
	match style:
		0:
			# Rough hewn rails: each is two lengths with a kink and a slightly swollen middle, resting in the mortises.
			for ri in 3:
				var ry := 0.32 + ri * 0.40
				var col: Color = woods[rng.randi_range(0, 3)]
				var sway := rng.randf_range(-0.03, 0.03)
				for half in 2:
					var z0 := seg * 0.5 * half
					var zc := z0 + seg * 0.25
					var tilt := Basis(Vector3.RIGHT, (sway if half == 0 else -sway) * 0.5) * Basis(Vector3.FORWARD, rng.randf_range(-0.04, 0.04))
					b.box(Vector3.ZERO, Vector3(0.10, 0.11 + rng.randf_range(0.0, 0.025), seg * 0.5 + 0.03), frame * Transform3D(tilt, Vector3(to_road * 0.09, ry + (sway if half == 0 else -sway * 0.3), zc)), col, col.lightened(0.10))
		1:
			# Weathered pickets: leaning, uneven heights, a few missing, over two sagging rails.
			for ri in 2:
				b.box(Vector3(-to_road * 0.05, 0.35 + ri * 0.50, seg * 0.5), Vector3(0.05, 0.08, seg + 0.02), frame, Color("#6a655a"))
			var z := 0.1
			while z < seg - 0.06:
				if rng.randf() > 0.12:
					var h := rng.randf_range(0.78, 1.08)
					var col: Color = grey[rng.randi_range(0, 3)]
					var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.09, 0.09))
					b.box(Vector3.ZERO, Vector3(0.025, h, 0.095), frame * Transform3D(tilt, Vector3(to_road * 0.02, h * 0.5 - 0.04, z)), col, col.lightened(0.12))
				z += 0.16
		3:
			# Round logs: two octagonal rails between the posts, one bay with a loose rail leaning diagonally.
			var loose := rng.randf() < 0.15
			for ri in 2:
				var ry3 := 0.52 + ri * 0.46
				var col3: Color = woods[rng.randi_range(0, 3)]
				for oct in 2:
					var rb := Basis(Vector3.BACK, PI * 0.25 * oct)
					if loose and ri == 1:
						continue
					b.box(Vector3.ZERO, Vector3(0.12, 0.12, seg + 0.05), frame * Transform3D(rb, Vector3(to_road * 0.11, ry3 + rng.randf_range(-0.02, 0.02), seg * 0.5)), col3, col3.lightened(0.1))
			if loose:
				var rise := 0.9
				var tilt3 := Basis(Vector3.RIGHT, -atan2(rise, seg))
				var dl := sqrt(seg * seg + rise * rise)
				for oct in 2:
					b.box(Vector3.ZERO, Vector3(0.11, 0.11, dl), frame * Transform3D(tilt3 * Basis(Vector3.BACK, PI * 0.25 * oct), Vector3(to_road * 0.12, 0.56 + rise * 0.5, seg * 0.5)), woods[2], woods[2].lightened(0.1))
		4:
			# Cartoon nailed planks: two wide boards per bay, wonky, with nail heads at the posts and the odd broken board.
			var broken := rng.randf() < 0.3
			for ri in 2:
				var ry4 := 0.45 + ri * 0.40
				var col4: Color = woods[rng.randi_range(0, 3)].lightened(0.05)
				if broken and ri == 1:
					# one end torn off its nail and hanging down
					var hang := Basis(Vector3.RIGHT, 0.45)
					b.box(Vector3.ZERO, Vector3(0.04, 0.2, seg * 0.55), frame * Transform3D(hang, Vector3(to_road * 0.08, ry4 - 0.12, seg * 0.28)), col4.darkened(0.08), col4.lightened(0.08))
					b.box(Vector3(to_road * 0.08, ry4, seg * 0.88), Vector3(0.04, 0.2, seg * 0.24), frame, col4, col4.lightened(0.1))
					continue
				var sway4 := rng.randf_range(-0.025, 0.025)
				b.box(Vector3.ZERO, Vector3(0.04, 0.2 + rng.randf_range(0.0, 0.04), seg + 0.05), frame * Transform3D(Basis(Vector3.RIGHT, sway4), Vector3(to_road * 0.08, ry4, seg * 0.5)), col4, col4.lightened(0.1))
				for zz2: float in [0.0, seg]:
					b.box(Vector3(to_road * 0.105, ry4 + 0.02, zz2), Vector3(0.02, 0.04, 0.04), frame, Color("#2a2826"))   # nail head
		2:
			# Woven wattle: stakes and seven courses of withies that swap sides between stakes.
			for zz: float in [seg * 0.5]:
				b.box(Vector3(0, 0.56, zz), Vector3(0.07, 1.1, 0.07), frame, Color("#6a5a45"), Color("#8a7458"))
			for ri in 8:
				var col2: Color = Color("#a87a50").lerp(Color("#c49a64"), rng.randf())
				var ry2 := 0.10 + ri * 0.13
				for sub in 3:
					var off := (0.05 if (ri + sub) % 2 == 0 else -0.05)
					b.box(Vector3(off, ry2, seg * (sub + 0.5) / 3.0), Vector3(0.05, 0.075, seg / 3.0 + 0.04), frame, col2)
