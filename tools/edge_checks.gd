extends Node

var failures := 0
var crossings := 0
var joins := 0

func _ready() -> void:
	var samples := 0
	var stages := Catalog.stages()
	var routes := 0 if OS.get_cmdline_user_args().has("--launch-only") else stages.size()
	for id in routes:
		var stage := Stage.new()
		stage.def = Catalog.with_season(stages[id], int(Settings.g("season")))
		stage.wx = Catalog.lighting(stage.def.weather, 0)
		stage.build_track_geometry()
		var t := stage.track
		for f in t.features:
			if f.type == "splash":
				if not t.inside_ford(t.pts[f.i],f.s):
					print("DRY FORD ",id," ",f.s)
					failures += 1
				_check_ends(t,t.pts[f.i],t.nrm[f.i],f.reach,3.6,f.water_y)
		for br in t.bridges:
			if not br.dry:
				_check_ends(t,(br.a+br.b)*.5,br.a.direction_to(br.b),br.a.distance_to(br.b)*.5,br.channel,br.water_y)
			if br.kind == "stone":
				for side: float in [-1.,1.]:
					for end: float in [-1.,1.]:
						var u: float = end*(br.half+2.5)
						var expected: Vector2 = t.pts[br.i]+t.tang[br.i]*u+t.nrm[br.i]*side*t.road_half_width(br.s)
						var found := false
						for bar in t.barriers_at(br.s+u,side):
							if bar.has("join_point") and expected.distance_to(bar.join_point)<.001:
								found = true
						if not found:
							failures += 1
							print("JOIN ",stage.def.id," ",br.s+u)
						joins += 1
		var count := 0
		for i in t.pts.size():
			for side: float in [-1,1]:
				if not t.exposed_drop(i,side):
					continue
				count += 1
				var covered := false
				for b in t.barriers_at(t.dist[i],side):
					if b.kind != "island" and b.get("ref","") not in ["lane_in","mid"]:
						covered = true
				if not covered:
					failures += 1
					if failures < 6:
						print("MISSING ",stage.def.id," ",t.dist[i]," ",side)
		samples += count
		print(id," ",stage.def.id," drops=",count," runs=",t.barriers.size())
		stage.free()
	_launch()
	print("WATER ",crossings," JOINS ",joins)
	print("ROUTES ",routes," DROP SAMPLES ",samples," FAILURES ",failures)
	get_tree().quit(1 if failures else 0)


func _check_ends(t: Track, center: Vector2, axis: Vector2, reach: float, half: float, level: float) -> void:
	crossings += 1
	for sign_v: float in [-1.,1.]:
		for x: float in [-1.3,-.65,0.,.65,1.3]:
			var p := center+axis*reach*sign_v+axis.orthogonal()*half*x
			if t.terrain.height(p)<level:
				print("EXPOSED RIVER END ",p," ",level-t.terrain.height(p))
				failures += 1


func _launch() -> void:
	var stage := Stage.new()
	add_child(stage)
	stage.def = Catalog.with_season(Catalog.stages()[0], int(Settings.g("season")))
	stage.wx = Catalog.lighting(stage.def.weather, 0)
	stage.build_track_geometry()
	stage._make_materials()
	var car := Car.new()
	stage.add_child(car)
	car.setup(Catalog.cars()[0],1,stage,stage.car_material())
	var t := stage.track
	var start := t.start_s + 45.
	var grade := 0.
	for i in range(10,t.pts.size()-10):
		var rise := (t.road_h(t.dist[i]+3.)-t.road_h(t.dist[i]))/3.
		if rise > grade:
			grade = rise
			start = t.dist[i]
	print("UPHILL ",grade," at ",start)
	var surfaces := Rallycross.SURFACES.duplicate(true)
	for loose in ["ice","deep snow","gravel","road"]:
		surfaces[loose] = {"grip":.08, "drag":2.}
	for kind in surfaces:
		var patch: Dictionary = surfaces[kind].duplicate()
		patch.merge({"s0":0., "s1":t.length,"lat0":-30.,"lat1":30.,"kind":kind})
		t.patches = [patch]
		car.place_at(start,0.)
		car.frozen = false
		car.throttle = .25
		car.handbrake = 0.
		car.brake = 0.
		for frame in 60:
			car.step(1./60.)
		print("LAUNCH ",kind," ",car.v_long)
		if not car.v_long > .05:
			failures += 1
	# Weak throttle on an incline needs assistance, except while braking.
	for mode in ["service","hand","frozen"]:
		car.place_at(start,0.)
		car.throttle = .05
		car.frozen = mode == "frozen"
		car.brake = 1. if mode == "service" else 0.
		car.handbrake = 1. if mode == "hand" else 0.
		car.step(1./60.)
		print("HOLD ",mode," ",car.v_long)
		if car.v_long > 0.:
			failures += 1
	stage.free()
