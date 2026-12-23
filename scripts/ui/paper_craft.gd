class_name PaperCraft
extends RefCounted
## Drawing kit for the cut-and-fold UI: fonts, cardboard and paper grain, torn edges, tape, paperclips and
## binder clips. Everything is generated at run time, so there are no extra images to ship and every screen
## scales to any phone or tablet.

const KRAFT := Color("#b98c5a")
const KRAFT_DARK := Color("#7d5a38")
const KRAFT_LIGHT := Color("#d3ad7c")
const SHEET := Color("#f7f0e0")
const SHEET_EDGE := Color("#d8c8a4")
const INK := Color("#2c2018")
const RED := Color("#d33a2a")
const RED_DARK := Color("#972a1d")
const TAPE := Color(0.94, 0.86, 0.62, 0.9)
const SHADOW := Color(0.2, 0.11, 0.04, 0.32)

const FONT_FILES := {
	"cond": "res://assets/fonts/RobotoCondensed.ttf",
	"body": "res://assets/fonts/Roboto.ttf",
	"hand": "res://assets/fonts/Caveat.ttf",
	"stencil": "res://assets/fonts/SairaStencilOne.ttf",
	"big": "res://assets/fonts/Tomorrow-Black.ttf",
}

static var _fonts := {}
static var _tex := {}


## "cond" = Roboto Condensed (headings, buttons, labels), "body" = Roboto, "hand" = Caveat (co-driver notes),
## "stencil" = Saira Stencil One (big card titles), "big" = Tomorrow Black (the title-picture lettering, car choice page).
static func font(face := "cond", weight := 700, italic := false) -> Font:
	if face == "stencil":   # solid heavy condensed capitals read better than a stencil cut
		face = "cond"
		weight = 900
	var key := "%s%d%s" % [face, weight, italic]
	if _fonts.has(key):
		return _fonts[key]
	var path: String = FONT_FILES[face]
	var f: Font
	if ResourceLoader.exists(path):
		var base := load(path) as Font
		if face == "stencil":
			f = base
		elif face == "big":   # it has no letters beyond the Latin ones, so the other face stands in
			f = FontVariation.new()
			f.base_font = base
			f.fallbacks = [font("cond", 900)]
		else:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
			if italic:
				fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(-0.2, 1), Vector2.ZERO)
			f = fv
	else:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Roboto", "Arial", "sans-serif"])
		sf.font_weight = weight
		f = sf
	_fonts[key] = f
	return f


## A seamless, subtly mottled tile in `base` (cardboard, paper fibre).
static func grain(key: String, base: Color, amount: float, freq: float, seed_v: int, size := 160) -> Texture2D:
	if _tex.has(key):
		return _tex[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.seed = seed_v
	var raw := n.get_seamless_image(size, size)
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := raw.get_pixel(x, y).r - 0.5
			img.set_pixel(x, y, base.lightened(v * amount) if v > 0.0 else base.darkened(-v * amount))
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t


static func kraft_tex() -> Texture2D:
	return grain("kraft", KRAFT, 0.55, 0.05, 3)


static func fibre_tex() -> Texture2D:
	return grain("fibre", SHEET, 0.16, 0.32, 9)


static func rounded(bg: Color, radius: int, border := Color(0, 0, 0, 0), bw := 0, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw)
	if shadow > 0:
		s.shadow_color = SHADOW
		s.shadow_size = shadow
		s.shadow_offset = Vector2(3, 5)
	s.anti_aliasing = true
	return s


## The outline of `rect` with a hand-torn, slightly wobbly edge. The same `seed_v` always gives the same tear.
static func torn(rect: Rect2, seed_v: int, amp := 2.2, step := 15.0) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var pts := PackedVector2Array()
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var dist := a.distance_to(b)
		var steps := maxi(2, int(dist / step))
		var nrm := (b - a).orthogonal().normalized()
		for k in steps:
			var off := rng.randf_range(-amp, amp) if k > 0 else 0.0
			pts.append(a.lerp(b, float(k) / steps) + nrm * off)
	return pts


## A zig-zag line along a rectangle: the corrugation showing at the edge of the cardboard.
static func zigzag(ci: CanvasItem, rect: Rect2, color: Color, tooth := 7.0, width := 1.5) -> void:
	var pts := PackedVector2Array()
	var x := rect.position.x
	var up := false
	while x < rect.end.x:
		pts.append(Vector2(x, rect.position.y + (0.0 if up else tooth * 0.6)))
		x += tooth
		up = not up
	if pts.size() > 1:
		ci.draw_polyline(pts, color, width, true)


## A strip of translucent tape stuck across a corner.
static func tape(ci: CanvasItem, center: Vector2, angle: float, w := 78.0, h := 26.0) -> void:
	ci.draw_set_transform(center, angle, Vector2.ONE)
	var hw := w * 0.5
	var hh := h * 0.5
	var pts := PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh)])
	var teeth := 4
	for i in teeth + 1:
		pts.append(Vector2(hw + (3.0 if i % 2 == 1 else -1.0), -hh + h * float(i) / teeth))
	pts.append(Vector2(-hw, hh))
	for i in range(teeth, -1, -1):
		pts.append(Vector2(-hw + (3.0 if i % 2 == 1 else -1.0), -hh + h * float(i) / teeth))
	ci.draw_colored_polygon(pts, TAPE)
	ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.6, 0.45, 0.2, 0.35), 1.0, true)
	ci.draw_line(Vector2(-hw + 6, -hh + 5), Vector2(hw - 6, -hh + 5), Color(1, 1, 1, 0.4), 2.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _arc(center: Vector2, r: float, a0: float, a1: float, n := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a: float = lerpf(a0, a1, float(i) / n)
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts


## A steel paperclip, `pos` being the top-left of its 26 x 78 box.
static func paperclip(ci: CanvasItem, pos: Vector2, scale := 1.0) -> void:
	var p := PackedVector2Array()
	p.append(Vector2(8, 34))
	p.append(Vector2(8, 66))
	p.append_array(_arc(Vector2(13, 66), 5.0, PI, 0.0, 6))
	p.append(Vector2(18, 20))
	p.append_array(_arc(Vector2(11, 20), 7.0, 0.0, -PI, 8))
	p.append(Vector2(4, 62))
	p.append_array(_arc(Vector2(13, 62), 9.0, PI, 0.0, 8))
	p.append(Vector2(22, 8))
	p.append_array(_arc(Vector2(14, 8), 8.0, 0.0, -PI * 0.5, 4))
	for i in p.size():
		p[i] = pos + p[i] * scale
	ci.draw_polyline(p, Color("#6f757c"), 3.4 * scale, true)
	ci.draw_polyline(p, Color("#d4d9de"), 1.6 * scale, true)


## A black binder clip with silver wire handles, centred on `center`.
static func binder_clip(ci: CanvasItem, center: Vector2, w := 108.0) -> void:
	var h := w * 0.5
	var body := PackedVector2Array([
		center + Vector2(-w * 0.5, 0), center + Vector2(w * 0.5, 0),
		center + Vector2(w * 0.36, h), center + Vector2(-w * 0.36, h)])
	ci.draw_arc(center + Vector2(-w * 0.34, 0), w * 0.12, PI, TAU, 12, Color("#b9bec4"), 4.0, true)
	ci.draw_arc(center + Vector2(w * 0.34, 0), w * 0.12, PI, TAU, 12, Color("#b9bec4"), 4.0, true)
	ci.draw_colored_polygon(body, Color("#1d1a18"))
	ci.draw_line(center + Vector2(-w * 0.44, 6), center + Vector2(w * 0.44, 6), Color(1, 1, 1, 0.14), 3.0)


# --- Paper pieces: hand-cut outlines, peeled corners, crumple creases and layered shadows ------------------

static var _ops_cache := {}


static func _push(pts: PackedVector2Array, p: Vector2) -> void:
	if pts.size() == 0 or pts[pts.size() - 1].distance_to(p) > 0.6:
		pts.append(p)


static func _edge_pts(pts: PackedVector2Array, rng: RandomNumberGenerator, a: Vector2, b: Vector2, nrm: Vector2, amp: float, step: float) -> void:
	var n := maxi(1, int(a.distance_to(b) / maxf(step, 4.0)))
	for k in n:
		var off := rng.randf_range(-amp, amp) if k > 0 else 0.0
		_push(pts, a.lerp(b, float(k) / n) + nrm * off)


## The outline of a paper piece: softly rounded corners, a hand-cut wobble along the edges and, with `fold` > 0,
## the bottom-right corner cut away (where a folded flap goes).
static func paper_outline(rect: Rect2, seed_v: int, radius: float, amp: float, step: float, fold: float) -> PackedVector2Array:
	# Keep the corner folds, then roughen the long cuts between them.
	var pts := PackedVector2Array()
	var c := clampf(radius * 1.15, 0.0, minf(rect.size.x, rect.size.y) * 0.3)
	var f := minf(fold, minf(rect.size.x, rect.size.y) * 0.45)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	pts.append(Vector2(x0 + c, y0))
	pts.append(Vector2(x1 - c, y0))
	if c > 0.5:
		pts.append(Vector2(x1, y0 + c))
	if f > 1.0:
		pts.append(Vector2(x1, y1 - f))
		pts.append(Vector2(x1 - f, y1))
	else:
		pts.append(Vector2(x1, y1 - c))
		if c > 0.5:
			pts.append(Vector2(x1 - c, y1))
	pts.append(Vector2(x0 + c, y1))
	if c > 0.5:
		pts.append(Vector2(x0, y1 - c))
	pts.append(Vector2(x0, y0 + c))
	if minf(rect.size.x, rect.size.y) < 15 or amp <= 0:
		return pts
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var rough := PackedVector2Array()
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if a.distance_squared_to(b) > 0.01:
			_edge_pts(rough, rng, a, b, (b - a).normalized().orthogonal(), amp * 0.8, step)
	return rough


static func _side_pt(rect: Rect2, side: int, t: float) -> Vector2:
	match side:
		0: return Vector2(rect.position.x + rect.size.x * t, rect.position.y)
		1: return Vector2(rect.end.x, rect.position.y + rect.size.y * t)
		2: return Vector2(rect.position.x + rect.size.x * t, rect.end.y)
	return Vector2(rect.position.x, rect.position.y + rect.size.y * t)


static func _shade(pts: PackedVector2Array, rect: Rect2, base: Color, light: float) -> PackedColorArray:
	var cols := PackedColorArray()
	var hi := base.lightened(0.07 * light)
	var lo := base.darkened(0.10 * light)
	for p in pts:
		var t := clampf(((p.x - rect.position.x) / maxf(rect.size.x, 1.0) + (p.y - rect.position.y) / maxf(rect.size.y, 1.0)) * 0.5, 0.0, 1.0)
		cols.append(hi.lerp(lo, t))
	return cols


## The drawing instructions for one paper piece. `o` keys (all optional): fill, edge, edge_w, seed, radius, amp, step,
## fold (peeled corner size), flap (colour of the peeled flap), shadow (0 to 1.5), light (0 to 1), crumple, backing
## (a second colour showing as a border around the paper) and backing_w.
static func paper_ops(rect: Rect2, o: Dictionary) -> Array:
	var seed_v: int = int(o.get("seed", 1))
	var fill: Color = o.get("fill", SHEET)
	var edge: Color = o.get("edge", SHEET_EDGE)
	var edge_w: float = o.get("edge_w", 1.5)
	var radius: float = o.get("radius", 6.0)
	var amp: float = o.get("amp", 1.2)
	var step: float = o.get("step", 12.0)
	var fold: float = o.get("fold", 0.0)
	var shadow: float = o.get("shadow", 0.8)
	var light: float = o.get("light", 0.7)
	var has_back: bool = o.has("backing")
	var ops: Array = []
	var outer := paper_outline(rect, seed_v, radius, amp * (1.5 if has_back else 1.0), step, 0.0 if has_back else fold)
	# A solid kraft extrusion under the piece (a die-cut sheet standing off the board).
	if shadow > 0.0:
		var depth := 3.0 + minf(shadow, 1.5) * 1.5
		var sp := PackedVector2Array(outer)
		for q in sp.size():
			sp[q] += Vector2(0.0, depth)
		ops.append({"k": "poly", "pts": sp, "cols": PackedColorArray([Color("#8c6d46")])})
		ops.append({"k": "poly", "pts": PackedVector2Array([Vector2(rect.position.x + 6, rect.end.y + depth + 2), Vector2(rect.end.x - 2, rect.end.y + depth + 2), Vector2(rect.end.x + 4, rect.end.y + depth + 6), Vector2(rect.position.x + 12, rect.end.y + depth + 6)]), "cols": PackedColorArray([Color(0.1, 0.06, 0.02, 0.12)])})
	var paper_rect := rect
	var paper_pts := outer
	if has_back:
		var bc: Color = o["backing"]
		ops.append({"k": "poly", "pts": outer, "cols": _shade(outer, rect, bc, light)})
		ops.append({"k": "line", "pts": outer + PackedVector2Array([outer[0]]), "col": bc.darkened(0.3), "w": 2.0})
		var flutes := PackedVector2Array()
		for x in range(12, int(rect.size.x) - 12, 2):
			var wave := 0.5 + 0.5 * cos(float(x) * TAU / 11.0)
			flutes.append(Vector2(x, rect.end.y - 2.5 - wave * 3.8))
		if flutes.size() > 1:
			ops.append({"k": "line", "pts": flutes, "col": Color("#694c33"), "w": 3.0})
			ops.append({"k": "line", "pts": flutes, "col": Color("#d4ae7a"), "w": 1.3})
		var bw: float = o.get("backing_w", 8.0)
		paper_rect = rect.grow(-bw)
		paper_pts = paper_outline(paper_rect, seed_v + 5, maxf(radius - 2.0, 1.0), amp, step, fold)
	ops.append({"k": "poly", "pts": paper_pts, "cols": _shade(paper_pts, paper_rect, fill, light)})
	if o.get("crumple", false) and paper_rect.size.x > 90.0 and paper_rect.size.y > 60.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v * 31 + 7
		var inset := paper_rect.grow(-maxf(radius, 6.0))
		var n := clampi(int(paper_rect.size.x * paper_rect.size.y / 40000.0) + 3, 3, 8)
		for i in n:
			var s1 := rng.randi() % 4
			var s2 := (s1 + 1 + rng.randi() % 3) % 4
			var a := _side_pt(inset, s1, rng.randf_range(0.08, 0.92))
			var b := _side_pt(inset, s2, rng.randf_range(0.08, 0.92))
			if i < 2:
				ops.append({"k": "poly", "pts": PackedVector2Array([_side_pt(inset, 0, rng.randf()), a, b]), "cols": PackedColorArray([Color(1, 1, 1, 0.07) if i == 0 else Color(0.3, 0.18, 0.08, 0.045)])})
			ops.append({"k": "seg", "a": a, "b": b, "col": Color(0.3, 0.18, 0.08, 0.075), "w": 1.4})
			ops.append({"k": "seg", "a": a + Vector2(1.4, 1.4), "b": b + Vector2(1.4, 1.4), "col": Color(1, 1, 1, 0.22), "w": 1.4})
	ops.append({"k": "line", "pts": paper_pts + PackedVector2Array([paper_pts[0]]), "col": edge.lerp(INK, 0.55), "w": maxf(edge_w, 2.0)})
	if fold > 1.0:
		var f := minf(fold, minf(paper_rect.size.x, paper_rect.size.y) * 0.45)
		var A := Vector2(paper_rect.end.x - f, paper_rect.end.y)
		var B := Vector2(paper_rect.end.x, paper_rect.end.y - f)
		var C := Vector2(paper_rect.end.x - f, paper_rect.end.y - f)
		var flap: Color = o.get("flap", fill.darkened(0.1))
		ops.append({"k": "poly", "pts": PackedVector2Array([A + Vector2(-3, 2), B + Vector2(2, -3), C + Vector2(-3, -3)]), "cols": PackedColorArray([Color(0.2, 0.1, 0.03, 0.22)])})
		ops.append({"k": "poly", "pts": PackedVector2Array([A, B, C]), "cols": PackedColorArray([flap.lightened(0.05), flap.lightened(0.05), flap.darkened(0.14)])})
		ops.append({"k": "line", "pts": PackedVector2Array([A, C, B]), "col": Color(edge, 0.8), "w": 1.2})
	return ops


static func ops_for(rect_size: Vector2, o: Dictionary) -> Array:
	var key := "%d,%d,%d" % [int(rect_size.x), int(rect_size.y), o.hash()]
	if _ops_cache.has(key):
		return _ops_cache[key]
	if _ops_cache.size() > 600:
		_ops_cache.clear()
	var ops := paper_ops(Rect2(Vector2.ZERO, rect_size), o)
	_ops_cache[key] = ops
	return ops


## Draw ops from `paper_ops` onto a control (at its current transform).
static func draw_ops(ci: CanvasItem, ops: Array) -> void:
	for op in ops:
		match op["k"]:
			"poly":
				ci.draw_polygon(op["pts"], op["cols"])
			"line":
				ci.draw_polyline(op["pts"], op["col"], op["w"], true)
			"seg":
				ci.draw_line(op["a"], op["b"], op["col"], op["w"], true)


## The same ops on a raw canvas item (used by the PaperBox stylebox).
static func draw_ops_rid(rid: RID, ops: Array) -> void:
	for op in ops:
		match op["k"]:
			"poly":
				RenderingServer.canvas_item_add_polygon(rid, op["pts"], op["cols"])
			"line":
				RenderingServer.canvas_item_add_polyline(rid, op["pts"], PackedColorArray([op["col"]]), op["w"], true)
			"seg":
				RenderingServer.canvas_item_add_line(rid, op["a"], op["b"], op["col"], op["w"], true)
