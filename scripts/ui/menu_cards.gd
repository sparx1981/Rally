class_name MenuCards
extends RefCounted
## Card-style menu pieces: paper cards, a sliding carousel, page dots and the tear-off control hint.


## "A SELECT" appears when a controller is attached, "ENTER / CLICK" on a keyboard-and-mouse
## machine; a phone or tablet in touch mode shows neither.
static func hint_tags() -> Array[String]:
	var tags: Array[String] = []
	var controller := not Input.get_connected_joypads().is_empty()
	var touch := DisplayServer.is_touchscreen_available()
	if controller:
		tags.append("A|SELECT")
	if not touch:
		tags.append("|(ENTER) / (CLICK)")
	return tags


static func controller_present() -> bool:
	return not Input.get_connected_joypads().is_empty()


## One torn-off paper tag: an optional round button glyph and a label.
static func tear_tag(glyph: String, text: String, tilt: float) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#efe3c8")
	sb.border_color = Color("#c9b894")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.corner_radius_top_left = 6
	sb.corner_radius_bottom_right = 6
	sb.shadow_color = Color(0.23, 0.13, 0.05, 0.3)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(2, 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	p.add_child(h)
	if glyph != "":
		var g := Label.new()
		g.text = glyph
		g.add_theme_font_size_override("font_size", 15)
		g.add_theme_color_override("font_color", PaperTheme.INK)
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		g.custom_minimum_size = Vector2(24, 24)
		var gp := PanelContainer.new()
		var gs := StyleBoxFlat.new()
		gs.bg_color = Color(0, 0, 0, 0)
		gs.border_color = PaperTheme.INK
		gs.set_border_width_all(2)
		gs.set_corner_radius_all(14)
		gp.add_theme_stylebox_override("panel", gs)
		gp.add_child(g)
		h.add_child(gp)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", PaperTheme.INK)
	h.add_child(l)
	p.rotation = tilt
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in p.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Paper pop-up for a control: it folds up from its bottom edge with a springy overshoot. Skipped
## when the pop-up effect is switched off in Settings.
static func pop_in(node: Control, delay: float) -> void:
	if not bool(Settings.g("popups")):
		return
	node.pivot_offset = Vector2(node.size.x * 0.5, node.size.y)
	var final_scale := node.scale
	node.scale = Vector2(final_scale.x * 0.94, 0.02)
	node.rotation = -0.03
	var t := node.create_tween()
	t.set_parallel(true)
	if node is Card:
		node.pop_a = 0.0
		t.tween_property(node, "pop_a", 1.0, 0.18).set_delay(delay)
	else:
		node.modulate.a = 0.0
		t.tween_property(node, "modulate:a", 1.0, 0.18).set_delay(delay)
	t.tween_property(node, "scale", final_scale, 0.55).set_delay(delay).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "rotation", 0.0, 0.5).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Route inked on the same paper as the circuit selection cards.
class RouteMap extends Control:
	var line := PackedVector2Array()
	var bounds := Rect2()

	func _init(stage: Dictionary) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if stage.has("rx"):
			line = RxBuilder.trace(stage.rx.verts, 1.0)
		else:
			var track := Track.new()
			track.build_stage_route(stage, "")
			line = track.pts
		bounds = Rect2(line[0], Vector2.ZERO)
		for pt in line:
			bounds = bounds.expand(pt)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#efdfba"))
		draw_texture_rect(PaperCraft.fibre_tex(), Rect2(Vector2.ZERO, size), true, Color(1,1,1,0.24))
		var factor := minf((size.x - 28) / maxf(bounds.size.x, 1), (size.y - 28) / maxf(bounds.size.y, 1))
		if factor <= 0:
			return
		var points := PackedVector2Array()
		for pt in line:
			points.append((pt - bounds.get_center()) * factor + size * 0.5)
		draw_polyline(points, Color("#65503d"), 5.0, true)
		draw_polyline(points, Color("#b59971"), 2.0, true)
		draw_circle(points[0], 4.0, PaperCraft.RED)


## A small round padlock badge for anything that needs the full game.
class LockBadge:
	extends Control

	func _init(px := 34.0) -> void:
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c + Vector2(0, 1.5), r, Color(0, 0, 0, 0.25))
		draw_circle(c, r, PaperTheme.CREAM)
		draw_arc(c, r - 1.0, 0.0, TAU, 32, PaperTheme.INK, 2.0, true)
		var u := r / 17.0
		# Shackle, then the body.
		draw_arc(c + Vector2(0, -3 * u), 6 * u, PI, TAU, 16, PaperTheme.INK, 3.0 * u, true)
		draw_line(c + Vector2(-6 * u, -3 * u), c + Vector2(-6 * u, 0), PaperTheme.INK, 3.0 * u)
		draw_line(c + Vector2(6 * u, -3 * u), c + Vector2(6 * u, 0), PaperTheme.INK, 3.0 * u)
		draw_rect(Rect2(c + Vector2(-9 * u, -1 * u), Vector2(18 * u, 13 * u)), Color("#e8b43a"))
		draw_rect(Rect2(c + Vector2(-9 * u, -1 * u), Vector2(18 * u, 13 * u)), PaperTheme.INK, false, 2.0)
		draw_circle(c + Vector2(0, 4.5 * u), 2.2 * u, PaperTheme.INK)


## A small green "FREE" tag.
static func free_tag(font_size := 16) -> Label:
	var t := Label.new()
	t.text = "FREE"
	t.add_theme_font_size_override("font_size", font_size)
	t.add_theme_font_override("font", PaperCraft.font("cond", 800))
	t.add_theme_color_override("font_color", Color("#2f6b34"))
	var st := PaperCraft.rounded(Color("#cfe8c0"), 4, Color("#2f6b34"), 2, 0)
	st.content_margin_left = 7
	st.content_margin_right = 7
	st.content_margin_top = 0
	st.content_margin_bottom = 1
	t.add_theme_stylebox_override("normal", st)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A big paper card (button). opts: title, desc, image (Texture2D), badge, best, size, title_size, desc_size.
class Card:
	extends Button
	var opts := {}
	var tear: Control
	var _focus_t: Tween
	var base_scale := Vector2.ONE
	var carousel: Control
	var index := 0
	var base_alpha := 1.0
	var pop_a := 1.0

	func _process(_delta: float) -> void:
		modulate = Color(1, 1, 1, base_alpha * pop_a)

	func setup(o: Dictionary) -> Card:
		opts = o
		text = ""
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = o.get("size", Vector2(300, 300))
		size = custom_minimum_size
		# A card is a sheet of paper mounted on cardboard: kraft backing normally, red backing when it is selected.
		_set_backing(PaperCraft.KRAFT)
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 22 if side != "bottom" else 38)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(margin)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(v)
		var title := Label.new()
		title.text = str(o.get("title", "")).to_upper()
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", int(o.get("title_size", 28)))
		title.add_theme_font_override("font", PaperCraft.font("stencil") if int(o.get("title_size", 28)) >= 40 else PaperCraft.font("cond", 800))
		title.add_theme_color_override("font_color", PaperTheme.INK)
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if o.has("route"):
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title.max_lines_visible = 2
			title.custom_minimum_size.y = 60
			title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(title)
		if o.get("image") != null:
			var frame := PanelContainer.new()
			frame.add_theme_stylebox_override("panel", PaperTheme.box(Color("#fbf6ea"), PaperCraft.SHEET_EDGE, 3, 3, 0))
			frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
			frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.clip_contents = true
			var fs: StyleBoxFlat = frame.get_theme_stylebox("panel")
			fs.content_margin_left = 6
			fs.content_margin_right = 6
			fs.content_margin_top = 6
			fs.content_margin_bottom = 6
			v.add_child(frame)
			var img := TextureRect.new()
			img.texture = o.image
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if o.has("route"):
				img.free()
				frame.add_child(RouteMap.new(o.route))
			else:
				frame.add_child(img)
			var tapes := TapedCorners.new()
			tapes.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(tapes)
			# Locked cards: dimmed picture and a padlock. Free ones (only while the game is not unlocked): a FREE tag.
			var mark := Control.new()   # the frame is a container, so the marks sit on a plain overlay
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(mark)
			if bool(o.get("locked", false)):
				frame.modulate = Color(0.8, 0.78, 0.76)
				var lk := LockBadge.new(40.0)
				lk.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
				lk.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				lk.offset_right = -8
				lk.offset_top = 8
				lk.offset_bottom = 48
				lk.offset_left = -48
				mark.add_child(lk)
			elif bool(o.get("free", false)):
				var ft := MenuCards.free_tag(18)
				ft.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
				ft.grow_vertical = Control.GROW_DIRECTION_BEGIN
				ft.offset_left = 8
				ft.offset_bottom = -8
				mark.add_child(ft)
			if bool(o.get("reverse_plate", false)):
				# Circuits run the other way round: a small paper plate in the corner, the same style as the page title.
				var overlay := Control.new()
				overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
				frame.add_child(overlay)
				var plate := PaperTheme.plate("Reverse", 20)
				plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
				overlay.add_child(plate)
				plate.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
				plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
				plate.offset_right = -8
				plate.offset_bottom = -8
			if str(o.get("badge", "")) != "":
				var badge := Label.new()
				badge.text = str(o.badge).to_upper()
				badge.add_theme_font_size_override("font_size", 14)
				badge.add_theme_font_override("font", PaperCraft.font("cond", 800))
				badge.add_theme_color_override("font_color", Color(0.45, 0.3, 0.16, 0.9))
				var bs := PaperCraft.rounded(Color(1, 1, 1, 0.0), 3, Color(0.45, 0.3, 0.16, 0.8), 2, 0)
				bs.content_margin_left = 8
				bs.content_margin_right = 8
				bs.content_margin_top = 1
				bs.content_margin_bottom = 2
				badge.add_theme_stylebox_override("normal", bs)
				badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
				badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				badge.offset_right = -14
				badge.offset_top = 22
				badge.rotation = deg_to_rad(-2.0)
				badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
				mark.add_child(badge)   # not on the frame itself, which would stretch it right across the picture
			if str(o.get("best", "")) != "":
				var best := Label.new()
				best.text = str(o.best)
				best.add_theme_font_size_override("font_size", 13)
				best.add_theme_color_override("font_color", Color("#f3e9d6"))
				var rs := StyleBoxFlat.new()
				rs.bg_color = Color(0.35, 0.22, 0.12, 0.9)
				rs.set_corner_radius_all(3)
				rs.content_margin_left = 7
				rs.content_margin_right = 7
				rs.content_margin_top = 2
				rs.content_margin_bottom = 3
				best.add_theme_stylebox_override("normal", rs)
				best.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
				best.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				best.offset_right = -6
				best.offset_top = -52
				best.offset_bottom = -30
				best.mouse_filter = Control.MOUSE_FILTER_IGNORE
				frame.add_child(best)
		if str(o.get("sub", "")) != "":
			var sub := Label.new()
			sub.text = str(o.sub)
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sub.add_theme_font_size_override("font_size", int(o.get("sub_size", 20)) + 2)
			sub.add_theme_font_override("font", PaperCraft.font("body", 500))
			sub.add_theme_color_override("font_color", PaperTheme.INK)
			sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(sub)
		focus_entered.connect(_on_focus)
		focus_exited.connect(_on_unfocus)
		return self

	## The torn-off control tags hang off the bottom of the focused card.
	func refresh_tear() -> void:
		if tear and is_instance_valid(tear):
			tear.queue_free()
			tear = null
		if not has_focus() or not bool(opts.get("tear", true)):
			return
		var tags := MenuCards.hint_tags()
		if tags.is_empty():
			return
		var holder := HBoxContainer.new()
		holder.add_theme_constant_override("separation", 4)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tilt := -0.03
		for tag in tags:
			var parts := tag.split("|")
			holder.add_child(MenuCards.tear_tag(parts[0], parts[1], tilt))
			tilt = 0.025
		holder.z_index = 4
		add_child(holder)
		tear = holder
		await get_tree().process_frame
		if is_instance_valid(holder):
			holder.reset_size()
			holder.position = Vector2(size.x - holder.size.x - 6, size.y - 22)

	## The card is a sheet of paper mounted on cardboard: kraft backing normally, red when it is selected.
	func _set_backing(c: Color) -> void:
		var base := {"backing": c, "backing_w": 9.0, "radius": 8.0, "amp": 1.6, "step": 18.0, "shadow": 1.2, "light": 0.8, "crumple": true, "fold": 32.0, "margins": Vector4(0, 0, 0, 0)}
		add_theme_stylebox_override("normal", PaperBox.make(PaperTheme.CREAM, PaperCraft.SHEET_EDGE, base))
		add_theme_stylebox_override("hover", PaperBox.make(PaperTheme.CREAM_HI, PaperCraft.SHEET_EDGE, base))
		var down := base.duplicate()
		down["shadow"] = 0.3
		add_theme_stylebox_override("pressed", PaperBox.make(PaperTheme.CREAM_DOWN, PaperCraft.SHEET_EDGE, down))

	func _on_focus() -> void:
		_set_backing(PaperCraft.RED)
		refresh_tear()
		_lift(1.0)

	func _on_unfocus() -> void:
		_set_backing(PaperCraft.KRAFT)
		refresh_tear()
		_lift(0.0)

	func _lift(on: float) -> void:
		if carousel != null:
			return   # the carousel sizes its cards itself
		pivot_offset = size * 0.5
		if _focus_t:
			_focus_t.kill()
		_focus_t = create_tween()
		_focus_t.tween_property(self, "scale", base_scale * (1.05 if on > 0.5 else 1.0), 0.14)


## Two strips of tape across the top corners of the picture it sits on.
class TapedCorners:
	extends Control

	func _draw() -> void:
		PaperCraft.tape(self, Vector2(10, 8), -0.6, 56.0, 20.0)
		PaperCraft.tape(self, Vector2(size.x - 10, 8), 0.6, 56.0, 20.0)


## Cards that slide past a centre point; the middle one is large. The row follows the finger, a flick carries it on past
## several cards, and it always settles with one card in the middle. Left/right (and the shoulder buttons) move through
## them, and tapping a side card brings it to the centre.
class Carousel:
	extends Control
	signal chosen(index: int)
	signal moved(index: int)
	const DEADZONE := 14.0        # how far a finger may wander before a tap becomes a swipe
	const GLIDE := 0.3            # seconds of travel a flick carries on for
	const FLICK := 0.9            # cards a second: anything quicker always reaches the next card
	const SPRING := 11.0          # how briskly the row settles
	const SIDE := 0.72            # size of the side cards next to the middle one
	const STEP_IN := 0.83         # middle card to the first side card, in card widths
	const STEP_OUT := 0.68        # each side card to the next
	var cards: Array[Card] = []
	var selected := 0
	var big := Vector2(340, 330)
	var _pos := 0.0               # which card is in the middle; between two whole numbers while the row is moving
	var _target := 0.0
	var _speed := 0.0             # cards a second
	var _touching := false
	var _dragging := false
	var _was_swipe := false       # the press now ending was a swipe, so the card under the finger must not open
	var _press_x := 0.0
	var _grab := 0.0
	var _track: Array[Vector2] = []   # the last few finger readings: time in seconds, x
	var _laid := Vector3(INF, 0, 0)   # what the cards were last laid out for

	func setup(items: Array, start: int) -> void:
		clip_contents = true
		for i in items.size():
			var c := Card.new().setup(items[i])
			c.carousel = self
			c.index = i
			c.size = big
			c.pivot_offset = big * 0.5
			c.position = -big * 0.5
			c.pressed.connect(_on_card_pressed.bind(i))
			c.focus_entered.connect(_on_card_focus.bind(i))
			var plane := Node2D.new()
			add_child(plane)
			plane.add_child(c)
			cards.append(c)
		selected = clampi(start, 0, cards.size() - 1)
		_pos = float(selected)
		_target = _pos
		_layout()

	func _on_card_focus(i: int) -> void:
		selected = i
		if not _dragging:
			_target += _wrap(float(i) - _target)
		moved.emit(i)

	func _on_card_pressed(i: int) -> void:
		if _was_swipe:
			return
		if i != selected:
			select(i)   # a tap on a side card brings it forward first
		else:
			chosen.emit(i)

	## The signed distance round the ring, in cards, so the carousel always turns the short way (and loops).
	func _wrap(d: float) -> float:
		var n := float(cards.size())
		return fposmod(d + n * 0.5, n) - n * 0.5

	func select(i: int) -> void:
		var c := cards[posmod(i, cards.size())]
		c.focus_mode = Control.FOCUS_ALL
		c.grab_focus()

	func _process(delta: float) -> void:
		if not _touching:
			# A critically damped spring: it takes over at the finger's own speed and never overshoots or depends on the frame rate.
			var off := _pos - _target
			if absf(off) < 0.001 and absf(_speed) < 0.01:
				_pos = _target
				_speed = 0.0
			else:
				var pull := _speed + SPRING * off
				var fade := exp(-SPRING * delta)
				_pos = _target + (off + pull * delta) * fade
				_speed = (_speed - SPRING * pull * delta) * fade
		if _laid != Vector3(_pos, size.x, size.y):
			_layout()

	## Swipes are read at viewport level so they work wherever the finger lands, including on top of a card
	## (cards are buttons and swallow the press before the carousel itself would see it).
	func _input(event: InputEvent) -> void:
		if not is_visible_in_tree() or cards.is_empty():
			return
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var press := event as InputEventMouseButton
			if press.pressed:
				if get_global_rect().has_point(press.position):
					_take_hold(press.position.x)
			elif _touching:
				_let_go(press.position.x)
		elif event is InputEventMouseMotion and _touching:
			_drag((event as InputEventMouseMotion).position.x)

	func _take_hold(x: float) -> void:
		_touching = true
		_dragging = false
		_was_swipe = absf(_speed) > 1.0   # a touch that catches a moving row only stops it
		_press_x = x
		_grab = _pos
		_speed = 0.0
		_track.assign([Vector2(Time.get_ticks_msec() / 1000.0, x)])
		# A button takes the focus the moment it is touched, which would send the row off before the finger has moved.
		for i in cards.size():
			if i != selected:
				cards[i].focus_mode = Control.FOCUS_NONE

	func _drag(x: float) -> void:
		var now := Time.get_ticks_msec() / 1000.0
		if not _dragging:
			if absf(x - _press_x) < DEADZONE:
				return
			_dragging = true
			_was_swipe = true
			_press_x = x   # start from here, so the row does not jump by the dead zone
			_grab = _pos
			_track.clear()
		_track.append(Vector2(now, x))
		while _track.size() > 2 and now - _track[0].x > 0.1:
			_track.pop_front()
		_pos = _grab + (_press_x - x) / (big.x * STEP_IN)
		var near := posmod(roundi(_pos), cards.size())
		if near != selected:
			select(near)

	func _let_go(x: float) -> void:
		if _dragging:
			_drag(x)
			var span := Time.get_ticks_msec() / 1000.0 - _track[0].x
			if span > 0.008:
				_speed = clampf((_track[0].y - x) / (span * big.x * STEP_IN), -22.0, 22.0)
			var land := roundi(_pos + _speed * GLIDE)
			var home := roundi(_grab)
			if absf(_speed) > FLICK and land == home:
				land += int(signf(_speed))
			_target = float(land)
		else:
			_target = roundf(_grab)
		_touching = false
		_dragging = false
		for c in cards:
			c.focus_mode = Control.FOCUS_ALL
		select(roundi(_target))
		set_deferred("_was_swipe", false)   # the card's own "pressed" arrives straight after this, in the same event

	func _unhandled_input(event: InputEvent) -> void:
		if not is_visible_in_tree():
			return
		if event is InputEventJoypadButton and event.pressed:
			if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
				select(selected - 1)
				get_viewport().set_input_as_handled()
			elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				select(selected + 1)
				get_viewport().set_input_as_handled()

	## The cards are drawn once at full size and only moved and scaled, so nothing is re-cut or re-lettered while the row slides.
	func _layout() -> void:
		_laid = Vector3(_pos, size.x, size.y)
		var middle := size * 0.5
		for i in cards.size():
			var d := _wrap(float(i) - _pos)
			var t := clampf(1.0 - absf(d), 0.0, 1.0)
			var reach := big.x * (absf(d) * STEP_IN if absf(d) <= 1.0 else STEP_IN + (absf(d) - 1.0) * STEP_OUT)
			var plane := cards[i].get_parent() as Node2D
			# Outer cards turn inward: their face narrows and its top edge slopes toward the centre while the sides stay upright.
			var turn := clampf(d, -1.8, 1.8)
			var grow := lerpf(SIDE, 1.0, t)
			var face := 1.0 - minf(absf(turn) * 0.085, 0.16)
			plane.transform = Transform2D(Vector2(face, -0.035 * turn) * grow, Vector2.DOWN * grow,
				middle + Vector2(signf(d) * reach, (1.0 - t) * 10.0))
			plane.z_index = 2 if t > 0.5 else 0
			cards[i].base_alpha = lerpf(0.82, 1.0, t)


## A row of page dots under a carousel.
class Dots:
	extends HBoxContainer
	var _dots: Array[Panel] = []

	func setup(count: int) -> void:
		alignment = BoxContainer.ALIGNMENT_CENTER
		add_theme_constant_override("separation", 10)
		for i in count:
			var p := Panel.new()
			p.custom_minimum_size = Vector2(16, 16)
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(p)
			_dots.append(p)
		show_page(0)

	func show_page(page: int) -> void:
		for i in _dots.size():
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(9)
			sb.set_border_width_all(2)
			sb.border_color = PaperCraft.RED_DARK if i == page else PaperCraft.KRAFT_DARK
			sb.bg_color = PaperTheme.ACCENT if i == page else PaperCraft.KRAFT_LIGHT
			_dots[i].add_theme_stylebox_override("panel", sb)
