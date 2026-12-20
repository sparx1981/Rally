class_name RxProps
extends Node3D
## Rallycross trackside kit built from paper boxes: start gantry with five lights, Joker gantry and
## boards, braking boards, marshal booths, apex bollards, race control tower, paddock, bleachers,
## floodlight masts, shipping containers, monument arch, and a broadcast drone.

var scenery: Scenery
var track: Track
var def: Dictionary
var material: Material
var night := false
var start_lights: Array[MeshInstance3D] = []
var _anim: Array = []   # {node, kind}
var _lamp_mat: StandardMaterial3D
var _crowd_mat: ShaderMaterial


var lamps := PackedVector2Array()   # ground points lit by the track lamps
var lamp_heads := PackedVector3Array()   # the lamp heads themselves (for wet-road reflections)
var _lit_nodes: Array = []   # lamp glow nodes that switch on at dusk
var tyres: Array = []         # tyres knocked off a wall: {node, pos, y, vel, axis, spin, rest}
var _tyre_meshes := {}
var _focus := Vector3.ZERO
var _focus_dir := Vector3.FORWARD
var _focus_speed := 0.0
var _crowd_flashes: Array = []
var _photographers: Array = []
var cones: Array = []         # knockable apex cones: {node, pos, y, hit, vel, axis, spin, rest}
var _cone_mesh: ArrayMesh
var _celebrate_t := 0.0
var _pops: Array = []         # paper pop-ups: {pivot, spring, pos, y, r, soft, up, hold, jit, active}
var _use_popups := true
var _main_b: PaperKit.Builder    # the merged static mesh, used when pop-ups are off
var _pop_seed := 900
const POP_RISE := 64.0        # a piece unfolds when the car is this close
const POP_FALL := 92.0        # and folds flat again once it is this far behind
var _burst_t := 0.0
var _confetti_t := 0.0
var solids: Array = []        # [Vector2 position, radius] the car cannot drive through
var _stone_b: PaperKit.Builder    # cream stone on landmarks (stained plaster tile)
var _glass_b: PaperKit.Builder    # glass and lit panes on landmarks (plain paper material)
var _hall_brick_b: PaperKit.Builder   # the Blender hall's brick (old-red-brick tile)
var hall_brick_material: Material     # SubCraft old red brick, set by the stage
var stone_material: Material      # stained cream plaster for the hall's stone and chimneys (set by the stage)
var brick_material: Material   # weathered brick for the hall and chimneys (set by the stage)


func build(t: Track, d: Dictionary, mat: Material, is_dark: bool) -> void:
	track = t
	def = d
	material = mat
	night = is_dark
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color("#fff2c4")
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color("#ffe9a0")
	_lamp_mat.emission_energy_multiplier = 0.85 if night else 0.25
	var b := PaperKit.Builder.new(int(d.seed))
	_main_b = b
	_use_popups = bool(Settings.g("popups"))
	var landmark_b := PaperKit.Builder.new(int(d.seed) + 77)   # the brick landmarks get their own weathered brick material
	_stone_b = PaperKit.Builder.new(int(d.seed) + 78)
	_glass_b = PaperKit.Builder.new(int(d.seed) + 79)
	_hall_brick_b = PaperKit.Builder.new(int(d.seed) + 80)
	if d.has("rx"):
		_landmarks(landmark_b, d.rx)   # first, so trackside props keep clear of them
	_control_tower(b)
	_floodlights(b)
	if not d.has("rx"):
		_group(_arena_marshals)
	else:
		var rx: Dictionary = d.rx
		_start_gantry(b)
		_group(_paddock)
		_braking_boards_and_booths(b)
		_tyre_chicanes(b)
		_flags()
		_pop_cards()
		if night:
			_photographers_at_start()
		if not t.joker.is_empty():
			_joker_signage(b)
		if night:
			_track_lights(b)
		if rx.get("stadium", false):
			_stadium_bowl()
		for band: Array in ([] if rx.get("stadium", false) else rx.get("bank", [])):
			if float(band[2]) > 0.05:
				var bleacher_s := (float(band[0]) + float(band[1])) * 0.5 * t.length
				_group(func(gb: PaperKit.Builder): _bleachers(gb, bleacher_s))
		match str(rx.kit):
			"D":
				_group(_containers)
				var arch_s := float(rx.get("arch", 0.2)) * t.length
				_group(func(gb: PaperKit.Builder): _monument_arch(gb, arch_s))
			"A":
				_group(_campervans)
			"C":
				_group(_mining_relics)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = material
	add_child(mi)
	if landmark_b.v.size() > 0:
		var lmi := MeshInstance3D.new()
		lmi.mesh = landmark_b.mesh()
		lmi.material_override = brick_material if brick_material != null else material
		add_child(lmi)
	if _stone_b.v.size() > 0:
		var smi := MeshInstance3D.new()
		smi.mesh = _stone_b.mesh()
		smi.material_override = stone_material if stone_material != null else material
		add_child(smi)
	if _hall_brick_b.v.size() > 0:
		var hmi := MeshInstance3D.new()
		hmi.mesh = _hall_brick_b.mesh()
		hmi.material_override = hall_brick_material if hall_brick_material != null else (brick_material if brick_material != null else material)
		add_child(hmi)
	if _glass_b.v.size() > 0:
		var gmi := MeshInstance3D.new()
		gmi.mesh = _glass_b.mesh()
		gmi.material_override = material
		add_child(gmi)
	if d.has("rx"):
		_drone()
		_video_screens()


func _add_cone(p: Vector2, y: float) -> void:
	if _cone_mesh == null:
		var cb := PaperKit.Builder.new(3)
		var I := Transform3D()
		cb.box(Vector3(0, 0.025, 0), Vector3(0.44, 0.05, 0.44), I, Color("#2d2c30"))
		var widths := [0.34, 0.27, 0.20, 0.12]
		for k in 4:
			cb.box(Vector3(0, 0.05 + 0.15 * k + 0.075, 0), Vector3(widths[k], 0.15, widths[k]), I, PaperKit.CREAM if k == 1 else Color("#e8761f"))
		_cone_mesh = cb.mesh()
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _cone_mesh
	mi.material_override = material
	n.add_child(mi)
	add_child(n)
	n.position = Vector3(p.x, y, p.y)
	cones.append({"node": n, "pos": p, "y": y, "hit": false, "vel": Vector3.ZERO, "axis": Vector3.RIGHT, "spin": 0.0, "rest": false})


## A car driving through standing cones knocks them over; returns how many were hit.
func knock_cones(car) -> int:
	if car.airborne:
		return 0
	if not tyres.is_empty():
		_kick_tyres(car)
	_pop_hit(car)
	var f: Vector2 = car.fwd()
	var r: Vector2 = car.right_axis()
	var hits := 0
	for c: Dictionary in cones:
		if c.hit:
			continue
		var d: Vector2 = c.pos - car.pos
		if absf(d.dot(r)) < car.half_wid + 0.25 and absf(d.dot(f)) < car.half_len + 0.25 and absf(car.y - float(c.y)) < 1.2:
			c.hit = true
			var dir: Vector2 = car.vel.normalized() if car.vel.length() > 0.5 else f
			var spd := clampf(car.vel.length() * 0.7, 2.5, 14.0)
			c.vel = Vector3(dir.x * spd + randf_range(-1.5, 1.5), randf_range(2.5, 5.5), dir.y * spd + randf_range(-1.5, 1.5))
			c.axis = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
			c.spin = randf_range(6.0, 12.0)
			hits += 1
	return hits


## Street, track and floodlight glow switches on as the light fades (dusk, night, or the sunset journey).
func set_lamp_level(level: float) -> void:
	if _crowd_mat:
		_crowd_mat.set_shader_parameter("bounce", level)
		_lamp_mat.emission_energy_multiplier = lerpf(.25, 1.35, level)
	var on := level > 0.3
	for n: Node3D in _lit_nodes:
		if is_instance_valid(n):
			if n is Light3D:
				if not n.has_meta("rated"):
					n.set_meta("rated",n.light_energy)
				Stage.set_fixture_energy(n, float(n.get_meta("rated")) * level)
				n.visible = level > .001
			else:
				n.visible = on


## Finish-line party: confetti cannons beside the gantry and fireworks overhead for about 14 s.
func celebrate() -> void:
	_celebrate_t = 14.0
	_burst_t = 0.0
	_confetti_t = 0.0


func _celebration_step(delta: float) -> void:
	var i := track.index_at(0.0)
	var base := Vector3(track.pts[i].x, track.elev[i], track.pts[i].y)
	var tang := Vector3(track.tang[i].x, 0.0, track.tang[i].y)
	var side := Vector3(track.nrm[i].x, 0.0, track.nrm[i].y)
	var hw := track.road_half_width(0.0)
	_celebrate_t -= delta
	_confetti_t -= delta
	if _confetti_t <= 0.0:
		_confetti_t = 1.35
		for sd: float in [-1.0, 1.0]:
			_spawn_confetti(base + side * sd * (hw + 2.5) + tang * 3.0, -side * sd)
	_burst_t -= delta
	if _burst_t <= 0.0:
		_burst_t = randf_range(0.45, 0.9)
		var off := side * randf_range(-hw - 8.0, hw + 8.0) + tang * randf_range(8.0, 70.0)
		_spawn_firework(base + off + Vector3(0, randf_range(22.0, 42.0), 0))


func _spawn_confetti(at: Vector3, inward: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 5.0
	p.one_shot = true
	p.explosiveness = 0.35
	p.mesh = QuadMesh.new()
	(p.mesh as QuadMesh).size = Vector2(0.22, 0.14)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	p.material_override = m
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.17, 0.34, 0.5, 0.67, 0.84])
	g.colors = PackedColorArray([Color("#e8453c"), Color("#f2c630"), Color("#3f8fd8"), Color("#4fc46a"), Color("#f5f0e6"), Color("#e86fb0")])
	p.color_initial_ramp = g
	p.direction = (Vector3.UP * 1.6 + inward).normalized()
	p.spread = 35.0
	p.initial_velocity_min = 9.0
	p.initial_velocity_max = 18.0
	p.gravity = Vector3(0, -3.2, 0)
	p.damping_min = 0.6
	p.damping_max = 1.4
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.angle_max = 360.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.8
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at + Vector3(0, 0.8, 0)
	p.emitting = true
	get_tree().create_timer(7.0).timeout.connect(p.queue_free)
	Sfx.play("thud", -8.0, 1.9)


func _spawn_firework(at: Vector3) -> void:
	var cols := [Color("#ff5a3c"), Color("#ffd24a"), Color("#6ad0ff"), Color("#9bff7a"), Color("#ff7ad9"), Color("#ffffff")]
	var col: Color = cols[randi() % cols.size()]
	var p := CPUParticles3D.new()
	p.amount = 170
	p.lifetime = 2.3
	p.one_shot = true
	p.explosiveness = 0.9
	p.mesh = QuadMesh.new()
	(p.mesh as QuadMesh).size = Vector2(1.8, 1.8)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	m.albedo_texture = _pool_texture()
	p.material_override = m
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(col.r, col.g, col.b, 1.0).lightened(0.5), col, Color(col.r * 0.3, col.g * 0.3, col.b * 0.3, 0.0)])
	p.color_ramp = g
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 25.0
	p.gravity = Vector3(0, -5.0, 0)
	p.damping_min = 1.6
	p.damping_max = 2.4
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(3.5).timeout.connect(p.queue_free)
	Sfx.play("thud", -12.0, 2.4)


func set_focus(f: Vector3) -> void:
	var d := f - _focus
	if d.length() > 0.001 and d.length() < 8.0:
		_focus_dir = _focus_dir.lerp(Vector3(d.x, 0.0, d.z).normalized(), 0.1)
		_focus_speed = lerpf(_focus_speed, d.length() / maxf(get_process_delta_time(), 0.001), 0.2)
	_focus = f


## Night: photographers beside the start straight whose camera flashes pop now and then.
func _photographers_at_start() -> void:
	if not LightHalo.enabled():
		return
	for k in 7:
		var s := 14.0 + float(k) * 11.0
		var pt := _at(s, 1.0 if k % 2 == 0 else -1.0, 2.4)
		if pt.blocked:
			continue
		var flash := LightHalo.make(Color("#fff6e0"), 2.6, 1.0)
		add_child(flash)
		flash.global_position = Vector3(pt.p.x, pt.y + 1.4, pt.p.y)
		flash.visible = false
		_photographers.append([flash, pt.p, randf_range(0.4, 1.2), randf() * 3.0])


## Waving flags on poles around the start line and the paddock.
func _flags() -> void:
	var cols := [Color("#c8553d"), Color("#efe3c8"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a")]
	for k in 8:
		var s := track.length * (float(k) / 8.0) + 6.0
		var pt := _at(s, 1.0 if k % 2 == 0 else -1.0, 3.0)
		if pt.blocked:
			continue
		var pole := Node3D.new()
		var pb := PaperKit.Builder.new(200 + k)
		pb.box(Vector3(0, 3.5, 0), Vector3(0.1, 7.0, 0.1), Transform3D(), Color("#6a6e75"))
		var pm := MeshInstance3D.new()
		pm.mesh = pb.mesh()
		pm.material_override = material
		pole.add_child(pm)
		var cloth := Node3D.new()
		cloth.position = Vector3(0, 6.4, 0)
		var fb := PaperKit.Builder.new(210 + k)
		var cc: Color = cols[k % cols.size()]
		fb.box(Vector3(0.9, 0, 0), Vector3(1.8, 0.95, 0.03), Transform3D(), cc)
		fb.box(Vector3(0.9, 0, 0.02), Vector3(1.8, 0.14, 0.03), Transform3D(), Color("#2b2b2e") if k % 2 == 0 else PaperKit.CREAM)
		var fm := MeshInstance3D.new()
		fm.mesh = fb.mesh()
		fm.material_override = material
		cloth.add_child(fm)
		pole.add_child(cloth)
		_pop_node(pole, Transform3D(Basis(), Vector3(pt.p.x, pt.y - 0.1, pt.p.y)), 0.5, 0.5, true)
		_anim.append({"node": cloth, "kind": "flag", "phase": float(k) * 0.9, "base": randf() * TAU})
		cloth.rotation.y = float(_anim[-1]["base"])


## Tyre-wall chicanes: two staggered blocks of painted stacks, solid for cars.
func _tyre_chicanes(b: PaperKit.Builder) -> void:
	for f: Dictionary in track.features:
		if f.get("type", "") != "chicane" or str(f.get("kind", "")) != "tyre":
			continue
		var sc: float = f["s"]
		var side: float = f["side"]
		var w := track.width
		for pair in [[sc, side], [sc + 16.0, -side]]:
			var j := track.index_at(pair[0])
			var edge := float(pair[1]) * (track.road_half_width(pair[0]) - 0.1)
			var lat := edge
			var n := 0
			while absf(lat) > 1.6:
				for row in 2:
					var along := (float(row) - 0.5) * 0.95
					var p: Vector2 = track.pts[j] + track.nrm[j] * lat + track.tang[j] * along
					var y := track.road_h_i(j) + lat * track.bank_slope(j) + Stage.ROAD_Y
					tyre_stack(b, Vector3(p.x, y, p.y), Color("#c93a30") if (n + row) % 2 == 0 else Color("#eee8dc"))
					solids.append([p, 0.52, "rxtyre"])
				lat -= signf(lat) * 0.95
				n += 1


## A stack of three painted tyres (8-sided rings with a hole through the top), standing at pos.
static func tyre_stack(b: PaperKit.Builder, pos: Vector3, paint: Color, strap_axis := Vector3.RIGHT) -> void:
	var rubber := Color("#353331")
	for layer in 3:
		var base := pos + Vector3.UP*(.01+layer*.325)
		for j in 12:
			var angle := j*TAU/12.
			var next := (j+1)*TAU/12.
			var u := Vector3(cos(angle),0,sin(angle))
			var v := Vector3(cos(next),0,sin(next))
			var outward := (u+v).normalized()
			var low := base+Vector3.UP*.035
			var high := base+Vector3.UP*.27
			var top := base+Vector3.UP*.31
			b.quad(base+u*.41,base+v*.41,low+v*.46,low+u*.46,outward,PaperKit.lin(rubber))
			b.quad(low+u*.46,low+v*.46,high+v*.46,high+u*.46,outward,PaperKit.lin(paint if layer==1 else rubber))
			b.quad(high+u*.46,high+v*.46,top+v*.4,top+u*.4,(outward+Vector3.UP).normalized(),PaperKit.lin(rubber.lightened(.08)))
			if layer==2:
				b.quad(top+u*.4,top+v*.4,top+v*.22,top+u*.22,Vector3.UP,PaperKit.lin(paint))   # painted top ring, so the stacks read from the high camera
				b.quad(top+u*.22,top+v*.22,pos+v*.22,pos+u*.22,-outward,PaperKit.lin(rubber.darkened(.5)))
	var belt := Color("#b87942")
	var frame := Transform3D(Basis.looking_at(strap_axis,Vector3.UP),pos)
	for end: float in [-1,1]:
		b.box(Vector3(0,.49,end*.461),Vector3(.064,.96,.012),frame,belt)
		b.box(Vector3(0,.49,end*.47),Vector3(.081,.071,.018),frame,Color("#969286"))
	b.box(Vector3(0,.977,0),Vector3(.064,.012,.93),frame,belt)


## One painted tyre ring (outer wall, top ring, bottom, hole), cached per colour.
func _tyre_mesh_for(paint: Color) -> ArrayMesh:
	var key := paint.to_html()
	if _tyre_meshes.has(key):
		return _tyre_meshes[key]
	var tb := PaperKit.Builder.new(11)
	var outer := 0.46
	var inner := 0.22
	var sides := 8
	var up := Vector3.UP
	var col := PaperKit.lin(paint, 1.0)
	var shade := PaperKit.lin(Color("#1c1c1f"), 1.0)
	var h := Vector3(0, 0.32, 0)
	for q in sides:
		var a0 := TAU * float(q) / sides
		var a1 := TAU * float(q + 1) / sides
		var am := (a0 + a1) * 0.5
		var o0 := Vector3(cos(a0) * outer, 0, sin(a0) * outer)
		var o1 := Vector3(cos(a1) * outer, 0, sin(a1) * outer)
		var i0 := Vector3(cos(a0) * inner, 0, sin(a0) * inner)
		var i1 := Vector3(cos(a1) * inner, 0, sin(a1) * inner)
		tb.quad(o1, o0, o0 + h, o1 + h, Vector3(cos(am), 0, sin(am)), col)
		tb.quad(o1 + h, i1 + h, i0 + h, o0 + h, up, col)
		tb.quad(o0, i0, i1, o1, -up, shade)
		tb.quad(i0, i1, i1 + h, i0 + h, Vector3(-cos(am), 0, -sin(am)), shade)
	var m := tb.mesh()
	_tyre_meshes[key] = m
	return m


## A car hit a tyre wall: one to three tyres come off and tumble into the track.
func knock_tyres(at: Vector2, toward_road: Vector2, strength: float, ground_y: float) -> void:
	var count := 1 + (1 if strength > 5.0 else 0) + (1 if strength > 9.0 else 0) + (1 if strength > 14.0 else 0)
	for k in count:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _tyre_mesh_for(Color("#c93a30") if randf() < 0.5 else Color("#eee8dc"))
		mi.material_override = material
		mi.position = Vector3(0, -0.16, 0)
		n.add_child(mi)
		add_child(n)
		var side := Vector2(-toward_road.y, toward_road.x)
		var p := at + side * randf_range(-0.7, 0.7) + toward_road * 0.35
		n.position = Vector3(p.x, ground_y + 0.35 + k * 0.45, p.y)
		var spd := 1.35 + strength * 0.6 + randf_range(0.0, 2.0)
		var dir := (toward_road + side * randf_range(-0.45, 0.45)).normalized()
		tyres.append({"node": n, "pos": p, "y": ground_y, "vel": Vector3(dir.x * spd, randf_range(2.5, 4.5), dir.y * spd),
			"axis": Vector3(randf_range(-1, 1), randf_range(-0.2, 0.2), randf_range(-1, 1)).normalized(), "spin": randf_range(4.0, 9.0), "rest": false})
	while tyres.size() > 18:
		var old: Dictionary = tyres.pop_front()
		(old.node as Node3D).queue_free()
	Sfx.play("thud", -6.0, 0.8)


func _tyres_step(delta: float) -> void:
	for t: Dictionary in tyres:
		if t.rest:
			continue
		var n: Node3D = t.node
		var v: Vector3 = t.vel
		v.y -= 22.0 * delta
		n.position += v * delta
		n.rotate(t.axis, t.spin * delta)
		t.vel = v
		if n.position.y <= float(t.y) + 0.22:
			# Rolling and sliding on the road: friction brings it to a stop.
			var drag := clampf(1.0 - 2.6 * delta, 0.0, 1.0)
			v.x *= drag
			v.z *= drag
			t.vel = v
			t.spin *= drag
		if n.position.y <= float(t.y) + 0.17 and v.y < 0.0:
			n.position.y = float(t.y) + 0.17
			if Vector2(v.x, v.z).length() < 1.2 and absf(v.y) < 2.0:
				t.rest = true
				# Settle flat (or on its side) rather than at a random tilt.
				var e := n.rotation
				n.rotation = Vector3(snappedf(e.x, PI * 0.5), e.y, snappedf(e.z, PI * 0.5))
			else:
				v.y = -v.y * 0.35
				v.x *= 0.78
				v.z *= 0.78
				t.vel = v
				t.spin *= 0.7
		t.pos = Vector2(n.position.x, n.position.z)


## Fallen tyres are kicked on by cars.
func _kick_tyres(car) -> void:
	var f: Vector2 = car.fwd()
	var r: Vector2 = car.right_axis()
	for t: Dictionary in tyres:
		var d: Vector2 = t.pos - car.pos
		if absf(d.dot(r)) < car.half_wid + 0.45 and absf(d.dot(f)) < car.half_len + 0.45 and absf(car.y - float(t.y)) < 1.0:
			var dir: Vector2 = d.normalized() if d.length() > 0.1 else f
			var spd := clampf(car.vel.length() * 0.6, 2.0, 12.0)
			t.vel = Vector3(dir.x * spd, randf_range(1.5, 3.5), dir.y * spd)
			t.rest = false
			t.axis = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized()
			t.spin = randf_range(4.0, 8.0)
			car.vel *= 0.985



func _process(delta: float) -> void:
	if not tyres.is_empty():
		_tyres_step(delta)
	if _celebrate_t > 0.0:
		_celebration_step(delta)
	_pops_step(delta)
	for c: Dictionary in cones:
		if c.hit and not c.rest:
			var n: Node3D = c.node
			var v: Vector3 = c.vel
			v.y -= 22.0 * delta
			n.position += v * delta
			n.rotate(c.axis, c.spin * delta)
			c.vel = v
			if n.position.y <= float(c.y) + 0.12 and v.y < 0.0:
				if v.length() < 3.0:
					c.rest = true
					n.position.y = float(c.y) + 0.12
				else:
					v.y = -v.y * 0.3
					v.x *= 0.6
					v.z *= 0.6
					c.vel = v
					c.spin *= 0.6
	var t := Time.get_ticks_msec() * 0.001
	_feed_step(delta)
	for ph in _photographers:
		var on: bool = fmod(t * float(ph[2]) + float(ph[3]), 3.0) < 0.12
		(ph[0] as Node3D).visible = on
	for cf in _crowd_flashes:
		# Two quick pops close together, then a long wait, like a real camera crowd.
		var cph := fmod(t * float(cf[1]) + float(cf[2]), 4.0)
		var lit := cph < 0.07 or (cph > 0.19 and cph < 0.25)
		var cfn := cf[0] as Node3D
		if lit and not cfn.visible and cfn.is_inside_tree() and cfn.global_position.distance_to(_focus) < 40.0:
			Sfx.shutter(-18.0)
		cfn.visible = lit
	for a in _anim:
		var n: Node3D = a.node
		if not is_instance_valid(n):
			continue
		match a.kind:
			"orbit":
				var ang: float = a.phase + t * 0.35
				var orbit_pos: Vector3 = a.center + Vector3(cos(ang) * a.radius, 0.0, sin(ang) * a.radius) + Vector3(0, sin(t * 1.3) * 0.6, 0)
				a.cool = maxf(0.0, float(a.cool) - delta)
				var apart := Vector2(_focus.x - n.position.x, _focus.z - n.position.z).length()
				# A car comes by: the drone swoops down and works like a TV cameraman, one shot per visit (a low chase, a
				# tracking shot alongside, a nose-first shot from ahead), then climbs away and goes back to circling.
				if float(a.follow) <= 0.0 and float(a.cool) <= 0.0 and apart < 55.0 and _focus_speed > 6.0:
					a.shot = (int(a.get("shot", 0)) + 1) % 3
					a.dur = 14.0
					a.follow = 14.0
				var want: Vector3 = orbit_pos
				var rate := 0.7
				var filming := false
				if float(a.follow) > 0.0:
					a.follow = float(a.follow) - delta
					filming = true
					var el: float = float(a.dur) - float(a.follow)
					var right := Vector3(_focus_dir.z, 0.0, -_focus_dir.x)
					match int(a.shot):
						0:
							want = _focus - _focus_dir * 8.5 + right * sin(el * 0.5) * 2.5 + Vector3(0, 3.4 + sin(el * 0.8) * 0.5, 0)
						1:
							want = _focus + right * 7.5 + _focus_dir * sin(el * 0.45) * 5.5 + Vector3(0, 3.0, 0)
						_:
							var swing := smoothstep(5.0, 12.0, el)   # sweeps round from ahead to over the car's shoulder
							want = _focus + _focus_dir * lerpf(12.0, -3.0, swing) + right * lerpf(4.5, 6.5, swing) + Vector3(0, 2.8 + swing * 1.2, 0)
					# Swoop in quickly, then hold the shot; the last two seconds climb away.
					rate = lerpf(1.4, 4.0, smoothstep(0.0, 2.5, el))
					if float(a.follow) < 2.0:
						var out := 1.0 - float(a.follow) / 2.0
						want += Vector3(0, out * 16.0, 0) + right * out * 10.0
						rate = lerpf(4.0, 1.2, out)
					if float(a.follow) <= 0.0:
						a.cool = 16.0
						filming = false
				a.cur = (a.cur as Vector3).lerp(want, clampf(delta * rate, 0.0, 1.0))
				if filming:
					var cp: Vector3 = a.cur
					cp.y = maxf(cp.y, _focus.y + 2.4)   # never lower than the car's roofline
					a.cur = cp
				var prev_p: Vector3 = n.position
				n.position = a.cur
				var mv := Vector2(n.position.x - prev_p.x, n.position.z - prev_p.z)
				if filming:
					# The camera ship keeps its nose on the car, tipping down at it and banking into its own sideways drift.
					var to_car := Vector2(_focus.x - n.position.x, _focus.z - n.position.z)
					n.rotation.y = lerp_angle(n.rotation.y, atan2(to_car.x, to_car.y), clampf(delta * 5.0, 0.0, 1.0))
					var drop := atan2(n.position.y - _focus.y, maxf(to_car.length(), 1.0))
					n.rotation.x = lerpf(n.rotation.x, drop * 0.7, clampf(delta * 4.0, 0.0, 1.0))
					var drift := (mv.x * cos(n.rotation.y) - mv.y * sin(n.rotation.y)) / maxf(delta, 0.001)
					n.rotation.z = lerpf(n.rotation.z, clampf(-drift * 0.03, -0.3, 0.3), clampf(delta * 3.0, 0.0, 1.0))
				else:
					if mv.length() > 0.01:
						n.rotation.y = lerp_angle(n.rotation.y, atan2(mv.x, mv.y), clampf(delta * 3.0, 0.0, 1.0))
					n.rotation.x = lerpf(n.rotation.x, 0.0, clampf(delta * 2.0, 0.0, 1.0))
					n.rotation.z = lerpf(n.rotation.z, 0.0, clampf(delta * 2.0, 0.0, 1.0))
			"rotor":
				n.rotation.y += delta * 55.0 * float(a.get("dir", 1.0))
			"rec":
				n.visible = fmod(t + float(a.phase), 1.3) < 0.85
			"flag":
				var near := 1.0 - clampf(n.global_position.distance_to(_focus) / 22.0, 0.0, 1.0)
				n.rotation.z = sin(t * 2.8 + a.phase) * (0.014 + 0.010 * near)
				n.rotation.y = sin(t * 2.1 + a.phase) * (0.018 + 0.012 * near)



# --- paper pop-ups -----------------------------------------------------------------------------------

## Trackside furniture drawn as a paper pop-up: it lies flat until the car comes near, unfolds on the paper-flap spring,
## folds down again behind the car, and is knocked flat (springing back up a few seconds later) if the car hits it.
## `fn(builder, transform)` draws the piece. With pop-ups off it is merged into the static mesh instead.
## Returns the pivot node (for lights or labels to ride along) or null when it is static.
func _pop(pt: Dictionary, yaw_extra: float, r: float, size: float, fn: Callable, soft := true) -> Node3D:
	var xf := _frame(pt, yaw_extra)
	if not _use_popups:
		fn.call(_main_b, xf)
		return null
	_pop_seed += 1
	var pb := PaperKit.Builder.new(_pop_seed)
	fn.call(pb, Transform3D.IDENTITY)
	var mi := MeshInstance3D.new()
	mi.mesh = pb.mesh()
	mi.material_override = material
	var holder := Node3D.new()
	holder.add_child(mi)
	return _pop_node(holder, xf, r, size, soft)


## Draws a group of buildings with `fn(builder)` and, with pop-ups on, hinges it so it unfolds like the scenery as the car nears.
## A group spread over a long stretch of track stays static, since one hinge could not unfold its far end in time.
const GROUP_MAX := 60.0


func _group(fn: Callable) -> void:
	if not _use_popups:
		fn.call(_main_b)
		return
	_pop_seed += 1
	var pb := PaperKit.Builder.new(_pop_seed)
	fn.call(pb)
	if pb.v.is_empty():
		return
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for q in pb.v:
		lo = lo.min(q)
		hi = hi.max(q)
	var mi := MeshInstance3D.new()
	mi.mesh = pb.mesh()
	mi.material_override = material
	if hi.x - lo.x > GROUP_MAX or hi.z - lo.z > GROUP_MAX:
		add_child(mi)
		return
	var at := Vector2((lo.x + hi.x) * 0.5, (lo.z + hi.z) * 0.5)
	var near: Vector2 = track.pts[track.nearest_global(at)]
	var out := (at - near).normalized()
	if out == Vector2.ZERO:
		out = Vector2.RIGHT
	var yaw := atan2(out.x, out.y)
	var holder := Node3D.new()
	holder.add_child(mi)
	mi.position = Vector3(-at.x, -lo.y, -at.y).rotated(Vector3.UP, -yaw)
	mi.rotation.y = -yaw
	_pop_node(holder, Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, lo.y, at.y)), 0.0, 0.7, false)


## Hinges an already-built node at `xf` so it unfolds like the pieces made by `_pop`.
func _pop_node(content: Node3D, xf: Transform3D, r: float, size: float, soft: bool) -> Node3D:
	if not _use_popups:
		add_child(content)
		content.transform = xf
		return null
	var hinge := Node3D.new()
	add_child(hinge)
	hinge.transform = xf
	hinge.add_child(content)
	content.rotation.x = PI * 0.5
	content.visible = false
	_pop_seed += 1
	var h := float(_pop_seed * 7919 % 1000) / 1000.0
	_pops.append({"pivot": content, "spring": FlapSpring.new(size, h * 2.0 - 1.0), "pos": Vector2(xf.origin.x, xf.origin.z), "y": xf.origin.y,
		"r": r, "soft": soft, "up": false, "hold": 0.0, "jit": h * 16.0, "active": false})
	return content


func _pops_step(delta: float) -> void:
	if _pops.is_empty():
		return
	var f2 := Vector2(_focus.x, _focus.z)
	var rose := 0
	for pp: Dictionary in _pops:
		var sp: FlapSpring = pp.spring
		var d := (pp.pos as Vector2).distance_to(f2)
		pp.hold = maxf(0.0, float(pp.hold) - delta)
		if pp.up:
			if d > POP_FALL or float(pp.hold) > 0.0:
				pp.up = false
				sp.set_target(0.0)
				pp.active = true
		elif float(pp.hold) <= 0.0 and d < POP_RISE - float(pp.jit):
			pp.up = true
			sp.set_target(1.0)
			pp.active = true
			rose += 1
		if pp.active:
			var p := sp.step(delta * FlapSpring.SCENERY_TIME_SCALE)
			var pv: Node3D = pp.pivot
			pv.rotation.x = (1.0 - p) * PI * 0.5
			pv.visible = p > 0.01
			if sp.at_rest:
				pp.active = false
	if rose > 0:
		Sfx.flap(-20.0 + minf(rose, 6.0))


## The car runs into a standing pop-up: it is knocked flat and unfolds again after a few seconds.
func _pop_hit(car) -> void:
	if _pops.is_empty():
		return
	var f: Vector2 = car.fwd()
	var rt: Vector2 = car.right_axis()
	for pp: Dictionary in _pops:
		if not pp.soft or not pp.up:
			continue
		var d: Vector2 = (pp.pos as Vector2) - car.pos
		if d.length_squared() > 49.0 or absf(car.y - float(pp.y)) > 1.6:
			continue
		if absf(d.dot(rt)) < car.half_wid + float(pp.r) and absf(d.dot(f)) < car.half_len + float(pp.r):
			pp.hold = 3.5
			Sfx.flap(-12.0)


## Cardboard cut-outs along the verges: sponsor hoardings, cheering fans and bunting masts that pop up out of the paper as
## the car comes by, so the arena shares the pop-up look of the other stages.
func _pop_cards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.seed) + 4242
	var palette := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a"), Color("#b35443"), Color("#6a5a9a")]
	var dark := Color("#2b2b2e")
	var cream := PaperKit.CREAM
	var big := Transform3D(Basis.from_scale(Vector3.ONE * 1.45), Vector3.ZERO)
	var step := 15.0
	var count := int(track.length / step)
	for k in count:
		var s := float(k) * step + rng.randf_range(0.0, 7.0)
		if not track.circuit and (s < 18.0 or s > track.length - 30.0):
			continue
		var side := 1.0 if (k + rng.randi() % 2) % 2 == 0 else -1.0
		var kind := rng.randi() % 4
		var pt := _at(s, side, rng.randf_range(2.6, 4.8))
		if pt.blocked or _in_keepout(pt.p):
			continue
		var c: Color = palette[rng.randi() % palette.size()]
		var c2: Color = palette[rng.randi() % palette.size()]
		if kind <= 1:
			# Sponsor hoarding on two legs, its wide face along the road.
			_pop(pt, 0.0, 2.4, 0.45, func(pb: PaperKit.Builder, xf: Transform3D) -> void:
				var sx := xf * big
				for z: float in [-1.2, 1.2]:
					pb.box(Vector3(0, 0.35, z), Vector3(0.08, 0.7, 0.08), sx, dark)
				pb.box(Vector3(0, 0.03, 0), Vector3(0.7, 0.05, 3.2), sx, c2)
				pb.box(Vector3(0, 1.3, 0), Vector3(0.07, 1.1, 3.2), sx, c)
				for face: float in [-1.0, 1.0]:
					pb.box(Vector3(face * 0.045, 1.55, 0), Vector3(0.03, 0.22, 3.2), sx, cream)
					for j in 5:
						pb.box(Vector3(face * 0.045, 1.05, -1.2 + j * 0.6), Vector3(0.03, 0.4, 0.26), sx, dark if j % 2 == 0 else c2))
		elif kind == 2:
			# Three cheering cut-out fans with their arms up.
			_pop(pt, 0.0, 1.8, 0.3, func(pb: PaperKit.Builder, xf: Transform3D) -> void:
				var sx := xf * big
				pb.box(Vector3(0, 0.03, 0), Vector3(0.8, 0.05, 2.7), sx, cream)
				for j in 3:
					var z := (float(j) - 1.0) * 0.8
					var body: Color = palette[(j + int(s)) % palette.size()]
					pb.box(Vector3(0, 0.5, z), Vector3(0.06, 1.0, 0.5), sx, body)
					pb.box(Vector3(0, 1.2, z), Vector3(0.06, 0.32, 0.32), sx, Color("#e9c9a0"))
					for arm: float in [-1.0, 1.0]:
						pb.box(Vector3(0, 1.3, z + arm * 0.34), Vector3(0.06, 0.55, 0.1), sx, body))
		else:
			# A bunting mast: pennants strung along a cross-beam.
			_pop(pt, 0.0, 0.7, 0.35, func(pb: PaperKit.Builder, xf: Transform3D) -> void:
				var sx := xf * big
				pb.box(Vector3(0, 0.03, 0), Vector3(0.9, 0.05, 2.7), sx, cream)
				pb.box(Vector3(0, 1.7, 0), Vector3(0.09, 3.4, 0.09), sx, Color("#5a5f66"))
				pb.box(Vector3(0, 3.2, 0), Vector3(0.06, 0.06, 2.6), sx, Color("#5a5f66"))
				for j in 7:
					pb.box(Vector3(0, 2.95, -1.2 + j * 0.4), Vector3(0.04, 0.34, 0.26), sx, c if j % 2 == 0 else cream))

# --- helpers ---------------------------------------------------------------------------------------

## Point beside the road at station s: clear of the road AND of any Joker lane on that side, plus offset.
func _at(s: float, side: float, offset: float) -> Dictionary:
	if track.circuit:
		s = fposmod(s, track.length)
	var i := track.index_at(s)
	var reach := track.road_half_width(s)
	var band := track.joker_band(s)
	if not is_nan(band.x):
		reach = maxf(reach, band.y if side > 0.0 else -band.x)
	if not track.joker.is_empty():
		# Keep clear of the lane just before and after it too.
		var near := track.index_at(clampf(s + 20.0, 0.0, track.length))
		var far := track.index_at(clampf(s - 20.0, 0.0, track.length))
		for k in [near, far]:
			var bk := track.joker_band(track.dist[k])
			if not is_nan(bk.x):
				reach = maxf(reach, bk.y if side > 0.0 else -bk.x)
	var p: Vector2 = track.pts[i] + track.nrm[i] * side * (reach + offset)
	var blocked := false
	if offset < 3.0:
		# Close trackside spots can fall on another stretch of road (the inside of a tight bend, or where the circuit crosses over
		# itself). Use the other side if that is clear, otherwise flag the spot so the caller skips it.
		var want := reach + offset * 0.5
		if _in_keepout(p) or track.clearance(p) < want:
			var q: Vector2 = track.pts[i] + track.nrm[i] * -side * (reach + offset)
			if not _in_keepout(q) and track.clearance(q) >= want:
				p = q
			else:
				blocked = true
	if offset >= 3.0:
		# Switchbacks put other stretches of road close by: move out until clear of every road and lane,
		# trying the other side of the road as well; keep the clearest spot found.
		var need := 21.0 + minf(offset, 12.0) * 0.3
		var best_p := p
		var best_c := -1.0 if _in_keepout(p) else track.clearance(p)
		for sd: float in [side, -side]:
			var push := 0.0
			while push <= 56.0 and best_c < need:
				var q: Vector2 = track.pts[i] + track.nrm[i] * sd * (reach + offset + push)
				var cq := -1.0 if _in_keepout(q) else track.clearance(q)
				if cq > best_c:
					best_c = cq
					best_p = q
				push += 4.0
			if best_c >= need:
				break
		p = best_p
	# Whichever branch chose the spot, nothing may end up on ANY stretch of road: where the circuit runs close to itself
	# the far leg's tarmac can be right beside the near leg's verge.
	if not blocked and track.near_road(p, 1.2, 0.0):
		blocked = true
	# The ground now meets the road edge, so trackside props stand on it (a hair above the sunk terrain).
	var y := (track.terrain.height(p) + 0.1) if track.terrain else track.elev[i]
	return {"p": p, "y": y, "heading": track.heading_at(i), "i": i, "n": track.nrm[i], "blocked": blocked}


## Circles that make a prop solid: along its local z axis, so the car hits it instead of driving through.
func _solid_line(xf: Transform3D, length: float, r: float, centre := 0.0) -> void:
	var z := -length * 0.5 + r
	while z <= length * 0.5 - r + 0.01:
		var w := xf * Vector3(0, 0, z + centre)
		solids.append([Vector2(w.x, w.z), r])
		z += r * 1.5
	if length <= r * 2.0:
		var w2 := xf * Vector3(0, 0, centre)
		solids.append([Vector2(w2.x, w2.z), r])


func _frame(pt: Dictionary, yaw_extra := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(pt.heading) + yaw_extra), Vector3(pt.p.x, pt.y, pt.p.y))


func _turn_sign(i: int) -> float:
	var a := track.tang[maxi(i - 8, 0)]
	var c := track.tang[mini(i + 8, track.pts.size() - 1)]
	return signf(a.x * c.y - a.y * c.x)


# --- start line ------------------------------------------------------------------------------------

func _beam(b: PaperKit.Builder, xf: Transform3D, a: Vector3, z: Vector3, w: float, ink: Color) -> void:
	var dir := a.direction_to(z)
	var up := Vector3.BACK if absf(dir.y) > 0.98 else Vector3.UP
	var mid := (a + z) * 0.5
	b.box(Vector3.ZERO, Vector3(w, w, a.distance_to(z)), xf * Transform3D(Basis.looking_at(dir, up), mid), ink)


## Steel truss gantry over the line: braced twin legs on concrete footings and an open lattice beam
## (5.6 m clear underneath), so it reads as a built structure rather than a floating slab.
func _start_gantry(b: PaperKit.Builder) -> void:
	var i := track.index_at(0.0)
	var hw := track.road_half_width(0.0)
	var xf := Transform3D(Basis(Vector3.UP, track.heading_at(i)), Vector3(track.pts[i].x, track.elev[i], track.pts[i].y))
	var steel := Color("#7a8087")
	var dark := Color("#5a5f66")
	var span := hw + 1.4
	var low := 6.4
	var high := 7.4
	for side in [-1.0, 1.0]:
		var lx: float = side * span
		b.box(Vector3(lx, 0.45, 0), Vector3(1.6, 0.9, 2.2), xf, Color("#a9a49a"))      # footing
		for lz in [-0.7, 0.7]:
			b.box(Vector3(lx, 4.0, lz), Vector3(0.4, 7.4, 0.4), xf, steel)
		_beam(b, xf, Vector3(lx, 1.2, -0.7), Vector3(lx, 4.0, 0.7), 0.16, dark)         # cross braces
		_beam(b, xf, Vector3(lx, 1.2, 0.7), Vector3(lx, 4.0, -0.7), 0.16, dark)
		_beam(b, xf, Vector3(lx, 4.0, -0.7), Vector3(lx, 6.4, 0.7), 0.16, dark)
		_beam(b, xf, Vector3(lx, 4.0, 0.7), Vector3(lx, 6.4, -0.7), 0.16, dark)
	for lz in [-0.7, 0.7]:
		_beam(b, xf, Vector3(-span, high, lz), Vector3(span, high, lz), 0.3, steel)
		_beam(b, xf, Vector3(-span, low, lz), Vector3(span, low, lz), 0.3, steel)
		var n := maxi(4, int(span * 2.0 / 1.8))
		for k in n:
			var x0 := lerpf(-span, span, k / float(n))
			var x1 := lerpf(-span, span, (k + 1) / float(n))
			_beam(b, xf, Vector3(x0, low if k % 2 == 0 else high, lz), Vector3(x1, high if k % 2 == 0 else low, lz), 0.14, dark)
	for k in range(0, int(span * 2.0 / 1.8) + 1):
		var x: float = lerpf(-span, span, k / float(maxi(1, int(span * 2.0 / 1.8))))
		_beam(b, xf, Vector3(x, low, -0.7), Vector3(x, high, -0.7), 0.12, dark)
		_beam(b, xf, Vector3(x, low, 0.7), Vector3(x, high, 0.7), 0.12, dark)
		_beam(b, xf, Vector3(x, high, -0.7), Vector3(x, high, 0.7), 0.12, dark)
	# Timer board hung in the lattice, chequered.
	for k in 8:
		b.box(Vector3(-2.0 + k * 0.5, 6.9, -0.82), Vector3(0.5, 0.7, 0.06), xf, Color("#e9e9e4") if k % 2 == 0 else Color("#2b2b2e"))
	# Five lights, dark until the countdown lights them (see set_start_lights). The cars wait on the
	# -z side of the gantry, so each housing carries its lens on that face, under a small visor.
	for k in 5:
		var lx := -1.6 + k * 0.8
		var hb := PaperKit.Builder.new(31 + k)
		hb.box(Vector3.ZERO, Vector3(0.74, 0.74, 0.3), Transform3D(), Color("#26262a"))
		hb.box(Vector3(0, 0.44, -0.17), Vector3(0.74, 0.1, 0.34), Transform3D(), Color("#1a1a1d"))
		var hm := MeshInstance3D.new()
		hm.mesh = hb.mesh()
		hm.material_override = material
		hm.transform = xf * Transform3D(Basis(), Vector3(lx, 5.95, -0.2))
		add_child(hm)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.27
		cm.bottom_radius = 0.27
		cm.height = 0.06
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("#3a1210")
		m.emission_enabled = true
		m.emission = Color("#ff2a1a")
		m.emission_energy_multiplier = 0.0
		mi.material_override = m
		# Cylinder axis is Y; turn it to face -z.
		mi.transform = xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(lx, 5.95, -0.2 - 0.16))
		add_child(mi)
		if LightHalo.enabled():
			var sh := LightHalo.make(Color("#ff3a24"), 3.8 if night else 2.2, 0.9)
			sh.visible = false
			add_child(sh)
			sh.global_position = xf * Vector3(lx, 5.95, -0.55)
			mi.set_meta("halo", sh)
		start_lights.append(mi)


## Light the first n of the five start lights (0 = all dark).
func set_start_lights(n: int) -> void:
	for k in start_lights.size():
		var m := start_lights[k].material_override as StandardMaterial3D
		m.emission_energy_multiplier = 3.0 if k < n else 0.0
		m.albedo_color = Color("#ff3a24") if k < n else Color("#3a1210")
		if start_lights[k].has_meta("halo"):
			(start_lights[k].get_meta("halo") as Node3D).visible = k < n


static func guardrail(b: PaperKit.Builder,p0: Vector2,p1: Vector2,y0: float,y1: float,face0: Vector2,face1: Vector2,joint: bool) -> void:
	var ribs := [Vector2(.42,0),Vector2(.49,.066),Vector2(.585,0),Vector2(.69,.066),Vector2(.78,0)]
	for rib in 4:
		var a: Vector2 = ribs[rib]
		var z: Vector2 = ribs[rib+1]
		var u := Vector3(face0.x,0,face0.y)
		var v := Vector3(face1.x,0,face1.y)
		var l := Vector3(p0.x,y0,p0.y)
		var r := Vector3(p1.x,y1,p1.y)
		var normal := ((u+v)*.5*(z.x-a.x)+Vector3.UP*(a.y-z.y)).normalized()
		var col := PaperKit.lin(Color("#a8aba9"))
		var aa := l+u*a.y+Vector3.UP*a.x
		var bb := r+v*a.y+Vector3.UP*a.x
		var cc := r+v*z.y+Vector3.UP*z.x
		var dd := l+u*z.y+Vector3.UP*z.x
		b.quad(aa,bb,cc,dd,normal,col)
		b.quad(aa,bb,cc,dd,-normal,col)
	if joint:
		for h: float in [.49,.69]:
			b.box(Vector3(p0.x+face0.x*.067,y0+h,p0.y+face0.y*.067),Vector3(.05,.04,.05),Transform3D(),Color("#686b6d"))


func _arena_marshals(b: PaperKit.Builder) -> void:
	# The steel rail follows the approach and meets the first tyre stack at the service opening.
	for k in 6:
		var sta := 18.+k*4.
		var near := track.index_at(sta)
		var far := track.index_at(sta+4.)
		var n0 := track.nrm[near]
		var n1 := track.nrm[far]
		var p0 := track.point_at(sta)+n0*(track.road_half_width(sta)+1.3)
		var p1 := track.point_at(sta+4.)+n1*(track.road_half_width(sta+4.)+1.3)
		if minf(track.clearance(p0),track.clearance(p1))<track.width*.5:
			continue
		var y0 := track.terrain.height(p0)
		var y1 := track.terrain.height(p1)
		guardrail(b,p0,p1,y0,y1,-n0,-n1,true)
		b.box(Vector3(p0.x,y0+.39,p0.y),Vector3(.14,.79,.14),Transform3D(),Color("#777c79"))
		for j in 4:
			solids.append([p0.lerp(p1,j/4.),.48,"rx"])
	# Two short runs protect a service opening. Sample each stack on the actual verge.
	for k in range(-6,7):
		if absi(k)<2:
			continue
		var station := 48.+k*.95
		var idx := track.index_at(station)
		var normal := track.nrm[idx]
		var xy := track.point_at(station)+normal*(track.road_half_width(station)+1.3)
		if track.overlaps_water(xy,.6) or track.clearance(xy)<track.road_half_width(station):
			continue
		tyre_stack(b,Vector3(xy.x,track.terrain.height(xy),xy.y),Color("#484541"),Vector3(normal.x,0,normal.y))
		solids.append([xy,.47,"rxtyre"])


func _control_tower(b: PaperKit.Builder) -> void:
	var pt := _at(46.0, 1.0, 16.0)
	# Windows are on the -z face: turn the tower so they look at the track.
	var toward: Vector2 = (track.pts[pt.i]-pt.p).normalized()
	var xf := Transform3D(Basis.looking_at(Vector3(toward.x, 0.0, toward.y), Vector3.UP), _frame(pt).origin)
	if PropLib.place(self, "control_tower", xf, material) == null:
		_control_tower_paper(b, xf)
	_solid_line(xf, 7.0, 3.6)
	for floor_i in 3:
		if night and LightHalo.enabled():
			var th := LightHalo.make(Color("#ffe2a0"), 5.0, 0.3)
			add_child(th)
			_lit_nodes.append(th)
			th.global_position = xf * Vector3(0, 1.8 + floor_i * 2.5, -3.6)


## Fallback when assets/props/control_tower.glb is missing: the same tower from paper boxes.
func _control_tower_paper(b: PaperKit.Builder, xf: Transform3D) -> void:
	b.box(Vector3(0, 4.0, 0), Vector3(7.0, 8.0, 6.0), xf, Color("#d4d0c6"))
	for floor_i in 3:
		b.box(Vector3(0, 1.8 + floor_i * 2.5, -3.02), Vector3(6.2, 1.3, 0.06), xf, Color("#4f7487"), Color(-1, 0, 0), night)
	var trim := Color("#924f3d")
	var steel := Color("#747675")
	for k in 12:
		b.box(Vector3(-3.27+k*.59,3.9,3.04),Vector3(.055,7.8,.09),xf,Color("#bcb7aa"))
	for floor_i in 3:
		for k in 5:
			b.box(Vector3(-3.08+1.54*k,1.8+2.5*floor_i,-3.08),Vector3(.076,1.38,.09),xf,trim)
		b.box(Vector3(0,1.11+2.5*floor_i,-3.1),Vector3(6.5,.095,.22),xf,steel)
	# Stair runs along the side, with a landing at the timing-room entrance.
	b.box(Vector3(3.54,3.34,1.91),Vector3(.09,1.92,1.02),xf,trim)
	for k in 13:
		b.box(Vector3(4.02,.10+k*.19,-2.85+k*.37),Vector3(1.04,.13,.40),xf,steel)
	b.box(Vector3(4.03,2.38,2.11),Vector3(1.12,.16,1.28),xf,steel)
	for k in [0,4,8,12]:
		b.box(Vector3(4.52,.61+k*.19,-2.85+k*.37),Vector3(.06,1.05,.06),xf,trim)
	_beam(b,xf,Vector3(4.52,1.14,-2.85),Vector3(4.52,3.42,1.59),.065,trim)
	b.box(Vector3(4.52,3.42,2.09),Vector3(.065,.065,1.06),xf,trim)
	b.box(Vector3(0, 8.3, 0), Vector3(7.8, 0.5, 6.8), xf, Color("#8a4a3a"))
	b.box(Vector3(2.8, 10.4, 2.0), Vector3(0.12, 4.0, 0.12), xf, Color("#6a6e74"))
	b.box(Vector3(2.8, 12.2, 1.0), Vector3(0.05, 0.5, 2.0), xf, Color("#e8903a"))   # wind sock


## True when a point lies beside the Joker lane (within 45 m of its length along the road, either verge).
func _beside_joker(p: Vector2) -> bool:
	if track.joker.is_empty():
		return false
	var best := 0
	var bd := INF
	for i in track.pts.size():
		var d := p.distance_squared_to(track.pts[i])
		if d < bd:
			bd = d
			best = i
	var st: float = track.dist[best]
	return st > float(track.joker.s0) - 45.0 and st < float(track.joker.s1) + 45.0 and bd < 90.0 * 90.0


func _paddock(b: PaperKit.Builder) -> void:
	var pt := _at(-70.0, 1.0, 38.0)
	if def.get("rx", {}).get("stadium", false):
		var outside := track.bounds().end + Vector2(65, 65)
		pt.p = outside
		pt.y = track.terrain.height(outside)
	else:
		# The team hauler and awning must never stand in or beside the Joker lane (on reversed circuits the lap start sits there).
		var placed := false
		for side: float in [1.0, -1.0]:
			for off: float in [38.0, 50.0]:
				var cand := _at(-70.0, side, off)
				var xf0 := _frame(cand)
				var ok := true
				for local: Vector3 in [Vector3.ZERO, Vector3(0, 0, 9), Vector3(0, 0, -9), Vector3(9, 0, 0), Vector3(12, 0, 6), Vector3(12, 0, -6), Vector3(-7, 0, 0)]:
					var w := xf0 * local
					if _beside_joker(Vector2(w.x, w.z)):
						ok = false
						break
				if ok:
					pt = cand
					placed = true
					break
			if placed:
				break
		if not placed:
			return
	var xf := _frame(pt)
	# Hauler: cab and long trailer in team colours.
	b.box(Vector3(0, 1.9, 0), Vector3(2.5, 3.8, 14.0), xf, Color("#efe3c8"), Color("#d8ccb0"))
	_solid_line(xf, 18.0, 1.6, 2.0)
	b.box(Vector3(0, 1.5, 8.6), Vector3(2.5, 3.0, 3.0), xf, Color("#c8553d"))
	b.box(Vector3(0, 2.4, 0), Vector3(2.55, 0.5, 13.5), xf, Color("#3f6fa8"))
	# Awning tent and tyre racks.
	b.box(Vector3(9.0, 1.3, 0), Vector3(6.0, 2.6, 12.0), xf, Color("#ece6d8"))
	# Awning roof, in the paddock's own frame (it used to sit at the world origin), held up on four posts.
	var awn := [Vector3(5.5, 2.6, -6.5), Vector3(12.5, 2.6, -6.5), Vector3(12.5, 2.6, 6.5), Vector3(5.5, 2.6, 6.5)]
	b.slab(xf * awn[0], xf * awn[1], xf * awn[2], xf * awn[3], 0.1, Color("#3f6fa8"))
	for corner: Vector3 in awn:
		b.box(Vector3(corner.x, 1.3, corner.z), Vector3(0.18, 2.6, 0.18), xf, Color("#5a5f66"))
	for k in 4:
		b.box(Vector3(-4.0, 0.5 + (k % 2) * 0.9, -4.0 + k * 2.4), Vector3(1.4, 0.8, 1.6), xf, Color("#2b2b2f"))
	# Team vans parked beside the hauler.
	var vans := [["van_white_0", Vector3(-7.0, 0.0, -3.0), 0.15], ["van_yellow_1", Vector3(-7.5, 0.0, 4.5), -0.1]]
	for v: Array in vans:
		var vp: Vector3 = v[1]
		var vxf := xf * Transform3D(Basis(Vector3.UP, PI * 0.5 + float(v[2])), vp)
		if PropLib.place(self, str(v[0]), vxf, material) != null:
			var wp := xf * vp
			solids.append([Vector2(wp.x, wp.z), 2.6, "rx"])


# --- corners ---------------------------------------------------------------------------------------

func _braking_boards_and_booths(b: PaperKit.Builder) -> void:
	var booths := 0
	for c: Dictionary in track.corners:
		var i := int(c.apex)
		var turn := _turn_sign(i)
		if turn == 0.0:
			continue
		var outer := -turn
		var inner := turn
		if int(c.sev) <= 3:
			for dist in [100.0, 50.0]:
				var s: float = float(c.s0) - dist
				if s < 8.0:
					continue
				var pt := _at(s, outer, 1.6)
				if pt.blocked:
					continue
				_pop(pt, PI, 0.8, 0.3, func(pb: PaperKit.Builder, xf: Transform3D) -> void:
					pb.box(Vector3(0, 0.6, 0), Vector3(0.07, 1.2, 0.07), xf, Color("#6a4a32"))
					pb.box(Vector3(0, 1.25, 0), Vector3(1.0, 0.6, 0.06), xf, Color("#f2f2ee"))
					for k in int(dist / 50.0):
						pb.box(Vector3(-0.28 + k * 0.28, 1.25, -0.04), Vector3(0.12, 0.42, 0.03), xf, Color("#c8553d"))
					if dist < 60.0:
						pb.box(Vector3(0, 1.25, -0.04), Vector3(0.3, 0.1, 0.03), xf, Color("#2b2b2e")))
			# Apex cones on the inside kerb, each standing on the road at its own station. They can be knocked down.
			for k in 3:
				var sb: float = float(c.apex_s if c.has("apex_s") else track.dist[i]) + (k - 1) * 5.0
				var ib := track.index_at(sb)
				var lat_b := inner * (track.road_half_width(sb) - 0.5)
				var bp: Vector2 = track.pts[ib] + track.nrm[ib] * lat_b
				var by := track.road_h_i(ib) + track.bank_slope(ib) * lat_b
				_add_cone(bp, by)
		# Marshal booth with an LED flag panel at the exit of the bigger corners.
		if absf(float(c.s1) - float(c.s0)) > 14.0 and booths < 9:
			var pt := _at(float(c.s1) + 8.0, outer, 4.5)
			if pt.blocked:
				continue
			var xf := _frame(pt)
			var yellow_flag := booths % 2 == 0
			var pv := _pop(pt, 0.0, 1.6, 0.55, func(pb: PaperKit.Builder, bx: Transform3D) -> void:
				pb.box(Vector3(0, 1.1, 0), Vector3(2.0, 2.2, 2.0), bx, Color("#efe3c8"))
				pb.box(Vector3(0, 2.3, 0), Vector3(2.3, 0.2, 2.3), bx, Color("#c8553d"))
				pb.box(Vector3(1.6, 1.6, 0), Vector3(0.1, 3.2, 0.1), bx, Color("#5a5f66"))
				pb.box(Vector3(1.6, 3.3, 0), Vector3(0.1, 0.9, 1.1), bx, Color("#f2c630") if yellow_flag else Color("#3f6fa8"), Color(-1, 0, 0), true))
			if night and LightHalo.enabled():
				var bh := LightHalo.make(Color("#f2c630") if yellow_flag else Color("#6fa0e0"), 3.2, 0.5)
				if pv != null:
					pv.add_child(bh)
					bh.position = Vector3(1.6, 3.3, 0)
				else:
					add_child(bh)
					bh.global_position = xf * Vector3(1.6, 3.3, 0)
				_lit_nodes.append(bh)
			booths += 1


func _joker_signage(b: PaperKit.Builder) -> void:
	var jk := track.joker
	var side: float = jk.side
	var yellow := Color("#f2c630")
	var black := Color("#232326")
	# Warning board 50 m before the split and a merge board 30 m before the rejoin.
	for entry in [[float(jk.s0) - 50.0, "JOKER", true], [float(jk.s1) - 30.0, "MERGE", false]]:
		# The usual spot is the verge just outside the road; if another stretch of the circuit runs there, try wider spots and
		# the other side, and leave the sign out rather than stand it on tarmac.
		var pt := {}
		for off: float in [1.8, 3.2, 5.0]:
			for sd: float in [-side if entry[2] else side, side if entry[2] else -side]:
				var cand := _at(entry[0], sd, off)
				if not cand.blocked:
					pt = cand
					break
			if not pt.is_empty():
				break
		if pt.is_empty():
			continue
		var xf := _frame(pt, PI)
		var pv := _pop(pt, PI, 1.1, 0.4, func(pb: PaperKit.Builder, bx: Transform3D) -> void:
			pb.box(Vector3(0, 0.9, 0), Vector3(0.08, 1.8, 0.08), bx, Color("#5a5f66"))
			pb.box(Vector3(0, 1.9, 0), Vector3(1.8, 1.0, 0.08), bx, yellow)
			for k in 5:
				pb.box(Vector3(-0.8 + k * 0.4, 1.9, -0.05), Vector3(0.18, 0.9, 0.03), bx, black if k % 2 == 0 else yellow))
		var label := Label3D.new()
		label.text = entry[1]
		label.font = PaperTheme.font()
		label.font_size = 56
		label.pixel_size = 0.0075
		label.modulate = Color("#232326")
		label.shaded = true
		label.double_sided = false
		var local_xf := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.9, 0.07))
		if pv != null:
			pv.add_child(label)
			label.transform = local_xf
		else:
			add_child(label)
			label.transform = xf * local_xf
	# Fluorescent gantry over the lane entrance.
	var s_g: float = float(jk.s0) + (float(jk.s1) - float(jk.s0)) * 0.2
	var band := track.joker_band(s_g)
	if not is_nan(band.x):
		var i := track.index_at(s_g)
		var mid := (band.x + band.y) * 0.5
		var base: Vector2 = track.pts[i] + track.nrm[i] * mid
		var xf := Transform3D(Basis(Vector3.UP, track.heading_at(i)), Vector3(base.x, track.elev[i], base.y))
		var w := absf(band.y - band.x) + 1.4
		for sd in [-1.0, 1.0]:
			b.box(Vector3(sd * w * 0.5, 2.6, 0), Vector3(0.3, 5.2, 0.3), xf, yellow)
		b.box(Vector3(0, 5.3, 0), Vector3(w + 0.6, 0.9, 0.5), xf, black)
		for k in int(w / 0.8):
			b.box(Vector3(-w * 0.5 + 0.4 + k * 0.8, 5.3, -0.28), Vector3(0.4, 0.8, 0.05), xf, yellow, Color(-1, 0, 0), k % 2 == 0)


# --- stands and masts ------------------------------------------------------------------------------

## A continuous tiered bowl. The lower apron follows the outside of the circuit bounds.
func _stadium_bowl() -> void:
	var bounds := Rect2(track.pts[0], Vector2.ZERO)
	for pt in track.pts:
		bounds = bounds.expand(pt)
	var center := bounds.get_center()
	var half := bounds.size * 0.5 + Vector2(46, 46)
	var ring := PackedVector2Array()
	var normals := PackedVector2Array()
	for corner in 4:
		var a := PI * 0.5 * corner
		var diagonal := Vector2.from_angle(a + PI * 0.25).sign()
		var pivot := center + diagonal * (half - Vector2.ONE * 30.0)
		for step in 7:
			var radial := Vector2.from_angle(a + PI * 0.5 * step / 6.0)
			ring.append(pivot + radial * 30.0)
			normals.append(radial)
	var hi := 0.0
	for ri in range(0, track.pts.size(), 4):
		hi = maxf(hi, track.road_h_i(ri))
	var base_y := maxf(5.6, hi - 0.5)   # the stands sit on the arena floor, which follows the highest road
	var rng := RandomNumberGenerator.new()
	rng.seed = 14075
	var flash_spots: Array[Vector3] = []
	var flash_cap := 120 if night else 30
	var wall := Color("#455160")
	var colors := [Color("#294d74"), Color("#a7bbc7"), Color("#b35443")]
	var row_meshes: Array[ArrayMesh] = [
		PropLib.mesh("stadium_row_0"), PropLib.mesh("stadium_row_1"), PropLib.mesh("stadium_row_2"),
	]
	if night:
		_crowd_mat = ShaderMaterial.new()
		_crowd_mat.shader = preload("res://shaders/stadium_crowd.gdshader")
	var banks: Array[Transform3D] = []
	var bay_index := 0
	var has_rows := row_meshes[0] != null and row_meshes[1] != null and row_meshes[2] != null
	for i in ring.size():
		var b := PaperKit.Builder.new(i)
		var rows := [[], [], []]
		var exposure := [[], [], []]
		var j := (i + 1) % ring.size()
		var outward := Vector3(normals[i].x + normals[j].x, 0, normals[i].y + normals[j].y).normalized()
		var count := maxi(1, ceili(ring[i].distance_to(ring[j]) / 11.0))
		for bay in count:
			var t0 := float(bay) / count
			var t1 := float(bay + 1) / count
			var a := ring[i].lerp(ring[j], t0)
			var d := ring[i].lerp(ring[j], t1)
			var na := normals[i].lerp(normals[j], t0)
			var nd := normals[i].lerp(normals[j], t1)
			for tier in 9:
				var lower := base_y + tier * 1.25
				var depth := tier * 1.9
				var front := Vector3(a.x + na.x * depth, lower, a.y + na.y * depth)
				var end := Vector3(d.x + nd.x * depth, lower, d.y + nd.y * depth)
				var back := front + Vector3(na.x, 0, na.y) * 1.9
				var back_end := end + Vector3(nd.x, 0, nd.y) * 1.9
				var rise := Vector3.UP * 1.25
				b.quad(front - (Vector3.UP * 9 if tier == 0 else Vector3.ZERO), end - (Vector3.UP * 9 if tier == 0 else Vector3.ZERO), end + rise, front + rise, -outward, PaperKit.lin(wall))
				if tier == 0:
					# Vertical joints and a fascia give the tall apron a readable bay structure.
					var joint := front - outward * 0.10
					_beam(b, Transform3D.IDENTITY, joint - Vector3.UP * 8.8, joint + rise, 0.23, Color("#63727c"))
					var fascia := Vector3.DOWN * 0.40 - outward * 0.12
					_beam(b, Transform3D.IDENTITY, front + fascia, end + fascia, 0.28, Color("#778892"))
				var stripe: Color = colors[(tier / 3 + bay / 3) % 3]
				b.quad(front + rise, end + rise, back_end + rise, back + rise, Vector3.UP, PaperKit.lin(stripe))
				var tread := front + rise
				var far_tread := end + rise
				var lip := -outward * 0.035 + Vector3.DOWN * 0.08
				_beam(b, Transform3D.IDENTITY, tread + lip, far_tread + lip, 0.15, Color("#62727c"))
				if (bay + i) % 2 == 0:
					# A stair aisle and handrail break up the terrace at each seating block.
					var aisle := tread + (far_tread - tread).normalized() * 0.47
					b.box(Vector3.ZERO, Vector3(0.78, 0.055, 1.87), Transform3D(Basis.looking_at(outward), aisle + outward * 0.935 + Vector3.UP * 0.04), Color("#9c9b8e"))
					_beam(b, Transform3D.IDENTITY, aisle + Vector3.UP * 0.75, aisle + outward * 1.9 + Vector3.UP * 1.99, 0.065, Color("#83949a"))
				if has_rows:
					var span := front.distance_to(end)
					var aisle_width := 1.0 if (bay + i) % 2 == 0 else 0.30
					var modules := maxi(1, roundi((span - aisle_width) / 5.5))
					var row_width := (span - aisle_width) / modules
					var basis := Basis.looking_at(-outward, Vector3.UP) * Basis.from_scale(Vector3(row_width / 5.15, 1.0, 1.0))
					for part in modules:
						var u := (aisle_width + (part + 0.5) * row_width) / span
						var at := tread.lerp(far_tread, u) + outward * 0.97
						var variant := rng.randi_range(0, row_meshes.size() - 1)
						rows[variant].append(Transform3D(basis, at))
						if night:
							# The bank is centred over the middle bay of each group.
							var along := (float(bay_index % 3) + u - 1.5) * span
							var height := 13.85 - tier * 1.25
							var across := depth + .97 - 8.2
							var falloff := 1.0 / (1.0 + (along * along + height * height + across * across) / 155.0)
							exposure[variant].append(falloff)
						if LightHalo.enabled() and tier >= 1 and tier <= 7 and flash_spots.size() < flash_cap and rng.randf() < 0.15:
							flash_spots.append(at + Vector3.UP * 1.1)
				else:
					for seat in maxi(1, int(front.distance_to(end) / 1.45)):
						if (seat == 0 and bay % 2 == 0) or rng.randf() < 0.24:
							continue
						var u := (seat * 1.45 + 0.6) / maxf(front.distance_to(end), 1)
						var at := front.lerp(end, u) + outward * 0.85 + rise + Vector3.UP * 0.38
						var coat: Color = [Color("#594e48"), Color("#d9c8a4"), Color("#bf5548"), Color("#47617a")][rng.randi_range(0, 3)]
						b.box(at, Vector3(0.48, 0.58, 0.37), Transform3D.IDENTITY, coat)
						var skin := Color("#ba8666").lerp(Color("#795640"), rng.randf())
						b.box(at + Vector3.UP * 0.4, Vector3(0.24, 0.24, 0.24), Transform3D.IDENTITY, skin)
						if LightHalo.enabled() and tier >= 1 and tier <= 7 and flash_spots.size() < flash_cap and rng.randf() < 0.035:
							flash_spots.append(at + Vector3.UP * 0.7 + outward * 0.3)
				if tier == 8:
					# The outer wall comes right down to the ground (the arena floor can stand well above the land outside).
					var low_a := minf(back.y - 18.0, _ground_y(back) - 0.6)
					var low_b := minf(back_end.y - 18.0, _ground_y(back_end) - 0.6)
					b.quad(back, back_end, Vector3(back_end.x, low_b, back_end.z), Vector3(back.x, low_a, back.z), outward, PaperKit.lin(wall))
					var roof := Vector3.UP * 5.8
					b.slab(front + roof - outward * 7, end + roof - outward * 7, back_end + roof, back + roof, 0.3, Color("#95a3aa"))
					b.box(back + roof * 0.5, Vector3(0.26, roof.y, 0.26), Transform3D.IDENTITY, wall)
					_beam(b, Transform3D.IDENTITY, back + roof - Vector3.UP * 0.34, front + roof - outward * 7 - Vector3.UP * 0.34, 0.23, Color("#687b85"))
					_beam(b, Transform3D.IDENTITY, front + roof - outward * 7, end + roof - outward * 7, 0.32, Color("#546776"))

					# Hang a bank under the inner canopy every three bays.
					if bay_index % 3 == 1:
						var mount := (front + end) * .5 + roof - outward * 7 - Vector3.UP * .85
						banks.append(Transform3D(Basis.looking_at(-outward - Vector3.UP * .3), mount))
						b.box(mount, Vector3(5.4, 1.4, .45), Transform3D(banks.back().basis), wall)
					bay_index += 1
		if i % 7 == 6 and str(def.get("id", "")).begins_with("turbine_hall"):
			_sponsor_boards(ring[i], ring[j], normals[i], i, base_y)
		var stand := MeshInstance3D.new()
		stand.mesh = b.mesh()
		stand.material_override = material
		add_child(stand)

		for variant in rows.size():
			if rows[variant].is_empty():
				continue
			var instances := MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.use_colors = night
			instances.mesh = row_meshes[variant]
			instances.instance_count = rows[variant].size()
			for slot in instances.instance_count:
				instances.set_instance_transform(slot, rows[variant][slot])
				if night:
					instances.set_instance_color(slot, Color(1, 1, 1, exposure[variant][slot]))
			var crowd := MultiMeshInstance3D.new()
			crowd.multimesh = instances
			crowd.material_override = _crowd_mat if night else material
			crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(crowd)

	# Batch the lenses and aim the rear spill at the crowd beneath each bank.
	var lens := BoxMesh.new()
	lens.size = Vector3(.74, .86, .12)
	var lights := MultiMesh.new()
	lights.transform_format = MultiMesh.TRANSFORM_3D
	lights.mesh = lens
	lights.instance_count = banks.size() * 6
	for k in banks.size():
		var xf := banks[k]
		for j in 6:
			lights.set_instance_transform(k * 6 + j, xf.translated_local(Vector3((j - 2.5) * .87, 0, -.28)))
		if night and Settings.fx_level() >= 2:
			var spill := SpotLight3D.new()
			spill.light_color = Color("#fff4e3")
			spill.light_energy = 3.0
			spill.spot_range = 30.0
			spill.spot_angle = 66.0
			spill.spot_attenuation = .65
			spill.transform = Transform3D(Basis.looking_at(xf.basis.z - Vector3.UP * 1.9), xf.origin)
			Stage.fade_far_light(spill, 55.0, 15.0)
			add_child(spill)
			_lit_nodes.append(spill)
	var lenses := MultiMeshInstance3D.new()
	lenses.multimesh = lights
	lenses.material_override = _lamp_mat
	lenses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lenses)

	# Camera flashes from the crowd: tiny, sharp pops of white scattered over the stands, much busier at night.
	for spot in flash_spots:
		var fh := LightHalo.make(Color("#fffaf0"), 3.4 if night else 2.2, 1.0)
		add_child(fh)
		fh.global_position = spot
		fh.visible = false
		_crowd_flashes.append([fh, randf_range(0.35, 1.5), randf() * 4.0])


## Height of the land at a point (for walls that must reach the ground).
func _ground_y(v: Vector3) -> float:
	return track.terrain.height(Vector2(v.x, v.z)) if track.terrain else v.y - 18.0


var _board_mats := {}
const SPONSOR_ART := ["paperrally", "plasmora", "marblix", "polyform", "reposhelf"]


## The printed board art, lit evenly (the wall's own shadow would otherwise leave it dark).
func _board_material(art: String) -> StandardMaterial3D:
	if not _board_mats.has(art):
		var m := Scenery.decal_material("res://assets/sponsors/%s_billboard.png" % art).duplicate() as StandardMaterial3D
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.9, 0.88, 0.84)
		m.emission_enabled = false
		_board_mats[art] = m
	return _board_mats[art]


## Large sponsor boards on the arena-facing wall under the stands (straight sections only; nothing is built on the outside,
## which is never seen). They carry the game's own printed artwork (Paper Rally, Plasmora, Marblix, Polyform, Reposhelf).
func _sponsor_boards(a: Vector2, z: Vector2, n: Vector2, seg: int, base_y: float) -> void:
	var length := a.distance_to(z)
	var count := int(length / 34.0)
	if count < 1:
		return
	var inward := Vector3(-n.x, 0.0, -n.y)
	var along := Vector3(z.x - a.x, 0.0, z.y - a.y).normalized()
	for k in count:
		var centre2 := a.lerp(z, (float(k) + 0.5) / float(count))
		var ground := 1000.0
		for t in 5:
			var q := centre2 - Vector2(along.x, along.z) * 9.0 + Vector2(along.x, along.z) * 4.5 * float(t) - n * 1.0
			ground = minf(ground, track.terrain.height(q) if track.terrain else base_y - 8.0)
		var y0 := ground - 0.4   # stands a little into the floor so it never hovers
		var y1 := minf(y0 + 9.0, base_y + 1.0)
		var h := y1 - y0
		if h < 3.0:
			continue
		var art: String = SPONSOR_ART[(seg + k * 2) % SPONSOR_ART.size()]
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(h * 2.0, h)
		quad.mesh = qm
		quad.material_override = _board_material(art)
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		quad.basis = Basis(Vector3.UP.cross(inward).normalized(), Vector3.UP, inward)
		quad.position = Vector3(centre2.x, (y0 + y1) * 0.5, centre2.y) + inward * 0.2
		add_child(quad)


## True when a ground point lies on or close beside the Joker lane (it measures sideways from the nearest road point).
func _on_joker_lane(p: Vector2, margin: float) -> bool:
	if track.joker.is_empty():
		return false
	var best := 0
	var bd := INF
	for i in track.pts.size():
		var d := p.distance_squared_to(track.pts[i])
		if d < bd:
			bd = d
			best = i
	var band := track.joker_band(track.dist[best])
	if is_nan(band.x):
		return false
	var lat := (p - track.pts[best]).dot(track.nrm[best])
	return lat > band.x - margin and lat < band.y + margin


func _bleachers(b: PaperKit.Builder, station: float) -> void:
	var pt := _at(station, 1.0, 12.0)
	if _on_joker_lane(pt.p, 14.0):
		pt = _at(station, -1.0, 12.0)
		if _on_joker_lane(pt.p, 14.0):
			return
	var xf := _frame(pt)
	var stand := PropLib.place(self, "grandstand", xf, material)
	if stand != null:
		_add_far(stand, 0.01, FAR_PROP_DISTANCE)
		for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			var w := xf * Vector3(x, 0.0, 2.5)
			solids.append([Vector2(w.x, w.z), 2.8])
		return
	_solid_line(xf, 10.0, 2.6, 0.0)
	for tier in 4:
		b.box(Vector3(0, 0.5 + tier * 0.55, tier * 1.0), Vector3(10.0, 0.4, 1.0), xf, Color("#b6b9bd"))
		for seat in 9:
			if (tier + seat) % 3 != 0:
				b.box(Vector3(-4.0 + seat, 0.95 + tier * 0.55, tier * 1.0), Vector3(0.45, 0.5, 0.4), xf, [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a")][(tier + seat) % 4])


## Beyond this distance a placed model draws as a copy without its small triangles (seat and spectator detail, ladder rungs): a grandstand
## drops from about 17,800 triangles to 7,200 and a floodlight mast from 1,440 to 720, with the same shape and colours.
const FAR_PROP_DISTANCE := 85.0


func _add_far(near: MeshInstance3D, min_area: float, dist: float) -> void:
	if near.mesh == null or near.mesh.get_surface_count() != 1:
		return
	var lite := Pieces.area_lod(near.mesh, min_area)
	if lite == near.mesh:
		return
	near.visibility_range_end = dist
	var far := MeshInstance3D.new()
	far.mesh = lite
	far.material_override = near.material_override
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = dist
	if scenery:
		scenery.set_detail_pair(near, far, near.mesh.get_aabb().merge(lite.get_aabb()), dist)
	near.get_parent().add_child(far)
	far.transform = near.transform


func _floodlights(b: PaperKit.Builder) -> void:
	var stadium: bool = bool(def.get("rx", {}).get("stadium", false))
	var n := 24 if stadium else (6 if def.has("rx") else 3)
	var placed: Array[Vector2] = []
	for k in n:
		var s := track.length * (float(k) + 0.5) / n
		var fside := 1.0 if k % 2 == 0 else -1.0
		var pt := _at(s, fside, 14.0)
		# Where the lap folds back on itself (hairpins, tight infields) neighbouring masts would stand almost together: one lights both stretches.
		var too_close := false
		for q: Vector2 in placed:
			if q.distance_to(pt.p) < (58.0 if stadium else 40.0):
				too_close = true
				break
		if too_close:
			continue
		placed.append(pt.p)
		# Turn the tower so its lamp bank (-z face) looks at the road, not along it.
		var toward: Vector2 = (track.pts[pt.i]-pt.p).normalized()
		var xf := Transform3D(Basis.looking_at(Vector3(toward.x, 0.0, toward.y), Vector3.UP), _frame(pt).origin)
		_solid_line(xf, 1.0, 0.9)
		var mast := PropLib.place(self, "floodlight", xf, material)
		if mast == null:
			_floodlight_paper(b, xf)
		else:
			_add_far(mast, 0.02, FAR_PROP_DISTANCE)
		if night and LightHalo.enabled():
			var fh := LightHalo.make(Color("#fff0c8"), 11.0, 0.42)
			add_child(fh)
			_lit_nodes.append(fh)
			fh.global_position = xf * Vector3(0, 16.5, -0.6)
		if night:
			# A real light from the lamp bank, and a pool of light on the ground toward the road.
			var fl := OmniLight3D.new()
			fl.light_color = Color("#fff0c8")
			fl.light_energy = 2.2 if stadium else 1.35
			fl.omni_range = 46.0 if stadium else 24.0
			fl.omni_attenuation = 1.1
			fl.shadow_enabled = false
			Stage.fade_far_light(fl, 75.0, 20.0)
			add_child(fl)
			fl.global_position = xf * Vector3(0, 13.0, -9.0)   # out over the track, where the lamp bank is aimed
			_lit_nodes.append(fl)
			var fpool := MeshInstance3D.new()
			var fq := PlaneMesh.new()
			fq.size = Vector2(46.0, 46.0)
			fpool.mesh = fq
			var fpm := StandardMaterial3D.new()
			fpm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fpm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			fpm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fpm.albedo_texture = _pool_texture()
			fpm.albedo_color = Color(1.0, 0.94, 0.82, 0.24)
			fpm.render_priority = 4
			fpm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			fpool.material_override = fpm
			fpool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fpool)
			var pool_c: Vector2 = track.pts[pt.i] + (pt.p - track.pts[pt.i]).normalized() * 2.0   # on the track, a little toward the tower
			fpool.global_position = Vector3(pool_c.x, Stage.ROAD_Y + track.road_h_i(pt.i) + 0.14, pool_c.y)
			_lit_nodes.append(fpool)



## Fallback when assets/props/floodlight.glb is missing.
func _floodlight_paper(b: PaperKit.Builder, xf: Transform3D) -> void:
	for lx in [-0.5, 0.5]:
		for lz in [-0.5, 0.5]:
			b.box(Vector3(lx, 8.0, lz), Vector3(0.12, 16.0, 0.12), xf, Color("#8a8f96"))
	for h in 4:
		b.box(Vector3(0, 3.0 + h * 4.0, 0), Vector3(1.3, 0.08, 1.3), xf, Color("#8a8f96"))
	var steel := Color("#787e80")
	for bay in 4:
		var y := bay*4.
		for side: float in [-.5,.5]:
			_beam(b,xf,Vector3(side,y,-.50),Vector3(side,y+4.,.50),.065,steel)
	for rail: float in [-.22,.22]:
		b.box(Vector3(rail,7.8,.63),Vector3(.055,15.6,.055),xf,steel)
	for rung in 33:
		b.box(Vector3(0,.35+rung*.46,.63),Vector3(.46,.05,.055),xf,steel)
	b.box(Vector3(0,15.12,0),Vector3(2.72,.15,1.84),xf,steel)
	for side: float in [-1,1]:
		b.box(Vector3(side*1.29,15.6,0),Vector3(.065,.94,.065),xf,steel)
		b.box(Vector3(side*1.29,16.06,0),Vector3(.065,.065,1.8),xf,steel)
	b.box(Vector3(0, 16.5, 0), Vector3(3.2, 1.0, 0.5), xf, Color("#4a4e54"))
	for h in 6:
		b.box(Vector3(-1.3 + h * 0.52, 16.5, -0.3), Vector3(0.36, 0.5, 0.1), xf, Color("#fff2c4"), Color(-1, 0, 0), night)


## Night: lamp masts along the main straight (the run into and out of the start line), each throwing a
## warm pool of light on the tarmac.
func _track_lights(b: PaperKit.Builder) -> void:
	var first_s := 90.0
	if not track.corners.is_empty():
		first_s = clampf(float(track.corners[0].s0) - 12.0, 60.0, 260.0)
	var last_s := track.length - 70.0
	if not track.corners.is_empty():
		last_s = maxf(float(track.corners[-1].s1) + 12.0, track.length - 260.0)
	var stations: Array = []
	var s := 8.0
	while s < first_s:
		stations.append(s)
		s += 34.0
	s = last_s
	while s < track.length - 6.0:
		stations.append(s)
		s += 34.0
	if bool(def.get("rx", {}).get("stadium", false)):
		# A floodlit arena: lamp masts the whole way round the lap, clear of tunnels, bridges and the flyover.
		stations.clear()
		var ls := 20.0
		while ls < track.length - 10.0:
			if not track.tunnel_at(ls, 14.0) and track.bridge_at(ls, 18.0).is_empty() and not track.on_stacked_span(ls, 22.0):
				# Skip a lamp mast that would stand within 30 m of one already placed on another stretch of the lap.
				var crowded := false
				var here: Vector2 = _at(ls, 1.0, 1.4).p
				for prev: float in stations:
					if _at(prev, 1.0, 1.4).p.distance_to(here) < 30.0 and absf(prev - ls) > 60.0:
						crowded = true
						break
				if not crowded:
					stations.append(ls)
			ls += 46.0
	var pool_tex := _pool_texture()
	for k in stations.size():
		var st: float = stations[k]
		var side := 1.0 if k % 2 == 0 else -1.0
		var pt := _at(st, side, 1.4)
		var xf := _frame(pt)
		var i: int = pt.i
		# Mast, arm over the road and a lamp head.
		b.box(Vector3(0, 4.5, 0), Vector3(0.22, 9.0, 0.22), xf, Color("#6a6e75"))
		# The arm must reach over the road: work out which local side faces the road centre.
		var inward := -Vector2(pt.n.x, pt.n.y) * side
		var toward := signf(xf.basis.x.dot(Vector3(inward.x, 0.0, inward.y)))
		if toward == 0.0:
			toward = 1.0
		b.box(Vector3(0, 9.0, 0), Vector3(0.18, 0.18, 0.18), xf, Color("#6a6e75"))
		var head := Vector3(toward * 3.4, 9.0, 0)
		b.box(Vector3(toward * 1.7, 9.0, 0), Vector3(3.4, 0.14, 0.14), xf, Color("#6a6e75"))
		b.box(head, Vector3(0.9, 0.18, 0.5), xf, Color("#fff2c4"), Color(-1, 0, 0), true)
		solids.append([pt.p, 0.4])
		if LightHalo.enabled():
			var hh := LightHalo.street(Color("#dfeaff"), 9.0 + 0.1, 8.5, 0.42)
			add_child(hh)
			_lit_nodes.append(hh)
			hh.global_position = xf * head + Vector3(0, -0.2, 0)
		# Pool of light on the road under the head.
		var c: Vector2 = track.pts[i]
		var pool := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(12.0, 24.0)
		pool.mesh = q
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.albedo_texture = pool_tex
		pm.albedo_color = Color(0.86, 0.92, 1.0, 0.12)   # cool white floodlight against the warm village lamps
		pm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		pm.no_depth_test = false
		pool.material_override = pm
		# The light column itself, from the lamp head down to the road, visible in rain, mist and dust.
		if LightHalo.enabled() and night:
			var col := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.25
			cm.bottom_radius = 5.0
			cm.height = 9.0
			cm.radial_segments = 12
			cm.rings = 1
			cm.cap_top = false
			cm.cap_bottom = false
			col.mesh = cm
			var colm := ShaderMaterial.new()
			colm.shader = preload("res://shaders/beam_cone.gdshader")
			colm.set_shader_parameter("col", Vector3(0.86, 0.92, 1.0))
			colm.set_shader_parameter("k", 0.18)
			col.material_override = colm
			col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(col)
			_lit_nodes.append(col)
			col.global_position = xf * head + Vector3(0, -4.5, 0)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pool)
		_lit_nodes.append(pool)
		var under: Vector2 = pt.p + inward * 3.4
		lamps.append(under)
		lamp_heads.append(xf * head)
		var lamp := SpotLight3D.new()
		add_child(lamp)
		lamp.position = xf * head - Vector3.UP*.25
		var target := Vector3(under.x,track.road_h_i(i),under.y)
		lamp.basis = Basis.looking_at(lamp.position.direction_to(target),Vector3.RIGHT)
		lamp.light_color = Color("#daeaff")
		lamp.light_energy = 2.2
		lamp.spot_angle = 58.
		lamp.spot_range = 21.
		lamp.spot_attenuation = 1.4
		Stage.configure_local_light(lamp)
		_lit_nodes.append(lamp)
		pool.position = Vector3(under.x, track.road_h_i(i) + 0.3, under.y)
		pool.rotation.y = atan2(track.tang[i].x, track.tang[i].y) + PI * 0.5


func _pool_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.3, 0.3, 0.3, 0.35), Color(0, 0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


# --- kit props -------------------------------------------------------------------------------------

func _containers(b: PaperKit.Builder) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var cols := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a"), Color("#7a5a40")]
	for k in 9:
		var s := track.length * (0.36 + rng.randf() * 0.55)
		var pt := _at(s, 1.0 if k % 2 == 0 else -1.0, 9.0 + rng.randf() * 6.0)
		var xf := _frame(pt, rng.randf_range(-0.12, 0.12))
		var stack := 1 + rng.randi() % 3
		_solid_line(xf, 6.1 if k % 3 else 12.2, 1.4)
		for h in stack:
			b.box(Vector3(0, 1.3 + h * 2.62, 0), Vector3(2.5, 2.6, 6.1 if k % 3 else 12.2), xf, cols[(k + h) % cols.size()])
			for rib in 5:
				b.box(Vector3(1.27, 1.3 + h * 2.62, -2.4 + rib * 1.2), Vector3(0.04, 2.3, 0.12), xf, Color("#3a3a3e"))


func _monument_arch(b: PaperKit.Builder, station: float) -> void:
	var i := track.index_at(station)
	var xf := Transform3D(Basis(Vector3.UP, track.heading_at(i)), Vector3(track.pts[i].x, track.elev[i], track.pts[i].y))
	var hw := track.road_half_width(station)
	var stone := Color("#bdb8ae")
	for side in [-1.0, 1.0]:
		b.box(Vector3(side * (hw + 2.2), 6.0, 0), Vector3(4.0, 12.0, 3.0), xf, stone, Color("#cdc8bd"))
		var cw := xf * Vector3(side * (hw + 2.2), 0, 0)
		solids.append([Vector2(cw.x, cw.z), 2.2])
	b.box(Vector3(0, 12.2, 0), Vector3(hw * 2.0 + 8.4, 3.0, 3.4), xf, stone, Color("#cdc8bd"))
	b.box(Vector3(0, 14.2, 0), Vector3(hw * 2.0 + 3.0, 1.2, 3.8), xf, Color("#a64b37"))


func _campervans(b: PaperKit.Builder) -> void:
	var cols := [Color("#efe3c8"), Color("#e8b04a"), Color("#3f6fa8")]
	for k in 4:
		var pt := _at(track.length * (0.08 + k * 0.22), 1.0 if k % 2 == 0 else -1.0, 16.0 + k * 2.0)
		var xf := _frame(pt, 0.4 * k)
		b.box(Vector3(0, 1.4, 0), Vector3(2.3, 2.8, 5.8), xf, cols[k % 3])
		_solid_line(xf, 6.4, 1.3)
		for wx in [-1.2, 1.2]:
			for wz in [-2.0, 2.0]:
				b.box(Vector3(wx, 0.45, wz), Vector3(0.3, 0.9, 0.9), xf, Color("#26262a"))
		for side_w in [-1.18, 1.18]:
			b.box(Vector3(side_w, 1.9, 0.4), Vector3(0.06, 0.7, 2.0), xf, Color("#4f7487"))
		b.box(Vector3(0, 1.1, -3.0), Vector3(2.2, 1.6, 1.2), xf, cols[k % 3].darkened(0.1))
		b.box(Vector3(0, 2.0, -3.62), Vector3(1.8, 0.7, 0.06), xf, Color("#4f7487"))
		b.box(Vector3(0, 2.9, 0), Vector3(2.0, 0.14, 4.6), xf, Color("#d8ccb0"))


func _mining_relics(b: PaperKit.Builder) -> void:
	# Piles of cut quarry blocks.
	for k in 4:
		var pt := _at(track.length * (0.15 + k * 0.2), -1.0 if k % 2 == 0 else 1.0, 14.0)
		var xf := _frame(pt, 0.7 * k)
		var blocks := [Vector3(-1.3, 0.8, 0), Vector3(1.3, 0.8, 0), Vector3(0, 2.4, 0), Vector3(-1.3, 0.8, 2.6), Vector3(1.3, 0.8, 2.6)]
		for bi in blocks.size():
			b.box(blocks[bi], Vector3(2.4, 1.6, 2.4), xf, Color("#9a6a50") if bi % 2 == 0 else Color("#8a5c44"))
		_solid_line(xf, 5.0, 2.2, 1.0)


# --- video screens -----------------------------------------------------------------------------------

## What the broadcast drone films, shown on trackside video screens so the player sees why it is there. One small camera on the
## drone draws into a low-resolution texture a few times a second, and only while a screen is close enough to be read. Race of
## Champions has a ring of big screens; other circuits get one beside the first corner, where the drone circles.
const SCREEN_LAYER := 1 << 19   # the screens live on their own layer so the drone camera never films them (no feedback loop)
var _gimbal: Node3D
var _feed_vp: SubViewport
var _feed_cam: Camera3D
var _feed_mat: StandardMaterial3D
var _screens: Array[Vector3] = []
var _feed_t := 0.0


func _video_screens() -> void:
	if _gimbal == null:
		return
	var spots: Array = []   # [position, face_toward, width]
	if bool(def.get("rx", {}).get("stadium", false)):
		var bounds := Rect2(track.pts[0], Vector2.ZERO)
		for pt in track.pts:
			bounds = bounds.expand(pt)
		var centre := bounds.get_center()
		var half := bounds.size * 0.5 + Vector2(46, 46)
		for sx: float in [-1.0, 1.0]:
			spots.append([centre + Vector2(sx * (half.x - 9.0), 0.0), centre, 15.0])
		for sz: float in [-1.0, 1.0]:
			for k: float in [-0.6, 0.0, 0.6]:
				spots.append([centre + Vector2(k * (half.x - 30.0), sz * (half.y - 9.0)), centre, 12.0])
	elif not track.corners.is_empty():
		var s: float = track.dist[int(track.corners[0].apex)] - 14.0
		var best := {}
		var best_c := -1.0
		for side: float in [1.0, -1.0]:
			var pt := _at(s, side, 9.0)
			var c := track.clearance(pt.p)
			if _beside_joker(pt.p) or _on_joker_lane(pt.p, 14.0) or track.tunnel_at(s, 20.0):
				continue
			if c > best_c:
				best_c = c
				best = pt
		if not best.is_empty():
			spots.append([best.p, track.pts[best.i], 9.0])
	if spots.is_empty():
		return
	var live := Settings.fx_level() >= 1 and bool(Settings.g("drone_screen"))
	_feed_mat = StandardMaterial3D.new()
	_feed_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_feed_mat.albedo_color = Color("#27343b")
	if live:
		_feed_vp = SubViewport.new()
		_feed_vp.size = Vector2i(320, 180)
		_feed_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_feed_vp.msaa_3d = Viewport.MSAA_DISABLED
		_feed_vp.positional_shadow_atlas_size = 0
		_feed_vp.gui_disable_input = true
		add_child(_feed_vp)
		_feed_cam = Camera3D.new()
		_feed_cam.fov = 52.0
		_feed_cam.near = 0.4
		_feed_cam.far = 260.0
		_feed_cam.cull_mask = 0xFFFFF & ~SCREEN_LAYER
		_feed_vp.add_child(_feed_cam)
		_feed_cam.current = true
		_feed_mat.albedo_color = Color.WHITE
		_feed_mat.albedo_texture = _feed_vp.get_texture()
	var sb := PaperKit.Builder.new(41)
	for spot: Array in spots:
		_build_screen(sb, spot[0], spot[1], float(spot[2]))
	var frame := MeshInstance3D.new()
	frame.mesh = sb.mesh()
	frame.material_override = material
	add_child(frame)


func _build_screen(sb: PaperKit.Builder, p: Vector2, face: Vector2, w: float) -> void:
	var h := w * 9.0 / 16.0
	var y := (track.terrain.height(p) + 0.1) if track.terrain else 0.0
	var yaw := atan2(face.x - p.x, face.y - p.y)
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y))
	var leg := 2.4 + w * 0.12
	var steel := Color("#6a6e75")
	var dark := Color("#1d1f23")
	for sx: float in [-0.32, 0.32]:
		sb.box(Vector3(sx * w, leg * 0.5, -0.2), Vector3(0.45, leg, 0.45), xf, steel)
		sb.box(Vector3(sx * w, 0.15, -0.2), Vector3(1.3, 0.3, 1.3), xf, Color("#4b4f56"))
		var wp := xf * Vector3(sx * w, 0.0, -0.2)
		solids.append([Vector2(wp.x, wp.z), 0.9, "rx"])
	sb.box(Vector3(0, leg + h * 0.5, 0), Vector3(w + 0.9, h + 0.9, 0.5), xf, dark)
	sb.box(Vector3(0, leg + h + 0.7, -0.1), Vector3(w + 1.3, 0.3, 0.8), xf, steel)
	sb.box(Vector3(0, leg + h * 0.5, -0.6), Vector3(w * 0.9, 0.35, 0.5), xf, steel)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	quad.mesh = qm
	quad.material_override = _feed_mat
	quad.layers = SCREEN_LAYER
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, leg + h * 0.5, 0.26))
	add_child(quad)
	var tag := Label3D.new()
	tag.text = "LIVE  DRONE CAM"
	tag.font = PaperTheme.font()
	tag.font_size = 48
	tag.pixel_size = w * 0.00075
	tag.modulate = Color("#f7f0e0")
	tag.outline_modulate = Color("#1d1f23")
	tag.outline_size = 10
	tag.shaded = false
	tag.double_sided = false
	tag.layers = SCREEN_LAYER
	tag.transform = xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5 + w * 0.1 + w * 0.12, leg + h - h * 0.08, 0.32))
	add_child(tag)
	var dot := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(w * 0.03, w * 0.03, 0.02)
	dot.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = Color("#ff3b30")
	dot.material_override = dmat
	dot.layers = SCREEN_LAYER
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dot.transform = xf * Transform3D(Basis.IDENTITY, Vector3(-w * 0.5 + w * 0.055, leg + h - h * 0.08, 0.32))
	add_child(dot)
	_anim.append({"node": dot, "kind": "rec", "phase": float(_screens.size()) * 0.37})
	_screens.append(xf * Vector3(0, leg + h * 0.5, 0))


var _keepout: Array[Rect2] = []   # ground the landmarks stand on: trackside props avoid it


func _in_keepout(q: Vector2) -> bool:
	for r: Rect2 in _keepout:
		if r.has_point(q):
			return true
	return false


## Circuit landmarks from the circuit's "props" list: {"kind": "hall"|"chimney", "p": [x, z]} in the circuit's own coordinates.
func _landmarks(b: PaperKit.Builder, rx: Dictionary) -> void:
	var rx_scale := RxBuilder.autoscale(rx.verts, float(rx.length))
	for pr: Dictionary in rx.get("props", []):
		var pp := Vector2(float(pr.p[0]), float(pr.p[1])) * rx_scale
		match str(pr.kind):
			"chimney":
				_chimney(b, pp, 1.0)
			"hall":
				_brick_hall(b, pp, float(pr.w), float(pr.d), float(pr.h))


## A long brick power-station hall with a ridge roof, a row of tall windows on both long faces and a chimney at each corner.
func _brick_hall(b: PaperKit.Builder, c: Vector2, w: float, d: float, h: float) -> void:
	_keepout.append(Rect2(c.x - w * 0.5 - 6.0, c.y - d * 0.5 - 6.0, w + 12.0, d + 12.0))
	var base := INF
	for ox: float in [-0.5, 0.5]:
		for oz: float in [-0.5, 0.5]:
			base = minf(base, track.terrain.height(c + Vector2(ox * w, oz * d)) if track.terrain else 0.0)
	var I := Transform3D(Basis.IDENTITY, Vector3(c.x, base, c.y))
	var blender_hall := PropLib.mesh("turbine_hall")
	if blender_hall != null:
		_blender_hall(b, blender_hall, c, base, w, d, h)
		return
	var brick := Color("#b8644a")
	var dark := Color("#6e3426")
	var glass := Color("#4f7487")
	b.box(Vector3(0, h * 0.5 - 4.0, 0), Vector3(w, h + 8.0, d), I, brick)
	b.box(Vector3(0, h + 0.9, 0), Vector3(w + 1.2, 1.8, d + 1.2), I, dark)
	b.box(Vector3(0, h + 2.6, 0), Vector3(w * 0.96, 2.2, d * 0.5), I, brick.darkened(0.12))
	var bays := int(w / 7.0)
	for k in bays:
		var x := -w * 0.5 + (float(k) + 0.5) * w / float(bays)
		for sz: float in [-1.0, 1.0]:
			b.box(Vector3(x, h * 0.55, sz * (d * 0.5 + 0.04)), Vector3(2.4, h * 0.6, 0.12), I, glass, Color(-1, 0, 0), night)
			b.box(Vector3(x, h * 0.25, sz * (d * 0.5 + 0.1)), Vector3(3.0, 0.4, 0.2), I, dark)
	for ox: float in [-0.5, 0.5]:
		for oz: float in [-0.5, 0.5]:
			_chimney(b, c + Vector2((ox * w) + (-3.5 if ox > 0.0 else 3.5), (oz * d) + (-3.5 if oz > 0.0 else 3.5)), 0.72)
	var along := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(c.x, base, c.y))   # local z runs along the hall
	_solid_line(along, w, d * 0.5)


## The Blender-built hall (tools/blender/make_landmarks.py, authored 150 x 22 x 13 m): brick body with arched slot windows,
## stone bands, a glazed lantern and a fluted cream chimney on each end tower. Scaled to the circuit's hall rectangle.
const HALL_AUTHORED := Vector3(150.0, 13.0, 22.0)   # width, height, depth it was modelled at
const HALL_CHIMNEY_TOP := 13.0 + 8.0 + 30.0 + 2.6   # crown height at the authored size


func _blender_hall(b: PaperKit.Builder, m: ArrayMesh, c: Vector2, base: float, w: float, d: float, h: float) -> void:
	var sc := Vector3(w / HALL_AUTHORED.x, h / HALL_AUTHORED.y, d / HALL_AUTHORED.z)
	var xf := Transform3D(Basis.from_scale(sc), Vector3(c.x, base, c.y))
	# Brick (neutral mid-tone in the glb) takes the old-red-brick tile, cream stone the stained-plaster tile; dark steel, glass and lit panes stay plain paper.
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	# Without the tile (Low graphics) the neutral mid-tone would read as sand, so paint an average red-brick colour instead.
	var flat_red := Color(1.0, 0.5, 0.42, 1.0) if Settings.fx_level() < 1 else Color.WHITE
	var brick_m := ArrayMesh.new()
	var stone_m := ArrayMesh.new()
	var glass_m := ArrayMesh.new()
	var bv := PackedVector3Array(); var bn := PackedVector3Array(); var bc := PackedColorArray()
	var sv := PackedVector3Array(); var sn := PackedVector3Array(); var sc_ := PackedColorArray()
	var gv := PackedVector3Array(); var gn := PackedVector3Array(); var gc := PackedColorArray()
	for t in range(0, vs.size() - 2, 3):
		var col := cs[t]
		var is_brick := col.a > 0.3 and col.r > 0.25 and col.r > 1.35 * col.g
		var stone := not is_brick and col.a > 0.3 and col.g > 0.3 and col.b > 0.15
		for k in 3:
			if is_brick:
				bv.append(vs[t + k]); bn.append(ns[t + k]); bc.append(flat_red * cs[t + k] if flat_red != Color.WHITE else cs[t + k])
			elif stone:
				sv.append(vs[t + k]); sn.append(ns[t + k]); sc_.append(cs[t + k])
			else:
				gv.append(vs[t + k]); gn.append(ns[t + k]); gc.append(cs[t + k])
	for pair in [[bv, bn, bc, brick_m], [sv, sn, sc_, stone_m], [gv, gn, gc, glass_m]]:
		if (pair[0] as PackedVector3Array).is_empty():
			continue
		var a2 := []
		a2.resize(Mesh.ARRAY_MAX)
		a2[Mesh.ARRAY_VERTEX] = pair[0]
		a2[Mesh.ARRAY_NORMAL] = pair[1]
		a2[Mesh.ARRAY_COLOR] = pair[2]
		(pair[3] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	_hall_brick_b.add_mesh(brick_m, xf)
	_stone_b.add_mesh(stone_m, xf)
	_glass_b.add_mesh(glass_m, xf)
	for sx: float in [-1.0, 1.0]:
		var p := Vector2(c.x + sx * (w * 0.5 - 6.5 * sc.x), c.y)
		var top := HALL_CHIMNEY_TOP * sc.y
		var lamp := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.8, 0.8, 0.8)
		lamp.mesh = lm
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.albedo_color = Color("#ff3b30")
		lamp.material_override = lmat
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
		lamp.position = Vector3(p.x, base + top + 0.9, p.y)
		_anim.append({"node": lamp, "kind": "rec", "phase": 0.0 if sx < 0.0 else 0.5})
		solids.append([p, 5.0])
	var along := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(c.x, base, c.y))   # local z runs along the hall
	_solid_line(along, w, d * 0.5)


## A tall brick-and-cream power-station chimney: a tapering stack with dark bands, a flared cap and a blinking red warning light.
func _chimney(b: PaperKit.Builder, p: Vector2, sc: float) -> void:
	var y := track.terrain.height(p) if track.terrain else 0.0
	var I := Transform3D(Basis.IDENTITY, Vector3(p.x, y, p.y))
	var cream := Color("#e9e0cb")
	var band := Color("#3f3a36")
	b.box(Vector3(0, 1.0 * sc, 0), Vector3(10.0, 2.0, 10.0) * sc, I, Color("#a4573f"))
	var h0 := 2.0 * sc
	var segs := 9
	var seg_h := 4.6 * sc
	for k in segs:
		var wd := lerpf(7.2, 4.6, float(k) / float(segs - 1)) * sc
		b.box(Vector3(0, h0 + seg_h * (float(k) + 0.5), 0), Vector3(wd, seg_h, wd), I, cream)
		if k % 3 == 2:
			b.box(Vector3(0, h0 + seg_h * (float(k) + 1.0) - 0.4, 0), Vector3(wd + 0.35, 0.8 * sc, wd + 0.35), I, band)
	var top := h0 + seg_h * float(segs)
	b.box(Vector3(0, top + 0.5, 0), Vector3(5.6, 1.0, 5.6) * sc, I, band)
	var lamp := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.8, 0.8, 0.8) * sc
	lamp.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color("#ff3b30")
	lamp.material_override = lmat
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp)
	lamp.position = Vector3(p.x, y + top + 1.4 * sc, p.y)
	_anim.append({"node": lamp, "kind": "rec", "phase": 0.0})
	solids.append([p, 4.8 * sc])


## Refresh the drone's picture quickly, but only while a screen is actually in view of the player's camera:
## the shared feed costs a second scene render, so it idles whenever every screen is behind the camera or out of range.
## The picture on the big screens: a TV camera a little ahead of the player's car on its left or right, looking back at it, so the
## screen shows this car on this stretch of track (the drone prop still circles the first corner for show). It changes side every
## few seconds, like a director cutting between cameras, and glides to each new position instead of jumping.
var tv_target: Node3D   # the player's car, set by the race
var _tv_pos := Vector3.ZERO
var _tv_side := 1.0
var _tv_cut := 7.0


func _tv_shot(_viewer: Vector3) -> Transform3D:
	var dt := 0.05
	_tv_cut -= dt
	if _tv_cut <= 0.0:
		_tv_cut = randf_range(6.0, 10.0)
		_tv_side = -_tv_side
	var at := _focus
	var fwd := _focus_dir if _focus_dir.length() > 0.1 else Vector3(0, 0, 1)
	var speed := _focus_speed
	if tv_target != null and is_instance_valid(tv_target):
		at = tv_target.global_position
		var f2: Vector2 = tv_target.fwd()
		fwd = Vector3(f2.x, 0.0, f2.y)
		speed = absf(float(tv_target.v_long))
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var ahead := clampf(7.0 + speed * 0.18, 7.0, 15.0)   # further ahead when the car is fast
	var want := at + fwd * ahead + right * _tv_side * 4.5 + Vector3.UP * 2.1
	_tv_pos = want if _tv_pos == Vector3.ZERO else _tv_pos.lerp(want, 0.12)
	var look := at + Vector3.UP * 0.7
	return Transform3D(Basis.looking_at((look - _tv_pos).normalized(), Vector3.UP), _tv_pos)


func _feed_step(delta: float) -> void:
	if _feed_vp == null:
		return
	_feed_t -= delta
	if _feed_t > 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for sp in _screens:
		if sp.distance_to(cam.global_position) > 190.0:
			continue
		var seen := false
		for off: Vector3 in [Vector3.ZERO, Vector3(9, 0, 0), Vector3(-9, 0, 0), Vector3(0, 0, 9), Vector3(0, 0, -9), Vector3(0, 5, 0)]:
			if cam.is_position_in_frustum(sp + off):
				seen = true
				break
		if seen:
			_feed_t = 0.05 if Settings.fx_level() >= 2 else 0.075   # about 20 or 13 pictures a second, up from 4.5
			_feed_cam.global_transform = _tv_shot(cam.global_position)
			_feed_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			return
	_feed_t = 0.1   # nothing in view: look again in a tenth of a second

func _drone() -> void:
	if track.corners.is_empty():
		return
	var c: Dictionary = track.corners[0]
	var ap := int(c.apex)
	var center := Vector3(track.pts[ap].x, track.elev[ap] + 20.0, track.pts[ap].y)
	var drone := Node3D.new()
	var b := PaperKit.Builder.new(9)
	var I := Transform3D()
	var dark := Color("#2b2b2e")
	var grey := Color("#8d9298")
	# Body shell, battery hump, camera gimbal and landing legs.
	b.box(Vector3.ZERO, Vector3(0.7, 0.2, 0.9), I, dark)
	b.box(Vector3(0, 0.14, -0.05), Vector3(0.5, 0.1, 0.5), I, Color("#34343a"))
	b.box(Vector3(0, -0.2, 0.32), Vector3(0.22, 0.2, 0.22), I, grey)
	b.box(Vector3(0, -0.2, 0.46), Vector3(0.13, 0.13, 0.05), I, Color("#9db6c8"))
	b.box(Vector3(0, 0.0, 0.47), Vector3(0.22, 0.07, 0.04), I, Color("#c8553d"), Color(-1, 0, 0), true)
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(sx * 0.2, -0.28, 0.0), Vector3(0.03, 0.3, 0.03), I, dark)
		b.box(Vector3(sx * 0.2, -0.42, 0.0), Vector3(0.04, 0.03, 0.7), I, dark)
	# Four arms to the motor pods.
	for k in 4:
		var sx := 1.0 if k % 2 == 0 else -1.0
		var sz := 1.0 if k < 2 else -1.0
		var arm_len := 0.78
		var ang := atan2(sx, sz)
		b.box(Vector3(sx * 0.4, 0.04, sz * 0.4), Vector3(0.09, 0.07, arm_len), Transform3D(Basis(Vector3.UP, ang), Vector3.ZERO), dark)
		b.box(Vector3(sx * 0.76, 0.06, sz * 0.76), Vector3(0.2, 0.14, 0.2), I, Color("#3a3a42"))
	var body := MeshInstance3D.new()
	body.mesh = b.mesh()
	body.material_override = material
	drone.add_child(body)
	# The camera gimbal under the nose: its view is what the video screens show.
	_gimbal = Node3D.new()
	_gimbal.position = Vector3(0, -0.2, 0.85)
	_gimbal.rotation = Vector3(-0.42, PI, 0.0)   # a Camera3D looks down its own -z: turn it to the drone's nose and tip it down
	drone.add_child(_gimbal)
	# Rotors: two tapered, swept blades on a hub, plus a faint spinning disc so they read as moving.
	var blade := PackedVector2Array([Vector2(0.0, -0.045), Vector2(0.18, -0.05), Vector2(0.46, -0.02), Vector2(0.49, 0.025), Vector2(0.2, 0.06), Vector2(0.0, 0.05)])
	var blade_l := PackedVector2Array()
	for q in blade.size():
		blade_l.append(Vector2(-blade[q].x, -blade[q].y))
	blade_l.reverse()
	var disc_mat := StandardMaterial3D.new()
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.albedo_color = Color(0.85, 0.88, 0.95, 0.13)
	disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for k in 4:
		var rotor := Node3D.new()
		rotor.position = Vector3(0.76 * (1 if k % 2 == 0 else -1), 0.2, 0.76 * (1 if k < 2 else -1))
		var rb := PaperKit.Builder.new(k)
		var lay := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		var tint := Color("#e8453c") if k < 2 else Color("#4a4a52")   # red front, dark rear: the nose reads clearly
		rb.card(blade, lay, tint, {"thick": 0.015, "edge": 0.0, "lip": 0.0})
		rb.card(blade_l, lay, tint, {"thick": 0.015, "edge": 0.0, "lip": 0.0})
		rb.box(Vector3(0, 0.0, 0), Vector3(0.1, 0.07, 0.1), I, grey)
		rb.box(Vector3(0, 0.05, 0), Vector3(0.04, 0.05, 0.04), I, dark)
		var rm := MeshInstance3D.new()
		rm.mesh = rb.mesh()
		rm.material_override = material
		rotor.add_child(rm)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 0.004
		cm.radial_segments = 16
		disc.mesh = cm
		disc.material_override = disc_mat
		disc.position = Vector3(0, 0.02, 0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rotor.add_child(disc)
		drone.add_child(rotor)
		_anim.append({"node": rotor, "kind": "rotor", "dir": 1.0 if k % 2 == 0 else -1.0})
	add_child(drone)
	_anim.append({"node": drone, "kind": "orbit", "center": center, "radius": 28.0, "phase": 0.0, "follow": 0.0, "cool": 0.0, "cur": center + Vector3(28.0, 0, 0)})
