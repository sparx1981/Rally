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
##                 !jump (move the cars to just before the next jump)   !tod=0..3 (change the time of day on the spot)
##                 !stage=INDEX/TOD/WX/START (load another stage; TOD, WX and START optional)
## Example: --shots=cockpit:2,!lights=off,reveal:6,pass:4,!slow=0.3,!hit,pass2:3,!slow=1

const VIEWS := {"cockpit": 4, "bonnet": 3, "low": 1, "close": 5, "chase": 0, "far": 2}
const DEFAULT_LIST := "glide:5,pass:5,low:5,orbit:6,pass2:5,close:5,front:5,rise:6,bonnet:5,chase:5"
var _fps := 60.0


func _promo_arg(prefix: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _run_shot() -> void:
	Settings.apply_preset(_promo_arg("--preset=", "ultra"))
	Settings.set_value("opponents", int(_arg_float("--opp=", 3.0)))
	Settings.set_value("show_fps", false)
	Settings.set_value("time_moves", false)
	_fps = _arg_float("--fps=", 60.0)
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
		await _shot_run(parts[0], secs)
	print("PROMO done")
	Engine.time_scale = 1.0
	get_tree().quit()


## Load a stage and start the AI race with no HUD, the cars up to speed.
func _load(stage_i: int, tod: int, wx: int, start: float) -> void:
	if race != null:
		_clear_race()
		await get_tree().process_frame
	Game.mode = Game.Mode.RACE
	Game.stage_index = stage_i
	Game.time_of_day = tod
	Game.weather_override = wx
	_shot["autopilot"] = true
	await _start_race()
	_shot.erase("autopilot")
	race.skip_to_s(start)
	race._hud_layer.visible = false   # no HUD, no touch controls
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
			if val == "toggle" or car.lights_on() != want:
				car.toggle_headlights()
		"slow":
			Engine.time_scale = clampf(float(val), 0.05, 4.0)
		"hit":
			var side := 1.0 if int(car.s) % 2 == 0 else -1.0
			car.vel += race.stage.track.nrm[car.track_i] * side * 22.0
			car.add_damage(car.pos + car.right_axis() * car.half_wid * side, 16.0)
		"jump":
			for f: Dictionary in race.stage.track.features:
				if str(f["type"]) == "jump" and float(f["s0"]) > car.s + 30.0 and float(f["s0"]) < race.stage.track.length - 150.0:
					race.skip_to_s(float(f["s0"]) - 75.0)
					break
			race._hud_layer.visible = false
		"tod":
			Game.time_of_day = int(val)
			await _load(Game.stage_index, int(val), Game.weather_override, race.player.s)
		"stage":
			var p := val.split("/")
			await _load(int(p[0]), int(p[1]) if p.size() > 1 else Game.time_of_day, int(p[2]) if p.size() > 2 else Game.weather_override, float(p[3]) if p.size() > 3 else 60.0)
	await get_tree().process_frame


func _shot_run(name: String, secs: float) -> void:
	var frames := int(secs * _fps)
	var cam: ChaseCamera = race.camera
	if VIEWS.has(name):
		race.promo_cam = false
		cam.force_view = int(VIEWS[name])
		cam.snap()
		for _f in frames:
			await get_tree().process_frame
		return
	race.promo_cam = true
	cam.force_view = 0
	var car: Car = race.player
	var track: Track = race.stage.track
	var anchor := Vector3.ZERO   # fixed camera spot for the passing shots, ahead of the car
	if name == "pass" or name == "pass2":
		var s_ahead := car.s + maxf(car.speed(), 12.0) * secs * 0.5
		var i := track.index_at(s_ahead)
		var side := 1.0 if name == "pass" else -1.0
		var off := 9.0 if name == "pass" else 7.0
		var p: Vector2 = track.pts[i] + track.nrm[i] * side * off
		anchor = Vector3(p.x, Stage.ROAD_Y + track.road_h_i(i) + (2.2 if name == "pass" else 0.7), p.y)
	var lit := false
	for f in frames:
		var k := float(f) / float(maxi(frames - 1, 1))
		var base := car.global_position
		var fwd := Vector3(sin(car.h), 0.0, cos(car.h))
		var right := Vector3(fwd.z, 0.0, -fwd.x)
		var wheel: Vector3 = car.global_transform * car._wheel_base[0]
		match name:
			"pass", "pass2":
				cam.global_position = anchor
				cam.look_at(base + Vector3(0, 0.8, 0) + fwd * 1.5, Vector3.UP)
				cam.fov = 46.0 if name == "pass" else 28.0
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
			"glide":
				# Beside the road, a little ahead of the car, moving along with it and looking up the road.
				cam.global_position = base + fwd * 15.0 + right * 6.5 + Vector3(0, 1.7 + 0.5 * k, 0)
				cam.look_at(base + fwd * 32.0 + Vector3(0, 1.4, 0), Vector3.UP)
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
				var ang2 := lerpf(-0.5, 0.7, k)
				var dir := (out * cos(ang2) + fwd * sin(ang2)).normalized()
				cam.global_position = wheel + dir * 1.6 + Vector3(0, 0.15, 0)
				cam.look_at(wheel + Vector3(0, 0.05, 0), Vector3.UP)
				cam.fov = 42.0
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
		await get_tree().process_frame


