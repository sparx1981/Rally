extends Node
## Menu navigation from a game controller's D-pad and left stick.
## Godot turns every stick wobble across its threshold into a fresh "ui_down" press, and some pads (clip-on USB-C ones especially)
## report a D-pad press twice, so menus jumped over entries. Here the direction is read as a state each frame instead: the stick has
## a dead band with hysteresis, a press has a short debounce, and holding repeats at a steady, readable pace.

const DIRS := {"ui_left": Vector2i(-1, 0), "ui_right": Vector2i(1, 0), "ui_up": Vector2i(0, -1), "ui_down": Vector2i(0, 1)}
const ENGAGE := 0.62        # stick deflection that starts a move
const HOLD := 0.38          # ...and the (lower) deflection that keeps it held
const DEBOUNCE_MS := 110    # a press this soon after the last one in the same direction is a duplicate
const FIRST_REPEAT_MS := 420
const REPEAT_MS := 150

var _stick := Vector2i.ZERO
var _dir := Vector2i.ZERO
var _next_ms := 0
var _last_ms := {}
var _down := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	step(_read(), Time.get_ticks_msec())


## What the pads say right now: one of the four directions, or zero.
func _read() -> Vector2i:
	var dx := 0
	var dy := 0
	var ax := 0.0
	var ay := 0.0
	for d in Input.get_connected_joypads():
		dx += int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_RIGHT)) - int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_LEFT))
		dy += int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_DOWN)) - int(Input.is_joy_button_pressed(d, JOY_BUTTON_DPAD_UP))
		var x := Input.get_joy_axis(d, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(d, JOY_AXIS_LEFT_Y)
		if absf(x) > absf(ax):
			ax = x
		if absf(y) > absf(ay):
			ay = y
	if dx != 0 or dy != 0:
		# One axis at a time: the one already held wins, otherwise left/right.
		if dx != 0 and (dy == 0 or _dir.x != 0 or _dir.y == 0):
			return Vector2i(signi(dx), 0)
		return Vector2i(0, signi(dy))
	return _stick_dir(ax, ay)


func _stick_dir(x: float, y: float) -> Vector2i:
	var cand := Vector2i.ZERO
	if maxf(absf(x), absf(y)) >= ENGAGE:
		cand = Vector2i(int(signf(x)), 0) if absf(x) >= absf(y) else Vector2i(0, int(signf(y)))
	if cand == Vector2i.ZERO and _stick != Vector2i.ZERO:
		# Still leaning the same way, just under the engage line: stay held rather than stuttering.
		var along := x * _stick.x + y * _stick.y
		if along >= HOLD:
			cand = _stick
	_stick = cand
	return cand


## Turns the wanted direction into menu presses and releases. Public so it can be tested without a pad.
func step(want: Vector2i, now_ms: int) -> void:
	if want != _dir:
		_release_all()
		_dir = want
		if want != Vector2i.ZERO:
			var action := _action_of(want)
			if now_ms - int(_last_ms.get(action, -1000)) >= DEBOUNCE_MS:
				_press(action, now_ms)
				_next_ms = now_ms + FIRST_REPEAT_MS
			else:
				_dir = Vector2i.ZERO   # a duplicate: ignore it until the pad lets go
		return
	if want != Vector2i.ZERO and now_ms >= _next_ms:
		_press(_action_of(want), now_ms)
		_next_ms = now_ms + REPEAT_MS


func _action_of(v: Vector2i) -> String:
	for a: String in DIRS:
		if DIRS[a] == v:
			return a
	return ""


func _press(action: String, now_ms: int) -> void:
	_last_ms[action] = now_ms
	_down[action] = true
	_send(action, true)


func _release_all() -> void:
	for a: String in _down.keys():
		_send(a, false)
	_down.clear()


func _send(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(e)
