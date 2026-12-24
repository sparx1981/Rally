extends Node
## Checks PadFeel without a controller, against a stand-in for the Android class: what the motors are told, and that no button stays held.
##   godot --headless --path . res://tools/pad_feel_check.tscn

class Stand:
	var how := 4
	var count := 0
	var held := 0
	var stick := 127
	var last := Vector2i.ZERO
	var told := 0
	func state() -> int: return how
	func moves() -> int: return count
	func buttons() -> int: return held
	func sticks() -> int: return stick
	func level(heavy: int, light: int) -> void:
		last = Vector2i(heavy, light)
		told += 1
	func mark(_line: String) -> void: pass
	func start(_context: Object, _ask: bool, _way: int) -> void: pass
	func stop() -> void: pass
	func report() -> String: return "stand-in"

var bad := 0


func expect(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "BAD ", what])
	bad += 0 if ok else 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	Engine.max_fps = 60
	Settings.data["haptics"] = true
	Settings.data["haptic_strength"] = 1.0
	var pad: PadFeel = Haptics.pad
	var stand := Stand.new()
	pad._java = stand
	await frames(40)
	expect(pad.direct(), "motors that answer are used directly")
	pad.taste()
	await frames(4)
	expect(stand.last.x > 200, "the try button pushes the heavy motor: %s" % stand.last)
	await frames(130)
	expect(stand.last == Vector2i.ZERO, "and it ends still: %s" % stand.last)
	var quiet := stand.told
	await frames(20)
	expect(stand.told == quiet, "nothing is sent while there is nothing to feel")
	# The engine stops listening, the window does not: right trigger down, then let go.
	for i in 16:
		stand.count += 1
		stand.stick = 127 | (200 + i) << 8
		await frames(1)
	expect(PadFeel.PASSED_ON in pad.devices(), "presses heard only at the window are passed on")
	await frames(2)
	expect(Input.get_joy_axis(PadFeel.PASSED_ON, JOY_AXIS_TRIGGER_RIGHT) > 0.7, "the throttle gets through")
	stand.stick = 127
	stand.held = 1 << JOY_BUTTON_DPAD_LEFT
	stand.count += 1
	await frames(3)
	expect(Input.get_action_strength("steer_left") > 0.5, "and steering with the cross")
	stand.held = 0
	stand.count += 1
	await frames(3)
	expect(Input.get_action_strength("steer_left") == 0.0 and Input.get_joy_axis(PadFeel.PASSED_ON, JOY_AXIS_TRIGGER_RIGHT) == 0.0, "and letting go")
	# A controller goes in the middle of a press and comes back under another number.
	pad._press(3, JOY_BUTTON_B, true)
	await frames(2)
	expect(Input.is_action_pressed("handbrake"), "handbrake held on controller 4")
	pad._on_connection(3, false)
	pad._on_connection(5, true)
	await frames(2)
	expect(not Input.is_action_pressed("handbrake"), "it is released when the controller comes back as number 6")
	expect(pad.report().contains("stand-in"), "the report can be copied")
	pad._java = null
	print("FAILED: %d" % bad)
	get_tree().quit(1 if bad else 0)
