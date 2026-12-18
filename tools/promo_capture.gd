extends "res://scripts/main.gd"
## Promo capture: an AI-driven race with the HUD hidden and a scripted list of cinematic camera shots and events, for recording footage.
##
## Record frame-perfect video (any machine works; a faster one just finishes sooner):
##   godot --path . --rendering-driver opengl3 --resolution 1920x1080 --write-movie out.avi --fixed-fps 60 \
##         tools/promo_capture.tscn -- --shot=x --stage=102 --tod=1 --wx=2 --preset=ultra --fps=60 --shots=cockpit:5,pass:5
## Arguments (after the --): --stage=N or --rx=<circuit id>, --tod=0..3, --wx=0..2, --preset=low|medium|high|ultra, --opp=N rivals,
## --start=N metres along the stage to begin, --fps=N (must match --fixed-fps), --shots=<list>, --scale=N (every shot N times longer).
## --shot=x is required (it switches the game into its tool mode).
##
## The shot list is comma separated. Each entry is a shot "name:seconds" or a command "!name=value" (no duration).
## Shots, views:   cockpit bonnet low close chase far
## Shots, moves:   pass     trackside camera outside the road; the car drives past it
##                 pass2    low trackside camera inside the road, long lens
##                 ramp     low trackside camera beside the next jump, the car seen leaving the ground (use after !jump)
##                 orbit    slow circle round the car
##                 rise     from road level behind the car up into a high chase
##                 front    low camera ahead of the car looking back, backing away
##                 glide    slow dolly beside the road at the car's pace, looking ahead (pop-up scenery unfolds into view)
## Shots, close:   lamp     close on the front lamp, travelling with the car
##                 wheel    close on a front wheel, travelling with the car (mud, suspension)
##                 tail     low behind the car on the tail lights
##                 reveal   the lights reveal: cockpit view, the driver's hand switches the lamps on, then the camera moves out and
##                          round to show the beams (start it with the lamps off: "!lights=off" first)
## Commands:       !lights=on|off|toggle   !slow=0.3 (game speed; 1 = normal)   !hit (knock the car sideways into damage)
##                 !jump[=speed m/s, default 34] (move the cars to just before the next jump: the ramp arrives under a second into the next shot)   !tod=0..3 (change the time of day on the spot)
##                 !stage=INDEX/TOD/WX/START (load another stage; TOD, WX and START optional)
## Example: --shots=cockpit:2,!lights=off,reveal:6,pass:4,!slow=0.3,!hit,pass2:3,!slow=1

const VIEWS := {"cockpit": 4, "bonnet": 3, "low": 1, "close": 5, "chase": 0, "far": 2}
const DEFAULT_LIST := "glide:5,pass:5,low:5,orbit:6,pass2:5,close:5,front:5,rise:6,bonnet:5,chase:5"
var _fps := 60.0
var _held_driver = null   # the player's AI driver, taken off while the car sits on the grid so the wheel stays straight
var _slowjump := 0.0      # >0: slow the game by this factor from the jump lip until the car has landed (!slowjump=0.2)
var _jump_state := 0      # 0 waiting, 1 slowed, 2 done
var _land_hold := 0
var _brake_on := false
var _spin_hold := 0.0   # seconds the wheel stays still before it starts to turn
var _spin_ramp := 1.0   # seconds it takes to reach full speed
var _spin_f := 0
var _spin_cur := 0.0
var _gravel: CPUParticles3D = null
var _feed_ctl := false   # the shot drives the stadium screen picture itself (a chase view of the player's car, every frame)
var _feed_p := Vector3.ZERO
var _slow_cur := 1.0     # the current slow-motion factor, eased so the jump never lurches
var _lip_s := -1.0
var _jump_run := 0.0     # extra run-up before the lip, so the approach is in shot
var _spin_rate := 0.0   # >0: the wheels are turned by hand at this many rad/s of recorded time (the car stays on the spot)
var _top_h := 0.0
var _top_ok := false
var _scr_pos := Vector3.ZERO
var _dr_hold := Vector3.ZERO
var _heat_hold := 0.0   # >0: every car's brake discs are kept at this heat, fading slowly (!heat=1)
var _wsmooth_p := Vector3.ZERO
var _wsmooth_t := Vector3.ZERO
var _aero_b := 0.0
var _aero_taken := false
var _aero_hold := 0
var _spr_local := Vector3.ZERO
var _spr_h := 0.0
var _lvl_y := 0.0
var _wsmooth_ok := false
var _fun_h := 0.0   # funnel shot: the camera's smoothed heading
var _fun_ok := false
var _sweep := {}   # time-of-day sweep in progress: {a, b, dur, t}


## Runs every frame: advances a time-of-day sweep (!sweep) by recorded time, so it does not depend on the game speed.
func _promo_tick() -> void:
	if race == null:
		return
	if race.stage != null and race.stage.rx_props != null and is_instance_valid(race.player):
		var rp: RxProps = race.stage.rx_props
		if _promo_arg("--tvtarget=", "0") == "1":
			rp.tv_target = race.player   # the stadium screens follow the player's car even with the game camera switched off
		if _feed_ctl and rp._feed_vp != null:
			var fc: Car = race.player
			var ffwd := Vector3(sin(fc.h), 0.0, cos(fc.h))
			var fright := Vector3(ffwd.z, 0.0, -ffwd.x)
			var fwant := fc.global_position - ffwd * 9.0 + fright * 3.2 + Vector3(0, 4.2, 0)
			_feed_p = fwant if _feed_p == Vector3.ZERO else _feed_p.lerp(fwant, 0.18)
			rp._feed_t = 1.0e9   # the game's own screen update stands down
			rp._feed_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			rp._feed_cam.global_transform = Transform3D(Basis.looking_at((fc.global_position + ffwd * 3.0 + Vector3(0, 0.7, 0)) - _feed_p, Vector3.UP), _feed_p)
	if _spin_rate > 0.0:
		_spin_f += 1
		var tt := float(_spin_f) / _fps - _spin_hold
		_spin_cur = _spin_rate * smoothstep(0.0, maxf(_spin_ramp, 0.01), tt)
		for wi in 4:
			race.player._wheel_spin[wi] += _spin_cur / _fps
		_update_gravel()
	if _held_driver != null:
		race.player.steer = 0.0
	if _heat_hold > 0.0:
		for hc in race.cars:
			hc._disc_heat = _heat_hold
		_heat_hold = maxf(_heat_hold - 0.1 / _fps, 0.0)
	if _slowjump > 0.0 and is_instance_valid(race.player):
		var pc: Car = race.player
		if pc.airborne:
			_jump_state = 1
		elif _jump_state == 1:
			_jump_state = 2
			_land_hold = 24
		if _land_hold > 0:
			_land_hold -= 1
		var near_lip := _lip_s > 0.0 and pc.s > _lip_s - 7.0 and _jump_state == 0
		var want_slow := _slowjump if (near_lip or _jump_state == 1 or _land_hold > 0) else 1.0
		_slow_cur = lerpf(_slow_cur, want_slow, 0.07)   # eased in and out: no sudden change of speed
		race.sim_dt = _slow_cur / _fps
	if _sweep.is_empty():
		return
	_sweep["t"] = float(_sweep["t"]) + 1.0 / _fps
	var k := clampf(float(_sweep["t"]) / float(_sweep["dur"]), 0.0, 1.0)
	race.stage._apply_lighting(lerpf(float(_sweep["a"]), float(_sweep["b"]), k))
	if k >= 1.0:
		_sweep = {}


## Gravel thrown out behind the spinning wheel (backwards, away from the camera side of the car).
func _update_gravel() -> void:
	var car: Car = race.player
	if _gravel == null:
		_gravel = CPUParticles3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 0.04, 0.05)
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.74, 0.60, 0.40)
		gm.roughness = 1.0
		bm.material = gm
		_gravel.mesh = bm
		_gravel.amount = 230
		_gravel.lifetime = 1.3
		_gravel.local_coords = false
		_gravel.spread = 24.0
		_gravel.gravity = Vector3(0, -9.8, 0)
		_gravel.scale_amount_min = 0.5
		_gravel.scale_amount_max = 1.6
		_gravel.angular_velocity_min = -300.0
		_gravel.angular_velocity_max = 300.0
		_gravel.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_gravel.emission_sphere_radius = 0.1
		_gravel.speed_scale = 0.8
		_gravel.emitting = false
		race.add_child(_gravel)
	var fwd := Vector3(sin(car.h), 0.0, cos(car.h))
	var wp: Vector3 = car.global_transform * car._wheel_base[0]
	_gravel.global_position = Vector3(wp.x, wp.y - 0.3, wp.z) - fwd * 0.25
	_gravel.direction = (-fwd + Vector3(0, 0.55, 0)).normalized()
	var k := clampf(_spin_cur / maxf(_spin_rate, 0.01), 0.0, 1.0)
	_gravel.initial_velocity_min = 2.0 * k
	_gravel.initial_velocity_max = 5.2 * k
	_gravel.emitting = k > 0.08


## Knock the car about on purpose: five spaced hits on one body zone, so doors spring, bumpers and mirrors come off.
func _dmg_routine(zone: String) -> void:
	var car: Car = race.player
	for _i in 5:
		var at := car.pos
		match zone:
			"front": at = car.pos + car.fwd() * car.half_len
			"rear": at = car.pos - car.fwd() * car.half_len
			"left": at = car.pos - car.right_axis() * car.half_wid
			_: at = car.pos + car.right_axis() * car.half_wid
		car.add_damage(at, 18.0)
		await get_tree().create_timer(0.55).timeout


func _promo_arg(prefix: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _run_shot() -> void:
	get_tree().process_frame.connect(_promo_tick)
	Settings.apply_preset(_promo_arg("--preset=", "ultra"))
	Settings.set_value("opponents", int(_arg_float("--opp=", 3.0)))
	Settings.set_value("show_fps", false)
	if _promo_arg("--sameclass=", "0") == "1":   # every rival drives a car of the player's class
		Settings.set_value("same_class", true)
	Settings.set_value("time_moves", false)
	_fps = _arg_float("--fps=", 60.0)
	var car_arg := _promo_arg("--car=", "")
	if car_arg != "":   # --car=<car id>: the player's car
		for ci in Catalog.cars().size():
			if str(Catalog.cars()[ci].get("id", "")) == car_arg:
				Game.car_index = ci
	var stage_i := int(_shot.get("stage", 102))
	var rx := _promo_arg("--rx=", "")
	if rx != "":
		for si in Catalog.stages().size():
			if str(Catalog.stages()[si].get("id", "")) == rx:
				stage_i = si
	await _load(stage_i, int(_arg_float("--tod=", 1.0)), int(_arg_float("--wx=", 0.0)), _arg_float("--start=", 60.0))
	var scale := _arg_float("--scale=", 1.0)
	for entry in _promo_arg("--shots=", DEFAULT_LIST).split(",", false):
		if entry.begins_with("!"):
			print("PROMO command %s" % entry)
			await _command(entry.substr(1))
			continue
		var parts := entry.split(":")
		var secs := (float(parts[1]) if parts.size() > 1 else 5.0) * scale
		print("PROMO shot %s %.1fs at s=%.0f" % [parts[0], secs, race.player.s])
		print("PROMO mark start %s frame=%d s=%.2f" % [parts[0], Engine.get_frames_drawn(), race.player.s])
		await _shot_run(parts[0], secs)
		print("PROMO mark end %s frame=%d s=%.2f" % [parts[0], Engine.get_frames_drawn(), race.player.s])
	print("PROMO done")
	get_tree().quit()


## Load a stage and start the AI race with no HUD, the cars up to speed.
func _load(stage_i: int, tod: int, wx: int, start: float) -> void:
	if race != null:
		_clear_race()
		await get_tree().process_frame
	Game.mode = Game.Mode.RACE
	var ent := _promo_arg("--entrants=", "")
	if ent != "":   # --entrants=id[:livery]/id...: the rivals' cars, chosen by name (the field is handed over as a championship grid)
		var grid: Array = [{"name": "You", "car": Game.car_index, "skill": 1.0, "player": true}]
		var ni := 0
		for part in ent.split("/", false):
			var bits := part.split(":")
			for ci in Catalog.cars().size():
				if str(Catalog.cars()[ci].get("id", "")) == bits[0]:
					var ge := {"name": str(Catalog.AI_NAMES[ni % Catalog.AI_NAMES.size()]), "car": ci, "skill": 0.97, "player": false}
					if bits.size() > 1:
						ge["livery"] = int(bits[1])
					grid.append(ge)
					ni += 1
		Game.champ_entrants = grid
		Game.mode = Game.Mode.CHAMPIONSHIP
	Game.stage_index = stage_i
	Game.time_of_day = tod
	Game.weather_override = wx
	_shot["autopilot"] = true
	await _start_race()
	_shot.erase("autopilot")
	if start < 0.0:   # --start=-1: stay on the grid (cars still), until the !go command
		race._intro_t = -1.0
		race._count = 999.0
		race.camera.snap()
		if race.drivers.has(race.player):   # steering held straight on the grid; !go gives the driver back
			_held_driver = race.drivers[race.player]
			race.drivers.erase(race.player)
	else:
		race.skip_to_s(start)
		var gap := _arg_float("--gap=", 0.0)
		if gap > 0.0:   # more room between the cars than the default grid
			for gi in race.cars.size():
				var gc: Car = race.cars[gi]
				gc.place_at(start - gap * float(gi) + (0.0 if gc == race.player else 3.0), (-2.5 if gi % 2 == 0 else 2.5) if race.cars.size() > 1 else 0.0)
				gc.vel = gc.fwd() * 22.0
			race.camera.snap()
	race._hud_layer.visible = false   # no HUD, no touch controls
	race.sim_dt = 1.0 / _fps
	race.promo_cam = true
	for _w in int(_fps):   # a second of driving so everything settles
		await get_tree().process_frame


func _command(c: String) -> void:
	var kv := c.split("=")
	var key := kv[0]
	var val := kv[1] if kv.size() > 1 else ""
	var car: Car = race.player
	match key:
		"lights":
			var want := val != "off"
			if val == "off":   # lamps forced off on every car: they must not come on by themselves as night falls
				for lc in race.cars:
					lc._lights_override = 0
					lc.set_headlight_level(0.0)
			elif val == "toggle" or car.lights_on() != want:
				car.toggle_headlights()
		"slow":
			race.sim_dt = clampf(float(val), 0.02, 4.0) / _fps   # the game's own step per recorded frame: 0.2 = five times slower (Engine.time_scale does nothing under --write-movie)
		"hit":
			var side := 1.0 if int(car.s) % 2 == 0 else -1.0
			car.vel += race.stage.track.nrm[car.track_i] * side * 22.0
			car.add_damage(car.pos + car.right_axis() * car.half_wid * side, 16.0)
		"jump":
			var found_jump := false
			_jump_run = float(_promo_arg("--jumprun=", "0"))
			for f: Dictionary in race.stage.track.features:
				if str(f["type"]) == "jump" and float(f["s0"]) > car.s + 30.0 and float(f["s0"]) < race.stage.track.length - 150.0:
					race.skip_to_s(float(f["s0"]) - 8.0 - _jump_run)
					_lip_s = float(f["s0"])
					found_jump = true
					var jv := float(val) if val != "" else 34.0
					for rc: Car in race.cars:
						rc.vel = rc.fwd() * jv   # a launch needs speed
					print("PROMO jump at s=%.0f" % float(f["s0"]))
					break
			if not found_jump:
				print("PROMO no jump ahead on this stage")
			race._hud_layer.visible = false
		"sweep":   # !sweep=from/to/seconds : slide the light from one phase to another (0 day, 1 dusk, 2 night) over recorded seconds
			var sp := val.split("/")
			_sweep = {"a": float(sp[0]), "b": float(sp[1]), "dur": float(sp[2]), "t": 0.0}
		"feeddump":
			var rpd: RxProps = race.stage.rx_props
			print("PROMO feed cam pos=", rpd._feed_cam.global_position, " car=", race.player.global_position, " mode=", rpd._feed_vp.render_target_update_mode, " size=", rpd._feed_vp.size, " cull=", rpd._feed_cam.cull_mask, " own_world=", rpd._feed_vp.own_world_3d, " ctl=", _feed_ctl)
			rpd._feed_vp.get_texture().get_image().save_png(_promo_arg("--dump=", "/tmp/claude-0/s/237359301567/scratchpad/v8/feed_dump.png"))
		"probe":   # print the track's bridges, underpasses, corners and the elevation profile (planning shots)
			var ptr: Track = race.stage.track
			print("PROMO probe length=%.0f" % ptr.length)
			for b in ptr.bridges:
				print("PROMO probe bridge ", b)
			for n in ptr.notes:
				if str(n.get("kind", "")) == "underpass":
					print("PROMO probe underpass s0=%.0f s1=%.0f" % [float(n["s0"]), float(n["s1"])])
			for pf: Dictionary in ptr.features:
				print("PROMO probe feature ", str(pf["type"]), " s0=", pf.get("s0"), " s1=", pf.get("s1"), " h=", pf.get("h"))
			for pp: Dictionary in ptr.patches:
				print("PROMO probe patch ", pp["kind"], " s0=%.0f s1=%.0f" % [float(pp["s0"]), float(pp["s1"])])
			for hn in ptr.notes:
				if bool(hn.get("hairpin", false)):
					print("PROMO probe hairpin s0=%.0f s1=%.0f dir=%s" % [float(hn["s0"]), float(hn["s1"]), str(hn.get("dir"))])
			for pc in ptr.corners:
				print("PROMO probe corner s0=%.0f s1=%.0f dir=%s sev=%s" % [float(pc["s0"]), float(pc["s1"]), str(pc["dir"]), str(pc["sev"])])
			for si in range(0, int(ptr.length), 40):
				var pi := ptr.index_at(float(si))
				print("PROMO probe s=%d p=(%.0f,%.0f) elev=%.1f" % [si, ptr.pts[pi].x, ptr.pts[pi].y, ptr.road_h_i(pi)])
		"dbgwheel":
			var w0: Node3D = race.player._wheels[0]
			for ch in w0.get_children():
				var info := ch.get_class() + " " + str(ch.name)
				if ch is MeshInstance3D and ch.mesh != null:
					info += " aabb=" + str(ch.mesh.get_aabb()) + " surfs=" + str(ch.mesh.get_surface_count())
				for gc in ch.get_children():
					info += " | " + gc.get_class() + (" aabb=" + str(gc.mesh.get_aabb()) if gc is MeshInstance3D and gc.mesh != null else "")
				print("PROMO wheel0 child ", info)
		"heat":   # !heat=1 : the brake discs of every car start glowing hot (as after hard braking); they cool on their own over ~3 s
			_heat_hold = clampf(float(val) if val != "" else 1.0, 0.0, 1.0)
		"go":   # release the cars from the grid
			if _held_driver != null:
				race.drivers[race.player] = _held_driver
				_held_driver = null
			race._count = 0.02
		"slowjump":   # slow motion from take-off to landing of the next jump
			_slowjump = float(val)
			_jump_state = 0
		"fold":   # fold all the pop-up scenery flat at once, so it unfolds in waves as the camera arrives
			var sc: Scenery = race.stage.scenery
			sc._up.clear()
			for fi in sc._springs.size():
				var fs = sc._springs[fi]
				if fs != null:
					fs.set_target(0.0)
					fs.step(10.0)
					var fp: Node3D = sc._pivots[fi]
					fp.rotation.x = PI * 0.5
					fp.visible = false
		"car":   # !car=<car id> : switch the player's car (reloads the stage where it is)
			for ci in Catalog.cars().size():
				if str(Catalog.cars()[ci].get("id", "")) == val:
					Game.car_index = ci
			await _load(Game.stage_index, Game.time_of_day, Game.weather_override, race.player.s)
		"stageid":   # !stageid=<stage id>/TOD/WX/START
			var sp2 := val.split("/")
			for si in Catalog.stages().size():
				if str(Catalog.stages()[si].get("id", "")) == sp2[0]:
					await _load(si, int(sp2[1]) if sp2.size() > 1 else 0, int(sp2[2]) if sp2.size() > 2 else 0, float(sp2[3]) if sp2.size() > 3 else 300.0)
		"dmg":   # !dmg=front|rear|left|right
			_dmg_routine(val)
		"corner1":   # jump to a little before the first corner (where the drone works and the screen shows its picture)
			var tr: Track = race.stage.track
			if not tr.corners.is_empty():
				race.skip_to_s(maxf(float(tr.dist[int(tr.corners[0].apex)]) - (float(val) if val != "" else 110.0), 0.0))
		"spin":   # !spin=rad/s/hold_s/ramp_s : the wheels sit still, then spin up on the spot (use with --start=-1, the car sits on the grid)
			var spp := val.split("/")
			_spin_rate = float(spp[0])
			_spin_hold = float(spp[1]) if spp.size() > 1 else 0.0
			_spin_ramp = float(spp[2]) if spp.size() > 2 else 1.0
			_spin_f = 0
		"hairpin":   # !hairpin=metres_before : jump to before the tightest bend that also has a climb or drop (measured from the road itself)
			var tr2: Track = race.stage.track
			var total: float = float(tr2.dist[tr2.dist.size() - 1])
			var best_s := -1.0
			var best_sc := -1.0
			var best_info := ""
			var sx := 150.0
			while sx < total - 200.0:
				var i0 := tr2.index_at(sx - 18.0)
				var i1 := tr2.index_at(sx + 18.0)
				var im := tr2.index_at(sx)
				var t0: Vector2 = (tr2.pts[im] - tr2.pts[i0]).normalized()
				var t1: Vector2 = (tr2.pts[i1] - tr2.pts[im]).normalized()
				var turn := rad_to_deg(absf(t0.angle_to(t1)))
				var dh := absf(tr2.road_h_i(tr2.index_at(sx + 45.0)) - tr2.road_h_i(tr2.index_at(sx - 45.0)))
				var sc := turn + dh * 6.0
				if sc > best_sc:
					best_sc = sc
					best_s = sx
					best_info = "turn=%.0f deg over 36 m, dh=%.1f m" % [turn, dh]
				sx += 6.0
			print("PROMO hairpin best s=%.0f %s score=%.0f" % [best_s, best_info, best_sc])
			if best_s > 0.0:
				race.skip_to_s(maxf(best_s - (float(val) if val != "" else 90.0), 0.0))
		"tod":
			Game.time_of_day = int(val)
			await _load(Game.stage_index, int(val), Game.weather_override, race.player.s)
		"stage":
			var p := val.split("/")
			await _load(int(p[0]), int(p[1]) if p.size() > 1 else Game.time_of_day, int(p[2]) if p.size() > 2 else Game.weather_override, float(p[3]) if p.size() > 3 else 60.0)
	await get_tree().process_frame


## Is a solid piece of scenery (tree, sign, post, fence) within `radius` of this point?
func _blocked(p: Vector3, radius: float) -> bool:
	var obs: Dictionary = race.stage.scenery.obstacles
	var c := Vector2(p.x, p.z)
	var cx := floori(c.x / 8.0)
	var cz := floori(c.y / 8.0)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var arr: Array = obs.get(Vector2i(cx + dx, cz + dz), [])
			for o: Array in arr:
				var r := float(o[2])
				if r >= 0.15 and Vector2(float(o[0]), float(o[1])).distance_to(c) < r + radius:
					return true
	return false


## Is the line from a to b free of scenery (ignoring the last 3 m, where the car is)?
func _sight_clear(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var steps := int(maxf(d - 3.0, 0.0) / 1.5)
	for i in range(1, steps + 1):
		if _blocked(a.lerp(b, float(i) * 1.5 / maxf(d, 0.01)), 0.7):
			return false
	return true


func _shot_run(name: String, secs: float) -> void:
	var frames := int(secs * _fps)
	var cam: ChaseCamera = race.camera
	if VIEWS.has(name):
		race.promo_cam = false
		cam.force_view = int(VIEWS[name])
		cam.snap()
		var air := false
		for vf in frames:
			if OS.get_cmdline_user_args().has("--debugair") and vf % 5 == 0:
				print("PROMO dbg s=%.0f v=%.1f y=%.2f vy=%.2f air=%s" % [race.player.s, race.player.speed(), race.player.y, race.player.vy, str(race.player.airborne)])
			if race.player.airborne != air:
				air = race.player.airborne
				print("PROMO car %s at frame %d (s=%.0f)" % ["airborne" if air else "landed", vf, race.player.s])
			await get_tree().process_frame
		return
	race.promo_cam = true
	cam.force_view = 0
	var car: Car = race.player
	var track: Track = race.stage.track
	var anchor := Vector3.ZERO   # fixed camera spot for the passing shots, ahead of the car
	if name == "pass" or name == "pass2" or name == "ramp" or name == "brake":
		var s_ahead := car.s + maxf(car.speed(), 12.0) * secs * 0.5
		if name == "brake":   # the car runs up to here and stops hard beside the camera
			s_ahead = car.s + 30.0
		if name == "ramp":   # beside the lip of the next jump, so the car is seen leaving the ground
			for f: Dictionary in track.features:
				if str(f["type"]) == "jump" and float(f["s1"]) > car.s:
					s_ahead = float(f["s1"]) + 4.0
					break
		var i := track.index_at(s_ahead)
		var side0 := 1.0 if name == "pass" else -1.0
		var height := 2.2 if name == "pass" else (1.5 if name == "ramp" else (0.55 if name == "brake" else 0.7))
		var found := false
		for off: float in ([5.5, 7.0, 9.0, 4.5] if name == "brake" else [9.0, 12.0, 15.0, 7.0, 18.0]):
			for side: float in [side0, -side0]:
				var p: Vector2 = track.pts[i] + track.nrm[i] * side * off
				var cand := Vector3(p.x, Stage.ROAD_Y + track.road_h_i(i) + height, p.y)
				var ok := not _blocked(cand, 3.5)
				for ds in [-14.0, -7.0, 0.0, 7.0]:   # the road the car will cross must be visible from here
					var j := track.index_at(s_ahead + ds)
					var rp := Vector3(track.pts[j].x, Stage.ROAD_Y + track.road_h_i(j) + 0.8, track.pts[j].y)
					ok = ok and _sight_clear(cand, rp)
				if ok:
					anchor = cand
					found = true
					break
			if found:
				break
		if not found:
			print("PROMO warning: no clear spot for %s, using the default" % name)
			var p2: Vector2 = track.pts[i] + track.nrm[i] * side0 * 9.0
			anchor = Vector3(p2.x, Stage.ROAD_Y + track.road_h_i(i) + height, p2.y)
	if name == "cork":   # beside the road at the foot of the corkscrew, on the outer side, looking back at the cars coming in
		var sa := float(_promo_arg("--corks=", "1262"))
		var ci := track.index_at(sa)
		var cc := Vector2(-150.0, -62.0)
		var sd := 1.0
		if (track.pts[ci] + track.nrm[ci] * 9.0).distance_to(cc) < (track.pts[ci] - track.nrm[ci] * 9.0).distance_to(cc):
			sd = -1.0
		var cp2: Vector2 = track.pts[ci] + track.nrm[ci] * sd * float(_promo_arg("--corkoff=", "9"))
		anchor = Vector3(cp2.x, Stage.ROAD_Y + track.road_h_i(ci) + float(_promo_arg("--corkh=", "1.6")), cp2.y)
	var screen_cam := Transform3D()
	if name == "screen" or name == "drone":   # in front of the nearest drone screen, looking at it
		var quad: MeshInstance3D = null
		var qd := 1e9
		var qref := car.global_position   # the drone chase ends at the screen nearest to where the cars will be 190 m on
		if name == "drone":
			var qi := track.index_at(car.s + float(_promo_arg("--dronelead=", "190")))
			qref = Vector3(track.pts[qi].x, Stage.ROAD_Y + track.road_h_i(qi), track.pts[qi].y)
		for n in race.stage.rx_props.get_children():
			if n is MeshInstance3D and n.mesh is QuadMesh and n.layers == (1 << 19):
				var dd: float = n.global_position.distance_to(qref)
				if dd < qd:
					qd = dd
					quad = n
		if quad == null:
			print("PROMO warning: no drone screen on this stage")
		else:
			_feed_ctl = _promo_arg("--feedctl=", "0") == "1"
			var rp: RxProps = race.stage.rx_props   # a crisper drone picture on the screen than the game needs: full HD, anti-aliased
			var hd := int(_promo_arg("--feedhd=", "2"))   # 0 = the game's own picture, 1 = bigger picture only, 2 = bigger and anti-aliased
			if rp._feed_vp != null and hd >= 1:
				rp._feed_vp.size = Vector2i(1280, 720) if hd == 1 else Vector2i(1920, 1080)
				if hd >= 2:
					rp._feed_vp.msaa_3d = Viewport.MSAA_4X
					rp._feed_cam.far = 400.0
			var qp: Vector3 = quad.global_position
			_scr_pos = qp
			var qz: Vector3 = quad.global_basis.z.normalized()
			screen_cam = Transform3D(Basis.IDENTITY, qp + qz * 12.5 + Vector3(0, -0.8, 0))
			screen_cam = screen_cam.looking_at(qp, Vector3.UP)
	var lit := false
	var glide_off := 6.5
	var was_air := false
	for f in frames:
		var k := float(f) / float(maxi(frames - 1, 1))
		var base := car.global_position
		var fwd := Vector3(sin(car.h), 0.0, cos(car.h))
		var right := Vector3(fwd.z, 0.0, -fwd.x)
		var wheel: Vector3 = car.global_transform * car._wheel_base[0]
		if car.airborne != was_air:
			was_air = car.airborne
			print("PROMO car %s at frame %d (s=%.0f)" % ["airborne" if was_air else "landed", f, car.s])
		match name:
			"brake":   # fixed low camera at the verge; the car brakes hard towards it, tail sliding out
				cam.global_position = anchor
				cam.look_at(base + Vector3(0, 0.45, 0), Vector3.UP)
				cam.fov = 40.0
				var dist := base.distance_to(anchor)
				if not _brake_on and f >= 6:
					_brake_on = true
					if race.drivers.has(car):
						_held_driver = race.drivers[car]
						race.drivers.erase(car)
				if _promo_arg("--slog=", "0") == "1" and f % 6 == 0:
					print("PROMO slip f=%d spd=%.1f slipdeg=%.1f steer=%.2f hb=%.2f" % [f, car.speed(), rad_to_deg(absf(angle_difference(car.h, atan2(car.vel.x, car.vel.y)))), car.steer, car.handbrake])
				if _brake_on:
					car.throttle = 0.0
					car.brake = 1.0
					car.handbrake = float(_promo_arg("--bhand=", "0"))   # no handbrake and no steering: a straight, hard stop reads as real braking
					car.steer = float(_promo_arg("--bsteer=", "0")) if dist > 14.0 else 0.0
			"pass", "pass2", "ramp":
				cam.global_position = anchor
				cam.look_at(base + Vector3(0, 0.8, 0) + fwd * 1.5, Vector3.UP)
				cam.fov = 46.0 if name == "pass" else (30.0 if name == "pass2" else 36.0)
			"orbit":
				var ang := car.h + PI * 0.75 + k * 2.4
				cam.global_position = base + Vector3(sin(ang) * 11.0, 4.2, cos(ang) * 11.0)
				cam.look_at(base + Vector3(0, 0.9, 0) + fwd * 2.0, Vector3.UP)
				cam.fov = 50.0
			"rise":
				var e := k * k * (3.0 - 2.0 * k)
				cam.global_position = base - fwd * lerpf(8.0, 24.0, e) + Vector3(0, lerpf(1.4, 15.0, e), 0)
				cam.look_at(base + fwd * lerpf(3.0, 8.0, e) + Vector3(0, 0.8, 0), Vector3.UP)
				cam.fov = lerpf(58.0, 38.0, e)
			"front":
				cam.global_position = base + fwd * lerpf(7.0, 13.0, k) + right * lerpf(1.5, 3.5, k) + Vector3(0, 1.0, 0)
				cam.look_at(base + Vector3(0, 0.8, 0), Vector3.UP)
				cam.fov = 55.0
			"frontclose":   # close, a little to one side of the nose, backing away: damage to the bonnet, bumper and doors reads clearly
				cam.global_position = base + fwd * lerpf(4.4, 5.6, k) + right * lerpf(2.0, 2.6, k) + Vector3(0, 1.0, 0)
				cam.look_at(base + Vector3(0, 0.7, 0) + fwd * 0.6, Vector3.UP)
				cam.fov = 58.0
			"glide":
				# Beside the road, a little ahead of the car, moving along with it and looking up the road.
				var gp := base + fwd * 15.0 + right * glide_off + Vector3(0, 1.7 + 0.5 * k, 0)
				if _blocked(gp, 1.6) or not _sight_clear(gp, base + Vector3(0, 0.8, 0)):
					for off2: float in [6.5, 9.0, 12.0, -6.5, -9.0, -12.0]:
						var gp2 := base + fwd * 15.0 + right * off2 + Vector3(0, 1.7 + 0.5 * k, 0)
						if not _blocked(gp2, 1.6) and _sight_clear(gp2, base + Vector3(0, 0.8, 0)):
							glide_off = off2
							gp = gp2
							break
				cam.global_position = gp
				cam.look_at(base + fwd * 12.0 + Vector3(0, 1.0, 0), Vector3.UP)
				cam.fov = 52.0
			"lamp":
				var lamp := wheel + fwd * 0.9 + Vector3(0, 0.4, 0)
				var side_s := signf(wheel.x - base.x) if absf(wheel.x - base.x) > 0.01 else 1.0
				cam.global_position = lamp + fwd * lerpf(2.2, 1.4, k) + right * lerpf(1.4, 2.0, k) * side_s * -1.0 + Vector3(0, 0.1, 0)
				cam.look_at(lamp, Vector3.UP)
				cam.fov = 40.0
			"wheel":
				var out := (wheel - base)
				out.y = 0.0
				out = out.normalized()
				if _promo_arg("--wheelwide=", "") == "":   # square on to the sidewall: straight out from the side of the car, not out at an angle towards the front
					out = right * (1.0 if (wheel - base).dot(right) >= 0.0 else -1.0)
				var wide := _promo_arg("--wheelwide=", "") != ""   # default: square on to the sidewall, close, so the tyre printing can be read
				var ang2 := lerpf(-0.5, 0.7, k) if wide else lerpf(-0.10, 0.10, k)
				var dir := (out * cos(ang2) + fwd * sin(ang2)).normalized()
				var wd := float(_promo_arg("--wheeld=", "0"))
				var want_p := wheel + dir * (wd if wd > 0.0 else (1.6 if wide else lerpf(1.35, 1.1, k))) + Vector3(0, 0.15 if wide else 0.0, 0)
				var aim_off := (-fwd * 0.45 + Vector3(0, -0.22, 0)) if wd > 0.0 else Vector3.ZERO   # a wider view: the wheel sits left of centre, with room on the right for the gravel
				if f == 0 or not _wsmooth_ok:
					_wsmooth_p = want_p
					_wsmooth_t = wheel
					_wsmooth_ok = true
				var sm := (float(_promo_arg("--wheelsm=", "0.06")) if not wide else 0.35)   # heavy smoothing: the launch shakes the wheel, the camera should not
				_wsmooth_p = _wsmooth_p.lerp(want_p, sm)
				_wsmooth_t = _wsmooth_t.lerp(wheel + aim_off, sm)
				cam.global_position = _wsmooth_p
				cam.look_at(_wsmooth_t + Vector3(0, 0.05, 0), Vector3.UP)
				cam.fov = 42.0 if wide else 36.0
			"handon":   # cockpit view, the driver's hand switches the lamps on 40% of the way through
				race.promo_cam = false
				cam.force_view = ChaseCamera.COCKPIT
				if k >= 0.25 and not lit:   # the world is already at night: the beams come on as the hand lands on the switch
					lit = true
					if not car.lights_on():
						car.toggle_headlights()
			"side":   # low, square-on side view that stays level with the car: shows the wheels working on the springs (best on an open-wheel car)
				var sp3 := base + right * 3.6 + Vector3(0, 0.55, 0) + fwd * lerpf(-0.8, 0.8, k)
				if f == 0 or not _wsmooth_ok:
					_wsmooth_p = sp3
					_wsmooth_t = base
					_wsmooth_ok = true
				_wsmooth_p = _wsmooth_p.lerp(sp3, 0.2)
				_wsmooth_t = _wsmooth_t.lerp(base, 0.2)
				cam.global_position = _wsmooth_p
				cam.look_at(_wsmooth_t + Vector3(0, 0.35, 0), Vector3.UP)
				cam.fov = 42.0
			"susp":   # one continuous dolly: hold a low side view, then glide up over the driver's shoulder to the front suspension arms and spring
				var wl: Vector3 = car.global_transform * car._wheel_base[0]
				var outv := wl - base
				outv.y = 0.0
				outv = outv.normalized()
				var side_pos := base + outv * 3.4 + Vector3(0, 0.6, 0) + fwd * 0.6
				var near_pos := wl - outv * 0.8 + Vector3(0, 0.6, 0) - fwd * 0.5
				var e3 := smoothstep(0.35, 0.95, k)
				var arc := Vector3(0, 0.5 * sin(e3 * PI), 0)
				var want3 := side_pos.lerp(near_pos, e3) + arc
				var aim3 := base.lerp(wl, e3) + Vector3(0, 0.3, 0)
				# Smooth the camera's offset from the car, not its world position: it glides but can never fall behind the moving car.
				var off_p := want3 - base
				var off_t := aim3 - base
				if f == 0 or not _wsmooth_ok:
					_wsmooth_p = off_p
					_wsmooth_t = off_t
					_wsmooth_ok = true
				_wsmooth_p = _wsmooth_p.lerp(off_p, 0.15)
				_wsmooth_t = _wsmooth_t.lerp(off_t, 0.15)
				cam.global_position = base + _wsmooth_p
				cam.look_at(base + _wsmooth_t, Vector3.UP)
				cam.fov = lerpf(42.0, 62.0, e3)
			"top":   # high above and a little behind, looking down at the car: the climb and the tight corner read from here
				if f == 0 or not _top_ok:
					_top_h = car.h
					_top_ok = true
					_wsmooth_ok = false
				_top_h = lerp_angle(_top_h, car.h, 0.03)
				var tf := Vector3(sin(_top_h), 0.0, cos(_top_h))
				var want_t := base - tf * 17.0 + Vector3(0, 21.0, 0)
				if not _wsmooth_ok:
					_wsmooth_p = want_t - base
					_wsmooth_ok = true
				_wsmooth_p = _wsmooth_p.lerp(want_t - base, 0.12)
				cam.global_position = base + _wsmooth_p
				cam.look_at(base + tf * 7.0, Vector3.UP)
				cam.fov = 55.0
			"drone":   # a drone chases the car, then drifts off its tail, tilts up and glides to the big screen in one move
				var want_d := -fwd * 13.0 + right * 2.5 + Vector3(0, 7.5, 0)
				if not _wsmooth_ok:
					_wsmooth_p = want_d
					_wsmooth_t = base + fwd * 3.0
					_wsmooth_ok = true
				_wsmooth_p = _wsmooth_p.lerp(want_d, 0.1)
				_wsmooth_t = _wsmooth_t.lerp(base + fwd * 3.0, 0.2)
				var kd := clampf(float(f) / float(maxi(frames - 1 - int(_promo_arg("--dronehold=", "0").to_float() * float(_fps)), 1)), 0.0, 1.0)   # the move finishes early when a hold on the screen is asked for
				var e_pos := smoothstep(0.34, 0.80, kd)
				var e_look := smoothstep(0.38, 0.80, kd)
				var p_now := (base + _wsmooth_p).lerp(screen_cam.origin, e_pos)
				var d0 := (_wsmooth_t - p_now).normalized()
				var d1 := (_scr_pos - p_now).normalized()
				var yaw := lerp_angle(atan2(-d0.x, -d0.z), atan2(-d1.x, -d1.z), e_look)
				var pit := lerpf(asin(d0.y), asin(d1.y), e_look)   # heading and tilt eased separately: the view sweeps up, never down through the ground
				cam.global_position = p_now
				cam.global_basis = Basis.from_euler(Vector3(pit, yaw, 0.0), EULER_ORDER_YXZ)
				cam.fov = lerpf(58.0, 34.0, e_pos)
			"cork":
				cam.global_position = anchor
				cam.look_at(base + Vector3(0, 0.7, 0) + fwd * 2.0, Vector3.UP)
				cam.fov = 44.0
			"funnel":   # bumper view under the bridge, pulling back into a high chase view round the corner, then straight overhead as the car crosses the bridge
				cam.near = 0.05
				var fs := [float(_promo_arg("--fa=", "505")), float(_promo_arg("--fb=", "548")), float(_promo_arg("--fc=", "588")), float(_promo_arg("--fd=", "628"))]
				var e1 := smoothstep(fs[0], fs[1], car.s)
				var e2 := smoothstep(fs[2], fs[3], car.s)
				if not _fun_ok or f == 0:
					_fun_h = car.h
					_fun_ok = true
					_wsmooth_ok = false
				_fun_h = lerp_angle(_fun_h, car.h, lerpf(1.0, 0.08, e1))
				var hf := Vector3(sin(_fun_h), 0.0, cos(_fun_h))
				var half_len: float = float(car._model.get("length", 4.0)) * 0.5
				var show_car := e1 > 0.3   # the bumper view shows the road only: no bodywork in the picture until the camera has left the nose
				car._body.visible = show_car
				for fw in car._wheels:
					(fw as Node3D).visible = show_car
				var p_bump: Vector3 = car.global_transform * Vector3(0, 0.5, half_len + float(_promo_arg("--bumpz=", "0.45")))
				var p_chase := base - hf * 8.0 + Vector3(0, 3.6, 0)
				var p_over := base - hf * 1.0 + Vector3(0, 34.0, 0)
				var want_f := p_bump.lerp(p_chase, e1).lerp(p_over, e2) + Vector3(0, 2.6 * sin(PI * e1), 0)   # climbs over the roof on the way back, never through the body
				if not _wsmooth_ok or f == 0:
					_wsmooth_p = want_f - base
					_wsmooth_ok = true
				_wsmooth_p = _wsmooth_p.lerp(want_f - base, lerpf(1.0, 0.22, e1))   # glides, and can never fall behind the moving car
				cam.global_position = base + _wsmooth_p
				var pit_f := lerpf(lerpf(-0.03, -0.26, e1), -1.48, e2)
				cam.global_basis = Basis.from_euler(Vector3(pit_f, _fun_h + PI, 0.0), EULER_ORDER_YXZ)
				cam.fov = lerpf(lerpf(74.0, 58.0, e1), 52.0, e2)
			"suspspring":   # the suspension dolly, then in to the front spring itself: it compresses and extends over the bumps and turns with the steering
				var wl2: Vector3 = car.global_transform * car._wheel_base[0]
				var outv2 := wl2 - base
				outv2.y = 0.0
				outv2 = outv2.normalized()
				var side2 := base + outv2 * 3.4 + Vector3(0, 0.6, 0) + fwd * 0.6
				var near2 := wl2 - outv2 * 0.8 + Vector3(0, 0.6, 0) - fwd * 0.5
				var e5 := smoothstep(0.21, 0.57, k)
				var want5 := side2.lerp(near2, e5) + Vector3(0, 0.5 * sin(e5 * PI), 0)
				var aim5 := base.lerp(wl2, e5) + Vector3(0, 0.3, 0)
				var fov5 := lerpf(42.0, 62.0, e5)
				var e6_amt := smoothstep(float(_promo_arg("--e6a=", "0.60")), float(_promo_arg("--e6b=", "0.80")), k)
				var sus = car._model.get("suspension")
				if sus != null:
					var xf: Transform3D = sus.shocks.get_instance_transform(0)
					if _promo_arg("--springlog=", "0") == "1":
						print("PROMO spring f=%d s=%.0f len=%.3f" % [f, car.s, xf.basis.y.length() * 0.6])
					var spring_c: Vector3 = sus.global_transform * (xf.origin + xf.basis.y * 0.30)
					var spo := _promo_arg("--spoff=", "0.05/0.15/1.0").split("/")
					var e6 := 1.0 if _promo_arg("--spforce=", "0") == "1" else smoothstep(float(_promo_arg("--e6a=", "0.60")), float(_promo_arg("--e6b=", "0.80")), k)
					var cam_local: Vector3 = car.global_transform.affine_inverse() * spring_c
					var spring_cam: Vector3 = car.global_transform * (cam_local + Vector3(float(spo[0]) * signf(cam_local.x), float(spo[1]), float(spo[2])))
					if f == 0 or _spr_local == Vector3.ZERO:
						_spr_local = cam_local
						_spr_h = car.h
						_lvl_y = base.y
					if _promo_arg("--level=", "1") == "1":
						# A steady frame that follows the car's position and heading only: the body, spring and wheel then visibly bounce and steer inside the picture.
						_spr_h = lerp_angle(_spr_h, car.h, 0.25)
						_lvl_y = lerpf(_lvl_y, base.y, 0.05)
						var lvl := Transform3D(Basis(Vector3.UP, _spr_h), Vector3(base.x, _lvl_y, base.z))
						spring_cam = lvl * (_spr_local + Vector3(float(spo[0]) * signf(_spr_local.x), float(spo[1]), float(spo[2])))
						spring_c = lvl * _spr_local
					want5 = want5.lerp(spring_cam, e6)
					aim5 = aim5.lerp(spring_c, e6)
					fov5 = lerpf(fov5, float(_promo_arg("--spfov=", "18")), e6)
				var off5 := want5 - base
				var offt5 := aim5 - base
				if not _wsmooth_ok or f == 0:
					_wsmooth_p = off5
					_wsmooth_t = offt5
					_wsmooth_ok = true
				cam.near = 0.05
				var sm5 := lerpf(0.15, 1.0, e6_amt * e6_amt)   # on the spring the camera rides rigidly with the car, so the spring's travel shows
				_wsmooth_p = _wsmooth_p.lerp(off5, sm5)
				_wsmooth_t = _wsmooth_t.lerp(offt5, sm5)
				cam.global_position = base + _wsmooth_p
				cam.look_at(base + _wsmooth_t, Vector3.UP)
				cam.fov = fov5
			"aero":   # follows the car up to a hairpin, then the camera settles on the rear wing as the flap tips up under braking
				cam.near = 0.05
				var flaps_a: Array = car._model.get("flaps", [])
				var wing_w: Vector3 = base + Vector3(0, 1.2, 0) - fwd * 1.8
				if not flaps_a.is_empty():
					wing_w = (flaps_a.back() as Node3D).global_position + Vector3(0, 0.08, 0)
				if f == 0:
					_aero_b = 0.0
					_aero_hold = 0
					_wsmooth_ok = false
				if _promo_arg("--alog=", "0") == "1" and f % 10 == 0:
					print("PROMO aero f=%d s=%.0f spd=%.1f brake=%.2f thr=%.2f style=%s id=%s" % [f, car.s, car.speed(), car.brake, car.throttle, str(car.stats.style), str(car.stats.get("id", "?"))])
				# The rally driver only touches the brakes gently for a hairpin, so the shot brakes hard itself: straight-line braking, then the driver takes over again for the corner.
				if f == 0:
					_aero_taken = false
				var hp_s := float(_promo_arg("--hps=", "1380"))
				if not _aero_taken and car.s >= hp_s - float(_promo_arg("--alead=", "60")):
					_aero_taken = true
					if race.drivers.has(car):
						_held_driver = race.drivers[car]
						race.drivers.erase(car)
				if _aero_taken and _held_driver != null:
					if car.speed() > float(_promo_arg("--arel=", "11")):
						car.throttle = 0.0
						car.brake = float(_promo_arg("--abr=", "0.6"))
						car.steer = 0.0
					else:
						race.drivers[car] = _held_driver
						_held_driver = null
				var braking: bool = car.brake > float(_promo_arg("--abrk=", "0.35"))
				_aero_hold = int(_promo_arg("--ahold=", "45")) if braking else maxi(_aero_hold - 1, 0)
				_aero_b = lerpf(_aero_b, 1.0 if _aero_hold > 0 else 0.0, 0.05)
				var ea := smoothstep(0.0, 1.0, _aero_b)
				var chase_a := base - fwd * 6.5 + right * 1.6 + Vector3(0, 2.1, 0)
				var wing_cam := wing_w - fwd * float(_promo_arg("--adist=", "3.2")) + right * float(_promo_arg("--aside=", "1.5")) + Vector3(0, float(_promo_arg("--ahigh=", "0.7")), 0)
				var want_a := chase_a.lerp(wing_cam, ea)
				var aim_a := (base + fwd * 3.0 + Vector3(0, 0.6, 0)).lerp(wing_w, ea)
				if not _wsmooth_ok:
					_wsmooth_p = want_a - base
					_wsmooth_t = aim_a - base
					_wsmooth_ok = true
				_wsmooth_p = _wsmooth_p.lerp(want_a - base, lerpf(0.12, 0.6, ea))   # glides, and on the wing rides with the car so the flap's motion reads
				_wsmooth_t = _wsmooth_t.lerp(aim_a - base, lerpf(0.2, 0.7, ea))
				cam.global_position = base + _wsmooth_p
				cam.look_at(base + _wsmooth_t, Vector3.UP)
				cam.fov = lerpf(52.0, float(_promo_arg("--afov=", "34")), ea)
			"screen":
				cam.global_transform = screen_cam
				cam.fov = 34.0
			"tail":
				cam.global_position = base - fwd * lerpf(3.2, 4.6, k) + right * lerpf(-1.0, 1.0, k) + Vector3(0, 0.55, 0)
				cam.look_at(base + Vector3(0, 0.6, 0) - fwd * 1.2, Vector3.UP)
				cam.fov = 45.0
			"reveal":
				# 0..0.30 cockpit hold, the hand switches the lamps on at 0.30, a cut at 0.55 to outside (the camera cannot pass
				# through the body cleanly), then a slow move round to the front three-quarter view showing the beams.
				if k < 0.55:
					race.promo_cam = false
					cam.force_view = ChaseCamera.COCKPIT
					if k >= 0.30 and not lit:
						lit = true
						car.toggle_headlights()
				else:
					race.promo_cam = true
					cam.force_view = 0
					var e2 := clampf((k - 0.55) / 0.45, 0.0, 1.0)
					e2 = e2 * e2 * (3.0 - 2.0 * e2)
					var ang3 := car.h + lerpf(PI * 0.82, PI * 0.30, e2)
					cam.global_position = base + Vector3(sin(ang3) * lerpf(8.5, 6.0, e2), lerpf(1.2, 1.5, e2), cos(ang3) * lerpf(8.5, 6.0, e2))
					cam.look_at(base + fwd * lerpf(3.0, 1.5, e2) + Vector3(0, 0.8, 0), Vector3.UP)
					cam.fov = lerpf(50.0, 42.0, e2)
		if name in ["orbit", "rise", "front", "frontclose", "reveal", "tail", "side"] and race.promo_cam:
			# A camera that ends up inside scenery is pulled in towards the car until it is clear.
			var focus := base + Vector3(0, 0.9, 0)
			for _t in 6:
				if not _blocked(cam.global_position, 3.5) and _sight_clear(cam.global_position, focus):
					break
				cam.global_position = focus + (cam.global_position - focus) * 0.7
				cam.look_at(focus, Vector3.UP)
			if _blocked(cam.global_position, 3.5):   # still inside something: a high shot behind the car instead
				cam.global_position = base - fwd * 12.0 + Vector3(0, 9.0, 0)
				cam.look_at(focus, Vector3.UP)
		await get_tree().process_frame


