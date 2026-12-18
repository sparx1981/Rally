extends Node
## How much of a car's straight-line acceleration survives a sustained hard turn at full throttle (the corkscrew case), and how fast
## each car launches from a standing start and whether it lifts its nose.
##   godot --headless --path . res://tools/corner_power.tscn
const CARS := ["sandhopper", "scorpion", "jackrabbit", "apex", "stiletto"]


## The AI driver takes the car round the corkscrew stretch (stage 116, stations 1200 to 1700); returns the time and mean speed.
func _drive(stage: Stage, id: String, _unused: float, _v0: float, _seconds: float) -> Dictionary:
	var stats: Dictionary = {}
	var index := 0
	for i in Catalog.cars().size():
		if str(Catalog.cars()[i].id) == id:
			stats = Catalog.cars()[i].duplicate(true)
			index = i
	var car := Car.new()
	add_child(car)
	car.setup(stats, 1, stage, stage.paper_mat)
	if legacy:
		car.era = car.era.duplicate()
		car.era.diff_preload = 0.0
		car.era.corner_hold = 0.0
		car.era.circle_relief = 0.0
	car.place_at(1200.0, 0.0)
	car.frozen = false
	car.vel = car.fwd() * 12.0
	seed(14075)
	var driver := AIDriver.new(car, 1.0)
	var t := 0.0
	var off := 0
	var min_v := 99.0
	while t < 60.0 and car.s < 1700.0:
		driver.update(Race.FIXED, [], t)
		car.step(Race.FIXED)
		t += Race.FIXED
		if car.s > 1300.0:
			min_v = minf(min_v, car.speed())
		if not car.on_road:
			off += 1
	var out := {"gain": t, "speed": 500.0 / maxf(t, 0.1), "off": off, "drive": stats.get("drive", "?"), "min": min_v}
	car.free()
	return out


var start_s := 1300.0
var straight := false
var legacy := false


func _ready() -> void:
	var stage := Stage.new()
	add_child(stage)
	stage.build(Catalog.stages()[116], 116)
	print("corkscrew, full throttle from 14 m/s: speed gain m/s2, end speed, peak lateral m/s2, ticks off road")
	for id in CARS:
		start_s = 1300.0
		legacy = true
		var old := _drive(stage, id, 0.0, 10.0, 5.0)
		legacy = false
		var tu := _drive(stage, id, 0.0, 10.0, 5.0)
		print("%-12s %-5s before: %5.2fs (%4.1f m/s mean, min %4.1f, off %3d)   now: %5.2fs (%4.1f m/s, min %4.1f, off %3d)" % [id, tu.drive, old.gain, old.speed, old.min, old.off, tu.gain, tu.speed, tu.min, tu.off])
	print("power slide: 20 m/s, car pointing 17 degrees off its direction of travel, full throttle, 1.5 s (speed change m/s: before / now)")
	for id in CARS:
		var res := []
		for lg in [true, false]:
			var stats: Dictionary = {}
			for c: Dictionary in Catalog.cars():
				if str(c.id) == id:
					stats = c.duplicate(true)
			var car := Car.new()
			car.is_player = true
			add_child(car)
			car.setup(stats, 1, stage, stage.paper_mat)
			if lg:
				car.era = car.era.duplicate()
				car.era.diff_preload = 0.0
				car.era.corner_hold = 0.0
				car.era.circle_relief = 0.0
			car.place_at(1200.0, 0.0)
			car.frozen = false
			car.vel = car.fwd().rotated(0.3) * 20.0
			car.throttle = 1.0
			car.steer = -0.25
			for tick in int(1.5 / Race.FIXED):
				car.step(Race.FIXED)
			res.append(car.speed() - 20.0)
			car.free()
		print("%-12s %6.2f / %6.2f" % [id, res[0], res[1]])
	print("standing start: time to 60 km/h, peak pitch")
	for id in CARS:
		var stats: Dictionary = {}
		for c: Dictionary in Catalog.cars():
			if str(c.id) == id:
				stats = c.duplicate(true)
		var car := Car.new()
		car.is_player = true
		add_child(car)
		car.setup(stats, 1, stage, stage.paper_mat)
		car.place_at(stage.track.start_s, 0)
		car.frozen = false
		car.throttle = 1.0
		var t := 0.0
		var t60 := -1.0
		var pitch := 0.0
		var lift := 0.0
		while t < 8.0:
			car.step(Race.FIXED)
			t += Race.FIXED
			pitch = maxf(pitch, absf(car._suspension_pose.y))
			if t > 0.5 and t < 2.0:
				lift = maxf(lift, maxf(car.wheel_lift[0], car.wheel_lift[1]))
			if t60 < 0.0 and car.speed() >= 16.67:
				t60 = t
		print("%-12s 0-60km/h %.2fs  peak pitch %.3f  front lift %.2f" % [id, t60, pitch, lift])
		car.free()
	stage.free()
	await get_tree().process_frame
	get_tree().quit(0)
