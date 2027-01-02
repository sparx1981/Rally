class_name BenchmarkPages
extends RefCounted
## The benchmark: its menu page, and the runner that plays each scenario and carries on after a crash. The list of scenarios and
## the report live in AutoTest.

var app: App
## Plays a list of scenarios with the autopilot, measures them and writes a report. Survives crashes: see AutoTest.
var _at_running := false
var _at_cancel := false
var _at_banner: Label
var _at_cli := false


func _init(for_app: App) -> void:
	app = for_app


func _autotest_boot() -> void:
	var st := AutoTest.load_state()
	if AutoTest.note_crash_if_any(st, GameLog.prev_unclean, GameLog.prev_text):
		AutoTest.save_state(st)
	var flag := ""
	for a in DevArgs.all():
		if a == "--autotest" or a.begins_with("--autotest="):
			flag = a.substr(11) if a.length() > 11 else "full"
			_at_cli = true
	# Android cannot take command-line arguments, so tools/android/stage_survey.ps1 drops a request file instead.
	var req_path := "user://autotest_request.txt"
	if FileAccess.file_exists(req_path):
		flag = FileAccess.get_file_as_string(req_path).strip_edges()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(req_path))
		if flag != "":
			st = {}   # a new request replaces any older unfinished run
			_at_cli = true
	if not st.is_empty() and bool(st.get("active", false)):
		if flag == "":
			await _autotest_resume_prompt(st)
		else:
			_autotest_run(st)
		return
	if flag != "":
		_autotest_run(_autotest_new(flag))


func _autotest_new(suite_name: String) -> Dictionary:
	return {"active": true, "suite": suite_name, "idx": 0, "in_scenario": false, "results": [], "list": AutoTest.suite(suite_name),
		"build": FileAccess.get_file_as_string("res://build_id.txt").strip_edges() if FileAccess.file_exists("res://build_id.txt") else "dev",
		"preset": str(Settings.g("preset")), "render_scale": Settings.g("render_scale"), "fps": Settings.g("fps"),
		"orig": {"gfx": _gfx_snapshot(), "weather_turns": Settings.g("weather_turns"), "camera": Settings.g("camera"), "time_moves": Settings.g("time_moves"), "glass_fx": Settings.g("glass_fx"), "opponents": Settings.g("opponents"), "car": Game.car_index, "shadows": Settings.g("shadows"), "msaa": Settings.g("msaa"), "render_scale": Settings.g("render_scale")}}


func _autotest_resume_prompt(st: Dictionary) -> void:
	var done := (st["results"] as Array).size()
	var total := (st["list"] as Array).size()
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", PaperTheme.INK)
	lbl.position = Vector2(48, 640)
	app.menu.add_child(lbl)
	var cancel := [false]   # an array, because a lambda only gets a copy of a plain local
	var btn := app.menu_parts._button("Cancel the test", func(): cancel[0] = true, 300)
	btn.position = Vector2(48, 580)
	app.menu.add_child(btn)
	for k in range(6, 0, -1):
		lbl.text = "An automatic test was interrupted (%d of %d done). Resuming in %d..." % [done, total, k]
		await app.get_tree().create_timer(1.0).timeout
		if not is_instance_valid(lbl):
			return   # the player went to another menu: do not start a test over it (it is offered again next launch)
		if cancel[0]:
			break
	lbl.queue_free()
	btn.queue_free()
	if cancel[0]:
		_autotest_finish(st, true)
	else:
		_autotest_run(st)


func _autotest_run(st: Dictionary) -> void:
	if _at_running:
		return
	_at_running = true
	Unlock.force_full = true   # tests use every car and stage
	Settings.hold_saves = true
	_at_cancel = false
	GameLog.note("TEST", "suite %s started at scenario %d of %d" % [str(st.get("suite", "?")), int(st["idx"]) + 1, (st["list"] as Array).size()])
	var layer := CanvasLayer.new()
	layer.layer = 30
	app.add_child(layer)
	_at_banner = Label.new()
	_at_banner.add_theme_font_size_override("font_size", 22)
	_at_banner.add_theme_color_override("font_color", Color.WHITE)
	_at_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_at_banner.add_theme_constant_override("outline_size", 6)
	_at_banner.position = Vector2(16, 8)
	layer.add_child(_at_banner)
	var stop := app.menu_parts._button("Stop test", func(): _at_cancel = true, 200)
	stop.theme = PaperTheme.get_theme()
	stop.position = Vector2(16, 56)
	layer.add_child(stop)
	var list: Array = st["list"]
	var comparing := not list.is_empty() and bool(list[0].get("comparison", false))
	if comparing:
		app.governor.set_process(false)
	while int(st["idx"]) < list.size() and not _at_cancel:
		var i := int(st["idx"])
		st["in_scenario"] = true
		AutoTest.save_state(st)
		_at_banner.text = "Automatic test %d/%d: %s" % [i + 1, list.size(), str(list[i]["label"])]
		var r := await _autotest_scenario(list[i])
		(st["results"] as Array).append(r)
		st["idx"] = i + 1
		st["in_scenario"] = false
		AutoTest.save_state(st)
	layer.queue_free()
	if comparing:
		app.governor.set_process(true)
	_at_running = false
	Unlock.force_full = false
	_autotest_finish(st, _at_cancel)


func _autotest_finish(st: Dictionary, cancelled: bool) -> void:
	Settings.hold_saves = false   # the player's own settings are written back below
	Settings.scale_override = 1.0
	var orig: Dictionary = st.get("orig", {})
	Game.time_of_day = -1
	Game.weather_override = -1
	if orig.has("camera"):
		Settings.set_value("camera", orig["camera"])
		Settings.set_value("time_moves", orig["time_moves"])
		Settings.set_value("glass_fx", orig.get("glass_fx", true))
		Settings.set_value("opponents", orig.get("opponents", 5))
		Settings.set_value("weather_turns", orig.get("weather_turns", false))
		_gfx_restore(orig.get("gfx", {}))
		Settings.set_value("snow_depth", orig.get("gfx",{}).get("snow_depth",true))
		for gk in ["shadows", "msaa", "render_scale"]:
			if orig.has(gk):
				Settings.set_value(gk, orig[gk])
		Game.car_index = int(orig.get("car", Game.car_index))
	st["active"] = false
	st["in_scenario"] = false
	AutoTest.save_state(st)
	var report := AutoTest.format_report(st) + ("\n(stopped early)" if cancelled else "")
	var f := FileAccess.open(AutoTest.REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(report)
		f.close()
	app._clear_race()
	var auto_path := GameLog.export_to_file()   # a full log file is written after every test
	if _at_cli:
		print(report)
		print("EXPORT ", GameLog.export_to_file())
		var bad := (st["results"] as Array).any(func(r): return str(r["result"]) != "OK")
		app.get_tree().quit(1 if bad else 0)
		return
	app._title()
	_autotest_view(func(): app._title(), auto_path)


## A hazard that this stage really has (barrier kind, bridge or a track feature), rotating so different ones get tested.
var _hz_rot := 0


func _autotest_hazard(stage_i: int) -> String:
	var tr := Track.new()
	var def: Dictionary = Catalog.stages()[stage_i]
	var opts: Array = []
	if app.race != null and app.race.stage != null:
		tr = app.race.stage.track
		for bar in tr.barriers:
			if str(bar["kind"]) not in opts:
				opts.append(str(bar["kind"]))
		if not tr.bridges.is_empty():
			opts.append("bridge")
		for f in tr.features:
			if str(f["type"]) not in opts:
				opts.append(str(f["type"]))
	if opts.is_empty():
		return ""
	_hz_rot += 1
	return str(opts[_hz_rot % opts.size()])


func _gfx_snapshot() -> Dictionary:
	var d := {"preset": Settings.g("preset"), "relief": Settings.g("relief"), "glow": Settings.g("glow"), "dirt_depth": Settings.g("dirt_depth"), "light_halos": Settings.g("light_halos"), "popups": Settings.g("popups")}
	for k in Settings.GRAPHICS_KEYS + Settings.GRAPHICS_EXTRA + ["base_preset","snow_depth","debug_hud"]:
		d[k] = Settings.g(k)
	return d


func _gfx_restore(d: Dictionary) -> void:
	if d.is_empty():
		return
	for k in d.keys():
		Settings.data[k] = d[k]
	Settings.save_settings()
	Settings.apply()
	Settings.changed.emit("preset")


## A small JPEG of what the player would see, kept with the report (user://autotest_shots/).
func _autotest_shot(label: String) -> void:
	var img := app.get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() > 1000:
		img.resize(1000, int(1000.0 * img.get_height() / img.get_width()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://autotest_shots"))
	var nm := label.to_lower()
	for ch in ["[", "]", "#", " ", "/", "(", ")", ":", ",", "'"]:
		nm = nm.replace(ch, "_")
	nm = nm.lstrip("_")
	img.save_jpg("user://autotest_shots/%s.jpg" % nm, 0.82)


## A menu screen instead of a race: build it, let it settle, then watch frame times for sc.secs seconds.
func _autotest_menu_scenario(sc: Dictionary) -> Dictionary:
	Game.mode = Game.Mode.TIME_TRIAL
	Game.stage_index = 0
	Game.car_index = int(sc.get("car", 0))
	Settings.data.merge({"fps": 0, "supersample": 1.0, "render_scale": 1.0, "season": 0, "show_fps": false, "debug_hud": false}, true)
	Settings.apply_preset(str(sc.get("tier", "medium")))
	Settings.scale_override = 1.0
	Settings.apply()
	match str(sc["screen"]):
		"title": app._title()
		"car": app._car_select()
		"event": app.events._event_type()
		"stages": app.events._stage_carousel(false)
		"settings": app.settings_pages._settings()
	GameLog.event("TEST", "scenario: %s" % str(sc["label"]))
	var res := {"label": sc["label"], "stage": 0, "result": "OK", "comparison": true}
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var temp0 := AutoTest.device_temp()
	await app.get_tree().create_timer(3.0).timeout   # settle: shaders, fonts and the 3D preview
	var frames: Array = []
	var t_end := Time.get_ticks_msec() + int(sc["secs"]) * 1000
	var prev := Time.get_ticks_usec()
	var worst := 0.0
	var hitches := 0
	var draws := 0
	var vram := 0.0
	while Time.get_ticks_msec() < t_end and not _at_cancel:
		await app.get_tree().process_frame
		var cur := Time.get_ticks_usec()
		var ms := float(cur - prev) / 1000.0
		prev = cur
		frames.append(ms)
		worst = maxf(worst, ms)
		if ms > 50.0:
			hitches += 1
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		vram = maxf(vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	if frames.is_empty():
		res["result"] = "STOPPED"
		return res
	var sorted := frames.duplicate()
	sorted.sort()
	var mean := 0.0
	for m in frames:
		mean += float(m)
	mean /= float(frames.size())
	res["fps"] = 1000.0 / maxf(mean, 0.001)
	res["low1"] = 1000.0 / maxf(AutoTest.percentile(sorted, 0.99), 0.001)
	res["worst"] = worst
	res["hitches"] = hitches
	res["mem0"] = mem0
	res["mem1"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	res["t0"] = temp0
	res["t1"] = AutoTest.device_temp()
	res["vram"] = vram
	res["draws"] = draws
	res["s"] = 0.0
	res["flags"] = []
	res["counts"] = GameLog.counts.duplicate()
	GameLog.note("TEST", "menu done: %s fps=%d low1=%d worst=%dms" % [str(sc["label"]), int(res["fps"]), int(res["low1"]), int(worst)])
	app._title()
	await app.get_tree().process_frame
	return res


func _autotest_scenario(sc: Dictionary) -> Dictionary:
	if sc.has("screen"):
		return await _autotest_menu_scenario(sc)
	Game.mode = Game.Mode.RACE if int(sc.get("mode", 0)) == 2 else Game.Mode.TIME_TRIAL
	Game.stage_index = int(sc["stage"])
	Game.time_of_day = int(sc["tod"])
	Game.weather_override = int(sc["wx"])
	Settings.set_value("camera", int(sc["cam"]))
	Settings.set_value("time_moves", bool(sc["moves"]))
	Settings.set_value("glass_fx", bool(sc.get("glass", true)))
	Settings.set_value("weather_turns", bool(sc.get("turn", false)))
	if sc.has("tier"):
		var tr := str(sc["tier"])
		if sc.get("comparison", false):
			Settings.data.merge({"fps": 0, "supersample": 1.0, "render_scale": 1.0, "season": 0, "show_fps": false, "debug_hud": false, "snow_depth": true}, true)
		Settings.apply_preset(tr)
		Settings.set_value("dirt_depth", tr != "low")
	_at_set_undo = {}
	for k in (sc.get("set", {}) as Dictionary):
		_at_set_undo[k] = Settings.g(k)   # put back after this run, so one run's switch never leaks into the next
		Settings.set_value(k, (sc["set"] as Dictionary)[k])
	Settings.scale_override = float(sc.get("scale", 1.0))
	Settings.apply()
	if sc.has("car"):
		Game.car_index = int(sc["car"])
	if sc.has("opp"):
		Settings.set_value("opponents", int(sc["opp"]))
	app._shot["autopilot"] = true
	# Loading screen: how long it takes and how smooth it is (frame times sampled while _start_race runs).
	var load_t0 := Time.get_ticks_msec()
	var load_frames: Array = []
	var load_prev := [Time.get_ticks_usec()]
	var load_sampler := func():
		var cur := Time.get_ticks_usec()
		load_frames.append(float(cur - load_prev[0]) / 1000.0)
		load_prev[0] = cur
	app.get_tree().process_frame.connect(load_sampler)
	await app._start_race()
	app.get_tree().process_frame.disconnect(load_sampler)
	var load_ms := Time.get_ticks_msec() - load_t0
	var load_sum := 0.0
	var load_worst := 0.0
	for lf in load_frames:
		load_sum += float(lf)
		load_worst = maxf(load_worst, float(lf))
	app._shot.erase("autopilot")
	GameLog.event("TEST", "scenario: %s" % str(sc["label"]))
	if sc.has("at"):
		app.race.skip_to_s(float(sc["at"]))
	if bool(sc.get("hazard", false)):
		var hz := _autotest_hazard(int(sc["stage"]))
		if hz != "":
			app.race.skip_to_hazard(hz)
			GameLog.event("TEST", "start moved to the first %s" % hz)
	var shot_done := false
	var last_probe := Time.get_ticks_msec()
	var damage_samples := 0
	var damage_us := 0
	var contact_peak_us := 0
	var next_bump := float(sc.get("bump", 0))
	var stuck_events := 0
	GameLog.note("TEST", "scenario start: %s (stage %d, %d s)" % [str(sc["label"]), int(sc["stage"]), int(sc["secs"])])
	var res := {"label": sc["label"], "stage": sc["stage"], "result": "OK", "load_ms": load_ms,
		"load_fps": 1000.0 * float(load_frames.size()) / maxf(load_sum, 1.0), "load_worst": load_worst,
		"cap_asked": int(Settings.g("fps")), "pace_drops": 0}
	var pace0: int = app.governor.pace_drops if app.governor != null else 0
	var comparison := bool(sc.get("comparison", false))
	if comparison:
		res.merge({"stage_id": app.race.stage.def.id, "weather": app.race.stage.def.weather, "camera": app.race.camera.view_index(),
			"settings": _gfx_snapshot(), "cap": Engine.max_fps, "scale": app.get_viewport().scaling_3d_scale,
			"viewport": str(app.get_viewport().size), "power_start": GameLog.power_text()})
	var frames: Array = []
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var temp0 := AutoTest.device_temp()
	var t0 := Time.get_ticks_msec()
	var t_end := t0 + int(sc["secs"]) * 1000
	var worst := 0.0
	var hitches := 0
	var draws := 0
	var vram := 0.0
	var last_s := app.race.player.s
	var last_move := t0
	var last_move_rt := 0.0
	var stuck := false
	var seen := {}        # problem name -> times seen (screen look, stalls)
	var stalls := 0
	_probe_prev = -1.0
	_probe_same = 0
	_probe_proc = 0
	var stream_peak_us := 0
	var previous_us := Time.get_ticks_usec()
	var unwedge0 := int(GameLog.counts.get("UNWEDGE", 0))
	var err0 := int(GameLog.counts.get("ERROR", 0))
	var trend_every := float(sc.get("trend", 0.0))
	var trend_next := t0 + int(trend_every * 1000.0)
	var trend: Array = []
	var trend_ms := 0.0
	var trend_n := 0
	while Time.get_ticks_msec() < t_end and not _at_cancel and app.race != null and app.race.state != Race.State.DONE:
		await app.get_tree().process_frame
		if app.race == null:
			break
		var now := Time.get_ticks_msec()
		var ms := app.get_process_delta_time() * 1000.0
		var current_us := Time.get_ticks_usec()
		if comparison:
			ms = (current_us - previous_us) / 1000.0
		previous_us = current_us
		if now - t0 > (5000 if comparison else 1500):
			var stream_us := app.race.stage.scenery.stream_us if app.race.stage.scenery else 0
			stream_peak_us = maxi(stream_peak_us, stream_us)
			frames.append(ms)
			trend_ms += ms
			trend_n += 1
			worst = maxf(worst, ms)
			if ms > 50.0:
				hitches += 1
			if ms > 400.0:
				stalls += 1
				GameLog.event("STALL", "one frame took %d ms at t=%.1fs (s=%.0f stream_us=%d brake=%.2f)" % [int(ms), float(now - t0) / 1000.0, app.race.player.s, stream_us, app.race.player.service_brake])
		if bool(sc.get("shots", false)) and now - t0 > 2000 and (now - t0) / 700 != int(sc.get("_last_shot", -1)):
			sc["_last_shot"] = (now - t0) / 700
			_autotest_shot("%s_s%04d" % [str(sc["label"]), int(app.race.player.s)])
		if bool(sc.get("shot", false)) and not shot_done and now - t0 > int(sc.get("shot_at", 9000)):
			shot_done = true
			_autotest_shot(str(sc["label"]))
		if not comparison and now - last_probe > 1500 and DisplayServer.get_name() != "headless":
			last_probe = now
			for pf in _autotest_probe(float(now - t0) / 1000.0):
				seen[pf] = int(seen.get(pf, 0)) + 1
		if trend_every > 0.0 and now >= trend_next:
			trend_next += int(trend_every * 1000.0)
			var tp := {"t": float(now - t0) / 1000.0, "fps": 1000.0 * float(trend_n) / maxf(trend_ms, 1.0),
				"mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
				"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
			trend.append(tp)
			trend_ms = 0.0
			trend_n = 0
			GameLog.note("TREND", "t=%ds fps=%d mem=%dMB vram=%dMB nodes=%d objs=%d draws=%d s=%d" % [int(tp["t"]), int(tp["fps"]), int(tp["mem"]), int(tp["vram"]), int(tp["nodes"]), int(tp["objs"]), int(tp["draws"]), int(app.race.player.s)])
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		vram = maxf(vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
		# Measured in race time, not wall time, so a very slow machine cannot look "stuck" while the race has hardly started.
		if absf(app.race.player.s - last_s) > 3.0 or app.race.state != Race.State.RACING:
			last_s = app.race.player.s
			last_move_rt = app.race.race_time
		elif app.race.race_time - last_move_rt > 10.0:
			stuck = true
			stuck_events += 1
			GameLog.event("TEST", "autopilot stuck at s=%.0f; putting the car back on the road" % app.race.player.s)
			app.race.player.place_at(app.race.player.s, 0.0)
			last_move_rt = app.race.race_time
		# Identical scripted contacts without changing the autopilot trajectory.
		if sc.get("damage_test",false) and damage_samples < 6 and now-t0 >= 6000+damage_samples*1100:
			var target: Car = app.race.player
			var impact := target.pos + target.right_axis()*target.half_wid
			var began := Time.get_ticks_usec()
			target.add_damage(impact,16.)
			var contact_us := Time.get_ticks_usec()-began
			damage_us += contact_us
			contact_peak_us = maxi(contact_peak_us,contact_us)
			damage_samples += 1
		if next_bump > 0.0 and float(now - t0) / 1000.0 > next_bump and app.race.state == Race.State.RACING:
			next_bump += float(sc["bump"])
			var pl: Car = app.race.player
			var side := 1.0 if int(next_bump) % 2 == 0 else -1.0
			pl.vel += app.race.stage.track.nrm[pl.track_i] * side * 22.0
			GameLog.event("TEST", "forced knock towards the %s side" % ("right" if side > 0.0 else "left"))
	if frames.is_empty():
		res["result"] = "STOPPED"
		GameLog.end_level("autotest scenario stopped")
		app._clear_race()
		await app.get_tree().process_frame
		return res
	var sorted := frames.duplicate()
	sorted.sort()
	var mean := 0.0
	for m in frames:
		mean += float(m)
	mean = mean / maxf(1.0, float(frames.size()))
	res["fps"] = 1000.0 / maxf(mean, 0.001)
	res["pace_drops"] = (app.governor.pace_drops - pace0) if app.governor != null else 0
	if comparison:
		if sc.get("damage_test",false):
			res.damage_hits = damage_samples
			res.damage_us = damage_us
			res.contact_peak_us = contact_peak_us
			res.apply_us = app.race.player.damage_apply_us
			res.apply_peak_us = app.race.player.damage_peak_us
			res.worker_us = app.race.player.damage_worker_us
			res.damage_vertices = app.race.player.damage_vertex_count()
			res.damage_pending = app.race.player.damage_pending()
			res.dents = app.race.player.body_dents
			res.hinges = app.race.player.loose_panels.size()
		res.frames = frames.size()
		res.sample_s = frames.size() * mean / 1000.
		res.power_end = GameLog.power_text()
		res.partial = _at_cancel or Time.get_ticks_msec() < t_end
		for pct in [50,90,95,99]:
			res["p%d_ms" % pct] = AutoTest.percentile(sorted,pct / 100.)
		for budget in [30,60]:
			var missed := 0
			for duration in frames:
				if duration > 1000. / budget + .5:
					missed += 1
			res["over_%dfps_budget_pct" % budget] = 100. * missed / frames.size()
		var window := maxi(1,frames.size()/3)
		var first_ms := 0.
		var last_ms := 0.
		for j in window:
			first_ms += frames[j]
			last_ms += frames[-1-j]
		res.first_third_fps = 1000. * window / maxf(first_ms,.001)
		res.last_third_fps = 1000. * window / maxf(last_ms,.001)
	res["low1"] = 1000.0 / maxf(AutoTest.percentile(sorted, 0.99), 0.001)
	res["worst"] = worst
	res["stream_peak_us"] = stream_peak_us
	res["hitches"] = hitches
	res["mem0"] = mem0
	res["t0"] = temp0
	res["t1"] = AutoTest.device_temp()
	res["mem1"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	res["vram"] = vram
	res["draws"] = draws
	res["s"] = app.race.player.s if app.race else last_s
	res["stuck"] = stuck
	res["stuck_events"] = stuck_events
	if not trend.is_empty():
		res["trend"] = trend
	res["counts"] = GameLog.counts.duplicate()
	# Anything that points at a real problem turns the scenario from OK to FLAG, with the reasons listed in the report.
	var flags: Array = []
	for pk in seen.keys():
		var label := {"blank": "the screen went black", "glitch": "dark screen with orange lines (the black-screen glitch)", "frozen": "the picture froze while the car was moving", "not drawing": "the game ran but frames stopped reaching the screen"}
		flags.append("%s (%d look%s)" % [str(label.get(pk, pk)), int(seen[pk]), "" if int(seen[pk]) == 1 else "s"])
	if stalls > 0:
		flags.append("%d frame(s) took over 400 ms (worst %d ms)" % [stalls, int(worst)])
	var wedged := int(GameLog.counts.get("UNWEDGE", 0)) - unwedge0
	if wedged > 0:
		flags.append("a car was wedged against scenery %d time(s) and had to be lifted out" % wedged)
	if stuck:
		flags.append("the autopilot got stuck and was put back on the road")
	if float(res["fps"]) < 20.0 and OS.has_feature("android"):
		flags.append("very slow: %d fps average" % int(res["fps"]))
	var errs := int(GameLog.counts.get("ERROR", 0)) - err0
	if errs > 0:
		flags.append("%d error line(s) in the log during this run" % errs)
	res["flags"] = flags
	if not flags.is_empty():
		res["result"] = "FLAG"
	GameLog.note("TEST", "scenario done: %s fps=%d low1=%d worst=%dms hitches=%d mem %d->%d vram=%d stuck=%s" % [str(sc["label"]), int(res["fps"]), int(res["low1"]), int(worst), hitches, int(mem0), int(res["mem1"]), int(vram), str(stuck)])
	GameLog.end_level("autotest scenario done")
	for uk in _at_set_undo.keys():
		Settings.set_value(uk, _at_set_undo[uk])
	Settings.scale_override = 1.0
	Settings.apply()
	app._clear_race()
	await app.get_tree().process_frame
	await app.get_tree().process_frame
	GameLog.note("ORPHANS", GameLog.orphan_summary())
	GameLog.note("PROCESS", GameLog.power_text())
	# A pause on the quiet menu between runs lets the phone cool, so heat does not skew the comparison with the next run.
	var cool := int(sc.get("cool", 0))
	if cool > 0:
		GameLog.note("TEST", "cooling down for %d s" % cool)
		for c in cool:
			if _at_cancel:
				break
			_at_banner.text = "Letting the phone cool: %s left" % _clock(cool - c)
			await app.get_tree().create_timer(1.0).timeout
	# Then wait for the battery to cool to a steady start temperature (when the phone reports it), up to a limit, so runs are comparable.
	var t_now := float(AutoTest.device_temp().get("batt", -1.0))
	if t_now > AutoTest.COOL_TARGET_C and not _at_cancel:
		GameLog.note("TEST", "waiting for the phone to cool: %.1f C, target %.1f C, up to %d s" % [t_now, AutoTest.COOL_TARGET_C, AutoTest.COOL_MAX_S])
		var waited := 0
		while waited < AutoTest.COOL_MAX_S and not _at_cancel:
			# The screen is blank while this runs: without a message it looks as if the test has stopped.
			_at_banner.text = "Cooling the phone: %.1f C, waiting for %.1f C. Carries on within %s" % [
				t_now, AutoTest.COOL_TARGET_C, _clock(AutoTest.COOL_MAX_S - waited)]
			await app.get_tree().create_timer(1.0).timeout
			waited += 1
			if waited % 5 == 0:   # reading the battery temperature every second is not worth it
				t_now = float(AutoTest.device_temp().get("batt", -1.0))
				if t_now <= AutoTest.COOL_TARGET_C:
					break
		res["cooled_s"] = waited
		GameLog.note("TEST", "cool wait over after %d s at %.1f C" % [waited, t_now])
	return res


static func _clock(seconds: int) -> String:
	return "%d:%02d" % [int(seconds / 60.0), seconds % 60]


## Looks at what is really on screen every second or two. Returns the problems it saw ("blank", "frozen", "glitch",
## "not drawing") so the scenario can be flagged, and logs every look so a display glitch shows up in the export.
var _probe_prev := -1.0
var _probe_same := 0
var _probe_proc := 0
var _probe_drawn := 0


func _autotest_probe(t: float) -> Array:
	var found: Array = []
	var proc := Engine.get_process_frames()
	var drawn := Engine.get_frames_drawn()
	# The game keeps running but nothing reaches the screen: process frames advance and drawn frames do not.
	if _probe_proc > 0 and proc - _probe_proc > 30 and drawn - _probe_drawn < 5:
		found.append("not drawing")
		GameLog.event("BLANK", "t=%.0f NOT DRAWING: %d game frames but only %d drawn since the last look" % [t, proc - _probe_proc, drawn - _probe_drawn])
	_probe_proc = proc
	_probe_drawn = drawn
	var img := app.get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		GameLog.event("SCREEN", "t=%.0f could not read the screen" % t)
		return found
	img.resize(32, 18, Image.INTERPOLATE_NEAREST)
	var sum := 0.0
	var dark := 0
	var orange := 0
	for y in 18:
		for x in 32:
			var c := img.get_pixel(x, y)
			var l := c.get_luminance()
			sum += l
			if l < 0.03:
				dark += 1
			if c.r > 0.15 and c.g < c.r * 0.7 and c.b < 0.1:
				orange += 1
	var mean := sum / 576.0
	var tag := "SCREEN"
	var note := ""
	if dark > 520:
		note = "  MOSTLY BLACK"
		tag = "BLANK"
		found.append("blank")
	elif dark > 380 and orange >= 2:
		note = "  DARK WITH ORANGE LINES (the black-screen glitch)"
		tag = "BLANK"
		found.append("glitch")
	var moving: bool = app.race != null and app.race.player != null and app.race.state == Race.State.RACING and app.race.player.speed() > 3.0
	if absf(mean - _probe_prev) < 0.00001:
		_probe_same += 1
		note += "  UNCHANGED since last look (x%d)" % _probe_same
		if _probe_same >= 3 and moving:
			found.append("frozen")
			tag = "BLANK"
			note += "  FROZEN while the car moves"
	else:
		_probe_same = 0
	_probe_prev = mean
	GameLog.event(tag, "t=%.0f brightness=%.3f dark_cells=%d/576 orange_cells=%d%s" % [t, mean, dark, orange, note])
	return found


var _at_set_undo := {}
var _at_sel := "tiers"
var _at_stage := 17   # stage for the long tests; -1 = every forward stage
var _at_preset := "ultra"   # preset for the tests that offer a choice (feature sweep, cockpit cost, resolution scale)


## The suite name to run: the long tests carry the chosen stage and preset ("sweep:17:low", "long:all", "resscale:low").
func _at_suite_name(key: String) -> String:
	for e: Dictionary in AutoTest.CATALOG:
		if str(e["key"]) == key:
			var out := key
			if bool(e.get("staged", false)):
				out += ":%s" % ("all" if _at_stage < 0 else str(_at_stage))
			if bool(e.get("preset_pick", false)):
				out += ":" + _at_preset
			return out
	return key


var _at_more := false   # the older checks (stability, crash hunts) stay hidden unless asked for


## The test planner: pick a suite from a drop-down, see what it covers and how long it takes, start it. Results sit beside it.
func _autotest_view(back: Callable, exported := "") -> void:
	var pg := app._page("Automatic test", back, true)
	var content: VBoxContainer = pg["content"]
	content.add_theme_constant_override("separation", 14)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(cols)

	# ---- left: the planner card
	var plan := PanelContainer.new()
	plan.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 12, 8))
	plan.custom_minimum_size = Vector2(560, 0)
	cols.add_child(plan)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 7)
	plan.add_child(pv)
	var kicker := Label.new()
	kicker.text = "CHOOSE A TEST"
	kicker.add_theme_font_size_override("font_size", 18)
	kicker.add_theme_color_override("font_color", PaperTheme.ACCENT)
	var nav := HBoxContainer.new()
	pv.add_child(nav)
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(kicker)
	# A scrolling list of tests, grouped, instead of a drop-down: easy to drag on a touch screen.
	var pick_scroll := ScrollContainer.new()
	pick_scroll.custom_minimum_size = Vector2(0, 128)
	pick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pick_scroll.scroll_deadzone = 5
	pick_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pick_scroll.get_v_scroll_bar().custom_minimum_size.x = 28
	for direction in [-1,1]:
		var step: int = direction
		var page := app.menu_parts._button("Up" if step < 0 else "Down",func():
			pick_scroll.scroll_vertical += step * maxi(60,int(pick_scroll.size.y)-60),112)
		page.custom_minimum_size.y = 54
		nav.add_child(page)
	pick_scroll.follow_focus = true
	pv.add_child(pick_scroll)
	var pick_list := VBoxContainer.new()
	pick_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick_list.mouse_filter = Control.MOUSE_FILTER_PASS
	pick_list.add_theme_constant_override("separation", 6)
	pick_scroll.add_child(pick_list)
	var pick_btns := {}
	var last_group := ""
	for entry: Dictionary in AutoTest.CATALOG:
		if bool(entry.get("hidden", false)) and not _at_more:
			continue
		if str(entry["group"]) != last_group:
			last_group = str(entry["group"])
			var gl := Label.new()
			gl.text = last_group.to_upper()
			gl.add_theme_font_size_override("font_size", 15)
			gl.add_theme_color_override("font_color", PaperTheme.ACCENT)
			pick_list.add_child(gl)
		var tb := app.menu_parts._button(str(entry["name"]), func(): pass, 0)
		tb.add_theme_color_override("font_color", PaperTheme.INK)
		tb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.mouse_filter = Control.MOUSE_FILTER_PASS
		tb.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		tb.clip_text = true
		tb.custom_minimum_size.y = 54
		tb.add_theme_font_size_override("font_size", 22)
		pick_list.add_child(tb)
		pick_btns[str(entry["key"])] = tb
	if not _at_more:
		var more := app.menu_parts._button("Show older tests", func():
			_at_more = true
			_autotest_view(back, exported), 0)
		more.custom_minimum_size.y = 44
		more.add_theme_font_size_override("font_size", 18)
		pick_list.add_child(more)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 34)
	title.visible = false   # the drop-down already shows the name
	pv.add_child(title)
	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 20)
	desc.custom_minimum_size = Vector2(500, 0)
	pv.add_child(desc)
	var facts := Label.new()
	facts.add_theme_font_size_override("font_size", 17)
	pv.add_child(facts)
	# Stage chooser for the long tests: step through the forward stages, or run them all.
	var stage_row := HBoxContainer.new()
	stage_row.add_theme_constant_override("separation", 8)
	pv.add_child(stage_row)
	var stage_lbl := Label.new()
	stage_lbl.add_theme_font_size_override("font_size", 20)
	stage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_lbl.clip_text = true
	var refresh_ref := [Callable()]
	var stage_ids := AutoTest.forward_stages()
	var step_stage := func(dir: int) -> void:
		# order: all, then each forward stage
		var pos := -1 if _at_stage < 0 else stage_ids.find(_at_stage)
		pos = posmod(pos + 1 + dir, stage_ids.size() + 1) - 1
		_at_stage = -1 if pos < 0 else stage_ids[pos]
		(refresh_ref[0] as Callable).call()
	var prev_b := app.menu_parts._button("<", func(): step_stage.call(-1), 0)
	var next_b := app.menu_parts._button(">", func(): step_stage.call(1), 0)
	for sb: Button in [prev_b, next_b]:
		sb.custom_minimum_size = Vector2(64, 50)
	stage_row.add_child(prev_b)
	stage_row.add_child(stage_lbl)
	stage_row.add_child(next_b)
	# Preset chooser for the tests that can run at any preset.
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	pv.add_child(preset_row)
	var preset_lbl := Label.new()
	preset_lbl.add_theme_font_size_override("font_size", 20)
	preset_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var step_preset := func(dir: int) -> void:
		var tp: Array = AutoTest.TEST_PRESETS
		_at_preset = str(tp[posmod(tp.find(_at_preset) + dir, tp.size())])
		(refresh_ref[0] as Callable).call()
	var pprev_b := app.menu_parts._button("<", func(): step_preset.call(-1), 0)
	var pnext_b := app.menu_parts._button(">", func(): step_preset.call(1), 0)
	for pb2: Button in [pprev_b, pnext_b]:
		pb2.custom_minimum_size = Vector2(64, 50)
	preset_row.add_child(pprev_b)
	preset_row.add_child(preset_lbl)
	preset_row.add_child(pnext_b)
	var start := app.menu_parts._button("Start this test", func(): pass, 0)
	start.custom_minimum_size = Vector2(0, 84)
	start.add_theme_font_size_override("font_size", 34)
	start.add_theme_stylebox_override("normal", PaperTheme.box(PaperTheme.ACCENT, PaperTheme.EDGE, 3, 12, 6))
	start.add_theme_stylebox_override("hover", PaperTheme.box(PaperTheme.ACCENT.lightened(0.12), PaperTheme.EDGE, 3, 12, 6))
	start.add_theme_stylebox_override("pressed", PaperTheme.box(PaperTheme.ACCENT.darkened(0.12), PaperTheme.EDGE, 3, 12, 2))
	start.add_theme_color_override("font_color", Color("#fff6e4"))
	start.add_theme_color_override("font_hover_color", Color("#fff6e4"))
	start.add_theme_color_override("font_pressed_color", Color("#fff6e4"))
	pv.add_child(start)
	var fine := Label.new()
	fine.text = "Leave the phone alone while it runs. If the game crashes, reopen it and the test carries on."
	fine.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fine.add_theme_font_size_override("font_size", 16)
	fine.modulate = Color(1, 1, 1, 0.75)
	pv.add_child(fine)

	var show_suite := func(key: String, animate: bool) -> void:
		_at_sel = key
		var entry: Dictionary = {}
		for e: Dictionary in AutoTest.CATALOG:
			if str(e["key"]) == key:
				entry = e
		var staged_entry := bool(entry.get("staged", false))
		stage_row.visible = staged_entry
		preset_row.visible = bool(entry.get("preset_pick", false))
		preset_lbl.text = "Preset: %s" % _at_preset.capitalize()
		if staged_entry:
			stage_lbl.text = "Stage: ALL forward stages" if _at_stage < 0 else "Stage: %s" % str((Catalog.stages()[_at_stage] as Dictionary)["name"])
		var sm := AutoTest.summary(AutoTest.suite(_at_suite_name(key)))
		title.text = str(entry["name"])
		desc.text = str(entry["desc"])
		start.text = "Start  ·  %d runs, about %d min" % [int(sm["runs"]), int(sm["minutes"])]
		facts.text = "Stages %d   |   Cars %d   |   Weather %d   |   Cameras %d" % [sm.stages, sm.cars, sm.weather, sm.cameras]
		if animate:
			for n: Control in [title, desc]:
				n.modulate.a = 0.0
				n.create_tween().tween_property(n, "modulate:a", 1.0, 0.2)
	var paint_picks := func():
		for k in pick_btns.keys():
			var pb: Button = pick_btns[k]
			if str(k) == _at_sel:
				pb.add_theme_stylebox_override("normal", PaperTheme.box(PaperTheme.CREAM_HI))
			else:
				pb.remove_theme_stylebox_override("normal")
	refresh_ref[0] = func(): show_suite.call(_at_sel, false)
	show_suite.call(_at_sel, false)
	paint_picks.call()
	pick_scroll.ensure_control_visible.call_deferred(pick_btns[_at_sel])
	for k in pick_btns.keys():
		var kk: String = str(k)
		(pick_btns[k] as Button).pressed.connect(func():
			show_suite.call(kk, true)
			paint_picks.call())
	start.pressed.connect(func():
		start.disabled = true
		while app.governor.is_benchmarking():
			await app.get_tree().process_frame
			if not is_instance_valid(start):
				return
		_autotest_run(_autotest_new(_at_suite_name(_at_sel))))

	# ---- right: results
	var res := PanelContainer.new()
	res.add_theme_stylebox_override("panel", PaperTheme.box(Color("#efe3c8"), PaperTheme.EDGE, 3, 12, 8))
	res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(res)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	res.add_child(rv)
	var report := FileAccess.get_file_as_string(AutoTest.REPORT_PATH) if FileAccess.file_exists(AutoTest.REPORT_PATH) else ""
	var rk := Label.new()
	rk.text = "LAST REPORT"
	rk.add_theme_font_size_override("font_size", 18)
	rk.add_theme_color_override("font_color", PaperTheme.ACCENT)
	rv.add_child(rk)
	var head := Label.new()
	head.add_theme_font_size_override("font_size", 24)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.text = _at_headline(report)
	rv.add_child(head)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	rv.add_child(btns)
	var copy_btn := app.menu_parts._button("Copy report", func(): pass, 0)
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.add_theme_font_size_override("font_size", 22)
	copy_btn.disabled = report == ""
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(report)
		copy_btn.text = "Copied %d KB" % maxi(1, report.length() / 1024))
	btns.add_child(copy_btn)
	var ex_btn := app.menu_parts._button("Export full log", func(): pass, 0)
	ex_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ex_btn.add_theme_font_size_override("font_size", 22)
	btns.add_child(ex_btn)
	var ex_note := Label.new()
	ex_note.add_theme_font_size_override("font_size", 15)
	ex_note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	ex_note.text = ("Log saved to " + exported) if exported != "" else ""
	ex_note.visible = exported != ""
	ex_btn.pressed.connect(func():
		var pth := GameLog.export_to_file()
		ex_note.text = ("Log saved to " + pth) if pth != "" else "Could not write the file."
		ex_note.visible = true
		ex_btn.text = "Exported")
	rv.add_child(ex_note)
	var crash_files: Array = []
	var d := DirAccess.open("user://")
	if d != null:
		for fn in d.get_files():
			if fn.begins_with("autotest_crash_"):
				crash_files.append(fn)
	if not crash_files.is_empty():
		var crow := HBoxContainer.new()
		crow.add_theme_constant_override("separation", 10)
		rv.add_child(crow)
		var cpick := OptionButton.new()
		cpick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cpick.add_theme_font_size_override("font_size", 20)
		for fn in crash_files:
			cpick.add_item("Crash log: " + str(fn).replace("autotest_crash_", "run ").replace(".log", ""))
			cpick.set_item_metadata(cpick.item_count - 1, "user://" + str(fn))
		crow.add_child(cpick)
		var cbtn := app.menu_parts._button("Copy", func(): pass, 0)
		cbtn.add_theme_font_size_override("font_size", 22)
		cbtn.pressed.connect(func():
			DisplayServer.clipboard_set(GameLog.compact(FileAccess.get_file_as_string(str(cpick.get_selected_metadata()))))
			cbtn.text = "Copied")
		crow.add_child(cbtn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(scroll)
	var lbl := Label.new()
	lbl.text = report if report != "" else "No test has been run yet. Pick one on the left."
	lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["monospace", "Courier New", "DejaVu Sans Mono"])
	lbl.add_theme_font_override("font", mono)
	scroll.add_child(lbl)


## A one-line answer for the top of the report card: which suite, how many runs, how many problems.
func _at_headline(report: String) -> String:
	if report == "":
		return "Nothing yet"
	var suite_name := ""
	var tail := ""
	for l in report.split("\n"):
		if l.begins_with("AUTOTEST"):
			suite_name = l.split("suite=")[1].split(" ")[0] if l.contains("suite=") else ""
		if l.contains(" scenarios done,"):
			tail = l
	if tail == "":
		return suite_name
	return "%s: %s" % [suite_name, tail.replace("scenarios done,", "runs done,")]


## Settings > Benchmark: a card over the menu that shows progress, then the results.
func _benchmark_ui() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.1, 0.06, 0.12, 0.85)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.menu.add_child(overlay)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 10, 8))
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(centre)
	centre.add_child(card)
	card.custom_minimum_size = Vector2(620, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	var title := Label.new()
	title.text = "Benchmark"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", PaperTheme.ACCENT)
	col.add_child(title)
	var body := Label.new()
	body.text = "Running the demo race at your current settings…"
	body.add_theme_font_size_override("font_size", 24)
	body.add_theme_color_override("font_color", PaperTheme.INK)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(0, 24)
	col.add_child(bar)
	var close := app.menu_parts._button("Close", func(): overlay.queue_free(), 160)
	close.visible = false
	col.add_child(close)
	if DisplayServer.get_name() == "headless" or app.governor == null:
		body.text = "The benchmark needs a device with a screen."
		close.visible = true
		bar.visible = false
		return
	app.governor.benchmark_progress.connect(func(f): if is_instance_valid(bar): bar.value = f)
	app.governor.benchmark_done.connect(func(r: Dictionary):
		if not is_instance_valid(body):
			return
		var avg: float = r.avg_fps
		var low1: float = r.low1_fps
		var target := 1000.0 / float(r.target_ms)
		var verdict := "Smooth" if avg >= target * 0.95 and low1 >= target * 0.7 else ("Playable" if avg >= target * 0.75 else "Too heavy: try a lower preset")
		body.text = "Average: %.0f fps (target %.0f)\nSlowest 1%%: %.0f fps\n95%% of frames under %.1f ms\nDraw calls %d, triangles %dk, render scale %d%%\nResult: %s" % [
			avg, target, low1, r.p95_ms, r.draw_calls, int(r.triangles) / 1000, int(float(r.scale) * 100.0), verdict]
		bar.visible = false
		close.visible = true, CONNECT_ONE_SHOT)
	app.governor.run_benchmark()
