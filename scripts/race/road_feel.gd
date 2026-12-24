class_name RoadFeel
extends RefCounted
## What the road feels like through the controller: every surface has its own weight, buzz and rhythm, and slides, kerbs and water come
## on top. The rhythm goes by the distance driven, so it quickens with speed as real ruts and stones do.

## Heavy motor, light motor, metres between one bump and the next, and how uneven it is (0 a steady hum, 1 comes and goes).
const SURFACES := {
	"tarmac": Vector4(0.02, 0.05, 2.0, 0.3), "road": Vector4(0.23, 0.30, 0.9, 0.6), "cobble": Vector4(0.35, 0.42, 0.34, 0.8),
	"wet": Vector4(0.19, 0.15, 1.5, 0.5), "snow": Vector4(0.17, 0.05, 2.6, 0.5), "ice": Vector4(0.02, 0.03, 3.4, 0.4),
	"gravel": Vector4(0.29, 0.40, 0.8, 0.7), "fine_gravel": Vector4(0.16, 0.34, 0.55, 0.5), "coarse_gravel": Vector4(0.49, 0.46, 1.0, 0.8),
	"chalk": Vector4(0.17, 0.22, 0.8, 0.5), "granite": Vector4(0.22, 0.32, 0.6, 0.6), "industrial": Vector4(0.14, 0.20, 1.2, 0.5),
	"mud": Vector4(0.64, 0.10, 2.3, 0.7), "clay": Vector4(0.45, 0.10, 1.9, 0.5), "forest_dirt": Vector4(0.43, 0.18, 1.6, 0.6),
	"sand": Vector4(0.41, 0.08, 2.7, 0.4), "deep snow": Vector4(0.52, 0.05, 2.9, 0.5), "verge": Vector4(0.55, 0.26, 1.2, 0.8),
	"ford": Vector4(0.72, 0.30, 1.3, 0.6),
}
const LOOSE := ["mud", "deep snow", "ice", "sand", "clay", "forest_dirt", "snow", "ford"]

var heavy := 0.0
var light := 0.0
var _gone := 0.0       # metres driven


func update(car: Car, stage: Stage, dt: float) -> void:
	heavy = 0.0
	light = 0.0
	var speed := car.speed()
	_gone = fmod(_gone + speed * dt, 1000.0)
	if car.airborne:
		return
	var pace := clampf(speed / 27.0, 0.0, 1.0)
	var road := "road"
	match stage.kind():
		"rain": road = "wet"
		"snow": road = "snow"
	if stage.track.rx:
		road = "tarmac"
	elif stage.def.loc_id == "harbour":
		road = "cobble"
	var soft := 0.0
	var held := 0.0
	for i in car.wheel_surface.size():
		var load := float(car.wheel_load[i])
		var under := car.wheel_surface[i]
		if under == "road":
			under = road
		var feel: Vector4 = SURFACES.get(under, SURFACES["road"])
		var beat := TAU * _gone / feel.z + i * 1.7
		var bump := 1.0 - feel.w * (0.5 + 0.5 * sin(beat) * cos(beat * 0.37 + i))
		heavy += feel.x * bump * load
		light += feel.y * bump * load
		soft += load if under in LOOSE else 0.0
		held += load
	if held > 0.001:
		heavy *= pace / held
		light *= pace / held
		soft /= held
	if stage.road_parts.on_kerb(car):
		var ridge := 0.55 + 0.45 * sin(TAU * _gone / 0.5)
		heavy = maxf(heavy, 0.55 * ridge * pace)
		light = maxf(light, 0.85 * ridge * pace)
	# Sliding: tyres chatter on hard ground and plough through soft ground. The handbrake drags.
	var slide := clampf((car.slip - 0.08) * 1.7, 0.0, 0.8) * minf(pace * 2.0, 1.0)
	if car.handbrake > 0.0 and speed > 5.0:
		slide = maxf(slide, 0.35)
	var chatter := 0.65 + 0.35 * sin(TAU * _gone / 0.8)
	light = maxf(light, slide * chatter * (1.0 - 0.6 * soft))
	heavy = maxf(heavy, slide * (0.25 + 0.45 * soft))
