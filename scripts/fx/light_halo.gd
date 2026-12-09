class_name LightHalo
extends RefCounted
## Soft additive glow around lamps (headlights, tail lights, street lamps, floodlights, track lamps):
## a cheap stand-in for light scattering in the night air. Switch: Settings > "Light glow".
## Street-style lamps glow downward only: a short bright halo at the lamp head, a soft cone of light
## and a pool on the ground beneath, never a ball of light above the lamp.

static var _tex: GradientTexture2D
const POOL_TEX := preload("res://assets/textures/fx_pool.png")   # baked ground light pool (tools/blender/make_fx.py), alpha = intensity
const CONE_TEX := preload("res://assets/textures/fx_cone.png")   # baked headlight spread, ahead = up the image
static var _spill_mats: Array = []


static func enabled() -> bool:
	return bool(Settings.g("light_halos")) and Settings.fx_level() >= 1


static func _radial() -> GradientTexture2D:
	if _tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.55, 0.55, 0.55, 1), Color(0.14, 0.14, 0.14, 1), Color(0, 0, 0, 1)])
		_tex = GradientTexture2D.new()
		_tex.gradient = g
		_tex.fill = GradientTexture2D.FILL_RADIAL
		_tex.fill_from = Vector2(0.5, 0.5)
		_tex.fill_to = Vector2(1.0, 0.5)
		_tex.width = 128
		_tex.height = 128
	return _tex


static func _material(tex: Texture2D, color: Color, strength: float, billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # the baked textures carry their intensity in alpha
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = Color(color.r * strength, color.g * strength, color.b * strength, 1.0)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 140.0
	m.distance_fade_max_distance = 90.0
	return m


## A round glow that always faces the camera (vehicle lamps, floodlights).
static var _window_mat: StandardMaterial3D


## Window glow: a handful of shared materials, one per kind of light behind the glass (warm lamp, orange firelight,
## cool tube, television blue), each flickering on its own beat so a street of houses never pulses in step.
static var _window_mats: Array = []
const WINDOW_TINTS := [Color(1.0, 0.72, 0.38), Color(1.0, 0.55, 0.22), Color(0.80, 0.90, 1.0), Color(0.45, 0.62, 1.0)]


static func make_window(size: float, kind := 0) -> MeshInstance3D:
	var mi := make(Color("#ffb860"), size, 0.4)
	if _window_mats.is_empty():
		for k in WINDOW_TINTS.size():
			_window_mats.append((mi.material_override as StandardMaterial3D).duplicate())
	mi.material_override = _window_mats[clampi(kind, 0, _window_mats.size() - 1)]
	return mi


static func flicker_windows(t: float) -> void:
	if _window_mats.is_empty():
		return
	for k in _window_mats.size():
		var c: Color = WINDOW_TINTS[k]
		var f: float
		match k:
			1: f = 0.70 + 0.22 * sin(t * 9.1) * sin(t * 2.3 + 1.0) + 0.10 * sin(t * 23.0)     # firelight: restless
			3: f = 0.55 + 0.35 * maxf(0.0, sin(t * 3.7 + 0.5)) + 0.10 * sin(t * 31.0)        # television: scene changes
			2: f = 0.92 + 0.03 * sin(t * 100.0)                                              # tube light: steady with a faint buzz
			_: f = 0.80 + 0.12 * sin(t * 3.1 + float(k)) + 0.05 * sin(t * 7.3)               # lamp: nearly steady
		(_window_mats[k] as StandardMaterial3D).albedo_color = Color(c.r * 0.4 * f, c.g * 0.4 * f, c.b * 0.4 * f, 1.0)
		if k < _spill_mats.size():
			(_spill_mats[k] as StandardMaterial3D).albedo_color = Color(c.r * 0.3 * f, c.g * 0.3 * f, c.b * 0.3 * f, 1.0)


## A soft glow lying flat on the road: lamp light bleeding over a wet or dusty surface. Lies at the node's origin, long axis along z.
static func road_wash(color: Color, width: float, length: float, strength: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	mi.mesh = pm
	var m := _material(POOL_TEX, color, strength, false)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func make(color: Color, size: float, strength := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.material_override = _material(_radial(), color, strength, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Light thrown down from a lamp head: tiny halo at the head, a cone, a pool on the ground.
## The node origin is the lamp head; `drop` is the height of the head above the ground.
static func street(color: Color, drop: float, radius: float, strength := 1.0) -> Node3D:
	var root := Node3D.new()
	var head := make(color, 1.1, strength)
	root.add_child(head)
	# (No cone: a visible wedge reads as a solid when it is close to the camera. An earlier version built one and then
	# never added it, which leaked a node per lamp.)
	var pool := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.2, radius * 2.2)
	pool.mesh = pm
	pool.material_override = _material(POOL_TEX, color, strength * 1.1, false)
	pool.position = Vector3(0, -drop + 0.12, 0)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pool)
	return root


## The spread of a dipped beam on the road ahead of a car (baked cone texture). The node origin is the car's nose; it reaches `length` ahead along +z.
static func beam_pool(color: Color, width: float, length: float, strength: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	mi.mesh = pm
	var m := _material(CONE_TEX, color, strength, false)
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	m.uv1_scale = Vector3(1, -1, 1)
	m.uv1_offset = Vector3(0, 1, 0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Light spilling from a lit window onto the ground in front of it, tinted like the glow behind the glass.
static func window_spill(size: float, kind := 0) -> MeshInstance3D:
	if _spill_mats.is_empty():
		for k in WINDOW_TINTS.size():
			var c: Color = WINDOW_TINTS[k]
			var m := _material(POOL_TEX, c, 0.3, false)
			m.distance_fade_min_distance = 90.0
			m.distance_fade_max_distance = 60.0
			_spill_mats.append(m)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size * 0.8)
	mi.mesh = pm
	mi.material_override = _spill_mats[clampi(kind, 0, _spill_mats.size() - 1)]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static var _beacon_mat: ShaderMaterial


## A lighthouse lamp: a glowing core and two long beams that the caller turns by rotating the "sweep" child (stored in the
## node's "sweep" metadata). The node origin is the lamp.
static func beacon() -> Node3D:
	var root := Node3D.new()
	if enabled():
		root.add_child(make(Color("#ffe9a8"), 7.0, 1.0))
	if _beacon_mat == null:
		_beacon_mat = ShaderMaterial.new()
		_beacon_mat.shader = preload("res://shaders/beam_cone.gdshader")
		_beacon_mat.set_shader_parameter("col", Vector3(1.0, 0.92, 0.65))
		_beacon_mat.set_shader_parameter("k", 0.55)
	var sweep := Node3D.new()
	root.add_child(sweep)
	root.set_meta("sweep", sweep)
	for side in [0.0, PI]:
		var arm := Node3D.new()
		arm.rotation.y = side
		sweep.add_child(arm)
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 9.0
		cm.bottom_radius = 0.3
		cm.height = 150.0
		cm.radial_segments = 10
		cm.rings = 1
		cm.cap_top = false
		cm.cap_bottom = false
		beam.mesh = cm
		beam.material_override = _beacon_mat
		beam.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		beam.position = Vector3(0, 0, 75.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.add_child(beam)
	return root
