class_name AutoTest
extends RefCounted
## Automatic test suite: the data side. A list of scenarios (stage, camera, light, weather) that main.gd plays in turn with
## the autopilot driving, measuring frame times and memory. Progress is saved after every step, so if the game crashes the
## next launch records which scenario died, saves the log that led up to it and carries on with the next one.

const STATE_PATH := "user://autotest.json"
const REPORT_PATH := "user://autotest_report.txt"

# stage: index into Catalog.stages(); cam: 0 chase, 1 low, 2 far, 3 bonnet, 4 cockpit; tod: -1 stage default;
# wx: -1 stage weather, 0..2 override; moves: time-of-day journey; secs: seconds of driving.
const FULL := [
	{"label": "Meadow Run, chase", "stage": 0, "cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 25},
	{"label": "Meadow Run, cockpit, time moves", "stage": 0, "cam": 4, "tod": -1, "wx": -1, "moves": true, "secs": 30},
	{"label": "Meadow Run, cockpit, time moves, windscreen fx OFF", "stage": 0, "cam": 4, "tod": -1, "wx": -1, "moves": true, "secs": 30, "glass": false},
	{"label": "Sandstone Canyon, yardang, low", "stage": 6, "cam": 1, "tod": -1, "wx": -1, "moves": false, "secs": 25},
	{"label": "Pinewood, rain, covered bridge", "stage": 17, "cam": 4, "tod": -1, "wx": 1, "moves": false, "secs": 40, "at": 6000.0},
	{"label": "Snow stage, chase", "stage": 24, "cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 25},
	{"label": "Snow stage, night, bonnet", "stage": 26, "cam": 3, "tod": 2, "wx": -1, "moves": false, "secs": 25},
	{"label": "Slate Gorge bridges", "stage": 40, "cam": 2, "tod": -1, "wx": -1, "moves": false, "secs": 30},
	{"label": "Sandstone Eight (rallycross)", "stage": 44, "cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "mode": 2},
	{"label": "Timberline Crest, tyre chicane", "stage": 46, "cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "at": 120.0},
	{"label": "Breton Dustbowl", "stage": 48, "cam": 4, "tod": -1, "wx": -1, "moves": false, "secs": 30},
	{"label": "Baltic Concrete, tyre chicane", "stage": 53, "cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "at": 120.0},
	{"label": "Harbour coast, dusk, time moves", "stage": 20, "cam": 0, "tod": -1, "wx": -1, "moves": true, "secs": 35},
]

const QUICK := [0, 4, 8, 9]   # indices into FULL
const SOAK := [1, 2, 6, 10]    # longer cockpit/night/dust cases


static func suite(name: String) -> Array:
	var out: Array = []
	var n := Catalog.stages().size()
	var pick: Array = range(FULL.size())
	if name == "quick":
		pick = QUICK
	for i in pick:
		var sc: Dictionary = (FULL[i] as Dictionary).duplicate()
		sc["stage"] = mini(int(sc["stage"]), n - 1)
		if name == "soak":
			sc["secs"] = 120
		out.append(sc)
	if name == "soak":
		out = SOAK.map(func(i): return _soak(int(i), n))
	return out


static func _soak(i: int, n: int) -> Dictionary:
	var sc: Dictionary = (FULL[i] as Dictionary).duplicate()
	sc["stage"] = mini(int(sc["stage"]), n - 1)
	sc["secs"] = 180
	return sc


static func load_state() -> Dictionary:
	if not FileAccess.file_exists(STATE_PATH):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATE_PATH))
	return d if d is Dictionary else {}


static func save_state(st: Dictionary) -> void:
	var f := FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(st))
		f.close()


static func clear_state() -> void:
	if FileAccess.file_exists(STATE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STATE_PATH))


## Called at start-up: if a test was running when the game last ended without a clean exit, that scenario is a crash.
static func note_crash_if_any(st: Dictionary, prev_unclean: bool, prev_text: String) -> bool:
	if st.is_empty() or not bool(st.get("active", false)) or not bool(st.get("in_scenario", false)):
		return false
	var idx := int(st.get("idx", 0))
	var results: Array = st.get("results", [])
	var tail := prev_text.split("\n")
	var keep := tail.slice(maxi(0, tail.size() - 30))
	var path := "user://autotest_crash_%d.log" % idx
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(prev_text)
		f.close()
	var sc: Dictionary = (st["list"] as Array)[idx]
	results.append({"label": sc["label"], "stage": sc["stage"], "result": "CRASH" if prev_unclean else "EXIT", "tail": "\n".join(keep), "log": path})
	st["results"] = results
	st["idx"] = idx + 1
	st["in_scenario"] = false
	return true


static func percentile(sorted_ms: Array, p: float) -> float:
	if sorted_ms.is_empty():
		return 0.0
	return float(sorted_ms[clampi(int(float(sorted_ms.size() - 1) * p), 0, sorted_ms.size() - 1)])


static func format_report(st: Dictionary) -> String:
	var lines: Array = []
	lines.append("AUTOTEST  suite=%s  build=%s  %s %s  %s" % [st.get("suite", "?"), st.get("build", "?"), OS.get_model_name(), OS.get_name(), Time.get_datetime_string_from_system()])
	lines.append("settings: preset=%s render_scale=%s fps_cap=%s" % [str(st.get("preset", "?")), str(st.get("render_scale", "?")), str(st.get("fps", "?"))])
	var results: Array = st.get("results", [])
	var bad := 0
	for r: Dictionary in results:
		if str(r["result"]) == "OK":
			lines.append("OK     %-36s fps avg %3d  1%%low %3d  worst %4d ms  hitches %2d  mem %3d->%3d MB  vram %3d MB  draws %4d  s=%d" % [
				r["label"], int(r["fps"]), int(r["low1"]), int(r["worst"]), int(r["hitches"]), int(r["mem0"]), int(r["mem1"]), int(r["vram"]), int(r["draws"]), int(r["s"])])
			if float(r["mem1"]) - float(r["mem0"]) > 60.0:
				lines.append("       ! memory grew %d MB during this run" % int(float(r["mem1"]) - float(r["mem0"])))
			if bool(r.get("stuck", false)):
				lines.append("       ! the autopilot stopped making progress (stuck?)")
		else:
			bad += 1
			lines.append("%-6s %s (stage %d)" % [r["result"], r["label"], int(r["stage"])])
			if r.has("tail"):
				lines.append("       last log lines (full log in %s):" % str(r.get("log", "")))
				for l in str(r["tail"]).split("\n"):
					lines.append("         " + l)
	var total := (st.get("list", []) as Array).size()
	lines.append("%d of %d scenarios done, %d problem%s." % [results.size(), total, bad, "" if bad == 1 else "s"])
	return "\n".join(lines)
