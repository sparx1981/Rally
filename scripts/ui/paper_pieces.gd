class_name PaperPieces
extends RefCounted
## Small one-off paper props used by the loading, title and result screens.


## A cream banner with red swallow-tails: "TAP TO START".
class Ribbon:
	extends Control
	var text := ""
	var font_size := 36

	func _init(t := "") -> void:
		text = t
		custom_minimum_size = Vector2(560, 82)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var body_h := h - 10.0
		var tail := Color("#c9362a")
		draw_colored_polygon(PackedVector2Array([Vector2(0, 16), Vector2(110, 16), Vector2(110, h - 6), Vector2(0, h - 6), Vector2(26, h * 0.5 + 4)]), PaperCraft.RED_DARK)
		draw_colored_polygon(PackedVector2Array([Vector2(w, 16), Vector2(w - 110, 16), Vector2(w - 110, h - 6), Vector2(w, h - 6), Vector2(w - 26, h * 0.5 + 4)]), PaperCraft.RED_DARK)
		draw_style_box(PaperCraft.rounded(PaperCraft.SHEET, 3, PaperCraft.SHEET_EDGE, 2, 8), Rect2(54, 0, w - 108, body_h))
		draw_rect(Rect2(54, 0, w - 108, body_h).grow(-6), Color(tail, 0.0), false)
		var f := PaperCraft.font("cond", 800)
		var s := f.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
		draw_string(f, Vector2((w - s.x) * 0.5, body_h * 0.5 + s.y * 0.28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PaperCraft.INK)


## The cardboard progress strip: a little paper car drives along a dashed road as `value` goes 0 to 1.
class Progress:
	extends Control
	var value := 0.0:
		set(v):
			value = clampf(v, 0.0, 1.0)
			queue_redraw()
	var label := ""

	func _init() -> void:
		custom_minimum_size = Vector2(760, 92)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _inner_sheet(inner: Rect2) -> void:
		draw_set_transform(inner.position, 0.0, Vector2.ONE)
		PaperCraft.draw_ops(self, PaperCraft.ops_for(inner.size, {"fill": PaperCraft.SHEET, "edge": PaperCraft.SHEET_EDGE, "seed": 43, "radius": 4.0, "amp": 1.2, "step": 12.0, "shadow": 0.2, "light": 0.4}))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		PaperCraft.draw_ops(self, PaperCraft.ops_for(r.size, {"fill": PaperCraft.KRAFT, "edge": PaperCraft.KRAFT_DARK, "edge_w": 2.5, "seed": 41, "radius": 8.0, "amp": 2.0, "step": 18.0, "shadow": 1.3, "light": 1.0, "crumple": true}))
		var inner := r.grow(-12.0)
		_inner_sheet(inner)
		var y := inner.position.y + 24.0
		var x0 := inner.position.x + 22.0
		var x1 := inner.end.x - 22.0
		draw_dashed_line(Vector2(x0, y), Vector2(x1, y), Color(PaperCraft.INK, 0.8), 3.0, 12.0)
		draw_circle(Vector2(x0, y), 7.0, PaperCraft.INK)
		draw_circle(Vector2(x1, y), 7.0, PaperCraft.INK)
		var cx := lerpf(x0 + 36.0, x1 - 36.0, value)
		# a folded-card rally car, nose to the right
		draw_set_transform(Vector2(cx, y - 12.0), 0.0, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([Vector2(-32, 10), Vector2(-30, -6), Vector2(-14, -16), Vector2(8, -16), Vector2(22, -4), Vector2(34, 0), Vector2(34, 10)]), Color("#f6f1e6"))
		draw_polyline(PackedVector2Array([Vector2(-32, 10), Vector2(-30, -6), Vector2(-14, -16), Vector2(8, -16), Vector2(22, -4), Vector2(34, 0), Vector2(34, 10), Vector2(-32, 10)]), PaperCraft.INK, 2.0, true)
		draw_rect(Rect2(-30, 0, 62, 4), PaperCraft.RED)
		draw_circle(Vector2(-16, 12), 7.0, PaperCraft.INK)
		draw_circle(Vector2(20, 12), 7.0, PaperCraft.INK)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var f := PaperCraft.font("cond", 800)
		var s := f.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 28)
		draw_string(f, Vector2((size.x - s.x) * 0.5, inner.end.y - 12.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, PaperCraft.INK)


## A yellow sticky note in handwriting, tilted and taped on.
static func sticky(title: String, body: String, signature := "", fs := 30) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := PaperBox.make(Color("#f7e585"), Color("#d9bf4c"), {"radius": 2.0, "amp": 1.0, "step": 16.0, "shadow": 1.2, "light": 0.6, "fold": 26.0, "flap": Color("#e6cf5c"), "crumple": true, "margins": Vector4(22, 18, 22, 16)})
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var t := Label.new()
	t.text = title.to_upper()
	t.add_theme_font_override("font", PaperCraft.font("hand", 700))
	t.add_theme_font_size_override("font_size", fs + 4)
	t.add_theme_color_override("font_color", PaperCraft.INK)
	v.add_child(t)
	var b := Label.new()
	b.text = "“%s”" % body
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = 340
	b.add_theme_font_override("font", PaperCraft.font("hand", 600))
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", PaperCraft.INK)
	v.add_child(b)
	if signature != "":
		var s := Label.new()
		s.text = "— " + signature
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		s.add_theme_font_override("font", PaperCraft.font("hand", 600))
		s.add_theme_font_size_override("font_size", 28)
		s.add_theme_color_override("font_color", PaperCraft.INK)
		v.add_child(s)
	p.rotation = deg_to_rad(-3.0)
	return p


## A tan card with a bold heading and `lines` of "LABEL: value" below: the records and conditions notes.
static func note_card(heading: String, lines: Array) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := PaperBox.make(Color("#ead9b2"), Color("#b99a66"), {"radius": 3.0, "amp": 1.3, "step": 12.0, "shadow": 1.0, "light": 0.7, "fold": 20.0, "crumple": true, "margins": Vector4(22, 10, 22, 12)})
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var h := Label.new()
	h.text = heading.to_upper()
	h.add_theme_font_override("font", PaperCraft.font("cond", 800))
	h.add_theme_font_size_override("font_size", 26)
	h.add_theme_color_override("font_color", PaperCraft.INK)
	v.add_child(h)
	for ln in lines:
		var l := Label.new()
		l.text = str(ln).to_upper()
		l.add_theme_font_override("font", PaperCraft.font("cond", 600))
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", Color("#3d2c1c"))
		v.add_child(l)
	return p


## A cut-paper rosette with two ribbon tails: the medal on the stage-complete screen. `tier` 0 gold, 1 silver, 2 bronze, 3 none.
class Medal:
	extends Control
	var tier := 0

	func _init(t := 0) -> void:
		tier = t
		custom_minimum_size = Vector2(300, 380)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cols := [Color("#e6bb45"), Color("#c3c9d1"), Color("#c98a55"), Color("#d8c9a8")]
		var dark := [Color("#a67c1a"), Color("#7d8591"), Color("#8a5a2e"), Color("#a89874")]
		var c: Color = cols[tier]
		var d: Color = dark[tier]
		var cx := size.x * 0.5
		var cy := size.y * 0.38
		# ribbon tails
		for sgn in [-1.0, 1.0]:
			var x0: float = cx + sgn * 34.0
			var pts := PackedVector2Array([Vector2(x0 - 30, cy + 20), Vector2(x0 + 30, cy + 20), Vector2(x0 + sgn * 46 + 30, size.y - 20), Vector2(x0 + sgn * 46, size.y - 52), Vector2(x0 + sgn * 46 - 30, size.y - 20)])
			draw_colored_polygon(pts, Color("#d33a2a"))
			draw_polyline(pts + PackedVector2Array([pts[0]]), PaperCraft.RED_DARK, 2.5, true)
		# scalloped rosette
		var n := 18
		var ring := PackedVector2Array()
		for i in n * 2:
			var a := TAU * float(i) / float(n * 2)
			var rr := 120.0 if i % 2 == 0 else 106.0
			ring.append(Vector2(cx, cy) + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(ring, d)
		draw_circle(Vector2(cx, cy), 100.0, c)
		draw_arc(Vector2(cx, cy), 100.0, 0.0, TAU, 64, d, 4.0, true)
		draw_arc(Vector2(cx, cy), 76.0, 0.0, TAU, 64, Color(1, 1, 1, 0.55), 3.0, true)
		# a folded star
		var star := PackedVector2Array()
		for i in 10:
			var a := -PI * 0.5 + TAU * float(i) / 10.0
			var rr := 50.0 if i % 2 == 0 else 22.0
			star.append(Vector2(cx, cy) + Vector2(cos(a), sin(a)) * rr)
		if tier < 3:
			draw_colored_polygon(star, Color(1, 1, 1, 0.8))
			draw_polyline(star + PackedVector2Array([star[0]]), d, 3.0, true)


## A rubber-stamp: red slightly rotated outlined text, like NEW RECORD.
static func stamp(text: String, size := 34) -> Control:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", PaperCraft.font("stencil", 400))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", PaperCraft.RED)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = PaperCraft.RED
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	l.add_theme_stylebox_override("normal", sb)
	l.rotation = deg_to_rad(-6.0)
	l.pivot_offset = Vector2(60, 20)
	return l
