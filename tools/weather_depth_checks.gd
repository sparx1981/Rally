extends Node
## Run with Godot --headless --path . res://tools/weather_depth_checks.tscn.

var _failures := 0


func _ready() -> void:
	Settings.data.merge(Settings.PRESETS["ultra"], true)
	Settings.data["preset"] = "ultra"
	Settings.data["season"] = 0
	_check_wet_stage()
	_check_snow_stage()
	print("Weather and depth checks: %d failures" % _failures)
	get_tree().quit(1 if _failures else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failures += 1


func _build_stage(location: String) -> Stage:
	for definition: Dictionary in Catalog.stages():
		if definition.loc_id == location:
			var stage := Stage.new()
			add_child(stage)
			stage.build(definition)
			return stage
	push_error("Missing stage for " + location)
	return null


func _check_wet_stage() -> void:
	var stage := _build_stage("moor")
	var banks := stage.find_children("ValleyFogBank*", "MeshInstance3D", false, false)
	_expect(not banks.is_empty() and banks.size() <= 5, "Wet moor gets a few distinct fog banks")
	for bank: MeshInstance3D in banks:
		_expect((bank.mesh as BoxMesh).size.y >= 9.6, "Fog bank has vertical volume")
	_expect(not stage.road_mat.shader.code.contains("#define SSR"), "The wet road contributes to opaque depth on Ultra")
	_expect(stage.road_mat.get_shader_parameter("mud_relief_k") == 1.0, "Wet unsealed road has baked mud relief")
	_expect(stage.road_mat.get_shader_parameter("clay_enabled") == 1.0, "Wet unsealed road uses the SubCraft clay maps")
	_check_shoulder_mesh(stage)
	Settings.data.depth_fx = 0
	Settings.data.ink_lines = false
	stage.apply_settings()
	_expect(stage.road_mat.shader.code.contains("#define SSR"), "Screen reflections return when the depth pass is disabled")
	Settings.data.merge(Settings.PRESETS["ultra"], true)
	var track := stage.track
	for i in range(1, track.pts.size() - 1):
		var s := track.dist[i]
		if absf(track.bank_at(s)) > 0.02:
			var across := 2.0
			var p := track.pts[i] + track.nrm[i] * across
			_expect(is_equal_approx(track.surface_height(p, s, across), track.road_h(s) + across * track.bank_at(s)),
				"Wheel height follows the visible banked road")
			break
	stage.free()


func _check_shoulder_mesh(stage: Stage) -> void:
	var track := stage.track
	var sampled := 0
	var meets_road := true
	var meets_terrain := true
	for node in stage.get_children():
		if not node is MeshInstance3D or node.mesh == null or node.mesh.get_surface_count() != 2:
			continue
		var mesh: Mesh = node.mesh
		if mesh.surface_get_material(0) != stage.road_mat or mesh.surface_get_material(1) != stage.ground_mat:
			continue
		var shoulder := mesh.surface_get_arrays(1)
		var vertices: PackedVector3Array = shoulder[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = shoulder[Mesh.ARRAY_INDEX]
		for index in indices:
			var column := index % StageRoad.ROAD_VERTICES_PER_ROW
			var vertex := vertices[index]
			if column == 6 or column == 9:
				var road_edge := index - column + (0 if column == 6 else 1)
				meets_road = meets_road and vertex.distance_to(vertices[road_edge]) < 0.001
				sampled += 1
			elif column == 8 or column == 11:
				var terrain := track.terrain.height(Vector2(vertex.x, vertex.z))
				meets_terrain = meets_terrain and absf(vertex.y - terrain - 0.012) < 0.001
	_expect(sampled > 100 and meets_road, "The shoulder mesh seals against both road edges")
	_expect(meets_terrain, "The outer shoulder rows meet the rendered terrain")


func _check_snow_stage() -> void:
	var stage := _build_stage("lakes")
	var track := stage.track
	_expect(not stage.edge_banks._snow_banks.is_empty(), "Frozen Lakes has deformable banks")
	if stage.edge_banks._snow_banks.is_empty():
		stage.free()
		return
	var i := stage.edge_banks._snow_bank_start + StageBanks.BANK_CHUNK
	var s := track.dist[i]
	var car := Car.new()
	stage.add_child(car)
	car.setup(Catalog.cars()[0], 1, stage, stage.paper_mat)
	car.frozen = false
	car.place_at(s, 0.0)
	car.vel = car.fwd() * 12.0
	car._sample_wheels(1.0 / 120.0)
	_expect(stage.edge_banks._snow_compaction.is_empty(), "Driving along the road leaves the banks intact")
	car.place_at(s, track.road_half_width(s) + 0.65)
	car.vel = car.fwd() * 12.0
	car.airborne = true
	car._sample_wheels(1.0 / 120.0)
	_expect(stage.edge_banks._snow_compaction.is_empty(), "Airborne car leaves the snow intact")
	car.airborne = false
	# The rounded bank peaks at the centre of its cross section.
	var crest := stage.edge_banks._bank_row(i, 1).size() / 2
	var before := stage.edge_banks._bank_row(i, 1)[crest]
	var left_chunk := stage.edge_banks._snow_banks[0].mesh
	var right_chunk := stage.edge_banks._snow_banks[1].mesh
	car._sample_wheels(1.0 / 120.0)
	stage.edge_banks.refresh_snow_banks()
	var after := stage.edge_banks._bank_row(i, 1)[crest]
	_expect(before.y - after.y > 0.08, "Tyres lower the snowbank crest")
	_expect(stage.edge_banks._snow_banks[0].mesh != left_chunk and stage.edge_banks._snow_banks[1].mesh != right_chunk,
		"Compaction rebuilds both sides of a chunk boundary")
	car.place_at(s + 20.0, 0.0)
	stage.edge_banks.refresh_snow_banks()
	_expect(stage.edge_banks._bank_row(i, 1)[crest] == after, "The flattened bank persists after the car leaves")
	_expect(not stage.edge_banks._snow_compaction.has(Vector2i(i, -1)), "The opposite bank stays intact")
	stage.free()
