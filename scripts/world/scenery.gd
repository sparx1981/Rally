class_name Scenery
extends Node3D
## Places scenery in tight groups of 4-8 different pieces along the stage and draws it one of two ways:
##  * Pop-up ON:  each piece is a hinged node that lies flat and rises on the paper flap spring as the
##                player approaches (and folds down behind them).
##  * Pop-up OFF: pieces stand still and are batched into chunked MultiMeshes (far fewer draw calls).
## The toggle exists so the pop-up effect can be judged for distraction and performance.

const CHUNK := 160.0
const CHAPTER_BLEND := Vector4(0.30, 0.37, 0.63, 0.72)

var track: Track
var landmark: RegionalLandmark
var tower_approach := Vector2.ZERO
var tower_position := Vector2.INF
var fixed_supports: Array[Vector3] = []
var stage_def: Dictionary
var material: Material
var sway_material: Material      # plants: wind sway
var flutter_material: Material   # cloth flags: a travelling ripple
var big_material: Material       # houses and large props: darkened edge
## The lighter mid-distance forms are switched off: on the phone, with pop-up scenery each tree became three mesh nodes (full, mid, far)
## and the draw calls rose by about a third (2069 -> 2854 in Twilight Taiga) for a smaller triangle saving. List kinds here to re-enable.
## Kinds whose shadow is cast by a simplified copy (no cut-edge bevels or flutes, about a third of the triangles) while the detailed mesh only draws on screen.
const SHADOW_PROXY_KINDS := ["pine", "pine_snow", "tree", "birch", "bush", "cactus", "palm"]
const MID_KINDS := []   # was ["pine", "pine_snow", "tree", "birch", "bush", "flowers"]
const SWAY_KINDS := ["pine", "pine_snow", "tree", "birch", "bush", "tuft", "flowers", "fern", "heather", "bulrush"]
const BIG_KINDS := ["tractor", "trailer_rig", "lorry", "van", "van_wreck", "house", "barn", "cabin", "mesa", "farmhouse", "windmill", "church", "chalet", "cottage", "adobe", "silo", "terrace",
	"inn", "watchtower", "stone_barn", "dutch_barn", "water_tower", "lighthouse", "market_stall", "granary"]


func _mat_for(kind: String) -> Material:
	if kind == "flag" and flutter_material != null:
		return flutter_material
	if kind in SWAY_KINDS and sway_material != null:
		return sway_material
	if kind in BIG_KINDS and big_material != null:
		return big_material
	return material

## Pieces lower than this (metres) leave the shadow pass: the shadow of a tuft or a post is too small to see, but every one
## costs a draw call in the extra shadow render. 0 keeps every shadow.
var shadow_min_h := 0.0
var lib := {}                 # kind -> Array of variant dicts
var placements: Array = []    # {kind, var, pos(Vector2), yaw, out_yaw, s, delay}
var obstacles := {}           # Vector2i cell -> Array of [x, z, r (<0 = not solid), placement index, breakable]
var broken := {}              # placement index -> true
const BREAKABLE := ["post", "tape", "bale", "crates", "tuft", "moss", "flowers", "bush", "snowbank", "heather", "tent", "cactus",
	"_chev_l", "_chev_r", "banner", "board", "warn", "km", "flag"]
var puddles: Array = []       # [Vector2 pos, radius]
var popups := true
var draw_distance := 110.0

var _pivots: Array = []    # per placement: hinge node while its chunk is built, else null
var _springs: Array = []   # per placement: FlapSpring while built, else null
var _ppos := PackedVector2Array()
var _jitter := PackedFloat32Array()
var _pgrid := {}            # Vector2i (16-unit cells) -> PackedInt32Array of piece indices
var _up := {}               # pieces currently standing or rising
var _pool_rect := {}        # piece index -> contact pool rect (x, z, size x, size z) for pieces of built chunks
var _pool_mmi: MultiMeshInstance3D
var _pool_t := 0.0
const POOL_SLOTS := 360
const POOL_RANGE := 62.0
var _active := {}           # pieces whose spring is moving
const PCELL := 16.0
var _content: Node3D


func setup(t: Track, sdef: Dictionary, mat: Material, density: float, ddist: float, use_popups: bool) -> void:
	track = t
	stage_def = sdef
	material = mat
	draw_distance = ddist
	popups = use_popups
	if landmark:
		fixed_supports.append_array(landmark.obstacles)
	for o in fixed_supports:
		var cell := Vector2i(floori(o.x / 8.0), floori(o.y / 8.0))
		if not obstacles.has(cell):
			obstacles[cell] = []
		obstacles[cell].append([o.x, o.y, o.z, -1, false, "landmark"])
	_build_library()
	_measure_footprints()
	_place(density)
	rebuild_visuals(use_popups)


func _build_library() -> void:
	var pal: Dictionary = stage_def["pal"]
	var kinds: Dictionary = stage_def["kinds"]
	var seed_base: int = stage_def["seed"]
	var all_kinds := kinds.keys()
	for extra in ["spectators", "post", "tape", "bale", "rock", "logs", "banner", "board", "warn", "km", "flag"]:
		if not extra in all_kinds:
			all_kinds.append(extra)
	for k in all_kinds:
		var vars: Array = []
		var nv := 2 if k in ["house", "barn", "cabin", "mesa", "spectators"] or k in Pieces.BUILDINGS else 3
		if k in ["house", "barn", "cabin"]:
			nv = 4 if k == "house" else 3
		if k in ["banner", "board", "flag"]:
			nv = 6
		nv = Pieces.variant_count(k, str(stage_def["loc_id"]), nv)
		if Pieces.VEHICLES.has(k):
			nv = (Pieces.VEHICLES[k] as Array).size()
		for i in nv:
			var made: Dictionary = Pieces.make(k, pal, seed_base * 31 + hash(k) % 1000 + i * 101, i, stage_def["loc_id"])
			var far_m: Mesh = Pieces.far_mesh(k, pal, made)
			if far_m != null and far_m != made.mesh:
				made["far"] = far_m
			if k in MID_KINDS and not Pieces.VEHICLES.has(k):
				# Mid-distance form: the same shape without the cut-edge bevels and corrugated flutes (about a third of the triangles).
				PaperKit.Builder.lite = true
				var lite: Dictionary = Pieces.make(k, pal, seed_base * 31 + hash(k) % 1000 + i * 101, i, stage_def["loc_id"])
				PaperKit.Builder.lite = false
				if lite.has("mesh") and lite["mesh"] != null and (lite["mesh"] as Mesh).get_surface_count() > 0:
					made["mid"] = lite["mesh"]
			if k in SHADOW_PROXY_KINDS and not Pieces.VEHICLES.has(k) and not made.has("mid"):
				PaperKit.Builder.lite = true
				var proxy: Dictionary = Pieces.make(k, pal, seed_base * 31 + hash(k) % 1000 + i * 101, i, stage_def["loc_id"])
				PaperKit.Builder.lite = false
				if proxy.has("mesh") and proxy["mesh"] != null and (proxy["mesh"] as Mesh).get_surface_count() > 0:
					made["shadow"] = proxy["mesh"]
			vars.append(made)
		lib[k] = vars
	lib["gate_fence"] = [Pieces.gate_fence(pal)]
	lib["_chev_l"] = [{"mesh": Pieces.chevron(-1.0), "r": 1.3, "solid": true, "h": 2.0, "size": 0.4}]
	lib["_chev_r"] = [{"mesh": Pieces.chevron(1.0), "r": 1.3, "solid": true, "h": 2.0, "size": 0.4}]


func _measure_footprints() -> void:
	for variants: Array in lib.values():
		for piece: Dictionary in variants:
			var bounds: AABB = piece["mesh"].get_aabb()
			var reach := Vector2(maxf(absf(bounds.position.x), absf(bounds.end.x)), maxf(absf(bounds.position.z), absf(bounds.end.z)))
			piece["shore_radius"] = maxf(piece["r"], reach.length())


func _weighted_kinds(weights := {}) -> Array:
	var out: Array = []
	var kinds: Dictionary = stage_def["kinds"]
	for k in kinds.keys():
		var copies := int(kinds[k]) if weights.is_empty() else roundi(float(kinds[k]) * float(weights.get(k, 0.3 if k in Pieces.BUILDINGS else 1.0)) * 4.0)
		for i in copies:
			out.append(k)
	return out


func _chapter_blend(s: float) -> Vector2:
	var progress := track.chapter_progress(s)
	return Vector2(smoothstep(CHAPTER_BLEND.x, CHAPTER_BLEND.y, progress),
		smoothstep(CHAPTER_BLEND.z, CHAPTER_BLEND.w, progress))


func _place(density: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage_def["seed"]) * 13 + 5
	var furniture_rng := RandomNumberGenerator.new()
	furniture_rng.seed = int(stage_def["seed"]) + 805
	_place_gates(furniture_rng)
	_place_signage(furniture_rng)
	if stage_def.get("rx", {}).get("stadium", false):
		return  # The enclosed arena has purpose-placed furniture and spectators.
	var pool := _weighted_kinds()
	var chapter_pools: Array[Array] = []
	if not track.chapters.is_empty() and track.chapters[0].has("weights"):
		for chapter: Dictionary in track.chapters:
			chapter_pools.append(_weighted_kinds(chapter.weights))
	var w := track.width
	var big := ["house", "barn", "cabin", "mesa", "tent", "net_shed", "wood_store", "vine_row"] + Pieces.BUILDINGS
	var spacing := 5.5 / clampf(density, 0.2, 1.0)
	var s := 4.0
	while s < track.length - 4.0:
		var blend := _chapter_blend(s) if not chapter_pools.is_empty() else Vector2.ZERO
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.12:
				continue
			if not chapter_pools.is_empty():
				var sample := rng.randf()
				var chapter := 2 if sample < blend.y else (1 if sample < blend.x else 0)
				pool = chapter_pools[chapter]
			var i := track.index_at(s + rng.randf_range(-3.0, 3.0))
			var lat = side * (w * 0.5 + 3.0 + pow(rng.randf(), 1.6) * 34.0)
			var center = track.pts[i] + track.nrm[i] * lat
			var count := int(rng.randi_range(4, 8) * lerpf(0.6, 1.0, density))
			var used := {}
			for c in count:
				var kind: String = pool[rng.randi() % pool.size()]
				var tries := 0
				while used.has(kind) and tries < 4:
					kind = pool[rng.randi() % pool.size()]
					tries += 1
				used[kind] = true
				var spread := 6.5 if kind in big else 4.5
				var p = center + Vector2(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))
				_try_add(kind, p, rng, s, kind in big)
		s += spacing * rng.randf_range(0.7, 1.3)
	# Chevron boards on the outside of tight bends, spectators at some corners.
	for cn in track.corners:
		if int(cn["sev"]) <= 3:
			var ia: int = cn["apex"]
			var dirv: float = cn["dir"]
			# nrm points screen-right relative to travel, so the outside of a left bend is +nrm.
			var out_lat := (w * 0.5 + 2.6) * (1.0 if dirv < 0.0 else -1.0)
			var ie := clampi(ia - 6, 0, track.pts.size() - 1)
			var pos := track.pts[ie] + track.nrm[ie] * out_lat
			var face := track.heading_at(ie) + PI   # face the incoming car
			_add("_chev_l" if dirv < 0.0 else "_chev_r", 0, pos, face, track.dist[ie], rng, true)
			if rng.randf() < 0.6:
				var sp := track.pts[ia] + track.nrm[ia] * (out_lat + signf(out_lat) * 4.0)
				_try_add("spectators", sp, rng, track.dist[ia], false)
	# Broken runs of scrub frame a bank while leaving the bridge sightline open.
	for br in track.bridges:
		var a: Vector2 = br["a"]
		var end: Vector2 = br["b"]
		var flow := a.direction_to(end)
		var normal := Vector2(flow.y, -flow.x)
		var shrub := "heather" if lib.has("heather") else "bush"
		if not lib.has(shrub):
			continue
		var t := 3.0
		while t < a.distance_to(end) - 2.0:
			var pos := a + flow * t + normal * rng.randf_range(10.5, 13.5)
			_try_add(shrub, pos, rng, br["s"], false)
			t += rng.randf_range(3.5, 8.0) / clampf(density, 0.4, 1.0)
	_place_hazard_props(rng)
	if stage_def.has("forest"):
		_place_forest(rng, density)
	# Puddles on wet stages.
	var wd: Dictionary = Catalog.weather(stage_def["weather"])
	if wd["kind"] == "rain":
		var ps := 40.0
		while ps < track.length - 40.0:
			var i := track.index_at(ps)
			var lat := rng.randf_range(-w * 0.32, w * 0.32)
			var pos := track.pts[i] + track.nrm[i] * lat
			if track.heights[i] <= 0.0 and track.patch_at(ps, lat).is_empty():
				puddles.append([pos, rng.randf_range(1.1, 1.9)])
			ps += rng.randf_range(25.0, 70.0)
	placements.sort_custom(func(a, b): return float(a["s"]) + float(a["delay"]) < float(b["s"]) + float(b["delay"]))
	# Link obstacle entries to their placement index (after sorting).
	var by_pos := {}
	for i in placements.size():
		var pp: Vector2 = placements[i]["pos"]
		by_pos[pp] = i
		placements[i]["_idx"] = i
	for key in obstacles.keys():
		for o in obstacles[key]:
			o[3] = by_pos.get(Vector2(o[0], o[1]), -1)


## Rally-game roadside: marker posts along the edges, rocks / logs / bales on the inside of tight
## bends (punishing cut corners), hay-bale chicanes, and taped-off crowds at jumps and splashes.
## Forest locations: a thick wall of trees on both sides of the road, in bands that thin out with
## distance, broken by the odd clearing so the woods don't look stamped out.
func _place_forest(rng: RandomNumberGenerator, density: float) -> void:
	var f: Dictionary = stage_def["forest"]
	var trees: Array = []
	for k in f["trees"].keys():
		if not lib.has(k):
			continue
		for i in int(f["trees"][k]):
			trees.append(k)
	if trees.is_empty():
		return
	var clear := FastNoiseLite.new()
	clear.seed = int(stage_def["seed"]) + 31
	clear.frequency = 1.0 / 140.0
	var hw := track.width * 0.5
	var bands := [[3.2, 8.0, 0.75], [8.0, 15.0, 0.95], [15.0, 24.0, 0.95], [24.0, 36.0, 0.9], [36.0, 52.0, 0.5]]
	var step := 2.5 / clampf(density * float(f.get("thick", 1.0)), 0.35, 1.5)
	var s := 6.0
	while s < track.length - 10.0:
		var i := track.index_at(s)
		var cover := 1.0
		if not track.chapters.is_empty() and track.chapters[0].has("forest"):
			var blend := _chapter_blend(s)
			cover = lerpf(lerpf(track.chapters[0].forest, track.chapters[1].forest, blend.x),
				track.chapters[2].forest, blend.y)
		for side in [-1.0, 1.0]:
			for band in bands:
				if rng.randf() > float(band[2]) * cover:
					continue
				var lat: float = side * (hw + rng.randf_range(band[0], band[1]))
				var p := track.pts[i] + track.nrm[i] * lat + track.tang[i] * rng.randf_range(-1.8, 1.8)
				if clear.get_noise_2d(p.x, p.y) < -0.5:
					continue
				_try_add(trees[rng.randi() % trees.size()], p, rng, s, false)
		s += step * rng.randf_range(0.8, 1.2)


func _place_hazard_props(rng: RandomNumberGenerator) -> void:
	var w := track.width
	var ps := 20.0
	while ps < track.length - 20.0:
		var i := track.index_at(ps)
		if track.heights[i] <= 0.0 and track.feature_at(ps, "splash", 4.0).is_empty():
			for side in [-1.0, 1.0]:
				var pos = track.pts[i] + track.nrm[i] * side * (w * 0.5 + 0.9)
				if track.clearance(pos) >= w * 0.5 + 0.6:
					_add("post", 0, pos, rng.randf() * TAU, ps, rng, true)
		ps += 26.0
	for cn in track.corners:
		if int(cn["sev"]) > 3:
			continue
		var dirv: float = cn["dir"]
		var inside := -1.0 if dirv < 0.0 else 1.0     # inside of a left bend is -nrm
		var ia: int = cn["apex"]
		for off in [-4, 0, 4]:
			var j := clampi(ia + off, 0, track.pts.size() - 1)
			var kind: String = ["rock", "logs", "bale"][rng.randi() % 3]
			var r: float = lib[kind][0]["r"]
			var pos := track.pts[j] + track.nrm[j] * (inside * (w * 0.5 + 0.7 + r * 0.6))
			if track.clearance(pos) >= w * 0.5 + 0.3:
				_add(kind, 0, pos, track.heading_at(j) + rng.randf_range(-0.3, 0.3), track.dist[j], rng, true)
	# Rallycross Joker lane: one hay-bale chicane, bales staggered from alternate sides, to cost real time.
	if track.rx and not track.joker.is_empty():
		var stations := track.joker_chicane_stations()
		var dirs := [1.0, -1.0]
		for n in stations.size():
			var pair := [0.0, dirs[n]]
			var sj := float(stations[n])
			var j := track.index_at(sj)
			var band := track.joker_band(track.dist[j])
			if is_nan(band.x):
				continue
			var centre := (band.x + band.y) * 0.5
			var half_w := absf(band.y - band.x) * 0.5
			# Block from one edge to just past the middle, leaving a gap of about 3.5 m on the other side.
			var from_edge := band.x if float(pair[1]) > 0.0 else band.y
			var to_lat := centre + float(pair[1]) * (half_w - 3.5) - float(pair[1]) * half_w + float(pair[1]) * 0.0
			to_lat = from_edge + float(pair[1]) * (half_w * 2.0 - 3.6)
			var lat := from_edge + float(pair[1]) * 0.7
			while (lat - to_lat) * float(pair[1]) < 0.0:
				var pos := track.pts[j] + track.nrm[j] * lat
				_add("bale", 0, pos, track.heading_at(j) + PI * 0.5, track.dist[j], rng, true, "", true)
				lat += float(pair[1]) * 1.5
	for f in track.features:
		var sc: float = f["s"]
		match f["type"]:
			"chicane":
				if str(f.get("kind", "hay")) == "tyre":
					continue   # built from tyre stacks by RxProps
				var side: float = f["side"]
				for pair in [[sc, side], [sc + 16.0, -side]]:
					var j := track.index_at(pair[0])
					var lat := float(pair[1]) * (w * 0.5 + 0.4)
					while absf(lat) > 0.9:
						var pos := track.pts[j] + track.nrm[j] * lat
						_add("bale", 0, pos, track.heading_at(j) + PI * 0.5, track.dist[j], rng, true)
						lat -= signf(lat) * 1.5
			"jump", "splash":
				for side in [-1.0, 1.0]:
					var j := track.index_at(sc + 6.0)
					var tp = track.pts[j] + track.nrm[j] * side * (w * 0.5 + 3.0)
					_add("tape", 0, tp, track.heading_at(j) + PI * 0.5, track.dist[j], rng, false)
					var sp = track.pts[j] + track.nrm[j] * side * (w * 0.5 + 5.0)
					_add("spectators", rng.randi() % lib["spectators"].size(), sp, track.heading_at(j) + side * PI * 0.5, track.dist[j], rng, true)


## True inside a rallycross Joker lane, its island or the verge beside it.
func _in_joker(p: Vector2, s: float) -> bool:
	if not track.rx or track.joker.is_empty():
		return false
	var jp: Array = track.project(p, track.index_at(s))
	if float(jp[1]) < float(track.joker.s0) - 30.0 or float(jp[1]) > float(track.joker.s1) + 30.0:
		return false
	var reach: float = track.road_half_width(float(jp[1])) + 4.0 + float(track.joker.w) + 8.0 + 12.0
	return signf(float(jp[2])) == float(track.joker.side) and absf(float(jp[2])) < reach


func _try_add(kind: String, p: Vector2, rng: RandomNumberGenerator, s: float, big: bool) -> void:
	if _in_joker(p, s):
		return
	if p.distance_to(track.point_at(track.length - Stage.PARC_BACK)) < 34.0:
		return   # keep the parc fermé lot clear
	if track.terrain.is_sea(p) or track.terrain.height(p) < track.terrain.sea_y + 1.0:
		return
	if kind in LANDMARKS and _landmark_crowded(kind, p):
		return
	if Pieces.VEHICLES.has(kind) and _vehicle_crowded(kind, p):
		return
	var vars: Array = lib[kind]
	var vi := rng.randi() % vars.size()
	var r: float = vars[vi]["r"]
	var need := track.width * 0.5 + 1.6 + r + (2.5 if big else 0.0)
	var hit0: Array = track.project(p, track.index_at(s))
	if not track.barrier_at(float(hit0[1]), signf(float(hit0[2]))).is_empty():
		need = maxf(need, track.width * 0.5 + 1.6 + r)
	if track.clearance(p) < need:
		return
	# Keep pieces from cutting into each other.
	if _overlaps(p, r * 0.8):
		return
	_add(kind, vi, p, rng.randf() * TAU, s, rng, bool(vars[vi]["solid"]))


## Landmark buildings are rare in real life: no two of one kind within 70 m, and at most two within 300 m.
const LANDMARKS := ["windmill", "church", "silo", "lighthouse", "water_tower", "watchtower"]


func _landmark_crowded(kind: String, p: Vector2) -> bool:
	var near := 0
	for pl: Dictionary in placements:
		if pl["kind"] != kind:
			continue
		var d := (pl["pos"] as Vector2).distance_to(p)
		if d < 70.0:
			return true
		if d < 220.0:
			near += 1
	return near >= 2


## Parked vehicles are rare: no other vehicle of any kind within 300 m.
func _vehicle_crowded(_kind: String, p: Vector2) -> bool:
	for pl: Dictionary in placements:
		if Pieces.VEHICLES.has(pl["kind"]) and (pl["pos"] as Vector2).distance_to(p) < 300.0:
			return true
	return false


func _overlaps(p: Vector2, r: float) -> bool:
	var c := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key := Vector2i(c.x + dx, c.y + dy)
			if obstacles.has(key):
				for o in obstacles[key]:
					if Vector2(o[0], o[1]).distance_to(p) < r + float(o[2]) * 0.8:
						return true
	return false


func _add(kind: String, vi: int, p: Vector2, yaw: float, s: float, rng: RandomNumberGenerator, solid: bool, text := "", force := false) -> void:
	if _in_joker(p, s) and not force:
		return
	if track.rx and not force and track.near_road(p, float(lib[kind][vi]["r"]) + (2.5 if kind in ["house", "cabin", "barn", "tent", "mesa", "lamp"] or kind in Pieces.BUILDINGS else 0.0)):
		return   # nothing stands on a road or Joker lane; buildings keep an extra gap
	if not track.terrain.supports_prop(p,lib[kind][vi]["shore_radius"]):
		return
	var r: float = lib[kind][vi]["r"]
	for o in fixed_supports:
		if p.distance_squared_to(Vector2(o.x,o.y)) < pow(o.z + float(lib[kind][vi]["shore_radius"]),2):
			return
	if tower_position.is_finite() and p.distance_squared_to(tower_position)<3600.0 and lib[kind][vi]["h"]>2.5:
		var nearest := Geometry2D.get_closest_point_to_segment(p,tower_approach,tower_position)
		if p.distance_to(nearest)<r+1.4:
			return
	if landmark and (landmark.overlaps(p, lib[kind][vi]["shore_radius"]) or (lib[kind][vi]["h"]>1.5 and landmark.blocks_view(p,r))):
		return
	if track.overlaps_water(p, lib[kind][vi]["shore_radius"]):
		return
	# Fold direction: away from the road.
	var hit: Array = track.project(p, track.index_at(s))
	if track.tunnel_at(float(hit[1]), r + 3.0) and absf(float(hit[2])) < track.width * 0.5 + 6.0 + r:
		return
	var tg: Vector2 = hit[3]
	var lat: float = hit[2]
	var away := Vector2(-tg.y, tg.x) * signf(lat if lat != 0.0 else 1.0)
	var out_yaw := atan2(away.x, away.y)
	if kind == "spectators":
		yaw = _sign_yaw(p, s - 4.0)
	elif Pieces.VEHICLES.has(kind):
		# Parked roughly along the road, nose either way.
		yaw = atan2(tg.x, tg.y) + (PI if int(absf(p.x * 7.0 + p.y * 3.0)) % 2 == 0 else 0.0) + sin(p.x * 1.7 + p.y) * 0.3
	placements.append({"kind": kind, "var": vi, "pos": p, "yaw": yaw, "out_yaw": out_yaw, "s": s,
		"delay": rng.randf_range(0.0, 14.0), "text": text})
	# Every piece registers for overlap tests; solid ones collide, small ones break.
	var c := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	if not obstacles.has(c):
		obstacles[c] = []
	obstacles[c].append([p.x, p.y, r if solid else -r, -1, kind in BREAKABLE, kind])


## Rally furniture: sponsor banners and billboards along the stage, warning boards before every
## hazard, distance boards each kilometre, flags at the start and finish.
func _place_gates(rng: RandomNumberGenerator) -> void:
	track.gate_distances.clear()
	if not stage_def["loc_id"] in ["meadow", "autumn", "moor", "pinewood"]:
		return
	var s := 240.0
	while s < track.finish_s - 120.0:
		var i := track.index_at(s)
		var straight := track.tang[i].dot(track.tang[track.index_at(s - 24.0)]) > 0.97
		var clear := straight and track.barrier_at(s, 1.0).is_empty() and track.barrier_at(s, -1.0).is_empty()
		clear = clear and track.bridge_at(s, 35.0).is_empty() and not track.overlaps_water(track.pts[i], 12.0)
		for feature in track.features:
			if s > feature["s0"] - 40 and s < feature["s1"] + 40:
				clear = false
				break
		if not clear:
			s += 32.0
			continue
		for side: float in [-1.0, 1.0]:
			var axis := (side * track.nrm[i] + track.tang[i] * 0.38).normalized()
			var start := track.pts[i] + track.nrm[i] * side * 2.45
			for rail in 3:
				var point := start + axis * (rail + 0.5)
				_add("gate_fence", 0, point, atan2(-axis.y, axis.x), s, rng, true)
		track.gate_distances.append(s)
		s += rng.randf_range(850.0, 1400.0)


func _place_signage(rng: RandomNumberGenerator) -> void:
	var w := track.width
	if OS.get_cmdline_user_args().has("--boardtest"):
		# Dev: a row of every banner and billboard variant right beside the start, to inspect sponsor art.
		for v in 6:
			var jb := track.index_at(track.start_s + 14.0 + v * 9.0)
			var bp := track.pts[jb] + track.nrm[jb] * (w * 0.5 + 4.0)
			_add("banner", v, bp, _sign_yaw(bp, track.start_s - 8.0), track.dist[jb], rng, false)
			var bq := track.pts[jb] - track.nrm[jb] * (w * 0.5 + 9.0)
			_add("board", v, bq, _sign_yaw(bq, track.start_s - 15.0), track.dist[jb], rng, true)
	var s := 60.0
	var side := 1.0
	while s < track.length - 60.0:
		var i := track.index_at(s)
		if track.feature_at(s, "splash", 10.0).is_empty() and track.heights[i] <= 0.0:
			var pos := track.pts[i] + track.nrm[i] * side * (w * 0.5 + 3.4)
			if track.clearance(pos) > w * 0.5 + 2.0:
				var behind_barrier := not track.barrier_at(s, side).is_empty()
				var kind := "board" if behind_barrier else "banner"
				_add(kind, rng.randi() % 6, pos, _sign_yaw(pos, s - 8.0), s, rng, behind_barrier)
			if rng.randf() < 0.45:
				var bp := track.pts[i] + track.nrm[i] * -side * (w * 0.5 + 8.0)
				if track.clearance(bp) > w * 0.5 + 5.0:
					_add("board", rng.randi() % 6, bp, _sign_yaw(bp, s - 15.0), s, rng, true)
		side = -side
		s += rng.randf_range(110.0, 170.0)
	var words := {"jump": "JUMP", "crest": "CREST", "splash": "WATER", "chicane": "CHICANE"}
	for f in track.features:
		var ws: float = float(f["s0"]) - 55.0
		var j := track.index_at(ws)
		var pos := track.pts[j] + track.nrm[j] * (w * 0.5 + 1.8)
		if track.clearance(pos) > w * 0.5 + 1.0:
			_add("warn", 0, pos, track.heading_at(j) + PI + 0.25, ws, rng, true, words.get(f["type"], "CAUTION"))
	var km := 1
	while km * 1000.0 < track.finish_s - 50.0:
		var j := track.index_at(track.start_s + km * 1000.0)
		var pos := track.pts[j] + track.nrm[j] * (w * 0.5 + 2.2)
		_add("km", 0, pos, track.heading_at(j) + PI + 0.25, track.dist[j], rng, true, "%d KM" % km)
		km += 1
	for at in [track.start_s + 6.0, track.finish_s + 8.0]:
		for k in 3:
			var j := track.index_at(at + k * 3.0)
			for sd in [-1.0, 1.0]:
				var pos = track.pts[j] + track.nrm[j] * sd * (w * 0.5 + 2.0 + k * 0.6)
				_add("flag", rng.randi() % 6, pos, track.heading_at(j) + PI * 0.5 * sd, track.dist[j], rng, false)
	var fj := track.index_at(track.finish_s - 60.0)
	_add("warn", 0, track.pts[fj] + track.nrm[fj] * (w * 0.5 + 1.8), track.heading_at(fj) + PI + 0.25, track.dist[fj], rng, true, "FINISH")


## Aim the printed (+Z) face at the approaching lane, including through bends.
func _sign_yaw(position_xz: Vector2, approach_s: float) -> float:
	var face := track.point_at(approach_s) - position_xz
	return atan2(face.x, face.y)


static var _decal_mats := {}


## The printed-artwork material for a texture (shared, so every board with the same print draws with one material).
static func decal_material(path: String) -> StandardMaterial3D:
	if not _decal_mats.has(path):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(path)
		m.roughness = 1.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		# A touch of self-light so the print stays readable at dusk and night.
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.18
		_decal_mats[path] = m
	return _decal_mats[path]


## Printed artwork on a piece's cards (sponsor boards): a textured quad just in front of the card face.
func _make_decals(parent: Node3D, info: Dictionary) -> void:
	for d in info.get("decals", []):
		var path: String = d["tex"]
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = d["size"]
		q.mesh = qm
		q.material_override = decal_material(path)
		q.position = d["pos"]
		q.rotation = Vector3(float(d.get("pitch", 0.0)), 0.0, 0.0)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visibility_range_end = draw_distance * 0.7
		parent.add_child(q)


## Labels printed on a piece's cards.
func _make_labels(parent: Node3D, info: Dictionary, text: String) -> void:
	_make_decals(parent, info)
	if not info.has("labels"):
		return
	for lb in info["labels"]:
		var l := Label3D.new()
		var t: String = lb["text"]
		l.text = text if t == "{TEXT}" else t
		l.font = PaperTheme.font()
		l.font_size = lb["size"]
		l.pixel_size = 0.009
		l.modulate = lb["color"]
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.position = lb["pos"]
		l.rotation = Vector3(float(lb.get("pitch", 0.0)), float(lb["yaw"]), 0.0)
		l.visibility_range_end = draw_distance * 0.7
		parent.add_child(l)


var _scared := {}


## Spectators jump back off the road edge when a car comes close.
func scare(p: Vector2) -> void:
	if not popups:
		return
	var c := Vector2i(floori(p.x / PCELL), floori(p.y / PCELL))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key := Vector2i(c.x + dx, c.y + dy)
			if not _pgrid.has(key):
				continue
			for i in _pgrid[key]:
				if _scared.has(i) or placements[i]["kind"] != "spectators" or _pivots[i] == null:
					continue
				if _ppos[i].distance_to(p) < 11.0:
					_scared[i] = true
					var pv: Node3D = _pivots[i]
					var away := Vector3(sin(float(placements[i]["out_yaw"])), 0, cos(float(placements[i]["out_yaw"])))
					var tw := pv.create_tween()
					tw.tween_property(pv, "position", pv.position + away * 2.5 + Vector3.UP * 0.6, 0.22).set_trans(Tween.TRANS_SINE)
					tw.tween_property(pv, "position", pv.position + away * 3.2, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Trees that a fast car brushes past drop leaves (or a clump of snow). One pooled burst per tree, with a cooldown.
var _shaken := {}
var _shake_pool: Array = []
var _tree_hits := {}
var _rocking := {}


func struck_tree(idx: int, snowy: bool, direction: Vector2) -> Dictionary:
	if idx < 0 or idx >= placements.size():
		return {}
	var pl: Dictionary = placements[idx]
	if pl.kind not in ["tree","pine","pine_snow","birch"]:
		return {}
	var now := Time.get_ticks_msec()
	if now - int(_tree_hits.get(idx, -10000)) < 6000:
		return {}
	_tree_hits[idx] = now
	if popups and idx < _pivots.size() and _pivots[idx] != null:
		var pivot: Node3D = _pivots[idx]
		var crown := pivot.get_child(0) as Node3D
		var axis := pivot.basis.inverse() * Vector3(direction.y,0,-direction.x)
		_rocking[idx] = [crown,-1,crown.transform,axis,0.]
	elif _mm_map.has(idx):
		var batch: MultiMesh = _mm_map[idx][0]
		var slot: int = _mm_map[idx][1]
		_rocking[idx] = [batch,slot,batch.get_instance_transform(slot),Vector3(direction.y,0,-direction.x),0.]
	var piece: Dictionary = lib[pl.kind][pl["var"]]
	var snow: bool = snowy or pl.kind == "pine_snow"
	var olive: bool = piece.get("species","") == "tree_olive"
	if not snow and not olive and not piece.has("fruit"):
		return {}
	return {"snow": snow, "color": Color("#edf6ff") if snow else piece.get("fruit",Color("#697332")),
		"height": _ground(pl.pos) + float(piece.h)*.67}


func _shake_step(dt: float) -> void:
	if _rocking.is_empty():
		return
	for idx in _rocking.keys():
		var motion: Array = _rocking[idx]
		motion[4] += dt
		var t: float = motion[4]
		var xf: Transform3D = motion[2]
		if t < .85:
			xf.basis = Basis(motion[3], .07*sin(t*19.)*exp(-5.*t))*xf.basis
		else:
			_rocking.erase(idx)
		if motion[1] >= 0:
			motion[0].set_instance_transform(motion[1],xf)
		elif is_instance_valid(motion[0]):
			motion[0].transform = xf


func shake(p: Vector2, speed: float, y: float, snowy: bool, leaf: Color) -> void:
	if speed < 12.0 or Settings.fx_level() < 1:
		return
	var now := Time.get_ticks_msec() / 1000.0
	for o in props_near(p):
		var idx: int = o[3]
		var kind: String = placements[idx]["kind"]
		if not (kind.begins_with("pine") or kind.begins_with("tree") or kind.begins_with("birch")):
			continue
		var tp := Vector2(float(o[0]), float(o[1]))
		if tp.distance_to(p) > 5.5 or float(_shaken.get(idx, -99.0)) > now - 6.0:
			continue
		_shaken[idx] = now
		var ps: CPUParticles3D = null
		for q in _shake_pool:
			if not q.emitting:
				ps = q
				break
		if ps == null:
			if _shake_pool.size() >= 4:
				return
			ps = CPUParticles3D.new()
			ps.one_shot = true
			ps.explosiveness = 0.9
			ps.amount = 14
			ps.lifetime = 1.8
			ps.direction = Vector3.DOWN
			ps.spread = 50.0
			ps.initial_velocity_min = 0.3
			ps.initial_velocity_max = 1.6
			ps.gravity = Vector3(0, -2.2, 0)
			ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			ps.emission_sphere_radius = 1.2
			ps.scale_amount_min = 0.5
			ps.scale_amount_max = 1.0
			var qm := QuadMesh.new()
			qm.size = Vector2(0.16, 0.12)
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = true
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			qm.material = mat
			ps.mesh = qm
			add_child(ps)
			_shake_pool.append(ps)
		var c := Color("#f4f6fa") if snowy else leaf.lerp(Color("#c8a23a"), randf() * 0.5)
		ps.color = c
		ps.position = Vector3(tp.x, y + 3.2, tp.y)
		ps.restart()
		ps.emitting = true
		if _shaken.size() > 200:
			_shaken.clear()


## Props near p that a car can hit: Array of [x, z, r, index, breakable] (broken ones excluded).
func props_near(p: Vector2) -> Array:
	var out: Array = []
	var c := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key := Vector2i(c.x + dx, c.y + dy)
			if obstacles.has(key):
				for o in obstacles[key]:
					if (float(o[2]) > 0.0 or o[4]) and not broken.has(o[3]):
						out.append(o)
	return out


# --- breaking small props -------------------------------------------------------------------------

var _tumblers: Array = []
var _mm_map := {}   # placement index -> [near batch, slot, optional far batch, optional contact pool]


## Knock a small prop over: hide it and send a copy tumbling away from the car.
func break_piece(idx: int, car_vel: Vector2) -> void:
	if idx < 0 or broken.has(idx):
		return
	broken[idx] = true
	var pl: Dictionary = placements[idx]
	var p: Vector2 = pl["pos"]
	var start := Transform3D(Basis(Vector3.UP, float(pl["yaw"])), Vector3(p.x, _ground(p) + 0.02, p.y))
	if popups and idx < _pivots.size() and _pivots[idx] != null:
		start = (_pivots[idx] as Node3D).get_child(0).global_transform
		_pivots[idx].visible = false
		_up.erase(idx)
		_active.erase(idx)
	elif _mm_map.has(idx):
		var entry: Array = _mm_map[idx]
		var hidden := Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -50, 0))
		(entry[0] as MultiMesh).set_instance_transform(entry[1], hidden)
		for j in range(2, entry.size()):
			(entry[j] as MultiMesh).set_instance_transform(entry[1], hidden)
	var mi := MeshInstance3D.new()
	mi.mesh = _piece_mesh(pl)
	mi.material_override = material
	add_child(mi)
	mi.global_transform = start
	_make_labels(mi, lib[pl["kind"]][pl["var"]], pl.get("text", ""))
	var dir := car_vel.normalized() if car_vel.length() > 0.5 else Vector2.UP
	var spd := clampf(car_vel.length() * 0.6, 3.0, 16.0)
	var v := Vector3(dir.x * spd + randf_range(-2, 2), randf_range(4.0, 7.0), dir.y * spd + randf_range(-2, 2))
	var axis := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized()
	_tumblers.append({"node": mi, "vel": v, "axis": axis, "spin": randf_range(5.0, 11.0), "rest": false})
	if _tumblers.size() > 40:
		var old: Dictionary = _tumblers.pop_front()
		(old["node"] as Node3D).queue_free()


func _process(delta: float) -> void:
	for t in _tumblers:
		if t["rest"]:
			continue
		var n: Node3D = t["node"]
		var v: Vector3 = t["vel"]
		v.y -= 22.0 * delta
		n.global_position += v * delta
		n.rotate(t["axis"], float(t["spin"]) * delta)
		var g := _ground(Vector2(n.global_position.x, n.global_position.z))
		if n.global_position.y < g + 0.05 and v.y < 0.0:
			if absf(v.y) > 4.0:
				v.y = -v.y * 0.3
				v.x *= 0.5
				v.z *= 0.5
				t["spin"] = float(t["spin"]) * 0.4
			else:
				# Comes to rest lying on its side, like a dropped card.
				n.global_position.y = g + 0.05
				var yaw := n.global_rotation.y
				n.global_transform.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)
				t["rest"] = true
		t["vel"] = v


var lights_on := false
var lamp_level := 1.0
var _lamp_points := PackedVector2Array()
var _lamp_scanned := false


## Ground positions of every street lamp (cached the first time they are asked for).
func lamp_positions() -> PackedVector2Array:
	if not _lamp_scanned:
		_lamp_scanned = true
		for pl in placements:
			if pl["kind"] == "lamp":
				_lamp_points.append(pl["pos"])
	return _lamp_points


## Lamp head positions (ground height + the lamp's 4.1 m).
func lamp_heads() -> PackedVector3Array:
	var out := PackedVector3Array()
	for q in lamp_positions():
		out.append(Vector3(q.x, _ground(q) + 4.1, q.y))
	return out

# --- streaming: scenery is built in chunks of road around the camera and freed behind it ------
const STREAM_R := 320.0
var _chunk_members := {}    # chunk id -> Array of placement indices
var _chunk_center := {}     # chunk id -> Vector2
var _live := {}             # chunk id -> Node3D
var _chunk_fx := {}         # chunk id -> Array of [emitter or light, world position, piece index or -1]
# Popup chunks can contain hundreds of pivots. Prepare them while still
# outside draw range, with a synchronous path for starts and camera cuts.
const STREAM_BATCH := 16
var stream_us := 0
var _pending_chunks: Array[int] = []
var _next_member: Dictionary = {}
var _stream_t := 0.0
var _last_center := Vector2.INF


func _index_chunks() -> void:
	_chunk_members.clear()
	_chunk_center.clear()
	_ppos.resize(placements.size())
	_jitter.resize(placements.size())
	_pgrid.clear()
	for i in placements.size():
		var pl: Dictionary = placements[i]
		var cid := int(float(pl["s"]) / CHUNK)
		if not _chunk_members.has(cid):
			_chunk_members[cid] = []
			_chunk_center[cid] = track.point_at((cid + 0.5) * CHUNK)
		_chunk_members[cid].append(i)
		var p: Vector2 = pl["pos"]
		_ppos[i] = p
		_jitter[i] = float(pl["delay"]) * 0.55
		var key := Vector2i(floori(p.x / PCELL), floori(p.y / PCELL))
		if not _pgrid.has(key):
			_pgrid[key] = PackedInt32Array()
		var arr: PackedInt32Array = _pgrid[key]
		arr.append(i)
		_pgrid[key] = arr


func rebuild_visuals(use_popups: bool) -> void:
	popups = use_popups
	if _content:
		_content.queue_free()
	_content = Node3D.new()
	_content.name = "Content"
	add_child(_content)
	_pool_mmi = null
	_pool_rect.clear()
	_pending_chunks.clear()
	_next_member.clear()
	_live.clear()
	_chunk_fx.clear()
	_rocking.clear()
	_mm_map.clear()
	_active.clear()
	_up.clear()
	_pivots.clear()
	_springs.clear()
	_pivots.resize(placements.size())
	_springs.resize(placements.size())
	if _chunk_members.is_empty():
		_index_chunks()
	var c := _last_center if _last_center != Vector2.INF else track.point_at(track.start_s)
	_stream(c, true)


## Build chunks near the camera, free the ones far away.
func _stream(center: Vector2, all_now := false) -> void:
	_last_center = center
	var built := 0
	for cid in _chunk_members.keys():
		var d: float = (_chunk_center[cid] as Vector2).distance_to(center)
		if d < STREAM_R and not _live.has(cid):
			if built >= 2 and not all_now:
				continue   # spread the work over frames
			var node := Node3D.new()
			_content.add_child(node)
			_live[cid] = node
			_chunk_fx[cid] = []
			if popups and not all_now and d > reach() + CHUNK * 0.5:
				_pending_chunks.append(cid)
				_next_member[cid] = 0
			else:
				_build_chunk(cid)
			built += 1
		elif d > STREAM_R + 140.0 and _live.has(cid):
			_free_chunk(cid)


## Distance beyond which pieces with a far form switch to it (full-detail pieces are always used close to the camera).
func lod_distance() -> float:
	return clampf(draw_distance * 0.4, 32.0, 56.0) * view_lod


## Cockpit and bonnet cameras sit at ground level and look straight down the forest, so they see several times more scenery than
## the high chase cameras at the same distance: the draw distance and the full-detail range shrink to compensate.
var view_reach := 1.0
var view_lod := 1.0


func reach() -> float:
	return draw_distance * view_reach


# Compatibility does not implement visibility-range fades. Only paired meshes
# use the discard variant. Keep the full mesh's existing shadow cutoff.
const OVERLAP := 6.0
var _blend_shader: Shader
var _pairs: Dictionary = {}
var _push_materials: Array[ShaderMaterial] = []


func _detail_material(base: Material, meters: float, batch: bool) -> Material:
	var source := base as ShaderMaterial
	if source == null or source.shader == null or (not _pairs.has(source) and not source.shader.code.contains("#ifdef DETAIL_BLEND")):
		return base
	if _blend_shader == null:
		_blend_shader = Shader.new()
		_blend_shader.code = source.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define DETAIL_BLEND")
	if not _pairs.has(source):
		_pairs[source] = {}
	var variants: Dictionary = _pairs[source]
	var key := Vector2(meters, float(batch))
	if not variants.has(key):
		var mat := source.duplicate() as ShaderMaterial
		mat.shader = _blend_shader
		mat.set_shader_parameter("detail_range", Vector3(meters, OVERLAP, key.y))
		variants[key] = mat
		if source == sway_material:
			_push_materials.append(mat)
	return variants[key]


func update_detail(name_key: StringName, value: Variant) -> void:
	for source: ShaderMaterial in _pairs:
		for mat: ShaderMaterial in _pairs[source].values():
			mat.set_shader_parameter(name_key, value)


func push_detail(v: Vector4) -> void:
	for mat in _push_materials:
		mat.set_shader_parameter("car_push", v)


func set_detail_pair(full: GeometryInstance3D, lite: GeometryInstance3D, bounds: AABB, meters: float, batch := false) -> void:
	var base := full.material_override
	full.material_override = _detail_material(base, meters, batch)
	lite.material_override = _detail_material(base, -meters, batch)
	lite.visibility_range_begin = meters - OVERLAP if base != full.material_override else meters
	# Godot culls by bounds centre. Anchor both ranges at the same origin
	# used by the shader even when the simplified canopy is asymmetric.
	var ext := bounds.position.abs().max(bounds.end.abs())
	full.custom_aabb = AABB(-ext, ext * 2.0)
	lite.custom_aabb = full.custom_aabb


func set_view_scale(reach_scale: float, lod_scale: float) -> void:
	if is_equal_approx(reach_scale, view_reach) and is_equal_approx(lod_scale, view_lod):
		return
	view_reach = reach_scale
	view_lod = lod_scale
	if not popups:
		return
	for i in _pivots.size():
		var pivot: Node3D = _pivots[i]
		if pivot == null or not is_instance_valid(pivot):
			continue
		var kind := str(placements[i]["kind"])
		var info: Dictionary = lib[kind][placements[i]["var"]]
		var fd := far_distance(info, kind)
		var has_far := info.has("far")
		for child in pivot.get_children():
			var mi := child as MeshInstance3D
			if mi == null:
				continue
			match str(mi.get_meta("vr", "")):
				"full", "shadow":
					mi.visibility_range_end = fd if has_far else reach()
					if has_far and mi.get_meta("vr") == "full":
						mi.material_override = _detail_material(_mat_for(kind), fd, false)
				"far":
					var base := _mat_for(kind)
					mi.material_override = _detail_material(base, -fd, false)
					mi.visibility_range_begin = fd - OVERLAP if base != mi.material_override else fd
					mi.visibility_range_end = reach()


## Trees and bushes beyond this swap to their lighter mid form (full detail only right beside the camera).
func mid_distance() -> float:
	return clampf(lod_distance() * 0.45, 12.0, 24.0)


## Buildings swap to their trimmed form much later than small props do, so the change is far too small to see.
func far_distance(info: Dictionary, kind: String) -> float:
	if kind in ["house", "barn", "cabin"] or kind in Pieces.BUILDINGS:
		return clampf(reach() * 0.7, lod_distance(), 90.0)
	return lod_distance()


## Contact shadows: a soft dark pool under each tall prop so it sits on the ground instead of floating on it.
var _contact_mat: ShaderMaterial
var _contact_mesh: PlaneMesh
const NO_CONTACT := ["tape", "post", "tuft", "flowers", "moss", "heather", "fern", "bulrush", "snowbank", "puddle", "bale", "crates", "tent", "_chev_l", "_chev_r", "sign", "marker"]


## Where and how big the pool is, in the piece's own frame: (centre x, centre z, size x, size z), or zero when it gets none.
func _contact_rect(kind: String, info: Dictionary) -> Vector4:
	if info.has("contact"):
		return info["contact"]
	var rect := Vector4.ZERO
	if Settings.fx_level() >= 1 and not kind in NO_CONTACT and float(info.get("h", 0.0)) >= 1.2 and info.has("mesh"):
		var bb: AABB = (info["mesh"] as Mesh).get_aabb()
		var sx := clampf(bb.size.x * 1.6 + 0.6, 0.9, 18.0)
		var sz := clampf(bb.size.z * 1.6 + 0.6, 0.9, 18.0)
		rect = Vector4(bb.position.x + bb.size.x * 0.5, bb.position.z + bb.size.z * 0.5, sx, sz)
	info["contact"] = rect
	return rect


func _contact_resources() -> void:
	if _contact_mat == null:
		_contact_mat = ShaderMaterial.new()
		_contact_mat.shader = preload("res://shaders/contact_shadow.gdshader")
		_contact_mat.render_priority = -1
		_contact_mesh = PlaneMesh.new()
		_contact_mesh.size = Vector2(1, 1)


const SMALL_H := 1.6   # props lower than this (bushes, flowers, small signs) are left out of the rear mirror


## Puts a prop (and its labels, far and shadow forms) on the layer the rear mirror does not draw.
func _mark_small(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).layers = RenderLayers.SMALL_LAYER
	for c in n.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).layers = RenderLayers.SMALL_LAYER


func _advance_stream(center: Vector2) -> void:
	if _pending_chunks.is_empty():
		return
	var nearest := _pending_chunks[0]
	var distance := INF
	for cid in _pending_chunks:
		var d := center.distance_to(_chunk_center[cid])
		if d < distance:
			nearest = cid
			distance = d
	var urgent := distance <= reach() + CHUNK * 0.5
	_build_chunk(nearest, _next_member[nearest], not urgent)


func _build_chunk(cid: int, start := 0, incremental := false) -> void:
	var node: Node3D = _live[cid]
	var members: Array = _chunk_members[cid]
	if popups:
		var end := mini(start + STREAM_BATCH, members.size()) if incremental else members.size()
		for index in range(start, end):
			var i: int = members[index]
			var pl: Dictionary = placements[i]
			var pivot := Node3D.new()
			var p: Vector2 = pl["pos"]
			pivot.position = Vector3(p.x, _ground(p) + 0.02, p.y)
			pivot.rotation.y = pl["out_yaw"]
			var mi := MeshInstance3D.new()
			mi.mesh = _piece_mesh(pl)
			mi.material_override = _mat_for(str(pl["kind"]))
			mi.rotation.y = float(pl["yaw"]) - float(pl["out_yaw"])
			mi.visibility_range_end = reach()
			mi.set_meta("vr", "full")
			var far_info: Dictionary = lib[pl["kind"]][pl["var"]]
			if float(far_info.get("h", 9.0)) < shadow_min_h:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if far_info.has("far"):
				var fd := far_distance(far_info, str(pl["kind"]))
				mi.visibility_range_end = fd
				var fmi := MeshInstance3D.new()
				fmi.mesh = far_info["far"]
				fmi.material_override = _mat_for(str(pl["kind"]))
				fmi.rotation.y = mi.rotation.y
				fmi.visibility_range_begin = fd
				fmi.visibility_range_end = reach()
				fmi.set_meta("vr", "far")
				fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				set_detail_pair(mi, fmi, mi.mesh.get_aabb().merge(fmi.mesh.get_aabb()), fd)
				pivot.add_child(fmi)
			if far_info.has("mid"):
				var md := mid_distance()
				var far_end: float = float(mi.visibility_range_end)
				mi.visibility_range_end = md
				var mmi_mid := MeshInstance3D.new()
				mmi_mid.mesh = far_info["mid"]
				mmi_mid.material_override = _mat_for(str(pl["kind"]))
				mmi_mid.rotation.y = mi.rotation.y
				mmi_mid.visibility_range_begin = md
				mmi_mid.visibility_range_end = far_end
				if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					mmi_mid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pivot.add_child(mmi_mid)
			if far_info.has("shadow") and bool(Settings.g("dbg_shadow_proxy")) and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				# The detailed mesh draws only on screen; its shadow comes from the simplified copy.
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var smi := MeshInstance3D.new()
				smi.mesh = far_info["shadow"]
				smi.custom_aabb = mi.custom_aabb
				smi.material_override = _mat_for(str(pl["kind"]))
				smi.rotation.y = mi.rotation.y
				smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				smi.visibility_range_end = mi.visibility_range_end
				smi.set_meta("vr", "shadow")
				pivot.add_child(smi)
			pivot.add_child(mi)
			# The soft contact pool under each prop is drawn by one shared MultiMesh (_pool_step), not one node per piece.
			_pool_rect[i] = _contact_rect(str(pl["kind"]), far_info)
			_make_labels(mi, lib[pl["kind"]][pl["var"]], pl.get("text", ""))
			if float(far_info.get("h", 9.0)) < SMALL_H:
				_mark_small(pivot)
			pivot.rotation.x = PI * 0.5
			pivot.visible = false
			node.add_child(pivot)
			var sp := FlapSpring.new(float(lib[pl["kind"]][pl["var"]]["size"]), randf_range(-1.0, 1.0))
			sp.reset(0.0)
			_pivots[i] = pivot
			_springs[i] = sp
		_make_fx(members, node, _chunk_fx[cid], start, end)
		if end < members.size():
			_next_member[cid] = end
			return
		_pending_chunks.erase(cid)
		_next_member.erase(cid)
	else:
		var groups := {}
		for i in members:
			if broken.has(i):
				continue
			var pl: Dictionary = placements[i]
			var key := "%s|%d" % [pl["kind"], pl["var"]]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(i)
		for key in groups.keys():
			var arr: Array = groups[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _piece_mesh(placements[arr[0]])
			var group_info: Dictionary = lib[placements[arr[0]]["kind"]][placements[arr[0]]["var"]]
			mm.use_custom_data = group_info.has("far")
			# Compatibility can multiply vertex colours by black if a custom
			# instance stream is present without an explicit colour stream.
			mm.use_colors = mm.use_custom_data
			mm.instance_count = arr.size()
			var center := Vector3.ZERO
			for i in arr:
				var p: Vector2 = placements[i]["pos"]
				center += Vector3(p.x, _ground(p), p.y)
			center /= arr.size()
			for k in arr.size():
				var pl: Dictionary = placements[arr[k]]
				var p: Vector2 = pl["pos"]
				var t := Transform3D(Basis(Vector3.UP, float(pl["yaw"])), Vector3(p.x, _ground(p) + 0.02, p.y) - center)
				mm.set_instance_transform(k, t)
				if mm.use_custom_data:
					mm.set_instance_color(k, Color.WHITE)
					mm.set_instance_custom_data(k, Color(t.origin.x, t.origin.y, t.origin.z))
				_mm_map[int(arr[k])] = [mm, k]
				if lib[pl["kind"]][pl["var"]].has("labels"):
					var holder := Node3D.new()
					node.add_child(holder)
					holder.transform = Transform3D(t.basis, center + t.origin)
					_make_labels(holder, lib[pl["kind"]][pl["var"]], pl.get("text", ""))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = _mat_for(str(placements[arr[0]]["kind"]))
			mmi.position = center
			mmi.visibility_range_end = draw_distance + CHUNK * 0.5
			if float(group_info.get("h", 9.0)) < shadow_min_h:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var gfd := far_distance(group_info, str(placements[arr[0]]["kind"]))
			if group_info.has("far"):
				mmi.visibility_range_end = gfd
				var fmm := MultiMesh.new()
				fmm.transform_format = MultiMesh.TRANSFORM_3D
				fmm.mesh = group_info["far"]
				fmm.use_custom_data = true
				fmm.use_colors = true
				fmm.instance_count = arr.size()
				for fk in arr.size():
					fmm.set_instance_transform(fk, mm.get_instance_transform(fk))
					fmm.set_instance_color(fk, Color.WHITE)
					fmm.set_instance_custom_data(fk, mm.get_instance_custom_data(fk))
					_mm_map[int(arr[fk])].append(fmm)
				var fmi2 := MultiMeshInstance3D.new()
				fmi2.multimesh = fmm
				fmi2.material_override = _mat_for(str(placements[arr[0]]["kind"]))
				fmi2.position = center
				fmi2.visibility_range_begin = gfd
				fmi2.visibility_range_end = draw_distance + CHUNK * 0.5
				fmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if float(group_info.get("h", 9.0)) < SMALL_H:
					fmi2.layers = RenderLayers.SMALL_LAYER
				set_detail_pair(mmi, fmi2, mm.get_aabb().merge(fmm.get_aabb()), gfd, true)
				node.add_child(fmi2)
			if float(group_info.get("h", 9.0)) < SMALL_H:
				_mark_small(mmi)
			node.add_child(mmi)
			var grect := _contact_rect(str(placements[arr[0]]["kind"]), group_info)
			if grect.z > 0.0:
				_contact_resources()
				var cmm := MultiMesh.new()
				cmm.transform_format = MultiMesh.TRANSFORM_3D
				cmm.mesh = _contact_mesh
				cmm.instance_count = arr.size()
				for ck in arr.size():
					_mm_map[int(arr[ck])].append(cmm)
					var tb := mm.get_instance_transform(ck)
					var cb := tb.basis * Basis.from_scale(Vector3(grect.z, 1.0, grect.w))
					cmm.set_instance_transform(ck, Transform3D(cb, tb.origin + tb.basis * Vector3(grect.x, -0.008, grect.y)))
				var cmi := MultiMeshInstance3D.new()
				cmi.multimesh = cmm
				cmi.material_override = _contact_mat
				cmi.position = center
				cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cmi.visibility_range_end = 90.0
				cmi.layers = RenderLayers.SMALL_LAYER
				node.add_child(cmi)
		_make_fx(members, node, _chunk_fx[cid], 0, members.size())


## One draw call for every contact pool in view: the pools follow the standing pieces near the player.
func _pool_step(center: Vector2) -> void:
	_contact_resources()
	if _pool_mmi == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _contact_mesh
		mm.instance_count = POOL_SLOTS
		mm.visible_instance_count = 0
		_pool_mmi = MultiMeshInstance3D.new()
		_pool_mmi.multimesh = mm
		_pool_mmi.material_override = _contact_mat
		_pool_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pool_mmi.layers = RenderLayers.SMALL_LAYER
		_pool_mmi.extra_cull_margin = 4000.0   # instances are scattered over the whole stage; never cull the batch as one box
		_content.add_child(_pool_mmi)
	var mm := _pool_mmi.multimesh
	if not bool(Settings.g("dbg_pools")):
		mm.visible_instance_count = 0
		return
	var n := 0
	var r2 := POOL_RANGE * POOL_RANGE
	for i: int in _up.keys():
		if n >= POOL_SLOTS:
			break
		if not _pool_rect.has(i) or broken.has(i) or _springs[i] == null:
			continue
		var cr: Vector4 = _pool_rect[i]
		if cr.z <= 0.0:
			continue
		var p: Vector2 = _ppos[i]
		if p.distance_squared_to(center) > r2:
			continue
		var grow := clampf((_springs[i] as FlapSpring).p, 0.0, 1.0)
		if grow < 0.4:
			continue
		var yaw := float(placements[i]["yaw"])
		var bs := Basis(Vector3.UP, yaw)
		var pv: Node3D = _pivots[i]
		var origin := Vector3(p.x, pv.position.y, p.y) + bs * Vector3(cr.x, 0.012, cr.y)
		mm.set_instance_transform(n, Transform3D(bs * Basis.from_scale(Vector3(cr.z * grow, 1.0, cr.w * grow)), origin))
		n += 1
	mm.visible_instance_count = n


func _free_chunk(cid: int) -> void:
	_pending_chunks.erase(cid)
	_next_member.erase(cid)
	for i in _chunk_members[cid]:
		_pivots[i] = null
		_springs[i] = null
		_pool_rect.erase(i)
		_up.erase(i)
		_active.erase(i)
		_rocking.erase(i)
		_mm_map.erase(i)
	(_live[cid] as Node3D).queue_free()
	_live.erase(cid)
	_chunk_fx.erase(cid)


## Chimney smoke for houses and working lamps (at dusk and night) in a chunk.
func _make_fx(members: Array, node: Node3D, out: Array, start: int, end: int) -> void:
	for index in range(start, end):
		var i: int = members[index]
		var pl: Dictionary = placements[i]
		var info: Dictionary = lib[pl["kind"]][pl["var"]]
		if lights_on and pl["kind"] == "lamp":
			var lp: Vector2 = pl["pos"]
			var ol := OmniLight3D.new()
			var sodium: bool = str(stage_def.get("loc_id", "")) in ["harbour", "cliffs", "canyon"]
			ol.light_color = Color("#ffa850") if sodium else Color("#ffd9a8")
			ol.set_meta("faulty", int(lp.x * 7.0 + lp.y * 3.0) % 9 == 0)
			ol.set_meta("phase", fmod(lp.x * 0.37 + lp.y * 0.21, 6.28))
			ol.light_energy = 1.2
			Stage.configure_local_light(ol)
			ol.omni_range = 12.0
			ol.omni_attenuation = 1.2
			ol.position = Vector3(lp.x, _ground(lp) + 3.6, lp.y)
			ol.visible = false
			node.add_child(ol)
			if LightHalo.enabled():
				ol.add_child(LightHalo.street(ol.light_color.lightened(0.15), 3.6, 4.5, 0.9))
			out.append([ol, ol.position, -1])
			continue
		if lights_on and info.has("windows") and LightHalo.enabled():
			# Lit windows give off a soft warm glow.
			var wl: Array = info["windows"]
			var wp: Vector2 = pl["pos"]
			var wxf := Transform3D(Basis(Vector3.UP, float(pl["yaw"])), Vector3(wp.x, _ground(wp), wp.y))
			var wrng := RandomNumberGenerator.new()
			wrng.seed = int(wp.x * 31.0 + wp.y * 17.0)
			for wi in mini(wl.size(), 5):
				if wrng.randf() < 0.28:
					continue   # nobody is home behind this one
				var roll := wrng.randf()
				var halo := LightHalo.make_window(wrng.randf_range(1.3, 1.9), 0 if roll < 0.55 else (1 if roll < 0.72 else (2 if roll < 0.9 else 3)))
				var wlocal: Vector3 = wl[wi]
				var wkind := 0 if roll < 0.55 else (1 if roll < 0.72 else (2 if roll < 0.9 else 3))
				# The same light falls on the ground outside: a pool a couple of metres out from the wall.
				var out_dir := Vector2(wlocal.x, wlocal.z)
				out_dir = out_dir.normalized() if out_dir.length() > 0.6 else Vector2(0, 1)
				var spill := LightHalo.window_spill(3.4, wkind)
				var spill_local := Vector3(wlocal.x + out_dir.x * 2.3, 0.1, wlocal.z + out_dir.y * 2.3)
				if popups and _pivots[i] != null:
					(_pivots[i] as Node3D).get_child(0).add_child(halo)
					halo.position = wlocal
					(_pivots[i] as Node3D).get_child(0).add_child(spill)
					spill.position = spill_local
				else:
					node.add_child(halo)
					halo.position = wxf * wlocal
					node.add_child(spill)
					spill.position = wxf * spill_local
		if lights_on and info.has("beacon") and Settings.fx_level() >= 1:
			# A lighthouse lamp: glowing core and two beams sweeping round, as on the headland lighthouses.
			var bp: Vector2 = pl["pos"]
			var blocal: Vector3 = info["beacon"]
			var bworld := Transform3D(Basis(Vector3.UP, float(pl["yaw"])), Vector3(bp.x, _ground(bp), bp.y)) * blocal
			var bc := LightHalo.beacon()
			bc.set_meta("phase", fmod(bp.x * 0.37 + bp.y * 0.21, 6.28))
			if popups and _pivots[i] != null:
				(_pivots[i] as Node3D).get_child(0).add_child(bc)
				bc.position = blocal
				out.append([bc, bworld, i])
			else:
				node.add_child(bc)
				bc.position = bworld
				out.append([bc, bworld, -1])
		if info.has("sails"):
			var sp: Vector2 = pl["pos"]
			var smi := MeshInstance3D.new()
			smi.mesh = info["sails"]
			smi.material_override = material
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			smi.visibility_range_end = draw_distance + CHUNK * 0.5
			smi.set_meta("yaw", float(pl["yaw"]))
			smi.set_meta("phase", fmod(sp.x * 0.37 + sp.y * 0.21, 6.28))
			var slocal: Vector3 = info["sails_pos"]
			var sworld := Transform3D(Basis(Vector3.UP, float(pl["yaw"])), Vector3(sp.x, _ground(sp), sp.y)) * slocal
			if popups and _pivots[i] != null:
				(_pivots[i] as Node3D).get_child(0).add_child(smi)
				smi.position = slocal
				smi.set_meta("local", true)
				out.append([smi, sworld, i])
			else:
				node.add_child(smi)
				smi.position = sworld
				out.append([smi, sworld, -1])
		if not info.has("chimney"):
			continue
		var p: Vector2 = pl["pos"]
		var local: Vector3 = info["chimney"]
		var em := Puffs.make("chimney", Color("#d8d6d2"))
		em.emitting = false
		var world := Transform3D(Basis(Vector3.UP, float(pl["yaw"])), Vector3(p.x, _ground(p), p.y)) * local
		if popups and _pivots[i] != null:
			(_pivots[i] as Node3D).get_child(0).add_child(em)
			em.position = local
			out.append([em, world, i])
		else:
			node.add_child(em)
			em.position = world
			out.append([em, world, -1])


## Chimneys only smoke near the camera (and only once their house has unfolded).
func update_chimneys(center: Vector2, radius: float) -> void:
	var tt := float(Time.get_ticks_msec()) * 0.001
	var lit := lamp_level > 0.01 and bool(Settings.g("scene_lights"))
	for cid: Variant in _chunk_fx:
		var fx: Array = _chunk_fx[cid]
		for c in fx:
			if not is_instance_valid(c[0]):
				continue
			var wp: Vector3 = c[1]
			var dd := Vector2(wp.x, wp.z).distance_to(center)
			if (c[0] as Node).has_meta("sweep"):
				# Lighthouse lamp: the beams turn, and the whole lamp shows only while it is dark enough and the tower is in range.
				var bn := c[0] as Node3D
				bn.visible = dd < draw_distance + 260.0 and lamp_level > 0.01
				(bn.get_meta("sweep") as Node3D).rotation.y = tt * 0.7 + float(bn.get_meta("phase", 0.0))
				continue
			if c[0] is MeshInstance3D:
				# Windmill sails turn slowly while the mill is near enough to see.
				var sm := c[0] as MeshInstance3D
				if dd < draw_distance + 40.0:
					var ang := tt * 0.7 + float(sm.get_meta("phase", 0.0))
					var spin := Basis(Vector3.BACK, ang)
					sm.basis = spin if sm.get_meta("local", false) else Basis(Vector3.UP, float(sm.get_meta("yaw", 0.0))) * spin
			elif c[0] is CPUParticles3D:
				var up: bool = c[2] < 0 or (_springs[c[2]] != null and (_springs[c[2]] as FlapSpring).p > 0.9)
				(c[0] as CPUParticles3D).emitting = dd < radius + 50.0 and up
			else:
				var lamp := c[0] as OmniLight3D
				# Lamps are always on while their chunk exists (the chunk edge is past the draw distance): no lights switching on as you approach.
				lamp.visible = lit and dd < draw_distance + 60.0
				if not lamp.visible:
					continue
				var hum := 1.0 + 0.03 * sin(tt * 4.0 + float(lamp.get_meta("phase", 0.0)))
				var faulty := bool(lamp.get_meta("faulty", false))
				if faulty:
					# a tired lamp: stutters out for a moment every few seconds
					var cyc := fmod(tt * 0.35 + float(lamp.get_meta("phase", 0.0)), 1.0)
					hum *= 0.25 if (cyc > 0.86 and int(tt * 18.0) % 3 != 0) else 1.0
				Stage.set_fixture_energy(lamp, 1.2 * lamp_level * hum)
				if not faulty:
					continue
				for ch in lamp.get_children():
					if ch is Node3D:
						(ch as Node3D).visible = hum > 0.5


## Ground height under a piece (pieces beside the road stand on the landscape).
func _ground(p: Vector2) -> float:
	return track.terrain.height(p) if track.terrain else 0.0


func _piece_mesh(pl: Dictionary) -> Mesh:
	return lib[pl["kind"]][pl["var"]]["mesh"]


## Pop-ups follow what the camera sees: every piece within `radius` of the view centre unfolds
## (staggered by a per-piece jitter so they rise in waves as they come into view) and folds
## back down once it is well out of view.
func update(center: Vector2, radius: float, dt: float) -> void:
	_shake_step(dt)
	_stream_t -= dt
	stream_us = 0
	if _stream_t <= 0.0 or not _pending_chunks.is_empty():
		var begin := Time.get_ticks_usec()
		if _stream_t <= 0.0:
			_stream_t = 0.25
			_stream(center)
		_advance_stream(center)
		stream_us = Time.get_ticks_usec() - begin
	update_chimneys(center, radius)
	if not popups:
		return
	var rose := 0
	var reach := ceili((radius + 2.0) / PCELL)
	var c := Vector2i(floori(center.x / PCELL), floori(center.y / PCELL))
	for dx in range(-reach, reach + 1):
		for dy in range(-reach, reach + 1):
			var key := Vector2i(c.x + dx, c.y + dy)
			if not _pgrid.has(key):
				continue
			for i in _pgrid[key]:
				if _up.has(i) or broken.has(i) or _springs[i] == null:
					continue
				if _ppos[i].distance_to(center) < radius - _jitter[i]:
					_up[i] = true
					(_springs[i] as FlapSpring).set_target(1.0)
					_active[i] = true
					rose += 1
	var down_r := radius + 14.0
	for i in _up.keys():
		if _springs[i] == null:
			_up.erase(i)
		elif _ppos[i].distance_to(center) > down_r:
			_up.erase(i)
			(_springs[i] as FlapSpring).set_target(0.0)
			_active[i] = true
	for i in _active.keys():
		if _springs[i] == null:
			_active.erase(i)
			continue
		var sp: FlapSpring = _springs[i]
		var p := sp.step(dt * FlapSpring.SCENERY_TIME_SCALE)
		var pv: Node3D = _pivots[i]
		pv.rotation.x = (1.0 - p) * PI * 0.5
		pv.visible = p > 0.01 and not broken.has(i)
		if sp.at_rest:
			_active.erase(i)
	_pool_t -= dt
	if _pool_t <= 0.0:
		_pool_t = 0.1
		_pool_step(center)
	if rose > 0:
		Sfx.flap(-20.0 + minf(rose, 6.0))
