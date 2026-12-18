class_name Pieces
extends RefCounted
## The scenery kit: every prop is cut and folded card, printed as a layered collage (3-5 inks, a
## lighter lit-side layer, an ornament), built from PaperKit cards. Each returns
## {mesh, r (collision radius), solid, h (height), size (flap size 0..1)}.

const SKIN := [Color("#e8c4a0"), Color("#c99470"), Color("#8f5f42"), Color("#f0d2b4")]
## Fictional sponsors (no real brands).
const SPONSORS := [["Polyform Studio", "#c8553d", "#efe3c8"], ["Paper Rally", "#2b2b2b", "#e8b04a"], ["REPOSHELF.CO.UK", "#3f6fa8", "#efe3c8"],
	["PLASMORA", "#2f8a8a", "#efe3c8"], ["MARBLIX", "#e8b04a", "#2b2b2b"], ["MARBLIX", "#efe3c8", "#c8553d"]]
const CLOTHES := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a"), Color("#7a3b3b"), Color("#e2763a"), Color("#5f7f4a")]


## Blender-built plants (assets/props/<name>.glb) that add variety to the procedural kinds. Each entry:
## [glb name, collision radius, height, solid, locations (empty = everywhere)].
## Parked vehicles (Blender): kind -> [[glb name, collision radius, height], ...]. Placed only where a location lists the kind.
const VEHICLES := {
	"tractor": [["tractor_vintage_0", 1.9, 3.0], ["tractor_vintage_1", 1.9, 3.0], ["tractor_modern_0", 2.2, 3.9], ["tractor_modern_1", 2.2, 3.9]],
	"trailer_rig": [["trailer_rig_0", 4.2, 3.9], ["trailer_rig_1", 4.2, 3.9]],
	"lorry": [["lorry_0", 3.2, 3.0], ["lorry_1", 3.2, 3.0]],
	"van": [["van_yellow_0", 2.6, 2.9], ["van_yellow_1", 2.6, 2.9], ["van_white_0", 3.1, 2.9], ["van_white_1", 3.1, 2.9]],
	"van_wreck": [["van_rusty_0", 2.5, 2.8], ["van_rusty_1", 2.5, 2.8]],
}

const GLB_POOL := {
	"tree": [["tree_oak", 0.55, 5.4, true, ["meadow", "autumn", "lakes", "moor"]], ["tree_willow", 0.5, 5.3, true, ["meadow", "autumn", "lakes"]],
		["tree_poplar", 0.4, 8.6, true, ["meadow", "autumn", "harbour"]], ["tree_cypress", 0.4, 6.6, true, ["harbour", "cliffs", "canyon", "gorge"]],
		["tree_olive", 0.5, 3.8, true, ["harbour", "cliffs", "canyon", "gorge"]], ["tree_palm", 0.35, 8.8, true, ["harbour", "cliffs", "canyon"]]],
	"bush": [["bush_gorse", 0.7, 1.3, true, ["moor", "cliffs", "meadow", "pinewood"]]],
	"flowers": [["flowers_lavender", 0.7, 1.0, false, ["meadow", "cliffs", "autumn"]], ["flowers_sunflower", 0.6, 2.0, false, ["meadow", "autumn", "cliffs"]]],
	"bulrush": [["bulrush_reeds", 0.5, 2.3, false, ["moor", "harbour"]]],
	"fern": [["fern_bracken", 0.8, 1.2, false, ["autumn", "pinewood", "taiga"]]],
	"cactus": [["cactus_saguaro", 0.45, 4.0, true, ["canyon"]], ["cactus_barrel", 0.55, 0.9, true, ["canyon"]], ["cactus_agave", 0.6, 2.7, false, ["canyon"]],
		["cactus_pear", 0.5, 1.9, true, ["canyon"]]],
	"tuft": [["tuft_scrub", 0.45, 0.9, false, ["canyon", "gorge"]]],
	"rock": [["rock_boulders_grey", 1.3, 1.5, true, ["moor", "alpine", "taiga", "lakes", "pinewood", "cliffs", "meadow", "autumn"]],
		["rock_boulders_grey_1", 1.3, 1.5, true, ["moor", "alpine", "taiga", "lakes", "pinewood", "cliffs", "meadow", "autumn"]],
		["rock_boulders_grey_2", 1.3, 1.5, true, ["moor", "alpine", "taiga", "lakes", "pinewood", "cliffs", "meadow", "autumn"]],
		["rock_outcrop_grey", 2.2, 6.0, true, ["moor", "alpine", "taiga", "lakes", "pinewood", "cliffs"]],
		["rock_boulders_red", 1.3, 1.5, true, ["canyon", "gorge"]],
		["rock_boulders_red_1", 1.3, 1.5, true, ["canyon", "gorge"]],
		["rock_boulders_red_2", 1.3, 1.5, true, ["canyon", "gorge"]],
		["rock_outcrop_red", 2.2, 6.0, true, ["canyon", "gorge"]]],
}
## Kinds whose procedural look does not suit these locations: only the glb plants are used there.
const GLB_ONLY := {"tree": ["harbour", "cliffs", "canyon", "gorge"]}


static func vehicle(kind: String, variant: int) -> Dictionary:
	var list: Array = VEHICLES[kind]
	var e: Array = list[variant % list.size()]
	var m := PropLib.mesh(e[0])
	if m == null:
		return {}
	return {"mesh": m, "r": float(e[1]), "solid": true, "h": float(e[2]), "size": 0.6}


static func glb_pool(kind: String, region: String) -> Array:
	var out: Array = []
	if not GLB_POOL.has(kind) or not PropLib.enabled:
		return out
	for e: Array in GLB_POOL[kind]:
		if (e[4] as Array).is_empty() or region in (e[4] as Array):
			if PropLib.mesh(e[0]) != null:
				out.append(e)
	return out


## How many variants the library builds for a kind in a location: the procedural ones plus up to four glb plants.
static func variant_count(kind: String, region: String, default_count: int) -> int:
	var pool := glb_pool(kind, region)
	if pool.is_empty():
		return default_count
	if GLB_ONLY.has(kind) and region in GLB_ONLY[kind]:
		return mini(pool.size(), 4)
	return default_count + mini(pool.size(), 4)


static func _glb_variant(kind: String, variant: int, default_count: int, region: String) -> Dictionary:
	var pool := glb_pool(kind, region)
	if pool.is_empty():
		return {}
	var only: bool = GLB_ONLY.has(kind) and region in GLB_ONLY[kind]
	var idx := variant if only else variant - default_count
	if idx < 0:
		return {}
	var e: Array = pool[idx % pool.size()]
	return {"species": e[0], "mesh": PropLib.mesh(e[0]), "r": float(e[1]), "solid": bool(e[3]), "h": float(e[2]), "size": 0.45 if bool(e[3]) else 0.3}


static func make(kind: String, pal: Dictionary, seed_v: int, variant := 0, region := "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	if VEHICLES.has(kind):
		var vh := vehicle(kind, variant)
		if not vh.is_empty():
			return vh
		return crates(pal, rng)
	var glb := _glb_variant(kind, variant, 3, region)
	if not glb.is_empty():
		return glb
	match kind:
		"pine": return pine(pal, rng, false)
		"pine_snow": return pine(pal, rng, true)
		"tree": return tree(pal, rng)
		"birch": return birch(pal, rng)
		"bush": return bush(pal, rng)
		"tuft": return tuft(pal, rng, false)
		"flowers": return tuft(pal, rng, true)
		"fern": return fern(pal, rng)
		"bulrush": return bulrush(pal, rng)
		"heather": return heather(pal, rng)
		"rock": return rock(pal, rng)
		"moss": return moss(pal, rng)
		"mesa": return mesa(pal, rng)
		"cactus": return cactus(pal, rng)
		"house": return house(pal, rng, false, variant, region)
		"cabin": return house(pal, rng, true, variant, region)
		"vine_row": return vine_row(pal, rng)
		"wood_store", "net_shed": return open_shed(pal, rng, kind == "net_shed")
		"barn": return barn(pal, rng, variant)
		"bale": return bale(pal, rng)
		"logs": return logs(pal, rng)
		"tent": return tent(pal, rng)
		"crates": return crates(pal, rng)
		"lamp": return lamp(pal, rng)
		"snowbank": return snowbank(pal, rng)
		"spectators": return spectators(pal, rng)
		"post": return marker_post(pal, rng)
		"banner": return banner(rng)
		"board": return billboard(rng)
		"gate_fence": return gate_fence(pal)
		"warn": return warn_sign(rng)
		"km": return km_board(rng)
		"flag": return feather_flag(rng)
		"tape": return tape(pal, rng)
		"farmhouse", "windmill", "church", "chalet", "cottage", "adobe", "silo", "terrace", "inn", "watchtower", "stone_barn", "dutch_barn", "water_tower", "lighthouse", "market_stall", "granary":
			return glb_building(kind, variant, pal, rng, region)
	return bush(pal, rng)


## Building types built in Blender (assets/props/<kind>_<colourway>.glb), so locations get different skylines.
## Falls back to the paper-box house when the glb is missing.
const BUILDINGS := ["farmhouse", "windmill", "church", "chalet", "cottage", "adobe", "silo", "terrace",
	"inn", "watchtower", "stone_barn", "dutch_barn", "water_tower", "lighthouse", "market_stall", "granary"]
# kind: [footprint radius, height, chimney position or null]
const BUILDING_INFO := {
	"farmhouse": [4.6, 7.0, Vector3(-2.4, 7.4, 0.0)], "windmill": [3.0, 10.0, null], "church": [4.6, 17.0, null],
	"chalet": [4.4, 6.0, Vector3(2.4, 6.6, 0.8)], "cottage": [3.2, 5.0, Vector3(2.2, 5.0, 0.4)],
	"adobe": [4.4, 5.0, null], "silo": [2.6, 10.5, null], "terrace": [7.2, 6.5, Vector3(0.9, 6.5, 0.8)],
	"inn": [4.8, 7.5, Vector3(3.6, 8.7, 0.4)], "watchtower": [2.4, 11.0, null], "stone_barn": [4.2, 5.2, null], "dutch_barn": [4.2, 7.0, null],
	"water_tower": [2.6, 11.5, null], "lighthouse": [3.0, 17.5, null], "market_stall": [1.8, 3.0, null], "granary": [2.6, 4.0, null],
}


static func glb_building(kind: String, variant: int, pal: Dictionary, rng: RandomNumberGenerator, region: String) -> Dictionary:
	var m := PropLib.mesh("%s_%d" % [kind, variant % 2])
	if m == null:
		return house(pal, rng, false, variant, region)
	var info: Array = BUILDING_INFO[kind]
	var out := {"mesh": m, "r": float(info[0]), "solid": true, "h": float(info[1]), "size": 0.7}
	if info[2] != null:
		out["chimney"] = info[2]
	if kind == "lighthouse":
		out["beacon"] = Vector3(0.0, 14.05, 0.0)   # the lamp: a glowing core and sweeping beams at dusk and night
	if kind == "windmill":
		var sails := PropLib.mesh("windmill_sails_%d" % (variant % 2))
		if sails != null:
			out["sails"] = sails
			out["sails_pos"] = Vector3(0.0, 7.0, -2.05)
	return out


## A flat lobed crown lying across the top of a slotted tree, so overhead views read as foliage
## rather than an X of two cards.
static func _crown(b: PaperKit.Builder, r: float, y: float, col: Color, col2: Color, seed_v: int) -> void:
	var lay := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, y, 0))
	b.card(PaperKit.blob(r, 0, 0, 6, 0.12, seed_v, 22), lay, col, {"thick": 0.05, "edge": 0.04, "lip": 0.05})
	b.card(PaperKit.blob(r * 0.6, -r * 0.15, r * 0.12, 5, 0.14, seed_v + 1, 18), lay * Transform3D(Basis(), Vector3(0, 0, 0.04)), col2, {"thick": 0.02, "edge": 0.03, "lip": 0.0})


## A very cheap stand-in used beyond the near range: two crossed flat cards with the piece's outline and main
## colours (a pine is about 5,700 triangles close up and about 40 here). Returns null for pieces with no far form.
static func far_mesh(kind: String, pal: Dictionary, info: Dictionary) -> Mesh:
	if kind in ["house", "barn", "cabin"] or kind in BUILDINGS:
		# Buildings keep their own walls, roof and colours: only the small trim is dropped, so the swap is hard to spot.
		return area_lod(info["mesh"], 0.05)
	if kind in ["rock", "logs"]:
		# Keep the real shape (it was a plain box, which showed as a cube from the high camera). The threshold is low enough to
		# keep the dark cut edges of a rock and the ring on each log end, which is what the eye notices when it swaps.
		return area_lod(info["mesh"], 0.006 if kind == "logs" else 0.004)
	if not kind in ["pine", "pine_snow", "tree", "birch", "bush", "house", "barn", "cabin"]:
		return null
	var b := PaperKit.Builder.new(5)
	var h: float = float(info.get("h", 5.0))
	var r: float = float(info.get("r", 1.0))
	var snow := kind == "pine_snow"
	for k in 2:
		var xf := _y(k * PI * 0.5)
		match kind:
			"pine", "pine_snow":
				var w := h * 0.5
				b.card(PaperKit.rect(w * 0.15, h * 0.3), xf, pal["trunk"], {"thick": 0.06, "edge": 0.0, "lip": 0.0})
				var cone := PackedVector2Array([Vector2(-w * 0.5, h * 0.2), Vector2(w * 0.5, h * 0.2), Vector2(w * 0.3, h * 0.55), Vector2(w * 0.38, h * 0.55),
					Vector2(w * 0.16, h * 0.82), Vector2(0, h)])
				var cone_l := PackedVector2Array([Vector2(0, h)])
				for q in range(cone.size() - 2, -1, -1):
					cone_l.append(Vector2(-cone[q].x, cone[q].y))
				var full := PackedVector2Array()
				full.append_array(cone)
				for q in range(cone_l.size() - 2, 0, -1):
					full.append(cone_l[q])
				b.card(full, xf, pal["f_dark"], {"thick": 0.06, "edge": 0.0, "lip": 0.0})
				# The same lit layers (and snow caps) as the full-detail pine, as plain triangles: without them the tree changed
				# colour, and lost its snow, at the moment it swapped to the full mesh.
				for t in 3:
					var y0 := h * (0.2 + t * 0.24)
					var tw := w * (1.0 - t * 0.24)
					var th := h * (0.4 - t * 0.04)
					var lit := PackedVector2Array([Vector2(-tw * 0.4, y0 + th * 0.1), Vector2(tw * 0.28, y0 + th * 0.1), Vector2(-tw * 0.06, y0 + th * 0.8)])
					for side in [1.0, -1.0]:
						b.card(lit, xf * Transform3D(Basis(), Vector3(0, 0, 0.105 * side)), pal["f_mid"], {"thick": 0.03, "edge": 0.0, "lip": 0.0})
					if snow:
						var cap := PackedVector2Array([Vector2(-tw * 0.26, y0 + th * 0.58), Vector2(tw * 0.26, y0 + th * 0.58), Vector2(0, y0 + th)])
						for side in [1.0, -1.0]:
							b.card(cap, xf * Transform3D(Basis(), Vector3(0, 0, 0.14 * side)), Color("#f3f4f7"), {"thick": 0.03, "edge": 0.0, "lip": 0.0})
			"tree", "birch":
				# Same crown size, height and layering as the full tree (r above is only its collision radius): a smaller
				# ball on a thin stick made trees visibly grow when they swapped to the full mesh.
				var cr: float = float(info.get("crown_r", r))
				var cy: float = float(info.get("crown_y", h * 0.7))
				var bir := kind == "birch"
				var sq := 1.35 if bir else 1.0
				# Spring blossom is rolled per tree, so the far copy follows that roll instead of the season.
				var in_bloom := not bir and bool(info.get("blossom", false))
				var c_base: Color = pal["f_mid"] if bir else (Color(pal["blossom"]).lightened(0.05) if in_bloom else pal["f_dark"])
				var c_lit: Color = pal["f_light"] if bir else (pal["blossom"] if in_bloom else pal["f_mid"])
				b.card(PaperKit.rect(cr * (0.3 if bir else 0.28), cy + cr * (0.4 if bir else 0.2)), xf, pal["trunk"], {"thick": 0.06, "edge": 0.0, "lip": 0.0})
				b.card(PaperKit.blob(cr, 0.0, cy, 6 if bir else 7, 0.11, 5 + k, 14, sq), xf, c_base, {"thick": 0.06, "edge": 0.0, "lip": 0.0})
				var lit := PaperKit.blob(cr * 0.6, -cr * 0.18, cy + cr * (0.3 if bir else 0.2), 5, 0.12, 9 + k, 10, 1.3 if bir else 1.0)
				for side in [1.0, -1.0]:
					b.card(lit, xf * Transform3D(Basis(), Vector3(0, 0, 0.105 * side)), c_lit, {"thick": 0.03, "edge": 0.0, "lip": 0.0})
				if k == 0:
					# The flat crown seen from above, as in the full tree.
					var lay := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, cy + cr * (0.2 if bir else 0.15), 0))
					var top_c: Color = pal["f_mid"] if bir else pal["f_dark"]
					b.card(PaperKit.blob(cr * (0.75 if bir else 0.8), 0, 0, 6, 0.12, 21, 12), lay, top_c, {"thick": 0.05, "edge": 0.0, "lip": 0.0})
					b.card(PaperKit.blob(cr * 0.5, -cr * 0.1, cr * 0.1, 5, 0.14, 22, 10), lay * Transform3D(Basis(), Vector3(0, 0, 0.05)), pal["f_light"] if bir else pal["f_mid"], {"thick": 0.02, "edge": 0.0, "lip": 0.0})
			"bush":
				var br: float = float(info.get("crown_r", r))
				var base := PaperKit.blob(br, 0.0, br * 0.55, 5, 0.14, 5 + k, 12, 0.75)
				for i in base.size():
					base[i].y = maxf(base[i].y, 0.0)
				b.card(base, xf, pal["f_dark"], {"thick": 0.05, "edge": 0.0, "lip": 0.0})
				var blit := PaperKit.blob(br * 0.6, -br * 0.15, br * 0.7, 4, 0.14, 9 + k, 10, 0.75)
				for side in [1.0, -1.0]:
					b.card(blit, xf * Transform3D(Basis(), Vector3(0, 0, 0.09 * side)), pal["f_mid"], {"thick": 0.03, "edge": 0.0, "lip": 0.0})
			"rock":
				if k == 0:
					b.box(Vector3(0, h * 0.5, 0), Vector3(r * 1.7, h, r * 1.5), Transform3D(Basis(Vector3.UP, 0.4), Vector3.ZERO), pal.get("stone", Color("#8c867c")))
			"logs":
				if k == 0:
					b.box(Vector3(0, h * 0.5, 0), Vector3(r * 1.8, maxf(h, 0.5), r * 1.0), Transform3D(), pal["trunk"])
			"house", "barn", "cabin":
				if k == 0:
					var wall := Color("#d9c9a8") if kind == "house" else (Color("#a8452e") if kind == "barn" else Color("#8a6040"))
					var hh := maxf(h * 0.62, 1.8)
					b.box(Vector3(0, hh * 0.5, 0), Vector3(r * 1.7, hh, r * 1.3), Transform3D(), wall)
					b.box(Vector3(0, hh + h * 0.12, 0), Vector3(r * 1.9, h * 0.28, r * 1.4), Transform3D(), Color("#7a4a3a"))
	return b.mesh()


## The same mesh without its small triangles (windows, trim, chimney pots): same silhouette, same colours.
## Lit panes (vertex alpha below 0.5) are always kept. Returns the original when nothing would be dropped.
static func area_lod(m: Mesh, min_area: float) -> Mesh:
	if m == null or m.get_surface_count() == 0:
		return m
	var a: Array = m.surface_get_arrays(0)
	var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx = a[Mesh.ARRAY_INDEX]
	var order := PackedInt32Array()
	if idx != null and (idx as PackedInt32Array).size() > 0:
		order = idx
	else:
		order.resize(pv.size())
		for i in pv.size():
			order[i] = i
	var pc = a[Mesh.ARRAY_COLOR]
	var keep := PackedInt32Array()
	for t in range(0, order.size(), 3):
		var i0 := order[t]
		var area := (pv[order[t + 1]] - pv[i0]).cross(pv[order[t + 2]] - pv[i0]).length() * 0.5
		if area >= min_area or (pc != null and (pc as PackedColorArray)[i0].a < 0.5):
			keep.append(order[t])
			keep.append(order[t + 1])
			keep.append(order[t + 2])
	if keep.size() >= order.size() or keep.is_empty():
		return m
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var src = a[slot]
		if src == null or (src as Array).size() == 0:
			continue
		var dst = src.duplicate()
		dst.resize(keep.size())
		for k in keep.size():
			dst[k] = src[keep[k]]
		out[slot] = dst
	var res := ArrayMesh.new()
	res.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return res


static func _out(b: PaperKit.Builder, r: float, solid: bool, h: float, size: float) -> Dictionary:
	var out := {"mesh": b.mesh(), "r": r, "solid": solid, "h": h, "size": size}
	if not _win_log.is_empty():
		out["windows"] = _win_log.duplicate()
		_win_log.clear()
	return out


static func _y(a: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, a), Vector3.ZERO)


static func _xy(a: float, z: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, a), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 0, z))


# --- trees -------------------------------------------------------------------------------------------

static func pine(pal: Dictionary, rng: RandomNumberGenerator, snow: bool) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	b.fluted = true
	var h := rng.randf_range(4.4, 7.0)
	var w := h * rng.randf_range(0.44, 0.54)
	var lean := rng.randf_range(-0.04, 0.04)
	var trunk := PaperKit.rect(w * 0.15, h * 0.3)
	var snow_c := Color("#f3f4f7")
	for k in 2:
		var a := k * PI * 0.5
		var xf := _y(a) * Transform3D(Basis(Vector3(0, 0, 1), lean), Vector3.ZERO)
		b.card(trunk, xf, pal["trunk"], {"thick": 0.12})
		for t in 3:
			var y0 := h * (0.2 + t * 0.24)
			var tw := w * (1.0 - t * 0.24)
			var th := h * (0.4 - t * 0.04)
			var tierp := PaperKit.wobble(PaperKit.tier(tw, th, y0, 4 - (t / 2), rng.randi()), tw * 0.01, rng.randi())
			b.card(tierp, xf, pal["f_dark"], {"thick": 0.14})
			# Lit-side layer: smaller, shifted up-left, one value step lighter.
			var lay := PaperKit.shift(PaperKit.scaled(tierp, 0.68, Vector2(0, y0 + th * 0.35)), Vector2(-tw * 0.06, th * 0.05))
			for side in [1.0, -1.0]:
				b.card(lay, xf * Transform3D(Basis(), Vector3(0, 0, 0.105 * side)), pal["f_mid"], {"thick": 0.03, "edge": 0.035, "lip": 0.04})
			if snow:
				var cap := PaperKit.tier(tw * 0.5, th * 0.42, y0 + th * 0.58, 3, rng.randi())
				for side in [1.0, -1.0]:
					b.card(cap, xf * Transform3D(Basis(), Vector3(0, 0, 0.14 * side)), snow_c, {"thick": 0.03, "edge": 0.03, "lip": 0.0})
			elif t == 0:
				# Ornament: a few chunky light dots (cones).
				for d in 3:
					var dot := PaperKit.circle(w * 0.045, rng.randf_range(-tw * 0.25, tw * 0.25), y0 + th * rng.randf_range(0.15, 0.4), 9)
					b.card(dot, xf * Transform3D(Basis(), Vector3(0, 0, 0.14)), pal["f_light"], {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	_crown(b, w * 0.3, h * 0.62, pal["f_dark"], Color("#f3f4f7") if snow else pal["f_mid"], rng.randi())
	return _out(b, w * 0.18 + 0.3, true, h, 0.5)


static func tree(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	b.fluted = true
	var h := rng.randf_range(3.6, 5.6)
	var r := h * rng.randf_range(0.27, 0.33)
	var cy := h - r
	var trunk := PaperKit.rect(r * 0.28, cy + r * 0.2)
	var canopy := PaperKit.blob(r, 0.0, cy, 7, 0.1, rng.randi())
	var lay := PaperKit.blob(r * 0.62, -r * 0.18, cy + r * 0.2, 5, 0.12, rng.randi())
	var dot_c: Color = pal["accent"] if rng.randf() < 0.5 else pal["flower"]
	var blossom: bool = pal.has("blossom") and rng.randf() < 0.8   # spring: most trees are in blossom
	if blossom:
		dot_c = Color("#fff3e2")
	var c_can: Color = Color(pal["blossom"]).lightened(0.05) if blossom else pal["f_dark"]
	var c_lay: Color = pal["blossom"] if blossom else pal["f_mid"]
	var c_hi: Color = Color(pal["blossom"]).lightened(0.45) if blossom else pal["f_light"]
	for k in 2:
		var xf := _y(k * PI * 0.5 + 0.3)
		b.card(trunk, xf, pal["trunk"], {"thick": 0.12})
		b.card(canopy, xf, c_can, {"thick": 0.15})
		for side in [1.0, -1.0]:
			var lx := xf * Transform3D(Basis(), Vector3(0, 0, 0.105 * side))
			b.card(lay, lx, c_lay, {"thick": 0.03, "edge": 0.035})
			var hi := PaperKit.blob(r * 0.3, -r * 0.32, cy + r * 0.42, 4, 0.12, rng.randi())
			b.card(hi, lx * Transform3D(Basis(), Vector3(0, 0, 0.03 * side)), c_hi, {"thick": 0.02, "edge": 0.03, "lip": 0.0})
			for d in (9 if blossom else 4):
				var a := rng.randf() * TAU
				var rr := rng.randf_range(0.3, 0.75) * r
				var dot := PaperKit.circle(r * 0.08, cos(a) * rr, cy + sin(a) * rr, 9)
				b.card(dot, lx * Transform3D(Basis(), Vector3(0, 0, 0.05 * side)), dot_c, {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	_crown(b, r * 0.8, cy + r * 0.15, pal["f_dark"], pal["f_mid"], rng.randi())
	var piece := _out(b, r * 0.25 + 0.3, true, h, 0.5)
	piece["crown_r"] = r
	piece["crown_y"] = cy
	piece["blossom"] = blossom
	if not blossom:
		piece.fruit = dot_c
	return piece


static func birch(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	b.fluted = true
	var h := rng.randf_range(4.2, 6.0)
	var r := h * 0.22
	var cy := h - r * 1.1
	var trunk := PaperKit.rect(r * 0.3, cy + r * 0.4)
	var canopy := PaperKit.blob(r, 0.0, cy, 6, 0.12, rng.randi(), 24, 1.35)
	for k in 2:
		var xf := _y(k * PI * 0.5 + 0.2)
		b.card(trunk, xf, pal["trunk"], {"thick": 0.12})
		for m in 4:
			var mark := PaperKit.rrect(r * 0.18, r * 0.07, 0.02, rng.randf_range(-0.04, 0.04), rng.randf_range(0.2, cy))
			for side in [1.0, -1.0]:
				b.card(mark, xf * Transform3D(Basis(), Vector3(0, 0, 0.07 * side)), Color("#3a3430"), {"thick": 0.01, "edge": 0.0, "lip": 0.0})
		b.card(canopy, xf, pal["f_mid"], {"thick": 0.14})
		var lay := PaperKit.blob(r * 0.6, -r * 0.2, cy + r * 0.3, 5, 0.12, rng.randi(), 20, 1.3)
		for side in [1.0, -1.0]:
			b.card(lay, xf * Transform3D(Basis(), Vector3(0, 0, 0.105 * side)), pal["f_light"], {"thick": 0.03})
	_crown(b, r * 0.75, cy + r * 0.2, pal["f_mid"], pal["f_light"], rng.randi())
	var piece := _out(b, 0.45, true, h, 0.5)
	piece["crown_r"] = r
	piece["crown_y"] = cy
	return piece


static func bush(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	b.fluted = true
	var r := rng.randf_range(0.8, 1.3)
	var base := PaperKit.blob(r, 0.0, r * 0.55, 5, 0.14, rng.randi(), 22, 0.75)
	# Flatten everything below the fold so the bush sits on the ground.
	for i in base.size():
		base[i].y = maxf(base[i].y, 0.0)
	var lay := PaperKit.blob(r * 0.6, -r * 0.15, r * 0.7, 4, 0.14, rng.randi(), 18, 0.75)
	for k in 2:
		var xf := _y(k * PI * 0.5 + rng.randf())
		b.card(base, xf, pal["f_dark"], {"thick": 0.12})
		for side in [1.0, -1.0]:
			b.card(lay, xf * Transform3D(Basis(), Vector3(0, 0, 0.09 * side)), pal["f_mid"], {"thick": 0.03})
			for d in 3:
				var dot := PaperKit.circle(r * 0.09, rng.randf_range(-r * 0.6, r * 0.6), rng.randf_range(r * 0.3, r * 0.9), 8)
				b.card(dot, xf * Transform3D(Basis(), Vector3(0, 0, 0.12 * side)), pal["flower"], {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	_crown(b, r * 0.7, r * 0.75, pal["f_dark"], pal["f_mid"], rng.randi())
	var piece := _out(b, r * 0.6, false, r * 1.1, 0.3)
	piece["crown_r"] = r
	return piece


static func fern(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	for frond in 6:
		var length := rng.randf_range(0.5, 0.95)
		var frame := Transform3D(Basis(Vector3.UP, frond * TAU / 6 + rng.randf_range(-0.2, 0.2)), Vector3.ZERO)
		var outline := PackedVector2Array([Vector2.ZERO])
		for leaflet in 5:
			var t := (leaflet + 1) / 6.0
			outline.append(Vector2(t * length, length * sin(t * 1.9) * 0.55))
			outline.append(Vector2((t - 0.08) * length, length * sin(t * 1.9) * 0.55 + 0.11 * (1.1 - t)))
		outline.append(Vector2(length, length * 0.45))
		b.card(outline, frame, pal["f_mid"] if frond % 2 else pal["f_dark"], {"thick": 0.016, "edge": 0.0, "lip": 0.0})
	return _out(b, 0.6, false, 0.6, 0.35)


static func bulrush(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	for stem in 8:
		var height := rng.randf_range(0.65, 1.35)
		var frame := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-0.32, 0.32), 0, rng.randf_range(-0.32, 0.32)))
		b.box(Vector3(0, height * 0.5, 0), Vector3(0.022, height, 0.022), frame, pal["f_mid"])
		b.box(Vector3(0, height - 0.10, 0), Vector3(0.064, 0.21, 0.064), frame, pal["wood"])
		b.card(PackedVector2Array([Vector2.ZERO, Vector2(0.09, height * 0.48), Vector2(0.24, height * 0.7), Vector2(0.12, height * 0.25)]), frame, pal["f_dark"], {"thick": 0.012, "edge": 0.0, "lip": 0.0})
	return _out(b, 0.38, false, 1.35, 0.35)


static func tuft(pal: Dictionary, rng: RandomNumberGenerator, flowers: bool) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var w := rng.randf_range(0.8, 1.4)
	var h := w * rng.randf_range(0.5, 0.7)
	var pts := PackedVector2Array([Vector2(-w * 0.5, 0)])
	var lobes := 4
	for k in lobes:
		var x0 := -w * 0.5 + w * float(k) / lobes
		var x1 := -w * 0.5 + w * float(k + 1) / lobes
		var top := h * rng.randf_range(0.7, 1.0)
		for s in 5:
			var t := float(s) / 4.0
			pts.append(Vector2(lerpf(x0, x1, t), top * (0.55 + 0.45 * sin(t * PI))))
	pts.append(Vector2(w * 0.5, 0))
	var col: Color = pal["f_mid"] if rng.randf() < 0.6 else pal["f_light"]
	for k in 2:
		var xf := _y(k * PI * 0.5 + rng.randf())
		b.card(pts, xf, col, {"thick": 0.04, "edge": 0.035, "lip": 0.04})
		if flowers:
			for d in 4:
				var x := rng.randf_range(-w * 0.4, w * 0.4)
				var fl := PaperKit.blob(0.11, x, h * rng.randf_range(0.7, 1.05), 5, 0.25, rng.randi(), 12)
				var fc: Color = pal["flower"] if d % 2 == 0 else pal["accent"]
				for side in [1.0, -1.0]:
					b.card(fl, xf * Transform3D(Basis(), Vector3(0, 0, 0.04 * side)), fc, {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	return _out(b, 0.3, false, h, 0.2)


## A mossy cushion beside the road: a few low rounded mounds in two greens, a small stone sunk into them and, now and then,
## a cream toadstool. Idea from sparx1981/Skills (forest-floor-specimen).
static func moss(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var base := Color("#6f9a4a").lerp(Color(pal["f_mid"]), 0.35)
	var lit := Color("#a9cc6a").lerp(Color(pal["f_light"]), 0.3)
	var r := rng.randf_range(0.55, 0.85)
	for k in 3:
		var w := r * rng.randf_range(0.9, 1.4) * (1.0 - 0.18 * k)
		var h := w * rng.randf_range(0.28, 0.42)
		var mound := PaperKit.blob(w * 0.5, 0.0, h * 0.35, 8, 0.12, rng.randi(), 14, 0.55)
		var off := Vector3(rng.randf_range(-0.35, 0.35) * r, 0.0, rng.randf_range(-0.35, 0.35) * r)
		for q in 2:
			var xf := Transform3D(Basis(Vector3.UP, q * PI * 0.5 + k), off)
			b.card(mound, xf, base if k % 2 == 0 else lit, {"thick": 0.05, "edge": 0.03, "lip": 0.02})
	var stone: Color = pal["stone"]
	var sp := PackedVector2Array([Vector2(-0.22, 0), Vector2(0.24, 0), Vector2(0.18, 0.2), Vector2(-0.05, 0.28), Vector2(-0.2, 0.16)])
	b.card(sp, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(r * 0.45, 0.0, r * 0.1)), stone.darkened(0.08), {"thick": 0.06})
	if rng.randf() < 0.5:
		var stem := PaperKit.rect(0.03, 0.16)
		var cap := PackedVector2Array([Vector2(-0.09, 0.16), Vector2(0.09, 0.16), Vector2(0.06, 0.24), Vector2(-0.06, 0.24)])
		var mp := Transform3D(Basis(), Vector3(-r * 0.3, 0.0, r * 0.2))
		for q in 2:
			var mx := mp * Transform3D(Basis(Vector3.UP, q * PI * 0.5), Vector3.ZERO)
			b.card(stem, mx, PaperKit.CREAM, {"thick": 0.02, "edge": 0.0, "lip": 0.0})
			b.card(cap, mx, Color("#c8553d"), {"thick": 0.03, "edge": 0.015, "lip": 0.0})
	return _out(b, 0.7, false, 0.4, 0.2)


static func heather(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var r := rng.randf_range(0.6, 1.0)
	var base := PaperKit.blob(r, 0, r * 0.4, 6, 0.16, rng.randi(), 22, 0.6)
	for i in base.size():
		base[i].y = maxf(base[i].y, 0.0)
	var top := PaperKit.blob(r * 0.7, 0, r * 0.55, 6, 0.2, rng.randi(), 20, 0.5)
	var hc: Color = pal["flower"] if rng.randf() < 0.7 else pal["accent2"]
	for k in 2:
		var xf := _y(k * PI * 0.5 + rng.randf())
		b.card(base, xf, pal["f_dark"], {"thick": 0.05})
		for side in [1.0, -1.0]:
			b.card(top, xf * Transform3D(Basis(), Vector3(0, 0, 0.05 * side)), hc, {"thick": 0.03})
	return _out(b, 0.4, false, r * 0.8, 0.25)


# --- rock -----------------------------------------------------------------------------------------

static func rock(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var s := rng.randf_range(0.9, 1.6)
	var stone: Color = pal["stone"]
	for k in 3:
		var w := s * rng.randf_range(0.9, 1.4)
		var h := s * rng.randf_range(0.7, 1.2) * (1.0 if k == 0 else 0.7)
		var p := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.42, h * 0.55),
			Vector2(w * 0.12, h), Vector2(-w * 0.28, h * 0.86), Vector2(-w * 0.5, h * 0.35)])
		var yaw := k * 1.1 + rng.randf_range(-0.2, 0.2)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(rng.randf_range(-0.3, 0.3) * s, 0, rng.randf_range(-0.3, 0.3) * s)) * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3.ZERO)
		var col := stone.darkened(0.12 * k)
		b.card(p, xf, col, {"thick": 0.08})
		var facet := PackedVector2Array([Vector2(-w * 0.36, h * 0.3), Vector2(w * 0.08, h * 0.18), Vector2(w * 0.1, h * 0.88), Vector2(-w * 0.22, h * 0.76)])
		for side in [1.0, -1.0]:
			b.card(facet, xf * Transform3D(Basis(), Vector3(0, 0, 0.06 * side)), stone.lightened(0.18), {"thick": 0.02, "edge": 0.03})
	return _out(b, s * 0.75, true, s * 1.2, 0.4)


static func mesa(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var h := rng.randf_range(4.5, 7.5)
	var w := h * rng.randf_range(0.8, 1.2)
	var stone: Color = pal["stone"]
	for k in 2:
		var p := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.36, h * 0.6), Vector2(w * 0.3, h),
			Vector2(-w * 0.26, h * 0.96), Vector2(-w * 0.34, h * 0.5)])
		var xf := _y(k * PI * 0.5 + 0.4)
		b.card(PaperKit.wobble(p, w * 0.01, rng.randi()), xf, stone, {"thick": 0.1})
		for band in 3:
			var y0 := h * (0.18 + band * 0.26)
			var bw := w * (0.86 - band * 0.12)
			var strip := PaperKit.rrect(bw, h * 0.07, 0.05, rng.randf_range(-0.1, 0.1) * w, y0)
			var bc := stone.lightened(0.16) if band % 2 == 0 else stone.darkened(0.14)
			for side in [1.0, -1.0]:
				b.card(strip, xf * Transform3D(Basis(), Vector3(0, 0, 0.07 * side)), bc, {"thick": 0.02, "edge": 0.03, "lip": 0.03})
	return _out(b, w * 0.4, true, h, 0.7)


static func cactus(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	b.fluted = true
	var h := rng.randf_range(2.0, 3.4)
	var tw := h * 0.2
	var body := PaperKit.rrect(tw, h, tw * 0.5, 0, 0, 4)
	var arm_y := h * rng.randf_range(0.35, 0.5)
	var arm1 := PaperKit.rrect(tw * 0.75, h * 0.38, tw * 0.37, tw * 1.05, arm_y, 3)
	var arm1b := PaperKit.rect(tw * 0.9, tw * 0.6, tw * 0.6, arm_y)
	var arm2 := PaperKit.rrect(tw * 0.7, h * 0.3, tw * 0.35, -tw * 1.0, arm_y + h * 0.1, 3)
	var arm2b := PaperKit.rect(tw * 0.9, tw * 0.55, -tw * 0.6, arm_y + h * 0.1)
	for k in 2:
		var xf := _y(k * PI * 0.5 + 0.5)
		for part in [arm1b, arm2b, arm1, arm2, body]:
			b.card(part, xf, pal["f_dark"], {"thick": 0.12})
		var stripe := PaperKit.rrect(tw * 0.35, h * 0.8, tw * 0.17, -tw * 0.12, h * 0.1)
		for side in [1.0, -1.0]:
			b.card(stripe, xf * Transform3D(Basis(), Vector3(0, 0, 0.085 * side)), pal["f_light"], {"thick": 0.02, "edge": 0.02, "lip": 0.0})
			var fl := PaperKit.blob(tw * 0.28, 0, h + tw * 0.05, 5, 0.25, rng.randi(), 12)
			b.card(fl, xf * Transform3D(Basis(), Vector3(0, 0, 0.095 * side)), pal["flower"], {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	return _out(b, tw * 0.8, true, h, 0.45)


# --- buildings ---------------------------------------------------------------------------------

static var _win_log: Array = []


static func _window(b: PaperKit.Builder, xf: Transform3D, x: float, y: float, w: float, h: float, frame: Color) -> void:
	_win_log.append(xf * Vector3(x, y + h * 0.5, 0.25))
	b.card(PaperKit.rrect(w, h, 0.05, x, y), xf, frame, {"thick": 0.03, "edge": 0.03, "lip": 0.0})
	b.card(PaperKit.rect(w * 0.72, h * 0.72, x, y + h * 0.14), xf * Transform3D(Basis(), Vector3(0, 0, 0.025)), Color("#f0b85a"), {"thick": 0.01, "edge": 0.0, "lip": 0.0, "glow": true, "sides": false})
	b.card(PaperKit.rect(w * 0.08, h * 0.72, x, y + h * 0.14), xf * Transform3D(Basis(), Vector3(0, 0, 0.035)), frame, {"thick": 0.01, "edge": 0.0, "lip": 0.0, "sides": false})


static func house(pal: Dictionary, rng: RandomNumberGenerator, cabin: bool, variant: int, region: String) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var w := rng.randf_range(3.6, 4.6) * (0.8 if cabin else 1.0)
	var d := rng.randf_range(3.0, 3.8) * (0.85 if cabin else 1.0)
	var h := rng.randf_range(2.2, 2.8) * (0.85 if cabin else 1.0)
	if region == "harbour":
		h *= 1.45
	elif region in ["moor", "cliffs"]:
		w *= 1.18
		h *= 0.88
	var walls := [Color("#d98c6a"), Color("#7fa3b5"), Color("#e2c26a"), Color("#b7c99a"), Color("#efe3c8")]
	var wall: Color = pal["wood"] if cabin else (pal["wall"] if rng.randf() < 0.4 else walls[rng.randi() % walls.size()])
	var roof: Color = pal["roof"]
	var snow_roof := cabin and Color(pal["ground"]).v > 0.85
	var I := Transform3D()
	b.box(Vector3(0, h * 0.5, 0), Vector3(w, h, d), I, wall)
	var rh := h * (0.78 if region in ["alpine", "taiga"] else (0.32 if region == "harbour" else 0.55))
	# Gable ends.
	var gable := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(0, rh)])
	for zs in [1.0, -1.0]:
		b.card(gable, Transform3D(Basis(), Vector3(0, h, d * 0.5 * zs - 0.03 * zs)), wall, {"thick": 0.06, "edge": 0.04})
	# Roof planes with overhang.
	var ov := 0.3
	var rc: Color = Color("#f3f4f7") if snow_roof else roof
	for xs in [1.0, -1.0]:
		var a := Vector3(0, h + rh + 0.05, -d * 0.5 - ov)
		var bq := Vector3(0, h + rh + 0.05, d * 0.5 + ov)
		var c := Vector3(xs * (w * 0.5 + ov), h - ov * 0.55, d * 0.5 + ov)
		var e := Vector3(xs * (w * 0.5 + ov), h - ov * 0.55, -d * 0.5 - ov)
		b.slab(a, bq, c, e, 0.09, rc)
	# Door and windows on the long sides and ends.
	var front := Transform3D(Basis(), Vector3(0, 0, d * 0.5 + 0.02))
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -d * 0.5 - 0.02))
	b.card(PaperKit.rrect(w * 0.2, h * 0.62, 0.12, 0, 0), front, pal["wood"].darkened(0.2), {"thick": 0.03, "edge": 0.03})
	_window(b, front, -w * 0.3, h * 0.35, w * 0.18, h * 0.32, PaperKit.CREAM)
	_window(b, front, w * 0.3, h * 0.35, w * 0.18, h * 0.32, PaperKit.CREAM)
	_window(b, back, 0, h * 0.35, w * 0.22, h * 0.32, PaperKit.CREAM)
	for xs in [1.0, -1.0]:
		var side := Transform3D(Basis(Vector3.UP, xs * PI * 0.5), Vector3(xs * (w * 0.5 + 0.02), 0, 0))
		_window(b, side, 0, h * 0.35, d * 0.24, h * 0.32, PaperKit.CREAM)
	match variant % 4:
		3:
			# A glazed gable workshop with a shallow lean-to roof.
			var depth := 0.85
			var face_z := d * 0.5 + depth
			b.box(Vector3(0, h * 0.27, face_z - depth * 0.5), Vector3(w * 0.78, h * 0.54, depth), I, pal["wood"])
			for bay in 4:
				_window(b, Transform3D(Basis(), Vector3(0, 0, face_z + 0.03)), (bay - 1.5) * w * 0.18, h * 0.20, w * 0.16, h * 0.31, PaperKit.CREAM)
			b.slab(Vector3(-w * 0.42, h * 0.69, d * 0.5), Vector3(w * 0.42, h * 0.69, d * 0.5),
				Vector3(w * 0.42, h * 0.54, face_z + 0.1), Vector3(-w * 0.42, h * 0.54, face_z + 0.1), 0.08, rc)
		1:
			# A covered gallery, projected just beyond the gable.
			for sx: float in [-0.38, 0.38]:
				b.box(Vector3(sx * w, h * 0.33, d * 0.5 + 0.58), Vector3(0.12, h * 0.66, 0.12), I, pal["wood"])
			b.slab(Vector3(-w * 0.44, h * 0.74, d * 0.5), Vector3(w * 0.44, h * 0.74, d * 0.5),
				Vector3(w * 0.44, h * 0.66, d * 0.5 + 0.75), Vector3(-w * 0.44, h * 0.66, d * 0.5 + 0.75), 0.08, rc)
		2:
			# Shuttered loft above the door and a contrasting timber belt.
			_window(b, front, 0, h + rh * 0.12, w * 0.20, rh * 0.38, PaperKit.CREAM)
			for sx: float in [-0.14, 0.14]:
				b.box(Vector3(sx * w, h + rh * 0.31, d * 0.5 + 0.05), Vector3(w * 0.07, rh * 0.38, 0.05), I, pal["wood"])
			b.box(Vector3(0, h * 0.91, 0), Vector3(w + 0.06, 0.10, d + 0.06), I, pal["wood"])
	# Chimney.
	b.box(Vector3(w * 0.22, h + rh * 0.8, -d * 0.15), Vector3(0.45, rh * 0.9, 0.45), I, pal["stone"])
	# Doorstep flower boxes.
	for xs in [-0.3, 0.3]:
		b.card(PaperKit.blob(0.22, xs * w, h * 0.3, 4, 0.2, rng.randi(), 12, 0.7), front * Transform3D(Basis(), Vector3(0, 0, 0.05)), pal["accent"], {"thick": 0.03, "edge": 0.02, "lip": 0.0})
	var out := _out(b, maxf(w, d) * 0.55, true, h + rh, 0.7)
	out["chimney"] = Vector3(w * 0.22, h + rh * 1.28, -d * 0.15)
	return out


## Trellised grapes, a repeated low silhouette along the vineyard roads.
static func vine_row(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var wood: Color = pal["wood"]
	for x: float in [-2.4, 0.0, 2.4]:
		b.box(Vector3(x, 0.78, 0), Vector3(0.10, 1.56, 0.12), Transform3D(), wood)
	for y: float in [0.65, 1.13]:
		b.box(Vector3(0, y, 0), Vector3(4.9, 0.045, 0.05), Transform3D(), wood.darkened(0.22))
	for i in 5:
		var plant := Transform3D(Basis(), Vector3(-1.96 + i * 0.98, 0.92 + rng.randf_range(-0.1, 0.1), 0))
		b.cross(PaperKit.blob(0.67, 0, 0, 5, 0.20, rng.randi(), 11, 0.65), plant, Color("#888044").lerp(pal["accent"], rng.randf_range(0.05, 0.32)), {"thick": 0.05, "lip": 0.0})
	return _out(b, 2.55, true, 1.6, 0.4)


## Open-sided stores share a timber frame. Their contents identify the trade.
static func open_shed(pal: Dictionary, rng: RandomNumberGenerator, nets: bool) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var wood: Color = pal["wood"]
	var I := Transform3D()
	for x: float in [-1.9, 1.9]:
		for z: float in [-1.25, 1.25]:
			var h := 2.5 - z * 0.21
			b.box(Vector3(x, h * 0.5, z), Vector3(0.16, h, 0.16), I, wood)
	b.slab(Vector3(-2.16, 2.16, 1.52), Vector3(2.16, 2.16, 1.52), Vector3(2.16, 2.86, -1.52), Vector3(-2.16, 2.86, -1.52), 0.11, pal["roof"])
	if nets:
		for k in 8:
			for tilt: float in [-0.28, 0.28]:
				var xf := Transform3D(Basis(Vector3.BACK, tilt), Vector3(-1.45 + k * 0.40, 1.23, -1.18))
				b.box(Vector3.ZERO, Vector3(0.045, 1.78, 0.06), xf, PaperKit.CREAM)
		for k in 3:
			b.box(Vector3(-1.15 + k * 0.79, 0.25, 0.30), Vector3(0.68, 0.50, 0.72), I, wood.lightened(0.12))
	else:
		for row in 3:
			for k in range(5 - row):
				var x := (k - (4 - row) * 0.5) * 0.55
				var xf := Transform3D(Basis(), Vector3(x, 0.28 + row * 0.46, -0.1))
				b.card(PaperKit.circle(0.29, 0, 0, 8), xf, wood.lightened(0.25), {"thick": 2.0, "edge": 0.035, "lip": 0.0})
	return _out(b, 2.35, true, 2.9, 0.65)


static func barn(pal: Dictionary, rng: RandomNumberGenerator, variant: int) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var w := rng.randf_range(5.0, 6.0)
	var d := rng.randf_range(4.0, 5.0)
	var h := 3.6 if variant == 1 else 3.0
	if variant == 2:
		d *= 1.45
	var red: Color = pal["roof"]
	var I := Transform3D()
	b.box(Vector3(0, h * 0.5, 0), Vector3(w, h, d), I, red)
	var rh := 1.9
	var gable := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(w * 0.3, rh * 0.7), Vector2(0, rh), Vector2(-w * 0.3, rh * 0.7)])
	for zs in [1.0, -1.0]:
		b.card(gable, Transform3D(Basis(), Vector3(0, h, d * 0.5 * zs - 0.03 * zs)), red, {"thick": 0.06, "edge": 0.04})
	var rc := Color("#4a4a52")
	for xs in [1.0, -1.0]:
		b.slab(Vector3(0, h + rh + 0.05, -d * 0.5 - 0.3), Vector3(0, h + rh + 0.05, d * 0.5 + 0.3),
			Vector3(xs * w * 0.32, h + rh * 0.72, d * 0.5 + 0.3), Vector3(xs * w * 0.32, h + rh * 0.72, -d * 0.5 - 0.3), 0.09, rc)
		b.slab(Vector3(xs * w * 0.32, h + rh * 0.72, -d * 0.5 - 0.3), Vector3(xs * w * 0.32, h + rh * 0.72, d * 0.5 + 0.3),
			Vector3(xs * (w * 0.5 + 0.3), h - 0.2, d * 0.5 + 0.3), Vector3(xs * (w * 0.5 + 0.3), h - 0.2, -d * 0.5 - 0.3), 0.09, rc)
	var front := Transform3D(Basis(), Vector3(0, 0, d * 0.5 + 0.02))
	b.card(PaperKit.rect(w * 0.4, h * 0.8), front, PaperKit.CREAM, {"thick": 0.03, "edge": 0.04})
	b.card(PaperKit.rect(w * 0.34, h * 0.72, 0, h * 0.04), front * Transform3D(Basis(), Vector3(0, 0, 0.03)), red.darkened(0.15), {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	var diag := PackedVector2Array([Vector2(-w * 0.17, h * 0.04), Vector2(-w * 0.12, h * 0.04), Vector2(w * 0.17, h * 0.72), Vector2(w * 0.12, h * 0.76)])
	b.card(diag, front * Transform3D(Basis(), Vector3(0, 0, 0.05)), PaperKit.CREAM, {"thick": 0.02, "edge": 0.0, "lip": 0.0})
	if variant == 1:
		_window(b, front, 0, h + 0.1, w * 0.21, rh * 0.42, PaperKit.CREAM)
	elif variant == 2:
		for zs: float in [-0.27, 0.0, 0.27]:
			b.box(Vector3(0, h * 0.52, zs * d), Vector3(w + 0.09, h, 0.12), I, red.darkened(0.2))
	return _out(b, maxf(w, d) * 0.55, true, h + rh, 0.7)


static func bale(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	# Blender-built rounded bales with straw hair (plain strap, wire, stacked pair, small pyramid).
	var roll := rng.randf()
	var variant := 0 if roll < 0.35 else (1 if roll < 0.6 else (2 if roll < 0.88 else 3))
	var gm := PropLib.mesh("hay_bale_%d" % variant)
	if gm != null:
		var up := variant >= 2
		return {"mesh": gm, "r": 1.2 if variant == 3 else 1.0, "solid": true, "h": 1.8 if up else 0.9, "size": 0.35}
	var b := PaperKit.Builder.new(rng.randi())
	var straw := Color("#e3c06a")
	var n := 1 + rng.randi() % 2
	for i in n:
		var yaw := rng.randf_range(-0.4, 0.4)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(i * 0.3, i * 0.9, i * 0.1))
		b.box(Vector3(0, 0.45, 0), Vector3(1.7, 0.9, 1.0), xf, straw, straw.lightened(0.12))
		for zs in [1.0, -1.0]:
			for k in 2:
				var band := PaperKit.rect(0.12, 0.9, -0.4 + k * 0.8, 0.0)
				b.card(band, xf * Transform3D(Basis(), Vector3(0, 0, 0.515 * zs)), straw.darkened(0.25), {"thick": 0.01, "edge": 0.0, "lip": 0.0, "sides": false})
	return _out(b, 1.0, true, 0.9 * n, 0.35)


static func logs(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var L := rng.randf_range(2.2, 3.2)
	var rows := [[-0.42, 0.0, 0.42], [-0.21, 0.21], [0.0]]
	for row in rows.size():
		for x in rows[row]:
			var y := 0.24 + row * 0.42
			var xf := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, 0))
			b.box(Vector3(x, y, 0), Vector3(0.4, 0.4, L), Transform3D(), pal["wood"])
			for zs in [1.0, -1.0]:
				var ring := PaperKit.circle(0.21, x, y, 10)
				var ex := Transform3D(Basis(), Vector3(0, 0, zs * (L * 0.5 + 0.02)))
				b.card(ring, ex, Color("#e6c08a"), {"thick": 0.03, "edge": 0.03, "lip": 0.0})
				b.card(PaperKit.circle(0.08, x, y, 8), ex * Transform3D(Basis(), Vector3(0, 0, zs * 0.02)), Color("#b98a5a"), {"thick": 0.01, "edge": 0.0, "lip": 0.0})
	return _out(b, L * 0.5, true, 1.3, 0.4)


static func tent(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var w := rng.randf_range(2.0, 2.6)
	var h := w * 0.6
	var d := w * 1.1
	var col: Color = pal["accent"] if rng.randf() < 0.5 else pal["accent2"]
	b.slab(Vector3(0, h, -d * 0.5), Vector3(0, h, d * 0.5), Vector3(w * 0.5, 0, d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), 0.06, col)
	b.slab(Vector3(0, h, -d * 0.5), Vector3(0, h, d * 0.5), Vector3(-w * 0.5, 0, d * 0.5), Vector3(-w * 0.5, 0, -d * 0.5), 0.06, col.darkened(0.1))
	var tri := PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(0, h)])
	b.card(tri, Transform3D(Basis(), Vector3(0, 0, -d * 0.5)), col.lightened(0.15), {"thick": 0.05})
	var door := PackedVector2Array([Vector2(-w * 0.2, 0), Vector2(w * 0.2, 0), Vector2(0, h * 0.7)])
	b.card(tri, Transform3D(Basis(), Vector3(0, 0, d * 0.5)), col.lightened(0.15), {"thick": 0.05})
	b.card(door, Transform3D(Basis(), Vector3(0, 0, d * 0.5 + 0.04)), Color("#3a2a20"), {"thick": 0.02, "edge": 0.0, "lip": 0.0})
	return _out(b, w * 0.6, true, h, 0.5)


static func crates(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var wood: Color = pal["wood"].lightened(0.2)
	var spots := [Vector3(0, 0.45, 0), Vector3(1.0, 0.45, 0.1), Vector3(0.5, 1.35, 0.05)]
	var n := 2 + rng.randi() % 2
	for i in n:
		var yaw := rng.randf_range(-0.3, 0.3)
		var xf := Transform3D(Basis(Vector3.UP, yaw), spots[i])
		b.box(Vector3.ZERO, Vector3(0.9, 0.9, 0.9), xf, wood, wood.lightened(0.1))
		for zs in [1.0, -1.0]:
			var plank := PaperKit.rect(0.85, 0.12, 0, -0.06)
			b.card(plank, xf * Transform3D(Basis(), Vector3(0, 0, 0.465 * zs)), wood.darkened(0.22), {"thick": 0.01, "edge": 0.0, "lip": 0.0, "sides": false})
	return _out(b, 1.0, true, 1.8, 0.35)


static func lamp(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var h := 3.6
	var ink := Color("#3a3430")
	var post := PaperKit.rect(0.18, h)
	for k in 2:
		var xf := _y(k * PI * 0.5)
		b.card(post, xf, ink, {"thick": 0.06})
		b.card(PaperKit.rect(0.5, 0.25, 0, 0), xf, ink, {"thick": 0.06})
	b.box(Vector3(0, h + 0.25, 0), Vector3(0.55, 0.5, 0.55), Transform3D(), Color("#ffd07a"), Color(-1, 0, 0), true)
	b.box(Vector3(0, h + 0.56, 0), Vector3(0.7, 0.12, 0.7), Transform3D(), ink)
	return _out(b, 0.35, true, h + 0.6, 0.45)


static func snowbank(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var w := rng.randf_range(1.8, 3.0)
	var base := PaperKit.blob(w * 0.5, 0, 0.0, 4, 0.12, rng.randi(), 24, 0.45)
	var p := PackedVector2Array()
	for q in base:
		p.append(Vector2(q.x, maxf(q.y, 0.0)))
	var snow := Color("#f3f4f8")
	var shade := Color("#cdd2e2")
	for k in 2:
		var xf := _y(k * PI * 0.5 + rng.randf())
		b.card(p, xf, shade, {"thick": 0.05})
		var top := PaperKit.blob(w * 0.4, -w * 0.05, w * 0.05, 4, 0.12, rng.randi(), 20, 0.4)
		for side in [1.0, -1.0]:
			b.card(top, xf * Transform3D(Basis(), Vector3(0, 0, 0.05 * side)), snow, {"thick": 0.03, "edge": 0.03})
	_crown(b, w * 0.32, w * 0.12, shade, snow, rng.randi())
	return _out(b, w * 0.3, false, w * 0.25, 0.3)


## Blender people (tools/blender/make_people.py) recoloured per person: shirt #ff00ff, trousers #00ffff, hat #ffff00, skin #ff8000.
const PEOPLE_POSES := ["person_stand", "person_wave", "person_cheer", "person_photo", "person_flag", "person_arms_folded", "person_kid"]
const TROUSERS := [Color("#49444a"), Color("#415363"), Color("#6b5a48"), Color("#2f3a4a"), Color("#7a7468")]


## One recoloured Blender figure.
static func person_mesh(pose: String, rng: RandomNumberGenerator) -> ArrayMesh:
	var cloth: Color = CLOTHES[rng.randi() % CLOTHES.size()]
	var skin: Color = SKIN[rng.randi() % SKIN.size()]
	return PropLib.tint_map(pose, {Color("#ff00ff"): cloth.darkened(0.1), Color("#00ffff"): TROUSERS[rng.randi() % TROUSERS.size()],
		Color("#ffff00"): cloth.lightened(0.25) if rng.randf() < 0.5 else Color("#54463d"), Color("#ff8000"): skin})


static func crowd_group(pal: Dictionary, rng: RandomNumberGenerator, n: int) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var flag_col: Color = pal["accent"]
	for i in n:
		var pose: String = PEOPLE_POSES[rng.randi() % PEOPLE_POSES.size()]
		var m := person_mesh(pose, rng)
		if m == null:
			return {}
		var sc := rng.randf_range(0.9, 1.0) * (0.72 if pose == "person_kid" else 1.0)
		var x := (i - (n - 1) * 0.5) * 0.8 + rng.randf_range(-0.12, 0.12)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)).scaled(Vector3.ONE * sc), Vector3(x, 0, rng.randf_range(-0.3, 0.3)))
		b.add_mesh(m, xf)
	return _out(b, n * 0.38, true, 2.0, 0.35)


static func spectators(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if PropLib.mesh("person_stand") != null:
		var g := crowd_group(pal, rng, 3 + rng.randi() % 3)
		if not g.is_empty():
			return g
	var b := PaperKit.Builder.new(rng.randi())
	var n := 3 + rng.randi() % 3
	for i in n:
		var x := (i - (n - 1) * 0.5) * 0.75 + rng.randf_range(-0.1, 0.1)
		var z := rng.randf_range(-0.3, 0.3)
		var s := rng.randf_range(0.85, 1.05)
		var cloth: Color = CLOTHES[rng.randi() % CLOTHES.size()]
		var skin: Color = SKIN[rng.randi() % SKIN.size()]
		var person := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.38, 0.38)).scaled(Vector3.ONE * s), Vector3(x, 0, z))
		var coat := cloth.darkened(0.18)
		var trousers := Color("#49444a") if i % 2 == 0 else Color("#415363")
		for side: float in [-1.0, 1.0]:
			var foot_z := side * 0.055
			b.box(Vector3(side * 0.11, 0.41, foot_z), Vector3(0.16, 0.69, 0.19), person, trousers)
			b.box(Vector3(side * 0.11, 0.08, foot_z + 0.045), Vector3(0.19, 0.14, 0.28), person, Color("#393432"))
		b.card(PaperKit.rrect(0.48, 0.63, 0.065, 0, 0.73), person, cloth, {"thick": 0.24, "edge": 0.025, "back": coat})
		b.box(Vector3(0, 1.32, 0.014), Vector3(0.26, 0.10, 0.26), person, coat)
		b.box(Vector3(0, 1.02, 0.127), Vector3(0.018, 0.49, 0.012), person, coat)
		b.card(PaperKit.rrect(0.30, 0.34, 0.09, 0, 1.38), person, skin, {"thick": 0.22, "edge": 0.012, "back": Color("#594237")})
		b.box(Vector3(0, 1.53, 0.121), Vector3(0.051, 0.065, 0.054), person, skin.darkened(0.08))
		var hat := cloth.lightened(0.22) if i % 2 else Color("#54463d")
		b.box(Vector3(0, 1.69, 0), Vector3(0.32, 0.10, 0.24), person, hat)
		if i % 2:
			b.box(Vector3(0, 1.655, 0.12), Vector3(0.28, 0.025, 0.12), person, hat)
		# A photographer cups the camera with both hands, other spectators wave or hold a pennant.
		for side: float in [-1.0, 1.0]:
			var shoulder := Vector3(side * 0.25, 1.27, 0)
			var hand := Vector3(side * 0.16, 1.42, 0.23) if i % 3 == 1 else Vector3(side * 0.38, 1.68 if side > 0 else 0.93, 0.10)
			var elbow := Vector3(side * 0.34, 1.06 if i % 3 == 1 else (shoulder.y + hand.y) * 0.5, 0.12)
			for segment in [[shoulder, elbow], [elbow, hand]]:
				var line: Vector3 = segment[1] - segment[0]
				var arm := Transform3D(Basis.looking_at(line.normalized(), Vector3.UP), (segment[0] + segment[1]) * 0.5)
				b.box(Vector3.ZERO, Vector3(0.12, 0.12, line.length()), person * arm, cloth)
			b.box(hand, Vector3(0.11, 0.12, 0.10), person, skin)
		if i % 3 == 1:
			b.box(Vector3(0, 1.44, 0.23), Vector3(0.25, 0.14, 0.09), person, Color("#383639"))
			b.box(Vector3(0, 1.44, 0.30), Vector3(0.10, 0.10, 0.09), person, Color("#687477"))
		elif i % 3 == 0:
			b.box(Vector3(0.38, 1.80, 0.10), Vector3(0.024, 0.54, 0.024), person, pal["wood"])
			var flag := PackedVector2Array([Vector2.ZERO, Vector2(0.37, 0.11), Vector2(0, 0.22)])
			b.card(flag, person.translated_local(Vector3(0.39, 1.84, 0.10)), pal["accent"], {"thick": 0.015, "edge": 0.01})
	return _out(b, n * 0.38, true, 2.0, 0.35)


# --- functional track furniture ------------------------------------------------------------------

## A label printed on a card: {text ("{TEXT}" = per-placement text), pos, yaw, size, color}.
static func _label(text: String, pos: Vector3, yaw: float, size: int, col: Color) -> Dictionary:
	return {"text": text, "pos": pos, "yaw": yaw, "size": size, "color": col}


static var _font: Font


## Printed width in metres of a sign label (Label3D pixel_size 0.009), so boards can be cut to fit.
static func text_width(text: String, size: int) -> float:
	if _font == null:
		_font = PaperTheme.font()
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.009


## Sponsors that have printed artwork (res://assets/sponsors/<key>_billboard.png / _banner.png).
const SPONSOR_ART := {"REPOSHELF.CO.UK": "reposhelf", "PLASMORA": "plasmora", "MARBLIX": "marblix", "Paper Rally": "paperrally", "Polyform Studio": "polyform"}


## Sponsor A-frame banner leaning back so its print faces the sky and the camera. Long names get
## a longer banner.
static func banner(rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var sp: Array = SPONSORS[rng.randi() % SPONSORS.size()]
	var bg := Color(sp[1])
	var fg := Color(sp[2])
	var art: String = SPONSOR_ART.get(sp[0], "")
	var printed := art != ""
	var w := 5.24 if printed else maxf(5.6, text_width(sp[0], 60) + 0.9)
	var ch := 1.49 if printed else 1.3
	var pitch := -0.42
	var T := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0, 0.12, 0))
	b.card(PaperKit.rect(w, ch, 0, 0), T, Color("#efe3c8") if printed else bg, {"thick": 0.05, "edge": 0.05, "lip": 0.05})
	if not printed:
		b.card(PaperKit.rect(w - 0.3, 0.07, 0, 0.18), T * Transform3D(Basis(), Vector3(0, 0, 0.03)), fg, {"thick": 0.005, "edge": 0.0, "lip": 0.0, "sides": false})
	for x in [-w * 0.42, w * 0.42]:
		var top := T * Vector3(x, ch - 0.1, 0)
		b.slab(Vector3(x - 0.08, 0.0, top.z - 0.9), Vector3(x + 0.08, 0.0, top.z - 0.9), Vector3(x + 0.08, top.y, top.z - 0.05), Vector3(x - 0.08, top.y, top.z - 0.05), 0.04, Color("#6a4a32"))
	var out := _out(b, 0.5, false, 1.2, 0.4)
	if printed:
		out["decals"] = [{"tex": "res://assets/sponsors/%s_banner.png" % art, "pos": T * Vector3(0, ch * 0.5, 0.036), "pitch": pitch, "size": Vector2(5.0, 1.25)}]
	else:
		out["labels"] = [{"text": sp[0], "pos": T * Vector3(0, 0.72, 0.035), "yaw": 0.0, "pitch": pitch, "size": 60, "color": fg}]
	out["breakable"] = true
	return out


## One rail bay on either side of an open farm entrance.
static func gate_fence(pal: Dictionary) -> Dictionary:
	var b := PaperKit.Builder.new(31)
	var wood: Color = pal["wood"]
	b.box(Vector3(0, 0.62, 0), Vector3(0.15, 1.24, 0.15), Transform3D(), wood)
	b.box(Vector3(0, 1.19, 0), Vector3(0.16, 0.11, 0.16), Transform3D(), PaperKit.CREAM)
	for height: float in [0.38, 0.88]:
		b.box(Vector3(0, height, -0.085), Vector3(1.0, 0.13, 0.08), Transform3D(), wood.lightened(0.13))
	return _out(b, 0.46, true, 1.24, 0.55)


## A big roadside billboard, tilted back on struts.
static func billboard(rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var sp: Array = SPONSORS[rng.randi() % SPONSORS.size()]
	var bg := Color(sp[1])
	var fg := Color(sp[2])
	var art: String = SPONSOR_ART.get(sp[0], "")
	var printed := art != ""
	var pitch := -0.28
	var bw := 4.44 if printed else maxf(4.4, text_width(sp[0], 76) + 0.8)
	var bh := 2.34 if printed else 2.2
	var T := Transform3D(Basis(Vector3.RIGHT, pitch), Vector3(0, 0.3, 0))
	b.card(PaperKit.rrect(bw, bh, 0.08, 0, 0), T, Color("#efe3c8") if printed else bg, {"thick": 0.06, "edge": 0.05, "lip": 0.06})
	if not printed:
		b.card(PaperKit.rrect(bw - 0.4, 0.12, 0.04, 0, 0.55), T * Transform3D(Basis(), Vector3(0, 0, 0.035)), fg, {"thick": 0.005, "edge": 0.0, "lip": 0.0, "sides": false})
	for x in [-bw * 0.36, bw * 0.36]:
		var top := T * Vector3(x, bh - 0.1, 0)
		b.box(Vector3(x, top.y * 0.5, top.z - 0.1), Vector3(0.16, top.y, 0.16), Transform3D(), Color("#6a4a32"))
	var out := _out(b, bw * 0.23, true, 2.0, 0.55)
	if printed:
		out["decals"] = [{"tex": "res://assets/sponsors/%s_billboard.png" % art, "pos": T * Vector3(0, bh * 0.5, 0.042), "pitch": pitch, "size": Vector2(4.2, 2.1)}]
	else:
		out["labels"] = [{"text": sp[0], "pos": T * Vector3(0, 1.4, 0.04), "yaw": 0.0, "pitch": pitch, "size": 76, "color": fg},
			{"text": "RALLY PARTNER", "pos": T * Vector3(0, 0.85, 0.04), "yaw": 0.0, "pitch": pitch, "size": 36, "color": fg}]
	out["breakable"] = true
	return out


## Warning triangle on a post with a word plate underneath ("{TEXT}": JUMP / WATER / CHICANE ...).
static func warn_sign(rng: RandomNumberGenerator) -> Dictionary:
	var glb: ArrayMesh = PropLib.mesh("sign_warn")
	if glb != null:
		return {"mesh": glb, "r": 0.3, "solid": true, "h": 2.5, "size": 0.35, "breakable": true,
			"labels": [_label("{TEXT}", Vector3(0, 1.16, 0.052), 0.0, 40, Color("#2b2b2b"))]}
	var b := PaperKit.Builder.new(rng.randi())
	b.card(PaperKit.rect(0.14, 1.9), Transform3D(), Color("#5a5a5a"), {"thick": 0.05, "edge": 0.0, "lip": 0.0})
	var tri := PackedVector2Array([Vector2(-0.6, 1.5), Vector2(0.6, 1.5), Vector2(0, 2.5)])
	b.card(tri, Transform3D(), Color("#c8553d"), {"thick": 0.05, "edge": 0.04, "lip": 0.04})
	b.card(PaperKit.scaled(tri, 0.68, Vector2(0, 1.82)), Transform3D(Basis(), Vector3(0, 0, 0.035)), PaperKit.CREAM, {"thick": 0.01, "edge": 0.0, "lip": 0.0, "sides": false})
	b.card(PaperKit.rect(0.08, 0.3, 0, 1.68), Transform3D(Basis(), Vector3(0, 0, 0.045)), Color("#2b2b2b"), {"thick": 0.005, "edge": 0.0, "lip": 0.0, "sides": false})
	b.card(PaperKit.circle(0.05, 0, 1.6, 6), Transform3D(Basis(), Vector3(0, 0, 0.045)), Color("#2b2b2b"), {"thick": 0.005, "edge": 0.0, "lip": 0.0, "sides": false})
	b.card(PaperKit.rrect(1.3, 0.42, 0.05, 0, 0.95), Transform3D(), PaperKit.CREAM, {"thick": 0.04, "edge": 0.03, "lip": 0.0})
	var out := _out(b, 0.3, true, 2.5, 0.35)
	out["labels"] = [_label("{TEXT}", Vector3(0, 1.16, 0.03), 0.0, 40, Color("#2b2b2b"))]
	out["breakable"] = true
	return out


## Distance board ("{TEXT}": 1 KM, 2 KM ...).
static func km_board(rng: RandomNumberGenerator) -> Dictionary:
	var glb: ArrayMesh = PropLib.mesh("sign_km")
	if glb != null:
		return {"mesh": glb, "r": 0.3, "solid": true, "h": 1.7, "size": 0.3, "breakable": true,
			"labels": [_label("{TEXT}", Vector3(0, 1.0, 0.052), 0.0, 44, Color("#2b2b2b"))]}
	var b := PaperKit.Builder.new(rng.randi())
	b.card(PaperKit.rect(0.12, 1.2), Transform3D(), Color("#5a5a5a"), {"thick": 0.05, "edge": 0.0, "lip": 0.0})
	b.card(PaperKit.rrect(1.1, 0.7, 0.06, 0, 1.0), Transform3D(), Color("#f2f2ee"), {"thick": 0.05, "edge": 0.04, "lip": 0.0})
	b.card(PaperKit.rrect(1.0, 0.08, 0.02, 0, 1.08), Transform3D(Basis(), Vector3(0, 0, 0.03)), Color("#3f6fa8"), {"thick": 0.005, "edge": 0.0, "lip": 0.0, "sides": false})
	var out := _out(b, 0.3, true, 1.7, 0.3)
	out["labels"] = [_label("{TEXT}", Vector3(0, 1.4, 0.03), 0.0, 44, Color("#2b2b2b"))]
	out["breakable"] = true
	return out


## Sponsor feather flag on a bent pole.
static func feather_flag(rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	var sp: Array = SPONSORS[rng.randi() % SPONSORS.size()]
	b.card(PaperKit.rect(0.07, 3.2), Transform3D(), Color("#3a3430"), {"thick": 0.04, "edge": 0.0, "lip": 0.0})
	var f := PackedVector2Array([Vector2(0.05, 0.6), Vector2(0.75, 0.75), Vector2(0.85, 2.4), Vector2(0.55, 3.1), Vector2(0.05, 3.15)])
	b.card(f, Transform3D(), Color(sp[1]), {"thick": 0.02, "edge": 0.03, "lip": 0.03})
	b.card(PaperKit.scaled(f, 0.55, Vector2(0.45, 1.9)), Transform3D(Basis(), Vector3(0, 0, 0.015)), Color(sp[2]), {"thick": 0.005, "edge": 0.0, "lip": 0.0})
	var out := _out(b, 0.25, false, 3.2, 0.4)
	out["breakable"] = true
	return out


## Road-edge marker post: chunky red-and-cream striped card post with a reflector dot.
static func marker_post(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var glb: ArrayMesh = PropLib.mesh("marker_post")
	if glb != null:
		return {"mesh": glb, "r": 0.22, "solid": true, "h": 1.1, "size": 0.25}
	var b := PaperKit.Builder.new(rng.randi())
	var h := 1.1
	for k in 2:
		var xf := _y(k * PI * 0.5 + 0.4)
		b.card(PaperKit.rrect(0.26, h, 0.06), xf, PaperKit.CREAM, {"thick": 0.05, "edge": 0.03, "lip": 0.0})
		for side in [1.0, -1.0]:
			b.card(PaperKit.rect(0.24, 0.2, 0, h * 0.62), xf * Transform3D(Basis(), Vector3(0, 0, 0.03 * side)), Color("#c8553d"), {"thick": 0.01, "edge": 0.0, "lip": 0.0})
			b.card(PaperKit.circle(0.06, 0, h * 0.85, 8), xf * Transform3D(Basis(), Vector3(0, 0, 0.035 * side)), Color("#e8b04a"), {"thick": 0.01, "edge": 0.0, "lip": 0.0, "sides": false})
	return _out(b, 0.22, true, h, 0.25)


## Spectator tape: two stakes and a red-and-cream ribbon card between them (6 units long).
static func tape(pal: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var b := PaperKit.Builder.new(rng.randi())
	for x in [-3.0, 0.0, 3.0]:
		for k in 2:
			b.card(PaperKit.rect(0.12, 1.0, 0, 0), Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3(x, 0, 0)), Color("#6a4a32"), {"thick": 0.04, "edge": 0.0, "lip": 0.0})
	for i in 12:
		var x0 := -3.0 + i * 0.5
		var sag := sin(float(i % 6) / 6.0 * PI) * 0.06
		var c := Color("#c8553d") if i % 2 == 0 else PaperKit.CREAM
		b.card(PaperKit.rect(0.5, 0.14, x0 + 0.25, 0.8 - sag), Transform3D(), c, {"thick": 0.01, "edge": 0.0, "lip": 0.0})
	return _out(b, 0.3, false, 1.0, 0.3)


## Chevron board pointing the way of the bend (dir +1 = arrows point to the card's +X).
static func chevron(dir: float) -> ArrayMesh:
	var glb: ArrayMesh = PropLib.mesh("sign_chevron_r" if dir > 0.0 else "sign_chevron_l")
	if glb != null:
		return glb
	var b := PaperKit.Builder.new(7)
	var red := Color("#c8553d")
	var ink := Color("#3a3430")
	for x in [-0.9, 0.9]:
		b.card(PaperKit.rect(0.16, 1.2, x, 0), Transform3D(), ink, {"thick": 0.05})
	b.card(PaperKit.rrect(2.6, 0.9, 0.08, 0, 1.0), Transform3D(), red, {"thick": 0.06})
	for side in [1.0, -1.0]:
		for k in 3:
			var cx := (-0.75 + k * 0.75) * dir
			var arrow := PackedVector2Array([Vector2(cx - 0.25 * dir, 1.15), Vector2(cx - 0.05 * dir, 1.15), Vector2(cx + 0.2 * dir, 1.45),
				Vector2(cx - 0.05 * dir, 1.75), Vector2(cx - 0.25 * dir, 1.75), Vector2(cx, 1.45)])
			b.card(arrow, Transform3D(Basis(), Vector3(0, 0, 0.045 * side)), PaperKit.CREAM, {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	return b.mesh()


## Start / finish gantry spanning the road.
static func split_gantry(span: float) -> ArrayMesh:
	var b := PaperKit.Builder.new(24)
	var metal := Color("#555954")
	for side: float in [-1, 1]:
		var x := side * span * 0.5
		for leg: float in [-0.22, 0.22]:
			b.box(Vector3(x + leg, 2.22, 0), Vector3(0.12, 4.64, 0.22), Transform3D(), metal)
		for k in 5:
			var angle := 0.44 if k % 2 == 0 else -0.44
			b.box(Vector3.ZERO, Vector3(0.085, 1.02, 0.13), Transform3D(Basis(Vector3.BACK, angle), Vector3(x, k * 0.9 + 0.42, 0)), metal)
	b.box(Vector3(0, 4.5, 0), Vector3(span + 0.65, 0.82, 0.29), Transform3D(), Color("#326b69"))
	b.box(Vector3(0, 4.95, 0), Vector3(span + 0.78, 0.10, 0.34), Transform3D(), PaperKit.CREAM)
	return b.mesh()


static func arch(span: float, finish: bool) -> ArrayMesh:
	var b := PaperKit.Builder.new(11 if finish else 13)
	var post := Color("#3a3430")
	var banner := Color("#efe3c8")
	var h := 4.2
	for x in [-span * 0.5, span * 0.5]:
		b.box(Vector3(x, h * 0.5, 0), Vector3(0.45, h, 0.45), Transform3D(), post)
	b.card(PaperKit.rect(span + 0.8, 1.2, 0, h - 0.6), Transform3D(), banner, {"thick": 0.08})
	var n := int(span / 0.6)
	for side in [1.0, -1.0]:
		for i in n:
			for row in 2:
				if (i + row) % 2 == 0:
					var sq := PaperKit.rect(0.55, 0.5, -span * 0.5 + 0.4 + i * 0.6, h - 0.52 + row * 0.5)
					b.card(sq, Transform3D(Basis(), Vector3(0, 0, 0.05 * side)), Color("#2e2a28") if finish else Color("#c8553d"), {"thick": 0.01, "edge": 0.0, "lip": 0.0, "sides": false})
		# Bunting under the banner.
		for i in int(span / 0.9):
			var x := -span * 0.5 + 0.45 + i * 0.9
			var tri := PackedVector2Array([Vector2(x - 0.3, h - 0.62), Vector2(x + 0.3, h - 0.62), Vector2(x, h - 1.1)])
			var cols := [Color("#c8553d"), Color("#e8b04a"), Color("#3f6fa8"), Color("#2f8a8a")]
			b.card(tri, Transform3D(Basis(), Vector3(0, 0, 0.1 * side)), cols[i % 4], {"thick": 0.02, "edge": 0.02, "lip": 0.0})
	return b.mesh()


## A puddle printed on the road: stepped blue-grey tones, a cream ripple dash.
static func puddle(rng: RandomNumberGenerator) -> ArrayMesh:
	var b := PaperKit.Builder.new(rng.randi())
	var r := rng.randf_range(1.0, 2.0)
	var lay := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	b.card(PaperKit.blob(r, 0, 0, 5, 0.1, rng.randi(), 20, 0.65), lay, Color("#6a7c88"), {"thick": 0.02, "edge": 0.04, "lip": 0.0})
	b.card(PaperKit.blob(r * 0.62, r * 0.1, 0.05, 4, 0.12, rng.randi(), 16, 0.6), lay * Transform3D(Basis(), Vector3(0, 0, 0.015)), Color("#7f93a0"), {"thick": 0.01, "edge": 0.0, "lip": 0.0})
	b.card(PaperKit.rrect(r * 0.5, 0.08, 0.04, -r * 0.2, -0.1), lay * Transform3D(Basis(), Vector3(0, 0, 0.025)), Color("#d8dde0"), {"thick": 0.01, "edge": 0.0, "lip": 0.0})
	return b.mesh()


