class_name CarPage
extends Control
## Choosing a car: the live car stands on a turntable in a picture of the service park, with its card on the right and a row of
## small pictures along the bottom to slide through. The picture is a still, so nothing of the stage behind has to be drawn.

signal picked
signal locked_picked
signal left

const EDGE := 36.0                  # from the sides of the screen
const CARD_W := 554.0               # the car's card on the right
const ART := Vector2(1700, 720)     # the picture in menu units; tools/car_page_art.py makes it
const STAND := Vector2(486, 360.5)  # what the preview camera looks at in it, so the car lands on the turntable
const VIEW := Vector2(1000, 819)    # the part of the picture the live car is drawn over
const UNDER := 74.0                 # the point between the car's wheels lies this far below the middle of that
const STATS := [["Top speed", "top"], ["Acceleration", "accel"], ["Grip", "grip"], ["Handling", "steer"], ["Off road", "offroad"]]
const DRIVES := {"rwd": "REAR", "fwd": "FRONT", "awd": "FOUR-WHEEL"}
const ALL := -1
const FREE := -2

var note := ""                      # the small tag under the heading
var _filter := ALL                  # ALL, FREE or a class number
var _preview: CarPreview
var _name: Label
var _badge: HBoxContainer
var _kind: Label
var _desc: Label
var _livery: Button
var _go: Button
var _ribbon: PanelContainer
var _bars := {}
var _chips: Array[Button] = []
var _chip_filters: Array[int] = []
var _arrows: Array[Button] = []
var _back: Button
var _scroll: ScrollContainer
var _strip: HBoxContainer
var _thumbs: Array[Thumb] = []
var _slide: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	TornBox.show_ring = not DisplayServer.is_touchscreen_available() or MenuCards.controller_present()
	_scene()
	_card()
	_heading()
	_filters()
	_row()
	_back = _button("Back", func() -> void: left.emit(), 150)
	_corner(_back, false)
	_go = _button("Select", _choose, 386, "red")
	_go.custom_minimum_size.y = 84
	_go.add_theme_font_override("font", PaperCraft.font("big"))
	_go.add_theme_font_size_override("font_size", 38)
	_corner(_go, true)
	_fill_row()
	_show_car(false)


## The rows of controls from top to bottom, for keys and controllers.
func focus_rows() -> Array:
	return [_chips, [_arrows[0], _arrows[1], _livery], [_back, _go]]


func first_focus() -> Control:
	return _go


func _input(event: InputEvent) -> void:
	var keys := event is InputEventKey or event is InputEventJoypadButton
	if keys != TornBox.show_ring and (keys or event is InputEventMouseButton or event is InputEventScreenTouch):
		TornBox.show_ring = keys
		var held := get_viewport().gui_get_focus_owner()
		if held:
			held.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var button := (event as InputEventJoypadButton).button_index
		if button == JOY_BUTTON_LEFT_SHOULDER or button == JOY_BUTTON_RIGHT_SHOULDER:
			_step(-1 if button == JOY_BUTTON_LEFT_SHOULDER else 1)
			get_viewport().set_input_as_handled()


# --- what is on the page --------------------------------------------------------------------------

## The picture, the car's own shadow and the car. They move together to stay clear of the card on the right.
func _scene() -> void:
	var k := maxf(size.x / ART.x, size.y / ART.y)
	var room := size.x - CARD_W - EDGE
	var shift := minf(0.0, room * 0.5 + 6.0 - STAND.x * k)
	var pic := TextureRect.new()
	pic.texture = preload("res://ui/car_park.jpg")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position.x = shift
	pic.size = ART * k
	add_child(pic)
	var middle := STAND * k + Vector2(shift, 0)
	var shadow := TextureRect.new()
	shadow.texture = _soft_spot()
	shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fit := k * minf(0.86, (room - 130.0) / (700.0 * k))   # clear of the class buttons above and the arrows beside
	shadow.size = Vector2(620, 250) * fit
	shadow.pivot_offset = shadow.size * 0.5
	shadow.position = middle + Vector2(0, UNDER * k) + Vector2(4, 42) * fit - shadow.size * 0.5
	shadow.rotation = 0.15
	add_child(shadow)
	_preview = CarPreview.new()
	_preview.size = VIEW * fit
	_preview.position = middle + Vector2(0, UNDER * (k - fit)) - _preview.size * 0.5
	_preview.self_modulate = Color(1.2, 1.2, 1.2)   # as bright as the sunny picture round it
	add_child(_preview)
	_ribbon = PanelContainer.new()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_theme_stylebox_override("panel", TornBox.make("paper", {"cut": 6.0, "margins": Vector4(18, 4, 22, 6)}))
	var words := HBoxContainer.new()
	words.add_theme_constant_override("separation", 10)
	words.add_child(MenuCards.LockBadge.new(30.0))
	words.add_child(_text("FULL GAME", 24, 900))
	_ribbon.add_child(words)
	_ribbon.position = Vector2(middle.x - 96.0, 172.0)
	_ribbon.rotation = -0.05
	add_child(_ribbon)
	for dir: int in [-1, 1]:
		var b := _button("", _step.bind(dir), 86)
		b.add_child(Chevron.new(dir))
		b.size = Vector2(86, 84)
		b.position = Vector2(maxf(EDGE, middle.x - 480.0) if dir < 0 else minf(middle.x + 394.0, room - 104.0), size.y * 0.5 - 34.0)
		add_child(b)
		_arrows.append(b)


func _card() -> void:
	var info := Control.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	info.offset_left = -CARD_W - EDGE
	info.offset_right = -EDGE
	info.offset_top = -334
	info.offset_bottom = 226
	add_child(info)
	var board := Panel.new()
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_theme_stylebox_override("panel", TornBox.make("board", {"cut": 16.0, "tilt": 0.012}))
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info.add_child(board)
	var sheet := PanelContainer.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_theme_stylebox_override("panel", TornBox.make("paper", {"cut": 14.0, "crease": true, "tilt": -0.007, "margins": Vector4(30, 20, 30, 24)}))
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 20)
	info.add_child(sheet)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	sheet.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_name = _text("", 52, 900)
	_name.add_theme_font_override("font", PaperCraft.font("big"))
	_name.custom_minimum_size.y = 68
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name)
	_badge = HBoxContainer.new()
	_badge.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(_badge)
	v.add_child(TornBox.Strip.new(12))
	_kind = _text("", 20, 800)
	v.add_child(_kind)
	_desc = _text("", 20)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_desc.custom_minimum_size.y = 80
	_desc.max_lines_visible = 3
	v.add_child(_desc)
	var paint := HBoxContainer.new()
	v.add_child(paint)
	var paint_l := _text("LIVERY", 19, 800)
	paint_l.custom_minimum_size.x = 136
	paint.add_child(paint_l)
	_livery = _button("", _next_livery, 200)
	_livery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_livery.custom_minimum_size.y = 52
	paint.add_child(_livery)
	for stat: Array in STATS:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var l := _text(str(stat[0]).to_upper(), 19, 800)
		l.custom_minimum_size.x = 136
		row.add_child(l)
		var bar := StatBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		v.add_child(row)
		_bars[stat[1]] = bar


## The page heading on torn paper, a little crooked, with the kind of race on a small tag hanging off it.
func _heading() -> void:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", TornBox.make("paper", {"card": true, "cut": 14.0, "margins": Vector4(26, 8, 30, 10)}))
	var l := _text("CHOOSE YOUR CAR", 38, 900)
	l.add_theme_font_override("font", PaperCraft.font("big"))
	plate.add_child(l)
	plate.position = Vector2(EDGE, 22)
	plate.rotation = -0.02
	add_child(plate)
	if note == "":
		return
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", TornBox.make("paper", {"cut": 6.0, "margins": Vector4(18, 2, 18, 4)}))
	tag.add_child(_text(note.to_upper(), 19, 800))
	tag.rotation = -0.02
	add_child(tag)
	tag.position = Vector2(EDGE + plate.get_combined_minimum_size().x - 26.0, 30.0)


## Show every car, only the free ones, or one class.
func _filters() -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.position = Vector2(EDGE, 104)
	add_child(line)
	var choices: Array = [["All", ALL]]
	if not Unlock.is_full():
		choices.push_front(["Free", FREE])
	for i in Catalog.CLASS_NAMES.size():
		choices.append([Catalog.CLASS_NAMES[i], i])
	for c: Array in choices:
		var b := _button(str(c[0]), _show_only.bind(int(c[1])), 0)
		b.custom_minimum_size.y = 50
		b.add_theme_font_size_override("font_size", 19)
		line.add_child(b)
		_chips.append(b)
		_chip_filters.append(int(c[1]))
	_paint_chips()


func _row() -> void:
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.scroll_deadzone = 14
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_scroll.offset_left = EDGE + 150 + 18
	_scroll.offset_right = -EDGE - 386 - 18
	_scroll.offset_top = -138
	_scroll.offset_bottom = -8
	add_child(_scroll)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 0)
	_scroll.add_child(_strip)
	_scroll.gui_input.connect(_on_row_touched)


# --- choosing ---------------------------------------------------------------------------------------

func _shown(i: int) -> bool:
	return _filter == ALL or (_filter == FREE and Unlock.car_open(i)) or (_filter >= 0 and Catalog.car_class(i) == _filter)


func _fill_row() -> void:
	for t in _thumbs:
		_strip.remove_child(t)
		t.queue_free()
	_thumbs.clear()
	var cars := Catalog.cars()
	for i in cars.size():
		if _shown(i):
			var t := Thumb.new(i, _button("", _pick.bind(i), 0))
			_strip.add_child(t)
			_thumbs.append(t)


func _show_only(filter: int) -> void:
	_filter = filter
	_paint_chips()
	_fill_row()
	if _shown(Game.car_index):
		_mark_row()
	else:
		_pick(_thumbs[0].car)


func _paint_chips() -> void:
	for i in _chips.size():
		_dress(_chips[i], "red" if _chip_filters[i] == _filter else "paper", {"card": true, "cut": 7.0})


func _pick(i: int) -> void:
	if i == Game.car_index:
		return
	Game.car_index = i
	_show_car(true)


func _step(dir: int) -> void:
	var at := _thumbs.find_custom(func(t: Thumb) -> bool: return t.car == Game.car_index)
	_pick(_thumbs[posmod(at + dir, _thumbs.size())].car)


func _next_livery() -> void:
	Game.livery = (Game.livery + 1) % Catalog.LIVERY_NAMES.size()
	_show_car(false)


func _choose() -> void:
	if Unlock.car_open(Game.car_index):
		picked.emit()
	else:
		locked_picked.emit()


func _show_car(drop: bool) -> void:
	var c: Dictionary = Catalog.livery(Catalog.cars()[Game.car_index], Game.livery)
	var open := Unlock.car_open(Game.car_index)
	for b in _badge.get_children():
		b.queue_free()
	if not open:
		_badge.add_child(MenuCards.LockBadge.new(38.0))
	elif not Unlock.is_full():
		_badge.add_child(MenuCards.free_tag(20))
	_name.text = str(c["name"]).to_upper()
	var fits := 52
	var room := CARD_W - 100.0 - (0.0 if Unlock.is_full() else 66.0)
	while fits > 26 and PaperCraft.font("big").get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fits).x > room:
		fits -= 2
	_name.add_theme_font_size_override("font_size", fits)
	_kind.text = "%s  •  %s DRIVE" % [str(c["class"]).to_upper().replace("0S ", "0s "), DRIVES[c["drive"]]]
	_desc.text = c["desc"]
	_livery.text = str(Catalog.LIVERY_NAMES[Game.livery]).to_upper()
	for key: String in _bars:
		# Between the weakest and the strongest car there is, on a curve: the concept cars and buggies are so far ahead that a
		# straight scale left every rally car with the same two or three blocks.
		var values := Catalog.cars().map(func(other: Dictionary) -> float: return float(other[key]))
		var bar: StatBar = _bars[key]
		bar.value = sqrt(inverse_lerp(float(values.min()), float(values.max()), float(c[key])))
		bar.queue_redraw()
	_ribbon.visible = not open
	_preview.modulate = Color.WHITE if open else Color(0.82, 0.8, 0.78)
	_preview.show_car(c, Game.car_index + 1)
	if drop:
		_preview.drop()
	_go.text = "SELECT" if open else "UNLOCK"
	_mark_row()


## Stands the chosen car's picture up in the row and slides it to the middle.
func _mark_row() -> void:
	for t in _thumbs:
		t.choose(t.car == Game.car_index)
	await get_tree().process_frame   # a new row has to be laid out before it can be moved
	if not is_inside_tree():
		return
	for t in _thumbs:
		if t.car == Game.car_index:
			_stop_slide()
			_slide = create_tween()
			_slide.tween_property(_scroll, "scroll_horizontal", int(maxf(t.position.x + (t.size.x - _scroll.size.x) * 0.5, 0.0)), 0.25) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A finger on the row takes over from any slide still running.
func _on_row_touched(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_stop_slide()


func _stop_slide() -> void:
	if _slide != null and _slide.is_valid():
		_slide.kill()


# --- pieces -----------------------------------------------------------------------------------------

func _text(text: String, font_size: int, weight := 500) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", PaperCraft.font("cond", weight))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", PaperCraft.INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Torn paper on card; red for the main thing to press.
func _button(text: String, on_press: Callable, min_w: float, kind := "paper") -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.custom_minimum_size = Vector2(min_w, 68)
	b.add_theme_font_override("font", PaperCraft.font("cond", 900))
	b.add_theme_font_size_override("font_size", 25)
	_dress(b, kind, {"card": true, "fold": kind == "red", "under": Color("#b9a080")})
	b.pressed.connect(func() -> void:
		Sfx.click()
		Haptics.impulse(0.1, 0.02)
		on_press.call())
	return b


func _dress(b: Button, kind: String, look: Dictionary) -> void:
	b.add_theme_stylebox_override("normal", TornBox.make(kind, look))
	b.add_theme_stylebox_override("hover", TornBox.make(kind, look.merged({"light": 0.06})))
	for state: String in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, TornBox.make(kind, look.merged({"down": true})))
	b.add_theme_stylebox_override("focus", TornBox.make(kind, {"ring": true, "cut": look.get("cut", 9.0)}))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color("#fff6e8") if kind == "red" else PaperCraft.INK)


func _corner(b: Control, right: bool) -> void:
	add_child(b)
	var wide := b.custom_minimum_size
	b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if right else Control.PRESET_BOTTOM_LEFT)
	b.offset_left = -EDGE - wide.x if right else EDGE
	b.offset_right = -EDGE if right else EDGE + wide.x
	b.offset_top = -30 - wide.y
	b.offset_bottom = -30


static func _soft_spot() -> Texture2D:
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 0.5)
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0.24, 0.12, 0.03, 0.72))
	g.gradient.set_color(1, Color(0.24, 0.12, 0.03, 0.0))
	g.gradient.add_point(0.55, Color(0.24, 0.12, 0.03, 0.5))
	return g


## How good the car is at something, in slanted red and white blocks like a kerb.
class StatBar:
	extends Control
	const BLOCKS := 12
	var value := 0.5

	func _init() -> void:
		custom_minimum_size = Vector2(200, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var each := (size.x - 5.0) / BLOCKS
		var lit := 1 + roundi(value * (BLOCKS - 1))
		for i in BLOCKS:
			var x := i * each
			var p := PackedVector2Array([Vector2(x + 5, 0), Vector2(x + each + 2, 0), Vector2(x + each - 3, size.y), Vector2(x, size.y)])
			var red := i % 2 == 0
			draw_colored_polygon(p, Color("#dccbaa") if i >= lit else (TornBox.KERB if red else Color("#fffaf0")))
			if i >= lit or not red:
				p.append(p[0])
				draw_polyline(p, Color("#b89f76") if i >= lit else TornBox.KERB, 1.4, true)


class Chevron:
	extends Control
	var _dir := 1

	func _init(dir: int) -> void:
		_dir = dir
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var c := size * 0.5
		draw_polyline(PackedVector2Array([c + Vector2(-13 * _dir, -27), c + Vector2(13 * _dir, 0), c + Vector2(-13 * _dir, 27)]), TornBox.KERB, 16.0, true)


## One small picture in the row of cars. The chosen one stands up on card with a kerb along its top.
class Thumb:
	extends Control
	const TILTS := [-0.017, 0.0, 0.02, -0.012, 0.014, -0.02]
	var car := 0
	var _tilt := 0.0
	var _b: Button

	func _init(i: int, b: Button) -> void:
		car = i
		_tilt = TILTS[i % TILTS.size()]
		custom_minimum_size = Vector2(150, 124)
		mouse_filter = Control.MOUSE_FILTER_PASS   # so a drag that starts on a picture still moves the row
		_b = b
		_b.mouse_filter = Control.MOUSE_FILTER_PASS
		_b.focus_mode = Control.FOCUS_NONE
		_b.custom_minimum_size = Vector2.ZERO
		_b.size = Vector2(130, 88)
		_b.position = Vector2(10, 18)
		_b.pivot_offset = _b.size * 0.5
		add_child(_b)
		var c: Dictionary = Catalog.cars()[i]
		var pic := TextureRect.new()
		pic.texture = load("res://ui/car_thumbs/%s.png" % c["id"])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.position = Vector2(20, 4)
		pic.size = Vector2(90, 58)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_b.add_child(pic)
		var l := Label.new()
		l.text = str(c["name"]).get_slice(" ", 0).to_upper()
		l.add_theme_font_override("font", PaperCraft.font("cond", 800))
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_color", PaperCraft.INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, 62)
		l.size = Vector2(130, 20)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_b.add_child(l)
		if not Unlock.car_open(i):
			pic.modulate = Color(0.8, 0.78, 0.76)
			var lock := MenuCards.LockBadge.new(24.0)
			lock.position = Vector2(102, 5)
			lock.size = lock.custom_minimum_size
			_b.add_child(lock)
		elif not Unlock.is_full():
			var tag := MenuCards.free_tag(12)
			tag.position = Vector2(92, 5)
			_b.add_child(tag)

	func choose(on: bool) -> void:
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			_b.add_theme_stylebox_override(state, TornBox.make("paper", {"cut": 7.0, "card": on, "kerb": on, "down": state.ends_with("pressed") and not on}))
		_b.scale = Vector2.ONE * (1.1 if on else 1.0)
		_b.rotation = 0.0 if on else _tilt
