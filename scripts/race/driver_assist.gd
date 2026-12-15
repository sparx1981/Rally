class_name DriverAssist
extends RefCounted
## Driving aids that read the road ahead: automatic braking and the corner-speed colours of Track Assist.
## Both use the same picture of the road: how fast each point can be taken, and how fast the car may still be going
## there if it is to brake in time for the corners beyond.

const SAFE_GRIP := 0.88      # share of the tyres' grip a corner speed counts on, so the aid leaves a margin
const SAFE_BRAKE := 0.72     # share of the car's best braking a planned stop counts on

var track: Track
var caps := PackedFloat32Array()     # speed each sample can be taken at on its own
var plan := PackedFloat32Array()     # that, limited by what the car can brake down to in time
var brake_decel := 20.0
var _corner_floor := {}              # corner -> slowest sample speed inside it


func setup(t: Track, mu: float, braking: float, accel: float, v_top: float) -> void:
	track = t
	brake_decel = braking * SAFE_BRAKE
	caps = t.limit_profile(mu * SAFE_GRIP, v_top)
	# What the car may still be doing at each point if it is to brake down in time for everything beyond it (no acceleration
	# limit: a car already at speed is not held back by how fast it could have got there). A circuit wraps round.
	plan = caps.duplicate()
	var n := plan.size()
	for pass_i in (2 if t.circuit else 1):
		for i in range(n - 2, -1, -1):
			plan[i] = minf(plan[i], sqrt(plan[i + 1] * plan[i + 1] + 2.0 * brake_decel * Track.STEP))
		if t.circuit:
			plan[n - 1] = minf(plan[n - 1], sqrt(plan[0] * plan[0] + 2.0 * brake_decel * Track.STEP))
	_corner_floor.clear()
	for c: Dictionary in t.corners:
		var lowest := 999.0
		for i in range(t.index_at(float(c["s0"])), t.index_at(float(c["s1"])) + 1):
			lowest = minf(lowest, caps[i])
		_corner_floor[int(float(c["s0"]) * 10.0)] = lowest


func ready() -> bool:
	return track != null and not plan.is_empty()


## Automatic braking. Returns Vector2(brake 0..1, throttle share kept 0..1) for the car's speed and station.
## level 1 (Helpful) only trims clear overspeed with a light touch, so the driver still has to brake and choose a line;
## level 2 (Full) holds the car to the planned speed.
func brake_for(level: int, speed: float, s: float) -> Vector2:
	if level <= 0 or not ready() or speed < 9.0:
		return Vector2(0.0, 1.0)
	var i := track.index_at(s)
	# Look a moment ahead: the car covers ground while the brakes bite.
	var ahead := track.index_at(s + speed * 0.35)
	var allowed := minf(plan[i], plan[ahead])
	if level == 1:
		var over := speed / maxf(allowed, 1.0) - 1.18
		return Vector2(clampf(over / 0.3, 0.0, 1.0) * 0.4, 1.0)
	var over_full := speed / maxf(allowed, 1.0) - 1.0
	var brake := clampf(over_full / 0.1, 0.0, 1.0)
	var keep := 1.0 - clampf((over_full + 0.06) / 0.08, 0.0, 1.0)   # lift off a little before the brakes come on
	return Vector2(brake, keep)


## How a corner looks at the speed the car is doing now: 0 green (easily made), 1 yellow (about right), 2 red (too fast).
## `distance` is how far ahead its entry is.
func corner_state(corner: Dictionary, speed: float, distance: float) -> int:
	var floor_speed: float = _corner_floor.get(int(float(corner["s0"]) * 10.0), 20.0)
	var can_carry := sqrt(floor_speed * floor_speed + 2.0 * brake_decel * maxf(distance, 0.0))
	var ratio := speed / maxf(can_carry, 1.0)
	if ratio > 1.0:
		return 2
	if ratio > 0.8:
		return 1
	return 0
