class_name AutoTest
extends RefCounted
## Automatic test suite: the data side. A list of scenarios (stage, camera, light, weather) that main.gd plays in turn with
## the autopilot driving, measuring frame times and memory. Progress is saved after every step, so if the game crashes the
## next launch records which scenario died, saves the log that led up to it and carries on with the next one.

const STATE_PATH := "user://autotest.json"
const REPORT_PATH := "user://autotest_report.txt"

# stage: index into Catalog.stages(); cam: 0 chase, 1 low, 2 far, 3 bonnet, 4 cockpit, 5 close chase; tod: -1 stage default;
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
	{"label": "Meadow Run, close chase", "stage": 0, "cam": 5, "tod": -1, "wx": -1, "moves": false, "secs": 25},
]

const QUICK := [0, 4, 8, 9]   # indices into FULL
const SOAK := [1, 2, 6, 10]    # longer cockpit/night/dust cases


## Survey: every stage once at its own light and weather, once per quality tier, with the autopilot driving the chase camera.
## Name form "survey" or "survey:secs=25:tiers=low+high:from=0:to=10" (all parts optional). Each run takes a screenshot.
static func survey(name: String) -> Array:
	var secs := 25
	var tiers: Array = ["low", "medium", "high", "ultra"]
	var n := Catalog.stages().size()
	var from_i := 0
	var to_i := n - 1
	for part in name.split(":"):
		if part.begins_with("secs="):
			secs = int(part.substr(5))
		elif part.begins_with("tiers="):
			tiers = part.substr(6).split("+")
		elif part.begins_with("from="):
			from_i = int(part.substr(5))
		elif part.begins_with("to="):
			to_i = mini(int(part.substr(3)), n - 1)
	var out: Array = []
	for t in tiers:
		for si in range(from_i, to_i + 1):
			var sd: Dictionary = Catalog.stages()[si]
			var rx: bool = sd.has("rx")
			out.append({"label": "[%s] #%d %s %s" % [str(t), si, str(sd.get("name", "?")), str(sd.get("variant_name", ""))], "stage": si, "cam": 0,
				"tod": -1, "wx": -1, "moves": false, "secs": secs, "tier": str(t), "shot": true, "mode": 2 if rx else 0, "opp": 3 if rx else 0})
	return out


## A varied list: every stage, car, weather, time of day and camera comes round in a different mix, some runs with rivals,
## some with forced knocks against walls and hazards. Each stage appears at most once until every stage has been used.
## `only`: "" mixes forward and reversed stages evenly (any stretch of the list is about half reversed), "reverse" plays
## reversed stages only.
static func variety(count: int, only := "") -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	var fwd_pool: Array = []
	var rev_pool: Array = []
	for si in Catalog.stages().size():
		if bool((Catalog.stages()[si] as Dictionary).get("reverse", false)):
			rev_pool.append(si)
		else:
			fwd_pool.append(si)
	_shuffle(fwd_pool, rng)
	_shuffle(rev_pool, rng)
	var stages: Array = []
	if only == "reverse":
		stages = rev_pool
	elif only == "forward":
		stages = fwd_pool
	else:
		for pi in maxi(fwd_pool.size(), rev_pool.size()):
			if pi < rev_pool.size():
				stages.append(rev_pool[pi])
			if pi < fwd_pool.size():
				stages.append(fwd_pool[pi])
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
			"cam": (k * 5 + 1) % 6, "tod": int(tods[(k * 3 + 1) % tods.size()]), "wx": int(wxs[(k + k / 4) % wxs.size()]),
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


## Stability check, used after automatic resolution was removed: the scenes that crashed with it on (dusk rain cockpit above
## all), plus the other heavy ones, played over and over with the normal settings. Zero crashes here is the pass mark.
static func hunt3() -> Array:
	var n := Catalog.stages().size()
	var out: Array = []
	var cases := [
		["dusk rain cockpit", 17, {"cam": 4, "tod": 1, "wx": 1, "bump": 0}],
		["Alpine Pass Sprint snow night cockpit", 24, {"cam": 4, "tod": 2, "wx": -1, "bump": 9}],
		["Twilight Taiga Marathon night cockpit", 35, {"cam": 4, "tod": 2, "wx": -1, "bump": 9}],
		["rallycross lap with rivals", 51, {"cam": 0, "tod": -1, "wx": -1, "mode": 2, "opp": 3, "bump": 9}],
		["REVERSE dusk rain cockpit", Catalog.reverse_rally_index(17 / 4, 17 % 4), {"cam": 4, "tod": 1, "wx": 1, "bump": 0}],
		["REVERSE Alpine Pass Sprint snow night cockpit", Catalog.reverse_rally_index(24 / 4, 24 % 4), {"cam": 4, "tod": 2, "wx": -1, "bump": 9}],
		["REVERSE rallycross lap with rivals", 51 + Catalog.circuit_count(), {"cam": 0, "tod": -1, "wx": -1, "mode": 2, "opp": 3, "bump": 9}],
	]
	for round_i in 5:
		for c in cases:
			if round_i >= 3 and int(c[1]) != 17 and not str(c[0]).begins_with("REVERSE dusk"):
				continue   # the dusk rain scenes get the most repeats
			var sc := {"cam": 4, "tod": 2, "wx": -1, "moves": false, "secs": 45, "glass": true, "mode": 0, "opp": 0, "bump": 9, "hazard": false, "car": 11,
				"stage": mini(int(c[1]), n - 1)}
			for k in (c[2] as Dictionary):
				sc[k] = (c[2] as Dictionary)[k]
			sc["label"] = "STABILITY r%d %s" % [round_i + 1, str(c[0])]
			out.append(sc)
	return out


const CATALOG := [
	{"key": "quick", "hidden": true, "group": "1 Quick checks", "name": "Quick check (4 runs)", "desc": "Four short runs: a chase-view dash, the rainy covered bridge, a rallycross circuit and a tyre chicane. A fast check after an update."},
	{"key": "full", "hidden": true, "group": "1 Quick checks", "name": "Full check (14 runs)", "desc": "Fourteen fixed scenarios across dry, rain, snow, night, and all six camera views (including close chase), the gorge bridges and both tyre chicanes."},
	{"key": "mixrev", "hidden": true, "group": "2 Stability: run these", "name": "Stability: reverse stages (57)", "desc": "Every reversed stage and circuit once, each with a different car, weather, time of day and camera, with rivals and knocks. About 50 minutes."},
	{"key": "mixfwd", "hidden": true, "group": "2 Stability: run these", "name": "Stability: forward stages (57)", "desc": "The same kind of mix as the reverse one but with forward stages only. Run both and compare the direction line at the end of the report."},
	{"key": "mix", "hidden": true, "group": "2 Stability: run these", "name": "Stability: mixed 30", "desc": "Thirty runs that mix every stage, car, weather, time of day and camera, forward and reversed, with rivals, forced knocks against walls and hazard starts."},
	{"key": "mixlong", "hidden": true, "group": "2 Stability: run these", "name": "Stability: mixed 60 (long)", "desc": "Sixty runs of the same mix, half of them reversed stages. The best test for finding a rare crash. Leave it running."},
	{"key": "hunt3", "hidden": true, "group": "3 Crash hunts", "name": "Hunt: heavy scenes repeated", "desc": "The scenes that crashed before (dusk rain cockpit above all) and the other heaviest ones, repeated at normal settings, with reversed versions of the dusk rain, snow night and rallycross scenes."},
	{"key": "hunt2", "hidden": true, "group": "3 Crash hunts", "name": "Hunt: black screens", "desc": "Snow night and rain dawn scenes with the snow track map and windscreen effect switched on and off. Watches the screen for black frames."},
	{"key": "hunt", "hidden": true, "group": "3 Crash hunts", "name": "Hunt: marathon stages at night", "desc": "The two 15 km marathon stages at night in cockpit view, repeated and then varied one setting at a time."},
	{"key": "tiers", "group": "4 Performance", "name": "Compare Low, Medium, High, Ultra", "desc": "Seven scenarios (including the dusk snow forest cockpit stage) plus matched body damage off/on runs at every preset. Includes dry and wet runs on the same route, night snow and stadium racing. Send the exported log from each device."},
	{"key": "cost", "group": "4 Performance", "name": "Where does the time go? (rain scene)", "desc": "The slow dusk rain cockpit scene at High, thirteen runs, each with one thing switched off (shadows, windscreen rain, glows, scenery, particles, anti-aliasing and more). Shows which one costs the most frame rate."},
	{"key": "resscale", "preset_pick": true, "group": "4 Performance", "name": "Resolution scale test", "desc": "Day chase (dry) and dusk cockpit (rain), each at 100, 90, 80, 70, 60 and 50% resolution scale on the chosen preset. Shows how much speed each step buys on this device. If the game crashes at a low scale, reopen it: the line is marked CRASH and the test carries on."},
	{"key": "fpscap", "preset_pick": true, "group": "4 Performance", "name": "Frame rate cap test (60, 90, 120, match display)", "desc": "Day chase and dusk cockpit (rain) at each frame-rate cap on the chosen preset. Shows the frame rate actually reached at each cap, and how many times the game dropped your cap to 60 because it could not keep up. Run it on a 90 or 120 Hz screen."},
	{"key": "menus", "preset_pick": true, "group": "4 Performance", "name": "Menus and screens", "desc": "Measures frame rate on the title screen, car select (the turning 3D car), event type, stage list and settings. Every other test also reports how long the loading screen took and how smooth it was."},
	{"key": "sweep", "staged": true, "preset_pick": true, "group": "4 Performance", "name": "Feature sweep (pick a stage or all)", "desc": "The same 30 seconds at the start of the stage, repeated at the chosen preset with one feature changed each time (shadows, draw distance, glows, bloom, depth effects, particles, scenery and more). The fps change on each line shows where the big wins are. Choosing all stages runs a shorter list on every forward stage."},
	{"key": "long", "staged": true, "group": "4 Performance", "name": "Long run (pick a stage or all)", "desc": "One long drive with the time of day and weather changing, logging fps, memory, graphics memory and node counts every 30 seconds. Shows memory that is not released and slowdowns that build up. A single stage runs 10 minutes (or until the stage ends); all stages runs 2.5 minutes on each forward stage."},
	{"key": "cockpit", "staged": true, "preset_pick": true, "group": "4 Performance", "name": "Cockpit view cost (pick a stage or all)", "desc": "The cockpit camera with one cockpit feature switched off at a time (windscreen effects, shadows, depth effects and more), plus the same scene in chase view. Shows what makes cockpit view slower."},
	{"key": "soak", "group": "4 Performance", "name": "Endurance: 4 long runs", "desc": "Four runs of three minutes each in cockpit and night views, to show memory growth, heat and slow leaks."},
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
		secs += int(sc.get("secs", 30)) + 9 + int(sc.get("cool", 0))   # a stage takes a few seconds to load
		if int(sc.get("opp", 0)) > 0:
			rivals += 1
		if int(sc.get("bump", 0)) > 0:
			knocks += 1
		if bool(sc.get("hazard", false)):
			hazards += 1
	return {"runs": list.size(), "minutes": maxi(1, int(round(float(secs) / 60.0))), "stages": stages.size(), "cars": cars.size(),
		"weather": wx.size(), "light": tods.size(), "cameras": cams.size(), "rivals": rivals, "knocks": knocks, "hazards": hazards}


## Rotate the starting preset to spread thermal load across the comparison.
static func tiers() -> Array:
	var n := Catalog.stages().size()
	var scenes := [
		["day chase, dry", 0, {"cam": 0, "tod": 0, "wx": 0}],
		["dusk cockpit, rain", 17, {"cam": 4, "tod": 1, "wx": 1}],
		["night snow, bonnet", 24, {"cam": 3, "tod": 2, "wx": 2}],
		["rallycross lap with rivals", 51, {"cam": 0, "tod": 0, "wx": 0, "mode": 2, "opp": 3}],
		["day chase, rain", 0, {"cam": 0, "tod": 0, "wx": 1}],
		["wet stadium at night", 114, {"cam": 0, "tod": 2, "wx": 1, "mode": 2, "opp": 5}],
		["dusk snow forest, cockpit", 102, {"cam": 4, "tod": 1, "wx": 2}],
	]
	var out: Array = []
	var presets := ["low", "medium", "high", "ultra"]
	for index in scenes.size():
		var sc_def: Array = scenes[index]
		for slot in presets.size():
			var tier: String = presets[(slot + index) % presets.size()]
			var sc := {"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false, "car": 11, "tier": tier}
			for k in (sc_def[2] as Dictionary):
				sc[k] = (sc_def[2] as Dictionary)[k]
			sc["stage"] = mini(int(sc_def[1]), n - 1)
			sc["comparison"] = true
			sc["label"] = "TIER %-6s | %s" % [tier.to_upper(), sc_def[0]]
			out.append(sc)
	out.append_array(_damage_pairs(presets))
	return out


static func _damage_pairs(presets: Array) -> Array:
	var runs := []
	for i in presets.size():
		for enabled in ([false,true] if i%2 == 0 else [true,false]):
			runs.append({"stage":0,"cam":0,"tod":0,"wx":0,"moves":false,"secs":24,"glass":true,
				"mode":0,"opp":0,"bump":0,"hazard":false,"car":0,"tier":presets[i],
				"comparison":true,"damage_test":true,"set":{"visual_damage":enabled},
				"label":"DAMAGE %s | %s | six side hits" % [str(presets[i]).to_upper(),"ON" if enabled else "OFF"]})
	return runs


## Where the time goes in the slowest scene (dusk rain cockpit, High): the same run with one thing switched off at a time.
## Compare each line's fps with the BASELINE lines at the top and bottom; the biggest gain is the biggest cost.
static func cost() -> Array:
	var n := Catalog.stages().size()
	var cases := [
		["BASELINE", {}],
		["no shadows", {"shadows": 0}],
		["no windscreen rain and dust", {"glass_fx": false}],
		["no light glows (halos)", {"light_halos": false}],
		["no screen glow (bloom)", {"glow": false}],
		["no car clear coat", {"car_gloss": 0.0}],
		["no film colour look", {"film_look": false}],
		["no paper edge sheen", {"edge_sheen": false}],
		["INK: outlines + layer shadows", {"ink_lines": true}],
		["DEPTH EFFECTS: shading + haze", {"depth_fx": 1}],
		["DEPTH EFFECTS: shading + haze + focus blur", {"depth_fx": 2}],
		["half the scenery", {"density": 0.5}],
		["no particles", {"particles": 0.0}],
		["no anti-aliasing", {"msaa": 0}],
		["no tilt-shift blur", {"tilt_shift": 0}],
		["no paper fibre detail", {"paper_detail": false}],
		["shorter draw distance (80)", {"draw_distance": 80.0}],
		["no pop-up scenery", {"popups": false}],
		["render scale 0.8", {"render_scale": 0.8}],
		["BASELINE again", {}],
	]
	var out: Array = []
	for c in cases:
		var sc := {"cam": 4, "tod": 1, "wx": 1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false, "car": 11,
			"tier": "high", "stage": mini(17, n - 1), "set": c[1]}
		sc["label"] = "COST %s" % str(c[0])
		out.append(sc)
	out.append_array(_damage_pairs(["high"]))
	return out


## Every reversed stage played with rivals and a forced knock: does the road, the grid, the Joker lane and the finish all work
## the other way round? "rev3" is a short desktop sample.
static func reverse_runs(limit := 99) -> Array:
	var out: Array = []
	var all := Catalog.stages()
	for i in all.size():
		if not bool((all[i] as Dictionary).get("reverse", false)):
			continue
		var sc := {"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 40, "glass": true, "mode": 2 if (all[i] as Dictionary).has("rx") else 0, "opp": 3, "bump": 12,
			"hazard": false, "car": 11, "stage": i}
		sc["label"] = "REVERSE %s" % str((all[i] as Dictionary)["name"])
		out.append(sc)
		if out.size() >= limit:
			break
	return out


## Why did 60% resolution crash the phone in one test and not another? The scene that dropped out, played at several
## resolution and anti-aliasing mixes, three times each in rotation, with a full-resolution control.
static func scale_hunt() -> Array:
	var variants := [
		["60% no AA (Low)", 0.6, 0], ["60% AA 2x", 0.6, 1], ["60% AA 4x", 0.6, 2],
		["80% no AA", 0.8, 0], ["80% AA 4x", 0.8, 2], ["100% AA 4x (control)", 1.0, 2],
	]
	var out: Array = []
	var stage_i := 81   # Autumn Ridge Marathon (Reverse), the stage that dropped out
	for round_i in 3:
		for v in variants:
			var sc := {"cam": 2, "tod": -1, "wx": 2, "moves": true, "secs": 45, "glass": true, "mode": 2, "opp": 3, "bump": 0, "hazard": false, "car": 11,
				"stage": stage_i, "tier": "high", "scale": float(v[1]), "set": {"msaa": int(v[2])}}
			sc["label"] = "SCALE r%d %s" % [round_i + 1, str(v[0])]
			out.append(sc)
	return out


## Timberline dirt-sector diagnosis: the same stretch (the sector starts at s=208.8) driven with the patch shader in different
## debug modes, a screenshot every second labelled with the car's station. 0 normal, 1 raw fade value as grey, 2 fade without noise,
## 3 mesh extent (solid magenta), 4 colour only (no fade).
static func patchdiag() -> Array:
	var out: Array = []
	for m in 5:
		out.append({"label": "patchdiag mode%d" % m, "stage": 46, "cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 14, "tier": "high",
			"shots": true, "at": 165.0, "mode": 2, "opp": 0, "set": {"patch_debug": m}})
	return out


## Timberline climb, low chase camera: the same stations in normal mode, footprint (3) and overlay-always-on-top (5). If mode 5 shows
## dirt where mode 0 shows plain road, the road and overlay are fighting over depth.
static func patchdiag2() -> Array:
	var out: Array = []
	for st in [215, 250, 290, 330, 370, 410, 450, 500, 560, 620]:
		for m in [0, 3, 5]:
			out.append({"label": "pd2 mode%d at%d" % [m, st], "stage": 46, "cam": 1, "tod": -1, "wx": -1, "moves": false, "secs": 4, "tier": "high",
				"shot": true, "shot_at": 1500, "at": float(st), "mode": 2, "opp": 0, "set": {"patch_debug": m}})
	return out


## Timberline jump on Ultra with the low chase camera: a run every few metres up the ramp, with the surface overlay on (0) and off (6).
static func jumpdiag() -> Array:
	var out: Array = []
	for m in [0, 6]:
		for st in [655, 670, 680, 688, 696, 704]:
			out.append({"label": "jd mode%d at%d" % [m, st], "stage": 46, "cam": 1, "tod": -1, "wx": -1, "moves": false, "secs": 5, "tier": "ultra",
				"shots": true, "at": float(st), "mode": 2, "opp": 0, "set": {"patch_debug": m}})
	return out


## Stages the long tests can run: every forward stage and circuit (reversed ones share their layout).
static func forward_stages() -> Array[int]:
	var out: Array[int] = []
	var all := Catalog.stages()
	for i in all.size():
		if not bool((all[i] as Dictionary).get("reverse", false)):
			out.append(i)
	return out


const SWEEP_CASES := [
	["BASELINE", {}],
	["no shadows", {"shadows": 0}],
	["shadows Medium (one cascade)", {"shadows": 1}],
	["draw distance 110", {"draw_distance": 110.0}],
	["draw distance 80", {"draw_distance": 80.0}],
	["no light glows (halos)", {"light_halos": false}],
	["no screen glow (bloom)", {"glow": false}],
	["no depth effects (shading, haze)", {"depth_fx": 0}],
	["depth effects without focus blur", {"depth_fx": 1}],
	["no tilt-shift blur", {"tilt_shift": 0}],
	["no film colour look", {"film_look": false}],
	["no ink outlines", {"ink_lines": false}],
	["no paper edge sheen", {"edge_sheen": false}],
	["no surface relief", {"relief": false}],
	["no car clear coat", {"car_gloss": 0.0}],
	["no paper fibre detail", {"paper_detail": false}],
	["half the particles", {"particles": 0.5}],
	["no particles (rain, dust, snow)", {"particles": 0.0}],
	["no floating motes", {"motes": false}],
	["no speed effects", {"speed_fx": false}],
	["no snow and dirt depth", {"snow_depth": false, "dirt_depth": false}],
	["no body damage visuals", {"visual_damage": false}],
	["scenery density 0.7", {"density": 0.7}],
	["scenery density 0.5", {"density": 0.5}],
	["no pop-up scenery", {"popups": false}],
	["no anti-aliasing", {"msaa": 0}],
	["render scale 0.8", {"render_scale": 0.8}],
	["render scale 0.7", {"render_scale": 0.7}],
	["render scale 0.6", {"render_scale": 0.6}],
	["no scenery lamps (street, cabin, floodlight lights)", {"scene_lights": false}],
	["tree shadows from the full mesh (no shadow copies)", {"dbg_shadow_proxy": false}],
	["no soft contact pools under props", {"dbg_pools": false}],
	["BASELINE again", {}],
]
## The shorter list used when every stage is swept: index into SWEEP_CASES.
const SWEEP_SHORT := [0, 1, 4, 5, 6, 7, 17, 23, 27, 28, 29, 30, 31, 32]

const COCKPIT_CASES := [
	["BASELINE cockpit", {}, 4],
	["same scene, chase camera", {}, 0],
	["no windscreen rain and dust", {"glass_fx": false}, 4],
	["no shadows", {"shadows": 0}, 4],
	["shadows Medium (one cascade)", {"shadows": 1}, 4],
	["no depth effects", {"depth_fx": 0}, 4],
	["no tilt-shift blur", {"tilt_shift": 0}, 4],
	["no car clear coat and relief", {"car_gloss": 0.0, "relief": false}, 4],
	["no light glows (halos)", {"light_halos": false}, 4],
	["no screen glow (bloom)", {"glow": false}, 4],
	["no speed effects", {"speed_fx": false}, 4],
	["no particles", {"particles": 0.0}, 4],
	["no pop-up scenery", {"popups": false}, 4],
	["half the scenery", {"density": 0.5}, 4],
	["no anti-aliasing", {"msaa": 0}, 4],
	["no scenery lamps (street, cabin, floodlight lights)", {"scene_lights": false}, 4],
	["car casts no shadow (interior and ground)", {"car_shadows": false}, 4],
	["no real car lights (beams and glows still drawn)", {"car_real_lights": false}, 4],
	["no real lights at all (car and scenery)", {"car_real_lights": false, "scene_lights": false}, 4],
	["no car shadow and no real lights", {"car_shadows": false, "car_real_lights": false, "scene_lights": false}, 4],
	["BASELINE cockpit again", {}, 4],
]
const COCKPIT_SHORT := [0, 1, 2, 4, 5, 7, 17, 18, 19, 20, 22]


## Presets a test can be run at (the planner's preset chooser).
const TEST_PRESETS := ["low", "medium", "high", "ultra"]


## True when a case would change nothing at this preset (for example "no shadows" on Low, which has none).
static func _no_change(tier: String, change: Dictionary) -> bool:
	var preset: Dictionary = Settings.PRESETS.get(tier, {})
	if change.is_empty():
		return false
	for k: String in change:
		if not preset.has(k) or not is_equal_approx(float(preset[k]), float(change[k])):
			return false
	return true


## The resolution test: two scenes (an easy one and the heaviest), each at six render scales.
static func resscale(tier: String) -> Array:
	var n := Catalog.stages().size()
	var scenes := [
		["day chase, dry", 0, {"cam": 0, "tod": 0, "wx": 0}],
		["dusk cockpit, rain", 17, {"cam": 4, "tod": 1, "wx": 1}],
	]
	var out: Array = []
	for sc_def: Array in scenes:
		var first := true
		for pct: int in [100, 90, 80, 70, 60, 50]:
			var sc := {"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false,
				"car": 11, "tier": tier, "comparison": true, "cool": 45, "stage": mini(int(sc_def[1]), n - 1), "set": {"render_scale": float(pct) / 100.0}}
			for k: String in (sc_def[2] as Dictionary):
				sc[k] = (sc_def[2] as Dictionary)[k]
			if first:
				# The first run of a scene compiles its shaders and hitches: a throw-away run absorbs that.
				var warm := sc.duplicate(true)
				warm["secs"] = 20
				warm["cool"] = 15
				warm["label"] = "WARM-UP %s | ignore this line" % sc_def[0]
				out.append(warm)
				first = false
			sc["label"] = "RES %-6s %3d%% | %s" % [tier.to_upper(), pct, sc_def[0]]
			out.append(sc)
	return out


## Frame-rate caps: each cap on the same two scenes. The "cap" in the label is what the player asked for.
static func fpscap(tier: String) -> Array:
	var n := Catalog.stages().size()
	var scenes := [
		["day chase, dry", 0, {"cam": 0, "tod": 0, "wx": 0}],
		["dusk cockpit, rain", 17, {"cam": 4, "tod": 1, "wx": 1}],
	]
	var out: Array = []
	for sc_def: Array in scenes:
		var first := true
		for cap: int in [60, 90, 120, 0]:
			var sc := {"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false,
				"car": 11, "tier": tier, "comparison": true, "cool": 30, "stage": mini(int(sc_def[1]), n - 1), "set": {"fps": cap}}
			for k: String in (sc_def[2] as Dictionary):
				sc[k] = (sc_def[2] as Dictionary)[k]
			if first:
				var warm := sc.duplicate(true)
				warm["secs"] = 20
				warm["cool"] = 10
				warm["label"] = "WARM-UP %s | ignore this line" % sc_def[0]
				out.append(warm)
				first = false
			sc["label"] = "CAP %-6s %-13s | %s" % [tier.to_upper(), "match display" if cap == 0 else "%d fps" % cap, sc_def[0]]
			out.append(sc)
	return out


## Menu screens (no race): "screen" picks which one is built and watched.
static func menus(tier: String) -> Array:
	var out: Array = []
	for scr: Array in [["title", "Title screen"], ["car", "Car select (turning 3D car)"], ["event", "Event type"], ["stages", "Stage list"], ["settings", "Settings"]]:
		out.append({"screen": scr[0], "secs": 12, "tier": tier, "comparison": true, "stage": 0, "cam": 0, "tod": -1, "wx": -1, "car": 11,
			"label": "MENU %-6s | %s" % [tier.to_upper(), scr[1]]})
	return out


## "sweep:17" runs one stage, "sweep:all" every forward stage with the shorter list; ":low" etc. picks the preset.
static func staged(kind: String, which: String, tier := "ultra") -> Array:
	var n := Catalog.stages().size()
	var out: Array = []
	var every := which == "all"
	var stages: Array = forward_stages() if every else [clampi(int(which), 0, n - 1)]
	for st: int in stages:
		var nm := str((Catalog.stages()[st] as Dictionary)["name"])
		if kind != "long" and st == stages[0]:
			# The first run after an install compiles shaders and hitches badly: a throw-away run absorbs that.
			out.append({"cam": 4 if kind == "cockpit" else 0, "tod": -1, "wx": -1, "moves": false, "secs": 25, "glass": true, "mode": 0, "opp": 0, "bump": 0,
				"hazard": false, "car": 11, "tier": tier, "stage": st, "set": {}, "comparison": true, "cool": 15, "label": "WARM-UP %s | ignore this line" % nm.left(28)})
		if kind == "long":
			out.append({"cam": 0, "tod": -1, "wx": -1, "moves": true, "turn": true, "secs": 150 if every else 600, "glass": true, "mode": 0, "opp": 3, "bump": 0,
				"hazard": false, "car": 11, "stage": st, "trend": 30.0, "label": "LONG %s" % nm})
		elif kind == "sweep":
			for ci in (SWEEP_SHORT if every else range(SWEEP_CASES.size())):
				var c: Array = SWEEP_CASES[ci]
				if _no_change(tier, c[1]):
					continue
				out.append({"cam": 0, "tod": -1, "wx": -1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false, "car": 11,
					"tier": tier, "stage": st, "set": c[1], "comparison": true, "cool": 45, "label": "SWEEP %s %s | %s" % [tier.to_upper(), nm.left(24), str(c[0])]})
		elif kind == "cockpit":
			for ci in (COCKPIT_SHORT if every else range(COCKPIT_CASES.size())):
				var c: Array = COCKPIT_CASES[ci]
				if _no_change(tier, c[1]):
					continue
				out.append({"cam": int(c[2]), "tod": -1, "wx": -1, "moves": false, "secs": 30, "glass": true, "mode": 0, "opp": 0, "bump": 0, "hazard": false, "car": 11,
					"tier": tier, "stage": st, "set": c[1], "comparison": true, "cool": 45, "label": "COCKPIT %s %s | %s" % [tier.to_upper(), nm.left(24), str(c[0])]})
	return out


static func suite(name: String) -> Array:
	if name == "lighting":
		return [
			{"label": "Night cockpit, wet reflections", "stage": 20, "cam": 4, "tod": 2, "wx": 1, "moves": false, "secs": 12},
			{"label": "Night snow, bonnet", "stage": 26, "cam": 3, "tod": 2, "wx": 2, "moves": false, "secs": 12},
			{"label": "Dusk rallycross", "stage": 44, "cam": 0, "tod": 1, "wx": 0, "moves": false, "secs": 12, "mode": 2},
		]
	var parts := name.split(":")
	var tier := "ultra"
	if parts.size() > 1 and str(parts[parts.size() - 1]) in TEST_PRESETS:
		tier = str(parts[parts.size() - 1])
		parts.remove_at(parts.size() - 1)
	if parts[0] == "resscale":
		return resscale(tier)
	if parts[0] == "fpscap":
		return fpscap(tier)
	if parts[0] == "menus":
		return menus(tier)
	for kind in ["sweep", "long", "cockpit"]:
		if parts[0] == kind:
			return staged(kind, str(parts[1]) if parts.size() > 1 else "17", tier)
	if name.begins_with("survey"):
		return survey(name)
	if name == "patchdiag":
		return patchdiag()
	if name == "jumpdiag":
		return jumpdiag()
	if name == "patchdiag2":
		return patchdiag2()
	if name == "scale":
		return scale_hunt()
	if name == "rev":
		return reverse_runs()
	if name == "rev3":   # a short desktop sample: one circuit, a plain rally stage and the gorge overpass stage, reversed
		var pick: Array = [Catalog.stages().size() - Catalog.locations().size() * Catalog.VARIANTS.size() - 12,
			Catalog.reverse_rally_index(0, 0), Catalog.reverse_rally_index(10, 1)]
		var all_runs := reverse_runs()
		var three: Array = []
		for sc3: Dictionary in all_runs:
			if int(sc3["stage"]) in pick:
				sc3["secs"] = 25
				three.append(sc3)
		return three
	if name == "cost":
		return cost()
	if name == "tiers":
		return tiers()
	if name.begins_with("tier") and name.substr(4).is_valid_int():
		var sel := int(name.substr(4))   # "tier1" = just the second scene of the comparison, all four levels
		return tiers().slice(sel * 4, sel * 4 + 4)
	if name == "hunt3":
		return hunt3()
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
	if name == "mixfwd":
		return variety(Catalog.stages().size() / 2, "forward")
	if name == "mixrev60":   # the exact run that dropped out before, with the resolution lock lifted for the test only
		var runs := variety(Catalog.stages().size() / 2, "reverse")
		for sc60: Dictionary in runs:
			sc60["scale"] = 0.6
			sc60["tier"] = "ultra"
			sc60["label"] = "60% " + str(sc60["label"])
		return runs
	if name == "mixrev":
		return variety(Catalog.stages().size() / 2 - 0, "reverse")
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


const COOL_TARGET_C := 38.0   # between runs the benchmark waits for the battery to cool to this (when the phone reports it)
const COOL_MAX_S := 240       # ...but never longer than this per run

## Phone temperature, so a slow result can be told from a hot phone. battery in degrees C (-1 unknown), thermal status 0 none .. 6 shutdown (-1 unknown).
static func device_temp() -> Dictionary:
	var out := {"batt": -1.0, "thermal": -1}
	if not OS.has_feature("android"):
		return out
	for path: String in ["/sys/class/power_supply/battery/temp", "/sys/class/thermal/thermal_zone0/temp"]:
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f != null:
				var raw := f.get_as_text().strip_edges()
				if raw.is_valid_int():
					var v := float(raw.to_int())
					out["batt"] = v / 10.0 if v > 200.0 and v < 1000.0 else (v / 1000.0 if v >= 1000.0 else v)
					break
	if float(out["batt"]) < 0.0:
		var rt: Object = Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
		if rt != null:
			var ctx: Variant = rt.call("getApplicationContext")
			var wrap: Variant = JavaClassWrapper.wrap("android.content.IntentFilter")
			if ctx != null and wrap != null:
				var filt: Variant = wrap.call("IntentFilter", "android.intent.action.BATTERY_CHANGED")
				var intent: Variant = ctx.call("registerReceiver", null, filt)
				if intent != null:
					var tenths: Variant = intent.call("getIntExtra", "temperature", -1)
					if int(tenths) > 0:
						out["batt"] = float(int(tenths)) / 10.0
	return out


static func temp_text(a: Dictionary, b: Dictionary) -> String:
	if float(a.get("batt", -1.0)) < 0.0:
		return "temp n/a"
	return "temp %.1f->%.1fC" % [float(a["batt"]), float(b.get("batt", -1.0))]


static func percentile(sorted_ms: Array, p: float) -> float:
	if sorted_ms.is_empty():
		return 0.0
	return float(sorted_ms[clampi(int(float(sorted_ms.size() - 1) * p), 0, sorted_ms.size() - 1)])


static func format_report(st: Dictionary) -> String:
	var lines: Array = []
	lines.append("AUTOTEST  suite=%s  version=%s  build=%s  %s %s  %s" % [st.get("suite", "?"), ProjectSettings.get_setting("application/config/version", "?"), st.get("build", "?"), OS.get_model_name(), OS.get_name(), Time.get_datetime_string_from_system()])
	lines.append("DEVICE " + JSON.stringify({"protocol": 2, "version": ProjectSettings.get_setting("application/config/version"), "model": OS.get_model_name(), "os": OS.get_version(),
		"cpu": OS.get_processor_name(), "cores": OS.get_processor_count(), "ram_bytes": OS.get_memory_info().get("physical", 0),
		"gpu": RenderingServer.get_video_adapter_name(), "api": RenderingServer.get_video_adapter_api_version(),
		"window": str(DisplayServer.window_get_size()), "hz": DisplayServer.screen_get_refresh_rate(),
		"vsync": DisplayServer.window_get_vsync_mode(), "debug": OS.is_debug_build(), "engine": Engine.get_version_info().get("string", "")}))
	lines.append("TEMP at report: %s" % str(device_temp()))
	lines.append("settings: preset=%s render_scale=%s fps_cap=%s" % [str(st.get("preset", "?")), str(st.get("render_scale", "?")), str(st.get("fps", "?"))])
	var results: Array = st.get("results", [])
	var list: Array = st.get("list", [])
	if list.size() and list[0].get("comparison", false):
		lines.append("BENCH uses wall-clock frame times after 5s warmup. 1% low = 1000 / p99. Display sync may limit FPS.")
		for idx in results.size():
			lines.append("BENCH " + JSON.stringify({"run": idx+1, "scenario": list[idx], "metrics": results[idx]}))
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
				int(counts.get("IMPACT", 0)), int(counts.get("BUMP", 0)), int(counts.get("RESET", 0)), int(r.get("stuck_events", 0))] + "  " + temp_text(r.get("t0", {}), r.get("t1", {})) + ("  cooled %ds" % int(r["cooled_s"]) if r.has("cooled_s") else ""))
			if r.has("load_ms"):
				lines.append("       loading screen: %.1f s, %d fps average while loading, worst frame %d ms" % [float(r["load_ms"]) / 1000.0, int(r.get("load_fps", 0)), int(r.get("load_worst", 0))])
			if r.has("pace_drops") and (int(r["pace_drops"]) > 0 or str(r["label"]).begins_with("CAP ")):
				lines.append("       frame cap asked: %s, running at %d fps; the game dropped it to 60 %d time(s)" % [("match display" if int(r["cap_asked"]) == 0 else str(r["cap_asked"])), int(r["fps"]), int(r["pace_drops"])])
			for fl in r.get("flags", []):
				lines.append("       ! " + str(fl))
			var trend: Array = r.get("trend", [])
			if not trend.is_empty():
				lines.append("       time    fps   mem MB  gfx MB  nodes  objects  draws")
				for tp: Dictionary in trend:
					lines.append("       %4ds  %4d  %6d  %6d  %5d  %7d  %5d" % [int(tp["t"]), int(tp["fps"]), int(tp["mem"]), int(tp["vram"]), int(tp["nodes"]), int(tp["objs"]), int(tp["draws"])])
				if trend.size() >= 3:
					var t0p: Dictionary = trend[1]
					var t1p: Dictionary = trend[-1]
					if float(t1p["mem"]) - float(t0p["mem"]) > 60.0:
						lines.append("       ! memory grew %d MB between %ds and %ds (possible leak)" % [int(float(t1p["mem"]) - float(t0p["mem"])), int(t0p["t"]), int(t1p["t"])])
					if float(t1p["fps"]) < 0.85 * float(t0p["fps"]):
						lines.append("       ! fps fell from %d to %d over the run (builds up with time)" % [int(t0p["fps"]), int(t1p["fps"])])
					if int(t1p["nodes"]) > int(float(t0p["nodes"]) * 1.4) + 200:
						lines.append("       ! node count grew from %d to %d (objects not being freed)" % [int(t0p["nodes"]), int(t1p["nodes"])])
			if float(r["mem1"]) - float(r["mem0"]) > 160.0:
				lines.append("       ! memory grew %d MB during this run" % int(float(r["mem1"]) - float(r["mem0"])))
			if int(r.get("stuck_events", 0)) > 0:
				lines.append("       ! the autopilot got stuck %d time(s) and was put back on the road" % int(r["stuck_events"]))
			stages[sc.get("stage", -1)] = true
			cars[sc.get("car", -1)] = true
			_acc(by_wx, str(sc.get("wx", -1)), float(r["fps"]))
			_acc(by_cam, str(sc.get("cam", -1)), float(r["fps"]))
			_acc(by_tod, str(sc.get("tod", -1)), float(r["fps"]))
			if sc.get("damage_test",false):
				lines.append("       scripted hits %d, body dents %d, loose panels %d, contact CPU %d us total" % [
					r.get("damage_hits",0),r.get("dents",0),r.get("hinges",0),r.get("damage_us",0)])
				lines.append("       damage us: contact peak %d, apply total %d / peak %d, worker elapsed %d. Shell vertices %d, pending %d" % [
					r.get("contact_peak_us",0),r.get("apply_us",0),r.get("apply_peak_us",0),
					r.get("worker_us",0),r.get("damage_vertices",0),r.get("damage_pending",0)])
			elif sc.has("tier"):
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
	lines.append("AVG FPS by camera (0 chase,1 low,2 far,3 bonnet,4 cockpit,5 close): %s" % _fmt(by_cam))
	lines.append("AVG FPS by light (-1 stage,0 day,1 dusk,2 night,3 dawn): %s" % _fmt(by_tod))
	if not by_tier.is_empty():
		lines.append("AVG FPS by tier: %s" % _fmt(by_tier))
	lines.append("%d of %d scenarios done, %d problem%s." % [results.size(), total, bad, "" if bad == 1 else "s"])
	var dir_tally := {false: [0, 0], true: [0, 0]}   # direction -> [runs, crashed or sent to the background]
	for i2 in results.size():
		var sc2: Dictionary = list[i2] if i2 < list.size() else {}
		var st_i := int(sc2.get("stage", -1))
		if st_i < 0 or st_i >= Catalog.stages().size():
			continue
		var rv: bool = bool((Catalog.stages()[st_i] as Dictionary).get("reverse", false))
		dir_tally[rv][0] = int(dir_tally[rv][0]) + 1
		if str(results[i2]["result"]) in ["CRASH", "EXIT", "BACKGRND"]:
			dir_tally[rv][1] = int(dir_tally[rv][1]) + 1
	if int(dir_tally[true][0]) + int(dir_tally[false][0]) > 0:
		lines.append("BY DIRECTION  forward: %d runs, %d died or went to the background   reverse: %d runs, %d died or went to the background" % [dir_tally[false][0], dir_tally[false][1], dir_tally[true][0], dir_tally[true][1]])
	if not issues.is_empty():
		lines.append("")
		lines.append("PROBLEMS TO LOOK AT")
		for it in issues:
			lines.append("  - " + str(it))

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
