class_name MenuParts
extends RefCounted
## The pieces menu pages are built from: buttons, option rows, sliders, notes, and the wiring that lets a controller move between them.

var app: App


func _init(for_app: App) -> void:
	app = for_app


func _button(text: String, cb: Callable, min_w := 0.0, primary := false) -> Button:
	var b := PaperButton.new()
	b.text = text.to_upper()
	b.primary = primary
	b.focus_mode = Control.FOCUS_ALL
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(func():
		Sfx.click()
		Haptics.impulse(0.1, 0.02)
		cb.call())
	return b


func _focus_first(root: Node) -> void:
	var rows: Array = []
	for button in _focus_controls(root):
		rows.append([button])
	if not rows.is_empty():
		_focus_rows(rows, rows[0][0])


## A "<" / ">" touch button with the shoulder-button tab under it when a controller is attached.
func _arrow_button(glyph: String, shoulder: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var b := PaperButton.new()
	b.text = glyph
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(64, 72)
	b.add_theme_font_size_override("font_size", 34)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, PaperTheme.box(PaperTheme.CREAM, PaperCraft.KRAFT, 6, 14, 6))
	box.add_child(b)
	if MenuCards.controller_present():
		var tab := PaperTheme.tag(shoulder, 15)
		tab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(tab)
	return box


## A "< value >" control with real arrow buttons at each end. The middle is the focusable part: tap or
## accept steps forward, left / right (keys, pad) step either way. Returns the row; the middle button is its child 1.
func _stepper(options: Array, current: int, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var state := {"i": clampi(current, 0, options.size() - 1)}
	var prev := Button.new()
	prev.text = "<"
	prev.focus_mode = Control.FOCUS_NONE
	prev.custom_minimum_size = Vector2(60, 58)
	var mid := Button.new()
	mid.focus_mode = Control.FOCUS_ALL
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.custom_minimum_size.y = 58
	mid.text = str(options[state["i"]])
	var nxt := Button.new()
	nxt.text = ">"
	nxt.focus_mode = Control.FOCUS_NONE
	nxt.custom_minimum_size = Vector2(60, 58)
	var change := func(d: int):
		state["i"] = posmod(int(state["i"]) + d, options.size())
		mid.text = str(options[state["i"]])
		Sfx.toggle()
		on_change.call(state["i"])
	prev.pressed.connect(func(): change.call(-1))
	nxt.pressed.connect(func(): change.call(1))
	mid.pressed.connect(func(): change.call(1))
	mid.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_pressed("ui_left"):
			change.call(-1)
			mid.accept_event()
		elif ev.is_action_pressed("ui_right"):
			change.call(1)
			mid.accept_event())
	row.add_child(prev)
	row.add_child(mid)
	row.add_child(nxt)
	return row


func _field(title: String, control: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = title.to_upper()
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", PaperTheme.ACCENT)
	box.add_child(l)
	box.add_child(control)
	return box


## A settings-page button that sits in the same column as the other controls (under their labels' width).
func _aligned_button(text: String, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var gap := Control.new()
	gap.custom_minimum_size.x = 420
	row.add_child(gap)
	var b := _button(text, cb, 430)
	b.clip_text = true
	row.add_child(b)
	return row


func _clip_buttons(node: Node) -> void:
	if node is Button:
		(node as Button).clip_text = true
	for c in node.get_children():
		_clip_buttons(c)


func _toggle_button(title: String, on: bool, on_toggle: Callable) -> Button:
	var b := _button("", func(): pass, 0)
	b.toggle_mode = true
	b.button_pressed = on
	b.custom_minimum_size.y = 58
	b.clip_text = true   # a long title must never make the panel wider than the screen
	b.text = "%s · %s" % [title, "On" if on else "Off"]
	b.toggled.connect(func(v: bool):
		b.text = "%s · %s" % [title, "On" if v else "Off"]
		on_toggle.call(v))
	return b


## Link physical rows in display order. Vertical movement crosses to the nearest
## column and a short final row stays reachable from every column above it.
func _focus_rows(rows: Array, initial: Control, loop_first := false) -> void:
	await app.get_tree().process_frame
	if not is_instance_valid(initial) or not initial.is_inside_tree():
		return
	var order: Array = []
	for row in rows:
		order.append_array(row)
	for row_index in rows.size():
		var row: Array = rows[row_index]
		for column in row.size():
			var button: Control = row[column]
			var wrap_row := loop_first and row_index == 0   # a carousel loops round
			button.focus_neighbor_left = button.get_path_to(row[posmod(column - 1, row.size()) if wrap_row else maxi(0, column - 1)])
			button.focus_neighbor_right = button.get_path_to(row[(column + 1) % row.size() if wrap_row else mini(row.size() - 1, column + 1)])
			button.focus_neighbor_top = button.get_path_to(_nearest_column(button, rows[maxi(0, row_index - 1)]) if row_index > 0 else button)
			button.focus_neighbor_bottom = button.get_path_to(_nearest_column(button, rows[mini(rows.size() - 1, row_index + 1)]) if row_index + 1 < rows.size() else button)
			var index := order.find(button)
			button.focus_next = button.get_path_to(order[(index + 1) % order.size()])
			button.focus_previous = button.get_path_to(order[posmod(index - 1, order.size())])
	initial.grab_focus()


func _nearest_column(button: Control, row: Array) -> Control:
	var x := button.get_global_rect().get_center().x
	var closest: Control = row[0]
	for item: Control in row:
		if absf(item.get_global_rect().get_center().x - x) < absf(closest.get_global_rect().get_center().x - x):
			closest = item
	return closest


func _focus_controls(node: Node) -> Array:
	var controls: Array = []
	if node is Control and node.focus_mode == Control.FOCUS_ALL and node.is_visible_in_tree() and not (node is Button and node.disabled):
		controls.append(node)
	for child in node.get_children():
		controls.append_array(_focus_controls(child))
	return controls


func _label(t: String, w := 420.0) -> Label:
	var l := Label.new()
	l.text = t.to_upper()
	l.custom_minimum_size.x = w
	l.add_theme_font_size_override("font_size", 27)
	return l


## A heading that splits a settings page into sections.
func _section(t: String) -> Label:
	var l := Label.new()
	l.text = t.to_upper()
	l.add_theme_font_size_override("font_size", 31)
	l.add_theme_color_override("font_color", Color("#8a4b22"))
	l.custom_minimum_size.y = 52
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return l


func _note(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", PaperCraft.font("body", 500, true))
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color("#4d3a26"))
	l.custom_minimum_size.x = 600
	# A strip of masking-tape paper with a ragged feel: warm beige, a hair of kraft border.
	var tape := PaperCraft.rounded(Color("#ecdfba"), 3, Color(PaperCraft.KRAFT_LIGHT, 0.8), 1, 0)
	tape.content_margin_left = 18
	tape.content_margin_right = 18
	tape.content_margin_top = 6
	tape.content_margin_bottom = 8
	l.add_theme_stylebox_override("normal", tape)
	return l


const TAP_SLOP := 16.0   # how far a finger may slide and still count as a tap


func _choice(label: String, options: Array, current: int, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label(label))
	var state := {"i": clampi(current, 0, options.size() - 1)}
	var b := PaperButton.new()
	b.custom_minimum_size.x = 520
	b.focus_mode = Control.FOCUS_ALL
	b.chevrons = true
	b.text = str(options[state["i"]]).to_upper()
	var change := func(d: int):
		state["i"] = (state["i"] + d + options.size()) % options.size()
		b.text = str(options[state["i"]]).to_upper()
		Sfx.toggle()
		on_change.call(state["i"])
	# Touch / mouse: the "<" end steps back, the ">" end (and the middle) steps forward. Keys and pad: left / right
	# step, accept steps forward. The step waits for the finger to lift without having moved, so dragging the page
	# to scroll it never changes the option the finger happened to land on.
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				state["down"] = ev.global_position
			elif state.has("down"):
				if (state["down"] as Vector2).distance_to(ev.global_position) < TAP_SLOP:
					b.grab_focus()
					change.call(-1 if ev.position.x < b.size.x * 0.3 else 1)
				state.erase("down")
			b.accept_event()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]:
			change.call(-1)
			b.accept_event()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
			change.call(1)
			b.accept_event()
		elif ev.is_action_pressed("ui_left"):
			change.call(-1)
			b.accept_event()
		elif ev.is_action_pressed("ui_right") or ev.is_action_pressed("ui_accept"):
			change.call(1)
			b.accept_event())
	row.add_child(b)
	return row


func _slider(label: String, mn: float, mx: float, stp: float, value: float, on_change: Callable, fmt: String, mul: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label(label))
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = stp
	s.value = value
	s.custom_minimum_size = Vector2(330, 36)
	s.focus_mode = Control.FOCUS_ALL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var vl := Label.new()
	vl.custom_minimum_size.x = 110
	vl.add_theme_font_size_override("font_size", 26)
	vl.text = fmt % (value * mul)
	row.add_child(vl)
	s.value_changed.connect(func(v):
		vl.text = fmt % (v * mul))
	s.drag_ended.connect(func(_c): on_change.call(s.value))
	s.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_released("ui_left") or ev.is_action_released("ui_right"):
			on_change.call(s.value))
	return row
