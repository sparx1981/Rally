class_name Atmosphere
extends RefCounted
## Local valley fog and baked sun shafts for the Compatibility renderer.


static func build(stage: Stage) -> void:
	if Settings.fx_level() < 1:
		return
	stage._make_fog_banks()
	_sun_shafts(stage)


static func _sun_shafts(stage: Stage) -> void:
	if stage.kind() != "dry" or stage.tod >= 2 or stage.key_light == null:
		return
	var track: Track = stage.track
	var sun: Vector3 = stage.key_light.global_transform.basis.z   # towards the sun
	if sun.y > 0.85 or sun.y < 0.05:
		return
	var y_axis := sun.normalized()
	var x_axis := y_axis.cross(Vector3.UP).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	var strong := stage._morning or stage.tod == 1
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def.get("seed", 1)) + 777
	var count := 9 if Settings.fx_level() >= 2 else 6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = count * 2
	for k in count:
		var s := rng.randf_range(60.0, track.length - 60.0)
		var i := track.index_at(s)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var p: Vector2 = track.pts[i] + track.nrm[i] * side * rng.randf_range(22.0, 70.0)
		var base := Vector3(p.x, track.terrain.height(p), p.y)
		var w := rng.randf_range(9.0, 18.0)
		var h := rng.randf_range(30.0, 46.0)
		# Two crossed planes, so a shaft reads from any side rather than vanishing edge-on.
		mm.set_instance_transform(k * 2, Transform3D(Basis(x_axis * w, y_axis * h, z_axis), base + y_axis * h * 0.5))
		mm.set_instance_transform(k * 2 + 1, Transform3D(Basis(z_axis * w, y_axis * h, -x_axis), base + y_axis * h * 0.5))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fx_glow.gdshader")
	mat.set_shader_parameter("tex", preload("res://assets/textures/fx_shaft.png"))
	mat.set_shader_parameter("tint", Color("#ffe2b0") if strong else Color("#fff1d2"))
	mat.set_shader_parameter("intensity", 0.055 if strong else 0.04)
	mat.set_shader_parameter("near_fade", 27.0)
	mat.set_shader_parameter("shimmer", 0.3)
	mat.set_shader_parameter("far_fade", 260.0)
	mat.set_shader_parameter("look_down_fade", 1.0)
	var mi := MultiMeshInstance3D.new()
	mi.name = "SunShafts"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(track.bounds().position.x * Vector3.RIGHT + Vector3(0, -50, track.bounds().position.y), Vector3(track.bounds().size.x, 300, track.bounds().size.y))
	stage.add_child(mi)
