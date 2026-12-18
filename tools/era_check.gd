extends Node
## Drives the same car through the same hard corner with each era preset and checks the era behaviour the presets exist for:
## older cars roll further, unload and lift the inside wheel, and lose grip more gradually; modern cars stay flat.
##   godot --headless --path . res://tools/era_check.tscn

func _ready() -> void:
	var stage := Stage.new()
	add_child(stage)
	stage.build(Catalog.stages()[0], 0)
	var failed := false
	var roll := {}
	var lift := {}
	for preset: String in CarEraProfile.PRESETS:
		var stats: Dictionary = Catalog.cars()[0].duplicate(true)
		stats["era"] = preset
		stats["drive"] = "rwd"
		stats["differential_bias"] = CarEraProfile.PRESETS[preset][("diff_2wd")]
		var car := Car.new()
		car.is_player = true
		add_child(car)
		car.setup(stats, 1, stage, stage.paper_mat)
		car.place_at(stage.track.start_s, 0)
		car.frozen = false
		car.vel = car.fwd() * 24.0
		car.throttle = 0.8
		var peak_roll := 0.0
		var peak_lift := 0.0
		var spin_seen := 0.0
		var min_inside_grip := 1.0
		for tick in 360:
			car.steer = 0.8 if tick > 30 else 0.0
			car.step(Race.FIXED)
			peak_roll = maxf(peak_roll, absf(car._roll_ang))
			for w in 4:
				peak_lift = maxf(peak_lift, car.wheel_lift[w])
				if car.wheel_lift[w] > 0.95 and car.wheel_load[w] > 0.05:   # near full droop the wheel carries (almost) nothing
					failed = true
					push_error("%s: a wheel near full droop still carries load (wheel %d load %.3f lift %.3f)" % [preset, w, car.wheel_load[w], car.wheel_lift[w]])
			if not car.vel.is_finite():
				failed = true
		roll[preset] = peak_roll
		lift[preset] = peak_lift
		print("%-14s peak roll %.1f deg, peak wheel lift %.2f, speed %.1f m/s" % [preset, rad_to_deg(peak_roll), peak_lift, car.speed()])
		# A wheel hanging at full droop delivers no force and has no grip.
		car.wheel_load.fill(0.25)
		car.wheel_load[1] = 0.0
		car.wheel_grip.fill(1.0)
		car._axle_forces(10.0, 1.0, 0.0, 0.0, Race.FIXED)
		if car.longitudinal_force.y != car.longitudinal_force.y:
			failed = true
		car.free()
	if not (roll["1970s_Classic"] > roll["1980s_GroupB"] and roll["1980s_GroupB"] > roll["1990s_WRC"] and roll["1990s_WRC"] > roll["2020s_Modern"]):
		failed = true
		push_error("Body roll does not fall from the classic preset to the modern one")
	if not (lift["1970s_Classic"] > lift["2020s_Modern"]):
		failed = true
		push_error("The classic car should lift its inside wheel more than the modern one")
	for p: Dictionary in [CarEraProfile.CLASSIC, CarEraProfile.MODERN]:
		print("diff bias %s: 2wd %.1f awd %.1f, slip falloff at 0.4 rad %.2f" % [p.id, p.diff_2wd, p.diff_awd, CarEraProfile.slip_curve(p, 0.4)])
	if CarEraProfile.slip_curve(CarEraProfile.CLASSIC, 0.4) <= CarEraProfile.slip_curve(CarEraProfile.MODERN, 0.4):
		failed = true
		push_error("Old tyres should hold grip longer past their peak than modern ones")
	stage.free()
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)
