class_name PerfGovernor
extends Node
## Keeps the frame rate steady without the player touching settings:
##  * Dynamic resolution: lowers the 3D render scale when frames run long, raises it again when there is headroom.
##  * First-launch self-check: a short hidden benchmark behind the title screen picks Low, Medium or High.

const MIN_SCALE := 0.55

var _avg := 0.0
var _n := 0
var _t := 0.0
var _scale := 1.0
var _cool := 0.0
var _up_ok := 0.0
var _changes: Array = []   # times (s) of recent scale changes
var _hold_until := 0.0
# Changing the 3D render size makes the phone's graphics driver rebuild its render targets, and the test logs showed the
# game dying (about one run in four in the heaviest night scenes) after such changes. So resolution may only settle in the
# first seconds of a level, with at most two changes, and is then locked until the next level.
const SETTLE_SECONDS := 32.0
const SETTLE_START := 10.0   # never in the first seconds: the stage is still streaming in and every logged start-up crash had a resolution change there
const MAX_LEVEL_CHANGES := 2
var _level_t := 0.0
var _level_changes := 0
## Test hook: [level seconds, scale factor] steps applied whatever the frame rate, so a test with automatic resolution on
## really does change the render size (the thing under suspicion) instead of waiting for a slow scene to trigger it.
var test_steps: Array = []
var _level_start_ms := 0
var _bench_running := false
# Frame-pacing guard: a 90/120 fps cap that cannot be held bounces between 8, 17 and 25 ms frames, which looks
# like stutter. When many frames overrun, lock to an even 60 fps for a while instead.
var _pace_n := 0
var _pace_bad := 0
var _pace_t := 0.0
var _pace_locked_until := 0.0
var _pace_user_cap := -1
signal benchmark_progress(fraction: float)
signal benchmark_done(result: Dictionary)


## Called when a level starts: the resolution may settle again.
func new_level() -> void:
	test_steps = test_steps.duplicate()
	_level_start_ms = Time.get_ticks_msec()
	_level_t = 0.0
	_level_changes = 0
	_cool = 0.0
	_up_ok = 0.0


func is_benchmarking() -> bool:
	return _bench_running


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## The governor aims for a steady 60 fps at most, whatever the frame-rate cap: chasing 90 or 120 fps on a heavy
## scene made it shrink and regrow the render target again and again, and every resize is a visible hitch.
func _target_ms() -> float:
	var f := int(Settings.g("fps"))
	if f <= 0:
		f = int(roundf(DisplayServer.screen_get_refresh_rate()))
		if f < 30:
			f = 60
	return 1000.0 / float(clampi(f, 30, 60))


## The scale the player chose; dynamic resolution never goes above it.
func _user_scale() -> float:
	return clampf(float(Settings.g("render_scale")), 0.4, 1.0)


func _pace_guard(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var cap := int(Settings.g("fps"))
	if _pace_user_cap >= 0 and now >= _pace_locked_until:
		if Engine.max_fps == 60:
			Engine.max_fps = _pace_user_cap   # try the player's cap again
		_pace_user_cap = -1
		_pace_n = 0
		_pace_bad = 0
		_pace_t = 0.0
		return
	if _pace_user_cap >= 0 or (cap != 0 and cap <= 60):
		return
	var hz := DisplayServer.screen_get_refresh_rate()
	var want_ms := 1000.0 / (float(cap) if cap > 0 else (hz if hz > 30.0 else 60.0))
	_pace_n += 1
	_pace_t += delta
	if delta * 1000.0 > want_ms * 1.45:
		_pace_bad += 1
	if _pace_t >= 1.5:
		if _pace_n > 20 and float(_pace_bad) / float(_pace_n) > 0.12:
			_pace_user_cap = cap
			_pace_locked_until = now + 45.0
			Engine.max_fps = 60
		_pace_n = 0
		_pace_bad = 0
		_pace_t = 0.0


func _process(delta: float) -> void:
	if not _bench_running and DisplayServer.get_name() != "headless" and not get_tree().paused:
		_pace_guard(delta)
	if _bench_running or not bool(Settings.g("dynamic_res")):
		return
	var vp := get_viewport()
	if vp == null or DisplayServer.get_name() == "headless":
		return
	if get_tree().paused:
		return
	var ms := clampf(delta * 1000.0, 0.0, 100.0)
	_avg = lerpf(_avg, ms, 0.05) if _n > 0 else ms
	_n += 1
	_t += delta
	_cool = maxf(0.0, _cool - delta)
	_level_t += delta
	var ceiling := _user_scale()
	if _scale > ceiling or absf(vp.scaling_3d_scale - _scale) > 0.2:
		_scale = ceiling
	var wall_t := float(Time.get_ticks_msec() - _level_start_ms) / 1000.0   # real seconds: a slow desktop run advances game time slowly
	while not test_steps.is_empty() and wall_t >= float((test_steps[0] as Array)[0]):
		var step: Array = test_steps.pop_front()
		_scale = clampf(ceiling * float(step[1]), MIN_SCALE, ceiling)
		vp.scaling_3d_scale = _scale
		GameLog.event("RESIZE", "render scale set to %.2f at %.0f s into the level (test step)" % [_scale, wall_t])
	var target := _target_ms()
	if _t < 1.0:
		return
	if _level_t < SETTLE_START:
		_t = 0.0
		return
	if _level_t > SETTLE_SECONDS or _level_changes >= MAX_LEVEL_CHANGES:
		_t = 0.0
		return   # locked: no more render-size changes this level
	var now := Time.get_ticks_msec() / 1000.0
	if now < _hold_until:
		_t = 0.0
		return
	if _avg > target * 1.2 and _scale > MIN_SCALE:
		_scale = maxf(MIN_SCALE, _scale - 0.08)
		_cool = 25.0
		_up_ok = 0.0
		_t = 0.0
		vp.scaling_3d_scale = _scale
		_level_changes += 1
		_note_change(now)
	elif _avg < target * 0.85 and _scale < ceiling and _cool <= 0.0:
		_up_ok += 1.0
		if _up_ok >= 10.0:
			_scale = minf(ceiling, _scale + 0.08)
			_up_ok = 0.0
			vp.scaling_3d_scale = _scale
			_level_changes += 1
			_note_change(now)
		_t = 0.0
	else:
		_up_ok = 0.0
		_t = 0.0


## More than three scale changes in a minute means the scene sits on the boundary: stop adjusting for a while.
func _note_change(now: float) -> void:
	GameLog.event("RESIZE", "render scale now %.2f at level time %.0fs (automatic, avg frame %.1f ms)" % [_scale, _level_t, _avg])
	_changes.append(now)
	_changes = _changes.filter(func(t): return now - float(t) < 60.0)
	if _changes.size() > 3:
		_hold_until = now + 90.0
		_changes.clear()


## Hidden first-launch benchmark: measure the attract demo at High, then Medium, and keep the best preset that
## holds the frame-rate target. Runs once (the result is saved).
func run_self_check() -> void:
	if bool(Settings.g("benchmarked")) or DisplayServer.get_name() == "headless":
		return
	_bench_running = true
	var old_fps := Engine.max_fps
	var chosen := "low"
	for preset in ["high", "medium"]:
		Settings.apply_preset(preset)
		Engine.max_fps = 0
		get_viewport().scaling_3d_scale = _user_scale()
		await get_tree().create_timer(1.5).timeout   # settle after the change
		var samples: Array = []
		var t_end := Time.get_ticks_msec() + 4500
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			samples.append(Time.get_ticks_usec())
		var times: Array = []
		for i in range(1, samples.size()):
			times.append(float(samples[i] - samples[i - 1]) / 1000.0)
		times.sort()
		var p90: float = times[int(times.size() * 0.9)] if times.size() > 8 else 99.0
		var avg := 0.0
		for v in times:
			avg += float(v)
		avg /= maxf(times.size(), 1.0)
		print("SELFCHECK ", preset, " avg_ms=%.1f p90_ms=%.1f frames=%d" % [avg, p90, times.size()])
		if avg <= 17.0 and p90 <= 21.0:
			chosen = preset
			break
	Settings.apply_preset(chosen)
	Settings.set_value("benchmarked", true)
	Engine.max_fps = old_fps
	Settings.apply()
	_bench_running = false


## Settings > Benchmark: measures the demo race at the current settings for 12 seconds (automatic resolution is
## paused so the result shows the real settings) and reports frame rate, the slowest 1% of frames and draw load.
func run_benchmark() -> void:
	if _bench_running or DisplayServer.get_name() == "headless":
		return
	_bench_running = true
	var vp := get_viewport()
	vp.scaling_3d_scale = _user_scale()
	await get_tree().create_timer(1.0).timeout
	var stamps: Array = []
	var t0 := Time.get_ticks_msec()
	var dur := 12000
	while Time.get_ticks_msec() - t0 < dur:
		await get_tree().process_frame
		stamps.append(Time.get_ticks_usec())
		benchmark_progress.emit(float(Time.get_ticks_msec() - t0) / float(dur))
	var times: Array = []
	for i in range(1, stamps.size()):
		times.append(float(stamps[i] - stamps[i - 1]) / 1000.0)
	times.sort()
	var n := times.size()
	var avg := 0.0
	for v in times:
		avg += float(v)
	avg /= maxf(n, 1.0)
	var low1 := 0.0
	var worst := int(maxf(1.0, n * 0.01))
	for k in worst:
		low1 += float(times[n - 1 - k])
	low1 /= float(worst)
	var res := {
		"avg_fps": 1000.0 / maxf(avg, 0.001),
		"low1_fps": 1000.0 / maxf(low1, 0.001),
		"p95_ms": float(times[int(n * 0.95)]) if n > 10 else 0.0,
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"scale": _user_scale(), "target_ms": _target_ms(), "frames": n,
	}
	_bench_running = false
	benchmark_done.emit(res)
