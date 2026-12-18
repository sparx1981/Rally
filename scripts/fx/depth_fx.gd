class_name DepthFx
extends Node
## Depth effects (Settings > Graphics > Depth effects): occlusion, aerial perspective and (level 2) depth of field, drawn by one
## full-screen quad parented to the race camera that reads the scene's depth. Off by default; High and above only.
## Level 0 off, 1 occlusion + haze, 2 also depth of field.

const SHADER := preload("res://shaders/depth_fx.gdshader")
var _cam: Camera3D
var _target: Node3D
var _stage: Stage
var _quad: MeshInstance3D
var _mat: ShaderMaterial
var _level := -1
var _ink := false


func setup(cam: Camera3D, target: Node3D, stage: Stage) -> void:
	_cam = cam
	_target = target
	_stage = stage
	_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	_quad.mesh = qm
	_quad.extra_cull_margin = 16384.0
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(_quad)
	_quad.position = Vector3(0, 0, -1)
	apply(int(Settings.g("depth_fx")))


static func wanted() -> int:
	return int(Settings.g("depth_fx")) if Settings.fx_level() >= 2 else 0


static func ink_wanted() -> bool:
	return Settings.fx_level() >= 2 and bool(Settings.g("ink_lines"))


func apply(level: int) -> void:
	level = level if Settings.fx_level() >= 2 else 0
	var ink := ink_wanted()
	if level == _level and ink == _ink:
		return
	_level = level
	_ink = ink
	_quad.visible = level > 0 or ink
	if level <= 0 and not ink:
		return
	var sh := Shader.new()
	sh.code = SHADER.code.replace("//DEFINES", ("#define FX_DOF\n" if level >= 2 and not OS.has_feature("android") else "") + ("#define FX_INK\n" if ink else ""))
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.render_priority = -127   # before the transparent things, so particles, glass and glows stay crisp on top
	_mat.set_shader_parameter("cam_far", _cam.far)
	if level <= 0:
		_mat.set_shader_parameter("ao_amount", 0.0)   # outlines and layer shadows only
		_mat.set_shader_parameter("haze_max", 0.0)
	if ink:
		_mat.set_shader_parameter("ink_amt", 0.75)
		_mat.set_shader_parameter("layer_amt", 0.38)
	_quad.material_override = _mat


func _process(_delta: float) -> void:
	if (_level <= 0 and not _ink) or _mat == null or _cam == null:
		return
	var mounted := ChaseCamera.is_mounted((_cam as ChaseCamera).view_index()) if _cam is ChaseCamera else false
	_quad.visible = not mounted
	if mounted:
		return
	_mat.set_shader_parameter("cam_far", _cam.far)
	_mat.set_shader_parameter("dof_max_px", 10.0 if int(Settings.g("tilt_shift")) < 2 else 14.0)
	if _target != null and is_instance_valid(_target):
		var target_view := _cam.global_transform.affine_inverse() * (_target.global_position + Vector3.UP * 0.55)
		_mat.set_shader_parameter("focus_dist", maxf(-target_view.z, 2.0))
	if _stage != null and _stage.env != null:
		var fog := _stage.env.fog_light_color
		_mat.set_shader_parameter("haze_col", fog.lerp(Color(0.62, 0.72, 0.88), 0.4))
	if _ink and _stage != null and _stage.key_light != null:
		# Which way the light comes from on screen: the layer shadows fall away from it. Fainter in the dim light of night.
		var to_sun := _stage.key_light.global_basis.z
		var sx := to_sun.dot(_cam.global_basis.x)
		var sy := -to_sun.dot(_cam.global_basis.y)
		var v := Vector2(sx, sy)
		v = v.normalized() if v.length() > 0.2 else Vector2(-0.6, -0.8)
		_mat.set_shader_parameter("sun_dir", v)
		_mat.set_shader_parameter("layer_amt", 0.38 * (0.45 if _stage.tod == 2 else 1.0))
		_mat.set_shader_parameter("ink_amt", 0.75 * (0.6 if _stage.tod == 2 else 1.0))
