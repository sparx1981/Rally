extends Node
## Everything that is felt: game controllers and the phone's own vibration motor.
## A controller gets the road all the time and every blow; the phone only gets short, rate-limited pulses.
## On Android the controller is reached through PadFeel, as Godot 4.4 cannot shake one there. On a desktop the engine's own call does.

var pad: PadFeel
var _weak := 0.0
var _strong := 0.0
var _refresh := 0.0
var _last_phone_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad = PadFeel.new()
	add_child(pad)


func enabled() -> bool:
	return bool(Settings.g("haptics"))


func strength() -> float:
	return clampf(float(Settings.g("haptic_strength")), 0.0, 1.5)


func has_controller() -> bool:
	return Input.get_connected_joypads().size() > 0


func _on_phone() -> bool:
	return OS.has_feature("mobile")


## One-off kick: impacts, gear shifts, countdown, landing in a puddle.
func impulse(force: float, duration := 0.12) -> void:
	if not enabled():
		return
	pad.hit(clampf(force, 0.0, 1.0), duration)
	var s := clampf(force * strength(), 0.0, 1.0)
	if s <= 0.01:
		return
	if not _on_phone():
		for d in Input.get_connected_joypads():
			Input.start_joy_vibration(d, s * 0.55, s, duration)
	if not (has_controller() and pad.direct()):
		_phone(int(duration * 1000.0), s)


## Settings "Test vibration": buzzes whatever is available, ignoring the on/off switches and the rate limit.
func test() -> void:
	pad.taste()
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, 0.6, 1.0, 0.4)
	if _on_phone():
		# The button's own click tick must not cancel this: start it a moment later. It runs even if a controller is listed,
		# since some phones report a virtual pad.
		await get_tree().create_timer(0.08, true).timeout
		Input.vibrate_handheld(450)


## Continuous rumble (road texture, sliding, off-road), the light motor and the heavy one. Call every frame; 0 stops it.
func rumble(weak: float, strong: float) -> void:
	_weak = clampf(weak, 0.0, 1.0)
	_strong = clampf(strong, 0.0, 1.0)
	pad.road(_strong, _weak)


func stop() -> void:
	_weak = 0.0
	_strong = 0.0
	pad.hush()
	for d in Input.get_connected_joypads():
		Input.stop_joy_vibration(d)


func tick() -> void:
	impulse(0.25, 0.04)


func pattern_finish() -> void:
	impulse(0.6, 0.18)
	get_tree().create_timer(0.25, true).timeout.connect(func(): impulse(0.8, 0.3))


func _phone(ms: int, amp: float) -> void:
	if not _on_phone():
		return
	var now := Time.get_ticks_msec()
	if now - _last_phone_ms < 90:
		return
	_last_phone_ms = now
	Input.vibrate_handheld(clampi(ms, 10, 400), clampf(amp, 0.05, 1.0))


func _process(delta: float) -> void:
	if not enabled() or get_tree().paused:
		if _refresh != 0.0:
			_refresh = 0.0
			for d in Input.get_connected_joypads():
				Input.stop_joy_vibration(d)
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.1
	var k := strength()
	var w := clampf(_weak * k, 0.0, 1.0)
	var s := clampf(_strong * k, 0.0, 1.0)
	if not _on_phone():
		for d in Input.get_connected_joypads():
			if w < 0.02 and s < 0.02:
				Input.stop_joy_vibration(d)
			else:
				Input.start_joy_vibration(d, w, s, 0.16)
	elif has_controller() and not pad.direct():
		# Some controllers are shaken along with the phone by Android itself, so give them the road through the phone.
		var m := maxf(s, w * 0.6)
		if m > 0.1:
			_phone(70, clampf(m * 0.9, 0.1, 1.0))
	elif not has_controller() and s > 0.35:
		# Phone alone: a light tick now and then when the surface is rough.
		_phone(14, s * 0.4)
