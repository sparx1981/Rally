extends "res://scripts/main.gd"
## Promo capture: an AI-driven race with the HUD hidden and a scripted list of cinematic camera shots, for recording footage.
##
## Record frame-perfect video (works on any machine; faster machines just finish sooner):
##   godot --path . --rendering-driver opengl3 --resolution 1920x1080 --write-movie out.avi --fixed-fps 60 \
##         tools/promo_capture.tscn -- --shot=x --stage=102 --tod=1 --wx=2 --preset=ultra --fps=60
## Arguments (after the --): --stage=N or --rx=<circuit id>, --tod=0..3, --wx=0..2, --preset=low|medium|high|ultra, --opp=N rivals,
## --start=N metres along the stage to begin, --fps=N (must match --fixed-fps), --shots=cockpit,pass,orbit,... (see SHOTS), --scale=N
## makes each shot N times longer. --shot=x is required (it switches the game into its tool mode).
##
## Shots: a view name (cockpit, bonnet, low, close, chase, far) or one of the cinematic moves:
##   pass   trackside camera on the outside of the road; the car drives past it
##   pass2  low trackside camera on the inside, long lens
##   orbit  a slow circle round the car at medium height
##   rise   starts low behind the car and rises into a high chase
##   front  low camera ahead of the car looking back at it, backing away
## Each entry may carry a length: pass:5 means five seconds.

const SHOTS := {
	"cockpit": {"view": 4}, "bonnet": {"view": 3}, "low": {"view": 1}, "close": {"view": 5}, "chase": {"view": 0}, "far": {"view": 2},
}
const DEFAULT_LIST := "cockpit:5,pass:5,low:5,orbit:6,pass2:5,close:5,front:5,rise:6,bonnet:5,chase:5"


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
	Game.mode = Game.Mode.RACE
	Game.stage_index = int(_shot.get("stage", 102))
	var rx := _promo_arg("--rx=", "")
	if rx != "":
		for si in Catalog.stages().size():
			if str(Catalog.stages()[si].get("id", "")) == rx:
				Game.stage_index = si
	Game.time_of_day = int(_arg_float("--tod=", 1.0))
	Game.weather_override = int(_arg_float("--wx=", 0.0))
	_shot["autopilot"] = true
	await _start_race()
	_shot.erase("autopilot")
	race.skip_to_s(_arg_float("--start=", 60.0))
	race._hud_layer.visible = false   # no HUD, no touch controls
	race.promo_cam = true
	var fps := _arg_float("--fps=", 60.0)
	var scale := _arg_float("--scale=", 1.0)
	for _w in int(fps):   # a second of driving so the cars are up to speed
		await get_tree().process_frame
	for entry in _promo_arg("--shots=", DEFAULT_LIST).split(",", false):
		var parts := entry.split(":")
		var name := parts[0]
		var secs := (float(parts[1]) if parts.size() > 1 else 5.0) * scale
		print("PROMO shot %s %.1fs at s=%.0f" % [name, secs, race.player.s])
		await _shot_run(name, secs, fps)
	print("PROMO done")
	get_tree().quit()


func _shot_run(name: String, secs: float, fps: float) -> void:
	var frames := int(secs * fps)
	var cam: ChaseCamera = race.camera
	if SHOTS.has(name):
		race.promo_cam = false
		cam.force_view = int((SHOTS[name] as Dictionary)["view"])
		cam.snap()
		for _f in frames:
			await get_tree().process_frame
		return
	race.promo_cam = true
	cam.force_view = 0
	var car: Car = race.player
	var track: Track = race.stage.track
	# Fixed camera spots for the passing shots are chosen once, ahead of the car.
	var anchor := Vector3.ZERO
	if name == "pass" or name == "pass2":
		var s_ahead := car.s + maxf(car.speed(), 12.0) * secs * 0.5
		var i := track.index_at(s_ahead)
		var side := 1.0 if name == "pass" else -1.0
		var off := 9.0 if name == "pass" else 7.0
		var p: Vector2 = track.pts[i] + track.nrm[i] * side * off
		anchor = Vector3(p.x, Stage.ROAD_Y + track.road_h_i(i) + (2.2 if name == "pass" else 0.7), p.y)
	for f in frames:
		var k := float(f) / float(maxi(frames - 1, 1))
		var base := car.global_position
		var fwd := Vector3(sin(car.h), 0.0, cos(car.h))
		var right := Vector3(fwd.z, 0.0, -fwd.x)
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
		await get_tree().process_frame
