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
}

static var _fonts := {}
static var _tex := {}


## "cond" = Roboto Condensed (headings, buttons, labels), "body" = Roboto, "hand" = Caveat (co-driver notes),
## "stencil" = Saira Stencil One (big card titles).
static func font(face := "cond", weight := 700, italic := false) -> Font:
	var key := "%s%d%s" % [face, weight, italic]
	if _fonts.has(key):
		return _fonts[key]
	var path: String = FONT_FILES[face]
	var f: Font
	if ResourceLoader.exists(path):
		var base := load(path) as Font
		if face == "stencil":
			f = base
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
