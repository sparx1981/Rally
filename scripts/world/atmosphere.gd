class_name Atmosphere
extends RefCounted
## Local valley fog (cloud shafts are integrated in sky.gdshader) for the Compatibility renderer.


static func build(stage: Stage) -> void:
	if Settings.fx_level() < 1:
		return
	stage.weather_parts._make_fog_banks()
