class_name PerfGovernor
extends Node
## Keeps the frame rate steady without the player touching settings:
##  * Frame-pacing guard: a 90/120 fps cap that cannot be held drops to an even 60 fps for a while.
##  * First-launch self-check: a short hidden benchmark behind the title screen picks Low, Medium or High (Low or Medium on Android).
## There used to be automatic resolution here (resizing the 3D render while playing). The test logs showed the game dying
## 4 times in 4 heavy dusk-rain cockpit runs with it on and 0 times in 16 with it off, so it was removed for stability.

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


## How many times the pace guard has dropped the cap to 60 this run (the automatic tests report it).
var pace_drops := 0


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


## The render scale the player chose.
func _user_scale() -> float:
	return clampf(float(Settings.g("render_scale")), Settings.MIN_RENDER_SCALE, 1.0)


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
			pace_drops += 1
			Engine.max_fps = 60
		_pace_n = 0
		_pace_bad = 0
		_pace_t = 0.0


func _process(delta: float) -> void:
	if not _bench_running and DisplayServer.get_name() != "headless" and not get_tree().paused:
		_pace_guard(delta)


## Hidden first-launch benchmark: measure the attract demo at High, then Medium, and keep the best preset that
## holds the frame-rate target. Runs once (the result is saved).
## `still_idle` answers false once the player has left the title screen: loading a stage would spoil the measurement and a
## preset picked in Settings must win, so the check gives up and tries again next launch.
func run_self_check(still_idle: Callable) -> void:
	if bool(Settings.g("benchmarked")) or DisplayServer.get_name() == "headless":
		return
	if str(Settings.g("preset")) != "medium":
		Settings.set_value("benchmarked", true)   # not the shipped preset any more: the player has chosen
		return
	_bench_running = true
	var old_fps := Engine.max_fps
	var chosen := "low"
	# Android never tries High here: it crashed the Adreno shader compiler on a test phone. A phone or tablet that
	# cannot hold the target at Medium starts on Low.
	var presets: Array = ["medium"] if OS.has_feature("android") else ["high", "medium"]
	for preset: String in presets:
		Settings.apply_preset(preset)
		Engine.max_fps = 0
		get_viewport().scaling_3d_scale = _user_scale()
		await get_tree().create_timer(1.5).timeout   # settle after the change
		var samples: Array = []
		var t_end := Time.get_ticks_msec() + 4500
		while Time.get_ticks_msec() < t_end:
			await get_tree().process_frame
			if not still_idle.call():
				_abandon_self_check(preset)
				return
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


func _abandon_self_check(testing: String) -> void:
	if str(Settings.g("preset")) == testing:
		Settings.apply_preset("medium")   # untouched by the player: back to the shipped preset
	else:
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
