class_name PaperTheme
extends RefCounted
## Cream card UI with dark-ink cut edges and a soft warm drop shadow (never grey).

const CREAM := Color("#f7f0e0")
const CREAM_HI := Color("#fff8e8")
const CREAM_DOWN := Color("#e8d9b8")
const INK := Color("#2c2018")
const EDGE := Color("#7d5a38")
const BEVEL := Color("#d2bf94")
const SHADOW := Color(0.23, 0.13, 0.05, 0.35)
const ACCENT := Color("#d33a2a")

static var _theme: Theme


static func box(bg: Color, border := EDGE, bw := 3, radius := 8, shadow := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_color = SHADOW
	s.shadow_size = shadow
	s.shadow_offset = Vector2(3, 4)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s


## The UI face: Roboto Condensed bold, like the printed labels on the mock-ups.
static func font() -> Font:
	return PaperCraft.font("cond", 700)


## A button face: cream card with a pale bevel line and a soft warm drop shadow.
static func card(bg: Color, border := BEVEL, radius := 10, shadow := 6) -> StyleBoxFlat:
	var s := box(bg, border, 2, radius, shadow)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 8
	s.content_margin_bottom = 10
	return s


static func get_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 28
	var normal := card(CREAM)
	var hover := card(CREAM_HI)
	var pressed := card(CREAM_DOWN, BEVEL, 10, 2)
	var focus := box(Color(0, 0, 0, 0), ACCENT, 4, 12, 0)
	focus.draw_center = false
	focus.expand_margin_left = 4
	focus.expand_margin_right = 4
	focus.expand_margin_top = 4
	focus.expand_margin_bottom = 4
	var disabled := card(Color("#e6dccb"), Color("#c9bba3"), 10, 0)
	for cls in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", cls, normal)
		t.set_stylebox("hover", cls, hover)
		t.set_stylebox("pressed", cls, pressed)
		t.set_stylebox("hover_pressed", cls, pressed)
		t.set_stylebox("focus", cls, focus)
		t.set_stylebox("disabled", cls, disabled)
		t.set_color("font_color", cls, INK)
		t.set_color("font_hover_color", cls, INK)
		t.set_color("font_pressed_color", cls, INK)
		t.set_color("font_focus_color", cls, INK)
		t.set_color("font_hover_pressed_color", cls, INK)
		t.set_color("font_disabled_color", cls, Color("#8a7a68"))
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", box(CREAM, BEVEL, 3, 12, 8))
	t.set_stylebox("panel", "Panel", box(CREAM, BEVEL, 3, 12, 8))
	# Drop-down lists (OptionButton pop-ups): a cream paper sheet with ink-cut rows and a warm highlight.
	var sheet := box(CREAM, EDGE, 3, 10, 10)
	sheet.content_margin_left = 8
	sheet.content_margin_right = 8
	sheet.content_margin_top = 8
	sheet.content_margin_bottom = 8
	t.set_stylebox("panel", "PopupMenu", sheet)
	var row_hover := box(CREAM_HI, ACCENT, 2, 6, 0)
	row_hover.content_margin_top = 6
	row_hover.content_margin_bottom = 6
	t.set_stylebox("hover", "PopupMenu", row_hover)
	var sep := StyleBoxLine.new()
	sep.color = Color("#b79b72")
	sep.thickness = 2
	t.set_stylebox("separator", "PopupMenu", sep)
	t.set_stylebox("labeled_separator_left", "PopupMenu", sep)
	t.set_stylebox("labeled_separator_right", "PopupMenu", sep)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_color("font_separator_color", "PopupMenu", ACCENT)
	t.set_font_size("font_size", "PopupMenu", 28)
	t.set_font_size("font_separator_size", "PopupMenu", 20)
	t.set_constant("v_separation", "PopupMenu", 14)
	t.set_constant("item_start_padding", "PopupMenu", 10)
	t.set_constant("item_end_padding", "PopupMenu", 10)
	# A cardboard channel with a darker, pressed-in lower edge; the part already travelled is a deeper kraft.
	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color("#d9bf93")
	track_sb.set_corner_radius_all(9)
	track_sb.border_color = EDGE
	track_sb.set_border_width_all(3)
	track_sb.content_margin_top = 8
	track_sb.content_margin_bottom = 8
	track_sb.anti_aliasing = true
	t.set_stylebox("slider", "HSlider", track_sb)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#b98c5a")
	fill.set_corner_radius_all(9)
	fill.border_color = EDGE
	fill.set_border_width_all(3)
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8
	fill.anti_aliasing = true
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var sfocus := focus.duplicate()
	t.set_stylebox("focus", "HSlider", sfocus)
	t.set_icon("grabber", "HSlider", _knob(Color("#efe3c8")))
	t.set_icon("grabber_highlight", "HSlider", _knob(CREAM_HI))
	_theme = t
	return t


static func _knob(c: Color) -> Texture2D:
	var n := 40
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var mid := (n - 1) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x - mid, y - mid).length()
			if d < mid + 0.5:
				var col := c
				if d > mid - 3.0:
					col = EDGE
				elif d < 5.0:
					col = c.darkened(0.14)
				elif int(d) % 4 == 0:
					col = c.darkened(0.07)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## A label on a paper tag. Large text (titles) becomes a torn-paper plate taped to cardboard, small text a
## cream chip.
static func tag(text: String, size := 26, bg := CREAM) -> PanelContainer:
	if size >= 30:
		return plate(text, size)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", card(bg, BEVEL, 8, 4))
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## A big heading on a torn-paper plate: heavy condensed capitals in dark ink.
static func plate(text: String, size := 40) -> PaperPlate:
	var p := PaperPlate.new()
	p.seed_v = absi(text.hash()) % 100000
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", PaperCraft.font("cond", 800))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", PaperCraft.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


## A strip of masking tape with text on it. `red_first` sets the first word in red (the "SELECT" in
## "SELECT EVENT TYPE"); `hand` uses the handwritten face for tips and co-driver notes.
static func strip(text: String, size := 22, red_first := false, hand := false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := PaperCraft.rounded(Color("#efe2bd"), 3, Color(PaperCraft.KRAFT_LIGHT, 0.9), 1, 4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var words := text.split(" ", false, 1) if red_first else PackedStringArray([text])
	for i in words.size():
		var l := Label.new()
		l.text = words[i].to_upper() if red_first else words[i]
		l.add_theme_font_size_override("font_size", size)
		if hand:
			l.add_theme_font_override("font", PaperCraft.font("hand", 600))
			l.add_theme_font_size_override("font_size", size + 6)
		else:
			l.add_theme_font_override("font", PaperCraft.font("cond", 800 if red_first else 600))
		l.add_theme_color_override("font_color", PaperCraft.RED if red_first and i == 0 else PaperCraft.INK)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	return p
