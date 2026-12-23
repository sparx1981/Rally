class_name DevShots
extends RefCounted
## Development only: opens one screen from the command line (--shot, --view) for screenshots and long unattended runs.

var app: App


func _init(for_app: App) -> void:
	app = for_app


## Test view: every car on a paper plinth.
func _lineup() -> void:
	var w := Node3D.new()
	app.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#e6dcc4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#fff0da")
	env.ambient_light_energy = 0.3
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 0.6
	key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	key.shadow_enabled = not Settings.no_shadow_lights()
	w.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.3
	fill.rotation = Vector3(deg_to_rad(-35), deg_to_rad(10), 0)
	w.add_child(fill)
	var mat := ShaderMaterial.new()
	mat.shader = Stage.paper_shader()
	mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var cars := Catalog.cars()
	var pick := ""
	for a in DevArgs.all():
		if a.begins_with("--cars="):
			pick = a.substr(7)
	if pick != "":
		var want := pick.split(",")
		var sel: Array = []
		for c in cars:
			if want.has(str(c.get("style", ""))):
				sel.append(c)
		var cx := 0.0
		for i in sel.size():
			var m2 := CarModel.build(sel[i], i + 1, mat)
			var r2: Node3D = m2["root"]
			r2.position = Vector3(i * 4.2 - (sel.size() - 1) * 2.1, 0, 0)
			r2.rotation.y = 0.6
			w.add_child(r2)
			cx += 1.0
		var cam2 := Camera3D.new()
		cam2.fov = 38
		w.add_child(cam2)
		var span := maxf(4.0, sel.size() * 4.2)
		cam2.position = Vector3(0, 2.6, span * 0.62 + 4.0)
		cam2.look_at(Vector3(0, 0.8, 0))
		cam2.current = true
		app.post.visible = false
		return
	for i in cars.size():
		var m := CarModel.build(cars[i], i + 1, mat)
		var r: Node3D = m["root"]
		r.position = Vector3((i % 5) * 6.0 - 12.0, 0, (i / 5) * 6.5 - 10.0)
		r.rotation.y = 1.25
		w.add_child(r)
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	cam.position = Vector3(0, 15, 25)
	cam.look_at(Vector3(0, 0, 0))
	cam.current = true
	app.post.visible = false


## Leave the results screen running: finish a race, then keep the world simulating and log growth.
func _run_soak(list: Array) -> void:
	var secs := app._arg_float("--soakfor=", 300.0)
	for si in list:
		Game.mode = Game.Mode.RACE if (Catalog.stages()[si].has("rx") or DevArgs.has("--grid")) else Game.Mode.TIME_TRIAL
		Game.stage_index = si
		await app._start_race()
		var res := {}
		app.race.finished.connect(func(r): res["r"] = r)
		var frames := 0
		if DevArgs.has("--teleport"):
			app.race.player.place_at(app.race.stage.track.finish_s - 70.0, 0.0)
		while res.is_empty() and frames < 30 * 1500:
			await app.get_tree().process_frame
			frames += 1
		print("SOAK stage=%d finished=%s after %d frames" % [si, str(not res.is_empty()), frames])
		if not res.is_empty():
			app.results_pages._on_race_finished(res["r"])
		if DevArgs.has("--manualcam"):
			app.race.autopilot = false   # like a real player: the orbit camera runs behind the results page
		var t0 := Time.get_ticks_msec()
		var n := 0
		var last_log := 0.0
		while float(n) / 30.0 < secs:
			await app.get_tree().process_frame
			n += 1
			if float(n) / 30.0 - last_log >= app._arg_float("--soakevery=", 30.0):
				last_log = float(n) / 30.0
				if DevArgs.has("--soakshots"):
					app.get_viewport().get_texture().get_image().save_png("/tmp/soak_%d_%03d.png" % [si, int(last_log)])
				var pl: Car = app.race.player
				print("SOAK stage=%d t=%ds nodes=%d objs=%d mem=%.0fMB orbit=%.0f race_t=%.0f player s=%.0f v=%.1f pos=%s cam=%s fps=%d draw=%d prims=%d" % [si, int(last_log), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, app.race._orbit_t, app.race.race_time, pl.s, pl.v_long, str(pl.global_position.snapped(Vector3.ONE * 0.1)), str(app.race.camera.global_position.snapped(Vector3.ONE * 0.1)), int(Performance.get_monitor(Performance.TIME_FPS)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])


func _run_bench() -> void:
	# Headless logic check: every stage, autopilot to the finish, in each mode.
	app._shot["autopilot"] = true
	Engine.max_fps = 0
	var list: Array = range(Catalog.stages().size())
	if DevArgs.has("--mini"):
		list = [0, 13, 24]
	elif DevArgs.has("--quick"):
		list = range(0, Catalog.stages().size(), 4)
		list.append(35)
	for a in DevArgs.all():
		if a.begins_with("--only="):
			list = [int(a.substr(7))]
		elif a == "--rx":
			list = Catalog.rallycross_indices()
	Game.circuit_laps = 3
	if DevArgs.has("--hazards"):
		Game.mode = Game.Mode.TIME_TRIAL
		for si in list:
			Game.stage_index = si
			await app._start_race()
			var tr := app.race.stage.track
			var hz := ""
			for f: Dictionary in tr.features:
				var fs := float(f.get("s", -1.0))
				var in_j: bool = not tr.joker.is_empty() and fs >= float(tr.joker.s0) - 15.0 and fs <= float(tr.joker.s1) + 15.0
				hz += " %s%s@%.0f%s" % [str(f.get("type")), (":" + str(f.get("kind"))) if f.has("kind") else "", fs, "[IN JOKER]" if in_j else ""]
			print("HAZ %s joker=[%.0f-%.0f] hay_chicanes=%s |%s" % [Catalog.stages()[si]["id"], tr.joker.s0, tr.joker.s1, str(tr.joker_chicane_stations().map(func(x): return roundi(x))), hz])
		app.get_tree().quit()
		return
	if DevArgs.has("--soak"):
		await _run_soak(list)
		app.get_tree().quit()
		return
	if DevArgs.has("--rxbump"):
		await app.dev_rx._run_rxbump(list)
		return
	if DevArgs.has("--rxcheck"):
		await app.dev_rx._run_rxcheck(list)
		app.get_tree().quit()
		return
	if DevArgs.has("--rxaccel"):
		await app.dev_rx._run_rxaccel(list)
		app.get_tree().quit()
		return
	if DevArgs.has("--rxwall"):
		await app.dev_rx._run_rxwall(list)
		app.get_tree().quit()
		return
	if DevArgs.has("--rxgrind"):
		await app.dev_rx._run_rxgrind(list)
		app.get_tree().quit()
		return
	for si in list:
		for m in ([Game.Mode.TIME_TRIAL] if (si == 35 or DevArgs.has("--ttonly")) else ([Game.Mode.TIME_TRIAL] if Catalog.stages()[si].has("rx") and not DevArgs.has("--grid") else ([Game.Mode.RACE] if Catalog.stages()[si].has("rx") else [Game.Mode.TIME_TRIAL, Game.Mode.RACE]))):
			Game.mode = m
			Game.stage_index = si
			var t0 := Time.get_ticks_msec()
			await app._start_race()
			var build_ms := Time.get_ticks_msec() - t0
			if app.race.drivers.has(app.race.player):
				app.race.drivers[app.race.player].joker_lap = 2
			var tr := app.race.stage.track
			var res := {}
			app.race.finished.connect(func(r): res["r"] = r)
			var frames := 0
			var bounce_air := false
			var bounce_gh := 0.0
			var bounce_s := 0.0
			var jokers := {}
			var sec := {}       # lap -> [time at section start, time at section end]
			var prev_s := app.race.player.s
			var calib_a := -1.0
			var last_us := Time.get_ticks_usec()
			while res.is_empty() and frames < 30 * 1500:
				await app.get_tree().process_frame
				frames += 1
				if DevArgs.has("--spikes"):
					var now_us := Time.get_ticks_usec()
					if frames > 10 and now_us - last_us > 35000:
						print("SPIKE %.0f ms at t=%.1f s=%.0f lap=%d nodes=%d" % [(now_us - last_us) / 1000.0, app.race._race_time_for_bench(), app.race.player.s, app.race.player.lap, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
					last_us = now_us
				if DevArgs.has("--calib"):
					# Car pace: time to cover 500 m -> 2000 m of the reference stage at full autopilot skill.
					if calib_a < 0.0 and app.race.player.s >= 500.0:
						calib_a = app.race._race_time_for_bench()
					elif calib_a >= 0.0 and app.race.player.s >= 2000.0:
						print("CALIB %s %.2f" % [Catalog.cars()[Game.car_index]["id"], app.race._race_time_for_bench() - calib_a])
						app.get_tree().quit()
						return
				if DevArgs.has("--rxbounce"):
					var bp: Car = app.race.player
					var gh_now: float = app.race.stage.track.surface_height(bp.pos, bp.s, bp.lat)
					if absf(gh_now - bounce_gh) > 0.10 and frames > 5:
						print("RXJUMP s=%.2f(prev %.2f) lat=%.2f gh=%.2f prev=%.2f idx=%d" % [bp.s, bounce_s, bp.lat, gh_now, bounce_gh, bp.track_i])
					bounce_gh = gh_now
					bounce_s = bp.s
					if bp.airborne != bounce_air:
						if bp.airborne:
							print("RXAIR s=%.0f lat=%.1f lap=%d v=%.1f vy=%.2f" % [bp.s, bp.lat, bp.lap, bp.v_long, bp.vy])
						bounce_air = bp.airborne
				var jt: Dictionary = app.race.stage.track.joker
				if DevArgs.has("--jokerlog") and not jt.is_empty() and app.race.player.laps_total > 0:
					var jp: Car = app.race.player
					var jb := app.race.stage.track.joker_band(jp.s)
					if not is_nan(jb.x) and jp.lat >= jb.x - 0.5 and jp.lat <= jb.y + 0.5 and jp.s > float(jt.s0) and jp.s < float(jt.s1):
						if not jokers.has("y"):
							jokers["y"] = []
						jokers["y"].append([jp.y, jp.vy, jp.v_long, jp.lat, jp.s, jb.x, jb.y, app.race.stage.track.surface_height(jp.pos, jp.s, jp.lat)])
				if not jt.is_empty() and app.race.player.laps_total > 0:
					var a: float = float(jt.s0) - 60.0
					var b: float = minf(float(jt.s1) + 60.0, app.race.stage.track.length - 4.0)
					var ps: float = app.race.player.s
					var lp: int = app.race.player.lap
					if prev_s < a and ps >= a and ps - prev_s < 30.0:
						sec[lp] = [app.race._race_time_for_bench(), 0.0]
					if prev_s < b and ps >= b and ps - prev_s < 30.0 and sec.has(lp):
						sec[lp][1] = app.race._race_time_for_bench()
					prev_s = ps
				if frames % 30 == 0 and DevArgs.has("--rxstuck") and app.race.player.lap >= 1 and absf(app.race.player.v_long) < 1.5 and app.race.player.s > 20.0:
					var ps: Car = app.race.player
					print("RXSTUCK t=%ds lap=%d s=%.0f lat=%.1f v=%.1f y=%.2f airborne=%s on_road=%s steer=%.2f thr=%.2f brk=%.2f walls=%s" % [frames / 30, ps.lap, ps.s, ps.lat, ps.v_long, ps.y, str(ps.airborne), str(ps.on_road), ps.steer, ps.throttle, ps.brake, app.race.stage.track.barriers_at(ps.s, signf(ps.lat)).map(func(b): return "%s:%.1f" % [b.kind, app.race.stage.track.barrier_wall(b, ps.s)])])
				if frames % 8 == 0 and DevArgs.has("--rxtrace") and Catalog.stages()[si].has("rx") and app.race.player.s > app._arg_float("--rxlo=", 1250.0) and app.race.player.s < app._arg_float("--rxhi=", 1480.0):
					var pl: Car = app.race.player
					print("RXPROGRESS t=%ds lap=%d gate=%d s=%.0f lat=%.1f v=%.1f joker=%s on_road=%s steer=%.2f thr=%.2f brk=%.2f gear=%d rpm=%.0f wl=%s wg=%s y=%.2f air=%s slip=%.2f acc=%.2f surf=%.2f grade=%.3f patch=%s h=%.2f tang=%.2f walls=%s hw=%.1f" % [frames / 30, pl.lap, int(app.race._circuit_progress[pl].gate), pl.s, pl.lat, pl.v_long, pl.joker_taken, pl.on_road, pl.steer, pl.throttle, pl.brake, pl.gear, pl.rpm, pl.wheel_load, pl.wheel_grip, pl.y, pl.airborne, pl.slip, pl.longitudinal_accel, pl.surface, app.race.stage.track.grade_along(pl.pos, pl.s, pl.lat, pl.fwd()), pl.patch_kind, pl.h, app.race.stage.track.heading_at(pl.track_i), app.race.stage.track.barriers_at(pl.s, signf(pl.lat)).map(func(b): return "%s:%.1f" % [b.kind, app.race.stage.track.barrier_wall(b, pl.s)]), app.race.stage.track.road_half_width(pl.s)])
			if DevArgs.has("--jokerlog") and jokers.has("y"):
				var ys: Array = jokers["y"]
				var d2 := 0.0
				var maxvy := 0.0
				var n2 := 0
				for q in range(1, ys.size() - 1):
					var dd: float = float(ys[q][0]) - (float(ys[q - 1][0]) + float(ys[q + 1][0])) * 0.5
					d2 += dd * dd
					n2 += 1
					maxvy = maxf(maxvy, absf(float(ys[q][1])))
				var big: Array = ys.filter(func(q): return absf(float(q[1])) > 2.0)
				big.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
				for q in big.slice(0, 8):
					print("JOKERBIG y=%.2f vy=%.2f v=%.1f lat=%.2f s=%.1f band=[%.2f,%.2f] gh=%.2f" % [q[0], q[1], q[2], q[3], q[4], q[5], q[6], q[7]])
				print("JOKERLOG samples=%d y_rms_d2=%.4f max_vy=%.2f" % [ys.size(), sqrt(d2 / maxf(n2, 1)), maxvy])
			if res.is_empty():
				print("BENCH stage=%d mode=%d DID NOT FINISH s=%.0f/%.0f" % [si, m, app.race.player.s, tr.finish_s])
				continue
			var r: Dictionary = res["r"]
			var rows: Array = r["rows"]
			if DevArgs.has("--gridinfo"):
				print("FIELD ", rows.map(func(x): return "%s:%s=%.1f" % [x["name"], Catalog.cars()[maxi(int(x["car"]), 0)]["id"], float(x["time"])]))
			if app.race.stage.track.rx:
				var laps_log: Array = app.race._lap_log[app.race.player]
				var splits := []
				var last := 0.0
				for t in laps_log:
					splits.append(snappedf(t - last, 0.01))
					last = t
				var sect := []
				for k in sec.keys():
					sect.append(snappedf(float(sec[k][1]) - float(sec[k][0]), 0.01))
				print("RXBENCH %s lap_splits=%s joker_taken=%s joker_target_delta=%.1f section_times=%s" % [Catalog.stages()[si].id, splits, app.race.player.joker_taken, app.race.stage.track.rx_info.get("delta", 0.0), sect])
			print("BENCH stage=%d mode=%d len=%.0f corners=%d pieces=%d build=%dms player=%s medals=%s/%s/%s pos=%d/%d slowest=%s" % [si, m, tr.length, tr.corners.size(),
				app.race.stage.scenery.placements.size(), build_ms, Game.fmt_time(r["player_time"]), Game.fmt_time(r["medals"][0]), Game.fmt_time(r["medals"][1]),
				Game.fmt_time(r["medals"][2]), rows.map(func(x): return x["player"]).find(true) + 1, rows.size(), Game.fmt_time(rows[-1]["time"])])
	app.get_tree().quit()


## Dev: show the results screen with made-up finishing order (--pos=N sets where "You" finish, --final ends the championship).
func _fake_results(champ_mode: bool) -> void:
	var want := 1
	for a in DevArgs.all():
		if a.begins_with("--pos="):
			want = int(a.substr(6))
	var ents := Game.make_entrants(5)
	var names: Array = ["You"]
	for e in ents:
		if e["name"] != "You":
			names.append(e["name"])
	var rows: Array = []
	var others: Array = names.slice(1)
	var t := 151.3
	for i in 6:
		var is_you := i == want - 1
		var nm: String = "You" if is_you else String(others.pop_front())
		rows.append({"name": nm, "time": t, "car": (i * 3 + 1) % Catalog.cars().size(), "player": is_you})
		t += 1.1 + float(i) * 0.9
	var res := {"rows": rows, "player_time": rows[want - 1]["time"], "medal": 1, "medals": [140.0, 155.0, 170.0], "stage": 0}
	Game.mode = Game.Mode.CHAMPIONSHIP if champ_mode else Game.Mode.RACE
	if champ_mode:
		Game.start_championship(1)
		Game.champ_entrants = ents
		Game.champ_points = {}
		for i in ents.size():
			Game.champ_points[ents[i]["name"]] = (ents.size() - i) * 3
		Game.champ_round = Game.champ_total_rounds() - 1 if DevArgs.has("--final") else 2
		Game.no_save = true
		Game.record_champ_round(rows)
		app.results_pages._champ_results(res)
	else:
		app.results_pages._race_results(res)


func _run_shot() -> void:
	var view: String = app._shot.get("view", "race")
	if DevArgs.has("--steppertest"):
		var seen: Array = []
		var row := app.menu_parts._choice("Test", ["A", "B", "C"], 0, func(i): seen.append(i))
		app.menu.add_child(row)
		await app.get_tree().process_frame
		await app.get_tree().process_frame
		var btn := row.get_child(1) as Button
		var click := func(x: float):
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.position = Vector2(x, 10)
			btn.gui_input.emit(ev)
			var lift := ev.duplicate() as InputEventMouseButton   # the option changes when the finger lifts
			lift.pressed = false
			btn.gui_input.emit(lift)
		click.call(5.0)       # left end: back (wraps A -> C)
		click.call(btn.size.x - 5.0)   # right end: forward (C -> A)
		click.call(btn.size.x * 0.5)   # middle: forward (A -> B)
		var key := InputEventAction.new()
		key.action = "ui_left"
		key.pressed = true
		btn.gui_input.emit(key)   # B -> A
		print("STEPPER ", seen, " expected [2, 0, 1, 0]")
		app.get_tree().quit()
		return
	if view == "bench":
		_run_bench()
		return
	if view == "loading" or view == "boot":
		await app._loading_stage(Catalog.stages()[int(app._shot.get("stage", 0))], view == "boot")
		await app.get_tree().create_timer(float(app._shot.get("time", 0.5))).timeout
		await RenderingServer.frame_post_draw
		app.get_viewport().get_texture().get_image().save_png(app._shot["path"])
		print("SHOT saved ", app._shot["path"])
		app.get_tree().quit()
		return
	if view == "lineup":
		_lineup()
		await app.get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		app.get_viewport().get_texture().get_image().save_png(app._shot["path"])
		app.get_tree().quit()
		return
	var stage_i: int = app._shot.get("stage", 0)
	Game.stage_index = stage_i
	app._shot["autopilot"] = true
	if view == "stuck":
		# Dev test: drop the player at a station / lateral offset / heading offset and drive flat out.
		Game.mode = Game.Mode.RACE
		await app._start_race()
		var sp: Car = app.race.player
		for c in app.race.cars:
			if c != sp:
				c.place_at(5.0, 0.0)
				c.frozen = true
		app.race.state = Race.State.RACING
		app.race.drivers.clear()
		sp.frozen = false
		var at_s: float = app._shot.get("at", 232.0)
		sp.place_at(at_s, float(app._shot.get("lat", -4.77)))
		sp.h += deg_to_rad(app._arg_float("--hdg=", 0.0))
		if DevArgs.has("--props"):
			print("STUCK car pos=", sp.pos, " tang=", app.race.stage.track.tang[sp.track_i])
			var xs: Array = []
			for o in app.race.stage.scenery.props_near(sp.pos):
				if absf(float(o[1]) - (sp.pos.y + 4.0)) < 2.0 and str(o[5]) == "rx":
					xs.append(float(o[0]))
			xs.sort()
			print("STUCK wall x range ", xs[0] if not xs.is_empty() else 0, " .. ", xs[-1] if not xs.is_empty() else 0, " n=", xs.size(), " road centre x=", app.race.stage.track.point_at(sp.s).x, " width=", app.race.stage.track.width)
			for f in app.race.stage.track.features:
				if absf(float(f.s) - sp.s) < 60.0:
					print("STUCK feature ", f)
		var mode_rev := DevArgs.has("--reverse")
		for k in int(app._arg_float("--frames=", 240.0)):
			sp.throttle = 0.0 if mode_rev else 1.0
			sp.brake = 1.0 if mode_rev else 0.0
			sp.steer = app._arg_float("--steer=", 0.0)
			await app.get_tree().process_frame
			if k % 20 == 0:
				print("STUCK k=%d speed=%.1f v_long=%.1f s=%.1f lat=%.2f y=%.2f h=%.2f grounded=%s on_road=%s" % [k, sp.speed(), sp.v_long, sp.s, sp.lat, sp.y, sp.h, str(not sp.airborne), str(sp.on_road)])
		app.get_tree().quit()
		return
	if view == "crash":
		Game.mode = Game.Mode.RACE
		await app._start_race()
		var a: Car = app.race.cars[0]
		var b: Car = app.race.cars[1]
		for c in app.race.cars:
			c.frozen = false
			c.place_at(200.0 + app.race.cars.find(c) * 40.0, 3.5)
		app.race.state = Race.State.RACING
		app.race.drivers.clear()
		a.place_at(300.0, 0.0)
		b.place_at(312.0, 0.6)
		a.vel = a.fwd() * 30.0
		var max_b := 0.0
		var max_a_after := 0.0
		for k in 90:
			a.throttle = 0.0
			await app.get_tree().process_frame
			max_b = maxf(max_b, b.speed())
			if k > 20:
				max_a_after = maxf(max_a_after, a.speed())
		print("CRASH rear-end: hitter 30.0 -> %.1f, struck car max %.1f, struck car lat %.1f yaw %.2f" % [max_a_after, max_b, b.lat, b.yaw_rate])
		# Into a solid prop at speed.
		var tr := app.race.stage.track
		var sol: Array = []
		for o in app.race.stage.scenery.props_near(tr.point_at(600.0)):
			if float(o[2]) > 0.5 and not o[4]:
				sol = o
				break
		if not sol.is_empty():
			var op := Vector2(sol[0], sol[1])
			a.pos = op - Vector2(0, 8)
			a.h = 0.0
			a.vel = Vector2(0, 30)
			var mx := 0.0
			for k in 60:
				await app.get_tree().process_frame
				if k > 10:
					mx = maxf(mx, a.speed())
			print("CRASH tree at 30 m/s: speed afterwards max %.1f, distance from tree %.1f" % [mx, a.pos.distance_to(op)])
		app.get_tree().quit()
		return
	if view == "results":
		await app._start_race()
		for k in 60:
			await app.get_tree().process_frame
		app.results_pages._on_race_finished({"rows": [{"name": "You", "time": 35.3, "car": Game.car_index, "player": true}], "player_time": 35.3, "medal": 0,
			"medals": [42.38, 47.91, 54.54], "stage": Game.stage_index})
		await app.get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		app.get_viewport().get_texture().get_image().save_png(app._shot["path"])
		app.get_tree().quit()
		return
	if view == "race":
		if Game.mode == Game.Mode.CHAMPIONSHIP:
			Game.start_championship(0)
			Game.stage_index = stage_i
		await app._start_race()
	else:
		await app._start_attract(stage_i)
		match view:
			"title": app._title()
			"cars": app._car_select()
			"stages": app.events._stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false)))
			"events": app.events._event_type()
			"carousel": app.events._stage_carousel(false, int(app._shot.get("stage", 0)))
			"circuits": app.events._stage_carousel(true)
			"jokerintro": app.events._joker_intro(func(): app.events._event_type())
			"series": app.events._series_select()
			"details": app.events._stage_details(int(app._shot.get("stage", 0)))
			"settings":
				app._settings_tab = int(app._arg_float("--tab=", 0.0))
				app.settings_pages._settings()
			"changelog": app.settings_pages._changelog_view()
			"autotest": app.bench._autotest_view(app._title, "/storage/emulated/0/Download/PaperRally_log_example.txt")
			"topo": app.settings_pages._topo_view()
			"benchmark": app.bench._benchmark_ui()
			"champintro":
				Game.mode = Game.Mode.CHAMPIONSHIP
				Game.start_championship(1)
				app.events._champ_intro()
			"raceresults", "champresults": _fake_results(view == "champresults")
			"ttresults":
				var ms := int(app._arg_float("--medal=", 0.0))
				app.results_pages._tt_results({"player_time": 35.3, "medal": ms, "medals": [42.38, 47.91, 54.54] if ms == 0 else [30.0, 40.0, 50.0], "stage": int(app._shot.get("stage", 0)), "rows": []})
	var t: float = app._shot.get("time", 6.0)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	while frames < int(t * 30.0):
		await app.get_tree().process_frame
		frames += 1
	print("SHOT fps_avg=%.1f frames=%d draws=%d objs=%d" % [frames / t, frames, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
	if app.race and DevArgs.has("--kinds"):
		var cnt := {}
		for pl in app.race.stage.scenery.placements:
			cnt[pl["kind"]] = cnt.get(pl["kind"], 0) + 1
		print("SHOT kinds ", cnt)
		var bk := {}
		for bar in app.race.stage.track.barriers:
			bk[bar["kind"]] = bk.get(bar["kind"], 0) + 1
		print("SHOT barriers ", bk, " player s=", app.race.player.s)
	if app.race and app.race.skids:
		print("SHOT skid marks: %d" % app.race.skids.multimesh.visible_instance_count)
	if app.race and app.race.player:
		print("SHOT player s=%.1f speed=%.1f lat=%.1f pos=%s y=%.1f" % [app.race.player.s, app.race.player.speed(), app.race.player.lat, app.race.player.pos, app.race.player.y])
	if DisplayServer.get_name() == "headless":
		app.get_tree().quit()
		return
	if app._shot.has("overhead") and app.race:
		# Debug: look straight down on the player from a height (or from the side with --side).
		var oc := Camera3D.new()
		app.race.add_child(oc)
		var pp: Vector3 = app.race.player.global_position
		var hgt: float = app._shot["overhead"]
		if app._shot.has("overview"):
			var box := app.race.stage.track.bounds()
			var cen := box.get_center()
			pp = Vector3(cen.x, app.race.stage.track.elev[0], cen.y)
			hgt = maxf(box.size.x, box.size.y) * 0.62 * float(app._shot.get("zoom", 1.0))
		oc.position = pp + Vector3(hgt * float(app._shot.get("ox", 0.35)), hgt, hgt * float(app._shot.get("oz", 0.35)))
		if DevArgs.has("--aligned") and not app._shot.has("overview"):
			# Straight down with the road's sideways direction as screen "up", so a lane lies left to right.
			var ai := app.race.stage.track.index_at(app.race.player.s)
			var an: Vector2 = app.race.stage.track.nrm[ai]
			oc.position = pp + Vector3(0, hgt, 0)
			oc.fov = 60.0
			oc.look_at(pp, Vector3(an.x, 0.0, an.y))
		else:
			oc.look_at(pp)
		oc.current = true
		await app.get_tree().process_frame
	if DevArgs.has("--party") and app.race and app.race.stage.rx_props:
		app.race.stage.rx_props.celebrate()
		await app.get_tree().create_timer(2.6).timeout
	if DevArgs.has("--lights") and app.race and app.race.stage.rx_props:
		app.race.stage.rx_props.set_start_lights(4)
		await app.get_tree().process_frame
	if DevArgs.has("--heli") and app.race:
		var hc: Helicopter = app.race.stage.helicopter
		hc._begin(app.race.player.s + 60.0)
		for k in 20:
			hc.update(0.1, app.race.player.s)
		var hcam := Camera3D.new()
		hcam.fov = 55
		app.race.add_child(hcam)
		hcam.global_position = hc.global_position + Vector3(14, 3, 16)
		hcam.look_at(hc.global_position)
		hcam.current = true
		await app.get_tree().process_frame
	if DevArgs.has("--conetest") and app.race and app.race.stage.rx_props:
		var rp: RxProps = app.race.stage.rx_props
		print("CONETEST cones=", rp.cones.size())
		var cone: Dictionary = rp.cones[0]
		app.race.player.pos = cone.pos
		app.race.player.y = float(cone.y)
		app.race.player.vel = Vector2(0, 12)
		var n0 := rp.knock_cones(app.race.player)
		await app.get_tree().create_timer(0.8).timeout
		print("CONETEST hit=", n0, " moved=", (cone.node as Node3D).position.distance_to(Vector3(cone.pos.x, cone.y, cone.pos.y)), " rest=", cone.rest)
	if DevArgs.has("--atboard") and app.race and not app.race.stage.barrier_parts.debug_board.is_empty():
		var bc: Vector3 = app.race.stage.barrier_parts.debug_board[0]
		var bn: Vector3 = app.race.stage.barrier_parts.debug_board[1]
		var bcam := Camera3D.new()
		bcam.fov = 50
		app.race.add_child(bcam)
		bcam.global_position = bc + bn * 3.2 + Vector3(0, 0.3, 0)
		bcam.look_at(bc)
		bcam.current = true
		await app.get_tree().process_frame
	if DevArgs.has("--jokermap") and app.race:
		var jm := JokerMock.new()
		jm.track = app.race.stage.track
		jm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var jl := CanvasLayer.new()
		jl.layer = 200
		app.add_child(jl)
		jl.add_child(jm)
		await app.get_tree().process_frame
	if DevArgs.has("--atarch") and app.race and not app.race.stage.roadside.arch_stations.is_empty():
		app.race.player.place_at(float(app.race.stage.roadside.arch_stations[0]) - 24.0, 0.0)
		app.race.camera.snap()
		await app.get_tree().process_frame
	if DevArgs.has("--jokerinfo") and app.race:
		var jt: Dictionary = app.race.stage.track.joker
		print("JOKERINFO s0=", jt.s0, " s1=", jt.s1, " len=", app.race.stage.track.length)
	if DevArgs.has("--atchicane") and app.race:
		for f in app.race.stage.track.features:
			if f["type"] == "chicane" and str(f.get("kind", "")) == "tyre":
				print("TCHICANE s=", f["s"])
				app.race.player.place_at(float(f["s"]) - 22.0, 0.0)
				app.race.camera.snap()
				break
		await app.get_tree().process_frame
	if app.race:
		for ia in DevArgs.all():
			if ia.begins_with("--introat="):
				app.race._intro_t = float(ia.substr(10)) * Race.INTRO_LEN
				app.race._intro_camera(0.0)
				await app.get_tree().process_frame
	if DevArgs.has("--lodstats") and app.race and app.race.stage.scenery:
		var cnt := {}
		for pl in app.race.stage.scenery.placements:
			var kk := "%s|%d" % [pl["kind"], pl["var"]]
			cnt[kk] = int(cnt.get(kk, 0)) + 1
		var total := 0
		for kk in cnt.keys():
			var parts: PackedStringArray = str(kk).split("|")
			var info: Dictionary = app.race.stage.scenery.lib[parts[0]][int(parts[1])]
			var m: Mesh = info["mesh"]
			var tris := 0
			for sidx in m.get_surface_count():
				var arr := m.surface_get_arrays(sidx)
				tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			total += tris * int(cnt[kk])
			print("LOD ", kk, " count=", cnt[kk], " tris_each=", tris, " total=", tris * int(cnt[kk]))
		print("LOD total_placed_tris=", total)
	if DevArgs.has("--perf") and app.race:
		await app.get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		print("PERF draw_calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" objects=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" tex_mem_MB=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576,
			" buf_mem_MB=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576)
	if app._shot.has("lightat") and app.race:
		var tr2 := app.race.stage.track
		app.race.stage.advance_lighting(lerpf(tr2.start_s, tr2.finish_s, float(app._shot["lightat"])))
		app.race.player.set_headlight_level(app.race.stage.headlight_level)
		await app.get_tree().process_frame
		print("LIGHTS level=", app.race.stage.headlight_level, " n=", app.race.player._lights.size())
		for lt in app.race.player._lights:
			print("  ", lt.get_class(), " vis=", lt.visible, " energy=", (lt as Light3D).light_energy, " in_tree=", lt.is_inside_tree(), " broken=", lt.get_meta("broken", false))
	if DevArgs.has("--hero") and app.race:
		await _hero_setup()
	if app._shot.has("skyyaw") and app.race:
		# Debug: look at the sky from the player's position (yaw 0 = along +Z, degrees).
		var sc := Camera3D.new()
		sc.fov = 75
		app.race.add_child(sc)
		sc.global_position = app.race.player.global_position + Vector3(0, 3.0, 0)
		if DevArgs.has("--rainbow") and app.race.stage:
			app.race.stage.rainbow_force = 1.0
			var Ls: Vector3 = app.race.stage.key_light.global_basis.z
			app._shot["skyyaw"] = rad_to_deg(atan2(-Ls.x, -Ls.z))
			print("SUN dir ", Ls)
		var yaw := deg_to_rad(float(app._shot["skyyaw"]))
		var pit := deg_to_rad(float(app._shot.get("skypitch", 20.0)))
		sc.look_at(sc.global_position + Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)))
		sc.current = true
		if app._shot.has("skyt") and app.race.stage:
			app.race.stage.update(float(app._shot["skyt"]), app.race.player.global_position, 100.0, app.race.player.s, null)
		await app.get_tree().process_frame
	if DevArgs.has("--kinds") and app.race:
		var kc := {}
		for pl in app.race.stage.scenery.placements:
			kc[pl["kind"]] = int(kc.get(pl["kind"], 0)) + 1
		print("KINDS ", kc)
	if DevArgs.has("--landing") and app.race:
		app.get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if is_instance_valid(app.race):
				app.race._shockwave(app.race.player.global_position + app.race.player.fwd3() * 0.0, 1.0))
	if DevArgs.has("--scuff") and app.race:
		var rs2: Vector2 = app.race.player.right_axis()
		for q in 4:
			app.race.stage.debris.add_scuff(app.race.player.pos + rs2 * 2.4 + app.race.player.fwd() * (q * 1.6 - 2.0), -rs2, 6.0 + q * 3.0, Color("#c8553d"), app.race.player.y)
	if DevArgs.has("--stones") and app.race:
		var rs: Vector2 = app.race.player.right_axis()
		app.race.stage.debris.knock_stones(app.race.player.pos + rs * 2.5, -rs, 14.0, app.race.player.y)
		for q in 80:
			app.race.stage.debris._stones_step(0.02)
	if DevArgs.has("--tyres") and app.race and app.race.stage.rx_props:
		var rr: Vector2 = app.race.player.right_axis()
		app.race.stage.rx_props.knock_tyres(app.race.player.pos + rr * 3.0, -rr, 14.0, app.race.player.y)
		await app.get_tree().create_timer(1.2).timeout
		for tt in app.race.stage.rx_props.tyres:
			print("TYRE pos=", (tt.node as Node3D).global_position, " rest=", tt.rest, " player=", app.race.player.global_position)
	if DevArgs.has("--fw") and app.race and app.race.stage.rx_props:
		var pp3: Vector3 = app.race.player.global_position
		for q in 3:
			app.race.stage.rx_props._spawn_firework(pp3 + Vector3(40.0 + q * 6.0, 22.0 + q * 3.0, -14.0 + q * 14.0))
		await app.get_tree().create_timer(0.5).timeout
	if app._shot.has("nohud") and app.race:
		app.race.set_overlay_visible(false)
		await app.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := app.get_viewport().get_texture().get_image()
	if app._shot.has("thumb"):
		var tw: int = app._shot["thumb"]
		img.resize(tw, int(tw * 9.0 / 16.0), Image.INTERPOLATE_LANCZOS)
	img.save_png(app._shot["path"])
	print("SHOT saved ", app._shot["path"])
	if DevArgs.has("--depthpass") and app.race:
		# Dev: a second capture of the same frame with linear depth, for offline rendering mock-ups.
		Engine.time_scale = 0.0
		app.post.visible = false
		var dq := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		dq.mesh = qm
		var dm := ShaderMaterial.new()
		dm.shader = load("res://tools/lab/depth_view.gdshader")
		dq.material_override = dm
		dq.extra_cull_margin = 16384.0
		app.get_viewport().get_camera_3d().add_child(dq)
		dq.position = Vector3(0, 0, -1)
		for _f in 3:
			await RenderingServer.frame_post_draw
		app.get_viewport().get_texture().get_image().save_png(str(app._shot["path"]).replace(".png", "_depth.png"))
		print("SHOT depth saved")
	app.get_tree().quit()


## Hero art for the loading screen: the car backlit by the low sun, soft focus, bloom.
func _hero_setup() -> void:
	var car: Car = app.race.player
	var st: Stage = app.race.stage
	var sun: Vector3 = st.key_light.global_basis.z
	var flat := Vector3(sun.x, 0.0, sun.z).normalized()
	var yaw_off := deg_to_rad(app._arg_float("--heroyaw=", 30.0))
	var face := (-flat).rotated(Vector3.UP, yaw_off)
	car.h = atan2(face.x, face.z) + app._arg_float("--carturn=", 0.62)
	car.vel = Vector2.ZERO
	car.frozen = true
	car.sync_now()
	var base := car.global_position
	var cam := Camera3D.new()
	cam.fov = app._arg_float("--herofov=", 36.0)
	app.race.add_child(cam)
	var dist := app._arg_float("--herodist=", 8.5)
	cam.global_position = base + face * dist + Vector3(0, app._arg_float("--heroh=", 0.85), 0)
	var aim := base + Vector3(0, app._arg_float("--heroaim=", 1.55), 0)
	var right := Vector3.UP.cross((aim - cam.global_position).normalized()).normalized()
	cam.look_at(aim + right * app._arg_float("--heroshift=", 0.0))
	cam.current = true
	if app._arg_float("--herofill=", 0.0) > 0.0:
		# Soft light from the camera side so the car's shadowed flank (the sun is behind it) reads instead of going black.
		var fill := DirectionalLight3D.new()
		fill.light_energy = app._arg_float("--herofill=", 0.0)
		fill.light_color = Color(1.0, 0.86, 0.72)
		fill.shadow_enabled = false
		fill.light_cull_mask = 1
		app.race.add_child(fill)
		fill.look_at_from_position(cam.global_position + Vector3(0, 3, 0), aim)
	app.race.set_overlay_visible(false)
	if DevArgs.has("--heroanchors"):
		# Where the car's lamps and wheels land in the picture (for HeroFx's pixel-space layout): the 1920x1080 frame.
		await app.get_tree().process_frame
		var vs := Vector2(app.get_viewport().get_visible_rect().size)
		var k := Vector2(1920, 1080) / vs
		for i in car._wheels.size():
			var wp: Vector3 = (car._wheels[i] as Node3D).global_position
			print("ANCHOR wheel", i, " ", cam.unproject_position(wp) * k)
		for sx in [-1.0, 1.0]:
			var lp: Vector3 = car.to_global(Vector3(sx * absf(car.lamp_pos.x), car.lamp_pos.y, car.lamp_pos.z))
			print("ANCHOR lamp ", sx, " ", cam.unproject_position(lp) * k)
	var m := app.post.material as ShaderMaterial
	app._apply_post()
	m.set_shader_parameter("taps", 24)
	m.set_shader_parameter("focus_y", app._arg_float("--herofocus=", 0.62))
	m.set_shader_parameter("band", 0.16)
	m.set_shader_parameter("ramp", 0.30)
	m.set_shader_parameter("max_blur_px", 26.0 * float(DisplayServer.window_get_size().y) / 1080.0)
	m.set_shader_parameter("near_gain", 1.4)
	app._hero_art = true
	m.set_shader_parameter("bloom_peak", 0.0)
	m.set_shader_parameter("bloom_rings", 3)
	m.set_shader_parameter("bloom_n", 10)
	m.set_shader_parameter("bloom", app._arg_float("--herobloom=", 0.5))
	m.set_shader_parameter("bloom_px", 22.0 * float(DisplayServer.window_get_size().y) / 1080.0)
	m.set_shader_parameter("bloom_cut", app._arg_float("--herocut=", 0.85))
	m.set_shader_parameter("vignette", 0.35)
	if DevArgs.has("--herotitle"):
		var title := Label.new()
		title.text = "Paper Rally"
		title.add_theme_font_override("font", PaperTheme.font())
		title.add_theme_font_size_override("font_size", 120)
		title.add_theme_color_override("font_color", Color("#fff3dc"))
		title.add_theme_color_override("font_shadow_color", Color(0.18, 0.06, 0.1, 0.65))
		title.add_theme_constant_override("shadow_offset_x", 5)
		title.add_theme_constant_override("shadow_offset_y", 7)
		title.add_theme_color_override("font_outline_color", Color(0.18, 0.06, 0.1, 0.85))
		title.add_theme_constant_override("outline_size", 10)
		title.position = Vector2(110, 130)
		var top := CanvasLayer.new()
		top.layer = 100
		app.add_child(top)
		top.add_child(title)
	await app.get_tree().create_timer(0.6).timeout
