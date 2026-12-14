class_name TouchControls
extends Control
## On-screen paper buttons for phones without a controller: steer left / right (or tilt steering),
## accelerate, brake, handbrake and pause. Multi-touch; each finger is tracked by index.

signal pause_pressed
signal lights_pressed

## Set by the race: whether the headlamps are lit, so the button shows its state.
var lights_lit := false

var steer := 0.0
var throttle := 0.0
var brake := 0.0
var handbrake := 0.0

var _touches := {}   # finger index -> button name
var _rects := {}
var _idle := _driving_style(0.14)
var _pressed := _driving_style(0.32)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = PaperTheme.get_theme()
	resized.connect(_layout)
	_layout()


func should_show() -> bool:
	var mode := int(Settings.g("touch_controls"))
	if mode == 2:
		return false
	if mode == 1:
		return true
	return DisplayServer.is_touchscreen_available() and Input.get_connected_joypads().is_empty()


func _layout() -> void:
	var w := size.x
	var h := size.y
	var u := minf(h / 720.0, w / 1280.0) * 1.0
	var bs := 150.0 * u
	var m := 36.0 * u
	_rects = {}
	_rects["lights"] = Rect2(m, h - bs * 1.0 - m - bs * 0.62 - m * 0.45, bs, bs * 0.62)
	if int(Settings.g("touch_mode")) == 0:
		_rects["left"] = Rect2(m, h - bs - m, bs, bs)
		_rects["right"] = Rect2(m * 1.6 + bs, h - bs - m, bs, bs)
	_rects["gas"] = Rect2(w - bs * 1.15 - m, h - bs * 1.15 - m, bs * 1.15, bs * 1.15)
	_rects["brake"] = Rect2(w - bs * 2.15 - m * 1.6, h - bs * 0.85 - m, bs * 0.95, bs * 0.85)
	_rects["hb"] = Rect2(w - bs * 1.0 - m * 1.1, h - bs * 2.0 - m * 1.7, bs * 0.9, bs * 0.7)
	_rects["pause"] = Rect2(w - 92.0 * u - m * 0.5, m * 0.5, 92.0 * u, 70.0 * u)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var b := _hit(event.position)
			if b != "":
				_touches[event.index] = b
				if b == "pause":
					pause_pressed.emit()
				elif b == "lights":
					lights_pressed.emit()
				Haptics.impulse(0.12, 0.02)
		else:
			_touches.erase(event.index)
		_refresh()
	elif event is InputEventScreenDrag:
		if _touches.has(event.index):
			var b := _hit(event.position)
			if b != "" and b != "pause" and b != "lights":
				_touches[event.index] = b
			_refresh()


func _hit(p: Vector2) -> String:
	for k in _rects.keys():
		var r: Rect2 = _rects[k]
		if r.grow(18.0).has_point(p):
			return k
	return ""


func _refresh() -> void:
	var vals := {}
	for k in _touches.values():
		vals[k] = true
	steer = (1.0 if vals.has("right") else 0.0) - (1.0 if vals.has("left") else 0.0)
	throttle = 1.0 if vals.has("gas") else 0.0
	brake = 1.0 if vals.has("brake") else 0.0
	handbrake = 1.0 if vals.has("hb") else 0.0
	queue_redraw()


func release_all() -> void:
	_touches.clear()
	_refresh()


func _draw() -> void:
	var font := get_theme_default_font()
	var held := {}
	for k in _touches.values():
		held[k] = true
	var labels := {"left": "<", "right": ">", "gas": "GAS", "brake": "BRAKE", "hb": "HAND", "pause": "II", "lights": ""}
	for k in _rects.keys():
		var r: Rect2 = _rects[k]
		var on := held.has(k)
		var face := Rect2(r.position + (Vector2(0, 3) if on else Vector2.ZERO), r.size)
		if k == "pause":
			var cc := minf(14.0, minf(r.size.x, r.size.y) * 0.25)
			var down := Vector2(0, 2.0 if on else 5.0)
			var outline := _chamfer(face, cc)
			draw_colored_polygon(_chamfer(Rect2(face.position + down, face.size), cc), Color("#8c6d46", 0.85))
			draw_colored_polygon(outline, Color("#efe3c8", 0.5) if on else Color("#f7f0e0", 0.82))
			draw_polyline(outline + PackedVector2Array([outline[0]]), Color("#2c2018", 0.9), 2.5, true)
		else:
			draw_style_box(_pressed if on else _idle, face)
		if k == "lights":
			_draw_lamp_icon(face, lights_lit)
			continue
		var txt: String = labels[k]
		var fs := int(r.size.y * (0.42 if txt.length() <= 2 else 0.24))
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		if ts.x > r.size.x - 12.0:
			fs = int(float(fs) * (r.size.x - 12.0) / ts.x)
			ts = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		var pos := face.get_center() + Vector2(-ts.x * 0.5, ts.y * 0.32)
		if k != "pause":
			draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 2, Color("#f7f0e0", 0.52))
		var ink := Color("#2c2018") if k == "pause" else Color("#514337")
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## The dipped-beam headlamp symbol: a D-shaped lamp with a reflector ring and four slanting beams. Lit, the lamp glows warm yellow
## and the beams turn amber; off, it is a plain ink outline.
func _draw_lamp_icon(face: Rect2, lit: bool) -> void:
	var cx := face.position.x + face.size.x * 0.36
	var cy := face.get_center().y
	var rx := face.size.y * 0.30
	var ry := face.size.y * 0.35
	var ink := Color("#3d3128")
	if lit:
		draw_circle(Vector2(cx, cy), ry * 1.55, Color("#ffd75a", 0.22))
		draw_circle(Vector2(cx, cy), ry * 1.15, Color("#ffd75a", 0.26))
	var outer := _lamp_d(Vector2(cx, cy), rx, ry)
	draw_colored_polygon(outer, Color("#ffd24a") if lit else Color("#f7f0e0", 0.85))
	draw_polyline(outer + PackedVector2Array([outer[0]]), ink, 2.8, true)
	var inner := _lamp_d(Vector2(cx - rx * 0.1, cy), rx * 0.58, ry * 0.58)
	draw_colored_polygon(inner, Color("#fff4c4") if lit else Color(ink, 0.12))
	draw_polyline(inner + PackedVector2Array([inner[0]]), Color(ink, 0.55), 1.6, true)
	var beam := Color("#e08a10") if lit else Color(ink, 0.7)
	for i in 4:
		var y := cy + (float(i) - 1.5) * ry * 0.58
		var a0 := Vector2(cx + rx * 0.55, y)
		var a1 := a0 + Vector2(face.size.x * 0.27, ry * 0.30)
		draw_line(a0, a1, beam, 3.2, true)
		draw_circle(a1, 1.6, beam)


## A "D" lying on its back: round on the left, flat on the right.
func _lamp_d(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 25:
		var a := PI * 0.5 + PI * float(i) / 24.0
		pts.append(c + Vector2(cos(a) * rx * 1.25, sin(a) * ry))
	return pts


func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	return PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x - c, r.position.y), Vector2(r.end.x, r.position.y + c), Vector2(r.end.x, r.end.y - c),
		Vector2(r.end.x - c, r.end.y), Vector2(r.position.x + c, r.end.y), Vector2(r.position.x, r.end.y - c), Vector2(r.position.x, r.position.y + c)])


func _driving_style(opacity: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#f7f0e0", opacity)
	style.border_color = Color("#2c2018", 0.56)
	style.set_border_width_all(1)
	style.set_corner_radius_all(24)
	style.corner_detail = 12
	style.anti_aliasing = true
	return style
