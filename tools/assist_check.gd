extends "res://scripts/main.gd"
## Prints the planned corner speeds and what auto braking / Track Assist would say at a few speeds.
func _run_shot() -> void:
	Game.stage_index = int(_shot.get("stage", 116))
	await _start_race()
	for frame in 10:
		await get_tree().process_frame
	var da: DriverAssist = race.driver_assist
	var tr: Track = race.stage.track
	print("AC corners=", tr.corners.size(), " length=", tr.length, " decel=%.1f" % da.brake_decel)
	for ci in mini(8, tr.corners.size()):
		var c: Dictionary = tr.corners[ci]
		var s0 := float(c["s0"])
		var ia := tr.index_at((s0 + float(c["s1"])) * 0.5)
		var text := "AC corner %d s0=%.0f mid: plan=%.1f optimum=%.1f line=%.1f m |" % [ci, s0, da.plan[ia], da.optimum[ia], da.line[ia]]
		for d in [100.0, 40.0]:
			for v in [20.0, 35.0, 50.0]:
				text += " d%d v%d st=%d b1=%.2f b2=%.2f;" % [int(d), int(v), da.point_state(v, s0 - d), da.brake_for(1, v, s0 - d).x, da.brake_for(2, v, s0 - d).x]
		print(text)
	get_tree().quit()
