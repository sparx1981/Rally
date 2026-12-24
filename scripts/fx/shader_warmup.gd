class_name ShaderWarmup
extends Node3D
## Draws a tiny quad with each lazily used effect shader for a few frames while the loading screen still covers the
## picture, so the graphics driver compiles them now and not at the first crash, skid, splash or puff mid-race.
## (In the Compatibility renderer a shader is only compiled the first time something is drawn with it.)

const SHADERS := ["puff", "rain", "tyre_marks", "wake_trail", "windscreen_crack", "windscreen_weather", "vehicle_glass",
	"beam_cone", "track_write", "water", "mist", "contact_shadow"]


## Parents the quads to the camera (so they are always in view) and removes them after `frames` frames.
static func run(camera: Camera3D, car: Car = null, frames := 3) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var w := ShaderWarmup.new()
	w.name = "ShaderWarmup"
	camera.add_child(w)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.04, 0.04)
	var n := 0
	for id: String in SHADERS:
		var sh: Shader = WindscreenWeather.shader_now() if id == "windscreen_weather" else load("res://shaders/%s.gdshader" % id)
		if sh == null:
			continue
		var m := ShaderMaterial.new()
		m.shader = sh
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-0.3 + 0.05 * n, 0.0, -1.2)
		w.add_child(mi)
		n += 1
	if car != null:
		car.warm_lamps(true)   # the lamps light the road, scenery and car with shaders of their own: compile those now too
	GameLog.note("WARMUP", "%d effect shaders and the headlamps drawn for %d frames" % [n, frames])
	var tree := camera.get_tree()
	for i in frames:
		await tree.process_frame
	if car != null and is_instance_valid(car):
		car.warm_lamps(false)
	if is_instance_valid(w):
		w.queue_free()
