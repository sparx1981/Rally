class_name AIDriver
extends RefCounted
## Drives a Car along the stage: a look-ahead target on a racing line that cuts to the inside of
## bends, a speed target from the stage's ideal-speed profile, following and overtaking traffic.
## Rivals also drive like people: each has a fixed personality (how late they brake, how much they cut bends, their own line
## through chicanes), feeds the pedals in rather than switching them, makes the odd small mistake and reacts to pressure.
## The player's autopilot (benchmarks, attract mode) keeps the clean, repeatable driving.

var car: Car
var skill := 1.0
var profile := PackedFloat32Array()
var _offset := 0.0
var _stuck := 0.0
var _wobble_seed := 0.0
var stop_at_s := -1.0     # parc fermé: brake to a stop here
var park_lat := 0.0
var joker_lap := 0         # rallycross: the lap (1-based) this driver plans to use the Joker; 0 = decided at start
var _jk_lat := 0.0
var _jk_abort_lap := -1   # a Joker attempt that got stuck is abandoned for that lap
var _human := true        # rivals only: personality, pedal feel, mistakes and pressure
var _aggr := 0.5          # 0 = tidy and careful, 1 = late on the brakes and quick to dive for a gap
var _line := 0.27         # how far into the inside of a bend this driver cuts, as a share of the road width
var _chicane_lat := 0.0   # this driver's own line through a chicane gap (m), so a queue does not stack on one line
var _rng := RandomNumberGenerator.new()
var _thr := 0.0
var _brk := 0.0
var _pass_side := 0.0     # side chosen for the current overtake, held so the car does not weave between both
var _pass_car: Car = null # the car being overtaken: the move is held until this car is clear behind
var _held := 0.0          # seconds spent held up behind a slower car
var _mistake := ""        # "late" braking, running "wide", a "slide" or a "lift" of the throttle
var _mistake_t := 0.0
var _mistake_roll := 0.0  # seconds until the next chance of a mistake
var _press := 0.0         # 0..1: the player is right behind
var _ease := 0.0          # 0..1: nobody near behind, so this driver backs off a little
const FOLLOW_REACH := 40.0


func _init(c: Car, skill_v: float) -> void:
	car = c
	skill = skill_v
	_wobble_seed = randf() * 100.0
	_human = not c.is_player
	# The personality comes from the driver's name, so a rival drives the same way in every race; it averages out to the
	# old single setting, keeping the field's pace where it was.
	var h := absi(c.driver_name.hash())
	var brake_k := 0.7
	if _human:
		_aggr = float(h & 1023) / 1023.0
		_line = lerpf(0.22, 0.31, float((h >> 10) & 1023) / 1023.0)
		_chicane_lat = lerpf(-0.5, 0.5, float((h >> 20) & 1023) / 1023.0)
		brake_k = lerpf(0.64, 0.76, _aggr)
	_rng.seed = h ^ randi()
	_mistake_roll = _rng.randf_range(20.0, 60.0)
	var mu := Car.BASE_MU * float(c.stats["grip"]) * c.stage.grip()
	var top := c.top_speed()
	profile = c.track.speed_profile(mu * 0.8, c.profile_braking() * brake_k, c.profile_acceleration() * 0.6, top * 0.98)


func update(dt: float, others: Array, t: float) -> void:
	var tr := car.track
	var vl := car.v_long
	var look := 5.0 + absf(vl) * 0.5
	var j := tr.index_at(car.s + look)
	# Racing line: drift to the inside of the upcoming bend.
	var kav := 0.0
	for k in range(1, 6):
		kav += tr.curv[tr.index_at(car.s + look + k * 5.0)]
	kav /= 5.0
	var want := clampf(-kav * 140.0, -1.0, 1.0) * tr.width * _line
	var lane := tr.forced_lane(car.s + 6.0)
	# Traffic: the nearest car ahead in this car's path, and how close the player is behind.
	var lead: Car = null
	var gap := INF
	var behind := INF
	var ahead_any := INF
	var player_behind := INF
	for o: Car in others:
		if o == car or absf(o.y - car.y) > 3.0:
			continue
		var ds: float = o.s - car.s
		if tr.circuit:
			ds = wrapf(ds, -tr.length * 0.5, tr.length * 0.5)
		if ds > 0.0:
			ahead_any = minf(ahead_any, ds)
		if ds > 0.0 and ds < FOLLOW_REACH and absf(o.lat - car.lat) < 2.3 and ds < gap:
			gap = ds
			lead = o
		elif ds < 0.0:
			behind = minf(behind, -ds)
			if o.is_player:
				player_behind = -ds
	# Overtaking: a driver held up for a moment (bold ones sooner) picks the side with room, inside of the bend first, and
	# commits until the other car is behind. With no room, or at a chicane or ford, it queues (see the speed target).
	var lim_pass := tr.road_half_width(car.s) * 0.76
	if _pass_car != null:
		var dp := _pass_car.s - car.s
		if tr.circuit:
			dp = wrapf(dp, -tr.length * 0.5, tr.length * 0.5)
		if dp < -6.0 or dp > FOLLOW_REACH or not is_nan(lane) or absf(_pass_car.lat + _pass_side * 2.5) > lim_pass + 0.5:
			_pass_car = null
			_pass_side = 0.0
	if _pass_car == null and lead != null and is_nan(lane) and (gap < 10.0 or _held > lerpf(0.8, 0.2, _aggr)):
		var inside := -signf(kav) if absf(kav) > 0.002 else (1.0 if lead.lat < 0.0 else -1.0)
		for side: float in [inside, -inside]:
			if absf(lead.lat + side * 2.5) < lim_pass:
				_pass_side = side
				_pass_car = lead
				break
	if _pass_car != null:
		want = _pass_car.lat + _pass_side * 2.5
	want += sin(t * 0.3 + _wobble_seed) * 0.6
	if not is_nan(lane):
		want = lane + _chicane_lat
	if _mistake == "wide":
		want += signf(kav) * tr.width * 0.18   # out towards the edge of the bend
	var taking_joker := false
	var s_rel_j := 0.0
	if not tr.joker.is_empty() and not car.joker_taken and car.laps_total > 0:
		if joker_lap == 0:
			joker_lap = 1 + (car.driver_name.hash() & 0xffff) % maxi(car.laps_total, 1)
		var is_lap := (car.lap + 1 == joker_lap or car.lap + 1 >= car.laps_total) and _jk_abort_lap != car.lap
		var s_rel := wrapf(car.s - float(tr.joker.s0), -tr.length * 0.5, tr.length * 0.5)
		s_rel_j = s_rel
		if is_lap and s_rel > -90.0 and s_rel < float(tr.joker.s1) - float(tr.joker.s0):
			taking_joker = true
			var band := tr.joker_band(car.s + look)
			var lane_mid := float(tr.joker.side) * (tr.road_half_width(car.s) + float(tr.joker.w) * 0.5 + 0.5)
			if not is_nan(band.x):
				lane_mid = (band.x + band.y) * 0.5
			elif s_rel > 0.5 * (float(tr.joker.s1) - float(tr.joker.s0)):
				lane_mid = float(tr.joker.side) * tr.road_half_width(car.s + look) * 0.6   # past the merge: rejoin the road
			# Drift across gradually through the open funnel, not in one jump.
			var edge := float(tr.joker.side) * tr.road_half_width(car.s) * 0.8
			want = lerpf(lerpf(0.0, edge, smoothstep(-90.0, -40.0, s_rel)), lane_mid, smoothstep(-16.0, 6.0, s_rel))
			# Through the chicane's gap, not into its bales.
			for g in tr.joker_gaps():
				var ahead := float(g.s) - car.s
				if ahead > -5.0 and ahead < 34.0:
					want = lerpf(want, float(g.lat), smoothstep(34.0, 14.0, ahead))
			_jk_lat = want
	if stop_at_s > 0.0 and car.s > stop_at_s - 45.0:
		want = park_lat   # swing into the parking bay
		_offset = lerpf(_offset, want, clampf(dt * 1.6, 0.0, 1.0))
	else:
		if taking_joker:
			_offset = lerpf(_offset, want, clampf(dt * 3.0, 0.0, 1.0))
		else:
			var lim := tr.road_half_width(car.s) * 0.76
			_offset = lerpf(_offset, clampf(want, -lim, lim), clampf(dt * (5.0 if not is_nan(lane) else 1.5), 0.0, 1.0))
	var target := tr.pts[j] + tr.nrm[j] * _offset
	var d := (target - car.pos).normalized()
	var f := car.fwd()
	var ang := atan2(f.x * d.y - f.y * d.x, f.dot(d))
	var steer_v := ang * 2.4
	if _mistake == "slide":
		steer_v += sin(_mistake_t * 14.0) * 0.18   # catching a slide
	car.steer = clampf(steer_v, -1.0, 1.0)
	# Speed target.
	var vt: float = profile[tr.index_at(car.s + 3.0)] * skill * (0.99 if taking_joker else 1.0)
	if taking_joker and not is_nan(tr.joker_band(car.s).x) and absf(car.lat) > tr.road_half_width(car.s):
		# The lane is longer and looser: spread the circuit's Joker time delta evenly over its length.
		var lane_len := maxf(float(tr.joker.s1) - float(tr.joker.s0), 40.0)
		vt = 1.0 / (1.0 / maxf(vt, 4.0) + float(tr.rx_info.get("pace", 0.0)) / lane_len)
		var lane_cap := float(tr.joker.get("cap", 0.0))
		if lane_cap > 0.0:
			vt = minf(vt, lane_cap)
	if taking_joker and s_rel_j > -40.0:
		# An inside lane through a bend has a much tighter radius than the centre line the speed profile was made
		# for, so slow for it (never below 55 % of the profile speed).
		var kj := float(tr.curv[tr.index_at(car.s + 8.0)])
		var lane_lat := clampf(_jk_lat, -30.0, 30.0)
		var inside := maxf(0.0, -signf(kj) * signf(lane_lat))   # curvature is negative for left turns
		vt *= sqrt(clampf(1.0 - inside * absf(kj) * absf(lane_lat), 0.3, 1.0))
	if taking_joker:
		for g in tr.joker_gaps():
			var ahead_g := float(g.s) - car.s
			if ahead_g > -4.0 and ahead_g < 26.0:
				vt = minf(vt, 17.0)   # slow enough to thread the gap
	if tr.rx and car.lap < 5:
		var patch_now := tr.patch_at(car.s + 3.0, car.lat)
		if patch_now.get('rx', false) and patch_now['kind'] != 'tarmac':
			vt *= lerpf(1.0, 0.92, maxf(0.0, 1.0 - 0.18 * float(car.lap)))   # still watered
	if stop_at_s > 0.0:
		vt = minf(vt, sqrt(maxf(0.0, 2.0 * 5.0 * (stop_at_s - car.s))))
	# Following: keep a gap that grows with speed and match the car ahead when it slows (a ford's drag, a chicane), so a
	# queue forms instead of a pile-up. Once this car has moved out beside the other one, the car ahead no longer counts.
	if lead != null:
		var keep := 5.0 + 0.24 * maxf(vl, 0.0) * (1.15 - 0.3 * _aggr)
		var v_follow := maxf(lead.v_long + (gap - keep) * 0.9, 0.0)
		_held = _held + dt if v_follow < vt - 0.3 else maxf(_held - dt, 0.0)   # the car ahead is what sets this car's pace
		vt = minf(vt, v_follow)
	else:
		_held = 0.0
		if _pass_car != null:
			vt *= 1.04   # alongside: push a little harder to complete the move
	if _human:
		_press = move_toward(_press, 1.0 if player_behind < 25.0 else 0.0, dt * 0.5)
		# A clear lead (a car in sight behind but well back, nobody close ahead) is managed, not extended. A rival running
		# alone on a staggered start sees nobody either side and keeps pushing.
		var managing := behind > 150.0 and behind < 400.0 and ahead_any > 150.0 and stop_at_s < 0.0
		_ease = move_toward(_ease, 1.0 if managing else 0.0, dt * 0.2)
		# The 1 % makes up the time a rival now gives away by queuing and passing cleanly instead of shoving through, so the
		# field stays as quick against the player as before.
		vt *= 1.01 + 0.015 * _press - 0.006 * _ease
		_update_mistake(dt, vt - vl, lane, taking_joker)
	var dv := vt - vl
	var thr := 0.0
	var brk := 0.0
	if dv > 0.0:
		thr = clampf(dv * 0.5 + 0.35, 0.0, 1.0)
	else:
		brk = clampf(-dv * 0.22, 0.0, 1.0)
	if _mistake == "late":
		brk *= 0.55
	elif _mistake == "lift":
		thr = minf(thr, 0.45)
	if _human:
		# Feet, not switches: the pedals are squeezed in and eased off over a fraction of a second.
		_thr = move_toward(_thr, thr, dt * (4.0 if thr > _thr else 7.0))
		_brk = move_toward(_brk, brk, dt * (7.0 if brk > _brk else 5.0))
		thr = _thr
		brk = _brk
	car.throttle = thr
	car.brake = brk
	car.handbrake = 1.0 if (absf(ang) > 0.9 and vl > 8.0) else 0.0
	# Recover if stuck.
	if not car.frozen and absf(vl) < 1.0 and not car.airborne and stop_at_s < 0.0:
		_stuck += dt
		if _stuck > 1.2 and taking_joker:
			_jk_abort_lap = car.lap
		if _stuck > 2.5:
			car.reset_to_track()
			_stuck = 0.0
	else:
		_stuck = 0.0
	if absf(car.lat) > maxf(tr.width * 2.0 + 20.0, absf(park_lat) + 4.0):
		car.reset_to_track()


## Now and then a rival gets something slightly wrong: braking late, running wide, catching a slide or lifting. Bold drivers and
## drivers with the player on their bumper slip up more often. Never at a chicane, ford, jump or Joker, where it would mean a crash.
func _update_mistake(dt: float, dv: float, lane: float, joker: bool) -> void:
	if _mistake != "":
		_mistake_t -= dt
		if _mistake_t <= 0.0:
			_mistake = ""
		return
	_mistake_roll -= dt * (1.0 + _press)
	if _mistake_roll > 0.0 or joker or not is_nan(lane) or car.airborne or car.in_water or stop_at_s > 0.0:
		return
	var tr := car.track
	for kind: String in ["splash", "jump", "chicane"]:
		if not tr.feature_at(car.s + 30.0, kind, 30.0).is_empty():
			return
	var braking := dv < -3.0 and car.v_long > 14.0
	if not braking and car.v_long < 18.0:
		return
	if _rng.randf() > 0.35 + 0.4 * _aggr:
		_mistake_roll = _rng.randf_range(4.0, 10.0)   # got it right this time; another chance a few corners on
		return
	if braking:
		_mistake = "late" if _rng.randf() < 0.5 else "wide"
	else:
		_mistake = "slide" if _rng.randf() < 0.5 else "lift"
	_mistake_t = _rng.randf_range(0.4, 0.7) if _mistake != "lift" else _rng.randf_range(0.6, 1.2)
	_mistake_roll = _rng.randf_range(45.0, 100.0)
