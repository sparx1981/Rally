extends Node
## A rolling log of the level being played, for bug reports. It starts afresh each time a level loads, keeps the
## newest lines, and each line is added to the saved file as it happens. If the app dies, the saved log of that level is still
## there on the next launch (flagged as an unexpected ending). Settings > Debug log shows it and copies it.

const MAX_LINES := 700
const SAVE_PATH := "user://last_level.log"
const STATE_PATH := "user://log_state.cfg"
const VERSION := "debug-build"
const SESSION_PATH := "user://session_log.txt"       # every level and test of this and recent launches, appended as it happens
const SESSION_OLD_PATH := "user://session_log_old.txt"
const SESSION_MAX := 3000000

var active := false
var prev_unclean := false     # the previous run ended while a level was in progress
var crash_text := ""         # the log of the last run that ended unexpectedly, kept until the next one does
var prev_text := ""           # the log saved by the previous run (only kept when it ended unexpectedly)
var _header: Array[String] = []
var _lines: Array[String] = []
var _t0 := 0
var _file: FileAccess         # SAVE_PATH, open while a level is in progress
var _zones := PackedInt32Array()   # the heat sensors this phone lets the app read (most allow none)
var _zones_known := false
var _last_hitch := -10.0
var _hitches := 0
var _sess: FileAccess
var _focus_lost_at := 0
var _noted_unclean := false
var counts := {}              # how many lines of each tag this level


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_open_session()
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
	# Lower render resolution once crashed or blacked out a test phone: if the last run died below 100%, start at 100%.
	if prev_unclean and float(Settings.g("render_scale")) < 1.0:
		var was := float(Settings.g("render_scale"))
		Settings.set_value("render_scale", 1.0)
		note("SCALE", "last run ended unexpectedly at %d%% resolution scale: put back to 100%%" % roundi(was * 100.0))


func _set_clean(clean: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("log", "clean", clean)
	cfg.save(STATE_PATH)


## Called when a playable level (not the title backdrop) has loaded.
func begin_level(title: String, info: Dictionary) -> void:
	_lines.clear()
	_header.clear()
	counts = {}
	_hitches = 0
	_last_hitch = -10.0
	_t0 = Time.get_ticks_msec()
	active = true
	var build_id := FileAccess.get_file_as_string("res://build_id.txt").strip_edges() if FileAccess.file_exists("res://build_id.txt") else "unknown"
	_header.append("PAPER RALLY LEVEL LOG  %s  version=%s  build=%s" % [Time.get_datetime_string_from_system(), ProjectSettings.get_setting("application/config/version", "?"), build_id])
	_header.append("LEVEL  %s" % title)
	for k in info.keys():
		_header.append("  %s = %s" % [k, str(info[k])])
	_header.append("DEVICE  %s  %s %s  %s  %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(), RenderingServer.get_video_adapter_name(), Engine.get_version_info().get("string", "")])
	_header.append("SCREEN  %s  %.0f Hz  fx_level=%d  fps_cap=%s  render_scale=%s  shadows=%s  msaa=%s  glass_fx=%s  glass_bend=%s  time_moves=%s  season=%s" % [str(DisplayServer.window_get_size()), DisplayServer.screen_get_refresh_rate(), Settings.fx_level(), str(Settings.g("fps")), str(Settings.g("render_scale")), str(Settings.g("shadows")), str(Settings.g("msaa")), str(Settings.g("glass_fx")), str(Settings.g("glass_bend")), str(Settings.g("time_moves")), str(Settings.g("season"))])
	if prev_unclean and not _noted_unclean:
		_noted_unclean = true
		_header.append("NOTE  the previous app run ended unexpectedly (this is the first level since the app restarted)")
	if _sess != null:
		_sess.store_line("")
		for h in _header:
			_sess.store_line(h)
		_sess.flush()
	_file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if _file != null:
		for h in _header:
			_file.store_line(h)
		_file.flush()
	_set_clean(false)


## One line of what happened. tag is a short word (SAMPLE, EVENT, RESET, STUCK, IMPACT, HITCH ...).
func event(tag: String, msg: String) -> void:
	if not active:
		return
	var t := float(Time.get_ticks_msec() - _t0) / 1000.0
	counts[tag] = int(counts.get(tag, 0)) + 1
	var line := "[%7.1f] %-7s %s" % [t, tag, msg]
	_lines.append(line)
	if _lines.size() > MAX_LINES:
		_lines.remove_at(0)
	# Only the new line is written, and at once: it survives a crash, and nothing is written again and again as the log grows.
	if _file != null:
		_file.store_line(line)
		_file.flush()
	if _sess != null:
		_sess.store_line("%s %s" % [Time.get_time_string_from_system(), line])
		_sess.flush()


func end_level(reason: String) -> void:
	if not active:
		return
	event("END", reason)
	_file = null   # closes it
	active = false
	_set_clean(true)


func _notification(what: int) -> void:
	# Going to the background is not a crash: mark the run clean, and dirty again when the player comes back.
	if what == NOTIFICATION_APPLICATION_PAUSED:
		# Not marked clean: Android also sends this as an app is dying.
		note("APP", "PAUSED (app went to the background)  %s" % power_text())
		if active:
			event("APP", "paused")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focus_lost_at = Time.get_ticks_msec()
		note("APP", "focus lost")
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		note("APP", "focus regained after %.1f s" % (float(Time.get_ticks_msec() - _focus_lost_at) / 1000.0))
	elif what == NOTIFICATION_OS_MEMORY_WARNING:
		note("MEMORY", "the system warned that memory is low  static=%dMB" % int(OS.get_static_memory_usage() / 1048576))
		if active:
			event("MEMORY", "system low-memory warning")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if active:
			event("APP", "closed by the player")
		_set_clean(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		note("APP", "RESUMED  %s" % power_text())
		if active:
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


# --- one big session log ---------------------------------------------------------------------------------------------
## Everything that happens (levels, tests, app going to the background, memory warnings, settings) is appended to one file
## line by line, so a crash leaves it complete up to the last line. Export writes it out as a text file.

func _open_session() -> void:
	if FileAccess.file_exists(SESSION_PATH):
		var sz := FileAccess.open(SESSION_PATH, FileAccess.READ)
		var big := sz != null and sz.get_length() > SESSION_MAX
		if sz != null:
			sz.close()
		if big:
			DirAccess.rename_absolute(ProjectSettings.globalize_path(SESSION_PATH), ProjectSettings.globalize_path(SESSION_OLD_PATH))
	_sess = FileAccess.open(SESSION_PATH, FileAccess.READ_WRITE) if FileAccess.file_exists(SESSION_PATH) else FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if _sess == null:
		return
	_sess.seek_end()
	var build_id := FileAccess.get_file_as_string("res://build_id.txt").strip_edges() if FileAccess.file_exists("res://build_id.txt") else "unknown"
	note("APP", "=== launch  version=%s  build=%s  %s %s  %s  %s  prev_run_unclean=%s" % [ProjectSettings.get_setting("application/config/version", "?"), build_id, OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name(), Engine.get_version_info().get("string", ""), str(prev_unclean)])
	note("SETTINGS", JSON.stringify(Settings.data))
	note("DISPLAY", "window=%s refresh=%.0fHz screen=%s dpi=%d locale=%s cores=%d" % [str(DisplayServer.window_get_size()), DisplayServer.screen_get_refresh_rate(), str(DisplayServer.screen_get_size()), DisplayServer.screen_get_dpi(), OS.get_locale(), OS.get_processor_count()])
	note("POWER", power_text())


## A line in the session log that is not tied to a level.
func note(tag: String, msg: String) -> void:
	if _sess == null:
		return
	_sess.store_line("%s %-8s %s" % [Time.get_time_string_from_system(), tag, msg])
	_sess.flush()


func power_text() -> String:
	# Battery and heat, read from the system files when the phone lets the app see them (many do not).
	var out := "static_mem=%dMB" % int(OS.get_static_memory_usage() / 1048576)
	# The whole process as Android sees it (graphics memory included), and how much memory the phone has left.
	var rss := _proc_kb("/proc/self/status", "VmRSS:")
	if rss > 0:
		out += " rss=%dMB" % (rss / 1024)
	var swap := _proc_kb("/proc/self/status", "VmSwap:")
	if swap > 0:
		out += " swap=%dMB" % (swap / 1024)
	var avail := _proc_kb("/proc/meminfo", "MemAvailable:")
	if avail > 0:
		out += " sys_free=%dMB" % (avail / 1024)
	var cap := _read_num("/sys/class/power_supply/battery/capacity")
	if cap != "":
		out += " battery=%s%%" % cap
	var bt := _read_num("/sys/class/power_supply/battery/temp")
	if bt != "":
		out += " batt_temp=%.1fC" % (float(bt) / 10.0)
	var st := _read_text("/sys/class/power_supply/battery/status")
	if st != "":
		out += " " + st
	if not _zones_known:
		_zones_known = true
		for z in range(0, 40):
			if _read_num("/sys/class/thermal/thermal_zone%d/temp" % z) != "":
				_zones.append(z)
	var hot := 0.0
	for z in _zones:
		var v := float(_read_num("/sys/class/thermal/thermal_zone%d/temp" % z))
		hot = maxf(hot, v / 1000.0 if v > 200.0 else v)
	if not _zones.is_empty():
		out += " hottest_zone=%.1fC(%d zones)" % [hot, _zones.size()]
	return out


func _proc_kb(path: String, key: String) -> int:
	var t := _read_text(path)
	if t == "":
		return 0
	for l in t.split("\n"):
		if l.begins_with(key):
			return int(l.substr(key.length()).strip_edges().split(" ")[0])
	return 0


## How many nodes exist outside the scene tree (leaked or waiting). This Godot version cannot say which ones.
func orphan_summary(_top := 8) -> String:
	if OS.has_environment("ORPHAN_DEBUG"):
		Node.print_orphan_nodes()
	return "%d orphan nodes, %d nodes in tree" % [int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))]


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text().strip_edges() if f != null else ""


func _read_num(path: String) -> String:
	var t := _read_text(path)
	return t if t.is_valid_int() or t.is_valid_float() else ""


## Everything worth sending in one text: the session log, the last crash and the last automatic-test report.
func export_all() -> String:
	var out: Array[String] = []
	out.append("PAPER RALLY FULL LOG EXPORT  %s" % Time.get_datetime_string_from_system())
	out.append("Sections: SESSION LOG (newest at the bottom), LAST LEVEL LOG, LAST CRASH LOG, AUTOMATIC TEST REPORT")
	out.append("")
	out.append("##### SESSION LOG #####")
	if FileAccess.file_exists(SESSION_OLD_PATH):
		out.append("(older launches are in the part below; this file rolls over at 3 MB)")
		out.append(FileAccess.get_file_as_string(SESSION_OLD_PATH))
	if FileAccess.file_exists(SESSION_PATH):
		out.append(FileAccess.get_file_as_string(SESSION_PATH))
	out.append("")
	out.append("##### LAST LEVEL LOG (full, as saved) #####")
	out.append(text())
	if crash_text != "":
		out.append("")
		out.append("##### LAST CRASH LOG #####")
		out.append(crash_text)
	if FileAccess.file_exists("user://autotest_report.txt"):
		out.append("")
		out.append("##### AUTOMATIC TEST REPORT #####")
		out.append(FileAccess.get_file_as_string("user://autotest_report.txt"))
	out.append("")
	out.append("##### ENGINE LOG (what the graphics driver and the engine reported) #####")
	out.append_array(engine_log_lines())
	return "\n".join(out)


## The engine's own log files (shader and graphics errors, driver messages): the errors of this run, and the end of the run
## before it, which is where a crash or a black screen would leave its last words.
func engine_log_lines() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open("user://logs")
	if dir == null:
		out.append("(no engine log: file logging is off or unreadable)")
		return out
	var names: Array = []
	for f in dir.get_files():
		if str(f).ends_with(".log"):
			names.append(str(f))
	names.sort()
	if names.is_empty():
		out.append("(no engine log files)")
		return out
	var current: String = "godot.log" if names.has("godot.log") else str(names[-1])
	var older: Array = names.filter(func(n): return n != current)
	if not older.is_empty():
		var prev_lines := FileAccess.get_file_as_string("user://logs/" + str(older[-1])).split("\n")
		out.append("--- end of the previous run (%s, last 120 lines) ---" % str(older[-1]))
		out.append_array(Array(prev_lines.slice(maxi(0, prev_lines.size() - 120))))
	var cur_lines := FileAccess.get_file_as_string("user://logs/" + current).split("\n")
	out.append("--- this run (%s): errors, warnings and driver lines (%d lines in all) ---" % [current, cur_lines.size()])
	var shown := 0
	for l in cur_lines:
		var u := str(l).to_upper()
		if "ERROR" in u or "WARNING" in u or "SHADER" in u or "GLES" in u or "VULKAN" in u or "EGL" in u or "ADRENO" in u or "SCRIPT" in u:
			out.append(str(l).left(300))
			shown += 1
			if shown >= 300:
				out.append("(more lines left out)")
				break
	return out


## Writes the export where the player can find it. Returns the path used, or "" if nothing could be written.
func export_to_file() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var name := "PaperRally_log_%s.txt" % stamp
	var body := export_all()
	var candidates: Array[String] = []
	var dl := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if dl != "":
		candidates.append(dl.path_join(name))
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs != "":
		candidates.append(docs.path_join(name))
	candidates.append(OS.get_user_data_dir().path_join(name))
	for path in candidates:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(body)
			f.close()
			note("EXPORT", "wrote %s (%d KB)" % [path, body.length() / 1024])
			return path
	return ""
