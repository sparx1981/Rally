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
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am
	_mat.shader = preload("res://shaders/windscreen_weather.gdshader")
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
	_mat.set_shader_parameter("clock", _clock)
	if car != null and dust > 0.0:
		# dust builds on the glass faster at speed
		_dust_t += delta * (0.4 + clampf(car.speed() / 40.0, 0.0, 1.0))
	if _dir == 0.0:
		_age += delta
		_wait -= delta
		if _wait <= 0.0 and (rain > 0.0 or (dust > 0.0 and _dust_t > 12.0)):
			_dir = 1.0 if _wip < 0.0 else -1.0
			_start = _wip
			_age = 0.0
			if rain <= 0.0:
				_dust_t = 0.0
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
