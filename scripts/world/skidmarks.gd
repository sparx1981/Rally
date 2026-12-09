class_name SkidMarks
extends MultiMeshInstance3D
## Tyre marks: short dark strips laid behind the rear wheels on hard cornering, sliding and heavy
## braking. A fixed ring of instances, so old marks are recycled and the cost never grows.

const MAX_MARKS := 1500   # marks last across several laps before being recycled
const SNOW_MARKS := 3200  # pressed snow tracks are laid all the time, so the ring is larger
var snow := false
var light: DirectionalLight3D
var _tone_t := 0.0
const WIN_HALF := 48.0   # the depth map covers 96 m around the player
const MAP_PX := 1024
var focus: Node3D
var targets: Array = []   # materials (road, ground) that shade the pressed tracks
var _depth_vp: SubViewport
var _depth_cam: Camera3D
const SEG := 0.7

const WET_RUN := 16.0
var _wet_left := {} # metres of water carried by each rear tyre
var _previous := {}
var _clock := 0.0
var _ink := ShaderMaterial.new()
var _next := 0
var _last := {}   # key (car id + wheel) -> Vector3 last point


func setup(col: Color, snowy := false, dirt_col := Color(0, 0, 0, 0)) -> void:
	snow = snowy
	if dirt_col.a > 0.0:
		# Soft earth: the same pressed-track drawing as snow, in the road's own colour, darker in the trough.
		_ink.set_shader_parameter("soft_col", Vector3(dirt_col.r, dirt_col.g, dirt_col.b))
		_ink.set_shader_parameter("soft_trough", Vector3(0.62, 0.58, 0.55))
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	_ink.shader = preload("res://shaders/tyre_marks.gdshader")
	_ink.render_priority = 2   # after the road and its surface overlays, whatever order the camera sorts them in
	_ink.set_shader_parameter("rubber", col)
	_ink.set_shader_parameter("tread_tex", preload("res://assets/textures/fx_tread.png"))
	pm.material = _ink
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = pm
	multimesh.instance_count = SNOW_MARKS if snow else MAX_MARKS
	_ink.set_shader_parameter("snow", snow)
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if snow and (bool(Settings.g("snow_depth")) or dirt_col.a > 0.0):
		_build_depth_rig()


## A top-down camera that sees only the track writers and fills the depth map the road and ground shaders read.
func _build_depth_rig() -> void:
	_depth_vp = SubViewport.new()
	_depth_vp.size = Vector2i(MAP_PX, MAP_PX)
	_depth_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_depth_vp.msaa_3d = Viewport.MSAA_DISABLED
	_depth_vp.own_world_3d = false
	add_child(_depth_vp)
	_depth_cam = Camera3D.new()
	_depth_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_depth_cam.size = WIN_HALF * 2.0
	_depth_cam.near = 1.0
	_depth_cam.far = 140.0
	_depth_cam.cull_mask = 1 << 20
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_depth_cam.environment = env
	_depth_vp.add_child(_depth_cam)
	_depth_cam.rotation_degrees = Vector3(-90, 0, 0)
	var writer := MultiMeshInstance3D.new()
	writer.multimesh = multimesh
	writer.layers = 1 << 20
	writer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wm := ShaderMaterial.new()
	wm.shader = preload("res://shaders/track_write.gdshader")
	writer.material_override = wm
	add_child(writer)
	writer.extra_cull_margin = 4000.0


## Call once the road and ground materials exist.
func attach_targets(mats: Array) -> void:
	targets = mats
	if _depth_vp == null:
		return
	for m: ShaderMaterial in targets:
		m.set_shader_parameter("track_map", _depth_vp.get_texture())


func _update_depth_window() -> void:
	if _depth_cam == null or focus == null:
		return
	var step := WIN_HALF * 2.0 / float(MAP_PX)
	var cx := floorf(focus.global_position.x / step) * step
	var cz := floorf(focus.global_position.z / step) * step
	_depth_cam.global_position = Vector3(cx, 60.0, cz)
	var win := Vector4(cx, cz, WIN_HALF, 1.0)
	for m: ShaderMaterial in targets:
		m.set_shader_parameter("track_win", win)
	_ink.set_shader_parameter("win", win)


func advance(seconds: float) -> void:
	_update_depth_window()
	_clock += seconds
	_ink.set_shader_parameter("clock_s", _clock)
	_tone_t -= seconds
	if light != null and _tone_t <= 0.0:
		_tone_t = 0.5
		var e := clampf(0.62 + 0.6 * light.light_energy, 0.7, 1.15)
		var tone_c := Color(light.light_color.r * e, light.light_color.g * e, light.light_color.b * e)
		if snow:
			_ink.set_shader_parameter("sun_dir", light.global_transform.basis.z)
			_ink.set_shader_parameter("tone", tone_c)
		Puffs.set_light(light.global_transform.basis.z, tone_c)


## Call each frame per car. marking = whether the tyres are scrubbing hard right now.
func feed(car: Car, marking: bool) -> void:
	var f := Vector3(sin(car.h), 0, cos(car.h))
	var r := Vector3(cos(car.h), 0, -sin(car.h))
	for side: float in [-1.0, 1.0]:
		var key := "%d_%d" % [car.get_instance_id(), int(side)]
		var wheel := Vector3(car.pos.x, car.y, car.pos.y) - f * (car.half_len - 0.8) + r * side * (car.half_wid - 0.25)
		var xz := Vector2(wheel.x, wheel.z)
		var previous: Vector2 = _previous.get(key, xz)
		var travel := previous.distance_to(xz)
		_previous[key] = xz
		if travel > 4.0 or car.airborne:
			_last.erase(key)
			_wet_left.erase(key)
			continue
		if not marking and not car.in_water and not _wet_left.has(key):
			_last.erase(key)
			continue
		var hit := car.track.project(xz, car.track_i)
		if car.track.inside_ford(xz, hit[1]):
			_wet_left[key] = WET_RUN
			_last.erase(key)
			continue
		var wet := maxf(0.0, float(_wet_left.get(key, 0.0)) - travel)
		if wet > 0.0:
			_wet_left[key] = wet
		elif _wet_left.has(key):
			_wet_left.erase(key)
		if not marking and wet <= 0.0:
			_last.erase(key)
			continue
		var p := wheel
		p.y = car.track.surface_height(xz, hit[1], hit[2]) + (Stage.ROAD_Y if absf(hit[2]) <= car.track.width * 0.5 else 0.0) + 0.025
		if not _last.has(key):
			_last[key] = p
			continue
		var a: Vector3 = _last[key]
		var d = p - a
		if d.length() < SEG:
			continue
		var mid = (a + p) * 0.5
		var dir = d.normalized()
		var basis := Basis(Vector3(dir.z, 0, -dir.x).normalized() * (0.62 if snow else lerpf(0.17,0.34,maxf(car.slip,wet/WET_RUN))), Vector3.UP, dir * d.length())
		multimesh.set_instance_custom_data(_next, Color(wet / WET_RUN, _clock, 1.0 if wet > 0.0 else 0.0, 0.0))
		multimesh.set_instance_transform(_next, Transform3D(basis, mid))
		_next = (_next + 1) % multimesh.instance_count
		multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, _next if _next > 0 else multimesh.instance_count)
		_last[key] = p
