extends Node
## Compare cars in clear air using the same driver, physics step and stage segment.

func _ready() -> void:
	var cars := Catalog.cars()
	var balanced := OS.get_cmdline_user_args().has("--balanced")
	var failed := false
	for stage_index in [0, 114]:
		var stage := Stage.new()
		add_child(stage)
		stage.build(Catalog.stages()[stage_index], 0)
		for index in cars.size():
			var car := Car.new()
			add_child(car)
			car.setup(cars[index].duplicate(true), 1, stage, stage.paper_mat)
			car.place_at(stage.track.start_s, 0.0)
			car.frozen = false
			seed(14075)
			var skill := Game.class_balance(index) if balanced else 1.0
			var driver := AIDriver.new(car, skill)
			var distance := 0.0
			var previous := car.s
			var finish := minf(1500.0, stage.track.length - 20.0)
			var entry := -1
			var elapsed := -1.0
			for tick in roundi(180.0 / Race.FIXED):
				driver.update(Race.FIXED, [], tick * Race.FIXED)
				car.step(Race.FIXED)
				var advance := car.s - previous
				distance += wrapf(advance, -stage.track.length * 0.5, stage.track.length * 0.5) if stage.track.circuit else advance
				previous = car.s
				if entry < 0 and distance >= 100.0:
					entry = tick
				if entry >= 0 and distance >= finish:
					elapsed = (tick - entry) * Race.FIXED
					break
			print("PACE,%d,%d,%s,%.3f" % [stage_index, Catalog.car_class(index), cars[index].id, elapsed])
			failed = failed or elapsed <= 0.0
			car.free()
		stage.free()
	await get_tree().process_frame
	get_tree().quit(int(failed))
