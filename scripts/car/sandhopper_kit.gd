extends Node3D
## The car retains the animated pivot and the shared cockpit shader across quality changes.
var fascia := MeshInstance3D.new()
var steering := MeshInstance3D.new()


var finish := ShaderMaterial.new()


func setup(pivot: Node3D, mat: ShaderMaterial) -> void:
	# Compile only the pilot variant with atlas samplers. Retain stage lighting.
	var variant := Shader.new()
	var header := "shader_type spatial;"
	variant.code = mat.shader.code.replace(header, header + "\n#define HOPPER")
	finish.shader = variant
	for u in mat.shader.get_shader_uniform_list():
		finish.set_shader_parameter(u.name, mat.get_shader_parameter(u.name))
	mat.set_meta("hopper_finish", finish)
	fascia.name = "PilotFascia"
	steering.name = "PilotSteering"
	add_child(fascia)
	pivot.add_child(steering)
	for part in [fascia, steering]:
		part.material_override = finish
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_refresh("preset")
	Settings.changed.connect(_refresh)


func _refresh(key: String) -> void:
	if key != "preset" and key != "base_preset":
		return
	var tier := str(Settings.g("base_preset"))
	if tier not in ["low", "medium", "high", "ultra"]:
		tier = "medium"
	var path := "res://assets/textures/hopper_%s_" % tier
	var detailed := tier in ["high", "ultra"]
	finish.set_shader_parameter("hopper_color", load(path + "color.png"))
	finish.set_shader_parameter("hopper_detail", load(path + "detail.png") if detailed else null)
	finish.set_shader_parameter("hopper_relief", {"high": 0.55, "ultra": 0.9}.get(tier, 0.0))
	var scene := load("res://assets/props/hopper_%s.glb" % tier) as PackedScene
	var source := scene.instantiate()
	fascia.mesh = source.get_node("Fascia").mesh
	steering.mesh = source.get_node("Steering").mesh
	source.free()
