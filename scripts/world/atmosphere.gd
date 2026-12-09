class_name Atmosphere
extends RefCounted
## Ground mist patches (flat, world-fixed), valley mist and sun shafts, drawn as baked soft sprites (tools/blender/make_fx.py) rather than real volumes:
## Compatibility mode on a phone has no volumetric fog, so the look is painted in and played back cheaply.


static func build(stage: Stage) -> void:
	if Settings.fx_level() < 1:
		return
	_fog_banks(stage)
	_sun_shafts(stage)


static func _fog_colour(stage: Stage) -> Color:
	if stage.kind() == "snow":
		return Color("#f2f4f9") if stage.tod < 2 else Color("#39426a")
	if stage.tod >= 2:
		return Color("#3a4268")
	if stage.tod == 1:
		return Color("#f1d9c4")
	return Color("#f1eee6")


static func _fog_banks(stage: Stage) -> void:
	var track: Track = stage.track
	var id := str(stage.def.get("loc_id", ""))
	var misty: bool = stage.kind() == "rain" or stage._morning or stage.tod > 0 or id.begins_with("moor") or id.begins_with("pinewood") or id.begins_with("alpine") or id.begins_with("taiga") or id.begins_with("lakes")
	var density := 0.55 if stage._morning else (0.45 if misty else 0.25)
	var count := (26 if misty else 10) + (10 if Settings.fx_level() >= 2 else 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(stage.def.get("seed", 1)) + 4242
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < count and tries < count * 14:
		tries += 1
		var s := rng.randf_range(0.0, track.length)
		var i := track.index_at(s)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var lateral := rng.randf_range(30.0, 130.0)
		var p: Vector2 = track.pts[i] + track.nrm[i] * side * lateral
		var ground: float = track.terrain.height(p)
		if track.overlaps_water(p, 4.0) and stage.is_coastal():
			continue
		var road_y: float = track.road_h_i(i)
		# Valleys and low ground: banks lie below the road or in a hollow, never up on a ridge above it.
		if ground > road_y + 1.5:
			continue
		var w := rng.randf_range(90.0, 170.0)
		var d := w * rng.randf_range(0.6, 1.0)
		spots.append(Transform3D(Basis.from_scale(Vector3(w, d, 1.0)), Vector3(p.x, ground + rng.randf_range(1.6, 2.6), p.y)))
	if spots.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = spots.size()
	for k in spots.size():
		mm.set_instance_transform(k, spots[k])
		mm.set_instance_custom_data(k, Color(rng.randf(), 0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fx_mist.gdshader")
	mat.set_shader_parameter("mist", preload("res://assets/textures/fx_mist.png"))
	mat.set_shader_parameter("col", _fog_colour(stage))
	mat.set_shader_parameter("density", density)
	var mi := MultiMeshInstance3D.new()
	mi.name = "FogBanks"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(track.bounds().position.x * Vector3.RIGHT + Vector3(0, -50, track.bounds().position.y), Vector3(track.bounds().size.x, 300, track.bounds().size.y))
	stage.add_child(mi)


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
	mat.set_shader_parameter("intensity", 0.2 if strong else 0.12)
	mat.set_shader_parameter("near_fade", 12.0)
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
