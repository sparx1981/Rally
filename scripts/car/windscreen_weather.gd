class_name WindscreenWeather
extends MeshInstance3D
## Rain, dust and a wiper on the cockpit windscreen. It is a second sheet lying on the same glass as the cracks, so
## drops, trails and the wiper all follow the glass's own angle. Shown only in the cockpit and bonnet-mounted views.

const SWEEP := 2.2          # radians, left stop to right stop
const OMEGA := 2.75         # radians per second

var car: Car
var rain := 0.0
var dust := 0.0
var _mat := ShaderMaterial.new()
var _clock := 0.0
var _wip := -1.1
var _start := -1.1
var _dir := 0.0             # +1 sweeping right, -1 sweeping left, 0 parked
var _age := 99.0
var _wait := 1.0
var _dust_t := 0.0
var _phase := 0.0
var _dust_level := 0.0
var _wet := 0.0
var cold := false          # a snow or winter stage: the glass frosts over when the car is slow and clears as it warms up
var _frost := 0.55
var _air_t := 0.0          # seconds until the sky colour on the glass is read again
static var _painted: Shader
const FROST_RATE := 0.011   # per second while the car is slow: about a minute from clear glass to full frost (it was 0.03, under half a minute)


## The glass shader for the current settings: painted drops, or drops that really bend the view ("glass_bend"). Bending needs a copy of
## the whole picture every frame, which is slow on a phone.
static func shader_now() -> Shader:
	var bending := preload("res://shaders/windscreen_weather.gdshader")
	if bool(Settings.g("glass_bend")):
		return bending
	if _painted == null:
		_painted = Shader.new()
		_painted.code = bending.code.replace("//DEFINES", "#define PAINTED")
	return _painted


func setup(screen: Dictionary, rain_amount: float, dust_amount: float, dust_color: Color) -> void:
	rain = rain_amount
	dust = dust_amount
	var o: Vector3 = screen["o"]
	var ex: Vector3 = screen["ex"]
	var ey: Vector3 = screen["ey"]
	var w := ex.length()
	var h := ey.length()
	var nrm := ex.normalized().cross(ey.normalized()).normalized()
	if nrm.dot(Vector3(screen["head"]) - (o + ex * 0.5 + ey * 0.5)) < 0.0:
		nrm = -nrm
	var n := nrm * 0.0035
	var verts := PackedVector3Array([o + n, o + ex + n, o + ex + ey + n, o + ey + n])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	# UV is the frame mask. UV2 stores signed side and physical coordinates
	# so droplets stay round across a raked window. Zero marks the front.
	var local_uv := PackedVector2Array()
	local_uv.resize(4)
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
	for pane: PackedVector3Array in screen.get("sides", []):
		var side := signf(pane[0].x)
		var steps := 6 if screen.canopy else 3
		for row in steps + 1:
			var v := float(row) / steps
			var rear := pane[0].lerp(pane[3], v)
			var front := pane[1].lerp(pane[2], v)
			for column in steps + 1:
				var u := float(column) / steps
				var pt := rear.lerp(front, u)
				var bow := .035 * sin(PI * u) * sin(PI * v) if screen.canopy else 0.0
				pt.x -= side * (.0035 + bow)
				var idx := verts.size()
				verts.append(pt)
				uvs.append(Vector2(u, v))
				local_uv.append(Vector2(side * (2.0 + pt.z - pane[0].z), pt.y - pane[0].y))
				if row and column:
					var prev := idx - steps - 1
					indices.append_array(PackedInt32Array([prev-1, prev, idx, prev-1, idx, idx-1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = local_uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am
	_mat.shader = shader_now()
	_mat.render_priority = 9
	_mat.set_shader_parameter("glass", Vector2(w, h))
	_mat.set_shader_parameter("ex_dir", ex.normalized())
	_mat.set_shader_parameter("ey_dir", ey.normalized())
	_mat.set_shader_parameter("pivot", Vector2(w * 0.5, -0.16))
	_mat.set_shader_parameter("rain", rain)
	_mat.set_shader_parameter("dust", dust)
	_mat.set_shader_parameter("dust_col", dust_color)
	_mat.set_shader_parameter("regrow", 1.5 if rain > 0.0 else 12.0)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_air_t -= delta
	if _air_t <= 0.0 and car != null and car.stage != null:
		_air_t = 0.5
		var sky := car.stage.env.fog_light_color
		_mat.set_shader_parameter("air", Vector3(sky.r, sky.g, sky.b))
	_mat.set_shader_parameter("clock", _clock)
	if rain > 0.0:
		# wetness builds when it rains and the runners stream faster the faster the car goes
		var spd := clampf(car.speed() / 40.0, 0.0, 1.0) if car != null else 0.0
		_wet = move_toward(_wet, rain * (0.55 + 0.45 * spd), delta * 0.5)
		_phase += delta * (0.6 + 1.4 * _wet) * (0.5 + 0.8 * spd)
		_mat.set_shader_parameter("phase", _phase)
		_mat.set_shader_parameter("rain", maxf(_wet, 0.35 * rain))
	var sp01 := clampf(car.speed() / 40.0, 0.0, 1.0) if car != null else 0.0
	_mat.set_shader_parameter("spd01", sp01)
	if cold:
		# Starts frosted on a cold morning; the demister clears it while the car runs, and it creeps back when stopped.
		if sp01 > 0.2:
			_frost = maxf(0.0, _frost - delta * (0.010 + 0.022 * sp01))
		else:
			_frost = minf(0.7, _frost + delta * FROST_RATE)
		_mat.set_shader_parameter("frost", _frost)
	if car != null and dust > 0.0:
		# dust gathers on the glass, faster the faster the car goes, and the wiper clears it
		_dust_t += delta * (0.4 + sp01)
		_dust_level = clampf(_dust_level + delta * (0.012 + 0.03 * sp01), 0.0, 1.0)
		_mat.set_shader_parameter("dust", dust * (0.12 + 0.88 * _dust_level))
	if _dir == 0.0:
		_age += delta
		_wait -= delta
		if _wait <= 0.0 and (rain > 0.0 or (dust > 0.0 and (_dust_t > 12.0 or _dust_level > 0.85))):
			_dir = 1.0 if _wip < 0.0 else -1.0
			_start = _wip
			_age = 0.0
			if rain <= 0.0:
				_dust_t = 0.0
				_dust_level = 0.15
	else:
		_wip += _dir * OMEGA * delta
		if (_dir > 0.0 and _wip >= SWEEP * 0.5) or (_dir < 0.0 and _wip <= -SWEEP * 0.5):
			_wip = clampf(_wip, -SWEEP * 0.5, SWEEP * 0.5)
			_dir = 0.0
			_age = 0.0
			_wait = 1.1 if rain > 0.0 else 18.0
	_mat.set_shader_parameter("wip", _wip)
	_mat.set_shader_parameter("wip_start", _start)
	_mat.set_shader_parameter("wip_age", _age)
	_mat.set_shader_parameter("blade_on", 1.0 if (_dir != 0.0 or _age < 0.5 or rain > 0.0) else 0.0)


func state_text() -> String:
	return "visible=%s wet=%.2f dust=%.2f wiper_age=%.1f" % [str(visible), _wet, _dust_level, _age]


## Ice creeping in from the edges of the glass: 0 clear, 1 heavily frosted. For cold stages.
func set_frost(amount: float) -> void:
	_mat.set_shader_parameter("frost", clampf(amount, 0.0, 1.0))


## The weather turned: rain builds on the glass and the dust is washed away as it does.
func set_rain_amount(t: float) -> void:
	rain = clampf(t, 0.0, 1.0)
	_mat.set_shader_parameter("regrow", 1.5 if rain > 0.0 else 12.0)
	if t > 0.0:
		dust = maxf(0.0, dust * (1.0 - t * 0.02))
