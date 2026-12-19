extends Node3D
## The car retains the animated pivot and the shared cockpit shader across quality changes.
var fascia := MeshInstance3D.new()
var steering := MeshInstance3D.new()


var wheel_name := "Steering"
var fixtures: Array[Dictionary] = []


func mount(part: String, center: Vector3, orientation := Basis.IDENTITY) -> void:
	fixtures.append({"part":part, "pose":Transform3D(orientation,center)})


var finish := ShaderMaterial.new()
var wheel_finish := ShaderMaterial.new()


func setup(pivot: Node3D, mat: ShaderMaterial) -> void:
	# Compile only the cockpit variant with atlas samplers. Retain stage lighting.
	var variant := Shader.new()
	var header := "shader_type spatial;"
	variant.code = mat.shader.code.replace(header, header + "\n#define HOPPER")
	finish.shader = variant
	for u in mat.shader.get_shader_uniform_list():
		finish.set_shader_parameter(u.name, mat.get_shader_parameter(u.name))
	mat.set_meta("hopper_finish", finish)
	# Share the shader and the original UV relief, but give the driver-facing
	# surface a continuous map across all of the packed mesh islands.
	wheel_finish = finish.duplicate() as ShaderMaterial
	wheel_finish.set_shader_parameter("wheel_span", 0.448 if wheel_name == "Steering" else 0.384)
	wheel_finish.set_shader_parameter("hopper_color", load("res://assets/textures/wheel_%s.png" % wheel_name))
	mat.set_meta("wheel_finish", wheel_finish)
	fascia.name = "PilotFascia"
	steering.name = "PilotSteering"
	add_child(fascia)
	pivot.add_child(steering)
	for part in [fascia, steering]:
		part.material_override = wheel_finish if part == steering else finish
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh("preset")
	Settings.changed.connect(_refresh)


func _refresh(key: String) -> void:
	if key != "preset" and key != "base_preset":
		return
	var tier := str(Settings.g("base_preset"))
	if tier not in ["low", "medium", "high", "ultra"]:
		tier = "medium"
	if not fixtures.is_empty():
		tier = "fleet_" + tier
	var path := "res://assets/textures/hopper_%s_" % tier
	var quality := tier.trim_prefix("fleet_")
	var detailed := quality in ["high", "ultra"]
	finish.set_shader_parameter("hopper_color", load(path + "color.png"))
	var detail := load(path + "detail.png") if detailed else null
	for material: ShaderMaterial in [finish, wheel_finish]:
		material.set_shader_parameter("hopper_detail", detail)
		material.set_shader_parameter("hopper_relief", {"high": 0.55, "ultra": 0.9}.get(quality, 0.0))
	var scene := load("res://assets/props/hopper_%s.glb" % tier) as PackedScene
	var source := scene.instantiate()
	if fixtures.is_empty():
		fascia.mesh = source.get_node("Fascia").mesh
	else:
		# Batch the fixed fittings. Only the steering mesh moves relative to the cabin.
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in fixtures:
			builder.append_from(source.get_node(item.part).mesh, 0, item.pose)
		fascia.mesh = builder.commit()
	steering.mesh = source.get_node(wheel_name).mesh
	source.free()
