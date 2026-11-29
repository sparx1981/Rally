extends Node
## A rolling log of the level being played, for bug reports. It starts afresh each time a level loads, keeps the
## newest lines, and is saved to disk every couple of seconds. If the app dies, the saved log of that level is still
## there on the next launch (flagged as an unexpected ending). Settings > Debug log shows it and copies it.

const MAX_LINES := 700
const SAVE_PATH := "user://last_level.log"
const STATE_PATH := "user://log_state.cfg"
const VERSION := "debug-build"

var active := false
var prev_unclean := false     # the previous run ended while a level was in progress
var crash_text := ""         # the log of the last run that ended unexpectedly, kept until the next one does
var prev_text := ""           # the log saved by the previous run (only kept when it ended unexpectedly)
var _header: Array[String] = []
var _lines: Array[String] = []
var _t0 := 0
var _flush_in := 2.0
var _dirty := false
var _last_hitch := -10.0
var _hitches := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Whatever the last run saved is kept for the Debug log screen, whether or not it ended cleanly: a crash can look like
	# a normal pause to the app, so the saved file is the only reliable witness.
	if FileAccess.file_exists(SAVE_PATH):
		prev_text = FileAccess.get_file_as_string(SAVE_PATH)
	var cfg := ConfigFile.new()
	if cfg.load(STATE_PATH) == OK and not bool(cfg.get_value("log", "clean", true)):
		prev_unclean = true
	elif prev_text != "" and not prev_text.contains("] END "):
		prev_unclean = true   # the level never logged its end
	if prev_unclean and prev_text != "":
		var cf := FileAccess.open("user://crash_log.txt", FileAccess.WRITE)
		if cf != null:
			cf.store_string(prev_text)
			cf.close()
	if FileAccess.file_exists("user://crash_log.txt"):
		crash_text = FileAccess.get_file_as_string("user://crash_log.txt")


func _set_clean(clean: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("log", "clean", clean)
	cfg.save(STATE_PATH)


## Called when a playable level (not the title backdrop) has loaded.
func begin_level(title: String, info: Dictionary) -> void:
	_lines.clear()
	_header.clear()
	_hitches = 0
	_t0 = Time.get_ticks_msec()
	active = true
	var build_id := FileAccess.get_file_as_string("res://build_id.txt").strip_edges() if FileAccess.file_exists("res://build_id.txt") else "unknown"
	_header.append("PAPER RALLY LEVEL LOG  %s  build=%s" % [Time.get_datetime_string_from_system(), build_id])
	_header.append("LEVEL  %s" % title)
	for k in info.keys():
		_header.append("  %s = %s" % [k, str(info[k])])
	_header.append("DEVICE  %s  %s %s  %s  %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(), RenderingServer.get_video_adapter_name(), Engine.get_version_info().get("string", "")])
	_header.append("SCREEN  %s  %.0f Hz  fx_level=%d  fps_cap=%s  render_scale=%s  dyn_res=%s  shadows=%s  msaa=%s  glass_fx=%s  time_moves=%s  season=%s" % [str(DisplayServer.window_get_size()), DisplayServer.screen_get_refresh_rate(), Settings.fx_level(), str(Settings.g("fps")), str(Settings.g("render_scale")), str(Settings.g("dynamic_res")), str(Settings.g("shadows")), str(Settings.g("msaa")), str(Settings.g("glass_fx")), str(Settings.g("time_moves")), str(Settings.g("season"))])
	if prev_unclean:
		_header.append("NOTE  the previous run ended unexpectedly (see Debug log > last session)")
	_set_clean(false)
	_dirty = true
	_flush()


## One line of what happened. tag is a short word (SAMPLE, EVENT, RESET, STUCK, IMPACT, HITCH ...).
func event(tag: String, msg: String) -> void:
	if not active:
		return
	var t := float(Time.get_ticks_msec() - _t0) / 1000.0
	_lines.append("[%7.1f] %-7s %s" % [t, tag, msg])
	if _lines.size() > MAX_LINES:
		_lines.remove_at(0)
	_dirty = true
	if tag in ["RESET", "STUCK", "IMPACT", "ERROR", "DONE"]:
		_flush()


func end_level(reason: String) -> void:
	if not active:
		return
	event("END", reason)
	_flush()
	active = false
	_set_clean(true)


func _notification(what: int) -> void:
	# Going to the background is not a crash: mark the run clean, and dirty again when the player comes back.
	if what == NOTIFICATION_APPLICATION_PAUSED:
		# Not marked clean: Android also sends this as an app is dying.
		if active:
			event("APP", "paused")
			_flush()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if active:
			event("APP", "closed by the player")
			_flush()
		_set_clean(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED and active:
		event("APP", "resumed")


func _process(delta: float) -> void:
	if not active:
		return
	# A frame that took a long time is exactly what a "stutter" report is about.
	if delta > 0.09 and not get_tree().paused:
		_hitches += 1
		var now := float(Time.get_ticks_msec() - _t0) / 1000.0
		if now - _last_hitch > 0.5:
			event("HITCH", "frame took %d ms (hitch #%d)" % [int(delta * 1000.0), _hitches])
		_last_hitch = now
	_flush_in -= delta
	if _flush_in <= 0.0:
		_flush_in = 1.0
		if _dirty:
			_flush()


func _flush() -> void:
	_dirty = false
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(text())
		f.close()


func line_count() -> int:
	return _lines.size()


## The header plus the newest lines (all of them by default).
func text(max_lines := MAX_LINES) -> String:
	if not active and _lines.is_empty() and prev_text != "":
		return prev_text
	var out: Array[String] = []
	out.append_array(_header)
	var from := maxi(0, _lines.size() - max_lines)
	if from > 0:
		out.append("... %d older lines left out ..." % from)
	out.append_array(_lines.slice(from))
	return "\n".join(out)


## A short version for pasting into a chat: the header, then only the newest lines (the end of a log is what matters
## after a crash). Long logs got cut off when pasted, which hid the last seconds.
static func compact(full: String, tail_lines := 45, max_chars := 15000) -> String:
	var lines := full.split("\n")
	var head: Array[String] = []
	var body: Array[String] = []
	for l in lines:
		if body.is_empty() and not l.begins_with("["):
			head.append(l)
		else:
			body.append(l)
	var from := maxi(0, body.size() - tail_lines)
	var out: Array[String] = []
	out.append_array(head)
	if from > 0:
		out.append("... %d older lines left out (full log kept on the phone) ..." % from)
	out.append_array(body.slice(from))
	var txt := "\n".join(out)
	if txt.length() > max_chars:
		txt = txt.substr(txt.length() - max_chars)
	return txt
