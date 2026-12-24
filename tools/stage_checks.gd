extends Node
## Integration checks for crossings, stage dressing and controller brake release.
var _failures := 0


func _ready() -> void:
	_check_fixture_budget()
	_check_headlight_press()
	_check_lighting()
	if OS.get_cmdline_user_args().has("--lighting-only"):
		print("Lighting checks: %d failures" % _failures)
		get_tree().quit(1 if _failures > 0 else 0)
		return
	_check_brake()
	_check_engine_audio()
	_check_surface_audio()
	_check_cockpits()
	if ResourceLoader.exists(Race.CO_DRIVER_SCRIPT):
		_check_voice()
	if ResourceLoader.exists(Race.CROSSING_AUDIO_SCRIPT):
		_check_crossing_audio()
	for stage_def: Dictionary in Catalog.stages():
		var stage := Stage.new()
		add_child(stage)
		stage.build(stage_def)
		_check_stage(stage)
		stage.free()
	_check_circuit_race()
	print("Stage and controller checks: %d failures" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _check_engine_audio() -> void:
	for stats: Dictionary in Catalog.cars():
		_expect(Engines.PACKS.has(Engines.of(stats)), "%s has an engine" % stats.name)
	for pack: String in Engines.PACKS:
		var engine := EngineVoice.new()
		add_child(engine)
		engine.fit(pack)
		var loops := engine.stream as AudioStreamSynchronized
		_expect(loops.stream_count == 9 and range(9).all(func(i: int) -> bool: return loops.get_sync_stream(i).loop_end > 20000), pack + " has all nine loops")
		engine.run(0.02, 900.0, 0.0, 0.58)
		_expect(_loudest(loops) == 0, pack + " ticks over at rest")
		engine._process(0.05)
		_expect(engine.playing and is_zero_approx(engine.volume_db) and engine.heard(), pack + " starts by itself, and its mixer channel sets the loudness")
		engine.run(0.02, 6900.0, 1.0, 0.58)
		var flat_out := engine.loud
		_expect(_loudest(loops) in [4, 5] and engine.pitch_scale > 1.6, pack + " pulls to the red line")
		engine.run(0.02, 5000.0, 0.0, 0.58)
		_expect(_loudest(loops) >= 6 and engine.loud < flat_out, pack + " is quieter with the throttle shut, on its own loops")
		engine.loud = LoopPlayer.SILENT
		for i in 40:
			engine._process(0.05)
		_expect(not engine.playing, pack + " rests once it has died away")
		engine.free()
	_check_rival_engines()
	var car := Car.new()
	car.stats = Catalog.cars()[0]
	car.frozen = false
	var top := float(car.stats.top)
	var change_up := float(Car.GEARS[1]) * Car.SPEED_BOOST * top
	for i in 32:
		car._update_gear(change_up * 0.99, 1.0)
	var before := car.acoustic_rpm
	for i in 32:
		car._update_gear(change_up * 1.01, 1.0)
	_expect(car.gear == 2 and car.acoustic_rpm > 3500.0 and car.acoustic_rpm < before - 1800.0,
		"An upshift drops the exhaust pitch into the next gear's working RPM range")
	car.free()


func _loudest(loops: AudioStreamSynchronized) -> int:
	var best := 0
	for i in loops.stream_count:
		if loops.get_sync_stream_volume(i) > loops.get_sync_stream_volume(best):
			best = i
	return best


## Three rivals and two voices: the nearest two are heard, each from its own side.
func _check_rival_engines() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	var cars: Array[Car] = []
	for x: float in [-6.0, 9.0, 40.0]:
		var car := Car.new()
		car.stats = Catalog.cars()[cars.size() * 4]
		car.set_process(false)
		add_child(car)
		car.position = Vector3(x, 0.0, 0.0)
		car.acoustic_rpm = 5000.0
		car.throttle = 1.0
		car.add_to_group(RivalEngines.GROUP)
		cars.append(car)
	var rivals := RivalEngines.new()
	add_child(rivals)
	rivals._process(0.02)
	_expect(cars[0] in rivals._cars and cars[1] in rivals._cars, "The two nearest rivals are heard")
	_expect(rivals._voices[0]._panner.pan < -0.3 and rivals._voices[1]._panner.pan > 0.3 and rivals._voices[0].loud > -40.0, "Rivals are heard from the side they are on")
	cars[0].free()
	rivals._process(RivalEngines.CHOOSE_EVERY)
	_expect(cars[2] in rivals._cars and rivals._voices[0].loud < rivals._voices[1].loud, "A voice goes on to the next car, quieter from further off")
	rivals.free()
	cars[1].free()
	cars[2].free()
	camera.free()


func _check_surface_audio() -> void:
	Sfx.engine_start(Catalog.cars()[10])
	Sfx.set_surface("dry", 19.0, 1.0, 0.52)
	Sfx.set_skid(0.68, "dry")
	for i in 12:
		Sfx._process(1.0 / 60.0)
	_expect(Sfx._gravel_roll.loud > -8.0
		and Sfx._gravel_scrub.loud > -8.0,
		"Gravel tyres have separate audible rolling and sliding recordings")
	Sfx.set_skid(0.75, "rain")
	Sfx.set_surface("rain", 19.0, 0.0, 0.36)
	for i in 12:
		Sfx._process(1.0 / 60.0)
	_expect(Sfx._skid.loud > -8.0 and Sfx._gravel_scrub.loud <= -78.0,
		"Wet road slides use tyre scrub instead of gravel")
	Sfx.set_skid(0.0)
	Sfx.set_surface("dry", 0.0, 0.0, 0.0)
	for i in 12:
		Sfx._process(1.0 / 60.0)
	_expect(Sfx._skid.loud <= -78.0 and Sfx._gravel_roll.loud <= -78.0,
		"Tyre loops fade at the end of a slide and when ground speed falls to zero")
	Sfx.set_engine(5100.0, 0.90)
	Sfx._process(1.0 / 60.0)
	Sfx.engine_shift(false)
	_expect(is_zero_approx(Sfx._shift_time), "A downshift leaves the engine mix up")
	for pressure: float in [0.72, 0.57, 0.44, 0.30, 0.18]:
		Sfx.set_engine(4500.0, pressure)
		Sfx._process(1.0 / 60.0)
	_expect(Sfx._pop_cd > 0.0, "An analog high-RPM lift triggers a recorded exhaust pop")
	Sfx.engine_stop()


func _check_cockpits() -> void:
	# The Sandhopper steering kit requires the same shader material as the game.
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/paper.gdshader")
	for stats: Dictionary in Catalog.cars():
		var model := CarModel.build(stats, 7, material)
		var cockpit := CarModel.build_cockpit(stats, model, material)
		CarModel.update_instruments(cockpit, 1.0, 5, true, 31)
		_expect(cockpit.shift_leds.visible_instance_count == 5, "Full shift bar")
		CarModel.update_instruments(cockpit, 0.0, 5, false, 0)
		_expect(cockpit.shift_leds.visible_instance_count == 0 and cockpit.shift_halos.visible_instance_count == 0, "Shift bar and glow blink together")
		if cockpit.pools != null:
			_expect(cockpit.pools.visible_instance_count == 0, "No daylight spill draw")
		var wheel: Node3D = cockpit.wheel
		for steer: float in [-1.6, 0.0, 1.6]:
			wheel.rotation.z = steer
			for shift: float in [0.0, 0.5, 1.0, 0.0]:
				CarModel.update_rig(cockpit.rig, wheel, shift)
				_expect(cockpit.rig.bend.is_finite(), "%s sleeve deformation stays finite" % stats.style)
		var nose := cockpit.nose as MeshInstance3D
		if stats.style in ["buggy", "scorpion", "sandrail"]:
			_expect(nose == null, "The open buggy uses its full exterior mesh")
		else:
			var shell := (model.body as Node3D).get_child(0) as MeshInstance3D
			var bounds := nose.mesh.get_aabb()
			_expect(bounds.position.z >= float(cockpit.nose_clip) - 0.001
				and is_equal_approx(bounds.end.z, shell.mesh.get_aabb().end.z)
				and nose.material_override == shell.material_override,
				"%s cockpit bonnet matches the forward exterior" % stats.style)
		cockpit.root.free()
		model.root.free()


func _axis(device: int, pressure: float, axis := JOY_AXIS_TRIGGER_LEFT) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = pressure
	event.device = device
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check_brake() -> void:
	var original_mode: int = Settings.g("controller_trigger_mode")
	Settings.data["controller_trigger_mode"] = PlayerInput.TriggerMode.AUTO
	var reader := PlayerInput.new()
	var pad := PackedInt32Array([4])
	_axis(4, 0.65)
	_expect(reader.controller_brake(pad) > 0.5, "Trigger applies braking")
	_axis(4, 0.11)
	_expect(reader.controller_brake(pad) == 0.0, "Trigger releases with residual pressure")
	_axis(4, 0.9)
	_expect(reader.controller_brake(pad) > 0.98, "Full brake after first release")
	_axis(4, 0.0)
	_expect(reader.controller_brake(pad) == 0.0, "Trigger returns to zero")
	_axis(4, 1.0)
	reader.controller_brake(pad)
	_axis(4, -1.0)
	_expect(reader.controller_brake(pad) == 0.0, "Signed resting value releases the brake")
	_axis(4, 0.74)
	_expect(reader.controller_brake(pad) > 0.7, "Braking before switching pedals")
	_axis(4, 0.91)
	_expect(reader.controller_brake(pad, 1.0) == 0.0, "RT overrides a stale LT reading")
	_expect(reader.controller_brake(pad, 1.0) == 0.0, "Stale braking stays suppressed")
	_axis(4, 0.0)
	reader.controller_brake(pad, 1.0)
	_axis(4, 0.78)
	_expect(reader.controller_brake(pad, 1.0) == 0.0, "LT cannot reassert itself during throttle")
	_expect(reader.controller_brake(pad) == 0.0, "LT must first return to rest after acceleration")
	_axis(4, 0.02)
	reader.controller_brake(pad)
	_axis(4, 0.78)
	_expect(reader.controller_brake(pad) > 0.8, "LT works after returning to rest")
	_axis(4, 0.0)
	reader.controller_brake(pad)
	_axis(7, 0.95)
	_expect(reader.controller_brake(PackedInt32Array([4, 7])) == 1.0, "Second controller can brake")
	_expect(reader.controller_brake(pad) == 0.0, "Disconnected controller clears its pressure")
	_axis(7, 0.0)
	var button := InputEventJoypadButton.new()
	button.device = 4
	button.button_index = JOY_BUTTON_X
	button.pressed = true
	Input.parse_input_event(button)
	Input.flush_buffered_events()
	_expect(reader.controller_brake(pad, 1.0) == 1.0, "X deliberately applies the brake during throttle")
	var released := button.duplicate() as InputEventJoypadButton
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()
	_expect(reader.controller_brake(pad) == 0.0, "X releases the brake")

	reader = PlayerInput.new()
	reader.detect_android_range = true
	_axis(4, 0.90)
	_expect(reader.controller_brake(pad) > 0.5, "First LT movement before range is known")
	_axis(4, 0.50)
	_expect(reader.controller_brake(pad) == 0.0, "Android half-range LT rests at 0.50")
	_axis(4, 0.75)
	_expect(absf(reader.trigger_value(4, JOY_AXIS_TRIGGER_LEFT) - 0.5) < 0.002, "Half-range LT retains proportional travel")
	_axis(4, 0.50, JOY_AXIS_TRIGGER_RIGHT)
	_expect(reader.controller_accelerator(pad) == 0.0, "Half-range RT is idle at 0.50")
	_axis(4, 0.93, JOY_AXIS_TRIGGER_RIGHT)
	_expect(reader.controller_accelerator(pad) > 0.9, "Half-range RT accelerates")
	_axis(7, 0.29)
	_expect(reader.controller_brake(PackedInt32Array([7])) > 0.1, "Ordinary trigger identifies sub-midpoint travel")
	_axis(7, 0.50)
	_expect(reader.controller_brake(PackedInt32Array([7])) > 0.4, "Ordinary trigger at 50% still brakes")
	Settings.data["controller_trigger_mode"] = PlayerInput.TriggerMode.BUTTON_BRAKE
	_expect(reader.controller_brake(PackedInt32Array([7])) == 0.0, "X-only option ignores LT")
	Settings.data["controller_trigger_mode"] = original_mode


func _check_headlight_press() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/paper.gdshader")
	var stats: Dictionary = Catalog.cars()[0]
	var model := CarModel.build(stats, 7, material)
	var cockpit := CarModel.build_cockpit(stats, model, material)
	add_child(cockpit.root)
	var cap: MeshInstance3D = cockpit.light_button
	var bottom: Vector3 = cockpit.light_at + Vector3.BACK * CarModel.BUTTON_TRAVEL
	for night: bool in [false, true]:
		var stage := Stage.new()
		stage.tod = 2 if night else 0
		stage.wx = {"kind": "dry", "headlights": night}
		var car := Car.new()
		car.stage = stage
		car.stats = stats
		car._model = model
		car._body = Node3D.new()
		car.add_child(car._body)
		car.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(car)
		if night:
			car.enable_lights(false, true)
		car.set_headlight_level(stage.car_lamp_level())
		car._cockpit = cockpit
		car._update_driver(0.01)
		_expect(car.lights_on() == night and car._flick_t < 0.0, "No startup press")
		var changes: Array[bool] = []
		car.headlights_changed.connect(func(on: bool): changes.append(on))
		car.toggle_headlights()
		var count := car._lights.size()
		_expect(count > 0 and car.lights_on() == night, "New lamps wait for contact")
		if not night:
			for lamp: Light3D in car._lights:
				_expect(not lamp.visible and lamp.light_energy == 0.0, "No daylight flash")
		car._update_driver(0.24)
		car.toggle_headlights()
		car._update_driver(0.4)
		_expect(changes.is_empty() and car.lights_on() == night, "Cancelled press leaves lights unchanged")
		for fps: int in [15, 30, 60, 120]:
			var before := car.lights_on()
			changes.clear()
			car.toggle_headlights()
			for frame in fps * 2:
				if frame == 2:
					car.gear += 1
				car.set_headlight_level(stage.car_lamp_level())
				var previous := car.lights_on()
				car._update_driver(1.0 / float(fps))
				if car.lights_on() != previous:
					_expect(cap.position.is_equal_approx(bottom) and car._lever_t == 0.0, "Headlights change at full depression")
			_expect(changes == [not before] and car._lights.size() == count, "One change per press, no duplicate lamps")
		car._lights_override = -1
		changes.clear()
		for frame in 90:
			car.set_headlight_level(0.119 if night else 0.12)
			car._update_driver(1.0 / 60.0)
		_expect(changes == [not night] and car._flick_t < 0.0, "One press at the automatic lighting threshold")
		car.free()
		stage.free()
	cockpit.root.free()
	model.root.free()


func _check_fixture_budget() -> void:
	var stage := Stage.new()
	add_child(stage)
	var saved: bool = Settings.g("scene_lights")
	Settings.data["scene_lights"] = true
	var lamps: Array[OmniLight3D] = []
	for i in Stage.FIXTURE_BUDGET + 1:
		var lamp := OmniLight3D.new()
		lamp.position.x = float(i) * 10.0
		stage.add_child(lamp)
		Stage.configure_local_light(lamp)
		lamps.append(lamp)
	stage._budget_fixture_lights(Vector3.ZERO)
	_expect(lamps.back().light_cull_mask == 0, "The furthest fixture is outside the lighting budget")
	stage._budget_fixture_lights(Vector3.RIGHT * 40.0)
	stage._lamp_fade_step(Stage.LAMP_FADE_TIME * 0.5)
	var first := lamps[0]
	_expect(is_equal_approx(first.light_energy, 0.5), "Outgoing fixture dims gradually")
	Stage.set_fixture_energy(first, 1.2)
	_expect(is_equal_approx(first.light_energy, 0.5), "Lamp flicker does not overwrite an active fade")
	lamps.pop_back().free()
	stage._budget_fixture_lights(Vector3.ZERO)
	stage._lamp_fade_step(Stage.LAMP_FADE_TIME)
	_expect(first.light_cull_mask != 0 and is_equal_approx(first.light_energy, 1.2), "Streaming restores the selected lamp at its updated energy")
	lamps[1].visible = false
	Settings.data["scene_lights"] = false
	stage._budget_fixture_lights(Vector3.ZERO)
	Settings.data["scene_lights"] = true
	stage._budget_fixture_lights(Vector3.ZERO)
	_expect(first.visible and not lamps[1].visible, "Restore only lamps hidden by the lighting toggle")
	stage.free()
	Settings.data["scene_lights"] = saved


func _check_lighting() -> void:
	for mode: int in [1, 2]:  # Dusk to night and night to dawn.
		var stage := Stage.new()
		add_child(stage)
		stage.build(Catalog.stages()[0], mode, true)
		var starts_dark := mode == 2
		var track := stage.track
		var start := stage.headlight_level
		_expect(is_equal_approx(start, 1.0 if starts_dark else 0.34), "Light level matches the start of the transition")
		stage.advance_lighting(lerpf(track.start_s, track.finish_s, 0.475))
		var midway := stage.headlight_level
		_expect(midway > 0.34 and midway < 1.0, "Dusk or dawn blends the endpoints")
		_expect(not stage.advance_lighting(track.start_s) and stage.headlight_level == midway, "Reversing does not rewind sunset")
		stage.advance_lighting(lerpf(track.start_s, track.finish_s, 0.96))
		_expect(is_equal_approx(stage.headlight_level, 0.34 if starts_dark else 1.0), "Transition completes before the finish")
		stage.free()


func _check_voice() -> void:
	var notes := Track.new()
	notes.notes = [
		{"s0": 65.0, "s1": 79.0, "kind": "corner", "dir": -1, "sev": 3, "hairpin": false},
		{"s0": 85.0, "s1": 97.0, "kind": "tunnel"}
	]
	var voice_script := load(Race.CO_DRIVER_SCRIPT)
	var voice = voice_script.new()
	add_child(voice)
	voice.setup(notes)
	var timing = Settings.g("codriver_timing")
	var volume = Settings.g("codriver_volume")
	var selection = Settings.g("codriver_voice")
	Settings.data.codriver_volume = 0.66
	Settings.data.codriver_timing = 1
	voice.call_ahead(20.0, 18.0)
	_expect(not voice.playing, "Late mode waits for the closer approach")
	Settings.data.codriver_timing = 3
	var voices: Array[String] = voice_script.available_voices()
	if voices.is_empty():
		voices.append("george")
	for id: String in voices:
		Settings.data.codriver_voice = id
		voice.stop()
		voice._quiet_until = 0
		voice.seek_course(0.0, true)
		voice.call_ahead(20.0, 18.0)
		# A call may have several takes: left3_into_tunnel.ogg, left3_into_tunnel_2.ogg ...
		_expect(voice.playing and voice.stream.resource_path.begins_with(voice_script.clip_path(id, "left3_into_tunnel").trim_suffix(".ogg")),
			id + " calls a complete turn into a hazard using the selected voice")
		voice.seek_course(90.0)
		_expect(voice._cursor == 2, "Recovery moves on to the next note")
	Settings.data.codriver_timing = timing
	Settings.data.codriver_volume = volume
	Settings.data.codriver_voice = selection
	voice.free()


func _check_crossing_audio() -> void:
	var crossing = load(Race.CROSSING_AUDIO_SCRIPT).new()
	var notes := Track.new()
	notes.bridges = [{"s": 80.0, "half": 10.0, "kind": "truss"}]
	add_child(crossing)
	crossing.setup(notes, 1.3)
	crossing.seek_course(66.5)
	crossing.feed(69.0, 12.0, false)
	_expect(not crossing._players[0].playing, "Airborne axle does not play a joint")
	var audio_setting = Settings.g("crossing_audio")
	Settings.data.crossing_audio = true
	crossing.feed(72.0, 12.0, true)
	_expect(crossing._players[0].playing, "Grounded rear axle plays the steel joint")
	crossing.seek_course(94.0)
	_expect(not crossing._players[0].playing, "Crossing audio stops when seeking")
	Settings.data.crossing_audio = audio_setting
	crossing.free()


func _check_stage(stage: Stage) -> void:
	var id: String = stage.def.id
	var track := stage.track
	_expect(stage.has_node("Birds"), id + " has no birds")
	_check_chapters(stage)
	if stage.def.get("leaves", false) or (stage.def.loc_id in ["autumn", "pinewood"] and stage.wx.kind != "snow"):
		_check_leaves(stage)
	else:
		_expect(stage.leaf_litter == null, id + " has autumn leaf litter")
	if not track.stacked_crossing.is_empty() and not track.rx:
		var center: Vector2 = track.stacked_crossing.center
		var lower: float = track.stacked_crossing.lower
		var upper: float = track.stacked_crossing.upper
		var low_y := track.road_h(lower)
		var high_y := track.road_h(upper)
		_expect(track.point_at(lower).distance_to(track.point_at(upper)) < 2.5 and high_y-low_y > 7.0,
			"Stacked road occupies one footprint at two drivable heights")
		_expect(absf(track.project(center, track.index_at(upper), low_y)[1] - lower) < 3.0, "Wrong hint still finds lower deck")
		_expect(absf(track.project(center, track.index_at(lower), high_y)[1] - upper) < 3.0, "Wrong hint still finds upper deck")
		_expect(stage.has_node("StackedBridge") and stage._stacked_road != null, "Stacked road has an actual deck and cutaway mesh")
		_expect(absf(track.terrain.height(center)-low_y) < 0.5, "Terrain underneath the bridge agrees with the lower deck")
	if track.circuit:
		_expect(track.pts[0].distance_to(track.pts[-1]) < 0.01, "Circuit closes at the timing line")
		for ford: Dictionary in track.features:
			if ford.type == "splash":
				_expect(track.inside_ford(track.point_at(ford.s), ford.s), id + " ford has driving contact")
		var ahead := track.project(track.point_at(5.0), track.pts.size() - 3, track.road_h(5.0))
		_expect(absf(ahead[1] - 5.0) < 1.0, "Circuit projection wraps forward at the timing line")

	for tunnel in track.tunnels:
		_expect(stage.has_node("TunnelRoof"), id + " tunnel has no roof")
		var centre: float = (tunnel.s0 + tunnel.s1) * 0.5
		for side: float in [-1, 1]:
			# Circuits run their own trackside wall through the tunnel.
			var wall: String = track.barrier_at(centre, side).get("kind", "")
			_expect(wall == "tunnel" or (track.circuit and wall != ""), id + " lacks a tunnel wall")
		var car := Car.new()
		stage.add_child(car)
		car.is_player = true
		car.setup(Catalog.cars()[0], 1, stage, stage.paper_mat)
		for station: float in [tunnel.s0 - 5.0, centre, tunnel.s1 + 5.0]:
			car.place_at(station, 0.0)
			_expect(car._contact.visible and car._contact.mesh.get_surface_count() == 1, id + " car shadow missing")
			_expect(track.road_h(station) + 4.6 - car.y > 4.5, id + " tunnel clearance is too low")
		car.free()
	for bridge in track.bridges:
		if Stage.SWITCHBACK_BRIDGES.get(id, -1.0) == bridge.s:
			var middle := track.point_at(bridge.s)
			_expect(track.terrain.height(middle) < track.road_h(bridge.s) - 4.0, id + " missing the dry bridge cutting")
	print(id, " • ", track.tunnels.size(), " tunnels")


func _check_circuit_race() -> void:
	var old_laps := Game.circuit_laps
	Game.circuit_laps = 12
	var race := Race.new()
	add_child(race)
	race.setup(Catalog.stages().size() - 1, Game.Mode.RACE,
		[{"name": "You", "car": 0, "skill": 1.0, "player": true}])
	race.state = Race.State.RACING
	var car := race.player
	car.frozen = false
	var tr := race.stage.track
	var progress: Dictionary = race._circuit_progress[car]
	_cross_circuit_gate(race, 0.0)
	_expect(progress.started and progress.completed == 0, "Rolling over the start line starts lap one")
	_cross_circuit_gate(race, 0.0)
	_expect(progress.completed == 0, "A shortcut that skips the checkpoints cannot complete a lap")
	for lap in 12:
		for quarter in range(1, 4):
			_cross_circuit_gate(race, tr.length * quarter * 0.25)
		_cross_circuit_gate(race, 0.0)
		race._check_finish()
		_expect(car.finished == (lap == 11), "Twelve-lap race finishes only on the final lap")
	race.state = Race.State.RACING
	car.on_road = false
	race._update_recovery(10.0)
	_expect(race._off_track_time == Race.RECOVERY_WARNING, "Continuous off-road clock warns at ten seconds")
	car.on_road = true
	race._update_recovery(1.0 / 120.0)
	_expect(is_zero_approx(race._off_track_time), "Driving back onto the road cancels recovery")
	car.on_road = false
	race._update_recovery(14.99)
	_expect(race._reset_cd == 0.0, "Car is not moved before the five-second warning expires")
	race._update_recovery(0.02)
	_expect(race._reset_cd > 0.0 and is_zero_approx(race._off_track_time), "Car is automatically recovered after fifteen seconds")
	race.free()
	Game.circuit_laps = old_laps


func _cross_circuit_gate(race: Race, station: float) -> void:
	var tr := race.stage.track
	var car := race.player
	race._circuit_progress[car].previous = tr.route_station(station - 0.25)
	car.s = station + 0.25
	car.track_i = tr.index_at(car.s)
	car.vel = tr.tang[car.track_i] * 20.0
	car.on_road = true
	race._update_circuit(car)


func _check_chapters(stage: Stage) -> void:
	var track := stage.track
	var site: String = stage.def.loc_id
	if site not in ["gorge", "alpine", "harbour", "autumn"]:
		_expect(track.chapters.is_empty(), stage.def.id + " has unexpected chapters")
		return
	_expect(track.chapters.size() == 3 and track.terrain._route_progress.size() == track.terrain.h.size(),
		stage.def.id + " has three chapters and a terrain progress map")
	if site == "gorge":
		return
	var kind: String = {"alpine": "pine_snow", "harbour": "house", "autumn": "tree"}[site]
	var count := [0, 0, 0]
	var total := [0, 0, 0]
	for prop: Dictionary in stage.scenery.placements:
		if prop.s > track.finish_s:
			continue
		var chapter := mini(2, int(track.chapter_progress(prop.s) * 3.0))
		total[chapter] += 1
		if prop.kind == kind:
			count[chapter] += 1
	var dense := 0 if site == "alpine" else 1
	_expect(count[dense] > 2 * count[2] and count[dense] * total[2] > 1.7 * count[2] * total[dense],
		stage.def.id + " scenery distinguishes the dense and exposed chapters")


func _check_leaves(stage: Stage) -> void:
	var litter := stage.leaf_litter
	_expect(litter != null and litter._cells.size() > 40, stage.def.id + " has leaf drifts along the route")
	if litter == null or litter._cells.is_empty():
		return
	var drift: LeafLitter.Drift = litter._cells.values()[0][0]
	var leaf := drift.leaves[0]
	var original := leaf.at
	var point := drift.origin + Vector2(original.x, original.z)
	var direction := drift.tang
	var side := Vector2(-direction.y, direction.x)
	var lateral_min := INF
	var lateral_max := -INF
	for resting: LeafLitter.Leaf in drift.leaves:
		var lateral := Vector2(resting.at.x, resting.at.z).dot(side)
		lateral_min = minf(lateral_min, lateral)
		lateral_max = maxf(lateral_max, lateral)
	_expect(drift.leaves.size() >= 59 and lateral_max - lateral_min > 1.5,   # piles are 1.7 to 3.3 m wide
		stage.def.id + " has broad, visibly populated leaf drifts")
	var from := point - direction * 1.5
	var to := point - direction * 0.2
	litter.disturb(to, to, drift.station, Vector2.ZERO, 0.95)
	litter.disturb(from + side * 12.0, to + side * 12.0, drift.station, direction * 25.0, 0.95)
	_expect(litter._moving_count == 0, stage.def.id + " leaves ignore parked and distant cars")
	litter.disturb(from + side * 1.8, to + side * 1.8, drift.station, direction * 25.0, 0.95)
	_expect(leaf.age > 0.0 and leaf.at == original and litter._moving_count <= litter._flight_limit,
		stage.def.id + " a fast pass can lift the existing leaves from the side")
	litter.advance(0.04)
	_expect(leaf.at.y > original.y and not is_zero_approx(leaf.at.distance_to(original)),
		stage.def.id + " disturbed leaves lift and drift")
	for i in 150:
		litter.advance(1.0 / 60.0)
	_expect(litter._moving_count == 0 and leaf.age == 0.0 and is_equal_approx(leaf.at.y, leaf.ground_y) and leaf.at != original,
		stage.def.id + " leaves settle where they land")
