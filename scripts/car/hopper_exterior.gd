extends MeshInstance3D
## Sandhopper exterior kit. Reuse the stage material and original steering chains.
var hubs: Array[MeshInstance3D] = []
var paint: Color
var finish_key := "hopper_exterior"
var kit_prefix := "hopper_exterior_"
var kit_name := "Sandhopper"

func setup(wheels: Array, flips: Array, mat: Material, colour: Color, cutoff: float) -> void:
	name = kit_name + "Chassis"
	paint = colour
	if mat is ShaderMaterial:
		if not mat.has_meta(finish_key):
			var finish := ShaderMaterial.new()
			mat.set_meta(finish_key, finish)
			sync_finish(mat)
		mat = mat.get_meta(finish_key)
	material_override = mat
	visibility_range_end = cutoff
	for i in wheels.size():
		var hub := MeshInstance3D.new()
		hub.name = kit_name + "Trim"
		hub.material_override = mat
		hub.visibility_range_end = cutoff
		hub.rotation.y = PI if flips[i] else 0.0
		wheels[i].get_child(0).add_child(hub)
		hubs.append(hub)
	_refresh("preset")
	Settings.changed.connect(_refresh)


func _refresh(key: String) -> void:
	if key not in ["preset", "base_preset"]:
		return
	var tier := str(Settings.g("base_preset"))
	if tier not in ["low", "medium", "high", "ultra"]:
		tier = "medium"
	if material_override is ShaderMaterial:
		var finish := material_override as ShaderMaterial
		var prefix := "res://assets/textures/" + kit_prefix + tier
		finish.set_shader_parameter("hopper_color", load(prefix + "_color.png"))
		finish.set_shader_parameter("hopper_detail", load(prefix + "_detail.png") if tier in ["high","ultra"] else null)
		finish.set_shader_parameter("hopper_relief", {"high":.55,"ultra":.85}.get(tier,0.0))
	var scene := load("res://assets/props/%s%s.glb" % [kit_prefix,tier]) as PackedScene
	if scene == null:
		return
	var source := scene.instantiate()
	_build_parts(source)
	source.free()


func _build_parts(source: Node) -> void:
	mesh = _prepare((source.find_child("Chassis", true, false) as MeshInstance3D).mesh)
	var wheel := _prepare((source.find_child("WheelTrim", true, false) as MeshInstance3D).mesh)
	for hub in hubs:
		hub.mesh = wheel


func _prepare(original: Mesh) -> ArrayMesh:
	# Blender vertex colours are linear. UV2.x = 1 enables exterior lighting
	# without sampling the unrelated body atlas. Leave UV0 for the custom bake.
	var arrays := original.surface_get_arrays(0)
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for i in tags.size():
		if is_equal_approx(roundf(tags[i].y * 10.0), 1.0):
			colours[i] = paint
	arrays[Mesh.ARRAY_COLOR] = colours
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func sync_finish(source: ShaderMaterial) -> void:
	for key in ["hopper_exterior", "fleet_exterior"]:
		_sync_variant(source, key)


static func _sync_variant(source: ShaderMaterial, key: String) -> void:
	if not source.has_meta(key):
		return
	var finish: ShaderMaterial = source.get_meta(key)
	if finish.shader == null or finish.get_meta("base_shader") != source.shader:
		var shader := Shader.new()
		shader.code = source.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define HOPPER\n#define HOPPER_EXTERIOR")
		finish.shader = shader
		finish.set_meta("base_shader", source.shader)
	for uniform_info in source.shader.get_shader_uniform_list():
		finish.set_shader_parameter(uniform_info.name, source.get_shader_parameter(uniform_info.name))
