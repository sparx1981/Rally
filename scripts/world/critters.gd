class_name Critters
extends Node3D
## Rare roadside surprises: a paper tumbleweed rolls across the road on sand stages (mostly alone, once in a while a
## small group), and a paper snowman pops up on the road on snow stages. One or two events per race, a handful of
## cheap nodes each, nothing is built until an event fires. The car can knock either one flat/away.

const WEED_R := 0.5
var _race: Node
var _track: Track
var _mat: Material
var _mode := ""                 # "weed" | "snow"
var _events: Array = []         # distances (unwrapped) at which the next event fires
var _group_flags: Array = []
var _progress := 0.0
var _prev_s := NAN
var _items: Array = []
var _weed_mesh: ArrayMesh
var _snow_mesh: ArrayMesh
var _rng := RandomNumberGenerator.new()
var _dev := false
var _dev_done := false
var _dev_t := 0.0
var _dev_cam: Camera3D


static func mode_for(def: Dictionary) -> String:
	if str(def.get("loc_id", "")).begins_with("rx_") or def.get("loc_id", "") == "arena":
		return ""
	var kinds: Dictionary = def.get("kinds", {})
	if kinds.has("cactus") or kinds.has("mesa"):
		return "weed"
	if str(def.get("weather", "")).begins_with("snow") or str(def.get("loc_id", "")) in ["alpine", "lakes", "taiga"]:
		return "snow"
	return ""


func setup(race: Node, mat: Material) -> void:
	_race = race
	_mat = mat
	_track = race.stage.track
	_mode = mode_for(race.stage.def)
	race.add_child(self)
	if _mode == "":
		set_process(false)
		return
	_rng.seed = int(race.stage.def.get("seed", 1)) * 7 + int(Time.get_ticks_msec() % 1000)
	var total := _track.length * (maxi(int(race._laps), 1) if _track.circuit else 1)
	var n := 1 + _rng.randi() % 2
	for i in n:
		_events.append(total * (0.15 + 0.75 * (float(i) + _rng.randf()) / float(n)))
	_events.sort()
	if _mode == "weed":
		var g := _rng.randi() % _events.size()     # at most one event is a small group
		for i in _events.size():
			_group_flags.append(i == g)
		_weed_mesh = _build_weed()
	else:
		_snow_mesh = _build_snowman()
	while _group_flags.size() < _events.size():
		_group_flags.append(false)
	if OS.get_cmdline_user_args().has("--critters"):       # dev preview: fire one event straight away
		_dev = true
		_events = []


func _process(dt: float) -> void:
	var pl: Car = _race.player
	if pl == null or (_race.state != Race.State.RACING and not _dev):
		return
	if _dev and not _dev_done:
		_dev_t += dt
	if _dev and not _dev_done and _dev_t > 0.5:
		_dev_done = true
		_spawn(pl, true, 62.0)
		_dev_cam = Camera3D.new()
		add_child(_dev_cam)
		_dev_cam.fov = 45.0
		_dev_cam.current = true
	if is_nan(_prev_s):
		_prev_s = pl.s
	var adv := fposmod(pl.s - _prev_s, _track.length) if _track.circuit else pl.s - _prev_s
	if adv < 40.0 and adv > -40.0:
		_progress += adv
	_prev_s = pl.s
	if not _events.is_empty() and _progress >= float(_events[0]) - 90.0:
		_events.remove_at(0)
		var grp := _group_flags.pop_front() as bool
		_spawn(pl, grp)
	if _dev and _dev_cam != null and not _items.is_empty():
		var tn: Node3D = _items[0].node
		var fr0 := _frame_at(float(_items[0].get("s", pl.s)) if _mode == "weed" else pl.s + 60.0)
		var off := Vector3(fr0.n.x, 0.0, fr0.n.y) * -4.0 + Vector3(fr0.t.x, 0.0, fr0.t.y) * -9.0 + Vector3(0, 2.2, 0)
		_dev_cam.global_position = tn.global_position + off
		_dev_cam.look_at(tn.global_position + Vector3(0, 0.9, 0))
	for it: Dictionary in _items.duplicate():
		if _mode == "weed":
			_step_weed(it, dt, pl)
		else:
			_step_snow(it, dt, pl)


func _frame_at(s: float) -> Dictionary:
	var st := _track.route_station(s)
	var i := _track.index_at(st)
	return {"p": _track.point_at(st), "t": _track.tang[i], "n": _track.nrm[i], "i": i, "half": _track.road_half_width(st)}


func _ground(fr: Dictionary, lat: float) -> float:
	var p: Vector2 = fr.p + fr.n * lat
	if absf(lat) <= float(fr.half) + 0.8:
		return _track.road_h_i(int(fr.i))
	return _track.terrain.height(p)


func _spawn(pl: Car, group: bool, near := 0.0) -> void:
	var ahead := near if near > 0.0 else maxf(70.0, pl.speed() * 2.8)
	var fr := _frame_at(pl.s + ahead)
	if _mode == "weed":
		var side := 1.0 if _rng.randf() > 0.5 else -1.0
		var count := (2 + _rng.randi() % 3) if group else 1
		for k in count:
			var node := MeshInstance3D.new()
			node.mesh = _weed_mesh
			node.material_override = _mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sc := _rng.randf_range(0.8, 1.3)
			node.scale = Vector3.ONE * sc
			add_child(node)
			var sk := pl.s + ahead + float(k) * _rng.randf_range(4.0, 7.0)
			var f2 := _frame_at(sk)
			var start := side * (float(f2.half) + 3.0 + float(k) * 0.8)
			_items.append({"node": node, "s": sk, "lat": start, "dir": -side, "spd": _rng.randf_range(4.5, 7.0) * (1.0 if k == 0 else _rng.randf_range(0.8, 1.2)) * (0.12 if _dev else 1.0),
				"R": WEED_R * sc, "roll": _rng.randf() * TAU, "t": 0.0, "hit": false, "vel": Vector3.ZERO, "hop": _rng.randf() * TAU,
				"life": 0.0, "drift": _rng.randf_range(0.5, 2.0), "delay": float(k) * 0.35})
			node.visible = false
	else:
		var node := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _snow_mesh
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		add_child(node)
		var lat := _rng.randf_range(-0.45, 0.45) * float(fr.half)
		var t: Vector2 = fr.t
		node.position = Vector3(fr.p.x + fr.n.x * lat, _ground(fr, lat), fr.p.y + fr.n.y * lat)
		node.rotation.y = atan2(t.x, t.y) + PI       # face the oncoming car
		var spring := FlapSpring.new(0.9, 0.0)
		spring.reset(0.0)
		_items.append({"node": node, "mi": mi, "spring": spring, "pos": Vector2(node.position.x, node.position.z), "y": node.position.y,
			"up": false, "hit": false, "t": 0.0, "tip": 0.0, "side": 1.0 if _rng.randf() > 0.5 else -1.0, "fwd": t})
		mi.rotation = Vector3(-deg_to_rad(88.0), 0, 0)
		mi.scale = Vector3.ONE * 0.6


func _remove(it: Dictionary) -> void:
	_items.erase(it)
	(it.node as Node).queue_free()


func _step_weed(it: Dictionary, dt: float, pl: Car) -> void:
	var node: MeshInstance3D = it.node
	if float(it.delay) > 0.0:
		it.delay = float(it.delay) - dt
		return
	node.visible = true
	var fr := _frame_at(float(it.s))
	var R: float = it.R
	if it.hit:
		it.life = float(it.life) + dt
		var v: Vector3 = it.vel
		v.y -= 14.0 * dt
		it.vel = v
		node.position += v * dt
		var gy := _ground(fr, float(it.lat))
		if node.position.y < gy + R * 0.6 and v.y < 0.0:
			v.y = -v.y * 0.45
			v *= Vector3(0.8, 1.0, 0.8)
			it.vel = v
			node.position.y = gy + R * 0.6
		node.rotate_x(dt * 9.0)
		node.rotate_z(dt * 6.0)
		node.scale = Vector3.ONE * maxf(0.0, 1.0 - maxf(float(it.life) - 1.6, 0.0) / 0.8) * (R / WEED_R)
		if float(it.life) > 2.5:
			_remove(it)
		return
	it.t = float(it.t) + dt
	it.lat = float(it.lat) + float(it.dir) * float(it.spd) * dt
	it.s = float(it.s) + float(it.drift) * dt
	it.hop = float(it.hop) + dt * 6.0
	it.roll = float(it.roll) + float(it.dir) * float(it.spd) * dt / R
	var lat: float = it.lat
	var hop := absf(sin(float(it.hop))) * 0.22
	var p: Vector2 = fr.p + fr.n * lat
	node.position = Vector3(p.x, _ground(fr, lat) + R * 0.9 + hop, p.y)
	var axis := Vector3(fr.t.x, 0.0, fr.t.y)
	node.basis = Basis(axis, float(it.roll)) * Basis.from_scale(node.scale)
	# gone once it is across the verge, or well behind the car
	if (float(it.dir) > 0.0 and lat > float(fr.half) + 6.0) or (float(it.dir) < 0.0 and lat < -float(fr.half) - 6.0) or float(it.t) > 12.0:
		_remove(it)
		return
	if pl != null and not pl.airborne:
		var d := Vector2(node.position.x, node.position.z) - pl.pos
		if absf(d.dot(pl.right_axis())) < pl.half_wid + R and absf(d.dot(pl.fwd())) < pl.half_len + R:
			it.hit = true
			var dirv := pl.vel.normalized() if pl.vel.length() > 0.5 else pl.fwd()
			var spd := clampf(pl.vel.length() * 0.6, 3.0, 12.0)
			it.vel = Vector3(dirv.x * spd + _rng.randf_range(-1.5, 1.5), _rng.randf_range(3.5, 6.0), dirv.y * spd + _rng.randf_range(-1.5, 1.5))
			Sfx.hit("cone", 0.25)


func _step_snow(it: Dictionary, dt: float, pl: Car) -> void:
	var node: Node3D = it.node
	var mi: MeshInstance3D = it.mi
	var spring: FlapSpring = it.spring
	var pos: Vector2 = it.pos
	var d := (pl.pos - pos).length() if pl else 999.0
	if not it.up and not it.hit and d < 48.0:
		it.up = true
		spring.set_target(1.0)
	if not it.hit and it.up and pl != null and not pl.airborne:
		var dd := pos - pl.pos
		if absf(dd.dot(pl.right_axis())) < pl.half_wid + 0.45 and absf(dd.dot(pl.fwd())) < pl.half_len + 0.45:
			it.hit = true
			it.t = 0.0
			spring.set_target(0.0)
			it.tip = 1.0
			pl.vel *= 0.97
			Sfx.hit("cone", 0.35)
			Haptics.impulse(0.12, 0.05)
	var p := spring.step(dt)
	var amt := clampf(p, 0.0, 1.2)
	mi.rotation.x = -(1.0 - minf(p, 1.0)) * deg_to_rad(88.0) + maxf(p - 1.0, 0.0) * deg_to_rad(-30.0)
	mi.scale = Vector3.ONE * (0.6 + 0.4 * clampf(p, 0.0, 1.0))
	if it.hit:
		it.t = float(it.t) + dt
		node.position += Vector3(float(it.fwd.x), 0.0, float(it.fwd.y)) * 3.0 * dt * maxf(0.0, 1.0 - float(it.t))
		if float(it.t) > 4.0:
			mi.scale *= maxf(0.0, 1.0 - (float(it.t) - 4.0) / 0.8)
		if float(it.t) > 4.8:
			_remove(it)
			return
	elif pl != null and (pl.pos - pos).dot(Vector2(float(it.fwd.x), float(it.fwd.y))) > 40.0:
		spring.set_target(0.0)
		if spring.at_rest or p < 0.02:
			_remove(it)


# --- meshes ----------------------------------------------------------------------------------------------

static func _strip(b: PaperKit.Builder, a: Vector3, z: Vector3, w: Vector3, col: Color) -> void:
	var n := (z - a).cross(w).normalized()
	b.quad(a - w, z - w, z + w, a + w, n, col)
	b.quad(a + w, z + w, z - w, a - w, -n, col)


static func _build_weed() -> ArrayMesh:
	var b := PaperKit.Builder.new(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 7:
		var basis := Basis(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf() * PI)
		var rr := rng.randf_range(0.34, 0.5)
		var col := PaperKit.lin(Color("#e0c283").lerp(Color("#b48a50"), rng.randf()), 1.0)
		var segs := 10
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			var p0 := basis * Vector3(cos(a0), sin(a0), 0.0) * rr
			var p1 := basis * Vector3(cos(a1), sin(a1), 0.0) * rr
			_strip(b, p0, p1, (basis * Vector3.BACK) * 0.045, col)
		for k in 4:
			var a := TAU * k / 4.0 + rng.randf_range(-0.3, 0.3)
			var tip := basis * Vector3(cos(a), sin(a), 0.0) * rr
			_strip(b, Vector3.ZERO, tip, (basis * Vector3.BACK) * 0.04, col)
	return b.mesh()


static func _build_snowman() -> ArrayMesh:
	var b := PaperKit.Builder.new(4)
	var white := Color("#f2f4f6")
	var shade := Color("#d9e0e8")
	var radii := [0.55, 0.40, 0.28]
	var ys := [0.55, 1.35, 1.95]
	for i in 3:
		b.cross(PaperKit.circle(radii[i], 0, 0, 18), Transform3D(Basis(), Vector3(0, ys[i], 0)), white if i != 1 else shade, {"thick": 0.05})
	b.card(PackedVector2Array([Vector2(0, 0.03), Vector2(0.34, 0), Vector2(0, -0.03)]), Transform3D(Basis(), Vector3(0.0, 1.98, 0.04)), Color("#e8742a"), {"thick": 0.04})
	for sx in [-0.09, 0.09]:
		b.card(PaperKit.circle(0.035, 0, 0, 8), Transform3D(Basis(), Vector3(sx, 2.06, 0.04)), Color("#2a2a2e"), {"thick": 0.03})
	b.card(PackedVector2Array([Vector2(-0.30, 0), Vector2(0.30, 0), Vector2(0.30, 0.26), Vector2(-0.30, 0.26)]), Transform3D(Basis(), Vector3(0, 2.2, 0)), Color("#2f3b52"), {"thick": 0.05})
	b.card(PackedVector2Array([Vector2(-0.19, 0), Vector2(0.19, 0), Vector2(0.17, 0.4), Vector2(-0.17, 0.4)]), Transform3D(Basis(), Vector3(0, 2.4, 0)), Color("#2f3b52"), {"thick": 0.05})
	b.card(PackedVector2Array([Vector2(-0.34, 0), Vector2(0.34, 0), Vector2(0.34, 0.1), Vector2(-0.34, 0.1)]), Transform3D(Basis(), Vector3(0, 1.72, 0.03)), Color("#c8402e"), {"thick": 0.05})
	return b.mesh()
