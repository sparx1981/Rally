class_name DriverAssist
extends RefCounted
## Driving aids that read the road ahead: automatic braking and the corner-speed colours of Track Assist.
## Both use the same picture of the road: how fast each point can be taken, and how fast the car may still be going
## there if it is to brake in time for the corners beyond.

const SAFE_GRIP := 0.88      # share of the tyres' grip a corner speed counts on, so the aid leaves a margin
const SAFE_BRAKE := 0.72     # share of the car's best braking a planned stop counts on
const OPT_GRIP := 0.95       # the best the car can do on a good lap (the same figures the Gold time is worked out from)
const OPT_BRAKE := 0.85
const LINE_MARGIN := 1.5     # the line keeps this far from the road's edges

var track: Track
var caps := PackedFloat32Array()     # speed each sample can be taken at on its own
var plan := PackedFloat32Array()     # that, limited by what the car can brake down to in time
var brake_decel := 20.0
var top_speed := 80.0
var line := PackedFloat32Array()      # the racing line: sideways offset from the road's centre at each sample
var optimum := PackedFloat32Array()   # the best speed the car can be doing at each point of that line (what Track Assist colours show)


func setup(t: Track, mu: float, braking: float, accel: float, v_top: float) -> void:
	track = t
	top_speed = v_top
	brake_decel = braking * SAFE_BRAKE
	_build_line(t)
	_build_optimum(t, mu, braking, v_top)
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


## Out-in-out racing line from the road's own curvature: a narrow blur of the bend puts the car on the inside at the apex,
## a wide blur (which sees the bend coming and lingers after it) takes it to the outside on entry and exit.
func _build_line(t: Track) -> void:
	var n := t.pts.size()
	var step := maxf(t.length / float(maxi(n - 1, 1)), 0.5)
	var narrow := _blur(t.curv, 15.0 / step, t.circuit)
	var wide := _blur(t.curv, 46.0 / step, t.circuit)
	var mask := PackedFloat32Array()   # 1 where the road forces the centre (gates)
	mask.resize(n)
	for i in n:
		mask[i] = 0.0 if is_nan(t.forced_lane(float(i) * step)) else 1.0
	mask = _blur(mask, 7.0 / step, t.circuit)
	line.resize(n)
	for i in n:
		var d := narrow[i] - 0.75 * wide[i]
		var room := maxf(t.road_half_width(float(i) * step) - LINE_MARGIN, 0.0)
		line[i] = -tanh(d * 55.0) * room * (1.0 - clampf(mask[i] * 1.6, 0.0, 1.0))
	line = _blur(line, 6.0 / step, t.circuit)


## Gaussian blur over `sigma` samples; a circuit wraps (its last sample is its first).
func _blur(src: PackedFloat32Array, sigma: float, wrap: bool) -> PackedFloat32Array:
	var n := src.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var r := maxi(int(ceil(sigma * 2.5)), 1)
	var w := PackedFloat32Array()
	w.resize(r + 1)
	var total := 0.0
	for k in r + 1:
		w[k] = exp(-0.5 * pow(float(k) / maxf(sigma, 0.01), 2.0))
		total += w[k] * (1.0 if k == 0 else 2.0)
	var period := n - 1
	for i in n:
		var acc := w[0] * src[i]
		for k in range(1, r + 1):
			var a := i - k
			var b := i + k
			if wrap and period > 0:
				a = posmod(a, period)
				b = posmod(b, period)
			else:
				a = maxi(a, 0)
				b = mini(b, n - 1)
			acc += w[k] * (src[a] + src[b])
		out[i] = acc / total
	return out


## What the best speed is on the racing line itself: its own (gentler) curvature, then the usual braking limit.
func _build_optimum(t: Track, mu: float, braking: float, v_top: float) -> void:
	var n := t.pts.size()
	var q := PackedVector2Array()
	q.resize(n)
	for i in n:
		q[i] = t.pts[i] + t.nrm[i] * line[i]
	var kc := PackedFloat32Array()
	kc.resize(n)
	for i in n:
		var i0 := maxi(i - 2, 0)
		var i1 := mini(i + 2, n - 1)
		if i1 == i0:
			continue
		var h0 := atan2(q[mini(i0 + 1, n - 1)].x - q[i0].x, q[mini(i0 + 1, n - 1)].y - q[i0].y)
		var h1 := atan2(q[mini(i1, n - 1)].x - q[maxi(i1 - 1, 0)].x, q[mini(i1, n - 1)].y - q[maxi(i1 - 1, 0)].y)
		kc[i] = absf(wrapf(h1 - h0, -PI, PI)) / maxf(t.dist[i1] - t.dist[i0], 0.1)
	var ka := PackedFloat32Array()
	ka.resize(n)
	for i in n:
		var m := 0.0
		for j in range(maxi(i - 3, 0), mini(i + 4, n)):
			m = maxf(m, kc[j])
		# The line can't make a corner gentler than about four fifths of what the road itself asks.
		ka[i] = maxf(m, t.curv_abs[i] * 0.8)
	optimum = t.limit_profile(mu * OPT_GRIP, v_top, ka)
	var decel := braking * OPT_BRAKE
	for pass_i in (2 if t.circuit else 1):
		for i in range(n - 2, -1, -1):
			optimum[i] = minf(optimum[i], sqrt(optimum[i + 1] * optimum[i + 1] + 2.0 * decel * Track.STEP))
		if t.circuit:
			optimum[n - 1] = minf(optimum[n - 1], sqrt(optimum[0] * optimum[0] + 2.0 * decel * Track.STEP))


## Sideways offset of the racing line at distance s.
func line_at(s: float) -> float:
	if line.is_empty():
		return 0.0
	var f := track._sample_at(s)
	var i := int(f)
	return lerpf(line[i], line[mini(i + 1, line.size() - 1)], f - i)


func ready() -> bool:
	return track != null and not plan.is_empty() and not optimum.is_empty()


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


## How the road at `station` looks at the speed the car is doing now: 0 green (easily made), 1 yellow (about right),
## 2 red (too fast, slow more), judged against the best speed this car can carry there. Straights the car can take flat out are always green.
func point_state(speed: float, station: float) -> int:
	var allowed := optimum[track.index_at(station)]
	if allowed >= top_speed * 0.97:
		return 0
	var ratio := speed / maxf(allowed, 1.0)
	if ratio > 1.05:
		return 2
	if ratio > 0.92:
		return 1
	return 0
