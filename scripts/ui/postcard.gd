class_name Postcard
extends Control
## The result screens' souvenir postcard: a wooden desk, a couple of loose cards underneath, the card itself with a
## crease down the middle, an inked title stamp with a ribbon, a postage stamp with a postmark, an optional
## polaroid of the stage with a rosette pinned on it, and perforated ticket buttons straddling the bottom edge.
## Everything is placed from fractions of the card rectangle, so text and art line up on any screen shape.
##   body : an HBox that fills the card below the title; its two children sit on the left and right page.
##   bar  : the ticket buttons.

const CARD_FILL := Color("#f6eedb")
const INK := Color("#2c2018")
const SLATE := Color("#33475c")
const CARD_W := 0.93      # card width / screen width
const CARD_H := 0.86      # card height / screen height
const CARD_TOP := 0.03
const CREASE := 0.49      # crease position across the card
const BODY_L := 0.04
const BODY_R := 0.04
const BODY_TOP := 0.305   # body top / card height
const BODY_BOTTOM := 0.90

var title := "STAGE COMPLETE":
	set(v):
		title = v
		queue_redraw()
var subtitle := "":
	set(v):
		subtitle = v
		queue_redraw()
var stamp_value := "300":
	set(v):
		stamp_value = v
		queue_redraw()
var photo: Texture2D
var car: Texture2D   # your car, drawn standing on the photo
var medal: Control
var body := HBoxContainer.new()
var bar := HBoxContainer.new()
var card := Rect2()


## Where the two pages divide inside the body, as a fraction of its width.
static func body_split() -> float:
	return (CREASE - BODY_L) / (1.0 - BODY_L - BODY_R)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 0)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_theme_constant_override("separation", 6)
	bar.alignment = BoxContainer.ALIGNMENT_END
	add_child(body)
	add_child(bar)
	bar.minimum_size_changed.connect(_layout)
	resized.connect(_layout)


func _ready() -> void:
	_layout()


func _layout() -> void:
	var w := size.x * CARD_W
	var h := size.y * CARD_H
	card = Rect2(Vector2((size.x - w) * 0.5, size.y * CARD_TOP), Vector2(w, h))
	body.position = card.position + Vector2(card.size.x * BODY_L, card.size.y * BODY_TOP)
	body.size = Vector2(card.size.x * (1.0 - BODY_L - BODY_R), card.size.y * (BODY_BOTTOM - BODY_TOP))
	var bar_w := maxf(card.size.x * 0.66, bar.get_combined_minimum_size().x)   # a long row grows to the left, never off the screen
	bar.size = Vector2(bar_w, 84.0)
	bar.position = Vector2(card.end.x - card.size.x * 0.035 - bar_w, card.end.y - 38.0)
	if medal:
		var s := minf(card.size.x / 1488.0, card.size.y / 720.0) * 0.78
		medal.scale = Vector2(s, s)
		medal.pivot_offset = Vector2.ZERO
		medal.position = card.position + Vector2(card.size.x * 0.085, card.size.y * 0.11)
	queue_redraw()


func photo_rect() -> Rect2:
	var l := card.position.x + card.size.x * 0.06
	var r := card.position.x + card.size.x * (CREASE - 0.03)
	var t := card.position.y + card.size.y * 0.315
	var b := card.position.y + card.size.y * 0.915
	return Rect2(l, t, r - l, b - t)


# ---- drawing helpers -------------------------------------------------------------------------------

func _piece(rect: Rect2, angle: float, o: Dictionary) -> void:
	draw_set_transform_matrix(Transform2D(angle, rect.get_center()) * Transform2D(0.0, -rect.size * 0.5))
	PaperCraft.draw_ops(self, PaperCraft.ops_for(rect.size, o))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _soft_shadow(rect: Rect2, angle: float, depth: float) -> void:
	# a few offset, fading dark layers: the shadow the piece throws on whatever is under it
	for i in 7:
		var f := float(i + 1) / 7.0
		var grow := depth * (1.0 - f) * 1.1
		var r := Rect2(rect.position + Vector2(depth * 0.3, depth * 0.6), rect.size).grow(grow)
		draw_set_transform_matrix(Transform2D(angle, r.get_center()) * Transform2D(0.0, -r.size * 0.5))
		draw_rect(Rect2(Vector2.ZERO, r.size), Color(0.12, 0.06, 0.02, 0.045 + 0.03 * f))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _text_at(text: String, font: Font, fs: int, centre: Vector2, col: Color) -> void:
	var s := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	draw_string(font, Vector2(centre.x - s.x * 0.5, centre.y + (asc - desc) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _fit_size(text: String, font: Font, fs: int, max_w: float) -> int:
	while fs > 18 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 2
	return fs


func _draw() -> void:
	if card.size.x <= 0.0:
		return
	_draw_desk()
	_draw_cards()
	_draw_title(Vector2(card.position.x + card.size.x * 0.5, card.position.y + card.size.y * 0.125), card.size.x * 0.37)
	_draw_postage()
	if photo:
		_draw_photo()


static var _grain: Array = []


static func _grain_tex(i: int) -> Texture2D:
	if _grain.is_empty():
		for k in 3:
			var n := FastNoiseLite.new()
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.seed = 11 + k * 5
			n.frequency = 0.012 + 0.01 * float(k)
			n.fractal_octaves = 3
			_grain.append(ImageTexture.create_from_image(n.get_image(768, 24)))
	return _grain[i % 3]


func _draw_desk() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color("#9d7046"))
	var plank := maxf(90.0, size.y * 0.16)
	var y := 0.0
	var k := 0
	while y < size.y:
		var pr := Rect2(0, y, size.x, plank)
		var tint := Color("#a2754a").darkened(0.04 * float(k % 3)).lightened(0.03 * float((k + 1) % 2))
		draw_rect(pr, tint)
		# long wood grain: stretched noise, a light and a dark pass
		draw_texture_rect(_grain_tex(k), pr, false, Color(0.20, 0.10, 0.03, 0.55))
		draw_texture_rect(_grain_tex(k + 1), Rect2(pr.position + Vector2(-80, 12), pr.size), false, Color(1.0, 0.85, 0.6, 0.20))
		for g in 6:
			var gy := y + plank * (0.10 + 0.15 * float(g)) + float((k * 7 + g * 13) % 9)
			draw_line(Vector2(0, gy), Vector2(size.x, gy + float((k + g) % 5) - 2.0), Color(0.3, 0.17, 0.08, 0.12), 2.0)
		# the seam, with a lit upper lip and a shadow beneath it
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.15, 0.07, 0.02, 0.75), 3.0)
		draw_line(Vector2(0, y + 3), Vector2(size.x, y + 3), Color(1, 0.9, 0.7, 0.16), 2.0)
		draw_rect(Rect2(0, y + 4, size.x, 10), Color(0.1, 0.05, 0.02, 0.10))
		y += plank
		k += 1
	draw_texture_rect(PaperCraft.kraft_tex(), r, true, Color(1, 1, 1, 0.14))
	# scuffs and dents in the table
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 26:
		var p := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		var d := Vector2.from_angle(rng.randf_range(-0.3, 0.3)) * rng.randf_range(10.0, 40.0)
		draw_line(p, p + d, Color(0.95, 0.85, 0.65, 0.10), 1.5)
		draw_line(p + Vector2(0, 2), p + d + Vector2(0, 2), Color(0.1, 0.05, 0.02, 0.12), 1.2)
	# a darker rim toward the screen edges and a soft pool of light in the middle
	var edge := Color(0.1, 0.05, 0.02, 0.34)
	var none := Color(0.1, 0.05, 0.02, 0.0)
	var d2 := minf(size.x, size.y) * 0.2
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, d2), Vector2(0, d2)]), PackedColorArray([edge, edge, none, none]))
	draw_polygon(PackedVector2Array([Vector2(0, size.y - d2), Vector2(size.x, size.y - d2), Vector2(size.x, size.y), Vector2(0, size.y)]), PackedColorArray([none, none, edge, edge]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(d2, 0), Vector2(d2, size.y), Vector2(0, size.y)]), PackedColorArray([edge, none, none, edge]))
	draw_polygon(PackedVector2Array([Vector2(size.x - d2, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(size.x - d2, size.y)]), PackedColorArray([none, edge, edge, none]))


func _draw_cards() -> void:
	var c := card
	# two loose cards under the main one, peeking out a little
	var under := [
		[c.grow_individual(-c.size.x * 0.02, -c.size.y * 0.01, -c.size.x * 0.02, -c.size.y * 0.01).grow(0.0), -0.026, Color("#e9dcc0")],
		[c.grow_individual(-c.size.x * 0.01, -c.size.y * 0.0, -c.size.x * 0.0, -c.size.y * 0.02), 0.016, Color("#efe3c8")],
	]
	for u in under:
		var rr: Rect2 = u[0]
		var ang: float = u[1]
		_soft_shadow(rr, ang, 16.0)
		_piece(rr, ang, {"fill": u[2], "edge": PaperCraft.SHEET_EDGE, "edge_w": 1.6, "seed": 17 + int(ang * 1000.0), "radius": 5.0, "amp": 1.6, "step": 14.0, "shadow": 0.0, "light": 0.4})
	_soft_shadow(c, 0.0, 30.0)
	_piece(c, 0.0, {"fill": CARD_FILL, "edge": PaperCraft.SHEET_EDGE, "edge_w": 2.0, "seed": 9, "radius": 6.0, "amp": 1.5, "step": 13.0, "shadow": 0.0, "light": 0.5, "crumple": true})
	var fibre := PaperCraft.fibre_tex()
	var pts := PaperCraft.paper_outline(c.grow(-5.0), 9, 4.0, 0.0, 40.0, 0.0)
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(p / Vector2(fibre.get_size()))
	draw_colored_polygon(pts, Color(1, 1, 1, 0.30), uvs, fibre)
	# the crease: a soft shade then highlight, and a faint fold line
	var cx := c.position.x + c.size.x * CREASE
	var y0 := c.position.y + 4.0
	var y1 := c.end.y - 4.0
	var dark := Color(0.35, 0.22, 0.1, 0.13)
	var none := Color(0.35, 0.22, 0.1, 0.0)
	draw_polygon(PackedVector2Array([Vector2(cx - 26, y0), Vector2(cx, y0), Vector2(cx, y1), Vector2(cx - 26, y1)]), PackedColorArray([none, dark, dark, none]))
	draw_polygon(PackedVector2Array([Vector2(cx, y0), Vector2(cx + 18, y0), Vector2(cx + 18, y1), Vector2(cx, y1)]), PackedColorArray([Color(1, 1, 1, 0.4), none, none, Color(1, 1, 1, 0.4)]))
	draw_line(Vector2(cx, y0), Vector2(cx, y1), Color(0.35, 0.22, 0.1, 0.22), 1.5)
	_card_wear()


func _card_wear() -> void:
	var c := card
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	# edges browned by handling: soft gradients inward from each side
	var br := Color(0.45, 0.30, 0.12, 0.16)
	var nn := Color(0.45, 0.30, 0.12, 0.0)
	var d := 34.0
	draw_polygon(PackedVector2Array([c.position, Vector2(c.end.x, c.position.y), Vector2(c.end.x, c.position.y + d), Vector2(c.position.x, c.position.y + d)]), PackedColorArray([br, br, nn, nn]))
	draw_polygon(PackedVector2Array([Vector2(c.position.x, c.end.y - d), Vector2(c.end.x, c.end.y - d), c.end, Vector2(c.position.x, c.end.y)]), PackedColorArray([nn, nn, br, br]))
	draw_polygon(PackedVector2Array([c.position, Vector2(c.position.x + d, c.position.y), Vector2(c.position.x + d, c.end.y), Vector2(c.position.x, c.end.y)]), PackedColorArray([br, nn, nn, br]))
	draw_polygon(PackedVector2Array([Vector2(c.end.x - d, c.position.y), Vector2(c.end.x, c.position.y), c.end, Vector2(c.end.x - d, c.end.y)]), PackedColorArray([nn, br, br, nn]))
	# a few soft tea-coloured stains, built from stacked translucent discs
	for i in 5:
		var p := c.position + Vector2(rng.randf_range(0.05, 0.95) * c.size.x, rng.randf_range(0.1, 0.95) * c.size.y)
		var rad := rng.randf_range(26.0, 70.0)
		for layer in 6:
			draw_circle(p, rad * (1.0 - float(layer) * 0.12), Color(0.55, 0.38, 0.16, 0.022))
		draw_arc(p, rad * 0.9, rng.randf() * TAU, rng.randf() * TAU + 2.5, 24, Color(0.5, 0.33, 0.12, 0.07), 2.0, true)
	# foxing: tiny brown speckles and a few fibres
	for i in 160:
		var p := c.position + Vector2(rng.randf() * c.size.x, rng.randf() * c.size.y)
		draw_circle(p, rng.randf_range(0.6, 1.7), Color(0.5, 0.32, 0.12, rng.randf_range(0.05, 0.16)))
	for i in 24:
		var p := c.position + Vector2(rng.randf() * c.size.x, rng.randf() * c.size.y)
		draw_line(p, p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(6.0, 18.0), Color(0.4, 0.3, 0.2, 0.10), 1.0)
	# faint ruled lines on the message half, as printed on a real postcard
	var rx := c.position.x + c.size.x * (CREASE + 0.03)
	var rx2 := c.end.x - c.size.x * 0.04
	for i in 7:
		var yy := c.position.y + c.size.y * (0.34 + 0.095 * float(i))
		draw_line(Vector2(rx, yy), Vector2(rx2, yy), Color(0.45, 0.33, 0.2, 0.09), 1.5)


func _draw_title(centre: Vector2, max_w: float) -> void:
	var f := PaperCraft.font("cond", 800)
	var fs := _fit_size(title, f, 64, max_w - 110.0)
	var ts := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var w := maxf(ts.x + 110.0, max_w * 0.7)
	var h := card.size.y * 0.15
	var r := Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h))
	var ang := -0.012
	draw_set_transform_matrix(Transform2D(ang, centre))
	var local := Rect2(-r.size * 0.5, r.size)
	# the ink stamp: a double border and the words, slightly uneven like a real rubber stamp
	rough_rect(self, local, SLATE, 5.0, 31, 0.06)
	rough_rect(self, local.grow(-10.0), SLATE, 2.0, 37, 0.10)
	var tbase := Vector2(-ts.x * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
	draw_string(f, tbase + Vector2(1.5, 1.5), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(SLATE, 0.25))   # ink bleed
	draw_string(f, tbase, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(SLATE, 0.88))
	wear(self, local.grow(4.0), 53, 0.55)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if subtitle == "":
		return
	# the blue ribbon under it, tails behind
	var sf := PaperCraft.font("cond", 700)
	var sfs := _fit_size(subtitle, sf, 34, card.size.x * 0.30)
	var ss := sf.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs)
	var bw := maxf(ss.x + 70.0, card.size.x * 0.2)
	var bh := 46.0
	var by := centre.y + h * 0.5 - 6.0
	var band := Rect2(centre.x - bw * 0.5, by, bw, bh)
	var tail_c := Color("#27465d")
	for sgn in [-1.0, 1.0]:
		var edge_x: float = band.position.x if sgn < 0.0 else band.end.x
		draw_colored_polygon(PackedVector2Array([Vector2(edge_x + sgn * 34.0, by + 8), Vector2(edge_x, by + 8), Vector2(edge_x, by + bh + 8), Vector2(edge_x + sgn * 34.0, by + bh + 8), Vector2(edge_x + sgn * 20.0, by + bh * 0.5 + 8)]), tail_c)
	draw_rect(Rect2(band.position + Vector2(2, 5), band.size).grow(2.0), Color(0.1, 0.05, 0.02, 0.22))
	draw_rect(band, Color("#3d6580"))
	draw_rect(band, Color("#27465d"), false, 2.0)
	draw_rect(Rect2(band.position + Vector2(0, 3), Vector2(band.size.x, 3)), Color(1, 1, 1, 0.18))
	_text_at(subtitle, sf, sfs, band.get_center() + Vector2(0, 1), Color("#f6efe0"))


func _draw_postage() -> void:
	var c := card
	var sw := c.size.x * 0.10
	var sh := sw * 1.2
	var centre := Vector2(c.end.x - c.size.x * 0.085, c.position.y + c.size.y * 0.035 + sh * 0.5)
	var ang := 0.04
	# loose wavy cancellation lines
	for i in 4:
		var pts := PackedVector2Array()
		var x0 := centre.x - sw * 2.05
		var yy := centre.y - sh * 0.30 + float(i) * 13.0
		for k in 14:
			pts.append(Vector2(x0 + float(k) * 8.0, yy + sin(float(k) * 0.9 + float(i)) * 3.4))
		draw_polyline(pts.slice(0, 5 + (i * 3) % 6), Color(INK, 0.40), 2.0, true)
		draw_polyline(pts.slice(7 + (i * 3) % 4, pts.size()), Color(INK, 0.30), 1.8, true)
	draw_set_transform_matrix(Transform2D(ang, centre))
	var r := Rect2(-sw * 0.5, -sh * 0.5, sw, sh)
	for i in 3:
		draw_rect(Rect2(r.position + Vector2(2, 4), r.size).grow(2.0 + float(i) * 2.0), Color(0.15, 0.08, 0.03, 0.08))
	draw_rect(r, Color("#fbf7ec"))
	# perforations bitten out of the edge
	var step := 13.0
	var x := r.position.x + step * 0.5
	while x < r.end.x:
		draw_circle(Vector2(x, r.position.y), 4.2, CARD_FILL)
		draw_circle(Vector2(x, r.end.y), 4.2, CARD_FILL)
		x += step
	var yv := r.position.y + step * 0.5
	while yv < r.end.y:
		draw_circle(Vector2(r.position.x, yv), 4.2, CARD_FILL)
		draw_circle(Vector2(r.end.x, yv), 4.2, CARD_FILL)
		yv += step
	var art := r.grow(-11.0)
	draw_rect(art, Color("#8aa5b8"))
	var base := art.end.y - 6.0
	draw_colored_polygon(PackedVector2Array([Vector2(art.position.x, base), Vector2(art.position.x + art.size.x * 0.45, art.position.y + art.size.y * 0.3), Vector2(art.position.x + art.size.x * 0.7, art.position.y + art.size.y * 0.55), Vector2(art.position.x + art.size.x * 0.85, art.position.y + art.size.y * 0.42), Vector2(art.end.x, base)]), Color("#f1f4f6"))
	draw_colored_polygon(PackedVector2Array([Vector2(art.position.x + art.size.x * 0.45, art.position.y + art.size.y * 0.3), Vector2(art.position.x + art.size.x * 0.7, art.position.y + art.size.y * 0.55), Vector2(art.position.x + art.size.x * 0.5, base)]), Color("#bfcbd6"))
	var nf := PaperCraft.font("cond", 800)
	draw_string(nf, art.position + Vector2(5, 17), stamp_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#33475c"))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# postmark ring across the stamp's lower-left corner
	var pm := centre + Vector2(-sw * 0.48, sh * 0.16)
	var prng := RandomNumberGenerator.new()
	prng.seed = 4
	var ang0 := 0.3
	while ang0 < TAU + 0.3:   # the ring is struck unevenly: pieces of it simply did not print
		var span := prng.randf_range(0.5, 1.4)
		if prng.randf() > 0.2:
			draw_arc(pm, 40.0, ang0, ang0 + span, 12, Color(INK, prng.randf_range(0.35, 0.6)), 2.6, true)
		if prng.randf() > 0.35:
			draw_arc(pm, 31.0, ang0 + 0.2, ang0 + span, 10, Color(INK, prng.randf_range(0.25, 0.45)), 1.5, true)
		ang0 += span + prng.randf_range(0.05, 0.35)
	_text_at("RALLY", PaperCraft.font("cond", 800), 14, pm + Vector2(0, -1), Color(INK, 0.55))
	wear(self, Rect2(pm - Vector2(44, 44), Vector2(88, 88)), 71, 0.45, Color(CARD_FILL, 0.9))


func _draw_photo() -> void:
	var pr := photo_rect()
	var ang := -0.024
	var border := 16.0
	var centre := pr.get_center()
	_soft_shadow(pr, ang, 20.0)
	draw_set_transform_matrix(Transform2D(ang, centre))
	var local := Rect2(-pr.size * 0.5, pr.size)
	draw_rect(local, Color("#fcfaf3"))
	draw_rect(local, Color(0.5, 0.4, 0.28, 0.35), false, 1.5)
	var inner := Rect2(local.position + Vector2(border, border), local.size - Vector2(border * 2.0, border * 2.0 + 14.0))
	var ts := photo.get_size()
	var want := inner.size.x / inner.size.y
	var src := Rect2(Vector2.ZERO, ts)
	if ts.x / ts.y > want:
		src.size.x = ts.y * want
		src.position.x = (ts.x - src.size.x) * 0.5
	else:
		src.size.y = ts.x / want
		src.position.y = (ts.y - src.size.y) * 0.5
	draw_texture_rect_region(photo, inner, src)
	if car:
		var cs := car.get_size()
		var cw := inner.size.x * 0.66
		var ch := cw * cs.y / cs.x
		if ch > inner.size.y * 0.62:
			ch = inner.size.y * 0.62
			cw = ch * cs.x / cs.y
		var foot := inner.position + Vector2(inner.size.x * 0.57, inner.size.y * 0.86)
		for i in 5:   # a soft ground shadow under the wheels
			var f := float(i) / 4.0
			draw_set_transform_matrix(Transform2D(ang, centre) * Transform2D(0.0, Vector2.ZERO) * Transform2D(Vector2(1, 0), Vector2(0, 0.16), foot))
			draw_circle(Vector2.ZERO, cw * (0.52 - f * 0.07), Color(0.1, 0.05, 0.02, 0.09))
		draw_set_transform_matrix(Transform2D(ang, centre))
		draw_texture_rect(car, Rect2(foot - Vector2(cw * 0.5, ch - 6.0), Vector2(cw, ch)), false)
	draw_rect(inner, Color(0.3, 0.2, 0.1, 0.4), false, 1.5)
	# tan photo corners holding it to the card
	var tan := Color("#cdb48a")
	var tan_edge := Color("#9c8359")
	var ln := 54.0
	for corner in [[local.position, Vector2(1, 1)], [Vector2(local.end.x, local.position.y), Vector2(-1, 1)], [Vector2(local.position.x, local.end.y), Vector2(1, -1)], [local.end, Vector2(-1, -1)]]:
		var o: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		var tri := PackedVector2Array([o - d * 8.0, o + Vector2(d.x * ln, -d.y * 8.0), o + Vector2(-d.x * 8.0, d.y * ln)])
		draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(3, 4), tri[1] + Vector2(3, 4), tri[2] + Vector2(3, 4)]), Color(0.1, 0.05, 0.02, 0.2))
		draw_colored_polygon(tri, tan)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), tan_edge, 1.5, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


# ---- parts the result screens use ------------------------------------------------------------------

## A perforated ticket button. `tint` is the colour of its inner frame and label.
static func ticket(text: String, cb: Callable, tint: Color, fill := Color("#f4e8cf"), tilt := 0.0, min_w := 150.0) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, 68)
	b.add_theme_font_override("font", PaperCraft.font("cond", 800))
	b.add_theme_font_size_override("font_size", 26)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, PaperCraft.INK)
	b.add_theme_stylebox_override("normal", TicketBox.make(fill, tint, false))
	b.add_theme_stylebox_override("hover", TicketBox.make(fill.lightened(0.1), tint, false))
	b.add_theme_stylebox_override("pressed", TicketBox.make(fill.darkened(0.1), tint, true))
	b.add_theme_stylebox_override("focus", TicketBox.make(Color(0, 0, 0, 0), PaperCraft.RED, false, true))
	b.rotation = tilt
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	b.pressed.connect(cb)
	return b


## The ticket face: notched ends, a drop shadow, an inner printed frame.
class TicketBox:
	extends StyleBox
	var fill := Color.WHITE
	var tint := Color.RED
	var sunk := false
	var ring := false

	static func make(f: Color, t: Color, down: bool, focus := false) -> TicketBox:
		var s := TicketBox.new()
		s.fill = f
		s.tint = t
		s.sunk = down
		s.ring = focus
		s.set_content_margin(SIDE_LEFT, 34.0)
		s.set_content_margin(SIDE_RIGHT, 30.0)
		return s

	func _outline(r: Rect2) -> PackedVector2Array:
		var pts := PackedVector2Array()
		var nr := 9.0
		var cy := r.get_center().y
		pts.append(r.position)
		pts.append(Vector2(r.end.x, r.position.y))
		for i in 13:   # the notch bitten into the right end
			var a := -PI * 0.5 - PI * float(i) / 12.0
			pts.append(Vector2(r.end.x, cy) + Vector2(cos(a), sin(a)) * nr)
		pts.append(r.end)
		pts.append(Vector2(r.position.x, r.end.y))
		for i in 13:   # and the left end
			var a := PI * 0.5 - PI * float(i) / 12.0
			pts.append(Vector2(r.position.x, cy) + Vector2(cos(a), sin(a)) * nr)
		return pts

	func _draw(ci: RID, rect: Rect2) -> void:
		var r := Rect2(Vector2.ZERO, rect.size).grow(-3.0)
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D(0.0, rect.position))
		if ring:
			RenderingServer.canvas_item_add_polyline(ci, _outline(r.grow(4.0)) + PackedVector2Array([r.grow(4.0).position]), PackedColorArray([tint]), 4.0, true)
			RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)
			return
		var off := Vector2(2, 3) if sunk else Vector2(5, 9)
		for i in 5:   # soft layered drop shadow
			var o := off * (0.6 + float(i) * 0.38)
			var pts := _outline(r)
			for k in pts.size():
				pts[k] += o
			RenderingServer.canvas_item_add_polygon(ci, pts, PackedColorArray([Color(0.12, 0.06, 0.02, 0.10)]))
		var body_pts := _outline(r)
		var dy := Vector2(0, 2) if sunk else Vector2.ZERO
		for k in body_pts.size():
			body_pts[k] += dy
		var fibre := PaperCraft.fibre_tex()
		var uvs := PackedVector2Array()
		for q in body_pts:
			uvs.append(q / Vector2(fibre.get_size()))
		RenderingServer.canvas_item_set_default_texture_repeat(ci, RenderingServer.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
		RenderingServer.canvas_item_add_polygon(ci, body_pts, PackedColorArray([fill]))
		RenderingServer.canvas_item_add_polygon(ci, body_pts, PackedColorArray([Color(1, 1, 1, 0.42)]), uvs, fibre.get_rid())
		# a sheet of card stock: lit top edge, darker bottom, and edges browned by handling
		var top := r.position.y + dy.y
		var bot := r.end.y + dy.y
		var band := minf(14.0, r.size.y * 0.2)
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(r.position.x + 4, top), Vector2(r.end.x - 4, top), Vector2(r.end.x - 4, top + band), Vector2(r.position.x + 4, top + band)]), PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)]))
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(r.position.x + 4, bot - band), Vector2(r.end.x - 4, bot - band), Vector2(r.end.x - 4, bot), Vector2(r.position.x + 4, bot)]), PackedColorArray([Color(0.4, 0.25, 0.1, 0.0), Color(0.4, 0.25, 0.1, 0.0), Color(0.4, 0.25, 0.1, 0.22), Color(0.4, 0.25, 0.1, 0.22)]))
		RenderingServer.canvas_item_add_polyline(ci, body_pts + PackedVector2Array([body_pts[0]]), PackedColorArray([fill.darkened(0.38)]), 1.8, true)
		# the tear-off stub on the left: a perforated line and printed bars, like a real ticket
		var sx := r.position.x + 22.0
		var y := top + 7.0
		while y < bot - 7.0:
			RenderingServer.canvas_item_add_line(ci, Vector2(sx, y), Vector2(sx, y + 4.0), Color(tint, 0.55), 1.6, true)
			y += 8.0
		var rng := RandomNumberGenerator.new()
		rng.seed = int(rect.size.x * 3.0 + rect.size.y)
		var py := top + 9.0
		while py < bot - 9.0:   # a column of tiny perforation dots at the right end too
			RenderingServer.canvas_item_add_circle(ci, Vector2(r.end.x - 20.0, py), 1.4, Color(tint, 0.5))
			py += 8.0
		# inner printed frame, in pieces so it looks inked rather than vector-perfect
		var fr := r.grow(-9.0)
		fr.position.x += 22.0
		fr.size.x -= 44.0
		fr.position.y += dy.y
		var corners := [fr.position, Vector2(fr.end.x, fr.position.y), fr.end, Vector2(fr.position.x, fr.end.y)]
		for side in 4:
			var a: Vector2 = corners[side]
			var b: Vector2 = corners[(side + 1) % 4]
			var len := a.distance_to(b)
			var t := 0.0
			while t < len:
				var t1 := minf(t + rng.randf_range(40.0, 90.0), len)
				if rng.randf() > 0.05:
					RenderingServer.canvas_item_add_line(ci, a.lerp(b, t / len), a.lerp(b, t1 / len), Color(tint, rng.randf_range(0.7, 0.95)), 2.2, true)
				t = t1 + rng.randf_range(0.0, 3.0)
		# wear: specks, scuffs and a worn, softened corner
		for i in 38:
			var q := Vector2(rng.randf_range(r.position.x + 6, r.end.x - 6), rng.randf_range(top + 4, bot - 4))
			RenderingServer.canvas_item_add_circle(ci, q, rng.randf_range(0.6, 1.8), Color(0.45, 0.3, 0.12, rng.randf_range(0.08, 0.22)))
		for i in 7:
			var q := Vector2(rng.randf_range(r.position.x + 20, r.end.x - 20), rng.randf_range(top + 6, bot - 6))
			RenderingServer.canvas_item_add_line(ci, q, q + Vector2.from_angle(rng.randf_range(-0.4, 0.4)) * rng.randf_range(8.0, 22.0), Color(1, 1, 1, 0.35), 1.2, true)
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)


## A gold / silver / bronze target tag: coloured header, the time, and a tick when you beat it.
class Tag:
	extends Control
	var tier_name := "GOLD"
	var col := Color("#e6bb45")
	var time_text := ""
	var achieved := false

	func _init() -> void:
		custom_minimum_size = Vector2(180, 122)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(4, 2), size - Vector2(10, 12))
		for i in 3:
			draw_rect(Rect2(r.position + Vector2(2, 4) * (1.0 + float(i) * 0.4), r.size), Color(0.12, 0.06, 0.02, 0.12))
		draw_rect(r, col.lightened(0.15))
		draw_rect(r, col.darkened(0.25), false, 2.0)
		var head := 34.0
		draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, head)), col.lightened(0.2))
		var f := PaperCraft.font("cond", 800)
		var tw := f.get_string_size(tier_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 28)
		draw_string(f, Vector2(r.get_center().x - tw.x * 0.5, r.position.y + head * 0.5 + 10.0), tier_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, PaperCraft.INK)
		var body := Rect2(r.position + Vector2(5, head + 4), Vector2(r.size.x - 10, r.size.y - head - 9))
		draw_rect(body, Color("#fbf7ec"))
		var f2 := PaperCraft.font("cond", 800)
		var ts := f2.get_string_size(time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
		draw_string(f2, Vector2(body.get_center().x - ts.x * 0.5, body.position.y + 33.0), time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, PaperCraft.INK)
		draw_line(body.position + Vector2(14, 44), body.position + Vector2(body.size.x - 14, 44), Color(PaperCraft.INK, 0.35), 1.5)
		if achieved:
			var f3 := PaperCraft.font("cond", 700)
			var label := "ACHIEVED"
			var ls := f3.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
			var total := ls.x + 26.0
			var x0 := body.get_center().x - total * 0.5
			var cy := body.position.y + body.size.y - 15.0
			draw_polyline(PackedVector2Array([Vector2(x0, cy), Vector2(x0 + 6, cy + 6), Vector2(x0 + 17, cy - 8)]), col.darkened(0.15), 3.5, true)
			draw_string(f3, Vector2(x0 + 26.0, cy + 7.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PaperCraft.INK)


## A little stopwatch drawn as line art, for the stage name row.
class Stopwatch:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(54, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(27, 33)
		draw_arc(c, 20.0, 0.0, TAU, 40, PaperCraft.INK, 3.5, true)
		draw_line(c + Vector2(0, -20), c + Vector2(0, -27), PaperCraft.INK, 4.0)
		draw_line(c + Vector2(-7, -27), c + Vector2(7, -27), PaperCraft.INK, 4.0)
		draw_line(c + Vector2(15, -17), c + Vector2(21, -23), PaperCraft.INK, 3.5)
		draw_line(c, c + Vector2(8, -12), PaperCraft.INK, 3.0)
		draw_circle(c, 2.5, PaperCraft.INK)
		for i in 12:
			var a := TAU * float(i) / 12.0
			draw_line(c + Vector2(cos(a), sin(a)) * 15.0, c + Vector2(cos(a), sin(a)) * 18.0, PaperCraft.INK, 1.5)


## Worn rubber-stamp ink: paper-coloured specks, faded patches and scratches drawn over a print, so no stamp is a clean,
## solid shape. `amount` is roughly the fraction of the area that loses ink.
static func wear(ci: CanvasItem, rect: Rect2, seed_v: int, amount := 1.0, paper := CARD_FILL) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var area := rect.size.x * rect.size.y
	var dots := int(clampf(area / 70.0 * amount, 20.0, 700.0))
	for i in dots:
		var p := rect.position + Vector2(rng.randf() * rect.size.x, rng.randf() * rect.size.y)
		ci.draw_circle(p, rng.randf_range(0.7, 2.8), Color(paper, rng.randf_range(0.45, 1.0)))
	# faded patches: ragged blobs where the ink has almost gone, feathered with a few layers
	for i in int(5.0 * amount) + 2:
		var c := rect.position + Vector2(rng.randf() * rect.size.x, rng.randf() * rect.size.y)
		var rad := rng.randf_range(9.0, 24.0) * (0.6 + 0.4 * minf(rect.size.x, rect.size.y) / 120.0)
		for layer in 3:
			var pts := PackedVector2Array()
			var n := 7
			var rr := rad * (1.0 - float(layer) * 0.28)
			for k in n:
				var a := TAU * float(k) / float(n) + rng.randf() * 0.5
				pts.append(c + Vector2(cos(a), sin(a)) * rr * rng.randf_range(0.55, 1.25) * Vector2(1.5, 0.8))
			ci.draw_colored_polygon(pts, Color(paper, 0.30 + 0.16 * float(layer)))
	# a few scratches and a roller streak
	for i in int(3.0 * amount) + 1:
		var a0 := rect.position + Vector2(rng.randf() * rect.size.x, rng.randf() * rect.size.y)
		var dir := Vector2.from_angle(rng.randf_range(-0.5, 0.5) + (PI * 0.5 if i % 2 == 0 else 0.0))
		ci.draw_line(a0, a0 + dir * rng.randf_range(14.0, 46.0), Color(paper, 0.85), rng.randf_range(1.0, 2.4))


## A rectangular ink border drawn in pieces with a few gaps, like a worn stamp.
static func rough_rect(ci: CanvasItem, r: Rect2, col: Color, width: float, seed_v: int, gaps := 0.12) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for side in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		var len := a.distance_to(b)
		var t := 0.0
		while t < len:
			var seg := rng.randf_range(30.0, 110.0)
			var t1 := minf(t + seg, len)
			if rng.randf() > gaps * 2.0:
				var w := width * rng.randf_range(0.8, 1.15)
				ci.draw_line(a.lerp(b, t / len), a.lerp(b, t1 / len), Color(col, rng.randf_range(0.72, 0.95)), w)
			t = t1 + rng.randf_range(0.0, 7.0) * (3.0 if rng.randf() < gaps else 1.0)


## A red rubber stamp with a double border, tilted, worn in places. Used for NEW RECORD.
class InkStamp:
	extends Control
	var text := "NEW RECORD"
	var ink := PaperCraft.RED
	var fs := 34
	var seed_v := 5

	func _init(t := "NEW RECORD") -> void:
		text = t
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := PaperCraft.font("cond", 800)
		var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		custom_minimum_size = ts + Vector2(60, 34)
		rotation = deg_to_rad(-7.0)
		resized.connect(func(): pivot_offset = size * 0.5)

	func _draw() -> void:
		var f := PaperCraft.font("cond", 800)
		var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var r := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		# ink bleed: a pale ghost offset under the crisp pass
		var base := Vector2((size.x - ts.x) * 0.5, size.y * 0.5 + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
		draw_string(f, base + Vector2(1.5, 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, 0.28))
		draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, 0.86))
		Postcard.rough_rect(self, r, ink, 4.0, seed_v, 0.14)
		Postcard.rough_rect(self, r.grow(-7.0), ink, 1.8, seed_v + 3, 0.2)
		Postcard.wear(self, Rect2(Vector2.ZERO, size), seed_v + 11, 0.6)


## A metal-look medal on a folded ribbon: raised rim, laurel wreath, bevelled star (or a number), shine, soft shadow.
## `tier` 0 gold, 1 silver, 2 bronze, 3 plain. 300 x 400 design units; the Postcard scales it.
class Rosette:
	extends Control
	var tier := 0
	var label := ""

	func _init(t := 0, lab := "") -> void:
		tier = t
		label = lab
		custom_minimum_size = Vector2(300, 400)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _metal() -> Array:
		match tier:
			0:
				return [Color("#fbe9a0"), Color("#e2b744"), Color("#9c7519")]
			1:
				return [Color("#f6f8fb"), Color("#c3c9d1"), Color("#7a828d")]
			2:
				return [Color("#f2c595"), Color("#c98a55"), Color("#7c4c25")]
		return [Color("#eee4cc"), Color("#d8c9a8"), Color("#a08f6a")]

	func _ribbon_col() -> Color:
		match tier:
			0:
				return Color("#b83a2e")
			1:
				return Color("#8d96a3")
			2:
				return Color("#6b4a8a") if false else Color("#a8452f")
		return Color("#9a8f78")

	func _tail(top: Vector2, sgn: float, col: Color, len_: float) -> void:
		var w := 62.0
		var tip := top + Vector2(sgn * 34.0, len_)
		var pts := PackedVector2Array([top + Vector2(-w * 0.5, 0), top + Vector2(w * 0.5, 0), tip + Vector2(w * 0.5, 0), tip + Vector2(0, -26.0), tip + Vector2(-w * 0.5, 0)])
		var shadow := PackedVector2Array()
		for q in pts:
			shadow.append(q + Vector2(7, 11))
		draw_colored_polygon(shadow, Color(0.1, 0.05, 0.02, 0.22))
		draw_colored_polygon(pts, col)
		# lit left half, shaded right half, and a pale centre stripe
		draw_colored_polygon(PackedVector2Array([pts[0], top + Vector2(0, 0), tip + Vector2(0, -26.0), tip + Vector2(-w * 0.5, 0)]), Color(1, 1, 1, 0.14))
		draw_colored_polygon(PackedVector2Array([top, pts[1], pts[2], tip + Vector2(0, -26.0)]), Color(0, 0, 0, 0.16))
		var sc := Color(1, 1, 1, 0.55) if tier != 0 else Color(1, 0.9, 0.7, 0.45)
		draw_line(top + Vector2(-8, 0), tip + Vector2(-8, -34.0), sc, 4.0)
		draw_line(top + Vector2(8, 0), tip + Vector2(8, -34.0), sc, 4.0)
		draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.45), 2.0, true)

	func _draw() -> void:
		var m := _metal()
		var light: Color = m[0]
		var mid: Color = m[1]
		var dark: Color = m[2]
		var c := Vector2(size.x * 0.5, size.y * 0.40)
		var rc := _ribbon_col()
		# the strap up behind the medal, then two tails below it
		var strap := PackedVector2Array([Vector2(c.x - 46, 46), Vector2(c.x + 46, 46), Vector2(c.x + 40, c.y), Vector2(c.x - 40, c.y)])
		draw_colored_polygon(PackedVector2Array([strap[0] + Vector2(6, 8), strap[1] + Vector2(6, 8), strap[2] + Vector2(6, 8), strap[3] + Vector2(6, 8)]), Color(0.1, 0.05, 0.02, 0.2))
		draw_colored_polygon(strap, rc)
		draw_colored_polygon(PackedVector2Array([strap[0], Vector2(c.x - 4, 46), Vector2(c.x - 4, c.y), strap[3]]), Color(1, 1, 1, 0.12))
		draw_line(Vector2(c.x - 12, 46), Vector2(c.x - 10, c.y), Color(1, 1, 1, 0.5), 4.0)
		draw_line(Vector2(c.x + 12, 46), Vector2(c.x + 10, c.y), Color(1, 1, 1, 0.5), 4.0)
		draw_polyline(PackedVector2Array([strap[0], strap[3], strap[2], strap[1]]), rc.darkened(0.45), 2.0, true)
		_tail(c + Vector2(-30, 70), -1.0, rc, 215.0)
		_tail(c + Vector2(30, 70), 1.0, rc, 215.0)
		# soft shadow under the medallion
		for i in 5:
			draw_circle(c + Vector2(7, 13) * (0.7 + float(i) * 0.3), 126.0 - float(i) * 2.0, Color(0.1, 0.05, 0.02, 0.085))
		# scalloped outer edge: dark body, then a lit copy nudged up-left so the rim reads as raised metal
		var n := 28
		var ring := PackedVector2Array()
		for i in n * 2:
			var a := TAU * float(i) / float(n * 2)
			ring.append(c + Vector2(cos(a), sin(a)) * (124.0 if i % 2 == 0 else 113.0))
		draw_colored_polygon(ring, dark)
		var ring2 := PackedVector2Array()
		for q in ring:
			ring2.append(c + (q - c) * 0.975 + Vector2(-2.0, -2.5))
		draw_colored_polygon(ring2, mid)
		# domed face: concentric discs sliding from dark rim to light centre
		for i in 14:
			var t := float(i) / 13.0
			draw_circle(c + Vector2(-5, -6) * t, 106.0 * (1.0 - t * 0.55), dark.lerp(light, t * 0.9 + 0.05) if i > 0 else dark)
		# the raised ring: light on the upper-left, dark on the lower-right
		draw_arc(c, 103.0, 0.0, TAU, 72, dark, 3.0, true)
		draw_arc(c, 99.0, PI * 0.85, PI * 1.85, 40, light, 4.0, true)
		draw_arc(c, 99.0, -PI * 0.15, PI * 0.85, 40, dark.darkened(0.15), 4.0, true)
		# inner field, slightly sunken
		draw_circle(c, 78.0, mid.darkened(0.08))
		draw_circle(c + Vector2(1, 1.5), 77.0, mid.lerp(light, 0.25))
		draw_arc(c, 78.0, PI * 0.85, PI * 1.85, 40, dark, 2.5, true)
		draw_arc(c, 78.0, -PI * 0.15, PI * 0.85, 40, light, 2.5, true)
		# laurel wreath: leaves climbing both sides of the field from the bottom, each pointing the way it grows
		for side in [-1.0, 1.0]:
			var sd: float = side
			for i in 9:
				var t := float(i) / 8.0
				var th := lerpf(0.12, 0.82, t) * PI
				var out := Vector2(sd * sin(th), cos(th))
				var grow := Vector2(sd * cos(th), -sin(th))
				var base := c + out * 64.0
				var leaf_dir := (grow * 0.85 + out * 0.5).normalized()
				var ln := 24.0 - t * 7.0
				var perp := Vector2(-leaf_dir.y, leaf_dir.x)
				var lp := PackedVector2Array([base, base + leaf_dir * ln * 0.5 + perp * 6.5, base + leaf_dir * ln, base + leaf_dir * ln * 0.5 - perp * 6.5])
				draw_colored_polygon(lp, light.lerp(mid, 0.25))
				draw_polyline(lp + PackedVector2Array([lp[0]]), dark, 1.6, true)
		# centre: bevelled star, or a number
		if label == "":
			var pts: Array = []
			for i in 10:
				var a := -PI * 0.5 + TAU * float(i) / 10.0
				pts.append(c + Vector2(cos(a), sin(a)) * (52.0 if i % 2 == 0 else 22.0))
			for i in 10:
				var p0: Vector2 = pts[i]
				var p1: Vector2 = pts[(i + 1) % 10]
				var shade := light if i % 2 == 0 else mid.darkened(0.12)
				draw_colored_polygon(PackedVector2Array([c, p0, p1]), shade.lerp(Color.WHITE, 0.1) if (i in [8, 9, 0, 1, 2]) else shade.darkened(0.06))
			var outline := PackedVector2Array(pts)
			outline.append(pts[0])
			draw_polyline(outline, dark, 2.2, true)
		else:
			var f := PaperCraft.font("cond", 900)
			var fs := 104 if label.length() <= 1 else 84
			var ts := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var bp := Vector2(c.x - ts.x * 0.5, c.y + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
			draw_string(f, bp + Vector2(3, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(dark, 0.9))
			draw_string(f, bp + Vector2(-1.5, -1.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, light.lightened(0.35))
			draw_string(f, bp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, mid.lightened(0.1))
		# shine: a curved glint across the upper-left and a small hot spot
		draw_arc(c, 94.0, PI * 1.05, PI * 1.45, 24, Color(1, 1, 1, 0.55), 6.0, true)
		draw_arc(c, 86.0, PI * 1.12, PI * 1.38, 16, Color(1, 1, 1, 0.3), 4.0, true)
		draw_circle(c + Vector2(-74, -66), 5.0, Color(1, 1, 1, 0.65))
		draw_arc(c + Vector2(0, 0), 123.0, PI * 1.0, PI * 1.6, 30, Color(1, 1, 1, 0.5), 2.5, true)
