class_name DevRallycross
extends RefCounted
## Development only: measurements of the rallycross circuits (bumps, kerbs, walls, acceleration), started from the command line.

var app: App


func _init(for_app: App) -> void:
	app = for_app


## Geometry audit: where the road surface sits against the landscape, across the road and Joker lane.
## Hidden lumps: places where the driving surface rises or dips against its own surroundings within a few metres.
func _run_rxbump(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	var only := ""
	for a in DevArgs.all():
		if a.begins_with("--rxs="):
			only = a.substr(6)
	for si in list:
		if not Catalog.stages()[si].has("rx"):
			continue
		Game.stage_index = si
		await app._start_race()
		var tr := app.race.stage.track
		var found: Array = []
		for lat: float in [-4.0, 0.0, 4.0]:
			var s := 6.0
			while s < tr.length - 6.0:
				if not tr.on_stacked_span(s) and tr.on_road_at(s, lat, 0.0):
					var i := tr.index_at(s)
					var h0 := _surf(tr, s, lat)
					var ha := _surf(tr, s - 3.0, lat)
					var hb := _surf(tr, s + 3.0, lat)
					var bump := h0 - (ha + hb) * 0.5
					if absf(bump) > 0.07:
						found.append([absf(bump), s, lat, bump])
				s += 1.0
		found.sort_custom(func(a, b): return a[0] > b[0])
		var shown := 0
		var last_s := -99.0
		var line := ""
		for f in found:
			if absf(float(f[1]) - last_s) < 6.0:
				continue
			last_s = float(f[1])
			line += " [s=%.0f lat=%.0f bump=%+.2f]" % [f[1], f[2], f[3]]
			shown += 1
			if shown >= 8:
				break
		print("RXBUMP ", Catalog.stages()[si]["name"], " n=", found.size(), line)
		if not tr.joker.is_empty():
			var jf: Array = []
			var js := float(tr.joker.s0)
			var sumsq := 0.0
			var cnt := 0
			while js < float(tr.joker.s1):
				var band := tr.joker_band(js)
				if not is_nan(band.x):
					var jl := (band.x + band.y) * 0.5
					var j0 := _surf(tr, js, jl)
					var jb := j0 - (_surf(tr, js - 3.0, jl) + _surf(tr, js + 3.0, jl)) * 0.5
					sumsq += jb * jb
					cnt += 1
					if absf(jb) > 0.05:
						jf.append([absf(jb), js, jl, jb])
				js += 1.0
			jf.sort_custom(func(a, b): return a[0] > b[0])
			var jl_line := ""
			for k in mini(8, jf.size()):
				jl_line += " [s=%.0f lat=%.1f bump=%+.2f]" % [jf[k][1], jf[k][2], jf[k][3]]
			if DevArgs.has("--jokerprof"):
				var prof := ""
				var ps2 := 368.0
				while ps2 < 392.0:
					var bnd := tr.joker_band(ps2)
					var plat := (bnd.x + bnd.y) * 0.5 if not is_nan(bnd.x) else 0.0
					prof += " %.1f:%.3f" % [ps2, _surf(tr, ps2, plat)]
					ps2 += 1.0
				print("JOKERPROF ", prof)
				var bprof := ""
				var bq := 376.0
				while bq < 379.0:
					bprof += " %.1f:%.4f/%.3f" % [bq, tr.bank_at(bq), tr.road_h(bq)]
					bq += 0.25
				print("JOKERBANK ", bprof)
				print("JOKERFEAT ", str(tr.features.filter(func(f): return absf(float(f.get("s", -999.0)) - 377.0) < 40.0)), " stations=", str(tr.joker_chicane_stations()), " jk=", str([tr.joker.s0, tr.joker.s1]))
			print("JOKERBUMP ", Catalog.stages()[si]["name"], " rms=%.3f n=%d" % [sqrt(sumsq / maxf(cnt, 1)), jf.size()], jl_line)
		if DevArgs.has("--rxprof"):
			var s0 := app._arg_float("--rxlo=", 140.0)
			if s0 > tr.length - 20.0:
				var seam := ""
				var q := tr.length - 6.0
				while q < tr.length + 6.0:
					seam += " %.2f:%.3f" % [q, _surf(tr, q, 0.0)]
					q += 0.5
				print("RXSEAM L=", tr.length, " n=", tr.pts.size(), " step=", tr._sample_step, seam)
			var line2 := ""
			var s3 := s0
			var plat := app._arg_float("--rxlat=", -4.4)
			while s3 < s0 + 12.0:
				line2 += " %.2f:%.3f" % [s3, _surf(tr, s3, plat)]
				s3 += 0.25
			print("RXPROF lat=-4.4 s:surf/terrain", line2)
			var line3 := ""
			for lt in range(-9, 10):
				line3 += " %d:%.2f" % [lt, _surf(tr, s0 + 10.0, float(lt))]
			print("RXPROF across at s=", s0 + 10.0, line3, " half_w=", tr.road_half_width(s0 + 10.0))
		if DevArgs.has("--rxfine"):
			for lat: float in [-3.0, 0.6, 3.0]:
				var sharp := ""
				var s2 := 4.0
				var last2 := -99.0
				while s2 < tr.length - 4.0:
					if not tr.on_stacked_span(s2) and tr.on_road_at(s2, lat, 0.0):
						var d2 := _surf(tr, s2 + 0.5, lat) - 2.0 * _surf(tr, s2, lat) + _surf(tr, s2 - 0.5, lat)
						if absf(d2) > 0.03 and absf(s2 - last2) > 1.5:
							sharp += " [s=%.1f d2=%+.2f]" % [s2, d2]
							last2 = s2
					s2 += 0.5
				print("RXFINE lat=", lat, sharp)
	app.get_tree().quit()


func _surf(tr: Track, s: float, lat: float) -> float:
	var i := tr.index_at(fposmod(s, tr.length))
	var p: Vector2 = tr.pts[i] + tr.nrm[i] * lat
	return tr.surface_height(p, fposmod(s, tr.length), lat)


func _run_rxcheck(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		if not Catalog.stages()[si].has("rx"):
			continue
		Game.stage_index = si
		await app._start_race()
		var tr := app.race.stage.track
		var buried := 0
		var perched := 0
		var worst_b := 0.0
		var worst_p := 0.0
		var wb := ""
		var wp := ""
		var total := 0
		var s := 0.0
		while s < tr.length:
			if not tr.on_stacked_span(s):
				var i := tr.index_at(s)
				var ext := tr.road_extent(s)
				var lat := -ext
				while lat <= ext:
					if tr.on_road_at(s, lat, 0.0):
						var p: Vector2 = tr.pts[i] + tr.nrm[i] * lat
						var ry := tr.surface_height(p, s, lat)
						var ty := tr.terrain.height(p)
						total += 1
						if ty > ry + 0.05:
							buried += 1
							if ty - ry > worst_b:
								worst_b = ty - ry
								wb = "s=%.0f lat=%.1f" % [s, lat]
						elif ry - ty > 0.6:
							perched += 1
							if ry - ty > worst_p:
								worst_p = ry - ty
								wp = "s=%.0f lat=%.1f" % [s, lat]
					lat += 2.0
			s += 4.0
		for a in DevArgs.all():
			if a.begins_with("--rxs="):
				var ss := float(a.substr(6))
				var ii := tr.index_at(ss)
				var line := "RXPROBE %s s=%.0f road_h=%.2f ext=%.1f stacked=%s |" % [Catalog.stages()[si].id, ss, tr.road_h(ss), tr.road_extent(ss), tr.on_stacked_span(ss)]
				for off in [0.0, 6.0, 10.0, 14.0, 20.0, 30.0, 45.0]:
					var q: Vector2 = tr.pts[ii] + tr.nrm[ii] * (tr.road_extent(ss) + off)
					line += " +%.0f:%.1f" % [off, tr.terrain.height(q)]
				print(line)
		if DevArgs.has("--rxnodes"):
			var stack: Array = [app.race.stage]
			while not stack.is_empty():
				var nd: Node = stack.pop_back()
				for ch in nd.get_children():
					stack.append(ch)
				if nd is MeshInstance3D and nd.mesh:
					var bb: AABB = nd.global_transform * nd.mesh.get_aabb()
					if bb.size.y > 12.0 or maxf(bb.size.x, bb.size.z) > 60.0:
						print("RXNODE %s %s size=(%.0f,%.0f,%.0f) pos=(%.0f,%.0f,%.0f)" % [Catalog.stages()[si].id, nd.get_path(), bb.size.x, bb.size.y, bb.size.z, bb.position.x, bb.position.y, bb.position.z])
		var on_road := 0
		var first_bad := ""
		var kinds := {}
		for key in app.race.stage.scenery.obstacles.keys():
			for o in app.race.stage.scenery.obstacles[key]:
				var q := Vector2(float(o[0]), float(o[1]))
				var bi := 0
				var bd := 1e18
				for pi in range(0, tr.pts.size(), 2):
					var dd := q.distance_squared_to(tr.pts[pi])
					if dd < bd:
						bd = dd
						bi = pi
				var lt: float = (q - tr.pts[bi]).dot(tr.nrm[bi])
				var st: float = tr.dist[bi]
				var ex := tr.road_half_width(st)
				var bnd := tr.joker_band(st)
				if not is_nan(bnd.x):
					if lt > 0.0 and bnd.y > 0.0:
						ex = maxf(ex, bnd.y)
					elif lt < 0.0 and bnd.x < 0.0:
						ex = maxf(ex, -bnd.x)
				if float(o[2]) > 0.0 and absf(lt) - ex < absf(float(o[2])) and not tr.on_stacked_span(st):
					on_road += 1
					var kk := str(o[5]) if o.size() > 5 else "?"
					kinds[kk] = int(kinds.get(kk, 0)) + 1
					if first_bad == "":
						first_bad = "%s@s=%.0f lat=%.1f ext=%.1f r=%.1f" % [kk, st, lt, ex, float(o[2])]
		var drive := {}
		var drive_n := 0
		var drive_first := ""
		for key in app.race.stage.scenery.obstacles.keys():
			for o in app.race.stage.scenery.obstacles[key]:
				var q2 := Vector2(float(o[0]), float(o[1]))
				var bi2 := 0
				var bd2 := 1e18
				for pi in range(0, tr.pts.size(), 2):
					var dd2 := q2.distance_squared_to(tr.pts[pi])
					if dd2 < bd2:
						bd2 = dd2
						bi2 = pi
				var lt2: float = (q2 - tr.pts[bi2]).dot(tr.nrm[bi2])
				var st2: float = tr.dist[bi2]
				if absf(lt2) < tr.road_half_width(st2) - 0.3 and not tr.on_stacked_span(st2):
					var k2 := str(o[5]) if o.size() > 5 else "?"
					drive[k2] = int(drive.get(k2, 0)) + 1
					drive_n += 1
					if drive_first == "":
						drive_first = "%s@s=%.0f lat=%.1f r=%.1f" % [k2, st2, lt2, float(o[2])]
		print("RXDRIVE %s on_driving_surface=%d first=%s kinds=%s" % [Catalog.stages()[si].id, drive_n, drive_first, str(drive)])
		print("RXOBJ %s solid_on_road=%d %s kinds=%s" % [Catalog.stages()[si].id, on_road, first_bad, str(kinds)])
		var nlast := tr.pts.size() - 1
		for pl in app.race.stage.scenery.placements:
			var ps: float = float(pl.s)
			if minf(absf(ps), absf(ps - tr.length)) < 14.0:
				print("RXNEAR %s kind=%s s=%.1f pos=(%.1f,%.1f)" % [Catalog.stages()[si].id, str(pl.kind), ps, pl.pos.x, pl.pos.y])
		var probe := Vector3(tr.pts[0].x, tr.elev[0] + 0.6, tr.pts[0].y)
		var stack2: Array = [app.race.stage]
		while not stack2.is_empty():
			var n2: Node = stack2.pop_back()
			for ch in n2.get_children():
				stack2.append(ch)
			if n2 is MeshInstance3D and n2.mesh:
				var bb2: AABB = n2.global_transform * n2.mesh.get_aabb()
				if bb2.grow(0.3).has_point(probe) and bb2.size.y > 0.4:
					print("RXHIT %s %s size=(%.1f,%.1f,%.1f) pos=(%.1f,%.1f,%.1f)" % [Catalog.stages()[si].id, n2.get_path(), bb2.size.x, bb2.size.y, bb2.size.z, bb2.position.x, bb2.position.y, bb2.position.z])
		for bar in tr.barriers:
			var kk := float(bar["s0"])
			while kk < float(bar["s1"]):
				var k2 := minf(kk + 3.0, float(bar["s1"]))
				var q0: Vector2 = tr.pts[tr.index_at(kk)] + tr.nrm[tr.index_at(kk)] * float(bar["side"]) * tr.barrier_wall(bar, kk)
				var q1: Vector2 = tr.pts[tr.index_at(k2)] + tr.nrm[tr.index_at(k2)] * float(bar["side"]) * tr.barrier_wall(bar, k2)
				if q0.distance_to(q1) > 6.0:
					print("RXWALL %s bar kind=%s ref=%s side=%.0f s0=%.1f s1=%.1f seg at k=%.1f..%.1f len=%.1f wall0=%.1f wall1=%.1f idx=%d,%d" % [Catalog.stages()[si].id, bar["kind"], bar.get("ref", ""), float(bar["side"]), float(bar["s0"]), float(bar["s1"]), kk, k2, q0.distance_to(q1), tr.barrier_wall(bar, kk), tr.barrier_wall(bar, k2), tr.index_at(kk), tr.index_at(k2)])
				kk = k2
		var cl := ""
		for cn in tr.corners:
			cl += " [%.0f-%.0f sev%d %s]" % [float(cn.s0), float(cn.s1), int(cn.sev), "L" if float(cn.dir) < 0.0 else "R"]
		if not tr.joker.is_empty():
			var folds := 0
			var worst_f := 0.0
			var where_f := 0.0
			var jside: float = float(tr.joker.side)
			for ji in range(int(tr.joker.i0), int(tr.joker.i1) + 1):
				var band_f := tr.joker_band(tr.dist[ji])
				if is_nan(band_f.x):
					continue
				var far_edge := maxf(absf(band_f.x), absf(band_f.y))
				var ti: float = tr.tang[ji].x * tr.tang[mini(ji + 1, tr.pts.size() - 1)].y - tr.tang[ji].y * tr.tang[mini(ji + 1, tr.pts.size() - 1)].x
				var kk := absf(float(tr.curv[ji]))
				if ti * jside > 0.0 and kk * far_edge > 0.8:
					folds += 1
					if kk * far_edge > worst_f:
						worst_f = kk * far_edge
						where_f = tr.dist[ji]
			print("RXFOLD %s lane %.0f-%.0f (%.0f m) fold_samples=%d worst=%.2f at s=%.0f" % [Catalog.stages()[si].id, float(tr.joker.s0), float(tr.joker.s1), float(tr.joker.s1) - float(tr.joker.s0), folds, worst_f, where_f])
		if not tr.joker.is_empty() and DevArgs.has("--rxband"):
			for sb in range(int(float(tr.joker.s0)) - 10, int(float(tr.joker.s1)) + 10, 8):
				var bd := tr.joker_band(float(sb))
				print("RXBAND %s s=%d hw=%.1f band=(%.1f,%.1f) on_road(lat=-8.2)=%s" % [Catalog.stages()[si].id, sb, tr.road_half_width(float(sb)), bd.x, bd.y, str(tr.on_road_at(float(sb), -8.2 * float(tr.joker.side) * -1.0))])
		var steps := ""
		for sti in range(0, tr.pts.size() - 1):
			var dh := tr.road_h_i(sti + 1) - tr.road_h_i(sti)
			if absf(dh) > 0.3:
				steps += " s=%.0f:%+.2f" % [tr.dist[sti], dh]
		print("RXSTEP %s steps>0.3m/sample:%s" % [Catalog.stages()[si].id, steps])
		for a in DevArgs.all():
			if a.begins_with("--rxnear="):
				var sn := float(a.substr(9))
				var pn: Vector2 = tr.pts[tr.index_at(sn)]
				var out := ""
				for oi in range(0, tr.pts.size(), 3):
					if absf(tr.dist[oi] - sn) > 70.0 and tr.pts[oi].distance_to(pn) < 26.0:
						out += " s=%.0f d=%.1f h=%.1f" % [tr.dist[oi], tr.pts[oi].distance_to(pn), tr.road_h_i(oi)]
				print("RXNEAR2 %s s=%.0f h=%.1f width=%.1f others:%s" % [Catalog.stages()[si].id, sn, tr.road_h(sn), tr.road_half_width(sn) * 2.0, out])
		for a in DevArgs.all():
			if a.begins_with("--rxlat="):
				var sl := float(a.substr(8))
				var il := tr.index_at(sl)
				var line := "RXLAT %s s=%.0f road_h=%.2f hw=%.1f |" % [Catalog.stages()[si].id, sl, tr.road_h(sl), tr.road_half_width(sl)]
				for latv in range(-12, 13, 2):
					var q: Vector2 = tr.pts[il] + tr.nrm[il] * float(latv)
					line += " %d:%.1f(%.1f)" % [latv, tr.terrain.height(q), tr.surface_height(q, sl, float(latv))]
				print(line)
		if DevArgs.has("--rxgaps"):
			for g in tr.joker_gaps():
				var jb := tr.joker_band(float(g.s))
				print("RXGAP %s s=%.0f gap_lat=%.1f band=(%.1f,%.1f)" % [Catalog.stages()[si].id, float(g.s), float(g.lat), jb.x, jb.y])
		print("RXCORNERS %s len=%.0f joker=%s corners=%s" % [Catalog.stages()[si].id, tr.length, str([float(tr.joker.get("s0", 0.0)), float(tr.joker.get("s1", 0.0))]), cl])
		var gl := ""
		var sg := 0.0
		while sg < tr.length:
			gl += " %.0f:%.1f" % [sg, 100.0 * (tr.road_h(sg + 8.0) - tr.road_h(sg - 8.0)) / 16.0]
			sg += 40.0
		print("RXGRADE %s grade%% every 40m:%s" % [Catalog.stages()[si].id, gl])
		print("RXSEAMN %s nrm0=%s nrmN=%s tang0=%s tangN=%s n=%d" % [Catalog.stages()[si].id, str(tr.nrm[0]), str(tr.nrm[nlast]), str(tr.tang[0]), str(tr.tang[nlast]), tr.pts.size()])
		print("RXSEAMGAP %s gap=%.2f start_s=%.1f finish_s=%.1f len=%.1f" % [Catalog.stages()[si].id, tr.pts[nlast].distance_to(tr.pts[0]), tr.start_s, tr.finish_s, tr.length])
		print("RXSEAM %s elev[0]=%.2f elev[last]=%.2f road_h(0)=%.2f road_h(L-1)=%.2f road_h(L-10)=%.2f road_h(10)=%.2f heights0=%.2f heightsN=%.2f bank0=%.3f bankN=%.3f" % [Catalog.stages()[si].id, tr.elev[0], tr.elev[nlast], tr.road_h(0.0), tr.road_h(tr.length - 1.0), tr.road_h(tr.length - 10.0), tr.road_h(10.0), tr.heights[0], tr.heights[nlast], tr.bank_slope(0), tr.bank_slope(nlast)])
		print("RXCROSS %s %s" % [Catalog.stages()[si].id, str(tr.stacked_crossing)])
		print("RXCHECK %s samples=%d buried=%d worst=%.2f@%s perched=%d worst=%.2f@%s" % [Catalog.stages()[si].id, total, buried, worst_b, wb, perched, worst_p, wp])


## Wall test: hold full throttle with the nose angled into the wall and watch speed, then try to drive away.
func _run_rxgrind(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		Game.stage_index = si
		await app._start_race()
		var tr := app.race.stage.track
		var c: Car = app.race.player
		app.race.drivers.erase(c)
		while app.race.state != Race.State.RACING:
			await app.get_tree().process_frame
		for case_i in 3:
			var s0 := 40.0
			var side := 1.0 if case_i != 1 else -1.0
			c.place_at(s0, side * (tr.road_half_width(s0) - 1.2) if case_i < 2 else 0.0)
			var i := tr.index_at(s0)
			var tang := tr.tang[i]
			c.h = atan2(tang.x, tang.y) + (side * -0.07 if case_i < 2 else 0.0)   # nose slightly toward the wall (case 2: control, no wall)
			c.vel = tang * 20.0
			c.throttle = 1.0
			c.steer = 0.0
			var t := 0.0
			var line := "RXGRIND %s case=%d side=%.0f speed:" % [Catalog.stages()[si].id, case_i, side]
			for f in 480:
				await app.get_tree().physics_frame
				t += 1.0 / 60.0
				if f % 60 == 59:
					line += " %.1f" % c.vel.length()
				if case_i == 2 and f % 30 == 0 and f < 210:
					print("  GRIND f=%d v=%.1f vl=%.1f lat=%.2f dh=%.3f yaw=%.2f slip=%.2f thr=%.1f grounded=%s" % [f, c.vel.length(), c.v_long, c.lat, wrapf(c.h - atan2(tang.x, tang.y), -PI, PI), c.yaw_rate, c.slip, c.throttle, str(not c.airborne)])
			# Now stop dead against the wall and try to drive off.
			c.place_at(s0 + 40.0, side * tr.road_half_width(s0 + 40.0))
			c.vel = Vector2.ZERO
			c.throttle = 1.0
			c.steer = 0.0
			c.h = atan2(tang.x, tang.y) + side * -0.6
			var start := c.s
			for f in 360:
				await app.get_tree().physics_frame
			line += " | pinned restart: moved %.1f m, speed %.1f" % [c.s - start, c.vel.length()]
			print(line)


## Standing start, full throttle, straight: time to 50 / 80 / 100 km/h, and speed after 5 s (laps of wet grip included).
func _run_rxaccel(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		Game.stage_index = si
		await app._start_race()
		var tr := app.race.stage.track
		var c: Car = app.race.player
		app.race.drivers.erase(c)
		while app.race.state != Race.State.RACING:
			await app.get_tree().process_frame
		var s0 := float(app._arg_float("--rxaccel_s=", 20.0))
		c.place_at(s0, 0.0)
		c.throttle = 1.0
		c.steer = 0.0
		var t0 := app.race._race_time_for_bench()
		var t := 0.0
		var marks := {13.9: -1.0, 22.2: -1.0, 27.8: -1.0}
		var line := "RXACCEL %s patch=%s:" % [Catalog.stages()[si].id, c.patch_kind]
		for f in 2400:
			await app.get_tree().physics_frame
			t = app.race._race_time_for_bench() - t0
			var v := c.vel.length()
			for m in marks.keys():
				if marks[m] < 0.0 and v >= m:
					marks[m] = t
			if t >= 5.0 and not line.contains("v@5s"):
				line += " v@5s=%.1f s=%.0f lat=%.1f" % [v, c.s, c.lat]
		line += " t50=%.1f t80=%.1f t100=%.1f" % [marks[13.9], marks[22.2], marks[27.8]]
		print(line)


## Drive into every wall from the inside at speed, around the whole circuit, and report any car that ends up beyond it.
func _run_rxwall(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		Game.stage_index = si
		await app._start_race()
		var tr := app.race.stage.track
		var c: Car = app.race.player
		app.race.drivers.erase(c)
		while app.race.state != Race.State.RACING:
			await app.get_tree().process_frame
		var tested := 0
		var passed := 0
		var s0 := app._arg_float("--rxwall_s=", 30.0)
		var one_only := false
		for a in DevArgs.all():
			if a.begins_with("--rxwall_s=") and not DevArgs.has("--rxwall_range"):
				one_only = true
		var s_end := app._arg_float("--rxwall_end=", tr.length - 30.0)
		while s0 < s_end:
			for side in [-1.0, 1.0]:
				var bars := tr.barriers_at(s0, side)
				if bars.is_empty():
					continue
				var wall := 0.0
				for bar in bars:
					wall = maxf(wall, tr.barrier_wall(bar, s0))
				# Start inside the road on that side, aimed at the wall at 45 degrees.
				var start_lat: float = float(side) * maxf(tr.road_half_width(s0) - 2.0, 1.0)
				c.place_at(s0, start_lat)
				var i := tr.index_at(s0)
				var tang := tr.tang[i]
				var nrm := tr.nrm[i]
				var dir: Vector2 = (tang + nrm * float(side)).normalized()
				c.h = atan2(dir.x, dir.y)
				c.vel = dir * 14.0
				c.throttle = 1.0
				c.steer = 0.0
				var worst := 0.0
				for f in 150:
					await app.get_tree().physics_frame
					if one_only and f % 5 == 0:
						print("  WTRACE side=%.0f f=%d s=%.0f lat=%.2f v=%.1f y=%.2f air=%s wall=%s" % [side, f, c.s, c.lat, c.vel.length(), c.y, str(c.airborne), str(tr.barriers_at(c.s, signf(c.lat)).map(func(b): return "%s/%s:%.1f" % [b.kind, b.get("ref", ""), tr.barrier_wall(b, c.s)]))])
					var bars2 := tr.barriers_at(c.s, signf(c.lat))
					var w2 := 0.0
					for bar in bars2:
						w2 = maxf(w2, tr.barrier_wall(bar, c.s))
					if w2 > 0.0 and absf(c.lat) > w2 + 0.4 and signf(c.lat) == side:
						worst = maxf(worst, absf(c.lat) - w2)
				# Where it came to rest: is the body overlapping the wall?
				var bars3 := tr.barriers_at(c.s, signf(c.lat))
				var wmax := 0.0
				for bar in bars3:
					if str(bar.kind) != "island":
						wmax = maxf(wmax, tr.barrier_wall(bar, c.s))
				var nn := tr.nrm[c.track_i] * signf(c.lat)
				var ext_end := c.half_wid * absf(c.right_axis().dot(nn)) + c.half_len * absf(c.fwd().dot(nn))
				var overlap := absf(c.lat) + ext_end - wmax
				if wmax > 0.0 and overlap > 0.3 and absf(c.lat) < wmax + 1.0:
					print("RXWALLEND %s s=%.0f side=%.0f overlap=%.2f lat=%.2f wall=%.2f speed=%.1f" % [Catalog.stages()[si].id, s0, side, overlap, c.lat, wmax, c.vel.length()])
				tested += 1
				if worst > 0.0:
					passed += 1
					print("RXWALLPASS %s s=%.0f side=%.0f wall=%.1f beyond=%.1f barriers=%s" % [Catalog.stages()[si].id, s0, side, wall, worst, str(bars.map(func(b): return "%s/%s" % [b.kind, b.get("ref", "")]))])
			if one_only:
				break
			s0 += 25.0
		print("RXWALLSUM %s tested=%d passed_through=%d" % [Catalog.stages()[si].id, tested, passed])
