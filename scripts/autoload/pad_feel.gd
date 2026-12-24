class_name PadFeel
extends Node
## Gets what Haptics wants felt to a hand-held controller. Two ways at once, as makers do it differently:
##  - by motor: straight to the controller, see tools/pad_motor. Godot 4.4 cannot do that on Android by itself;
##  - by sound: a track so low that a phone's speaker cannot play it. Razer's own app turns what a game plays into feedback on its
##    Kishi, and has this to go by. Silent as soon as the motors answer.
##
## A QUIET CONTROLLER IS A HEALTHY ONE. It speaks only when something changes: whoever holds the throttle down a straight sends nothing
## at all. Never let go of it, restart it or stop shaking it because it is silent. Paper Racers did, and lost its buttons.

const BUS := &"Feel"
const TRYING := "user://pad_motor_try"        # there while the motors are asked for: how many times running the app ended in the middle of that
const AGAIN := [2.0, 6.0, 20.0]               # when its motors stop answering: how long until they are asked again
const BLINK := 1.2                            # seconds a controller may be gone while Android merely counts its parts anew
const PASSED_ON := 9                          # the controller number under which presses heard only at the window are passed on
const BUTTONS := 15
const DIRECT := [1, 4, 5]                     # states of PadMotor in which the motors do as they are told
const TELLS := ["No motors found: feedback by sound", "Feedback by its own motors", "Android is asking whether the game may use it",
	"Android has not let the game use it: press Try", "Feedback straight to the controller", "Feedback straight to the controller",
	"It stopped answering: feedback by sound. Press Try to start again"]

var _java: Object
var _road: LoopPlayer
var _slide: LoopPlayer
var _hits: Array[AudioStreamPlayer] = []
var _next := 0
var _heavy := 0.0              # what the road does all the time
var _light := 0.0
var _fed := 0.0                # seconds until the road counts as gone, if nobody says more about it
var _knock := 0.0              # blows die away by themselves
var _knock_fade := 4.0
var _tap := 0.0
var _trial := 0.0
var _still := true
var _said := -1
var _again := 0                # how often the motors have been asked again
var _wait := 0.0
var _ask_later := false        # it came in the middle of a race: Android's question can wait until the next pause
var _lost := 0.0
var _gone: Array[int] = []     # numbers of controllers that went a moment ago
var _look_timer := 0.0
var _trying := 0.0
var _before := tries()
# What is pressed is heard twice: by the engine, and at the app's window by PadMotor. If only the window hears it, it is passed on.
var _engine_heard := 0
var _engine_then := 0
var _window_moves := 0
var _unheard := 0
var _deaf := false
var _faking := false
var _bits := 0
var _sticks := 127


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(BUS) < 0:
		var at := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(at, BUS)
		AudioServer.set_bus_send(at, &"Master")
	_road = LoopPlayer.new(_loop("road"), BUS)
	_slide = LoopPlayer.new(_loop("slide"), BUS)
	add_child(_road)
	add_child(_slide)
	for k in 4:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		_hits.append(p)
		add_child(p)
	_find_motor()
	look()
	Input.joy_connection_changed.connect(_on_connection)


static func _loop(what: String) -> AudioStreamWAV:
	var sound := load("res://audio/feel/feel_%s.wav" % what) as AudioStreamWAV
	sound.loop_begin = 0
	sound.loop_end = roundi(sound.get_length() * sound.mix_rate)
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return sound


static func connected() -> bool:
	return not Input.get_connected_joypads().is_empty()


## Controllers to read: those the engine knows of, and the stand-in while presses are being passed on.
func devices() -> Array[int]:
	var all := Input.get_connected_joypads()
	if _deaf:
		all.append(PASSED_ON)
	return all


## The motors are being driven directly, so nothing else needs to shake for the road.
func direct() -> bool:
	return _said in DIRECT


# --- what is felt ------------------------------------------------------------------------------------

## The road under the car, every frame it is to be felt: the slow heavy motor and the quick light one, 0 to 1.
func road(heavy: float, light: float) -> void:
	_heavy = heavy
	_light = light
	_fed = 0.25


## A blow of strength `k` (0 to 1). Very short ones are ticks: a gear going in, a button.
func hit(k: float, duration: float) -> void:
	if not connected():
		return
	var tick := duration < 0.05
	if tick:
		_tap = maxf(_tap, minf(0.35 + k, 1.0))
	else:
		_knock = maxf(_knock, 0.25 + 0.75 * k)
		_knock_fade = 1.0 / clampf(duration * 1.6, 0.10, 0.55)
	if direct():
		return
	var p := _hits[_next]
	_next = (_next + 1) % _hits.size()
	p.stop()      # so that nothing is playing when its volume changes: see LoopPlayer
	p.stream = preload("res://audio/feel/feel_tick.wav") if tick else preload("res://audio/feel/feel_thump.wav")
	p.volume_db = linear_to_db(clampf(0.25 + 0.75 * k, 0.05, 1.0))
	p.play()


func hush() -> void:
	_fed = 0.0
	_heavy = 0.0
	_light = 0.0


## Something to feel for a moment, from the settings: three pushes, the middle one light.
func taste() -> void:
	_trial = 1.8
	mark("a try, way %d, state %d" % [_way(), _said])
	look()


func _process(delta: float) -> void:
	_listen(delta)
	_mind_motors(delta)
	if _fed > 0.0:
		_fed -= delta
		if _fed <= 0.0:
			hush()
	elif _ask_later:
		_ask_later = false
		look()
	_knock = move_toward(_knock, 0.0, delta * _knock_fade)
	_tap = move_toward(_tap, 0.0, delta * 9.0)
	var strength: float = Haptics.strength() if Haptics.enabled() and connected() else 0.0
	var by_sound := strength if not direct() else 0.0
	_road.loud = _decibels(_heavy * by_sound)
	_slide.loud = _decibels(_light * by_sound * 0.8)
	var low := maxf(_knock, _heavy) * strength
	var high := maxf(maxf(_tap * 0.6, _knock * 0.5), _light) * strength
	if _trial > 0.0:
		_trial -= delta
		var push := int((1.8 - _trial) / 0.3)
		low = 0.9 if push in [0, 4] else 0.0
		high = 0.9 if push in [2, 4] else 0.0
	if low + high < 0.02 and _still:
		return
	_still = low + high < 0.02
	if _java:
		_java.level(0 if _still else int(clampf(low, 0.0, 1.0) * 255.0), 0 if _still else int(clampf(high, 0.0, 1.0) * 255.0))


static func _decibels(k: float) -> float:
	return linear_to_db(minf(k, 1.0)) if k > 0.01 else LoopPlayer.SILENT


# --- motors ------------------------------------------------------------------------------------------

func _way() -> int:
	return int(Settings.g("pad_way"))


func _find_motor() -> void:
	if OS.get_name() != "Android" or not OS.has_feature("pad_motor"):
		return
	if _before > 2:      # it went wrong three times running: without them this once, and then try afresh
		_tried()
		return
	_java = Engine.get_singleton("JavaClassWrapper").wrap("com.paperrally.pad.PadMotor")
	if _java:
		_java.listenAt(Engine.get_singleton("AndroidRuntime").getActivity())


## `ask` is whether Android may ask about the USB device now: not in the middle of a race.
func look(ask := true) -> void:
	if not _java or not connected():
		return
	if ask:
		_again = 0
	if _trying <= 0.0:
		var f := FileAccess.open(TRYING, FileAccess.WRITE)
		if f:
			f.store_string(str(_before + 1))
	_trying = 4.0
	_java.start(Engine.get_singleton("AndroidRuntime").getApplicationContext(), ask, _way())


## How many times running the app has ended while the motors were being asked for.
static func tries() -> int:
	return int(FileAccess.get_file_as_string(TRYING)) if FileAccess.file_exists(TRYING) else 0


## That went well.
func _tried() -> void:
	_trying = 0.0
	_before = 0
	if FileAccess.file_exists(TRYING):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TRYING))


func _mind_motors(delta: float) -> void:
	if not _java:
		return
	if _trying > 0.0:
		_trying -= delta
		if _trying <= 0.0:
			_tried()
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = 0.4
		var state: int = _java.state()
		if state != _said:
			_said = state
			mark("state %d" % _said)
	# They have stopped answering (state 6). The buttons do not mind, so ask again, a few times, further and further apart.
	if _said != 6 or _again >= AGAIN.size() or not connected():
		_wait = 0.0
		return
	_wait += delta
	if _wait > AGAIN[_again]:
		_again += 1
		_wait = 0.0
		mark("asking its motors again, %d" % _again)
		_said = -1
		look(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if _java:
			_java.stop()
		_tried()      # closing the app from here on is no fault of the motors
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		look(false)


# --- buttons that get lost ---------------------------------------------------------------------------

func _on_connection(id: int, there: bool) -> void:
	mark("controller %d %s" % [id + 1, "there" if there else "gone"])
	if not there:
		_gone.append(id)
		_lost = BLINK
		return
	# It may come back under another number in the middle of a press; whatever was held under the old one would stay on for good.
	for was in _gone:
		if was != id:
			_release(was)
	_gone.clear()
	_lost = 0.0
	_again = 0
	_ask_later = _fed > 0.0
	look(not _ask_later)


func _input(e: InputEvent) -> void:
	if not _faking and e.device != PASSED_ON and (e is InputEventJoypadButton or e is InputEventJoypadMotion):
		_engine_heard += 1


func _listen(delta: float) -> void:
	if _lost > 0.0:
		_lost -= delta
		if _lost <= 0.0:
			for was in _gone:
				_release(was)
			_gone.clear()
			if _java and not connected():
				_java.stop()
	if not _java:
		return
	var moves: int = _java.moves()
	var engine_too := _engine_heard != _engine_then
	_engine_then = _engine_heard
	if moves != _window_moves:
		_window_moves = moves
		_unheard = 0 if engine_too else _unheard + 1
		if _unheard > 12 and not _deaf:
			_deaf = true
			mark("the engine hears nothing, the window does: passing it on")
			for id: int in Input.get_connected_joypads():
				_release(id)
	if _deaf and engine_too:
		_pass_on(0, 127)
		_deaf = false
		_unheard = 0
		mark("the engine hears again")
	if _deaf:
		_pass_on(_java.buttons(), _java.sticks())


## Let go of everything the engine still believes to be held down.
func _release(id: int) -> void:
	_faking = true
	for k in BUTTONS:
		if Input.is_joy_button_pressed(id, k as JoyButton):
			_press(id, k, false)
	for axis: int in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		_move(id, axis, 0.0)
	Input.flush_buffered_events()
	_faking = false


func _pass_on(bits: int, sticks: int) -> void:
	for k in BUTTONS:
		if (bits ^ _bits) >> k & 1:
			_press(PASSED_ON, k, bits >> k & 1 == 1)
	if sticks != _sticks:
		_move(PASSED_ON, JOY_AXIS_LEFT_X, (sticks & 255) / 127.0 - 1.0)
		_move(PASSED_ON, JOY_AXIS_TRIGGER_RIGHT, (sticks >> 8 & 255) / 255.0)
		_move(PASSED_ON, JOY_AXIS_TRIGGER_LEFT, (sticks >> 16 & 255) / 255.0)
	_bits = bits
	_sticks = sticks


func _press(id: int, k: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = id
	e.button_index = k as JoyButton
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)


func _move(id: int, axis: int, to: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = id
	e.axis = axis as JoyAxis
	e.axis_value = to
	Input.parse_input_event(e)


# --- for the settings page ---------------------------------------------------------------------------

## A line for the report.
func mark(line: String) -> void:
	if _java:
		_java.mark(line)


## How the feedback gets there.
func how() -> String:
	if not connected():
		return "No controller connected. Plug one in or pair it, and just start playing."
	var pad := Input.get_joy_name(Input.get_connected_joypads()[0])
	return "%s. %s." % [pad, TELLS[_java.state()] if _java else "Feedback by sound"]


func report() -> String:
	return "Paper Rally %s, way %d, engine heard %d%s\n%s\ncontrollers %s\n%s" % [ProjectSettings.get_setting("application/config/version", ""), _way(),
		_engine_heard, ", deaf" if _deaf else "", how(), Input.get_connected_joypads(), _java.report() if _java else "no motor class in this build"]
