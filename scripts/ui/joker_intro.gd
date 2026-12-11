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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = PaperTheme.get_theme()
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
	queue_redraw()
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


# --- drawing: the paper model on the left -----------------------------------------------------------------

const CIRCUIT_DIAGRAM := preload("res://ui/joker_step_1.jpg")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#ba9b75"))
	draw_texture_rect(CIRCUIT_DIAGRAM, Rect2(Vector2.ZERO, Vector2(size.x * 0.53, size.y)), false)
