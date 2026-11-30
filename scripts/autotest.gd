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
	{"label": "Meadow Run, weather turns to rain", "stage": 0, "cam": 4, "tod": -1, "wx": 0, "moves": false, "secs": 60, "turn": true},
	{"label": "Harbour coast, dusk, time moves", "stage": 20, "cam": 0, "tod": -1, "wx": -1, "moves": true, "secs": 35},
]

const QUICK := [0, 4, 8, 9]   # indices into FULL
const SOAK := [1, 2, 6, 10]    # longer cockpit/night/dust cases


## A varied list: every stage, car, weather, time of day and camera comes round in a different mix, some runs with rivals,
## some with forced knocks against walls and hazards. Each stage appears at most once until every stage has been used.
static func variety(count: int) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	var stages: Array = range(Catalog.stages().size())
	var cars: Array = range(Catalog.cars().size())
	var tods: Array = [-1, 0, 1, 2, 3]       # stage default, day, dusk, night, dawn (the game's lighting modes)
	var wxs: Array = [-1, 0, 1, 2]
	var s_i := stages.size()
	var c_i := cars.size()
	for k in count:
		if k % s_i == 0:
			_shuffle(stages, rng)
		if k % c_i == 0:
			_shuffle(cars, rng)
		var sd: Dictionary = Catalog.stages()[int(stages[k % s_i])]
		var rx: bool = sd.has("rx")
		var sc := {
			"stage": int(stages[k % s_i]), "car": int(cars[k % c_i]),
			"cam": (k * 2 + 1) % 5, "tod": int(tods[(k * 3 + 1) % tods.size()]), "wx": int(wxs[(k + k / 4) % wxs.size()]),
			"moves": k % 4 == 3, "secs": 45, "glass": true,
			"mode": 2 if (rx or k % 3 == 0) else 0, "opp": 3 if (rx or k % 3 == 0) else 0,
			"bump": 9 if k % 2 == 0 else 0, "hazard": k % 3 == 1, "turn": k % 5 == 2,
		}
		if rx:
			sc["wx"] = int(wxs[k % 3 + 1]) if k % 2 == 0 else -1
		var cn: String = str(Catalog.cars()[int(sc["car"])].get("name", "?"))
		sc["label"] = "#%d %s | %s | %s %s | cam %d%s%s%s%s" % [k + 1, str(sd.get("name", "?")) + " " + str(sd.get("variant_name", "")), cn,
			["stage wx", "dry", "rain", "snow"][int(sc["wx"]) + 1], ["stage light", "day", "dusk", "night", "dawn"][tods.find(int(sc["tod"]))], int(sc["cam"]),
			" +rivals" if int(sc["opp"]) > 0 else "", " +knocks" if int(sc["bump"]) > 0 else "", " +hazard" if bool(sc["hazard"]) else "", " +weather turns" if bool(sc.get("turn", false)) else ""]
		out.append(sc)
	return out


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


## Crash hunt: the combination that died in the variety run (a very long stage, at night, cockpit view, with knocks), repeated
## and then varied one thing at a time, so the log shows which setting makes the difference.
static func hunt() -> Array:
	var n := Catalog.stages().size()
	var base := {"cam": 4, "tod": 2, "wx": -1, "moves": false, "secs": 60, "glass": true, "mode": 0, "opp": 0, "bump": 9, "hazard": false, "car": 11}
	var out: Array = []
	var variants := [
		["baseline", {}],
		["baseline again", {}],
		["no knocks", {"bump": 0}],
		["windscreen fx off", {"glass": false}],
		["shadows off", {"set": {"shadows": 0}}],
		["MSAA off", {"set": {"msaa": 0}}],
		["render scale 0.7", {"set": {"render_scale": 0.7}}],
		["chase camera", {"cam": 0}],
		["day instead of night", {"tod": 0}],
	]
	for stage_i in [35, 19]:
		for v in variants:
			var sc: Dictionary = base.duplicate(true)
			sc["stage"] = mini(stage_i, n - 1)
			for k in (v[1] as Dictionary):
				sc[k] = (v[1] as Dictionary)[k]
			sc["label"] = "HUNT %s | %s" % [str(Catalog.stages()[int(sc["stage"])].get("name", "?")) + " " + str(Catalog.stages()[int(sc["stage"])].get("variant_name", "")), v[0]]
			out.append(sc)
	return out


## Second hunt, after screens went black with orange lines (the look of the snow-track depth map) on two runs.
static func hunt2() -> Array:
	var n := Catalog.stages().size()
	var out: Array = []
	var cases := [
		["Bauxite snow night cockpit +rivals +knocks", 50, {"cam": 4, "tod": 2, "wx": -1, "mode": 2, "opp": 3, "bump": 9}],
		["Bauxite snow night, snow depth map OFF", 50, {"cam": 4, "tod": 2, "wx": -1, "mode": 2, "opp": 3, "bump": 9, "set": {"snow_depth": false}}],
		["Frozen Lakes snow night cockpit", 24, {"cam": 4, "tod": 2, "wx": -1, "bump": 9}],
		["Frozen Lakes snow night, snow depth map OFF", 24, {"cam": 4, "tod": 2, "wx": -1, "bump": 9, "set": {"snow_depth": false}}],
		["Coastal Cliffs rain dawn moves +hazard", 36, {"cam": 3, "tod": 3, "wx": 1, "moves": true, "hazard": true, "bump": 0}],
		["Coastal Cliffs rain dawn moves, windscreen fx off", 36, {"cam": 3, "tod": 3, "wx": 1, "moves": true, "hazard": true, "bump": 0, "glass": false}],
		["Coastal Cliffs rain dawn, time fixed", 36, {"cam": 3, "tod": 3, "wx": 1, "moves": false, "hazard": true, "bump": 0}],
	]
	for round_i in 3:
		for c in cases:
			var sc := {"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 60, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false, "car": 11}
			for k in (c[2] as Dictionary):
				sc[k] = (c[2] as Dictionary)[k]
			sc["stage"] = mini(int(c[1]), n - 1)
			sc["label"] = "HUNT2 r%d %s" % [round_i + 1, str(c[0])]
			out.append(sc)
	return out


## Third hunt: every crash and glitch so far happened in the heaviest scenes, where automatic resolution is changing the 3D
## render size (and the render targets with it). The same scenes with automatic resolution on and off, in alternating order,
## and the ON runs are made to change the render size on a fixed schedule so the suspect code really runs. The report ends
## with a verdict comparing crashes, black screens and other problems for ON against OFF.
static func hunt3() -> Array:
	var n := Catalog.stages().size()
	var out: Array = []
	var cases := [
		["Alpine Pass Sprint snow night cockpit", 24, {"cam": 4, "tod": 2, "wx": -1, "bump": 9}],
		["Twilight Taiga Marathon night cockpit", 35, {"cam": 4, "tod": 2, "wx": -1, "bump": 9}],
		["dusk rain cockpit", 17, {"cam": 4, "tod": 1, "wx": 1, "bump": 0}],
		["rallycross lap with rivals", 51, {"cam": 0, "tod": -1, "wx": -1, "mode": 2, "opp": 3, "bump": 9}],
	]
	for round_i in 4:
		for c in cases:
			for dyn in ([true, false] if round_i % 2 == 0 else [false, true]):
				var sc := {"cam": 4, "tod": 2, "wx": -1, "moves": false, "secs": 45, "glass": true, "mode": 0, "opp": 0, "bump": 9, "hazard": false, "car": 11,
					"set": {"dynamic_res": dyn}, "force_resize": dyn, "stage": mini(int(c[1]), n - 1)}
				for k in (c[2] as Dictionary):
					sc[k] = (c[2] as Dictionary)[k]
				sc["label"] = "RES r%d %s | automatic resolution %s" % [round_i + 1, str(c[0]), "ON" if dyn else "OFF"]
				out.append(sc)
	return out


## For any list of runs where automatic resolution was switched on in some and off in others: how each group fared, and a
## plain-language verdict. A crash counts as a game that died, was closed or was sent to the background mid-run.
static func resolution_verdict(results: Array, list: Array) -> Array:
	var tally := {true: {"runs": 0, "dead": 0, "flag": 0, "black": 0, "resizes": 0}, false: {"runs": 0, "dead": 0, "flag": 0, "black": 0, "resizes": 0}}
	var any := false
	for i in results.size():
		var sc: Dictionary = list[i] if i < list.size() else {}
		var set: Dictionary = sc.get("set", {})
		if not set.has("dynamic_res"):
			continue
		any = true
		var t: Dictionary = tally[bool(set["dynamic_res"])]
		var r: Dictionary = results[i]
		t["runs"] = int(t["runs"]) + 1
		if str(r["result"]) in ["CRASH", "EXIT", "BACKGRND"]:
			t["dead"] = int(t["dead"]) + 1
		elif str(r["result"]) == "FLAG":
			t["flag"] = int(t["flag"]) + 1
			for fl in r.get("flags", []):
				if "black" in str(fl) or "froze" in str(fl) or "frames stopped" in str(fl):
					t["black"] = int(t["black"]) + 1
					break
		t["resizes"] = int(t["resizes"]) + int(r.get("resizes", 0))
	if not any:
		return []
	var on: Dictionary = tally[true]
	var off: Dictionary = tally[false]
	var out: Array = ["", "AUTOMATIC RESOLUTION: ON vs OFF"]
	out.append("  ON : %2d runs  %d crashed or died  %d black or frozen screen  %d other problems  (%d render-size changes made)" % [on["runs"], on["dead"], on["black"], on["flag"], on["resizes"]])
	out.append("  OFF: %2d runs  %d crashed or died  %d black or frozen screen  %d other problems" % [off["runs"], off["dead"], off["black"], off["flag"]])
	var bad_on := int(on["dead"]) + int(on["black"])
	var bad_off := int(off["dead"]) + int(off["black"])
	if int(on["resizes"]) == 0 and int(on["runs"]) > 0:
		out.append("  VERDICT: no render-size change happened in the ON runs, so this run cannot say anything about it.")
	elif bad_on > bad_off and bad_on >= 2:
		out.append("  VERDICT: LIKELY RELATED. Crashes or black screens happened %d time(s) with automatic resolution ON and %d with it OFF. Recommend removing the feature." % [bad_on, bad_off])
	elif bad_on > bad_off:
		out.append("  VERDICT: SUSPICIOUS (only %d event with ON, %d with OFF). Run it again before deciding." % [bad_on, bad_off])
	elif bad_on == 0 and bad_off == 0 and int(on["runs"]) < 6:
		out.append("  VERDICT: no problems either way, but %d runs each is too few to say. Use the full Resolution hunt (16 runs each way)." % int(on["runs"]))
	elif bad_on == 0 and bad_off == 0:
		out.append("  VERDICT: NOT RELATED in this run. No crash or black screen in either group, including %d forced render-size changes." % int(on["resizes"]))
	else:
		out.append("  VERDICT: NOT RELATED. Crashes or black screens were at least as common with it OFF (%d) as ON (%d), so something else is causing them." % [bad_off, bad_on])
	return out


const CATALOG := [
	{"key": "quick", "group": "Quick checks", "name": "Quick", "desc": "Four short runs: a chase-view dash, the rainy covered bridge, a rallycross circuit and a tyre chicane. A fast check after an update."},
	{"key": "full", "group": "Quick checks", "name": "Full", "desc": "Thirteen fixed scenarios across dry, rain, snow, night, cockpit and bonnet views, the gorge bridges and both tyre chicanes."},
	{"key": "soak", "group": "Long runs", "name": "Endurance", "desc": "Four runs of three minutes each in cockpit and night views, to show memory growth, heat and slow leaks."},
	{"key": "mix", "group": "Variety", "name": "Variety", "desc": "Thirty runs that mix every stage, car, weather, time of day and camera, with rivals, forced knocks against walls and hazard starts."},
	{"key": "mixlong", "group": "Variety", "name": "Variety long", "desc": "Sixty runs of the same mix: enough to play every stage in the game once. The best test for finding a rare crash. Leave it running."},
	{"key": "tiers", "group": "Settings", "name": "Settings comparison", "desc": "The same four scenes (day chase, dusk rain cockpit, night snow, rallycross with rivals) at Low, Medium, High and an Ultra candidate with surface relief added (High already includes dirt depth). Shows what each tier costs side by side."},
	{"key": "hunt3", "group": "Crash hunts", "name": "Resolution hunt", "desc": "Four heavy scenes, sixteen runs each way round: automatic resolution on (forced to change the render size) and off. Ends with a verdict on whether crashes and black screens follow the feature."},
	{"key": "hunt2", "group": "Crash hunts", "name": "Black-screen hunt", "desc": "Snow night and rain dawn scenes with the snow track map and windscreen effect switched on and off. Watches the screen for black frames."},
	{"key": "hunt", "group": "Crash hunts", "name": "Crash hunt", "desc": "The two 15 km marathon stages at night in cockpit view, repeated and then varied one setting at a time."},
]


## What a suite covers, counted from its scenario list, for the planner card.
static func summary(list: Array) -> Dictionary:
	var stages := {}
	var cars := {}
	var wx := {}
	var tods := {}
	var cams := {}
	var secs := 0
	var rivals := 0
	var knocks := 0
	var hazards := 0
	for sc: Dictionary in list:
		stages[int(sc.get("stage", -1))] = true
		cars[int(sc.get("car", -1))] = true
		wx[int(sc.get("wx", -1))] = true
		tods[int(sc.get("tod", -1))] = true
		cams[int(sc.get("cam", 0))] = true
		secs += int(sc.get("secs", 30)) + 9   # a stage takes a few seconds to load
		if int(sc.get("opp", 0)) > 0:
			rivals += 1
		if int(sc.get("bump", 0)) > 0:
			knocks += 1
		if bool(sc.get("hazard", false)):
			hazards += 1
	return {"runs": list.size(), "minutes": maxi(1, int(round(float(secs) / 60.0))), "stages": stages.size(), "cars": cars.size(),
		"weather": wx.size(), "light": tods.size(), "cameras": cams.size(), "rivals": rivals, "knocks": knocks, "hazards": hazards}


## Settings comparison: the same four scenes at Low, Medium, High and an Ultra candidate (High plus surface relief and dirt
## depth already on in High), so the cost of each tier is measured side by side in one export.
static func tiers() -> Array:
	var n := Catalog.stages().size()
	var scenes := [
		["day chase, dry", 0, {"cam": 0, "tod": 0, "wx": 0}],
		["dusk cockpit, rain", 17, {"cam": 4, "tod": 1, "wx": 1}],
		["night snow, bonnet", 24, {"cam": 3, "tod": 2, "wx": 2}],
		["rallycross lap with rivals", 51, {"cam": 0, "tod": -1, "wx": -1, "mode": 2, "opp": 3}],
	]
	var out: Array = []
	for sc_def in scenes:
		for tier in ["low", "medium", "high", "ultra"]:
			var sc := {"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false, "car": 11, "tier": tier}
			for k in (sc_def[2] as Dictionary):
				sc[k] = (sc_def[2] as Dictionary)[k]
			sc["stage"] = mini(int(sc_def[1]), n - 1)
			sc["label"] = "TIER %-6s | %s" % [tier.to_upper(), sc_def[0]]
			out.append(sc)
	return out


static func suite(name: String) -> Array:
	if name == "tiers":
		return tiers()
	if name.begins_with("tier") and name.substr(4).is_valid_int():
		var sel := int(name.substr(4))   # "tier1" = just the second scene of the comparison, all four levels
		return tiers().slice(sel * 4, sel * 4 + 4)
	if name == "hunt3":
		return hunt3()
	if name == "res2":   # developer trial: the first scene of the resolution hunt, ON and OFF, 30 s each
		var two := hunt3().slice(0, 2)
		for sc2: Dictionary in two:
			sc2["secs"] = 30
		return two
	if name == "hunt2":
		return hunt2()
	if name == "hunt":
		return hunt()
	if name.begins_with("mix") and name.substr(3).is_valid_int():
		return variety(int(name.substr(3)))   # e.g. "mix6" for a short trial
	if name == "mix":
		return variety(30)
	if name == "mixlong":
		return variety(60)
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
	# What the game last reported before it went away: the last screen look and the last performance sample, and whether the
	# app was sent to the background first (Android closing a background app is not a crash in the game).
	var last_screen := ""
	var last_sample := ""
	var backgrounded := false
	for ln in tail:
		if "SCREEN" in ln or "BLANK" in ln or "FROZEN" in ln or "NOT DRAWING" in ln:
			last_screen = ln
		elif "SAMPLE" in ln:
			last_sample = ln
		if "PAUSED" in ln or "paused" in ln:
			backgrounded = true
		elif "RESUMED" in ln or "resumed" in ln:
			backgrounded = false
	var verdict := "CRASH" if prev_unclean else "EXIT"
	if backgrounded and prev_unclean:
		verdict = "BACKGRND"
	var extra := ""
	if last_screen != "":
		extra += "last screen look: %s\n" % last_screen.strip_edges()
	if last_sample != "":
		extra += "last sample: %s\n" % last_sample.strip_edges().left(260)
	results.append({"label": sc["label"], "stage": sc["stage"], "result": verdict, "tail": extra + "\n".join(keep), "log": path})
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
	var list: Array = st.get("list", [])
	var bad := 0
	var stages := {}
	var cars := {}
	var wx := {}
	var tod := {}
	var cams := {}
	var by_wx := {}
	var by_cam := {}
	var by_tod := {}
	var by_tier := {}
	var issues: Array = []
	for i in results.size():
		var r: Dictionary = results[i]
		var sc: Dictionary = list[i] if i < list.size() else {}
		if str(r["result"]) in ["OK", "FLAG"]:
			var counts: Dictionary = r.get("counts", {})
			if str(r["result"]) == "FLAG":
				bad += 1
				issues.append("%s: %s" % [str(r["label"]).strip_edges(), "; ".join(r.get("flags", []))])
			lines.append("%-6s %-92s fps %3d  1%%low %3d  worst %4d ms  hitches %2d  mem %3d->%3d  vram %3d  draws %4d  s=%d  impacts=%d bumps=%d resets=%d stuck=%d" % [
				str(r["result"]), str(r["label"]).left(92), int(r["fps"]), int(r["low1"]), int(r["worst"]), int(r["hitches"]), int(r["mem0"]), int(r["mem1"]), int(r["vram"]), int(r["draws"]), int(r["s"]),
				int(counts.get("IMPACT", 0)), int(counts.get("BUMP", 0)), int(counts.get("RESET", 0)), int(r.get("stuck_events", 0))])
			for fl in r.get("flags", []):
				lines.append("       ! " + str(fl))
			if float(r["mem1"]) - float(r["mem0"]) > 160.0:
				lines.append("       ! memory grew %d MB during this run" % int(float(r["mem1"]) - float(r["mem0"])))
			if int(r.get("stuck_events", 0)) > 0:
				lines.append("       ! the autopilot got stuck %d time(s) and was put back on the road" % int(r["stuck_events"]))
			stages[sc.get("stage", -1)] = true
			cars[sc.get("car", -1)] = true
			_acc(by_wx, str(sc.get("wx", -1)), float(r["fps"]))
			_acc(by_cam, str(sc.get("cam", -1)), float(r["fps"]))
			_acc(by_tod, str(sc.get("tod", -1)), float(r["fps"]))
			if sc.has("tier"):
				_acc(by_tier, str(sc["tier"]), float(r["fps"]))
		else:
			bad += 1
			issues.append("%s: %s" % [str(r["label"]).strip_edges(), str(r["result"])])
			lines.append("%-6s %s (stage %d)" % [r["result"], r["label"], int(r["stage"])])
			if r.has("tail"):
				lines.append("       last log lines (full log in %s):" % str(r.get("log", "")))
				for l in str(r["tail"]).split("\n"):
					lines.append("         " + l)
	var total := list.size()
	lines.append("")
	lines.append("COVERAGE  %d stages, %d cars played" % [stages.size(), cars.size()])
	lines.append("AVG FPS by weather (-1 stage,0 dry,1 rain,2 snow): %s" % _fmt(by_wx))
	lines.append("AVG FPS by camera (0 chase,1 low,2 far,3 bonnet,4 cockpit): %s" % _fmt(by_cam))
	lines.append("AVG FPS by light (-1 stage,0 day,1 dusk,2 night,3 dawn): %s" % _fmt(by_tod))
	if not by_tier.is_empty():
		lines.append("AVG FPS by tier: %s" % _fmt(by_tier))
	lines.append("%d of %d scenarios done, %d problem%s." % [results.size(), total, bad, "" if bad == 1 else "s"])
	if not issues.is_empty():
		lines.append("")
		lines.append("PROBLEMS TO LOOK AT")
		for it in issues:
			lines.append("  - " + str(it))
	lines.append_array(resolution_verdict(results, list))
	return "\n".join(lines)


static func _acc(d: Dictionary, k: String, v: float) -> void:
	var e: Array = d.get(k, [0.0, 0])
	d[k] = [float(e[0]) + v, int(e[1]) + 1]


static func _fmt(d: Dictionary) -> String:
	var parts: Array = []
	var keys := d.keys()
	keys.sort()
	for k in keys:
		var e: Array = d[k]
		parts.append("%s=%d(n=%d)" % [k, int(float(e[0]) / maxf(1.0, float(e[1]))), int(e[1])])
	return "  ".join(parts)
