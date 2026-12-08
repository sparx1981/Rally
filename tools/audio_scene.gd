extends Node
## Scripted engine-audio scenes played through the real Sfx autoload.
##
## Offline (cloud/PC, repeatable, no speakers): the movie writer captures the Master bus to an AVI and ffmpeg extracts the WAV.
##   tools/render_audio.sh out.wav idle+pull+lift gt4 1 0.8 --bark=0.5 --pitch=1.0
## In game (phone/emulator): Settings > Audio > "Record engine test" adds this node with record=true; it records the Master
## bus with AudioEffectRecord and saves user://audio_test_<label>.wav, then emits `finished(path)`.
##
## Scenes (join with +): idle, ramp, pull (launch + full-throttle upshifts + lift-off), lift (lift-offs from high revs).
## Args:  --style=<car style> --engineset=0|1|2 --depth=0..1 --bark=0..1 --pitch=0.7..1.1 --flutter=0..1 --cockpit=0|1 --popset=0|1

signal finished(path: String)

const DURATIONS := {"idle": 8.0, "ramp": 10.0, "pull": 16.0, "lift": 14.0}

var scenes: Array = ["pull"]
var record := false
var label := "test"
var quit_when_done := true
var _idx := 0
var _t := 0.0
var _gear := 1
var _rpm := 900.0
var _thr := 0.0
var _cockpit := false
var _rec: AudioEffectRecord
var _rec_bus := -1
var style := "gt4"


func _arg(prefix: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _ready() -> void:
	if quit_when_done:   # started from the command line: take everything from the arguments
		scenes = _arg("--scene=", "pull").split("+")
		_cockpit = _arg("--cockpit=", "0") == "1"
		Settings.data["engine_set"] = int(_arg("--engineset=", "0"))
		Settings.data["engine_depth"] = float(_arg("--depth=", "0.8"))
		Settings.data["engine_pitch"] = float(_arg("--pitch=", "1.0"))
		Settings.data["engine_bark"] = float(_arg("--bark=", "0.5"))
		Settings.data["lift_flutter"] = float(_arg("--flutter=", "0.6"))
		Settings.data["pop_set"] = int(_arg("--popset=", "0"))
		Settings.data["pop_vol"] = 1.0
		style = _arg("--style=", "gt4")
		label = _arg("--record=", "")
		record = label != ""   # exercises the same in-game recorder path
	Sfx.audio_test = true   # menu music off while a test is running
	if record:
		_rec = AudioEffectRecord.new()
		_rec_bus = AudioServer.get_bus_index("Master")
		AudioServer.add_bus_effect(_rec_bus, _rec)
		_rec.set_recording_active(true)
	_begin_scene()


func total_seconds() -> float:
	var s := 0.0
	for sc in scenes:
		s += float(DURATIONS.get(sc, 10.0))
	return s


func progress() -> float:
	var done := 0.0
	for i in _idx:
		done += float(DURATIONS.get(scenes[i], 10.0))
	return (done + _t) / maxf(total_seconds(), 0.1)


func _begin_scene() -> void:
	_t = 0.0
	_gear = 1
	_rpm = 900.0
	_thr = 0.0
	Sfx.engine_start(style)   # fresh engine per scene


func _process(delta: float) -> void:
	if not Sfx._ready_synth:   # Sfx builds its synthesised sounds in the background; start the clock once they exist
		return
	_t += delta
	match String(scenes[_idx]):
		"idle":
			_rpm = 900.0 + 40.0 * sin(_t * 1.3)
			_thr = 0.0
		"ramp":   # slow sweep idle -> redline -> idle at steady throttle, so only the bank crossfade moves
			var k := _t / float(DURATIONS["ramp"])
			_rpm = lerpf(900.0, 6600.0, sin(clampf(k, 0.0, 1.0) * PI))
			_thr = 0.7 if k < 0.5 else 0.0
		"pull":
			_drive_pull(delta)
		"lift":
			_drive_lift()
	Sfx.set_engine(_rpm, _thr, _cockpit)
	if _t >= float(DURATIONS.get(scenes[_idx], 10.0)):
		_idx += 1
		if _idx < scenes.size():
			_begin_scene()
		else:
			_finish()


func _finish() -> void:
	set_process(false)
	var path := ""
	if _rec != null:
		_rec.set_recording_active(false)
		var wav := _rec.get_recording()
		AudioServer.remove_bus_effect(_rec_bus, AudioServer.get_bus_effect_count(_rec_bus) - 1)
		path = "user://audio_test_%s.wav" % label
		if wav != null:
			wav.save_to_wav(path)
			path = ProjectSettings.globalize_path(path)
	Sfx.engine_stop()
	Sfx.audio_test = false
	finished.emit(path)
	if quit_when_done:
		get_tree().quit()
	else:
		queue_free()


## Standing start, then full throttle through the gears with a shift cut, lift-off at the end.
func _drive_pull(delta: float) -> void:
	if _t < 1.5:
		_thr = 0.0
		_rpm = 950.0
	elif _t < 13.0:
		_thr = 1.0
		_rpm += 1500.0 / (0.6 + 0.35 * _gear) * delta   # rpm/s falls as the gears climb
		if _rpm >= 6500.0 and _gear < 5:
			_gear += 1
			_rpm = 4300.0
			Sfx.engine_shift(true)
	else:
		_thr = 0.0
		_rpm = maxf(1100.0, _rpm - 2400.0 * delta)


## Rev up, hold, lift off, repeat: exercises the coast bank, turbo flutter and anti-lag pops.
func _drive_lift() -> void:
	var cycle := fmod(_t, 4.5)
	if cycle < 2.2:
		_thr = 1.0
		_rpm = lerpf(2500.0, 6400.0, cycle / 2.2)
	else:
		_thr = 0.0
		_rpm = lerpf(6400.0, 2600.0, (cycle - 2.2) / 2.3)
