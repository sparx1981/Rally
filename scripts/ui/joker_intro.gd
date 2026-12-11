class_name JokerIntro
extends Control
## The first-visit Joker explainer: three steps on a split screen. Left, a lit paper-craft model of a circuit with
## callouts and stamps; right, a clipboard card with the rule. Tap Skip, Back or Next at any point.

signal finished

const STEPS := [
	{"t": 0.0, "kicker": "RALLYCROSS 101", "title": "THE JOKER LANE", "badge": "1 EXTRA DETOUR",
		"body": "Every circuit has one extra route. It splits off the main track and rejoins it a little further on.",
		"note": "Must take it ONCE per race on any lap!", "timer": false},
	{"t": 7.0, "kicker": "JOKER STRATEGY", "title": "PICK YOUR MOMENT", "badge": "",
		"body": "The lane is longer, so using it costs a few seconds. Choose your moment: after a first-corner scrap, or when you are out of position.",
		"note": "Clean air = faster lap times!\n- Co-Driver", "timer": true},
	{"t": 14.0, "kicker": "FINAL RULE", "title": "DON'T SKIP IT!", "badge": "",
		"body": "Cross the line without using the Joker lane and 15 seconds are added to your time. Watch the Joker tag on screen.",
		"note": "JOKER: TO DO  →  JOKER: DONE!", "timer": false},
]
const END_T := 21.0
const INK := Color("#2c2018")
const KRAFT_EDGE := Color("#8c6d46")

# The model track: a closed loop in a 0..1 square, and the joker shortcut that leaves and rejoins it.
const LOOP := [Vector2(0.18, 0.70), Vector2(0.14, 0.42), Vector2(0.30, 0.20), Vector2(0.58, 0.16), Vector2(0.84, 0.28),
	Vector2(0.88, 0.52), Vector2(0.74, 0.74), Vector2(0.50, 0.82), Vector2(0.30, 0.80)]
const LANE := [Vector2(0.30, 0.20), Vector2(0.40, 0.40), Vector2(0.60, 0.48), Vector2(0.74, 0.74)]

var _t := 0.0
var _title: Label
var _body: Label
var _next: PaperButton
var _prev: PaperButton
var _kicker: Label
var _dots: Control
var _badge: Label
var _badge_wrap: Control
var _note: Label
var _note_wrap: PanelContainer
var _shown := -1
var _loop_pts := PackedVector2Array()
var _loop_len := PackedFloat32Array()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = PaperTheme.get_theme()
	_build_curves()
	# The right-hand clipboard card (44% of the width).
	var card := PaperSheet.new(20)
	card.deco = PaperSheet.Deco.BINDER
	add_child(card)
	card.anchor_left = 0.54
	card.anchor_right = 0.975
	card.anchor_top = 0.08
	card.anchor_bottom = 0.93
	card.offset_left = 0
	card.offset_right = 0
	card.offset_top = 0
	card.offset_bottom = 0
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	_kicker = Label.new()
	_kicker.add_theme_font_override("font", PaperCraft.font("cond", 800))
	_kicker.add_theme_font_size_override("font_size", 24)
	_kicker.add_theme_color_override("font_color", PaperCraft.RED)
	col.add_child(_kicker)
	_title = Label.new()
	_title.add_theme_font_override("font", PaperCraft.font("cond", 900))
	_title.add_theme_font_size_override("font_size", 56)
	_title.add_theme_color_override("font_color", INK)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_title)
	_badge_wrap = PanelContainer.new()
	_badge_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_badge_wrap.add_theme_stylebox_override("panel", PaperBox.make(PaperCraft.RED, PaperCraft.RED_DARK, {"radius": 5.0, "shadow": 0.6, "margins": Vector4(18, 6, 18, 8)}))
	_badge = Label.new()
	_badge.add_theme_font_override("font", PaperCraft.font("cond", 800))
	_badge.add_theme_font_size_override("font_size", 24)
	_badge.add_theme_color_override("font_color", Color("#fff6e8"))
	_badge_wrap.add_child(_badge)
	col.add_child(_badge_wrap)
	_body = Label.new()
	_body.add_theme_font_override("font", PaperCraft.font("body", 600))
	_body.add_theme_font_size_override("font_size", 25)
	_body.add_theme_color_override("font_color", INK)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 380
	col.add_child(_body)
	_note_wrap = PanelContainer.new()
	_note_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_note_wrap.add_theme_stylebox_override("panel", PaperBox.make(Color("#f7e585"), Color("#d9bf4c"), {"radius": 2.0, "shadow": 1.0, "fold": 20.0, "flap": Color("#e6cf5c"), "margins": Vector4(18, 12, 18, 12)}))
	_note_wrap.rotation = deg_to_rad(-2.0)
	_note = Label.new()
	_note.add_theme_font_override("font", PaperCraft.font("hand", 700))
	_note.add_theme_font_size_override("font_size", 30)
	_note.add_theme_color_override("font_color", INK)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 340
	_note_wrap.add_child(_note)
	col.add_child(_note_wrap)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	col.add_child(foot)
	var skip := PaperButton.new()
	skip.text = "SKIP"
	skip.pressed.connect(_finish)
	foot.add_child(skip)
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(90, 40)
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.draw.connect(_draw_dots)
	foot.add_child(_dots)
	_prev = PaperButton.new()
	_prev.text = "BACK"
	_prev.pressed.connect(_back_step)
	foot.add_child(_prev)
	_next = PaperButton.new()
	_next.text = "NEXT"
	_next.primary = true
	_next.custom_minimum_size.x = 170
	_next.pressed.connect(_advance)
	foot.add_child(_next)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--jstep="):
			_t = float(STEPS[clampi(int(a.substr(8)), 0, STEPS.size() - 1)]["t"]) + 0.01
	_set_step(_step_index())


func _build_curves() -> void:
	# A smooth closed curve through the loop points (Catmull-Rom).
	var n := LOOP.size()
	for i in n:
		var p0: Vector2 = LOOP[(i - 1 + n) % n]
		var p1: Vector2 = LOOP[i]
		var p2: Vector2 = LOOP[(i + 1) % n]
		var p3: Vector2 = LOOP[(i + 2) % n]
		for s in 12:
			var t := float(s) / 12.0
			_loop_pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	_loop_len.resize(_loop_pts.size())
	var acc := 0.0
	for i in _loop_pts.size():
		if i > 0:
			acc += _loop_pts[i].distance_to(_loop_pts[i - 1])
		_loop_len[i] = acc


func _step_index() -> int:
	var idx := 0
	for i in STEPS.size():
		if _t >= float(STEPS[i]["t"]):
			idx = i
	return idx


func _set_step(i: int) -> void:
	_shown = i
	var st: Dictionary = STEPS[i]
	_kicker.text = "%s  ·  %d OF %d" % [st["kicker"], i + 1, STEPS.size()]
	_title.text = String(st["title"])
	_body.text = String(st["body"])
	_note.text = String(st["note"])
	_badge.text = String(st["badge"])
	_badge_wrap.visible = String(st["badge"]) != ""
	_next.text = "LET'S RACE" if i == STEPS.size() - 1 else "NEXT"
	_prev.visible = i > 0
	_dots.queue_redraw()


func _back_step() -> void:
	var i := _step_index()
	if i <= 0:
		return
	Sfx.click()
	_t = float(STEPS[i - 1]["t"]) + 0.01


func _draw_dots() -> void:
	var cur := _step_index()
	var x0 := (_dots.size.x - 28.0 * (STEPS.size() - 1)) * 0.5
	for k in STEPS.size():
		var c := Vector2(x0 + 28.0 * k, _dots.size.y * 0.5)
		_dots.draw_circle(c, 9.0 if k == cur else 6.5, PaperCraft.RED if k == cur else PaperCraft.KRAFT)
		_dots.draw_arc(c, 9.0 if k == cur else 6.5, 0.0, TAU, 16, INK, 1.8, true)


func _advance() -> void:
	var i := _step_index()
	if i >= STEPS.size() - 1:
		_finish()
		return
	Sfx.click()
	_t = float(STEPS[i + 1]["t"]) + 0.01


func _finish() -> void:
	finished.emit()


func _process(delta: float) -> void:
	_t += delta
	if _t > END_T:
		_t = float(STEPS[STEPS.size() - 1]["t"]) + 0.5   # hold on the last step until the player continues
	var i := _step_index()
	if i != _shown:
		_set_step(i)
	queue_redraw()


# --- drawing: the paper model on the left -----------------------------------------------------------------

func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	return PaperCraft.paper_outline(r, 0, c / 1.15, 0.0, 0.0, 0.0)


func _slab(r: Rect2, fill: Color, c := 12.0, depth := 6.0) -> void:
	var o := _chamfer(r, c)
	var under := PackedVector2Array()
	for p in o:
		under.append(p + Vector2(0, depth))
	draw_colored_polygon(under, KRAFT_EDGE)
	draw_colored_polygon(o, fill)
	draw_polyline(o + PackedVector2Array([o[0]]), INK, 2.5, true)


func _draw() -> void:
	var w := size.x
	var h := size.y
	# Dim the menu behind and light the stage.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.07, 0.04, 0.72))
	var panel := Rect2(w * 0.03, h * 0.08, w * 0.49, h * 0.85)
	_slab(panel, Color("#d8bd8a"), 16.0, 8.0)
	var inner := panel.grow(-18.0)
	_slab(inner, Color("#efe2bd"), 10.0, 4.0)
	# Warm spotlight over the model.
	for k in 5:
		var rr := inner.grow(-float(k) * 22.0)
		draw_colored_polygon(_chamfer(rr, 10.0), Color(1.0, 0.93, 0.7, 0.06))
	var st := _step_index()
	var area := inner.grow(-34.0)
	var to_px := func(p: Vector2) -> Vector2: return area.position + p * area.size
	# The paper road: shadow, ink edge, tarmac, dashes.
	var road := PackedVector2Array()
	for p in _loop_pts:
		road.append(to_px.call(p))
	road.append(road[0])
	var rw := minf(area.size.x, area.size.y) * 0.075
	draw_polyline(road, Color(0.2, 0.12, 0.05, 0.35), rw + 12.0, true)
	draw_polyline(road, INK, rw + 6.0, true)
	draw_polyline(road, Color("#8a8e94"), rw, true)
	for i in range(0, road.size() - 1, 3):
		draw_line(road[i], road[i + 1], Color("#f7f0e0"), 3.0)
	# Start / finish.
	var sp: Vector2 = road[0]
	for k in 4:
		draw_rect(Rect2(sp + Vector2(-rw * 0.5 + k * rw * 0.25, -4), Vector2(rw * 0.25, 8)), INK if k % 2 == 0 else Color("#f7f0e0"))
	# The joker lane (shown from step 1; pulses on step 1).
	var lane := PackedVector2Array()
	for q in 24:
		var f := float(q) / 23.0 * float(LANE.size() - 1)
		var i := mini(int(f), LANE.size() - 2)
		var p: Vector2 = (LANE[i] as Vector2).lerp(LANE[i + 1], f - float(i))
		# bow the shortcut a little
		p += Vector2(0.0, -sin(f / float(LANE.size() - 1) * PI) * 0.0)
		lane.append(to_px.call(p))
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	draw_polyline(lane, INK, rw * 0.66 + 6.0, true)
	draw_polyline(lane, Color("#e8b04a", 0.55 + 0.45 * pulse if st == 0 else 1.0), rw * 0.66, true)
	for i in range(0, lane.size() - 1, 2):
		draw_line(lane[i], lane[i + 1], Color("#fff4d0"), 2.5)
	# Callouts per step.
	var lane_mid: Vector2 = lane[lane.size() / 2]
	if st == 0:
		_tag(lane_mid + Vector2(-20, 36), "JOKER LANE", Color("#e8b04a"), INK)
	elif st == 1:
		_stopwatch(lane_mid + Vector2(-70, -62), 38.0, _t)
		_tag(lane_mid + Vector2(-8, 34), "LONGER: A FEW SECONDS", Color("#f7f0e0"), INK)
	else:
		_stamp(to_px.call(Vector2(0.80, 0.78)), "JOKER: DONE\nNO PENALTY", Color("#2e7a3a"), -6.0)
		_stamp(to_px.call(Vector2(0.22, 0.52)), "+15s TIME\nPENALTY!", PaperCraft.RED, 5.0)
	# The car: round the loop; takes the lane from step 1 on its way round.
	var u := fposmod(_t * 0.07, 1.0)
	var car_p: Vector2
	var car_a := 0.0
	if st == 0:
		var idx := clampi(int(u * float(road.size() - 2)), 0, road.size() - 2)
		car_p = road[idx]
		car_a = (road[idx + 1] - road[idx]).angle()
	else:
		var idx := clampi(int(u * float(lane.size() - 1)), 0, lane.size() - 2)
		car_p = lane[idx]
		car_a = (lane[idx + 1] - lane[idx]).angle()
	_car(car_p, car_a, rw)


func _tag(at: Vector2, text: String, fill: Color, ink: Color) -> void:
	var f := PaperCraft.font("cond", 800)
	var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	var r := Rect2(at - Vector2(0, 0), ts + Vector2(28, 16))
	_slab(r, fill, 6.0, 3.0)
	draw_string(f, r.position + Vector2(14, 28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)


func _stamp(at: Vector2, text: String, col: Color, deg: float) -> void:
	var f := PaperCraft.font("cond", 900)
	var lines := text.split("\n")
	var wmax := 0.0
	for l in lines:
		wmax = maxf(wmax, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x)
	var box := Vector2(wmax + 36, 44.0 * lines.size() + 14)
	draw_set_transform_matrix(Transform2D(deg_to_rad(deg), at))
	var r := Rect2(-box * 0.5, box)
	draw_rect(r, Color("#f7f0e0", 0.9))
	draw_rect(r, col, false, 5.0)
	draw_rect(r.grow(-9.0), col, false, 1.8)
	for k in lines.size():
		var ls := f.get_string_size(lines[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
		draw_string(f, Vector2(-ls.x * 0.5, r.position.y + 14 + 36.0 * k + 26.0), lines[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, col)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _stopwatch(c: Vector2, r: float, t: float) -> void:
	draw_circle(c + Vector2(2, 5), r, Color(0.2, 0.12, 0.05, 0.35))
	draw_rect(Rect2(c + Vector2(-6, -r - 12), Vector2(12, 12)), INK)
	draw_circle(c, r, Color("#f7f0e0"))
	draw_arc(c, r, 0.0, TAU, 32, INK, 4.0, true)
	for k in 12:
		var a := TAU * float(k) / 12.0
		draw_line(c + Vector2(cos(a), sin(a)) * (r - 3.0), c + Vector2(cos(a), sin(a)) * (r - 9.0), INK, 2.0)
	var ha := t * 2.0 - PI * 0.5
	draw_line(c, c + Vector2(cos(ha), sin(ha)) * (r - 8.0), PaperCraft.RED, 3.5, true)
	draw_circle(c, 4.0, INK)


func _car(p: Vector2, a: float, rw: float) -> void:
	var s := rw * 0.34
	draw_set_transform_matrix(Transform2D(a, p))
	draw_rect(Rect2(Vector2(-s * 1.6 + 2, -s * 0.9 + 4), Vector2(s * 3.2, s * 1.8)), Color(0.15, 0.08, 0.03, 0.4))
	var body := PackedVector2Array([Vector2(-s * 1.6, -s * 0.9), Vector2(s * 1.0, -s * 0.9), Vector2(s * 1.6, -s * 0.4), Vector2(s * 1.6, s * 0.4), Vector2(s * 1.0, s * 0.9), Vector2(-s * 1.6, s * 0.9)])
	draw_colored_polygon(body, PaperCraft.RED)
	draw_polyline(body + PackedVector2Array([body[0]]), INK, 2.5, true)
	draw_rect(Rect2(Vector2(-s * 0.4, -s * 0.55), Vector2(s * 1.1, s * 1.1)), Color("#f7f0e0"))
	draw_set_transform_matrix(Transform2D.IDENTITY)
