class_name StageWeather
extends RefCounted
## What falls, drifts and flies: rain, snow, leaves, mist, birds, thunderstorms and ripples on puddles.

var stage: Stage
var _wind_leaves: CPUParticles3D
var birds: Birds
var _ripples: Array = []


func _init(for_stage: Stage) -> void:
	stage = for_stage


## Gentle ambient life near the camera: dust and pollen motes in dry weather, light flurries on snowy stages that
## are not actually snowing. (Autumn already has falling leaves.)
func _make_ambient() -> void:
	var snowy_loc: bool = str(stage.def.get("loc_id", "")) in ["alpine", "lakes", "taiga"]
	var raining: bool = stage.kind() == "rain"
	var snowing: bool = stage.kind() == "snow"
	if raining or snowing or not stage.weather_fx or Settings.fx_level() < 1:
		return
	var p := CPUParticles3D.new()
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)   # fine dust specks (they were flake-sized)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.45) if snowy_loc else Color(1.0, 0.92, 0.7, 0.35)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.mesh = q
	p.amount = roundi(lerpf(10.0, 30.0, float(Settings.g("particles"))))   # occasional, not a flurry
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 3.0, 18)
	p.direction = Vector3(1, -0.1, 0.4)
	p.spread = 70.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.2, -0.25 if snowy_loc else 0.04, 0.1)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0 if snowy_loc else 0.8
	p.position = Vector3(0, 2.0, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = RenderLayers.SMALL_LAYER
	stage.weather_fx.add_child(p)
	p.emitting = true


## Autumn: dry leaves gusting across the road around the camera, tumbling as they go.
func _make_leaves() -> void:
	var lp := CPUParticles3D.new()
	lp.local_coords = false
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	# A leaf: a pointed oval cut from paper.
	var leaf := PackedVector2Array()
	for k in 10:
		var a := TAU * k / 10.0
		leaf.append(Vector2(cos(a) * 0.11, sin(a) * 0.17 * (1.0 + 0.35 * signf(sin(a)) * absf(sin(a)))))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in leaf.size():
		var a0 := leaf[k]
		var a1 := leaf[(k + 1) % leaf.size()]
		st.set_normal(Vector3(0, 0, 1))
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(a1.x, a1.y, 0))
		st.add_vertex(Vector3(a0.x, a0.y, 0))
	var lm := st.commit()
	lm.surface_set_material(0, mat)
	lp.mesh = lm
	lp.amount = roundi(lerpf(24.0, 75.0, float(Settings.g("particles"))))
	lp.lifetime = 5.0
	lp.preprocess = 5.0
	lp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	lp.emission_box_extents = Vector3(28, 0.8, 28)
	lp.position = Vector3(0, 1.1, 0)
	lp.direction = Vector3(1.0, 0.1, 0.35)
	lp.spread = 35.0
	lp.initial_velocity_min = 2.5
	lp.initial_velocity_max = 6.0
	lp.gravity = Vector3(0.8, -0.4, 0.25)
	lp.damping_min = 0.2
	lp.damping_max = 0.6
	lp.angular_velocity_min = -320.0
	lp.angular_velocity_max = 320.0
	lp.angle_min = 0.0
	lp.angle_max = 360.0
	lp.scale_amount_min = 0.8
	lp.scale_amount_max = 1.5
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 0.85, 1.0])
	g.colors = PackedColorArray([Color("#c8553d"), Color("#e8a040"), Color("#d0682e"), Color("#a8452e"), Color("#e8c05a")])
	lp.color_initial_ramp = g
	lp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lp.layers = RenderLayers.SMALL_LAYER
	stage.weather_fx.add_child(lp)
	_wind_leaves = lp


func _make_weather(rebuild := false) -> void:
	if stage.weather_fx != null:
		stage.weather_fx.queue_free()
	stage.weather_fx = Node3D.new()
	stage.add_child(stage.weather_fx)
	var kind: String = stage.wx["particles"]
	var amb_env := ""
	var amb_id := str(stage.def.get("loc_id", ""))
	if stage.track.circuit and bool(stage.def.get("rx", {}).get("stadium", false)):
		amb_env = "stadium"
	elif amb_id in ["canyon", "arena"] or str(stage.def.get("id", "")).begins_with("sandstone"):
		amb_env = "desert"
	elif amb_id in ["pinewood", "moor", "taiga", "lakes", "autumn"]:
		amb_env = "forest"
	Sfx.set_ambience(kind, amb_env)
	if stage.def.get("leaves", false):
		_make_leaves()   # they blow about with the weather node, so a change of weather needs new ones
	if (stage.def.get("leaves", false) or (stage.def.loc_id in ["autumn","pinewood"] and kind != "snow")) and not rebuild:
		stage.leaf_litter = LeafLitter.new()
		stage.leaf_litter.name = "LeafLitter"
		stage.add_child(stage.leaf_litter)
		stage.leaf_litter.build(stage.track, int(stage.def.seed))
	if kind == "":
		return
	stage._particles = CPUParticles3D.new()
	stage._particles.local_coords = false
	var qm := QuadMesh.new()
	if kind == "rain":
		qm.size = Vector2(0.05, 1.1)
		var streak := ShaderMaterial.new()
		streak.shader = preload("res://shaders/rain.gdshader")
		streak.set_shader_parameter("dim", _air_dim())
		qm.material = streak
		stage._particles.set_meta("base_amount", 900)
		stage._particles.lifetime = 0.9
		stage._particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		stage._particles.emission_box_extents = Vector3(32, 1, 32)
		stage._particles.direction = Vector3(0.12, -1, 0.05)
		stage._particles.spread = 2.0
		stage._particles.gravity = Vector3.ZERO
		stage._particles.initial_velocity_min = 26.0
		stage._particles.initial_velocity_max = 30.0
		stage._particles.position = Vector3(0, 22, 0)
	else:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/snow.gdshader")
		mat.set_shader_parameter("dim", _air_dim())
		qm.material = mat
		qm.size = Vector2(0.2, 0.2)
		stage._particles.set_meta("base_amount", 700)
		stage._particles.lifetime = 7.0
		stage._particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		stage._particles.emission_box_extents = Vector3(32, 1, 32)
		stage._particles.direction = Vector3(0.3, -1, 0.1)
		stage._particles.spread = 25.0
		stage._particles.gravity = Vector3(0.2, -0.25, 0)
		stage._particles.initial_velocity_min = 2.0
		stage._particles.initial_velocity_max = 3.2
		stage._particles.angular_velocity_min = -200.0
		stage._particles.angular_velocity_max = 200.0
		stage._particles.angle_min = 0.0
		stage._particles.angle_max = 360.0
		stage._particles.scale_amount_min = 0.6
		stage._particles.scale_amount_max = 1.3
		stage._particles.position = Vector3(0, 16, 0)
	stage._particles.mesh = qm
	stage._particles.amount = int(stage._particles.get_meta("base_amount"))
	stage._particles.preprocess = stage._particles.lifetime
	stage._particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage._particles.layers = RenderLayers.SMALL_LAYER
	stage.weather_fx.add_child(stage._particles)


## Rain and snow are drawn unlit, so at dusk and night they are dimmed by hand; drops inside the headlight beam then glow.
func _air_dim() -> float:
	return 0.55 if stage.tod == 2 else (0.82 if stage.tod == 1 else 1.0)


## Isolated banks in wet or dawn valleys. Their spacing is seeded per stage.
func _make_fog_banks() -> void:
	var wet_valley := stage.kind() == "rain" and str(stage.def["loc_id"]) in ["moor", "pinewood", "alpine", "lakes", "autumn", "taiga"]
	if stage.track.rx or stage.coast.is_coastal() or not (stage._morning or wet_valley):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def.seed) + 903
	var s := stage.track.start_s + rng.randf_range(150.0, 310.0)
	var col := Color("#d6dadc") if stage.tod < 2 else Color("#454e66")
	while s < stage.track.finish_s - 80.0:
		var i := stage.track.index_at(s)
		var offset := rng.randf_range(24.0, 40.0)
		var p := stage.track.pts[i] + stage.track.nrm[i] * offset
		var ground := stage.track.terrain.height(p)
		var opposite := stage.track.pts[i] - stage.track.nrm[i] * offset
		var other_ground := stage.track.terrain.height(opposite)
		if other_ground < ground:
			p = opposite
			ground = other_ground
		if stage.track.bridge_at(s, 12.0).is_empty():
			var radius := Vector3(rng.randf_range(18.0, 33.0), rng.randf_range(4.8, 7.0), rng.randf_range(18.0, 33.0))
			var centre := Vector3(p.x, ground + radius.y * 0.48, p.y)
			_add_mist(s, centre, radius, col, rng.randf(), false)
			# Overlap the softer road volumes around bends and over crests.
			# Keep the seeded roadside banks in their original locations.
			var count := 5 if stage.def.loc_id == "moor" else 3
			for j in count:
				var station := s + 55.0 * j
				if station > stage.track.finish_s - 65.0:
					break
				if stage.track.tunnel_at(station, 40.0) or not stage.track.bridge_at(station, 12.0).is_empty():
					continue
				var road := stage.track.point_at(station)
				var origin := Vector3(road.x, stage.track.road_h(station) + 1.2, road.y)
				_add_mist(station, origin, Vector3(54, 11, 54), col, 0.0, true)
			s += rng.randf_range(740.0, 1080.0)
		else:
			s += 95.0


func _add_mist(station: float, centre: Vector3, radius: Vector3, col: Color, variation: float, road_mist: bool) -> void:
	var box := BoxMesh.new()
	box.size = radius * 2.0
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/mist.gdshader")
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("seed", variation)
	m.set_shader_parameter("road_mist", road_mist)
	m.render_priority = -20
	var mi := MeshInstance3D.new()
	mi.name = ("RoadMist%d" if road_mist else "ValleyFogBank%d") % roundi(station)
	mi.mesh = box
	mi.material_override = m
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	stage.add_child(mi)


func _make_birds() -> void:
	birds = Birds.new()
	birds.name = "Birds"
	stage.add_child(birds)
	birds.setup(stage.track, stage.paper_mat, int(stage.def["seed"]), stage.wx["kind"] == "rain", stage.def["loc_id"])


var _storm_next := 9.0
var _flash := 0.0
var _thunder_in := -1.0
var _base_key := 0.0


## Storm stages: now and then a flash lights the sky and the scene, and thunder rolls in a little later.
func _update_storm(dt: float) -> void:
	if stage.key_light == null:
		return
	var stormy := stage.kind() == "rain" and Settings.fx_level() >= 1
	if not stormy and _flash <= 0.0 and _thunder_in < 0.0:
		return   # a flash already under way still fades out if the rain clears during it
	if stormy:
		_storm_next -= dt
	if stormy and _storm_next <= 0.0 and _flash <= 0.0:
		_storm_next = randf_range(9.0, 24.0)
		_flash = 1.0
		_thunder_in = randf_range(0.8, 3.2)
		_base_key = stage.key_light.light_energy
		_spawn_bolt()
	if _thunder_in >= 0.0:
		_thunder_in -= dt
		if _thunder_in < 0.0:
			Sfx.play("thud", -3.0, 0.42)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 3.2)
		# Two quick pulses.
		var pulse := _flash * (0.6 + 0.4 * sin(_flash * 22.0))
		if stage._sky_mat:
			stage._sky_mat.set_shader_parameter("flash", pulse)
		stage.key_light.light_energy = maxf(_base_key, 0.0) + pulse * 1.6
		stage.env.ambient_light_energy = float(stage.wx.amb_e) * 0.95 + pulse * 0.6
		if _flash <= 0.0:
			if stage._sky_mat:
				stage._sky_mat.set_shader_parameter("flash", 0.0)
			stage.key_light.light_energy = _base_key
			stage.env.ambient_light_energy = float(stage.wx.amb_e) * 0.95


## A visible bolt in the sky ahead, somewhere in the camera's view, with the flash.
func _spawn_bolt(fixed_yaw := 99.0) -> LightningBolt:
	var cam := stage.get_viewport().get_camera_3d()
	if cam == null:
		return null
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.35:
		# Looking nearly straight down (the high camera): "ahead" on the ground is the top of the picture. Without this the
		# direction collapsed to nothing and the bolt landed right on the car.
		fwd = cam.global_basis.y
		fwd.y = 0.0
	fwd = fwd.normalized()
	var yaw := randf_range(-0.55, 0.55) if fixed_yaw > 90.0 else fixed_yaw
	var dir := fwd.rotated(Vector3.UP, yaw)
	# Always a long way off: a strike near the road is vanishingly unlikely and looks wrong, so the foot of the bolt sits
	# 260 to 430 m away, on the real ground there (not at the camera's height, which could float or sink on hills).
	var dist := randf_range(260.0, 430.0)
	var ground_p := cam.global_position + dir * dist
	ground_p.y = stage.track.terrain.height(Vector2(ground_p.x, ground_p.z)) if stage.track != null and stage.track.terrain != null else cam.global_position.y - 4.0
	var top := ground_p + Vector3(randf_range(-40.0, 40.0), randf_range(180.0, 240.0), randf_range(-40.0, 40.0))
	return LightningBolt.strike(stage, cam.global_position, top, ground_p, randi())


## Rain on puddles: expanding rings on the nearest few.
func _update_ripples(focus: Vector3) -> void:
	if stage.kind() != "rain" or Settings.fx_level() < 1 or stage._puddle_pts.is_empty():
		return
	if _ripples.is_empty():
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		rm.albedo_color = Color(1, 1, 1, 0.5)
		rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		for i in 14:
			var ring := MeshInstance3D.new()
			var rmesh := TorusMesh.new()
			rmesh.inner_radius = 0.9
			rmesh.outer_radius = 1.0
			rmesh.rings = 14
			rmesh.ring_segments = 3
			ring.mesh = rmesh
			ring.material_override = rm.duplicate()
			ring.scale = Vector3(0.01, 0.01, 0.01)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stage.add_child(ring)
			_ripples.append({"node": ring, "t": randf() * 1.4, "puddle": null})
	for r: Dictionary in _ripples:
		r.t = float(r.t) + stage.get_process_delta_time()
		if float(r.t) > 1.4 or r.puddle == null:
			r.t = randf() * 0.2
			var pick: MeshInstance3D = stage._puddle_pts[randi() % stage._puddle_pts.size()]
			if pick.global_position.distance_to(focus) < 45.0:
				r.puddle = pick
				var ring: MeshInstance3D = r.node
				ring.global_position = pick.global_position + Vector3(randf_range(-0.5, 0.5), 0.03, randf_range(-0.5, 0.5)) * pick.scale.x
			else:
				r.puddle = null
		if r.puddle != null:
			var ring2: MeshInstance3D = r.node
			var k := float(r.t) / 1.4
			var rad := lerpf(0.08, 0.55, k) * (r.puddle as MeshInstance3D).scale.x
			ring2.scale = Vector3(rad, 1.0, rad)
			(ring2.material_override as StandardMaterial3D).albedo_color.a = (1.0 - k) * 0.55
		else:
			(r.node as MeshInstance3D).scale = Vector3(0.001, 0.001, 0.001)
