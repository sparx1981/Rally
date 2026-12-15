class_name Terrain
extends RefCounted
## The landscape around the stage as a heightfield. Near the road the ground meets the road's own
## altitude (so climbs and descents carry the land with them); further out it rises into hills and
## ridges or drops away into valleys, by the location's hill amplitude. Drawn as a printed paper
## sheet with stacked contour layers (see ground.gdshader).

var origin := Vector2.ZERO
var cell := 5.0
var nx := 0
var nz := 0
var h := PackedFloat32Array()
var far := PackedByteArray()   # 1 = more than 300 m from any road (not meshed)
var min_h := 0.0
var max_h := 0.0
var sea_y := -INF                 # coastal stages: the sea surface; land outside the road's reach drops into it
var sea := PackedByteArray()      # 1 = open sea
var _route_progress := PackedFloat32Array()
var _mind := PackedFloat32Array() # distance from each cell to the road


## Coast: everything connected to the map edge that is more than `edge` metres from the road (with a
## ragged noise line) becomes sea. Land drops to it in a cliff, or slopes to a beach when `beach`.
func make_coast(track: Track, sea_level: float, edge: float, beach: bool, seed_v: int) -> void:
	sea_y = sea_level
	var total := nx * nz
	sea.resize(total)
	sea.fill(0)
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 1.0 / 90.0
	var cand := PackedByteArray()
	cand.resize(total)
	for k in total:
		var x := k % nx
		var z := k / nx
		var wx := origin.x + x * cell
		var wz := origin.y + z * cell
		var lim := track.width * 0.5 + edge + noise.get_noise_2d(wx, wz) * edge * 0.45
		cand[k] = 1 if _mind[k] > lim else 0
	# Flood from the map border through candidate cells.
	var queue := PackedInt32Array()
	for x in nx:
		for z in [0, nz - 1]:
			var k: int = z * nx + x
			if cand[k] == 1 and sea[k] == 0:
				sea[k] = 1
				queue.append(k)
	for z in nz:
		for x in [0, nx - 1]:
			var k: int = z * nx + x
			if cand[k] == 1 and sea[k] == 0:
				sea[k] = 1
				queue.append(k)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var x := k % nx
		for nb in [k - 1, k + 1, k - nx, k + nx]:
			if nb < 0 or nb >= total:
				continue
			if (nb == k - 1 and x == 0) or (nb == k + 1 and x == nx - 1):
				continue
			if cand[nb] == 1 and sea[nb] == 0:
				sea[nb] = 1
				queue.append(nb)
	# Distance (in cells) from the sea, for the beach slope.
	var ds := PackedInt32Array()
	ds.resize(total)
	ds.fill(999)
	queue = PackedInt32Array()
	for k in total:
		if sea[k] == 1:
			ds[k] = 0
			queue.append(k)
	head = 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		if ds[k] >= 6:
			continue
		var x := k % nx
		for nb in [k - 1, k + 1, k - nx, k + nx]:
			if nb < 0 or nb >= total:
				continue
			if (nb == k - 1 and x == 0) or (nb == k + 1 and x == nx - 1):
				continue
			if ds[nb] > ds[k] + 1:
				ds[nb] = ds[k] + 1
				queue.append(nb)
	min_h = 1e9
	for k in total:
		if sea[k] == 1:
			h[k] = sea_y - 3.0 - minf(ds[k], 3) * 0.0
			far[k] = 0 if _mind[k] < track.width * 0.5 + 420.0 else 1
		elif beach and ds[k] <= 4:
			# Sand and grass ease down to the waterline (never above the land around them).
			var t := float(ds[k]) / 5.0
			h[k] = minf(h[k], lerpf(sea_y + 0.4, h[k], t * t))
		elif ds[k] == 1:
			# Cliff lip: a little raised ragged edge before the drop.
			h[k] = maxf(h[k] - 0.6, sea_y + 2.0)
		min_h = minf(min_h, h[k])


func is_sea(p: Vector2) -> bool:
	if sea.is_empty():
		return false
	var x := clampi(int(round((p.x - origin.x) / cell)), 0, nx - 1)
	var z := clampi(int(round((p.y - origin.y) / cell)), 0, nz - 1)
	return sea[z * nx + x] == 1


func build(track: Track, hills: float, seed_v: int, roughness := 1.0, bank_height := 0.0, drainage := false, landform := "") -> void:
	var b := track.bounds().grow(210.0)
	# Keep the grid under ~240k cells whatever the stage size.
	cell = maxf(5.0, sqrt(b.size.x * b.size.y / 240000.0))
	origin = b.position
	nx = int(ceil(b.size.x / cell)) + 1
	nz = int(ceil(b.size.y / cell)) + 1
	var total := nx * nz
	if not track.chapters.is_empty():
		_route_progress.resize(total)
	var road_e := PackedFloat32Array()
	road_e.resize(total)
	var mind := PackedFloat32Array()
	mind.resize(total)
	mind.fill(1e9)
	var filled := PackedByteArray()
	filled.resize(total)
	var wsum := PackedFloat32Array()
	wsum.resize(total)
	var near_e := PackedFloat32Array()
	near_e.resize(total)
	var near_g := PackedFloat32Array()
	near_g.resize(total)
	# 1. Splat the road altitude into the cells near the road.
	var R := 46.0
	var r_cells := int(ceil(R / cell))
	var n := track.pts.size()
	var eff_e := PackedFloat32Array()
	eff_e.resize(n)
	for i in n:
		eff_e[i] = track.elev[i] + (track.heights[i] if absf(track.heights[i]) < 1.0 else 0.0)
	for i in range(0, n, 2):
		if track.on_stacked_span(track.dist[i]):
			continue
		var p := track.pts[i]
		# Road bumps and dips (jump crests, hollows) are part of the surface the ground must sit under; bridge decks
		# (large offsets) are not, so the valley stays below them.
		var e0 := eff_e[i]
		var grade := (eff_e[mini(i + 1, n - 1)] - eff_e[maxi(i - 1, 0)]) / maxf(track.dist[mini(i + 1, n - 1)] - track.dist[maxi(i - 1, 0)], 0.1)
		var cx := int((p.x - origin.x) / cell)
		var cz := int((p.y - origin.y) / cell)
		for dz in range(-r_cells, r_cells + 1):
			var z := cz + dz
			if z < 0 or z >= nz:
				continue
			for dx in range(-r_cells, r_cells + 1):
				var x := cx + dx
				if x < 0 or x >= nx:
					continue
				var k := z * nx + x
				var dvec := Vector2(origin.x + x * cell - p.x, origin.y + z * cell - p.y)
				var d := dvec.length()
				# The road climbs along its length: read its height where this node's foot meets it, not at the sample.
				var e := e0 + clampf(dvec.dot(track.tang[i]), -3.0, 3.0) * grade + clampf(dvec.dot(track.nrm[i]), -track.width * 0.5, track.width * 0.5) * track.bank_slope(i)
				# Inverse-distance blend of nearby road altitudes (smooth slopes between switchbacks),
				# with the closest stretch of road dominating near the edge.
				var wgt := 1.0 / (d * d * d + 4.0)
				wsum[k] += wgt
				road_e[k] += e * wgt
				if d < mind[k]:
					mind[k] = d
					near_e[k] = e
					near_g[k] = absf(grade)
					if not _route_progress.is_empty():
						_route_progress[k] = track.chapter_progress(track.dist[i])
				filled[k] = 1
	for k in total:
		if filled[k] == 1:
			var blended := road_e[k] / wsum[k]
			# Right beside the road the ground must meet this road exactly.
			road_e[k] = lerpf(near_e[k], blended, smoothstep(track.width * 0.5 + 1.0, track.width * 0.5 + 14.0, mind[k]))
	# 2. Flood the rest of the map from the nearest road (breadth-first).
	var queue := PackedInt32Array()
	for k in total:
		if filled[k] == 1:
			queue.append(k)
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var x := k % nx
		var z := k / nx
		for nb in [k - 1, k + 1, k - nx, k + nx]:
			if nb < 0 or nb >= total:
				continue
			if (nb == k - 1 and x == 0) or (nb == k + 1 and x == nx - 1):
				continue
			if filled[nb] == 0:
				filled[nb] = 1
				road_e[nb] = road_e[k]
				mind[nb] = mind[k] + cell
				if not _route_progress.is_empty():
					_route_progress[nb] = _route_progress[k]
				queue.append(nb)
	# 3. Hills and valleys away from the road.
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / 170.0
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.45 * roughness
	var ynoise := FastNoiseLite.new()
	ynoise.seed = seed_v + 31
	ynoise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ynoise.frequency = 1.0 / 170.0
	ynoise.fractal_octaves = 2
	var wind := Vector2(cos(0.55), sin(0.55))
	h.resize(total)
	far.resize(total)
	_mind.resize(total)
	var hw := track.width * 0.5
	min_h = 1e9
	max_h = -1e9
	for k in total:
		var x := k % nx
		var z := k / nx
		var wx := origin.x + x * cell
		var wz := origin.y + z * cell
		var d := mind[k]
		_mind[k] = d
		var nv := noise.get_noise_2d(wx, wz)
		var away := smoothstep(hw + 4.0, hw + 62.0, d)
		var v := road_e[k] + nv * hills * away + absf(nv) * hills * 0.35 * away
		# Hillside cuttings rise outside the verge. A broad noise mask leaves
		# flat stretches between banks and avoids a continuous roadside berm.
		if (bank_height > 0.0 or drainage) and d < hw + 36.0:
			var edge := d - hw
			var sector := smoothstep(-0.20, 0.25, noise.get_noise_2d(wx * 2.2 + 907.0, wz * 2.2 - 671.0))
			var shoulder := smoothstep(3.8, 13.0, edge) * (1.0 - smoothstep(17.0, 35.0, edge))
			v += bank_height * sector * shoulder
			if drainage:
				var hollow := smoothstep(2.8, 5.8, edge) * (1.0 - smoothstep(6.2, 11.0, edge))
				v -= (0.55 + sector * 0.35) * hollow * smoothstep(-0.15, 0.24, noise.get_noise_2d(wx * 2.0 - 630.0, wz * 2.0))
		if landform == "yardang":
			# Wind-carved ridges: long parallel fins with flat corridors between them, kept well back from the road.
			var along := wx * wind.x + wz * wind.y
			var across := -wx * wind.y + wz * wind.x
			var ridge := smoothstep(-0.02, 0.36, ynoise.get_noise_2d(along * 0.16, across * 1.15))
			v += ridge * (22.0 + nv * 5.0) * smoothstep(hw + 20.0, hw + 95.0, d)
		# Under the road the ground sits clear below it (no z-fighting); at and beyond the edge it is flush with the road
		# surface, and the land beside the road never falls below the edge for a few cells, so there is no step down to
		# the ground. Any triangle touching the road has corners ~1.4 cells away, so nodes that close are pinned.
		var pin := hw + cell * 1.45
		var under := 0.42 if track.circuit else 0.26
		var flush := 0.03 + cell * 0.22 * minf(near_g[k], 0.4)
		var depth := flush + (under - flush) * (1.0 - smoothstep(hw - 0.8, hw + 1.2, d))
		# Next to the road use the exact height of the nearest road (the blended value drifts with the grade).
		var base_e := lerpf(near_e[k], road_e[k], smoothstep(pin, pin + cell * 1.6, d))
		var pinned := base_e - depth
		var flush_h := base_e - flush
		if d < pin:
			v = pinned
		else:
			var shoulder_floor := flush_h - 1.0 * smoothstep(pin + cell * 3.0, pin + cell * 5.5, d)
			var raised := maxf(v, shoulder_floor)
			v = lerpf(pinned, raised, smoothstep(pin, pin + cell * 1.6, d))
		h[k] = v
		far[k] = 1 if d > hw + 300.0 else 0
		min_h = minf(min_h, v)
		max_h = maxf(max_h, v)


func height(p: Vector2) -> float:
	var fx := clampf((p.x - origin.x) / cell, 0.0, nx - 1.001)
	var fz := clampf((p.y - origin.y) / cell, 0.0, nz - 1.001)
	var x := int(fx)
	var z := int(fz)
	var tx := fx - x
	var tz := fz - z
	var k := z * nx + x
	# The rendered cell is split along its other diagonal. Sample the same two planes.
	if tx + tz <= 1.0:
		return h[k] + tx * (h[k + 1] - h[k]) + tz * (h[k + nx] - h[k])
	var opposite := h[k + nx + 1]
	return opposite + (1.0 - tx) * (h[k + nx] - opposite) + (1.0 - tz) * (h[k + 1] - opposite)


## Test the occupied ground across a footprint. A flat headland may be built on
## right up to its lip, but a prop must never straddle the drop or the water.
func supports_prop(p: Vector2, radius: float) -> bool:
	if is_sea(p):
		return false
	var center := height(p)
	var reach := maxf(1.0,radius)
	for k in 8:
		var dir := Vector2.from_angle(k*TAU/8)
		for r: float in [minf(1.5,reach),reach]:
			var sample := p+dir*r
			if is_sea(sample) or absf(height(sample)-center)>0.73*r+0.12:
				return false
	return true


# Broken rock courses share the terrain batch. Each has a buried skirt,
# an uneven shoulder and a smaller shelf. Blue tags rock for the ground shader.
func _ledge(v: PackedVector3Array, nn: PackedVector3Array, colors: PackedColorArray,
		idx: PackedInt32Array, center: Vector3, along: Vector2, size: Vector3, progress: float, seed_v: int) -> void:
	var base := v.size()
	var out := Vector2(-along.y, along.x)
	for row in 3:
		for j in 6:
			var angle := (j + .12 * sin(seed_v+j)) * TAU / 6.
			var radius := (1. + .14*cos(seed_v*3+j*7)) * float([1.,.94,.69][row])
			var radial := along * cos(angle) * size.x + out * sin(angle) * size.z
			var y := size.y * (float([-1.2,.43,.68][row]) + .08*sin(seed_v+j*3))
			v.append(center + Vector3(radial.x*radius,y,radial.y*radius))
			var normal := along * cos(angle) * size.z + out * sin(angle) * size.x
			nn.append(Vector3(normal.x, .08 if row < 2 else size.x*2., normal.y).normalized())
			colors.append(Color(progress,0.,1.))
			var a := base + row*6 + j
			var next := base + row*6 + (j+1)%6
			if row < 2:
				idx.append_array([a,next,a+6,next,next+6,a+6])
	for j in range(1,5):
		idx.append_array([base+12,base+12+j,base+13+j])


func _rock_cell(track: Track, k: int, center: Vector3, v: PackedVector3Array, nn: PackedVector3Array,
		colors: PackedColorArray, idx: PackedInt32Array) -> void:
	var downhill := Vector2(h[k]+h[k+nx]-h[k+1]-h[k+nx+1], h[k]+h[k+1]-h[k+nx]-h[k+nx+1]) / (2.*cell)
	var slope := downhill.length()
	if slope < .66:
		return
	var out := downhill / slope
	var along := Vector2(out.y,-out.x)
	var pos := origin + Vector2(k%nx+.5, floorf(float(k)/nx)+.5)*cell
	var progress := _route_progress[k] if not _route_progress.is_empty() else 0.
	var layers := clampi(ceili(slope*cell/3.), 2, 5)
	for j in layers:
		var key := k*7+j
		var xy := pos + out * cell * ((j+.5)/layers-.5) + along * sin(key*2.3)*.72
		var y := height(xy)
		if y < sea_y-.6 or track.near_road(xy, 3.1, .85):
			continue
		var size := Vector3(2.20+.66*cos(key), clampf(slope*cell/layers,.65,3.4), 1.05+.37*sin(key))
		_ledge(v,nn,colors,idx,Vector3(xy.x,y,xy.y)-center,along,size,progress,key)
		if j == 0 or j == layers-1:
			var foot := xy + out * (1.65 if j else -1.65) + along * sin(key)
			var level := height(foot)
			if level > sea_y and normal_at(foot).y > .68 and not track.near_road(foot,.8):
				var r := .34+.19*cos(key)
				_ledge(v,nn,colors,idx,Vector3(foot.x,level,foot.y)-center,along,Vector3(r*1.4,r,r),progress,key+9)


## Chunked meshes (each with its own visibility range).
func build_meshes(parent: Node3D, mat: Material, chunk := 28, track: Track = null) -> void:
	for cz in range(0, nz - 1, chunk):
		for cx in range(0, nx - 1, chunk):
			var x1 := mini(cx + chunk, nx - 1)
			var z1 := mini(cz + chunk, nz - 1)
			var needed := false
			for z in range(cz, z1 + 1, 4):
				for x in range(cx, x1 + 1, 4):
					if far[z * nx + x] == 0:
						needed = true
						break
				if needed:
					break
			if not needed:
				continue
			var v := PackedVector3Array()
			var nn := PackedVector3Array()
			var chapter := PackedColorArray()
			var idx := PackedInt32Array()
			var w := x1 - cx + 1
			# Vertices relative to the chunk centre: visibility ranges measure to the node origin.
			var cen := Vector3(origin.x + (cx + x1) * 0.5 * cell, 0.0, origin.y + (cz + z1) * 0.5 * cell)
			for z in range(cz, z1 + 1):
				for x in range(cx, x1 + 1):
					var k := z * nx + x
					chapter.append(Color(_route_progress[k] if not _route_progress.is_empty() else 0., 0., 0.))
					v.append(Vector3(origin.x + x * cell, h[k], origin.y + z * cell) - cen)
					var hl := h[z * nx + maxi(x - 1, 0)]
					var hr := h[z * nx + mini(x + 1, nx - 1)]
					var hd := h[maxi(z - 1, 0) * nx + x]
					var hu := h[mini(z + 1, nz - 1) * nx + x]
					nn.append(Vector3(hl - hr, 2.0 * cell, hd - hu).normalized())
			for z in range(z1 - cz):
				for x in range(x1 - cx):
					var a := z * w + x
					# Clockwise front faces (Godot), viewed from above.
					idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
					var k := (z+cz)*nx+x+cx
					if track and _mind[k] < 90.0 and not track.rx:
						_rock_cell(track,k,cen,v,nn,chapter,idx)
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = v
			arr[Mesh.ARRAY_NORMAL] = nn
			if not chapter.is_empty():
				arr[Mesh.ARRAY_COLOR] = chapter
			arr[Mesh.ARRAY_INDEX] = idx
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.position = cen
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if OS.has_feature("android") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # Adreno: the ground's shadow pass crashes the shader compiler
			mi.visibility_range_end = 700.0
			parent.add_child(mi)


## Level the ground in a disc (the parc fermé lot), blending out over the rim.
## Rallycross circuits: make the ground meet the road surface exactly (banking, wide bowls, the Joker lane),
## with an embankment that eases out to the surrounding land, so no road is buried or left floating.
## ceiling: the ground never rises above this level to meet a road. Raised roads above it stand on piers (a viaduct) over a
## level stadium floor, instead of an earth embankment whose fill would wall in the lower roads.
func conform_to_road(track: Track, hold := 0.0, ceiling := INF) -> void:
	var free := PackedByteArray()
	free.resize(nx * nz)
	var total := nx * nz
	var n := track.pts.size()
	# Each sample's reach to either side: the road, or the Joker lane out to its far edge.
	var ext_pos := PackedFloat32Array()
	var ext_neg := PackedFloat32Array()
	ext_pos.resize(n)
	ext_neg.resize(n)
	for i in n:
		var hw := track.road_half_width(track.dist[i])
		var band := track.joker_band(track.dist[i])
		ext_pos[i] = hw
		ext_neg[i] = hw
		if not is_nan(band.x):
			if band.y > 0.0:
				ext_pos[i] = maxf(hw, band.y)
			if band.x < 0.0:
				ext_neg[i] = maxf(hw, -band.x)
	var base_i := PackedFloat32Array()
	var sink_i := PackedFloat32Array()
	base_i.resize(n)
	sink_i.resize(n)
	for i in n:
		var si := track.dist[i]
		base_i[i] = minf(track.road_h(si), ceiling)
		var gr := absf(track.road_h(si + 4.0) - track.road_h(si - 4.0)) / 8.0
		# The grid is coarse: sink the ground by the road's tilt across a quarter cell so it never pokes through.
		sink_i[i] = 0.22 + cell * 0.3 * (absf(track.bank_slope(i)) + gr)
	var inner := cell * 0.95   # a cell of shoulder, so the road edge never overhangs a drop
	# Two tiers: a cell inside some road's corridor takes the lowest such road; only cells inside no corridor
	# fall back on a road's shoulder. A lower road's shoulder must never overrule a higher road's own edge,
	# or the higher road ends in a cliff beside the lower one.
	var corr_h := PackedFloat32Array()
	corr_h.resize(total)
	corr_h.fill(1e9)
	var shoulder_h := PackedFloat32Array()
	shoulder_h.resize(total)
	shoulder_h.fill(1e9)
	var best_m := PackedFloat32Array()
	best_m.resize(total)
	best_m.fill(1e9)
	var best_i := PackedInt32Array()
	best_i.resize(total)
	best_i.fill(-1)
	var reach := 46.0
	var rc := int(ceil(reach / cell))
	for i in range(0, n, 2):
		if track.on_stacked_span(track.dist[i]) and not track.on_helix_span(track.dist[i]):
			continue   # (a corkscrew's turns count as ground-level road here: the ceiling holds the floor at their lowest turn)
		var p := track.pts[i]
		var cx := int((p.x - origin.x) / cell)
		var cz := int((p.y - origin.y) / cell)
		for dz in range(-rc, rc + 1):
			var z := cz + dz
			if z < 0 or z >= nz:
				continue
			for dx in range(-rc, rc + 1):
				var x := cx + dx
				if x < 0 or x >= nx:
					continue
				var k := z * nx + x
				var dv := Vector2(origin.x + x * cell - p.x, origin.y + z * cell - p.y)
				var l := dv.dot(track.nrm[i])
				var side_ext := ext_pos[i] if l >= 0.0 else ext_neg[i]
				# Distance to the road's drivable surface (across and beyond its end), not to its centre line.
				# On the outside of a bend, samples are further apart the further out you go.
				var tol := 4.0 * (1.0 + absf(l) * absf(track.curv[i])) + 0.5
				var m := Vector2(maxf(absf(l) - side_ext, 0.0), maxf(absf(dv.dot(track.tang[i])) - tol, 0.0)).length() + dv.length() * 0.01
				if m < best_m[k]:
					best_m[k] = m
					best_i[k] = i
				if absf(l) - side_ext <= inner and absf(dv.dot(track.tang[i])) <= tol:
					var claim: float = base_i[i] + clampf(l, -side_ext, side_ext) * track.bank_slope(i) - sink_i[i]
					if absf(l) <= side_ext:
						corr_h[k] = minf(corr_h[k], claim)
					else:
						shoulder_h[k] = minf(shoulder_h[k], claim)
	for k in total:
		var i := best_i[k]
		if i < 0:
			continue
		var x := k % nx
		var z := k / nx
		var q := Vector2(origin.x + x * cell, origin.y + z * cell)
		var p := track.pts[i]
		var s := track.dist[i]
		var lat := (q - p).dot(track.nrm[i])
		var along := (q - p).dot(track.tang[i])
		var ext := ext_pos[i] if lat >= 0.0 else ext_neg[i]
		var edge := absf(lat) - ext
		var road_here := base_i[i] + clampf(lat, -ext, ext) * track.bank_slope(i)
		if corr_h[k] < 1e8:
			h[k] = corr_h[k]
			far[k] = 0
			continue
		if shoulder_h[k] < 1e8:
			h[k] = shoulder_h[k]
			far[k] = 0
			continue
		# Outside every corridor: ease from the nearest road edge to whatever the land was doing.
		var slope_len := clampf(absf(h[k] - road_here) * 1.4, 7.0, 34.0)
		var out_d := Vector2(maxf(edge - inner, 0.0), maxf(absf(along) - (4.0 * (1.0 + absf(lat) * absf(track.curv[i])) + 0.5), 0.0)).length()
		var t := smoothstep(hold, hold + slope_len, out_d)
		if out_d < hold + slope_len:
			h[k] = lerpf(road_here - sink_i[i], h[k], t)
			far[k] = 0
			if hold > 0.0 and out_d < hold:
				free[k] = 1
	if hold > 0.0:
		# A stadium floor: smooth the held ground between roads so it reads as one bowl, not steps.
		for pass_i in 8:
			var src := h.duplicate()
			for z in range(1, nz - 1):
				for x in range(1, nx - 1):
					var k := z * nx + x
					if free[k] == 1:
						h[k] = (src[k] * 4.0 + src[k - 1] + src[k + 1] + src[k - nx] + src[k + nx]) / 8.0
	min_h = 1e9
	max_h = -1e9
	for k in total:
		min_h = minf(min_h, h[k])
		max_h = maxf(max_h, h[k])
	if OS.get_cmdline_user_args().has("--rxlat=540"):
		var i5 := track.index_at(540.0)
		for latv in [0.0, 4.0, 6.0]:
			var q5: Vector2 = track.pts[i5] + track.nrm[i5] * latv
			print("CONFORM540 lat=%.0f terrain=%.2f road=%.2f bank=%.3f hw=%.1f" % [latv, height(q5), track.road_h(540.0) + latv * track.bank_slope(i5), track.bank_slope(i5), track.road_half_width(540.0)])


func normal_at(p: Vector2) -> Vector3:
	var dx := Vector2(cell, 0)
	var dz := Vector2(0, cell)
	return Vector3(height(p - dx) - height(p + dx), cell * 2.0, height(p - dz) - height(p + dz)).normalized()


func flatten_disc(c: Vector2, r: float, height: float, blend := 15.0) -> void:
	var r2 := r + blend
	var x0 := maxi(0, int((c.x - r2 - origin.x) / cell))
	var x1 := mini(nx - 1, int((c.x + r2 - origin.x) / cell) + 1)
	var z0 := maxi(0, int((c.y - r2 - origin.y) / cell))
	var z1 := mini(nz - 1, int((c.y + r2 - origin.y) / cell) + 1)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(origin.x + x * cell, origin.y + z * cell)
			var w := 1.0 - smoothstep(r, r2, p.distance_to(c))
			var k := z * nx + x
			h[k] = lerpf(h[k], height, w)
			if w > 0.0:
				far[k] = 0


## Cut a river channel along segment a-b: water surface at water_y, a gravel bed below it and
## grassy banks easing back into the land.
func carve_river(a: Vector2, b: Vector2, water_y: float, half := 5.5, depth := 1.65, taper_ends := false, bank_width := 10.5) -> void:
	var bank := half + bank_width
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (bank + cell)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (bank + cell)
	var x0 := maxi(0, int((lo.x - origin.x) / cell))
	var x1 := mini(nx - 1, int((hi.x - origin.x) / cell) + 1)
	var z0 := maxi(0, int((lo.y - origin.y) / cell))
	var z1 := mini(nz - 1, int((hi.y - origin.y) / cell) + 1)
	var bed := water_y - depth
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(origin.x + x * cell, origin.y + z * cell)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d > bank:
				continue
			var k := z * nx + x
			var cut := 1.0 - smoothstep(half, bank, d)
			if taper_ends:
				var axis := a.direction_to(b)
				var to_end := minf((p - a).dot(axis), (b - p).dot(axis))
				cut *= smoothstep(cell*.65, cell*2.2, to_end)
			var target := lerpf(h[k], bed, cut)
			h[k] = minf(h[k], target)
			far[k] = 0
			min_h = minf(min_h, h[k])


# Cover the full end section, including the terrain triangles it spans. Do this
# after all channel cuts, so a neighbouring cut cannot reopen the end.
func cover_stream_end(track: Track, end: Vector2, axis: Vector2, half: float, level: float) -> void:
	var radius := half*1.4+cell*3.
	var center := (end-origin)/cell
	var span := ceili(radius/cell)
	for z in range(maxi(0,int(center.y)-span),mini(nz,int(center.y)+span+2)):
		for x in range(maxi(0,int(center.x)-span),mini(nx,int(center.x)+span+2)):
			var p := origin+Vector2(x,z)*cell
			var offset := p-end
			var across := absf(offset.dot(axis.orthogonal()))
			var along := offset.dot(axis)
			var k := z*nx+x
			var amount := 1.-smoothstep(cell*1.42,cell*2.8,absf(along))
			amount *= 1.-smoothstep(half*1.4+cell*1.42,radius,across)
			if amount <= 0. or track.near_road(p,0.,.25):
				continue
			var crest := level + 1.05 + .38*sin(x*.82+z*.55)
			h[k] = lerpf(h[k],maxf(h[k],crest),amount)
			max_h = maxf(max_h,h[k])
