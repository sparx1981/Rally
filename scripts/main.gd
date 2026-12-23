extends Node
## App shell: the post-process lens, the live diorama behind the menus, all menu screens
## (controller, touch and keyboard navigable), the pause menu, results and the championship flow.

const BURN_SHADER := preload("res://shaders/burn_overlay.gdshader")
const POST_SHADER := preload("res://shaders/post.gdshader")

var world: Node3D
var race: Race
var post: ColorRect
var menu_layer: CanvasLayer
var menu: Control
var _back: Callable = Callable()
var _paused := false
const SETTINGS_TABS := ["Graphics", "Controls", "Assists", "Audio & Haptics", "Debug"]
var _settings_tab := 0
## The Debug tab and the pause menu's Debug log are hidden until the Paper Rally logo on the title screen is tapped
## DEBUG_TAPS times (see docs/debug-menu.md). Unlocking lasts until the app closes.
const DEBUG_TAPS := 7
var _debug_unlocked := false
var _ver_taps := 0
var _ver_tap_ms := 0
const OPP_CHOICES := [3, 5, 7, 9]
const OPP_LABELS := ["3", "5", "7", "9"]


func _opp_index() -> int:
	var i := OPP_CHOICES.find(int(Settings.g("opponents")))
	return i if i >= 0 else 1
var _settings_return: Callable = Callable()
var _last_result: Dictionary = {}
var _shot := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	world = Node3D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	var post_layer := CanvasLayer.new()
	post_layer.layer = 0
	add_child(post_layer)
	post = ColorRect.new()
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = POST_SHADER
	post.material = pm
	post_layer.add_child(post)
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 5
	add_child(menu_layer)
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.theme = PaperTheme.get_theme()
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer.add_child(menu)
	Settings.changed.connect(func(_k): _apply_post())
	get_tree().get_root().size_changed.connect(_apply_post)
	_parse_args()
	if _shot.has("introreal"):
		Game.no_save = false
	governor = PerfGovernor.new()
	add_child(governor)
	if _shot.is_empty():
		if not Array(DevArgs.all()).any(func(a: String) -> bool: return a.begins_with("--autotest")) and not FileAccess.file_exists("user://autotest_request.txt"):
			await _start_attract(randi() % Catalog.stages().size(), true)
		_title()
		_autotest_boot()
		if not _at_running and not _at_cli and not AutoTest.load_state().get("active", false):
			var title_page := _menu_page
			governor.run_self_check(func() -> bool: return _menu_page == title_page)
	else:
		Unlock.force_full = true   # dev screenshots can show any car or stage
		_run_shot()


# --- world ------------------------------------------------------------------------------------------

func _thaw_renderer() -> void:
	if _results_frozen:
		_results_frozen = false
		if governor:
			governor.set_process(true)
		Settings.apply()   # restore the chosen frame rate and render scale


func _clear_race() -> void:
	_race_open = false
	_thaw_renderer()
	if race:
		race.queue_free()
		race = null


## Results screen left open: after the finish camera has had its moment, stop simulating the world behind it
## and idle the renderer (low frame rate, lower 3D scale, no dynamic-resolution changes) so a forgotten
## results page can sit there for hours without heat, memory churn or flicker.
var _results_frozen := false


## `page` is the menu page the results were on: once the player has moved on to another menu with the race still loaded (the
## unlock card, the next championship round) only the world stops, because a menu at 20 fps feels broken.
func _freeze_results_world(r: Race, page: int) -> void:
	if r == null or not is_instance_valid(r) or r != race or _results_frozen:
		return
	r.process_mode = Node.PROCESS_MODE_DISABLED
	if page != _menu_page:
		return
	_results_frozen = true
	if governor:
		governor.set_process(false)
	Engine.max_fps = 20
	get_viewport().scaling_3d_scale = minf(get_viewport().scaling_3d_scale, 0.75)


func _start_attract(stage_i: int, startup := false) -> void:
	GameLog.end_level("left the level")
	Catalog.apply_weather(stage_i, -1)
	_clear_race()
	if startup:
		await _loading_stage(Catalog.stages()[stage_i], true)
	else:
		await _loading("")
	race = Race.new()
	world.add_child(race)
	race.setup(stage_i, Game.Mode.RACE, [{"name": "Demo", "car": randi() % Catalog.cars().size(), "skill": 0.9, "player": false}], true)
	_apply_post()


## Live background for the confirmation screens: the real stage with an AI car looping through its most
## photogenic section under a cinematic camera (skipped on the Low preset, which keeps the still image).
func _hero_start(stage_i: int, time: int, weather: int) -> void:
	Catalog.apply_weather(stage_i, weather)
	_clear_race()
	race = Race.new()
	world.add_child(race)
	race.setup(stage_i, Game.Mode.RACE, [{"name": "Demo", "car": Game.car_index, "skill": 0.95, "player": false}], true, time)
	race.start_hero()
	_apply_post()


func _loading(text: String) -> void:
	_clear_menu()
	if text != "":
		var c := _center_box()
		c.add_child(PaperTheme.tag(text, 34))
	await get_tree().process_frame
	await get_tree().process_frame


const TIPS := [
	"Brake in a straight line before the bend, then turn in. Braking mid-corner unsettles the car.",
	"The pace note number is the bend's severity: 1 is a hairpin, 6 is nearly flat out.",
	"A tap of the handbrake swings the tail round tight hairpins.",
	"Hay bales and snowbanks will cost you a lot of speed. Rocks and trees will stop you dead.",
	"Rain makes the mud slick and puddles throw the car about. Ease off on wet stages.",
	"Ice and snow have very little grip: smooth inputs, early braking.",
	"Jumps launch you further the faster you go. Land straight to keep your speed.",
	"Beat the Gold time to earn a gold medal. Your best run comes back as a ghost car.",
	"Tap the camera icon to try the Low chase, Bonnet or Cockpit views.",
	"On the clifftops, the Armco is there for a reason.",
	"Off the racing line the gravel is loose: you will slide and lose time.",
	"At dusk and night your headlights light the road. Look further ahead.",
]


## Bring the hero art to life: drifting clouds (shader on the picture) and the HeroFx layer (dust, beam motes, brake
## glow, windscreen reflection).
func _hero_life(sky: TextureRect, startup: bool) -> void:
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://shaders/hero_sky.gdshader")
	var nt := NoiseTexture2D.new()
	var fnl := FastNoiseLite.new()
	fnl.frequency = 0.012
	fnl.seed = 5
	nt.noise = fnl
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	sm.set_shader_parameter("drift_noise", nt)
	if startup:
		sm.set_shader_parameter("protect", Vector4(0.07, 0.17, 0.72, 0.42))   # the title painted into boot.png
	sky.material = sm
	var fx := HeroFx.new()
	fx.layout = 0 if startup else 1
	sky.add_child(fx)
	var fit := func():
		HeroFx.fit_cover(fx, sky.size)
	sky.resized.connect(fit)
	fit.call()


## The graphics the Ultra preset switches on, listed down the right edge of the boot screen; the tags land one by one.
func _boot_features(parent: Control) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.anchor_left = 1.0
	col.anchor_right = 1.0
	col.anchor_top = 1.0
	col.anchor_bottom = 1.0
	col.offset_right = -40
	col.offset_bottom = -14
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(col)
	var head := Label.new()
	head.text = "ULTRA GRAPHICS"
	head.add_theme_font_override("font", PaperTheme.font())
	head.add_theme_font_size_override("font_size", 19)
	head.add_theme_color_override("font_color", Color("#ffe9c4"))
	head.add_theme_color_override("font_outline_color", Color(0.18, 0.06, 0.1, 0.85))
	head.add_theme_constant_override("outline_size", 6)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(head)
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_END
	flow.custom_minimum_size.x = 880
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 7)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(flow)
	var items := ["Depth of field + haze", "Ink outlines + layer shadows", "Film grade + bloom", "Paper relief + edge sheen",
		"Clear-coat gloss", "Headlight beams in dust", "Heat haze + brake glow", "Live weather + time of day"]
	var t := create_tween().set_parallel(true)
	for i in items.size():
		var tg := PaperTheme.tag(items[i], 17)
		tg.modulate.a = 0.0
		flow.add_child(tg)
		t.tween_property(tg, "modulate:a", 1.0, 0.45).set_delay(0.5 + 0.22 * i)


## Keep a loading screen on show for a while so its motion is seen before the (blocking) stage build starts. Any
## tap, key or button press skips the wait.
func _hero_hold(seconds: float) -> void:
	if DisplayServer.get_name() == "headless" or _shot.has("path"):
		return
	var t := 0.0
	var was_down := Input.is_anything_pressed()
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		var down := Input.is_anything_pressed()
		if down and not was_down:
			return
		was_down = down


## The boot screen waits for a tap: the art is on show for as long as the player likes, and the first tap also
## unlocks audio on devices that need a touch first.
func _hero_tap(sky: Control) -> void:
	if DisplayServer.get_name() == "headless" or _shot.has("path"):
		return
	var prompt := PaperPieces.Ribbon.new("\u00bb  TAP TO START  \u00ab")
	prompt.anchor_left = 0.5
	prompt.anchor_right = 0.5
	prompt.anchor_top = 1.0
	prompt.anchor_bottom = 1.0
	prompt.offset_left = -280
	prompt.offset_right = 280
	prompt.offset_top = -190
	prompt.offset_bottom = -108
	sky.add_child(prompt)
	var tw := prompt.create_tween().set_loops()
	tw.tween_property(prompt, "modulate:a", 0.35, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(prompt, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	var was_down := true   # a press that was already down does not count
	var t := 0.0
	while true:
		await get_tree().process_frame
		t += get_process_delta_time()
		var down := Input.is_anything_pressed()
		if down and not was_down and t > 0.6:
			break
		was_down = down
	tw.kill()
	Sfx.click()
	var out := prompt.create_tween()
	out.tween_property(prompt, "modulate:a", 0.0, 0.2)
	await out.finished


## Loading screen. At start-up: the splash art, a "folding" note and a TAP TO START ribbon. Before a race: a blueprint
## clipboard with the stage picture, the stage records and conditions on tan cards, a co-driver tip on a sticky note
## and a progress strip with a little paper car.
func _loading_stage(sdef: Dictionary, startup := false) -> void:
	_clear_menu()
	var tod_i := Game.race_tod()
	if tod_i < 0:
		tod_i = int(sdef.get("tod", 0))
	var sky := TextureRect.new()
	sky.texture = preload("res://ui/boot.png") if startup else Catalog.stage_preview(sdef)
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(sky)
	if startup and menu.size.y > 0.0:
		# Wide screens crop the splash art top and bottom: crop mostly from the bottom so the PAPER RALLY logo stays whole.
		var full := sky.texture.get_size()
		var want_h := minf(full.y, full.x * menu.size.y / menu.size.x)
		var top := (full.y - want_h) * 0.0
		var atlas := AtlasTexture.new()
		atlas.atlas = sky.texture
		atlas.region = Rect2(0.0, top, full.x, want_h)
		sky.texture = atlas
	if not startup and sky.texture == null:
		sky.texture = preload("res://ui/loading_hero.png")
	if startup:
		var boot_dust := TitleDust.new()   # the start-up painting gets the same wheel dust as the title screen
		boot_dust.boot = true
		sky.add_child(boot_dust)
		sky.resized.connect(func(): TitleDust.fit_cover(boot_dust, sky.size, sky.texture.get_size()))
		TitleDust.fit_cover(boot_dust, sky.size, sky.texture.get_size())
	var ver := PaperTheme.strip("v%s" % str(ProjectSettings.get_setting("application/config/version", "?")), 20)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_right = -32
	ver.offset_bottom = -26
	ver.rotation = deg_to_rad(-1.5)
	sky.add_child(ver)
	if startup:
		var boot_wait := PaperTheme.strip("Folding the paper…", 22)
		boot_wait.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		boot_wait.grow_vertical = Control.GROW_DIRECTION_BEGIN
		boot_wait.offset_left = 32
		boot_wait.offset_bottom = -26
		boot_wait.rotation = deg_to_rad(1.0)
		sky.add_child(boot_wait)
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		await _hero_tap(sky)
		return
	var dossier := LoadingDossier.new()
	sky.add_child(dossier)
	dossier.setup(sdef, String(TIPS.pick_random()))

	await get_tree().process_frame
	await get_tree().process_frame
	# The strip follows the time the screen is held for; the real build starts when it ends.
	var hold := 2.4
	var tw := create_tween()
	tw.tween_method(func(v: float):
		dossier.set_progress(v), 0.0, 1.0, hold)
	if _shot.get("view", "") == "loading":
		await get_tree().create_timer(hold * 0.68).timeout
	else:
		await _hero_hold(hold)
	tw.kill()
	await get_tree().process_frame


func _start_race() -> void:
	# Last guard: whatever screen got here, a locked car, stage or mode never starts in the free game.
	if not (Unlock.stage_open(Game.stage_index) and Unlock.car_open(Game.car_index) and Unlock.mode_open(Game.mode)):
		_unlock_card(_title, "That part of the game is in the full version.")
		return
	get_tree().paused = false
	_paused = false
	_clear_race()
	Catalog.apply_weather(Game.stage_index, -1 if Game.mode == Game.Mode.CHAMPIONSHIP else Game.weather_override)
	var sdef: Dictionary = Catalog.stages()[Game.stage_index]
	await _loading_stage(sdef)
	var entrants: Array
	match Game.mode:
		Game.Mode.TIME_TRIAL:
			entrants = [{"name": "You", "car": Game.car_index, "skill": 1.0, "player": true}]
		Game.Mode.RACE:
			var opponents := int(Settings.g("opponents"))
			if sdef.has("rx"):
				opponents = mini(opponents, int(sdef.rx.racers) - 1)   # the circuit's grid limit
			entrants = Game.make_entrants(opponents)
		_:
			entrants = Game.champ_entrants
			entrants[0]["car"] = Game.car_index
	if DevArgs.has("--gridinfo"):
		print("GRID ", entrants.map(func(e): return "%s:%s%s" % [Catalog.cars()[int(e["car"])]["id"], Catalog.class_name_of(int(e["car"])), "/L%d" % int(e["livery"]) if e.has("livery") else ""]))
	race = Race.new()
	race.autopilot = _shot.get("autopilot", false)
	if _shot.has("path"):
		race.sim_dt = 1.0 / 30.0
	world.add_child(race)
	race.setup(Game.stage_index, Game.mode, entrants, false, Game.race_tod(), Game.race_moves())
	GameLog.begin_level("%s - %s" % [sdef.get("name", "?"), sdef.get("variant_name", "")], {
		"stage_index": Game.stage_index, "stage_id": sdef.get("id", "?"), "seed": sdef.get("seed", 0), "mode": ["time trial", "championship", "race"][int(Game.mode)],
		"car": Catalog.cars()[Game.car_index].get("id", "?"), "weather": sdef.get("weather", "?"), "time_of_day": Game.race_tod(),
		"opponents": entrants.size() - 1, "length_m": sdef.get("length", 0)})
	if int(Settings.g("season")) == 3 and race.stage.kind() != "snow":
		race.stage.set_winter(1.0)
	if Settings.fx_level() >= 1 and not race.autopilot and not _shot.has("path"):
		var sp := ScanPulse.new()
		sp.setup(race, race.player.global_position)   # a ring of light sweeps the ground at the start
		sp.speed = 85.0
		sp.max_radius = 260.0
	if (bool(Settings.g("motes")) or DevArgs.has("--motes")) and Settings.fx_level() >= 1 and race.stage.kind() == "dry":
		var mt := Motes.new()
		mt.setup(race.camera, Color(race.stage.wx.key).lerp(Color.WHITE, 0.35))
		if int(Settings.g("season")) == 4:
			mt.make_petals()
	if _arg_float("--frost=", 0.0) > 0.0:
		var fv := _arg_float("--frost=", 0.0)
		get_tree().process_frame.connect(func() -> void:
			if is_instance_valid(race) and race.player and race.player.has_glass_weather():
				race.player._screen_weather.set_frost(fv))
	if DevArgs.has("--bolt"):
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if is_instance_valid(race) and race.stage:
				var bolt: LightningBolt = race.stage._spawn_bolt(0.12)
				if bolt != null:
					bolt.set_process(false)   # dev: hold the bolt still for a render
					bolt._mat.albedo_color = Color(1, 1, 1, 1))
	if DevArgs.has("--dolly"):
		race.camera.dev_air = 1.0
	if _arg_float("--turn=", -1.0) >= 0.0:
		var tv := _arg_float("--turn=", 0.0)
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if is_instance_valid(race):
				race.stage.dev_turn(tv))
	if _arg_float("--dirt=", 0.0) > 0.0:
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if is_instance_valid(race):
				race.player.dirt = _arg_float("--dirt=", 0.0)
				race.player._sync_dirt_shader(race.player.dirt))
	if _arg_str("--findkind=") != "":
		get_tree().create_timer(0.3).timeout.connect(func() -> void:
			if not is_instance_valid(race):
				return
			var pp2: Vector3 = race.player.global_position
			var best2 := INF
			var bq := Vector2.ZERO
			for pl in race.stage.scenery.placements:
				if str(pl["kind"]) == _arg_str("--findkind="):
					var d2: float = (pl["pos"] as Vector2).distance_to(Vector2(pp2.x, pp2.z))
					if d2 < best2:
						best2 = d2
						bq = pl["pos"]
			print("FINDKIND rel dx=%.1f dz=%.1f ground_y_rel=%.1f dist=%.1f" % [bq.x - pp2.x, bq.y - pp2.z, race.stage.track.terrain.height(bq) - pp2.y, best2]))
	if DevArgs.has("--househero") or _arg_str("--freecam=") != "":
		get_tree().create_timer(0.35).timeout.connect(func() -> void:
			if not is_instance_valid(race):
				return
			var fc := Camera3D.new()
			race.add_child(fc)
			var pp: Vector3 = race.player.global_position
			if DevArgs.has("--househero"):
				var best := INF
				var bp := Vector2.ZERO
				for pl in race.stage.scenery.placements:
					if str(pl["kind"]) in ["house", "barn", "cabin"]:
						var d: float = (pl["pos"] as Vector2).distance_to(Vector2(pp.x, pp.z))
						if d < best:
							best = d
							bp = pl["pos"]
				var to := Vector2(pp.x, pp.z) - bp
				var dir := to.normalized()
				var side := Vector2(-dir.y, dir.x)
				var cp := bp + dir * 9.5 + side * 2.5
				var gy: float = maxf(race.stage.track.terrain.height(cp), race.stage.track.terrain.height(bp))
				fc.fov = 42.0
				fc.global_position = Vector3(cp.x, gy + 3.4, cp.y)
				fc.look_at(Vector3(bp.x, race.stage.track.terrain.height(bp) + 2.4, bp.y))
			else:
				var v := _arg_str("--freecam=").split(",")
				fc.fov = 55.0
				fc.global_position = pp + Vector3(float(v[0]), float(v[1]), float(v[2]))
				fc.look_at(pp + Vector3(float(v[3]), float(v[4]), float(v[5])))
			fc.current = true)
	if _arg_float("--scan=", 0.0) > 0.0:
		var sr := _arg_float("--scan=", 0.0)
		var sc := ScanPulse.new()
		sc.setup(race, Vector3.ZERO)
		sc.speed = 0.0
		get_tree().process_frame.connect(func() -> void:
			if is_instance_valid(sc) and race.player:
				var pc := race.player.global_position
				sc.global_position = Vector3(pc.x, pc.y + 0.35, pc.z)
				sc.radius = sr
				sc._mat.set_shader_parameter("center", pc))
	if _arg_float("--minimap=", -1.0) >= 0.0:
		Settings.set_value("hud_minimap", int(_arg_float("--minimap=", 1.0)))   # dev preview
	if DevArgs.has("--butterflies"):
		var bf := Butterflies.new()
		bf.setup(race, race.player)   # dev preview
	if _arg_float("--backlit=", 0.0) > 0.0:
		race.stage.paper_mat.set_shader_parameter("backlit", _arg_float("--backlit=", 0.0))   # dev preview of backlit paper
	if _arg_float("--winter=", 0.0) > 0.0:
		race.stage.set_winter(_arg_float("--winter=", 0.0))   # dev preview of the season blend
	if _arg_float("--phase=", -1.0) >= 0.0:
		race.stage._apply_lighting(_arg_float("--phase=", 0.0))   # dev: freeze the sky at a point of the dawn-to-night journey
		race.player.set_headlight_level(race.stage.headlight_level)
	GameLog.event("FEATURES", race.feature_report())
	race.lighting_changed.connect(_apply_post)
	race.finished.connect(_on_race_finished)
	race.jolt.connect(func(k: float) -> void: _jolt = maxf(_jolt, k))
	race.pause_requested.connect(_pause)
	if _shot.has("hazard"):
		race.skip_to_hazard(_shot["hazard"])
	if _shot.has("at"):
		var at: float = _shot["at"]
		race.skip_to_s(at if at >= 0.0 else race.stage.track.finish_s + at)
		if _shot.has("lat"):
			race.player.place_at(float(at), float(_shot["lat"]))
	_apply_post()
	if not race.autopilot and not _shot.has("path") and DisplayServer.get_name() != "headless" and not DevArgs.has("--nowarm"):
		await ShaderWarmup.run(race.camera)   # compile the rarely used effect shaders now, behind the loading screen
	var burn: CanvasLayer = null
	if not race.autopilot and not _shot.has("path") and DisplayServer.get_name() != "headless":
		burn = _burn_start()   # the loading screen burns away to reveal the race
	_clear_menu()
	_back = Callable()
	_race_open = true
	if burn != null:
		_burn_run(burn)


## Snapshot what is on screen and lay it back over everything as a sheet of paper ready to burn.
func _burn_start() -> CanvasLayer:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return null
	# A readback that comes back black (some phones return an empty frame) would leave a black screen with only the burning
	# edge showing, so in that case there is no burn at all.
	var small := img.duplicate() as Image
	small.resize(16, 9, Image.INTERPOLATE_NEAREST)
	var lum := 0.0
	for yy in 9:
		for xx in 16:
			lum += small.get_pixel(xx, yy).get_luminance()
	if lum / 144.0 < 0.04:
		GameLog.note("BURN", "the loading-screen capture was black; transition skipped")
		return null
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(img)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = BURN_SHADER
	m.set_shader_parameter("a", rect.texture)
	m.set_shader_parameter("progress", 0.0)
	rect.material = m
	layer.add_child(rect)
	return layer


func _burn_run(layer: CanvasLayer) -> void:
	var m := (layer.get_child(0) as TextureRect).material as ShaderMaterial
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("progress", v), 0.0, 1.0, 2.1)
	# Whatever happens to the tween, the overlay is gone after four seconds (a timer that ignores pausing).
	get_tree().create_timer(4.0, true, false, true).timeout.connect(func():
		if is_instance_valid(layer):
			layer.queue_free())
	await tw.finished
	if is_instance_valid(layer):
		layer.queue_free()


const DRAWER_W := 640.0   # width of the Customise drawer
const GRADE_DEFAULT := [Color(0.10, 0.30, 0.34), Color(1.08, 0.97, 0.80)]
const GRADE_PALETTES := {
	"dry_golden": [Color(0.12, 0.27, 0.38), Color(1.11, 0.95, 0.74)],     # long warm light, blue-teal shade
	"dry_noon": [Color(0.10, 0.28, 0.36), Color(1.03, 0.99, 0.90)],       # hard overhead sun: nearly neutral highlights
	"rain_mist": [Color(0.10, 0.27, 0.31), Color(0.97, 1.00, 1.02)],      # green-grey damp, cool highlights
	"rain_overcast": [Color(0.09, 0.21, 0.31), Color(0.96, 0.98, 1.03)],  # slate
	"snow_bright": [Color(0.17, 0.29, 0.50), Color(1.00, 0.99, 0.96)],    # blue shadows on bright snow
	"snow_ice": [Color(0.13, 0.28, 0.52), Color(0.96, 0.99, 1.04)],       # icy blue throughout
}
var _base_exposure := 1.0   # the weather and light exposure, before the eye-adaptation factor
var _jolt := 0.0            # 0..1, set by a hard landing or hit: a brief extra vignette and colour fringe
var _vig_base := 0.35
var _jolt_was := false
var _eye := 1.0             # eye adaptation: rises slowly under cover, so leaving a tunnel is briefly bright and entering one briefly dark
var _hero_art := false   # the loading-art scene sets its own bloom


var _look_a := ""
var _look_b := ""
var _look_t := 1.0
var _luts := {}


## The colour look (lookup table) for the current weather and light.
func _look_name() -> String:
	if race == null or race.stage == null or not bool(Settings.g("film_look")) or Settings.fx_level() < 2 or _hero_art:
		return ""
	var k: String = race.stage.kind()
	var tod: int = race.stage.tod
	if k == "snow":
		return "snow" if tod != 2 else "night"
	if tod == 2:
		return "night"
	if k == "rain":
		return "rain"
	return "golden" if tod == 1 else "day"


func _lut(name: String) -> Texture2D:
	if not _luts.has(name):
		_luts[name] = load("res://assets/luts/%s.png" % name)
	return _luts[name]


func _apply_look(m: ShaderMaterial) -> void:
	var want := _look_name()
	if want == "":
		m.set_shader_parameter("lut_amt", 0.0)
		m.set_shader_parameter("film", 0.0)
		_look_b = ""
		return
	if _look_b == "":
		_look_a = want
		_look_b = want
		_look_t = 1.0
	elif want != _look_b:
		_look_a = _look_b
		_look_b = want
		_look_t = 0.0
	m.set_shader_parameter("lut_a", _lut(_look_a))
	m.set_shader_parameter("lut_b", _lut(_look_b))
	m.set_shader_parameter("lut_mix", _look_t)
	m.set_shader_parameter("lut_amt", 0.6)
	m.set_shader_parameter("film", 0.5)


func _apply_post() -> void:
	var m := post.material as ShaderMaterial
	post.visible = not DevArgs.has("--nopost")   # dev: raw 3D picture (for reading back depth values)
	var ts := int(Settings.g("tilt_shift"))
	var h := float(DisplayServer.window_get_size().y)
	if h <= 0.0:
		h = 720.0
	var bonnet := race != null and not race.attract and ChaseCamera.is_ground_level(int(Settings.g("camera")))
	var depth_focus := Settings.fx_level() >= 2 and int(Settings.g("depth_fx")) >= 2 and race != null and not race.attract
	m.set_shader_parameter("taps", 0 if (bonnet or depth_focus) else [0, 8, 16][clampi(ts, 0, 2)])
	m.set_shader_parameter("max_blur_px", (10.0 if ts == 1 else 15.0) * h / 1080.0)
	m.set_shader_parameter("grain", 0.01 if bool(Settings.g("paper_detail")) else 0.0)
	m.set_shader_parameter("highlight_roll", 1.0 if bonnet else 0.45)
	m.set_shader_parameter("sharpen", 0.6 if Settings.fx_level() >= 2 else 0.0)
	_apply_look(m)
	# Glow (Ultra): a cheap two-ring bloom on the brightest parts of the picture. Not used for the loading art, which sets its own.
	if _hero_art:
		pass
	elif bool(Settings.g("glow")) and Settings.fx_level() >= 2 and race != null and race.stage != null and race.stage.tod != 0:
		# Not in full daylight: the ground and sky are already near white there, so glow only outlines dark objects.
		m.set_shader_parameter("bloom", 1.0)
		m.set_shader_parameter("bloom_peak", 0.7)
		m.set_shader_parameter("bloom_px", 12.0 * h / 1080.0)
		m.set_shader_parameter("bloom_cut", 0.95)
		m.set_shader_parameter("bloom_rings", 2)
		m.set_shader_parameter("bloom_n", 8)
	else:
		m.set_shader_parameter("bloom", 0.0)
	if race and race.stage:
		var wx: Dictionary = race.stage.wx
		_base_exposure = float(wx["exposure"]) * 0.94   # the stronger contrast pivots up, so pull exposure back a little
		m.set_shader_parameter("exposure", _base_exposure * _eye)
		# Storybook grade: a touch more contrast and saturation, teal shadows, warm highlights, a cooler sky.
		m.set_shader_parameter("contrast", float(wx["contrast"]) * 1.12)
		m.set_shader_parameter("saturation", float(wx["sat"]) * 1.22)
		m.set_shader_parameter("tint", wx["tint"])
		m.set_shader_parameter("green_pull", wx["green_pull"])
		var view := race.camera.view_index() if race.camera != null else int(Settings.g("camera"))
		var sky_view := view in [ChaseCamera.LOW, ChaseCamera.BONNET, ChaseCamera.COCKPIT]
		# Mounted views already have dark edges (roof, pillars, dashboard), so they take less vignette.
		var mounted := view in [ChaseCamera.BONNET, ChaseCamera.COCKPIT]
		_vig_base = float(wx["vig"]) + (0.02 if mounted else 0.06)
		m.set_shader_parameter("vignette", _vig_base + _jolt * 0.2)
		var soft := 1.0   # snow and night: less warm-up and sky cooling, so snow does not turn yellow
		if race.stage.kind() == "snow" or race.stage.tod == 2:
			soft = 0.4
		var shadow_amt := 0.35
		var sky_amt := 0.7 * soft
		if race.stage.kind() == "rain":
			# Overcast: no warm highlights, deeper teal shadows and a cool grey-blue sky.
			soft *= 0.5
			shadow_amt = 0.5
			sky_amt = 0.95 * (0.5 if race.stage.tod == 2 else 1.0)
		# Each kind of weather gets its own colour identity: where the shadows lean and what colour the highlights warm to.
		var gp: Array = GRADE_PALETTES.get(str(race.stage.def.get("weather", "")), GRADE_DEFAULT)
		m.set_shader_parameter("grade_shadow", gp[0])
		m.set_shader_parameter("grade_high", gp[1])
		m.set_shader_parameter("grade_shadow_amt", shadow_amt)
		m.set_shader_parameter("grade_high_amt", 0.6 * soft)
		m.set_shader_parameter("grade_sky_cool", sky_amt if sky_view else 0.0)
		m.set_shader_parameter("vig_color", wx["vig_col"])
		m.set_shader_parameter("shadow_tint", Color(wx["leak"]).darkened(0.6))


# --- menu helpers -------------------------------------------------------------------------------

var _race_open := false   # the race is on screen; while it still loads there is nothing to pause, and pausing would freeze the game
var _menu_page := 0   # counts menu pages, so something started on one page can tell when the player has left it


func _clear_menu() -> void:
	_menu_page += 1
	_thaw_renderer()
	_back = Callable()
	if menu.has_meta("tabs"):
		menu.remove_meta("tabs")
	for c in menu.get_children():
		menu.remove_child(c)
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _back.is_valid():
		Sfx.click()
		_back.call()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and _paused:
		_resume()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_tab_next") and menu.has_meta("tabs"):
		_settings_tab = wrapi(_settings_tab + 1, 0, _tab_count())
		_settings()
	elif event.is_action_pressed("ui_tab_prev") and menu.has_meta("tabs"):
		_settings_tab = wrapi(_settings_tab - 1, 0, _tab_count())
		_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _back.is_valid():
			_back.call()
		elif race and not race.attract and not _paused:
			_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if race and not race.attract and race.state != Race.State.DONE:
			_pause()


func _center_box() -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	cc.add_child(v)
	return v


## A full-screen menu page: title tag, a content area and a bottom bar.
func _page(title: String, back: Callable, plain_title := false, scenery: Texture2D = null) -> Dictionary:
	_clear_menu()
	_back = back
	if scenery:
		var landscape := TextureRect.new()
		landscape.texture = scenery
		landscape.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		landscape.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		landscape.mouse_filter = Control.MOUSE_FILTER_IGNORE
		menu.add_child(landscape)
		landscape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.23, 0.13, 0.05, 0.18)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(shade)
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		mc.add_theme_constant_override("margin_" + side, 36 if side in ["left", "right"] else 24)
	menu.add_child(mc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	mc.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	v.add_child(top)
	if title in ["Stage complete", "Race result"]:
		var trials := title == "Stage complete"
		var heading := TextureRect.new()
		heading.texture = preload("res://ui/stage_complete_heading.png") if trials else preload("res://ui/race_result_heading.png")
		heading.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heading.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heading.custom_minimum_size = Vector2(435, 95)
		var grouping := VBoxContainer.new()
		grouping.add_theme_constant_override("separation", -8)
		grouping.add_child(heading)
		var stage: Dictionary = Catalog.stages()[Game.stage_index]
		var subtitle := PaperTheme.strip("Time trial • " + str(stage.variant_name) if trials else str(stage.variant_name) + " • " + Game.mode_name(), 20)
		subtitle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grouping.add_child(subtitle)
		var heading_space := Control.new()
		heading_space.custom_minimum_size = Vector2(435, 52)
		heading_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(heading_space)
		heading_space.add_child(grouping)
	else:
		top.add_child(PaperTheme.plate(title, 40 if plain_title else 34))
	var content := VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	v.add_child(content)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	v.add_child(bar)
	if back.is_valid():
		var bb := _button("Back", back)
		bar.add_child(bb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	return {"top": top, "content": content, "bar": bar}


func _button(text: String, cb: Callable, min_w := 0.0, primary := false) -> Button:
	var b := PaperButton.new()
	b.text = text.to_upper()
	b.primary = primary
	b.focus_mode = Control.FOCUS_ALL
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(func():
		Sfx.click()
		Haptics.impulse(0.1, 0.02)
		cb.call())
	return b


func _focus_first(root: Node) -> void:
	var rows: Array = []
	for button in _focus_controls(root):
		rows.append([button])
	if not rows.is_empty():
		_focus_rows(rows, rows[0][0])


# --- title --------------------------------------------------------------------------------------

## Settings tabs on show: the last one (Debug) only once unlocked.
func _tab_count() -> int:
	return SETTINGS_TABS.size() if _debug_unlocked else SETTINGS_TABS.size() - 1


## Seven quick taps on the Paper Rally logo on the title screen unlock the debug tools until the app closes.
func _on_logo_tap(event: InputEvent) -> void:
	var tapped := (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	if not tapped or _debug_unlocked:
		return
	var now := Time.get_ticks_msec()
	_ver_taps = (_ver_taps + 1) if now - _ver_tap_ms < 1500 else 1
	_ver_tap_ms = now
	if _ver_taps >= DEBUG_TAPS:
		_debug_unlocked = true
		Haptics.impulse(0.6)
		GameLog.note("DEBUG", "debug menu unlocked")
		var note := PaperTheme.tag("Debug menu on", 24)
		note.position = Vector2(48, 24)
		menu.add_child(note)
		var tw := note.create_tween()
		tw.tween_interval(1.6)
		tw.tween_property(note, "modulate:a", 0.0, 0.5)
		tw.tween_callback(note.queue_free)


func _title() -> void:
	get_tree().paused = false
	_paused = false
	_clear_menu()
	_back = _quit_prompt if not OS.has_feature("web") else Callable()
	var backdrop := TextureRect.new()
	backdrop.texture = preload("res://ui/title_desert.jpg")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dust := TitleDust.new()   # faint dust at the car's wheels; follows the stretched backdrop
	backdrop.add_child(dust)
	backdrop.resized.connect(func(): TitleDust.fit(dust, backdrop.size))
	TitleDust.fit(dust, backdrop.size)
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mc.add_theme_constant_override("margin_left", 48)
	mc.add_theme_constant_override("margin_top", roundi(menu.size.y * 0.455))
	mc.add_theme_constant_override("margin_bottom", 36)
	menu.add_child(mc)
	# Invisible hotspot over the logo: seven quick taps show the debug menu (docs/debug-menu.md).
	var logo_tap := Control.new()
	logo_tap.anchor_right = 0.42
	logo_tap.anchor_bottom = 0.43
	logo_tap.mouse_filter = Control.MOUSE_FILTER_STOP
	logo_tap.gui_input.connect(_on_logo_tap)
	menu.add_child(logo_tap)   # added after the margin container so it sits on top of it
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mc.add_child(v)
	# The menu tray: dark corrugated cardboard; the selected item is a folded crimson ribbon.
	var tray := PanelContainer.new()
	tray.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tray.add_theme_stylebox_override("panel", PaperBox.make(Color("#4a3b2c"), Color("#2c2018"), {"radius": 8.0, "shadow": 1.2, "light": 0.5, "margins": Vector4(6, 5, 6, 5)}))
	v.add_child(tray)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	tray.add_child(tv)
	var items: Array = [["Time Trial", func(): _choose_mode(Game.Mode.TIME_TRIAL)], ["Championship" + ("" if Unlock.mode_open(Game.Mode.CHAMPIONSHIP) else "  ·  FULL GAME"), func(): _choose_mode(Game.Mode.CHAMPIONSHIP)],
		["Race vs AI", func(): _choose_mode(Game.Mode.RACE)], ["Settings", func():
			_settings_return = _title
			_settings()]]
	if not OS.has_feature("web"):
		items.append(["Quit", _quit_prompt])
	var ribbon := PaperBox.make(PaperCraft.RED, PaperCraft.RED_DARK, {"radius": 6.0, "fold": 16.0, "flap": Color("#f08a74"), "shadow": 0.5, "light": 0.8})
	var plain := PaperTheme.card(PaperTheme.CREAM, PaperTheme.EDGE, 3, 1)
	for it: Array in items:
		var tb := _button(String(it[0]), it[1], 340)
		tb.custom_minimum_size.y = 46
		tb.add_theme_stylebox_override("normal", plain)
		tb.add_theme_stylebox_override("pressed", ribbon)
		tb.add_theme_stylebox_override("hover", ribbon)
		tb.add_theme_stylebox_override("hover_pressed", ribbon)
		tb.add_theme_stylebox_override("focus", ribbon)
		for cn in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			tb.add_theme_color_override(cn, Color("#f7f0e0"))
		tb.add_theme_color_override("font_color", PaperTheme.INK)
		tb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.add_theme_constant_override("h_separation", 20)
		tb.add_theme_font_size_override("font_size", 30)
		tv.add_child(tb)
	var pads := Input.get_connected_joypads()
	var hint := "Controller connected: %s" % Input.get_joy_name(pads[0]) if pads.size() > 0 else "Tip: pair a Bluetooth or USB-C controller any time"
	var ht := PaperTheme.tag(hint, 18)
	ht.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(ht)
	_focus_first(v)


func _quit_prompt() -> void:
	_clear_menu()
	_back = _title
	var v := _center_box()
	v.add_child(PaperTheme.tag("Quit Paper Rally?", 36))
	v.add_child(_button("Keep playing", _title, 300))
	v.add_child(_button("Quit", _quit_game, 300))
	_focus_first(v)


## Really close the game. On Android, quit() only finishes the activity and the process can linger in the background
## (it looks as if the app was minimised), so the process is ended too once settings are saved.
func _quit_game() -> void:
	Settings.save_settings()
	get_tree().quit()
	if OS.has_feature("android"):
		await get_tree().create_timer(0.35).timeout
		OS.kill(OS.get_process_id())


func _choose_mode(m: int) -> void:
	if not Unlock.mode_open(m):
		_unlock_card(_title, "Championship is part of the full game.")
		return
	if m == Game.Mode.CHAMPIONSHIP and not Game.champ_saved.is_empty() and Game.resume_championship():
		_champ_continue()
		return
	Game.mode = m
	_car_select()


## A championship was left part way through: carry on, or start another. The unfinished one is kept until the first round of
## a new one has been driven, so changing your mind here loses nothing.
func _champ_continue() -> void:
	_clear_menu()
	_back = _title
	var v := _center_box()
	v.add_child(PaperTheme.tag("Championship in progress", 40))
	var place := Game.standings().map(func(r: Dictionary) -> String: return str(r["name"])).find("You") + 1
	v.add_child(_note("%s  ·  Round %d of %d\nYou are P%d with %d points, driving the %s." % [Game.current_series()["name"], Game.champ_round + 1,
		Game.champ_total_rounds(), place, int(Game.champ_points.get("You", 0)), Catalog.cars()[Game.car_index]["name"]]))
	v.add_child(_button("Continue", _champ_intro, 420))
	v.add_child(_button("Start new", _car_select, 420))
	v.add_child(_button("Back", _title, 420))
	_focus_first(v)


## The "Unlock the full game" card. `back` returns to the screen the player came from; `reason` says what they ran into.
## What is free and what is locked is listed in scripts/autoload/unlock.gd. The price and the purchase come from Google Play.
func _unlock_card(back: Callable, reason := "") -> void:
	_clear_menu()
	_back = back
	var v := _center_box()
	Unlock.forget_answer()
	v.add_child(PaperTheme.tag("Unlock the full game", 40))
	if reason != "":
		v.add_child(_note(reason))
	v.add_child(_note("All 38 cars  ·  every location in all four lengths, forward and reverse\nRallycross circuits  ·  Championship\nOne purchase. No ads, no subscription."))
	var msg := _note("")
	msg.visible = false
	var say := func(t: String):
		msg.text = t
		msg.visible = t != ""
	var buy := _button("Unlock full game", func(): say.call(Unlock.purchase()), 420)
	v.add_child(buy)
	v.add_child(msg)
	v.add_child(_button("Restore purchase", func(): say.call(Unlock.restore()), 420))
	if _debug_unlocked and Unlock.test_switch_allowed():
		v.add_child(_button("Test unlock (debug menu only)", func(): Unlock.set_full(true, "debug"), 420))
	v.add_child(_button("Not now", back, 420))
	var paint := func():
		buy.text = ("Unlock full game" + ("  ·  " + Unlock.price_text if Unlock.price_text != "" else "")).to_upper()
		say.call(Unlock.status_text)
	paint.call()
	# Google Play answers later: repaint the price, and leave this card as soon as the game is unlocked.
	var on_store := func():
		if Unlock.is_full():
			back.call()
		else:
			paint.call()
	Unlock.store_changed.connect(on_store)
	v.tree_exiting.connect(func(): Unlock.store_changed.disconnect(on_store))
	_focus_first(v)


# --- car select ----------------------------------------------------------------------------------

func _car_select() -> void:
	var pg := _page("Choose your car", _title)
	var content: VBoxContainer = pg["content"]
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	content.add_child(row)
	var preview := CarPreview.new()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.stretch = true
	row.add_child(preview)
	var info := PaperSheet.new(10)
	info.deco = PaperSheet.Deco.CLIP
	info.custom_minimum_size.x = 470
	row.add_child(info)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 2)
	info.add_child(iv)
	var name_wrap := PanelContainer.new()
	name_wrap.add_theme_stylebox_override("panel", PaperBox.make(PaperTheme.CREAM, PaperTheme.EDGE, {"radius": 3.0, "shadow": 0.5, "margins": Vector4(16, 4, 16, 6)}))
	iv.add_child(name_wrap)
	var name_row := HBoxContainer.new()
	name_wrap.add_child(name_row)
	var name_l := Label.new()
	name_l.add_theme_font_override("font", PaperCraft.font("cond", 900))
	name_l.add_theme_font_size_override("font_size", 34)
	name_l.add_theme_color_override("font_color", PaperTheme.INK)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	name_row.add_child(name_l)
	# Padlock (locked) or FREE tag (free) at the end of the name plate; nothing once the game is unlocked.
	var name_badge := HBoxContainer.new()
	name_badge.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_child(name_badge)
	var ribbon := Label.new()
	ribbon.text = "FULL GAME"
	ribbon.add_theme_font_override("font", PaperCraft.font("cond", 900))
	ribbon.add_theme_font_size_override("font_size", 26)
	ribbon.add_theme_color_override("font_color", PaperTheme.INK)
	var rib_style := PaperCraft.rounded(Color("#f0cf6a"), 3, PaperTheme.INK, 3, 0)
	rib_style.content_margin_left = 16
	rib_style.content_margin_right = 16
	rib_style.content_margin_top = 2
	rib_style.content_margin_bottom = 4
	ribbon.add_theme_stylebox_override("normal", rib_style)
	ribbon.position = Vector2(40, 40)
	ribbon.rotation = deg_to_rad(-8.0)
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(ribbon)
	var desc_wrap := PanelContainer.new()
	desc_wrap.add_theme_stylebox_override("panel", PaperBox.make(Color("#efe2bd"), PaperCraft.KRAFT_LIGHT, {"radius": 2.0, "shadow": 0.6, "margins": Vector4(12, 4, 12, 6)}))
	iv.add_child(desc_wrap)
	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 16)
	desc.custom_minimum_size.x = 380
	desc_wrap.add_child(desc)
	var bars := {}
	for stat in [["Top speed", "top"], ["Acceleration", "accel"], ["Grip", "grip"], ["Handling", "steer"]]:
		var l := Label.new()
		l.text = String(stat[0]).to_upper()
		l.add_theme_font_override("font", PaperCraft.font("cond", 800))
		l.add_theme_font_size_override("font_size", 15)
		iv.add_child(l)
		var pb := StatBar.new()
		pb.custom_minimum_size = Vector2(380, 12)
		iv.add_child(pb)
		bars[stat[1]] = pb
	var go_ref: Array = [null]
	var strip_ref: Array = [null]
	var cls_f := [-1]
	var refresh := func():
		var c: Dictionary = Catalog.livery(Catalog.cars()[Game.car_index], Game.livery)
		var open_car := Unlock.car_open(Game.car_index)
		name_l.text = String(c["name"]).to_upper()
		for b in name_badge.get_children():
			b.queue_free()
		if not open_car:
			name_badge.add_child(MenuCards.LockBadge.new(34.0))
		elif not Unlock.is_full():
			name_badge.add_child(MenuCards.free_tag(20))
		ribbon.visible = not open_car
		preview.modulate = Color.WHITE if open_car else Color(0.82, 0.8, 0.78)
		if go_ref[0] != null:
			(go_ref[0] as Button).text = "Select" if open_car else "Unlock"
			(go_ref[0] as Button).text = (go_ref[0] as Button).text.to_upper()
		if strip_ref[0] != null:
			(strip_ref[0] as Callable).call()
		desc.text = "%s  ·  %s class  -  %s drive\n%s" % [c["class"], Catalog.class_name_of_id(String(c["id"])), {"rwd": "Rear", "fwd": "Front", "awd": "Four-wheel"}[c["drive"]], c["desc"]]
		for k in bars.keys():
			bars[k].value = clampf((float(c[k]) - 0.8) / 0.38, 0.05, 1.0)
			bars[k].queue_redraw()
		preview.show_car(c, Game.car_index + 1)
	var nav_gap := Control.new()
	nav_gap.custom_minimum_size.y = 8
	iv.add_child(nav_gap)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	iv.add_child(nav)
	# Filter: -2 shows only the free cars, -1 every car, otherwise only that class is stepped through.
	var in_filter := func(i: int) -> bool:
		var f: int = cls_f[0]
		return f == -1 or (f == -2 and Unlock.car_open(i)) or (f >= 0 and Catalog.car_class(i) == f)
	var step_car := func(dir: int):
		var n := Catalog.cars().size()
		var i := Game.car_index
		for _k in n:
			i = (i + dir + n) % n
			if in_filter.call(i):
				break
		Game.car_index = i
		refresh.call()
	var prev := _button("<", func(): step_car.call(-1), 80)
	var nxt := _button(">", func(): step_car.call(1), 80)
	nav.add_child(prev)
	nav.add_child(nxt)
	# Class chips sit above the whole car screen, not inside the stats panel.
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var chip_btns: Array = []
	var chip_names: Array = []
	if not Unlock.is_full():
		chip_names.append("Free")
	chip_names.append("All cars")
	chip_names.append_array(Catalog.CLASS_NAMES)
	# Chip 0 is "Free" while the game is locked, so every chip's filter value is its position minus the offset.
	var chip_off := 2 if not Unlock.is_full() else 1
	var paint_chips := func():
		for ci in chip_btns.size():
			var on: bool = (ci - chip_off) == int(cls_f[0])
			(chip_btns[ci] as Button).add_theme_stylebox_override("normal", PaperTheme.box(PaperTheme.CREAM_HI) if on else PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 12, 6))
	for ci in chip_names.size():
		var cidx := ci
		var chip := _button(str(chip_names[ci]), func():
			cls_f[0] = cidx - chip_off
			paint_chips.call()
			# Land on a car in that filter if the current one isn't in it.
			if not in_filter.call(Game.car_index):
				step_car.call(1)
			else:
				refresh.call(), 150)
		chips.add_child(chip)
		chip_btns.append(chip)
	content.add_child(chips)
	content.move_child(chips, 0)
	paint_chips.call()
	# A strip of nearby cars along the bottom, each with a padlock or a FREE tag, so free cars are easy to spot.
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	pg.bar.add_child(strip)
	pg.bar.move_child(strip, 1)
	strip_ref[0] = func():
		for t in strip.get_children():
			t.queue_free()
		var cars := Catalog.cars()
		var matching: Array[int] = []
		for i in cars.size():
			if in_filter.call(i):
				matching.append(i)
		var cur := matching.find(Game.car_index)
		var first := clampi(cur - 3, 0, maxi(0, matching.size() - 7))
		for k in range(first, mini(first + 7, matching.size())):
			var ci: int = matching[k]
			var tile := Button.new()
			tile.text = String(cars[ci]["name"]).to_upper()
			tile.focus_mode = Control.FOCUS_NONE
			tile.custom_minimum_size = Vector2(108, 54)
			tile.clip_text = true
			tile.add_theme_font_override("font", PaperCraft.font("cond", 800))
			tile.add_theme_font_size_override("font_size", 15)
			tile.add_theme_color_override("font_color", PaperTheme.INK)
			var tile_box: StyleBox = PaperTheme.box(PaperTheme.CREAM_HI, PaperCraft.RED, 3, 8, 4) if ci == Game.car_index else PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 8, 4)
			tile_box.content_margin_bottom = 22   # room for the padlock / FREE tag under the name
			tile_box.content_margin_left = 6
			tile_box.content_margin_right = 6
			tile.add_theme_stylebox_override("normal", tile_box)
			tile.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if not Unlock.car_open(ci):
				tile.modulate = Color(0.85, 0.83, 0.8)
				var lk := MenuCards.LockBadge.new(22.0)
				lk.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
				lk.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				lk.grow_vertical = Control.GROW_DIRECTION_BEGIN
				lk.offset_right = -3
				lk.offset_bottom = -2
				tile.add_child(lk)
			elif not Unlock.is_full():
				var ft := MenuCards.free_tag(11)
				ft.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
				ft.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				ft.grow_vertical = Control.GROW_DIRECTION_BEGIN
				ft.offset_right = -3
				ft.offset_bottom = -2
				tile.add_child(ft)
			tile.pressed.connect(func():
				Sfx.click()
				Game.car_index = ci
				refresh.call())
			strip.add_child(tile)
	var liv := _button("Livery: %s" % Catalog.LIVERY_NAMES[Game.livery], func(): pass, 0)
	liv.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	liv.pressed.connect(func():
		Game.livery = (Game.livery + 1) % 3
		liv.text = "Livery: %s" % Catalog.LIVERY_NAMES[Game.livery]
		refresh.call())
	iv.add_child(liv)
	var go := _button("Select", func():
		if not Unlock.car_open(Game.car_index):
			_unlock_card(_car_select, "This car is part of the full game.")
			return
		Game.save()
		if Game.mode == Game.Mode.CHAMPIONSHIP:
			_series_select()
		else:
			_event_type(), 200)
	nav.add_child(go)
	go_ref[0] = go
	refresh.call()
	_focus_rows([chip_btns, [prev, nxt, go], [liv], _focus_controls(pg.bar)], go)


class StatBar:
	extends Control
	var value := 0.5

	func _draw() -> void:
		# Five chamfered paper ticks: filled ones in red, the rest in pale kraft.
		var n := 5
		var gap := 6.0
		var w := (size.x - gap * (n - 1)) / float(n)
		var lit := clampi(int(ceil(value * float(n))), 1, n)
		for k in n:
			var r := Rect2(Vector2(k * (w + gap), 0), Vector2(w, size.y))
			var o := PaperCraft.paper_outline(r, 0, 3.0, 0.0, 0.0, 0.0)
			draw_colored_polygon(o, PaperCraft.RED if k < lit else Color("#e2d2b2"))
			draw_polyline(o + PackedVector2Array([o[0]]), PaperCraft.INK, 2.0, true)


class CarPreview:
	extends SubViewportContainer
	## A turntable of the paper car in its own little world.
	var vp: SubViewport
	var holder: Node3D
	var mat: ShaderMaterial
	var t := 0.0

	func _ready() -> void:
		vp = SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		add_child(vp)
		mat = ShaderMaterial.new()
		mat.shader = Stage.paper_shader()
		mat.set_shader_parameter("fibre", Stage.fibre_tex())
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("#f4eee4")
		env.ambient_light_energy = 0.22
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var key := DirectionalLight3D.new()
		key.light_color = Color("#fbeedd")
		key.light_energy = 0.5
		key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
		key.shadow_enabled = not Settings.no_shadow_lights()
		vp.add_child(key)
		var fill := DirectionalLight3D.new()
		fill.light_color = Color("#f2dcc2")
		fill.light_energy = 0.3
		fill.rotation = Vector3(deg_to_rad(-30), 0, 0)
		vp.add_child(fill)
		var cam := Camera3D.new()
		cam.fov = 28
		cam.position = Vector3(0, 6.2, 9.8)
		vp.add_child(cam)
		cam.look_at(Vector3(0, 0.6, 0))
		var b := PaperKit.Builder.new(9)
		b.card(PaperKit.blob(3.3, 0, 0, 7, 0.05, 3, 30, 0.85), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, -0.04, 0)), Color("#d9d2b4"), {"thick": 0.06, "edge": 0.06})
		var disc := MeshInstance3D.new()
		disc.mesh = b.mesh()
		disc.material_override = mat
		vp.add_child(disc)
		holder = Node3D.new()
		vp.add_child(holder)

	func show_car(c: Dictionary, num: int) -> void:
		for ch in holder.get_children():
			ch.queue_free()
		var m := CarModel.build(c, num, mat)
		holder.add_child(m["root"])

	func _process(delta: float) -> void:
		t += delta
		if holder:
			holder.rotation.y = t * 0.6


var governor: PerfGovernor
var _blur := 0.0


## Mild radial speed blur (High quality only): the screen edges smear a little as the car gets quick.
func _process(delta: float) -> void:
	# Music for menus, loading screens and the live backgrounds; silent while a real race (or its results page) is up.
	Sfx.music_on(race == null or race.attract)
	if post == null or post.material == null:
		return
	var want := 0.0
	if Settings.fx_level() >= 2 and bool(Settings.g("speed_fx")) and race != null and not race.attract and race.player != null \
			and race._intro_t < 0.0 and race.state == Race.State.RACING:
		want = clampf((race.player.speed() - 18.0) / 30.0, 0.0, 1.0)
	_blur = lerpf(_blur, want, clampf(delta * 3.0, 0.0, 1.0))
	# Eye adaptation: under a tunnel, covered bridge or arch the eye opens up slowly (and is dazzled for a moment on leaving).
	var cover := 0.0
	if Settings.fx_level() >= 1 and race != null and not race.attract and race.stage != null and race.player != null and race.state == Race.State.RACING:
		cover = race.stage.cover_at(race.player.s)
	_eye = move_toward(_eye, 1.0 + 0.16 * cover, delta * 0.7)
	if race != null and race.stage != null and not _hero_art:
		(post.material as ShaderMaterial).set_shader_parameter("exposure", _base_exposure * _eye)
	(post.material as ShaderMaterial).set_shader_parameter("speed_blur", _blur)
	if _look_t < 1.0:
		_look_t = minf(1.0, _look_t + delta / 1.6)   # crossfade between colour looks when the weather or light changes
		(post.material as ShaderMaterial).set_shader_parameter("lut_mix", _look_t)
	_jolt = 1.0 if DevArgs.has("--jolt") else maxf(0.0, _jolt - delta * 3.2)   # dev: --jolt holds the effect for a render
	(post.material as ShaderMaterial).set_shader_parameter("chroma", (_blur + _jolt * 0.6) if Settings.fx_level() >= 2 else 0.0)
	if not _hero_art and (_jolt > 0.0 or _jolt_was):
		(post.material as ShaderMaterial).set_shader_parameter("vignette", _vig_base + _jolt * 0.2)
	_jolt_was = _jolt > 0.0
	var pm := post.material as ShaderMaterial
	pm.set_shader_parameter("shimmer", 0.0)   # exhaust heat shimmer removed
	# Brake-disc heat: only after hard braking, only over the player's wheels.
	var heat := 0.0
	if Settings.fx_level() >= 1 and race != null and not race.attract and race.player != null and race.camera != null:
		var pc: Car = race.player
		var vp := get_viewport()
		var cam3 := vp.get_camera_3d()
		heat = clampf((pc.disc_heat() - 0.45) * 2.0, 0.0, 1.0)
		# The wobble belongs over the wheel itself: size it from how big the wheel looks on screen, and drop it once the wheels are small
		# (the chase cameras), where the four patches merged into a shimmer over the whole car.
		var wheel_px := 0.0
		if cam3 != null:
			var view_h := 2.0 * pc.global_position.distance_to(cam3.global_position) * tan(deg_to_rad(cam3.fov) * 0.5)
			wheel_px = pc.wheel_r / maxf(view_h, 0.1)   # wheel radius as a fraction of screen height
		heat *= smoothstep(0.02, 0.045, wheel_px)
		pm.set_shader_parameter("disc_r", clampf(wheel_px * 1.1, 0.015, 0.04))
		if heat > 0.0 and cam3 != null:
			var names := ["disc_a", "disc_b", "disc_c", "disc_d"]
			var size := vp.get_visible_rect().size
			for i in 4:
				var uvp := Vector2(-1, -1)
				if i < pc._wheels.size():
					var wp: Vector3 = (pc._wheels[i] as Node3D).global_position
					if not cam3.is_position_behind(wp):
						var sp := cam3.unproject_position(wp)
						uvp = Vector2(sp.x / size.x, sp.y / size.y)
						if uvp.x < 0.0 or uvp.x > 1.0 or uvp.y < 0.0 or uvp.y > 1.0:
							uvp = Vector2(-1, -1)
				pm.set_shader_parameter(names[i], uvp)
	pm.set_shader_parameter("disc_heat", heat)
	# Sun glare (Ultra with Glow on): a soft glow round the low sun whenever it is in view, in any camera.
	var glare := 0.0
	var glare_uv := Vector2(0.5, 0.3)
	if bool(Settings.g("glow")) and Settings.fx_level() >= 2 and race != null and race.stage != null and race.camera != null and not race.attract \
			and race.stage.kind() != "rain":
		var sd: Vector3 = race.stage.key_light.global_basis.z
		var alt := rad_to_deg(asin(clampf(sd.y, -1.0, 1.0)))
		if alt > 0.5 and alt < 38.0:
			var sw: Vector3 = race.camera.global_position + sd * 800.0
			if not race.camera.is_position_behind(sw):
				glare_uv = race.camera.unproject_position(sw) / Vector2(get_viewport().get_visible_rect().size)
				var on_screen := clampf(1.0 - maxf(absf(glare_uv.x - 0.5) - 0.5, absf(glare_uv.y - 0.5) - 0.5) / 0.25, 0.0, 1.0)
				var low := clampf(1.0 - (alt - 4.0) / 34.0, 0.25, 1.0)
				glare = on_screen * low * 0.24
	(post.material as ShaderMaterial).set_shader_parameter("glare", glare)
	(post.material as ShaderMaterial).set_shader_parameter("glare_uv", glare_uv)
	var hz := 0.0
	var hy := 0.45
	if race != null and race.stage != null and race.camera != null and not race.attract and race.stage.kind() == "dry" and (DevArgs.has("--haze")):
		var fwd: Vector3 = -race.camera.global_basis.z
		var flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var hp: Vector3 = race.camera.global_position + flat * 900.0
		if not race.camera.is_position_behind(hp):
			hy = race.camera.unproject_position(hp).y / get_viewport().get_visible_rect().size.y
			hz = 1.0
	(post.material as ShaderMaterial).set_shader_parameter("road_haze", hz)
	(post.material as ShaderMaterial).set_shader_parameter("haze_y", hy)


# --- stage / series select --------------------------------------------------------------------------

func _weather_style(kind: String) -> StyleBoxFlat:
	var col: Color = {"dry": Color("#f3dfb0"), "rain": Color("#cfd8dc"), "snow": Color("#e4e4f2")}[kind]
	return PaperTheme.box(col)


func _navigation_tip(noun: String) -> String:
	if MenuCards.controller_present():
		return "Tip: Use your controller or arrow keys to navigate."
	if DisplayServer.is_touchscreen_available():
		return "Tip: Swipe left/right to browse more %s." % noun
	return "Tip: Use the arrow keys or click to browse %s." % noun


func _tip_tag(text: String, bar: HBoxContainer) -> void:
	var tag := PaperTheme.strip(text, 18, false, true)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.rotation = deg_to_rad(-1.0)
	bar.add_child(tag)


func _subtitle(content: VBoxContainer, text: String) -> void:
	var sub := PaperTheme.strip(text, 24, true)
	sub.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(sub)


## Choose between point-to-point stages and closed circuits.
func _event_type() -> void:
	var pg := _page(Game.mode_name(), _car_select)
	var content: VBoxContainer = pg.content
	_subtitle(content, "Select Event Type")
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	center.add_child(row)
	var arena_index := Catalog.locations().size() * Catalog.VARIANTS.size()
	var defs := [
		{"title": "STAGES", "sub": "Point-to-point rally routes with unique terrain challenges.",
			"image": preload("res://ui/event_stages.jpg"), "circuits": false},
		{"title": "CIRCUITS", "sub": "Closed-loop rallycross with mixed-surface challenges.",
			"image": preload("res://ui/event_circuits.jpg"), "circuits": true},
	]
	var cards: Array = []
	for d in defs:
		var card := MenuCards.Card.new().setup({"title": d.title, "sub": d.sub, "image": d.image, "size": Vector2(500, 400), "title_size": 56, "sub_size": 22,
			"locked": bool(d.circuits) and not Unlock.is_full(), "free": not bool(d.circuits) and not Unlock.is_full()})
		var circuits: bool = d.circuits
		card.pressed.connect(func():
			Sfx.click()
			if circuits and not Unlock.is_full():
				_unlock_card(_event_type, "Rallycross circuits are part of the full game.")
			elif circuits and not bool(Settings.g("joker_intro_seen")):
				_joker_intro(func(): _stage_carousel(true))
			else:
				_stage_carousel(circuits))
		row.add_child(card)
		cards.append(card)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.bar.add_child(spacer)
	_tip_tag(_navigation_tip("options"), pg.bar)
	_focus_rows([cards, _focus_controls(pg.bar)], cards[1 if Game.stage_index >= arena_index else 0])
	await get_tree().process_frame
	for i in cards.size():
		MenuCards.pop_in(cards[i], 0.05 + i * 0.1)


## Settings > Benchmark: a card over the menu that shows progress, then the results.
# --- automatic test -----------------------------------------------------------------------------
## Plays a list of scenarios with the autopilot, measures them and writes a report. Survives crashes: see AutoTest.
var _at_running := false
var _at_cancel := false
var _at_banner: Label
var _at_cli := false


func _autotest_boot() -> void:
	var st := AutoTest.load_state()
	if AutoTest.note_crash_if_any(st, GameLog.prev_unclean, GameLog.prev_text):
		AutoTest.save_state(st)
	var flag := ""
	for a in DevArgs.all():
		if a == "--autotest" or a.begins_with("--autotest="):
			flag = a.substr(11) if a.length() > 11 else "full"
			_at_cli = true
	# Android cannot take command-line arguments, so tools/android/stage_survey.ps1 drops a request file instead.
	var req_path := "user://autotest_request.txt"
	if FileAccess.file_exists(req_path):
		flag = FileAccess.get_file_as_string(req_path).strip_edges()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(req_path))
		if flag != "":
			st = {}   # a new request replaces any older unfinished run
			_at_cli = true
	if not st.is_empty() and bool(st.get("active", false)):
		if flag == "":
			await _autotest_resume_prompt(st)
		else:
			_autotest_run(st)
		return
	if flag != "":
		_autotest_run(_autotest_new(flag))


func _autotest_new(suite_name: String) -> Dictionary:
	return {"active": true, "suite": suite_name, "idx": 0, "in_scenario": false, "results": [], "list": AutoTest.suite(suite_name),
		"build": FileAccess.get_file_as_string("res://build_id.txt").strip_edges() if FileAccess.file_exists("res://build_id.txt") else "dev",
		"preset": str(Settings.g("preset")), "render_scale": Settings.g("render_scale"), "fps": Settings.g("fps"),
		"orig": {"gfx": _gfx_snapshot(), "weather_turns": Settings.g("weather_turns"), "camera": Settings.g("camera"), "time_moves": Settings.g("time_moves"), "glass_fx": Settings.g("glass_fx"), "opponents": Settings.g("opponents"), "car": Game.car_index, "shadows": Settings.g("shadows"), "msaa": Settings.g("msaa"), "render_scale": Settings.g("render_scale")}}


func _autotest_resume_prompt(st: Dictionary) -> void:
	var done := (st["results"] as Array).size()
	var total := (st["list"] as Array).size()
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", PaperTheme.INK)
	lbl.position = Vector2(48, 640)
	menu.add_child(lbl)
	var cancel := [false]   # an array, because a lambda only gets a copy of a plain local
	var btn := _button("Cancel the test", func(): cancel[0] = true, 300)
	btn.position = Vector2(48, 580)
	menu.add_child(btn)
	for k in range(6, 0, -1):
		lbl.text = "An automatic test was interrupted (%d of %d done). Resuming in %d..." % [done, total, k]
		await get_tree().create_timer(1.0).timeout
		if not is_instance_valid(lbl):
			return   # the player went to another menu: do not start a test over it (it is offered again next launch)
		if cancel[0]:
			break
	lbl.queue_free()
	btn.queue_free()
	if cancel[0]:
		_autotest_finish(st, true)
	else:
		_autotest_run(st)


func _autotest_run(st: Dictionary) -> void:
	if _at_running:
		return
	_at_running = true
	Unlock.force_full = true   # tests use every car and stage
	Settings.hold_saves = true
	_at_cancel = false
	GameLog.note("TEST", "suite %s started at scenario %d of %d" % [str(st.get("suite", "?")), int(st["idx"]) + 1, (st["list"] as Array).size()])
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_at_banner = Label.new()
	_at_banner.add_theme_font_size_override("font_size", 22)
	_at_banner.add_theme_color_override("font_color", Color.WHITE)
	_at_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_at_banner.add_theme_constant_override("outline_size", 6)
	_at_banner.position = Vector2(16, 8)
	layer.add_child(_at_banner)
	var stop := _button("Stop test", func(): _at_cancel = true, 200)
	stop.theme = PaperTheme.get_theme()
	stop.position = Vector2(16, 56)
	layer.add_child(stop)
	var list: Array = st["list"]
	var comparing := not list.is_empty() and bool(list[0].get("comparison", false))
	if comparing:
		governor.set_process(false)
	while int(st["idx"]) < list.size() and not _at_cancel:
		var i := int(st["idx"])
		st["in_scenario"] = true
		AutoTest.save_state(st)
		_at_banner.text = "Automatic test %d/%d: %s" % [i + 1, list.size(), str(list[i]["label"])]
		var r := await _autotest_scenario(list[i])
		(st["results"] as Array).append(r)
		st["idx"] = i + 1
		st["in_scenario"] = false
		AutoTest.save_state(st)
	layer.queue_free()
	if comparing:
		governor.set_process(true)
	_at_running = false
	Unlock.force_full = false
	_autotest_finish(st, _at_cancel)


func _autotest_finish(st: Dictionary, cancelled: bool) -> void:
	Settings.hold_saves = false   # the player's own settings are written back below
	Settings.scale_override = 1.0
	var orig: Dictionary = st.get("orig", {})
	Game.time_of_day = -1
	Game.weather_override = -1
	if orig.has("camera"):
		Settings.set_value("camera", orig["camera"])
		Settings.set_value("time_moves", orig["time_moves"])
		Settings.set_value("glass_fx", orig.get("glass_fx", true))
		Settings.set_value("opponents", orig.get("opponents", 5))
		Settings.set_value("weather_turns", orig.get("weather_turns", false))
		_gfx_restore(orig.get("gfx", {}))
		Settings.set_value("snow_depth", orig.get("gfx",{}).get("snow_depth",true))
		for gk in ["shadows", "msaa", "render_scale"]:
			if orig.has(gk):
				Settings.set_value(gk, orig[gk])
		Game.car_index = int(orig.get("car", Game.car_index))
	st["active"] = false
	st["in_scenario"] = false
	AutoTest.save_state(st)
	var report := AutoTest.format_report(st) + ("\n(stopped early)" if cancelled else "")
	var f := FileAccess.open(AutoTest.REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(report)
		f.close()
	_clear_race()
	var auto_path := GameLog.export_to_file()   # a full log file is written after every test
	if _at_cli:
		print(report)
		print("EXPORT ", GameLog.export_to_file())
		var bad := (st["results"] as Array).any(func(r): return str(r["result"]) != "OK")
		get_tree().quit(1 if bad else 0)
		return
	_title()
	_autotest_view(func(): _title(), auto_path)


## A hazard that this stage really has (barrier kind, bridge or a track feature), rotating so different ones get tested.
var _hz_rot := 0


func _autotest_hazard(stage_i: int) -> String:
	var tr := Track.new()
	var def: Dictionary = Catalog.stages()[stage_i]
	var opts: Array = []
	if race != null and race.stage != null:
		tr = race.stage.track
		for bar in tr.barriers:
			if str(bar["kind"]) not in opts:
				opts.append(str(bar["kind"]))
		if not tr.bridges.is_empty():
			opts.append("bridge")
		for f in tr.features:
			if str(f["type"]) not in opts:
				opts.append(str(f["type"]))
	if opts.is_empty():
		return ""
	_hz_rot += 1
	return str(opts[_hz_rot % opts.size()])


func _gfx_snapshot() -> Dictionary:
	var d := {"preset": Settings.g("preset"), "relief": Settings.g("relief"), "glow": Settings.g("glow"), "dirt_depth": Settings.g("dirt_depth"), "light_halos": Settings.g("light_halos"), "popups": Settings.g("popups")}
	for k in Settings.GRAPHICS_KEYS + Settings.GRAPHICS_EXTRA + ["base_preset","snow_depth","debug_hud"]:
		d[k] = Settings.g(k)
	return d


func _gfx_restore(d: Dictionary) -> void:
	if d.is_empty():
		return
	for k in d.keys():
		Settings.data[k] = d[k]
	Settings.save_settings()
	Settings.apply()
	Settings.changed.emit("preset")


## A small JPEG of what the player would see, kept with the report (user://autotest_shots/).
func _autotest_shot(label: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() > 1000:
		img.resize(1000, int(1000.0 * img.get_height() / img.get_width()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://autotest_shots"))
	var nm := label.to_lower()
	for ch in ["[", "]", "#", " ", "/", "(", ")", ":", ",", "'"]:
		nm = nm.replace(ch, "_")
	nm = nm.lstrip("_")
	img.save_jpg("user://autotest_shots/%s.jpg" % nm, 0.82)


## A menu screen instead of a race: build it, let it settle, then watch frame times for sc.secs seconds.
func _autotest_menu_scenario(sc: Dictionary) -> Dictionary:
	Game.mode = Game.Mode.TIME_TRIAL
	Game.stage_index = 0
	Game.car_index = int(sc.get("car", 0))
	Settings.data.merge({"fps": 0, "supersample": 1.0, "render_scale": 1.0, "season": 0, "show_fps": false, "debug_hud": false}, true)
	Settings.apply_preset(str(sc.get("tier", "medium")))
	Settings.scale_override = 1.0
	Settings.apply()
	match str(sc["screen"]):
		"title": _title()
		"car": _car_select()
		"event": _event_type()
		"stages": _stage_carousel(false)
		"settings": _settings()
	GameLog.event("TEST", "scenario: %s" % str(sc["label"]))
	var res := {"label": sc["label"], "stage": 0, "result": "OK", "comparison": true}
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var temp0 := AutoTest.device_temp()
	await get_tree().create_timer(3.0).timeout   # settle: shaders, fonts and the 3D preview
	var frames: Array = []
	var t_end := Time.get_ticks_msec() + int(sc["secs"]) * 1000
	var prev := Time.get_ticks_usec()
	var worst := 0.0
	var hitches := 0
	var draws := 0
	var vram := 0.0
	while Time.get_ticks_msec() < t_end and not _at_cancel:
		await get_tree().process_frame
		var cur := Time.get_ticks_usec()
		var ms := float(cur - prev) / 1000.0
		prev = cur
		frames.append(ms)
		worst = maxf(worst, ms)
		if ms > 50.0:
			hitches += 1
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		vram = maxf(vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
	if frames.is_empty():
		res["result"] = "STOPPED"
		return res
	var sorted := frames.duplicate()
	sorted.sort()
	var mean := 0.0
	for m in frames:
		mean += float(m)
	mean /= float(frames.size())
	res["fps"] = 1000.0 / maxf(mean, 0.001)
	res["low1"] = 1000.0 / maxf(AutoTest.percentile(sorted, 0.99), 0.001)
	res["worst"] = worst
	res["hitches"] = hitches
	res["mem0"] = mem0
	res["mem1"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	res["t0"] = temp0
	res["t1"] = AutoTest.device_temp()
	res["vram"] = vram
	res["draws"] = draws
	res["s"] = 0.0
	res["flags"] = []
	res["counts"] = GameLog.counts.duplicate()
	GameLog.note("TEST", "menu done: %s fps=%d low1=%d worst=%dms" % [str(sc["label"]), int(res["fps"]), int(res["low1"]), int(worst)])
	_title()
	await get_tree().process_frame
	return res


func _autotest_scenario(sc: Dictionary) -> Dictionary:
	if sc.has("screen"):
		return await _autotest_menu_scenario(sc)
	Game.mode = Game.Mode.RACE if int(sc.get("mode", 0)) == 2 else Game.Mode.TIME_TRIAL
	Game.stage_index = int(sc["stage"])
	Game.time_of_day = int(sc["tod"])
	Game.weather_override = int(sc["wx"])
	Settings.set_value("camera", int(sc["cam"]))
	Settings.set_value("time_moves", bool(sc["moves"]))
	Settings.set_value("glass_fx", bool(sc.get("glass", true)))
	Settings.set_value("weather_turns", bool(sc.get("turn", false)))
	if sc.has("tier"):
		var tr := str(sc["tier"])
		if sc.get("comparison", false):
			Settings.data.merge({"fps": 0, "supersample": 1.0, "render_scale": 1.0, "season": 0, "show_fps": false, "debug_hud": false, "snow_depth": true}, true)
		Settings.apply_preset(tr)
		Settings.set_value("dirt_depth", tr != "low")
	_at_set_undo = {}
	for k in (sc.get("set", {}) as Dictionary):
		_at_set_undo[k] = Settings.g(k)   # put back after this run, so one run's switch never leaks into the next
		Settings.set_value(k, (sc["set"] as Dictionary)[k])
	Settings.scale_override = float(sc.get("scale", 1.0))
	Settings.apply()
	if sc.has("car"):
		Game.car_index = int(sc["car"])
	if sc.has("opp"):
		Settings.set_value("opponents", int(sc["opp"]))
	_shot["autopilot"] = true
	# Loading screen: how long it takes and how smooth it is (frame times sampled while _start_race runs).
	var load_t0 := Time.get_ticks_msec()
	var load_frames: Array = []
	var load_prev := [Time.get_ticks_usec()]
	var load_sampler := func():
		var cur := Time.get_ticks_usec()
		load_frames.append(float(cur - load_prev[0]) / 1000.0)
		load_prev[0] = cur
	get_tree().process_frame.connect(load_sampler)
	await _start_race()
	get_tree().process_frame.disconnect(load_sampler)
	var load_ms := Time.get_ticks_msec() - load_t0
	var load_sum := 0.0
	var load_worst := 0.0
	for lf in load_frames:
		load_sum += float(lf)
		load_worst = maxf(load_worst, float(lf))
	_shot.erase("autopilot")
	GameLog.event("TEST", "scenario: %s" % str(sc["label"]))
	if sc.has("at"):
		race.skip_to_s(float(sc["at"]))
	if bool(sc.get("hazard", false)):
		var hz := _autotest_hazard(int(sc["stage"]))
		if hz != "":
			race.skip_to_hazard(hz)
			GameLog.event("TEST", "start moved to the first %s" % hz)
	var shot_done := false
	var last_probe := Time.get_ticks_msec()
	var damage_samples := 0
	var damage_us := 0
	var contact_peak_us := 0
	var next_bump := float(sc.get("bump", 0))
	var stuck_events := 0
	GameLog.note("TEST", "scenario start: %s (stage %d, %d s)" % [str(sc["label"]), int(sc["stage"]), int(sc["secs"])])
	var res := {"label": sc["label"], "stage": sc["stage"], "result": "OK", "load_ms": load_ms,
		"load_fps": 1000.0 * float(load_frames.size()) / maxf(load_sum, 1.0), "load_worst": load_worst,
		"cap_asked": int(Settings.g("fps")), "pace_drops": 0}
	var pace0: int = governor.pace_drops if governor != null else 0
	var comparison := bool(sc.get("comparison", false))
	if comparison:
		res.merge({"stage_id": race.stage.def.id, "weather": race.stage.def.weather, "camera": race.camera.view_index(),
			"settings": _gfx_snapshot(), "cap": Engine.max_fps, "scale": get_viewport().scaling_3d_scale,
			"viewport": str(get_viewport().size), "power_start": GameLog.power_text()})
	var frames: Array = []
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var temp0 := AutoTest.device_temp()
	var t0 := Time.get_ticks_msec()
	var t_end := t0 + int(sc["secs"]) * 1000
	var worst := 0.0
	var hitches := 0
	var draws := 0
	var vram := 0.0
	var last_s := race.player.s
	var last_move := t0
	var last_move_rt := 0.0
	var stuck := false
	var seen := {}        # problem name -> times seen (screen look, stalls)
	var stalls := 0
	_probe_prev = -1.0
	_probe_same = 0
	_probe_proc = 0
	var stream_peak_us := 0
	var previous_us := Time.get_ticks_usec()
	var unwedge0 := int(GameLog.counts.get("UNWEDGE", 0))
	var err0 := int(GameLog.counts.get("ERROR", 0))
	var trend_every := float(sc.get("trend", 0.0))
	var trend_next := t0 + int(trend_every * 1000.0)
	var trend: Array = []
	var trend_ms := 0.0
	var trend_n := 0
	while Time.get_ticks_msec() < t_end and not _at_cancel and race != null and race.state != Race.State.DONE:
		await get_tree().process_frame
		if race == null:
			break
		var now := Time.get_ticks_msec()
		var ms := get_process_delta_time() * 1000.0
		var current_us := Time.get_ticks_usec()
		if comparison:
			ms = (current_us - previous_us) / 1000.0
		previous_us = current_us
		if now - t0 > (5000 if comparison else 1500):
			var stream_us := race.stage.scenery.stream_us if race.stage.scenery else 0
			stream_peak_us = maxi(stream_peak_us, stream_us)
			frames.append(ms)
			trend_ms += ms
			trend_n += 1
			worst = maxf(worst, ms)
			if ms > 50.0:
				hitches += 1
			if ms > 400.0:
				stalls += 1
				GameLog.event("STALL", "one frame took %d ms at t=%.1fs (s=%.0f stream_us=%d brake=%.2f)" % [int(ms), float(now - t0) / 1000.0, race.player.s, stream_us, race.player.service_brake])
		if bool(sc.get("shots", false)) and now - t0 > 2000 and (now - t0) / 700 != int(sc.get("_last_shot", -1)):
			sc["_last_shot"] = (now - t0) / 700
			_autotest_shot("%s_s%04d" % [str(sc["label"]), int(race.player.s)])
		if bool(sc.get("shot", false)) and not shot_done and now - t0 > int(sc.get("shot_at", 9000)):
			shot_done = true
			_autotest_shot(str(sc["label"]))
		if not comparison and now - last_probe > 1500 and DisplayServer.get_name() != "headless":
			last_probe = now
			for pf in _autotest_probe(float(now - t0) / 1000.0):
				seen[pf] = int(seen.get(pf, 0)) + 1
		if trend_every > 0.0 and now >= trend_next:
			trend_next += int(trend_every * 1000.0)
			var tp := {"t": float(now - t0) / 1000.0, "fps": 1000.0 * float(trend_n) / maxf(trend_ms, 1.0),
				"mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
				"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
			trend.append(tp)
			trend_ms = 0.0
			trend_n = 0
			GameLog.note("TREND", "t=%ds fps=%d mem=%dMB vram=%dMB nodes=%d objs=%d draws=%d s=%d" % [int(tp["t"]), int(tp["fps"]), int(tp["mem"]), int(tp["vram"]), int(tp["nodes"]), int(tp["objs"]), int(tp["draws"]), int(race.player.s)])
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		vram = maxf(vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)
		# Measured in race time, not wall time, so a very slow machine cannot look "stuck" while the race has hardly started.
		if absf(race.player.s - last_s) > 3.0 or race.state != Race.State.RACING:
			last_s = race.player.s
			last_move_rt = race.race_time
		elif race.race_time - last_move_rt > 10.0:
			stuck = true
			stuck_events += 1
			GameLog.event("TEST", "autopilot stuck at s=%.0f; putting the car back on the road" % race.player.s)
			race.player.place_at(race.player.s, 0.0)
			last_move_rt = race.race_time
		# Identical scripted contacts without changing the autopilot trajectory.
		if sc.get("damage_test",false) and damage_samples < 6 and now-t0 >= 6000+damage_samples*1100:
			var target: Car = race.player
			var impact := target.pos + target.right_axis()*target.half_wid
			var began := Time.get_ticks_usec()
			target.add_damage(impact,16.)
			var contact_us := Time.get_ticks_usec()-began
			damage_us += contact_us
			contact_peak_us = maxi(contact_peak_us,contact_us)
			damage_samples += 1
		if next_bump > 0.0 and float(now - t0) / 1000.0 > next_bump and race.state == Race.State.RACING:
			next_bump += float(sc["bump"])
			var pl: Car = race.player
			var side := 1.0 if int(next_bump) % 2 == 0 else -1.0
			pl.vel += race.stage.track.nrm[pl.track_i] * side * 22.0
			GameLog.event("TEST", "forced knock towards the %s side" % ("right" if side > 0.0 else "left"))
	if frames.is_empty():
		res["result"] = "STOPPED"
		GameLog.end_level("autotest scenario stopped")
		_clear_race()
		await get_tree().process_frame
		return res
	var sorted := frames.duplicate()
	sorted.sort()
	var mean := 0.0
	for m in frames:
		mean += float(m)
	mean = mean / maxf(1.0, float(frames.size()))
	res["fps"] = 1000.0 / maxf(mean, 0.001)
	res["pace_drops"] = (governor.pace_drops - pace0) if governor != null else 0
	if comparison:
		if sc.get("damage_test",false):
			res.damage_hits = damage_samples
			res.damage_us = damage_us
			res.contact_peak_us = contact_peak_us
			res.apply_us = race.player.damage_apply_us
			res.apply_peak_us = race.player.damage_peak_us
			res.worker_us = race.player.damage_worker_us
			res.damage_vertices = race.player.damage_vertex_count()
			res.damage_pending = race.player.damage_pending()
			res.dents = race.player.body_dents
			res.hinges = race.player.loose_panels.size()
		res.frames = frames.size()
		res.sample_s = frames.size() * mean / 1000.
		res.power_end = GameLog.power_text()
		res.partial = _at_cancel or Time.get_ticks_msec() < t_end
		for pct in [50,90,95,99]:
			res["p%d_ms" % pct] = AutoTest.percentile(sorted,pct / 100.)
		for budget in [30,60]:
			var missed := 0
			for duration in frames:
				if duration > 1000. / budget + .5:
					missed += 1
			res["over_%dfps_budget_pct" % budget] = 100. * missed / frames.size()
		var window := maxi(1,frames.size()/3)
		var first_ms := 0.
		var last_ms := 0.
		for j in window:
			first_ms += frames[j]
			last_ms += frames[-1-j]
		res.first_third_fps = 1000. * window / maxf(first_ms,.001)
		res.last_third_fps = 1000. * window / maxf(last_ms,.001)
	res["low1"] = 1000.0 / maxf(AutoTest.percentile(sorted, 0.99), 0.001)
	res["worst"] = worst
	res["stream_peak_us"] = stream_peak_us
	res["hitches"] = hitches
	res["mem0"] = mem0
	res["t0"] = temp0
	res["t1"] = AutoTest.device_temp()
	res["mem1"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	res["vram"] = vram
	res["draws"] = draws
	res["s"] = race.player.s if race else last_s
	res["stuck"] = stuck
	res["stuck_events"] = stuck_events
	if not trend.is_empty():
		res["trend"] = trend
	res["counts"] = GameLog.counts.duplicate()
	# Anything that points at a real problem turns the scenario from OK to FLAG, with the reasons listed in the report.
	var flags: Array = []
	for pk in seen.keys():
		var label := {"blank": "the screen went black", "glitch": "dark screen with orange lines (the black-screen glitch)", "frozen": "the picture froze while the car was moving", "not drawing": "the game ran but frames stopped reaching the screen"}
		flags.append("%s (%d look%s)" % [str(label.get(pk, pk)), int(seen[pk]), "" if int(seen[pk]) == 1 else "s"])
	if stalls > 0:
		flags.append("%d frame(s) took over 400 ms (worst %d ms)" % [stalls, int(worst)])
	var wedged := int(GameLog.counts.get("UNWEDGE", 0)) - unwedge0
	if wedged > 0:
		flags.append("a car was wedged against scenery %d time(s) and had to be lifted out" % wedged)
	if stuck:
		flags.append("the autopilot got stuck and was put back on the road")
	if float(res["fps"]) < 20.0 and OS.has_feature("android"):
		flags.append("very slow: %d fps average" % int(res["fps"]))
	var errs := int(GameLog.counts.get("ERROR", 0)) - err0
	if errs > 0:
		flags.append("%d error line(s) in the log during this run" % errs)
	res["flags"] = flags
	if not flags.is_empty():
		res["result"] = "FLAG"
	GameLog.note("TEST", "scenario done: %s fps=%d low1=%d worst=%dms hitches=%d mem %d->%d vram=%d stuck=%s" % [str(sc["label"]), int(res["fps"]), int(res["low1"]), int(worst), hitches, int(mem0), int(res["mem1"]), int(vram), str(stuck)])
	GameLog.end_level("autotest scenario done")
	for uk in _at_set_undo.keys():
		Settings.set_value(uk, _at_set_undo[uk])
	Settings.scale_override = 1.0
	Settings.apply()
	_clear_race()
	await get_tree().process_frame
	await get_tree().process_frame
	GameLog.note("ORPHANS", GameLog.orphan_summary())
	GameLog.note("PROCESS", GameLog.power_text())
	# A pause on the quiet menu between runs lets the phone cool, so heat does not skew the comparison with the next run.
	var cool := int(sc.get("cool", 0))
	if cool > 0:
		GameLog.note("TEST", "cooling down for %d s" % cool)
		for _c in cool:
			if _at_cancel:
				break
			await get_tree().create_timer(1.0).timeout
	# Then wait for the battery to cool to a steady start temperature (when the phone reports it), up to a limit, so runs are comparable.
	var t_now := float(AutoTest.device_temp().get("batt", -1.0))
	if t_now > AutoTest.COOL_TARGET_C and not _at_cancel:
		GameLog.note("TEST", "waiting for the phone to cool: %.1f C, target %.1f C, up to %d s" % [t_now, AutoTest.COOL_TARGET_C, AutoTest.COOL_MAX_S])
		var waited := 0
		while waited < AutoTest.COOL_MAX_S and not _at_cancel:
			await get_tree().create_timer(5.0).timeout
			waited += 5
			t_now = float(AutoTest.device_temp().get("batt", -1.0))
			if t_now <= AutoTest.COOL_TARGET_C:
				break
		res["cooled_s"] = waited
		GameLog.note("TEST", "cool wait over after %d s at %.1f C" % [waited, t_now])
	return res


## Looks at what is really on screen every second or two. Returns the problems it saw ("blank", "frozen", "glitch",
## "not drawing") so the scenario can be flagged, and logs every look so a display glitch shows up in the export.
var _probe_prev := -1.0
var _probe_same := 0
var _probe_proc := 0
var _probe_drawn := 0


func _autotest_probe(t: float) -> Array:
	var found: Array = []
	var proc := Engine.get_process_frames()
	var drawn := Engine.get_frames_drawn()
	# The game keeps running but nothing reaches the screen: process frames advance and drawn frames do not.
	if _probe_proc > 0 and proc - _probe_proc > 30 and drawn - _probe_drawn < 5:
		found.append("not drawing")
		GameLog.event("BLANK", "t=%.0f NOT DRAWING: %d game frames but only %d drawn since the last look" % [t, proc - _probe_proc, drawn - _probe_drawn])
	_probe_proc = proc
	_probe_drawn = drawn
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		GameLog.event("SCREEN", "t=%.0f could not read the screen" % t)
		return found
	img.resize(32, 18, Image.INTERPOLATE_NEAREST)
	var sum := 0.0
	var dark := 0
	var orange := 0
	for y in 18:
		for x in 32:
			var c := img.get_pixel(x, y)
			var l := c.get_luminance()
			sum += l
			if l < 0.03:
				dark += 1
			if c.r > 0.15 and c.g < c.r * 0.7 and c.b < 0.1:
				orange += 1
	var mean := sum / 576.0
	var tag := "SCREEN"
	var note := ""
	if dark > 520:
		note = "  MOSTLY BLACK"
		tag = "BLANK"
		found.append("blank")
	elif dark > 380 and orange >= 2:
		note = "  DARK WITH ORANGE LINES (the black-screen glitch)"
		tag = "BLANK"
		found.append("glitch")
	var moving: bool = race != null and race.player != null and race.state == Race.State.RACING and race.player.speed() > 3.0
	if absf(mean - _probe_prev) < 0.00001:
		_probe_same += 1
		note += "  UNCHANGED since last look (x%d)" % _probe_same
		if _probe_same >= 3 and moving:
			found.append("frozen")
			tag = "BLANK"
			note += "  FROZEN while the car moves"
	else:
		_probe_same = 0
	_probe_prev = mean
	GameLog.event(tag, "t=%.0f brightness=%.3f dark_cells=%d/576 orange_cells=%d%s" % [t, mean, dark, orange, note])
	return found


var _at_set_undo := {}
var _at_sel := "tiers"
var _at_stage := 17   # stage for the long tests; -1 = every forward stage
var _at_preset := "ultra"   # preset for the tests that offer a choice (feature sweep, cockpit cost, resolution scale)


## The suite name to run: the long tests carry the chosen stage and preset ("sweep:17:low", "long:all", "resscale:low").
func _at_suite_name(key: String) -> String:
	for e: Dictionary in AutoTest.CATALOG:
		if str(e["key"]) == key:
			var out := key
			if bool(e.get("staged", false)):
				out += ":%s" % ("all" if _at_stage < 0 else str(_at_stage))
			if bool(e.get("preset_pick", false)):
				out += ":" + _at_preset
			return out
	return key
var _at_more := false   # the older checks (stability, crash hunts) stay hidden unless asked for


## The test planner: pick a suite from a drop-down, see what it covers and how long it takes, start it. Results sit beside it.
func _autotest_view(back: Callable, exported := "") -> void:
	var pg := _page("Automatic test", back, true)
	var content: VBoxContainer = pg["content"]
	content.add_theme_constant_override("separation", 14)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(cols)

	# ---- left: the planner card
	var plan := PanelContainer.new()
	plan.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 12, 8))
	plan.custom_minimum_size = Vector2(560, 0)
	cols.add_child(plan)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 7)
	plan.add_child(pv)
	var kicker := Label.new()
	kicker.text = "CHOOSE A TEST"
	kicker.add_theme_font_size_override("font_size", 18)
	kicker.add_theme_color_override("font_color", PaperTheme.ACCENT)
	var nav := HBoxContainer.new()
	pv.add_child(nav)
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(kicker)
	# A scrolling list of tests, grouped, instead of a drop-down: easy to drag on a touch screen.
	var pick_scroll := ScrollContainer.new()
	pick_scroll.custom_minimum_size = Vector2(0, 128)
	pick_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pick_scroll.scroll_deadzone = 5
	pick_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pick_scroll.get_v_scroll_bar().custom_minimum_size.x = 28
	for direction in [-1,1]:
		var step: int = direction
		var page := _button("Up" if step < 0 else "Down",func():
			pick_scroll.scroll_vertical += step * maxi(60,int(pick_scroll.size.y)-60),112)
		page.custom_minimum_size.y = 54
		nav.add_child(page)
	pick_scroll.follow_focus = true
	pv.add_child(pick_scroll)
	var pick_list := VBoxContainer.new()
	pick_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick_list.mouse_filter = Control.MOUSE_FILTER_PASS
	pick_list.add_theme_constant_override("separation", 6)
	pick_scroll.add_child(pick_list)
	var pick_btns := {}
	var last_group := ""
	for entry: Dictionary in AutoTest.CATALOG:
		if bool(entry.get("hidden", false)) and not _at_more:
			continue
		if str(entry["group"]) != last_group:
			last_group = str(entry["group"])
			var gl := Label.new()
			gl.text = last_group.to_upper()
			gl.add_theme_font_size_override("font_size", 15)
			gl.add_theme_color_override("font_color", PaperTheme.ACCENT)
			pick_list.add_child(gl)
		var tb := _button(str(entry["name"]), func(): pass, 0)
		tb.add_theme_color_override("font_color", PaperTheme.INK)
		tb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		tb.mouse_filter = Control.MOUSE_FILTER_PASS
		tb.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		tb.clip_text = true
		tb.custom_minimum_size.y = 54
		tb.add_theme_font_size_override("font_size", 22)
		pick_list.add_child(tb)
		pick_btns[str(entry["key"])] = tb
	if not _at_more:
		var more := _button("Show older tests", func():
			_at_more = true
			_autotest_view(back, exported), 0)
		more.custom_minimum_size.y = 44
		more.add_theme_font_size_override("font_size", 18)
		pick_list.add_child(more)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 34)
	title.visible = false   # the drop-down already shows the name
	pv.add_child(title)
	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 20)
	desc.custom_minimum_size = Vector2(500, 0)
	pv.add_child(desc)
	var facts := Label.new()
	facts.add_theme_font_size_override("font_size", 17)
	pv.add_child(facts)
	# Stage chooser for the long tests: step through the forward stages, or run them all.
	var stage_row := HBoxContainer.new()
	stage_row.add_theme_constant_override("separation", 8)
	pv.add_child(stage_row)
	var stage_lbl := Label.new()
	stage_lbl.add_theme_font_size_override("font_size", 20)
	stage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_lbl.clip_text = true
	var refresh_ref := [Callable()]
	var stage_ids := AutoTest.forward_stages()
	var step_stage := func(dir: int) -> void:
		# order: all, then each forward stage
		var pos := -1 if _at_stage < 0 else stage_ids.find(_at_stage)
		pos = posmod(pos + 1 + dir, stage_ids.size() + 1) - 1
		_at_stage = -1 if pos < 0 else stage_ids[pos]
		(refresh_ref[0] as Callable).call()
	var prev_b := _button("<", func(): step_stage.call(-1), 0)
	var next_b := _button(">", func(): step_stage.call(1), 0)
	for sb: Button in [prev_b, next_b]:
		sb.custom_minimum_size = Vector2(64, 50)
	stage_row.add_child(prev_b)
	stage_row.add_child(stage_lbl)
	stage_row.add_child(next_b)
	# Preset chooser for the tests that can run at any preset.
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	pv.add_child(preset_row)
	var preset_lbl := Label.new()
	preset_lbl.add_theme_font_size_override("font_size", 20)
	preset_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var step_preset := func(dir: int) -> void:
		var tp: Array = AutoTest.TEST_PRESETS
		_at_preset = str(tp[posmod(tp.find(_at_preset) + dir, tp.size())])
		(refresh_ref[0] as Callable).call()
	var pprev_b := _button("<", func(): step_preset.call(-1), 0)
	var pnext_b := _button(">", func(): step_preset.call(1), 0)
	for pb2: Button in [pprev_b, pnext_b]:
		pb2.custom_minimum_size = Vector2(64, 50)
	preset_row.add_child(pprev_b)
	preset_row.add_child(preset_lbl)
	preset_row.add_child(pnext_b)
	var start := _button("Start this test", func(): pass, 0)
	start.custom_minimum_size = Vector2(0, 84)
	start.add_theme_font_size_override("font_size", 34)
	start.add_theme_stylebox_override("normal", PaperTheme.box(PaperTheme.ACCENT, PaperTheme.EDGE, 3, 12, 6))
	start.add_theme_stylebox_override("hover", PaperTheme.box(PaperTheme.ACCENT.lightened(0.12), PaperTheme.EDGE, 3, 12, 6))
	start.add_theme_stylebox_override("pressed", PaperTheme.box(PaperTheme.ACCENT.darkened(0.12), PaperTheme.EDGE, 3, 12, 2))
	start.add_theme_color_override("font_color", Color("#fff6e4"))
	start.add_theme_color_override("font_hover_color", Color("#fff6e4"))
	start.add_theme_color_override("font_pressed_color", Color("#fff6e4"))
	pv.add_child(start)
	var fine := Label.new()
	fine.text = "Leave the phone alone while it runs. If the game crashes, reopen it and the test carries on."
	fine.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fine.add_theme_font_size_override("font_size", 16)
	fine.modulate = Color(1, 1, 1, 0.75)
	pv.add_child(fine)

	var show_suite := func(key: String, animate: bool) -> void:
		_at_sel = key
		var entry: Dictionary = {}
		for e: Dictionary in AutoTest.CATALOG:
			if str(e["key"]) == key:
				entry = e
		var staged_entry := bool(entry.get("staged", false))
		stage_row.visible = staged_entry
		preset_row.visible = bool(entry.get("preset_pick", false))
		preset_lbl.text = "Preset: %s" % _at_preset.capitalize()
		if staged_entry:
			stage_lbl.text = "Stage: ALL forward stages" if _at_stage < 0 else "Stage: %s" % str((Catalog.stages()[_at_stage] as Dictionary)["name"])
		var sm := AutoTest.summary(AutoTest.suite(_at_suite_name(key)))
		title.text = str(entry["name"])
		desc.text = str(entry["desc"])
		start.text = "Start  ·  %d runs, about %d min" % [int(sm["runs"]), int(sm["minutes"])]
		facts.text = "Stages %d   |   Cars %d   |   Weather %d   |   Cameras %d" % [sm.stages, sm.cars, sm.weather, sm.cameras]
		if animate:
			for n: Control in [title, desc]:
				n.modulate.a = 0.0
				n.create_tween().tween_property(n, "modulate:a", 1.0, 0.2)
	var paint_picks := func():
		for k in pick_btns.keys():
			var pb: Button = pick_btns[k]
			if str(k) == _at_sel:
				pb.add_theme_stylebox_override("normal", PaperTheme.box(PaperTheme.CREAM_HI))
			else:
				pb.remove_theme_stylebox_override("normal")
	refresh_ref[0] = func(): show_suite.call(_at_sel, false)
	show_suite.call(_at_sel, false)
	paint_picks.call()
	pick_scroll.ensure_control_visible.call_deferred(pick_btns[_at_sel])
	for k in pick_btns.keys():
		var kk: String = str(k)
		(pick_btns[k] as Button).pressed.connect(func():
			show_suite.call(kk, true)
			paint_picks.call())
	start.pressed.connect(func():
		start.disabled = true
		while governor.is_benchmarking():
			await get_tree().process_frame
			if not is_instance_valid(start):
				return
		_autotest_run(_autotest_new(_at_suite_name(_at_sel))))

	# ---- right: results
	var res := PanelContainer.new()
	res.add_theme_stylebox_override("panel", PaperTheme.box(Color("#efe3c8"), PaperTheme.EDGE, 3, 12, 8))
	res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(res)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	res.add_child(rv)
	var report := FileAccess.get_file_as_string(AutoTest.REPORT_PATH) if FileAccess.file_exists(AutoTest.REPORT_PATH) else ""
	var rk := Label.new()
	rk.text = "LAST REPORT"
	rk.add_theme_font_size_override("font_size", 18)
	rk.add_theme_color_override("font_color", PaperTheme.ACCENT)
	rv.add_child(rk)
	var head := Label.new()
	head.add_theme_font_size_override("font_size", 24)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.text = _at_headline(report)
	rv.add_child(head)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	rv.add_child(btns)
	var copy_btn := _button("Copy report", func(): pass, 0)
	copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_btn.add_theme_font_size_override("font_size", 22)
	copy_btn.disabled = report == ""
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(report)
		copy_btn.text = "Copied %d KB" % maxi(1, report.length() / 1024))
	btns.add_child(copy_btn)
	var ex_btn := _button("Export full log", func(): pass, 0)
	ex_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ex_btn.add_theme_font_size_override("font_size", 22)
	btns.add_child(ex_btn)
	var ex_note := Label.new()
	ex_note.add_theme_font_size_override("font_size", 15)
	ex_note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	ex_note.text = ("Log saved to " + exported) if exported != "" else ""
	ex_note.visible = exported != ""
	ex_btn.pressed.connect(func():
		var pth := GameLog.export_to_file()
		ex_note.text = ("Log saved to " + pth) if pth != "" else "Could not write the file."
		ex_note.visible = true
		ex_btn.text = "Exported")
	rv.add_child(ex_note)
	var crash_files: Array = []
	var d := DirAccess.open("user://")
	if d != null:
		for fn in d.get_files():
			if fn.begins_with("autotest_crash_"):
				crash_files.append(fn)
	if not crash_files.is_empty():
		var crow := HBoxContainer.new()
		crow.add_theme_constant_override("separation", 10)
		rv.add_child(crow)
		var cpick := OptionButton.new()
		cpick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cpick.add_theme_font_size_override("font_size", 20)
		for fn in crash_files:
			cpick.add_item("Crash log: " + str(fn).replace("autotest_crash_", "run ").replace(".log", ""))
			cpick.set_item_metadata(cpick.item_count - 1, "user://" + str(fn))
		crow.add_child(cpick)
		var cbtn := _button("Copy", func(): pass, 0)
		cbtn.add_theme_font_size_override("font_size", 22)
		cbtn.pressed.connect(func():
			DisplayServer.clipboard_set(GameLog.compact(FileAccess.get_file_as_string(str(cpick.get_selected_metadata()))))
			cbtn.text = "Copied")
		crow.add_child(cbtn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(scroll)
	var lbl := Label.new()
	lbl.text = report if report != "" else "No test has been run yet. Pick one on the left."
	lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 14)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["monospace", "Courier New", "DejaVu Sans Mono"])
	lbl.add_theme_font_override("font", mono)
	scroll.add_child(lbl)


## A one-line answer for the top of the report card: which suite, how many runs, how many problems.
func _at_headline(report: String) -> String:
	if report == "":
		return "Nothing yet"
	var suite_name := ""
	var tail := ""
	for l in report.split("\n"):
		if l.begins_with("AUTOTEST"):
			suite_name = l.split("suite=")[1].split(" ")[0] if l.contains("suite=") else ""
		if l.contains(" scenarios done,"):
			tail = l
	if tail == "":
		return suite_name
	return "%s: %s" % [suite_name, tail.replace("scenarios done,", "runs done,")]


func _benchmark_ui() -> void:
	var overlay := ColorRect.new()
	overlay.color = Color(0.1, 0.06, 0.12, 0.85)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(overlay)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 10, 8))
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(centre)
	centre.add_child(card)
	card.custom_minimum_size = Vector2(620, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	card.add_child(col)
	var title := Label.new()
	title.text = "Benchmark"
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", PaperTheme.ACCENT)
	col.add_child(title)
	var body := Label.new()
	body.text = "Running the demo race at your current settings…"
	body.add_theme_font_size_override("font_size", 24)
	body.add_theme_color_override("font_color", PaperTheme.INK)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(0, 24)
	col.add_child(bar)
	var close := _button("Close", func(): overlay.queue_free(), 160)
	close.visible = false
	col.add_child(close)
	if DisplayServer.get_name() == "headless" or governor == null:
		body.text = "The benchmark needs a device with a screen."
		close.visible = true
		bar.visible = false
		return
	governor.benchmark_progress.connect(func(f): if is_instance_valid(bar): bar.value = f)
	governor.benchmark_done.connect(func(r: Dictionary):
		if not is_instance_valid(body):
			return
		var avg: float = r.avg_fps
		var low1: float = r.low1_fps
		var target := 1000.0 / float(r.target_ms)
		var verdict := "Smooth" if avg >= target * 0.95 and low1 >= target * 0.7 else ("Playable" if avg >= target * 0.75 else "Too heavy: try a lower preset")
		body.text = "Average: %.0f fps (target %.0f)\nSlowest 1%%: %.0f fps\n95%% of frames under %.1f ms\nDraw calls %d, triangles %dk, render scale %d%%\nResult: %s" % [
			avg, target, low1, r.p95_ms, r.draw_calls, int(r.triangles) / 1000, int(float(r.scale) * 100.0), verdict]
		bar.visible = false
		close.visible = true, CONNECT_ONE_SHOT)
	governor.run_benchmark()


## First visit to Circuits: the animated Joker explainer, then on to the circuit carousel.
func _joker_intro(done: Callable) -> void:
	var intro := JokerIntro.new()
	menu.add_child(intro)
	intro.finished.connect(func():
		Settings.set_value("joker_intro_seen", true)
		intro.queue_free()
		done.call())


## A sliding carousel of locations (or circuits) with previews, best times and page dots.
## The entries of the stage pickers, each stage directly followed by its reverse. Every entry says which stage-details page
## it opens: `param` is a location index (rally) or location count + circuit position, and `reverse` the direction.
func _stage_entries(rally: bool, circuits: bool) -> Array:
	var routes := Catalog.VARIANTS.size()
	var loc_n := Catalog.locations().size()
	var out: Array = []
	if rally:
		var variant := int(Catalog.stages()[Game.stage_index].variant) % routes
		for li in loc_n:
			for rev in [false, true]:
				var sd: Dictionary = Catalog.locations()[li]
				var st: Dictionary = Catalog.stages()[li * routes + variant]
				out.append({"param": li, "reverse": rev, "sd": sd, "title": str(sd.name) + (" (Reverse)" if rev else ""), "circuit": false,
					"preview": st, "loc_id": str(sd.get("loc_id", sd.id)), "record_stage": (Catalog.reverse_rally_index(li, variant) if rev else li * routes + variant)})
	if circuits:
		var stages := Catalog.stages()
		var indices := {}
		for i in stages.size():
			if stages[i].get("circuit", false):
				indices[stages[i].id] = i
		for id: String in indices:
			if stages[indices[id]].get("reverse", false):
				continue
			for rev in [false, true]:
				var si: int = indices[id + "_rev" if rev else id]
				var sd: Dictionary = stages[si]
				out.append({"param": loc_n + si - loc_n * routes, "reverse": rev, "sd": sd, "title": str(sd.name), "circuit": true,
					"preview": sd, "loc_id": str(sd.get("loc_id", sd.id)), "record_stage": si})
	return out


func _stage_carousel(circuits: bool, focus := -1, focus_reverse := false) -> void:
	var pg := _page(Game.mode_name(), _event_type)
	var content: VBoxContainer = pg.content
	_subtitle(content, "Select Circuit" if circuits else "Select Stage")
	var routes := Catalog.VARIANTS.size()
	var entries: Array = _stage_entries(not circuits, circuits)
	var items: Array = []
	for e: Dictionary in entries:
		var sd: Dictionary = e.sd
		# No text over the preview: only a small sticker for circuits and for reversed stages.
		var stickers: Array[String] = []
		if bool(e.reverse) and not circuits:
			stickers.append("Reverse")
		var stage_locked: bool = not Unlock.location_open(str(e.loc_id)) or (bool(e.reverse) and not Unlock.is_full())
		var item := {"title": str(sd.name), "title_size": 25, "size": Vector2(260, 280), "badge": " · ".join(stickers),
			"image": Catalog.stage_preview(e.preview), "locked": stage_locked, "free": not stage_locked and not Unlock.is_full()}
		if circuits:
			item["route"] = sd
			item["reverse_plate"] = bool(e.reverse)
		items.append(item)
	# Open on the entry that matches the current stage; a given focus is a location (or circuit) number.
	var start := 0
	var cur_stage: Dictionary = Catalog.stages()[Game.stage_index]
	for ei in entries.size():
		var e: Dictionary = entries[ei]
		if focus >= 0:
			if int(e.param) == focus and bool(e.reverse) == focus_reverse:
				start = ei
		elif bool(e.reverse) == bool(cur_stage.get("reverse", false)) and ((circuits and int(e.record_stage) == Game.stage_index) or ((not circuits) and int(e.param) == int(cur_stage.get("loc", -1)))):
			start = ei
	var holder := HBoxContainer.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("separation", 8)
	content.add_child(holder)
	var prev := _arrow_button("<", "L")
	holder.add_child(prev)
	var carousel := MenuCards.Carousel.new()
	carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	carousel.custom_minimum_size.y = 350
	holder.add_child(carousel)
	var nxt := _arrow_button(">", "R")
	holder.add_child(nxt)
	carousel.setup(items, start)
	var dots := MenuCards.Dots.new()
	dots.setup(ceili(items.size() / 4.0))
	content.add_child(dots)
	dots.show_page(start / 4)
	carousel.moved.connect(func(i: int): dots.show_page(i / 4))
	prev.get_child(0).pressed.connect(func(): carousel.select(carousel.selected - 1))
	nxt.get_child(0).pressed.connect(func(): carousel.select(carousel.selected + 1))
	carousel.chosen.connect(func(i: int):
		Sfx.click()
		var picked: Dictionary = entries[i]
		if not Unlock.location_open(str(picked.loc_id)) or (bool(picked.reverse) and not Unlock.is_full()):
			_unlock_card(func(): _stage_carousel(circuits, int(picked.param), bool(picked.reverse)), "This stage is part of the full game.")
			return
		_stage_details(int(picked.param), bool(picked.reverse)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.bar.add_child(spacer)
	_tip_tag(_navigation_tip("circuits" if circuits else "stages"), pg.bar)
	_focus_rows([carousel.cards, _focus_controls(pg.bar)], carousel.cards[start], true)
	await get_tree().process_frame
	for i in carousel.cards.size():
		if absi(i - start) <= 2:
			MenuCards.pop_in(carousel.cards[i], 0.04 + absi(i - start) * 0.08)


## A "<" / ">" touch button with the shoulder-button tab under it when a controller is attached.
func _arrow_button(glyph: String, shoulder: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var b := PaperButton.new()
	b.text = glyph
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(64, 72)
	b.add_theme_font_size_override("font_size", 34)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, PaperTheme.box(PaperTheme.CREAM, PaperCraft.KRAFT, 6, 14, 6))
	box.add_child(b)
	if MenuCards.controller_present():
		var tab := PaperTheme.tag(shoulder, 15)
		tab.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(tab)
	return box


func _stage_select(focus_location := -1) -> void:
	var pg := _page("Choose a location", _car_select)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pg.content.add_child(grid)
	var entries: Array = _stage_entries(true, Game.mode == Game.Mode.RACE)
	var cur_stage: Dictionary = Catalog.stages()[Game.stage_index]
	var selected := 0
	var rows: Array = []
	var cards: Array[Control] = []
	for ei in entries.size():
		var e: Dictionary = entries[ei]
		var sd: Dictionary = e.sd
		var circuit: bool = e.circuit
		var wx := Catalog.weather(sd.weather)
		var b := _button("%s\n%s" % [e.title, "Rallycross" if circuit else wx.label], _stage_details.bind(int(e.param), bool(e.reverse)))
		b.icon = Catalog.stage_preview(e.preview)
		b.expand_icon = true
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(210, 165)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_constant_override("icon_max_width", 230)
		b.add_theme_stylebox_override("normal", _weather_style(wx.kind))
		grid.add_child(b)
		if ei % grid.columns == 0:
			rows.append([])
		rows[-1].append(b)
		cards.append(b)
		var match_cur: bool = bool(e.reverse) == bool(cur_stage.get("reverse", false)) and ((circuit and int(e.record_stage) == Game.stage_index) or ((not circuit) and int(e.param) == int(cur_stage.get("loc", -1))))
		if focus_location >= 0:
			match_cur = int(e.param) == focus_location and not bool(e.reverse)
		if match_cur:
			selected = ei
	rows.append(_focus_controls(pg.bar))
	_focus_rows(rows, cards[clampi(selected, 0, cards.size() - 1)])


## A "< value >" control with real arrow buttons at each end. The middle is the focusable part: tap or
## accept steps forward, left / right (keys, pad) step either way. Returns the row; the middle button is its child 1.
func _stepper(options: Array, current: int, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var state := {"i": clampi(current, 0, options.size() - 1)}
	var prev := Button.new()
	prev.text = "<"
	prev.focus_mode = Control.FOCUS_NONE
	prev.custom_minimum_size = Vector2(60, 58)
	var mid := Button.new()
	mid.focus_mode = Control.FOCUS_ALL
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.custom_minimum_size.y = 58
	mid.text = str(options[state["i"]])
	var nxt := Button.new()
	nxt.text = ">"
	nxt.focus_mode = Control.FOCUS_NONE
	nxt.custom_minimum_size = Vector2(60, 58)
	var change := func(d: int):
		state["i"] = posmod(int(state["i"]) + d, options.size())
		mid.text = str(options[state["i"]])
		Sfx.toggle()
		on_change.call(state["i"])
	prev.pressed.connect(func(): change.call(-1))
	nxt.pressed.connect(func(): change.call(1))
	mid.pressed.connect(func(): change.call(1))
	mid.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_pressed("ui_left"):
			change.call(-1)
			mid.accept_event()
		elif ev.is_action_pressed("ui_right"):
			change.call(1)
			mid.accept_event())
	row.add_child(prev)
	row.add_child(mid)
	row.add_child(nxt)
	return row


func _field(title: String, control: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = title.to_upper()
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", PaperTheme.ACCENT)
	box.add_child(l)
	box.add_child(control)
	return box


## A settings-page button that sits in the same column as the other controls (under their labels' width).
func _aligned_button(text: String, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var gap := Control.new()
	gap.custom_minimum_size.x = 420
	row.add_child(gap)
	var b := _button(text, cb, 430)
	b.clip_text = true
	row.add_child(b)
	return row


func _clip_buttons(node: Node) -> void:
	if node is Button:
		(node as Button).clip_text = true
	for c in node.get_children():
		_clip_buttons(c)


func _toggle_button(title: String, on: bool, on_toggle: Callable) -> Button:
	var b := _button("", func(): pass, 0)
	b.toggle_mode = true
	b.button_pressed = on
	b.custom_minimum_size.y = 58
	b.clip_text = true   # a long title must never make the panel wider than the screen
	b.text = "%s · %s" % [title, "On" if on else "Off"]
	b.toggled.connect(func(v: bool):
		b.text = "%s · %s" % [title, "On" if v else "Off"]
		on_toggle.call(v))
	return b


## Stage / circuit confirmation: the loading screen's dossier page (live preview in the photo) with a big Start button, for
## common setups, and a Customise drawer (Course, Conditions, Rivals tabs) for everything else.
func _stage_details(location: int, reverse := false) -> void:
	var routes := Catalog.VARIANTS.size()
	var location_count := Catalog.locations().size()
	var circuit := location >= location_count
	var circuit_index := location_count * routes + location - location_count
	var sd: Dictionary = Catalog.stages()[circuit_index] if circuit else Catalog.locations()[location]
	var ai_race := Game.mode == Game.Mode.RACE
	var selection := {"variant": int(Catalog.stages()[Game.stage_index].variant) % routes + (routes if reverse and not circuit else 0), "time": Game.time_of_day, "laps": int(sd.rx.laps) if circuit and sd.get("rx", {}).get("stadium", false) else Game.circuit_laps,
		"weather": Game.weather_override, "moves": Game.race_moves(), "turns": bool(Settings.g("weather_turns")), "contact": Game.ai_contact, "ghost": Game.show_ghost}
	var ui := {"open": false, "tab": "course"}
	_clear_menu()

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(root)
	var dossier := LoadingDossier.new()
	root.add_child(dossier)
	var place := func(c: Control, r: Rect2):
		# Position by the dossier page's own coordinates (1360 x 765), so controls track the paper at any screen size.
		c.anchor_left = r.position.x / 1360.0
		c.anchor_right = (r.position.x + r.size.x) / 1360.0
		c.anchor_top = r.position.y / 765.0
		c.anchor_bottom = (r.position.y + r.size.y) / 765.0
		c.offset_left = 0
		c.offset_right = 0
		c.offset_top = 0
		c.offset_bottom = 0
		c.grow_horizontal = Control.GROW_DIRECTION_BOTH
		c.grow_vertical = Control.GROW_DIRECTION_BOTH
	var customise := _button("Customise", func(): pass, 0)
	place.call(customise, Rect2(998, 595, 180, 80))
	customise.add_theme_font_size_override("font_size", 22)
	root.add_child(customise)
	var pick_buttons: Array = []

	# Summary chips and the bottom bar.
	var chips := VBoxContainer.new()   # on the yellow sticky note
	chips.add_theme_constant_override("separation", 5)
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(chips)
	# The chips are tilted to lie flat on the sticky note's paper. The page is stretched to the screen, so the note's
	# centre follows the page's own coordinates and the tilt is corrected for the stretch.
	var fit_note := func():
		var sx := root.size.x / 1360.0
		var sy := root.size.y / 765.0
		if sx <= 0.0 or sy <= 0.0:
			return
		chips.anchor_left = 0.0
		chips.anchor_right = 0.0
		chips.anchor_top = 0.0
		chips.anchor_bottom = 0.0
		chips.size = Vector2(LoadingDossier.NOTE_SIZE.x * sx, LoadingDossier.NOTE_SIZE.y * sy)
		chips.pivot_offset = chips.size * 0.5
		chips.position = Vector2(LoadingDossier.NOTE_CENTRE.x * sx, LoadingDossier.NOTE_CENTRE.y * sy) - chips.size * 0.5
		chips.rotation = atan(tan(LoadingDossier.NOTE_TILT) * sy / sx)
	root.resized.connect(fit_note)
	fit_note.call_deferred()
	var bar := Control.new()   # Back and Start, placed on the page
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)

	# Drawer.
	var scrim := ColorRect.new()
	scrim.color = Color(0.08, 0.04, 0.02, 0.5)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.modulate.a = 0.0
	scrim.visible = false
	root.add_child(scrim)
	var drawer := PanelContainer.new()
	drawer.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 4, 0, 10))
	drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	drawer.offset_left = 0
	drawer.offset_right = DRAWER_W
	drawer.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # if the content is ever wider than the slot, grow back onto the screen, not off it
	root.add_child(drawer)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	drawer.add_child(dv)
	var dhead := HBoxContainer.new()
	dv.add_child(dhead)
	var dtitle := Label.new()
	dtitle.text = "Customise"
	dtitle.add_theme_font_size_override("font_size", 32)
	dtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dhead.add_child(dtitle)
	var done := _button("Done", func(): pass, 130)
	dhead.add_child(done)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	dv.add_child(tabs)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	dv.add_child(body)

	var distance_names: Array[String] = []
	for variant in Catalog.VARIANTS:
		distance_names.append("%s · %.0f km" % [variant[0], float(variant[1]) / 1000.0])
	var time_names: Array = ["Default · %s" % Catalog.TOD_NAMES[int(sd.get("tod", 0))]]
	for mode: int in Catalog.TOD_ORDER:
		time_names.append(Catalog.TOD_NAMES[mode])
	var weather_names: Array = ["Default · %s" % Catalog.weather(sd.weather).label] + Catalog.WEATHER_NAMES

	var stage_index := func() -> int:
		if circuit:
			return circuit_index
		return location * routes + int(selection.variant) if int(selection.variant) < routes else Catalog.reverse_rally_index(location, int(selection.variant) - routes)
	var look_text := func() -> String:
		var mode: int = int(sd.get("tod", 0)) if int(selection.time) < 0 else int(selection.time)
		var nxt: int = [1, 2, 3, 0][clampi(mode, 0, 3)]
		return "%s → %s" % [Catalog.TOD_NAMES[mode], Catalog.TOD_NAMES[nxt]] if bool(selection.moves) else String(Catalog.TOD_NAMES[mode])
	var weather_text := func() -> String:
		return String(Catalog.weather(sd.weather).label) if int(selection.weather) < 0 else String(Catalog.WEATHER_NAMES[int(selection.weather)])

	var summary_chips: Array = []
	var live := {"sig": "", "tex": null}   # the live preview picture and the settings it was built for
	var cur_sig := func() -> String:
		return "%d_%d_%d" % [stage_index.call(), int(selection.time), int(selection.weather)]
	var fn := {}   # forward-declared callables: a dictionary is captured by reference, a local Callable by value
	var refresh_bg := func():
		var stage_def: Dictionary = Catalog.stages()[stage_index.call()]
		var mode: int = int(sd.get("tod", 0)) if int(selection.time) < 0 else int(selection.time)
		var wx_label: String = weather_text.call()
		dossier.update_page(stage_def, {"laps": int(selection.laps), "conditions": "%s\n%s" % [look_text.call(), wx_label]})
		var tint := Color.WHITE
		match mode:
			1: tint = Color(1.0, 0.82, 0.72)
			2: tint = Color(0.5, 0.56, 0.85)
			3: tint = Color(1.0, 0.9, 0.86)
		var wx: int = int(selection.weather)
		if wx == 1:
			tint = tint * Color(0.82, 0.88, 0.94)
		elif wx == 2:
			tint = tint * Color(0.94, 0.96, 1.0)
		dossier.set_photo_tint(tint)
		if live.tex != null and String(live.sig) == String(cur_sig.call()):
			dossier.set_photo(live.tex)
	var refresh_chips := func():
		for c in chips.get_children():
			c.queue_free()
		summary_chips.clear()
		var defs: Array = []
		defs.append([("%d laps" % int(selection.laps)) if circuit else String(distance_names[int(selection.variant) % routes]) + (" · Reverse" if int(selection.variant) >= routes else ""), "course"])
		defs.append([look_text.call(), "cond"])
		defs.append([weather_text.call(), "cond"])
		if ai_race:
			defs.append(["%d rivals · %s · %s" % [int(Settings.g("opponents")), ("%s class" % Catalog.class_name_of(Game.car_index)) if bool(Settings.g("same_class")) else "any class", ["Easy", "Medium", "Hard"][int(Settings.g("ai_difficulty"))]], "rivals"])
		else:
			defs.append(["Ghost on" if bool(selection.ghost) else "No ghost", "course"])
		for d in defs:
			var chip := _button(String(d[0]), func():
				fn.open.call(String(d[1])), 0)
			chip.custom_minimum_size.y = 38
			chip.add_theme_font_size_override("font_size", 15)
			chip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			chips.add_child(chip)
			summary_chips.append(chip)
	var refresh_all := func():
		refresh_bg.call()
		refresh_chips.call()
		if bool(ui.open):
			fn.rebuild.call()

	# Drawer body builders.
	var course_tab := func():
		if circuit:
			var lap_names: Array = range(3, 13).map(func(lap): return str(lap))
			body.add_child(_field("Laps", _stepper(lap_names, int(selection.laps) - 3, func(i: int):
				selection.laps = i + 3
				refresh_chips.call())))
			var circuit_note := _note("Rallycross circuit. Take the Joker lane once per race or lose 15 s.")
			circuit_note.custom_minimum_size.x = 0.0
			body.add_child(circuit_note)
		else:
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			var group := ButtonGroup.new()
			for i in distance_names.size():
				var db := _button(distance_names[i] + ("" if Unlock.variant_open(i) else " · FULL GAME"), func():
					if not Unlock.variant_open(i):
						_unlock_card(func(): _stage_details(location, reverse), "Longer stages are part of the full game.")
						return
					selection.variant = i + (routes if int(selection.variant) >= routes else 0)
					refresh_bg.call()
					refresh_chips.call()
					fn.rebuild.call(), 0)
				db.toggle_mode = true
				db.button_group = group
				db.button_pressed = i == int(selection.variant) % routes
				db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				db.custom_minimum_size.y = 58
				db.add_theme_font_size_override("font_size", 19)
				grid.add_child(db)
			body.add_child(_field("Distance", grid))
		if not ai_race:
			body.add_child(_toggle_button("Show ghost", bool(selection.ghost), func(v: bool):
				selection.ghost = v
				refresh_chips.call()))
		var map := StageRouteMap.new()
		map.custom_minimum_size.y = 150
		map.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(map)
		map.show_route(Catalog.stages()[stage_index.call()])
		var caption := Label.new()
		caption.add_theme_font_size_override("font_size", 19)
		caption.text = "%.2f km per lap" % (map.route_length / 1000.0) if circuit else "Best %s" % Game.fmt_time(Game.best_time(stage_index.call()))
		body.add_child(caption)
	var cond_tab := func():
		var time_start := 0 if int(selection.time) < 0 else 1 + Catalog.TOD_ORDER.find(int(selection.time))
		body.add_child(_field("Time of day", _stepper(time_names, time_start, func(i: int):
			selection.time = -1 if i == 0 else int(Catalog.TOD_ORDER[i - 1])
			refresh_bg.call()
			refresh_chips.call()
			fn.rebuild.call())))
		body.add_child(_field("Weather", _stepper(weather_names, int(selection.weather) + 1, func(i: int):
			selection.weather = i - 1
			refresh_bg.call()
			refresh_chips.call())))
		body.add_child(_toggle_button("Time moves on", bool(selection.moves), func(v: bool):
			selection.moves = v
			refresh_chips.call()
			fn.rebuild.call()))
		body.add_child(_toggle_button("Weather turns", bool(selection.turns), func(v: bool):
			selection.turns = v
			refresh_chips.call()))
		body.add_child(_note("About a third of the way through, a dry stage clouds over and the rain moves in (grip drops, the road shines, the glass fills), and a rainy stage clears and starts to dry. Snow stages stay as they are."))
		var mode: int = int(sd.get("tod", 0)) if int(selection.time) < 0 else int(selection.time)
		var nxt: int = [1, 2, 3, 0][clampi(mode, 0, 3)]
		var moves_note := _note(("%s becomes %s during the event." % [Catalog.TOD_NAMES[mode], Catalog.TOD_NAMES[nxt]]) if bool(selection.moves) else ("Stays %s the whole way." % String(Catalog.TOD_NAMES[mode]).to_lower()))
		moves_note.custom_minimum_size.x = 0.0
		body.add_child(moves_note)
	var rivals_tab := func():
		body.add_child(_field("AI difficulty", _stepper(["Easy", "Medium", "Hard"], int(Settings.g("ai_difficulty")), func(i: int):
			Settings.set_value("ai_difficulty", i)
			refresh_chips.call())))
		body.add_child(_field("Opponents", _stepper(OPP_LABELS, _opp_index(), func(i: int):
			Settings.set_value("opponents", OPP_CHOICES[i])
			refresh_chips.call())))
		body.add_child(_field("Cars", _stepper(["Any class", "%s only" % Catalog.class_name_of(Game.car_index)], 1 if bool(Settings.g("same_class")) else 0, func(i: int):
			Settings.set_value("same_class", i == 1)
			refresh_chips.call())))
		body.add_child(_toggle_button("Impact with AI", bool(selection.contact), func(v: bool): selection.contact = v))
	fn.rebuild = func():
		for c in body.get_children():
			body.remove_child(c)
			c.queue_free()
		for c in tabs.get_children():
			tabs.remove_child(c)
			c.queue_free()
		var names: Array = [["course", "Course"], ["cond", "Conditions"]]
		if ai_race:
			names.append(["rivals", "Rivals"])
		var group := ButtonGroup.new()
		var first_tab: Button = null
		for t: Array in names:
			var tb := _button(String(t[1]), func():
				ui.tab = t[0]
				fn.rebuild.call(), 0)
			tb.toggle_mode = true
			tb.button_group = group
			tb.button_pressed = ui.tab == t[0]
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tb.add_theme_font_size_override("font_size", 23)
			tabs.add_child(tb)
			if first_tab == null:
				first_tab = tb
		match String(ui.tab):
			"cond": cond_tab.call()
			"rivals": rivals_tab.call()
			_: course_tab.call()
		# Long button text must never make the drawer wider than its slot (it ran off the right edge of the screen).
		_clip_buttons(tabs)
		_clip_buttons(body)
		var rows: Array = [_focus_controls(tabs), _focus_controls(body), [done]]
		_focus_rows(rows.filter(func(r): return not r.is_empty()), (_focus_controls(body)[0] if not _focus_controls(body).is_empty() else done))

	# Live background: build the stage behind the screen, then fade the still image out. Rebuilt when the drawer
	# closes with different distance, time of day or weather.
	var loading_tag := PaperTheme.tag("Loading live preview…", 18)
	loading_tag.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	loading_tag.offset_top = 6
	loading_tag.visible = false
	root.add_child(loading_tag)
	# The live preview renders into a small viewport that fills the photo on the page.
	var svp := SubViewport.new()
	svp.size = Vector2i(768, 446)
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(svp)
	svp.tree_exiting.connect(func():
		# Hand the camera back to the preview race so the menus behind keep working.
		for c in svp.get_children():
			if c is Camera3D and is_instance_valid(race) and not race.is_queued_for_deletion():
				c.reparent(race, false)
				c.make_current())
	fn.hero = func():
		if Settings.fx_level() < 1:
			return
		var sig: String = cur_sig.call()
		if sig == String(live.sig):
			return
		live.sig = sig
		live.tex = null
		loading_tag.visible = true
		await get_tree().process_frame
		await get_tree().process_frame
		if not is_instance_valid(root):
			return
		for c in svp.get_children():
			svp.remove_child(c)
			c.queue_free()
		_hero_start(stage_index.call(), int(selection.time), int(selection.weather))
		if not is_instance_valid(root):
			return
		if race != null and race.camera != null:
			race.camera.reparent(svp, false)
			race.camera.make_current()
			live.tex = svp.get_texture()
			dossier.set_photo(live.tex)
		loading_tag.visible = false

	# Open / close.
	var set_drawer := func(open: bool):
		ui.open = open
		scrim.visible = true
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(drawer, "offset_left", -DRAWER_W if open else 0.0, 0.26)
		tw.tween_property(drawer, "offset_right", 0.0 if open else DRAWER_W, 0.26)
		tw.tween_property(scrim, "modulate:a", 1.0 if open else 0.0, 0.26)
		if not open:
			tw.chain().tween_callback(func(): scrim.visible = false)
	fn.open = func(tab: String):
		ui.tab = tab
		set_drawer.call(true)
		fn.rebuild.call()
	var close_drawer := func():
		set_drawer.call(false)
		fn.focus_closed.call()
		fn.hero.call()
	fn.focus_closed = func():
		var rows: Array = [summary_chips, [customise], _focus_controls(bar)]
		_focus_rows(rows.filter(func(r): return not r.is_empty()), _focus_controls(bar)[-1])

	customise.pressed.connect(func():
		Sfx.click()
		fn.open.call(String(ui.tab)))
	done.pressed.connect(func():
		Sfx.click()
		close_drawer.call())
	scrim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and bool(ui.open):
			close_drawer.call())

	var back_to_carousel := func(): _stage_carousel(circuit, location, reverse)
	var back := _button("Back", func():
		if bool(ui.open):
			close_drawer.call()
		else:
			back_to_carousel.call(), 0)
	place.call(back, Rect2(16, 14, 150, 56))
	bar.add_child(back)
	var start := _button("Start run" if Game.mode == Game.Mode.TIME_TRIAL else "Start race", func():
		if not Unlock.stage_open(stage_index.call()):
			_unlock_card(func(): _stage_details(location, reverse), "This stage is part of the full game.")
			return
		Game.stage_index = stage_index.call()
		if circuit:
			Game.circuit_laps = int(selection.laps)
		Game.time_of_day = int(selection.time)
		Game.weather_override = int(selection.weather)
		Settings.set_value("time_moves", bool(selection.moves))
		Settings.set_value("weather_turns", bool(selection.turns))
		if ai_race:
			Game.ai_contact = bool(selection.contact)
		else:
			Game.show_ghost = bool(selection.ghost)
		_start_race(), 300, true)
	place.call(start, Rect2(435, 628, 496, 80))
	start.add_theme_font_size_override("font_size", 34)
	bar.add_child(start)
	_back = func():
		if bool(ui.open):
			close_drawer.call()
		else:
			back_to_carousel.call()

	drawer.offset_left = 0
	refresh_all.call()
	fn.focus_closed.call()
	for a in DevArgs.all():
		if a.begins_with("--drawer="):
			fn.open.call(a.substr(9))
	if not DevArgs.has("--nohero"):
		fn.hero.call()


func _stage_options(parent: VBoxContainer, title: String, options: Array, active: int, on_change: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	parent.add_child(row)
	row.add_child(_label(title, 150))
	var group := ButtonGroup.new()
	var buttons: Array = []
	for index in options.size():
		var button := _button(options[index], on_change.bind(index))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index == active
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 19)
		row.add_child(button)
		buttons.append(button)
	return buttons


## Link physical rows in display order. Vertical movement crosses to the nearest
## column and a short final row stays reachable from every column above it.
func _focus_rows(rows: Array, initial: Control, loop_first := false) -> void:
	await get_tree().process_frame
	if not is_instance_valid(initial) or not initial.is_inside_tree():
		return
	var order: Array = []
	for row in rows:
		order.append_array(row)
	for row_index in rows.size():
		var row: Array = rows[row_index]
		for column in row.size():
			var button: Control = row[column]
			var wrap_row := loop_first and row_index == 0   # a carousel loops round
			button.focus_neighbor_left = button.get_path_to(row[posmod(column - 1, row.size()) if wrap_row else maxi(0, column - 1)])
			button.focus_neighbor_right = button.get_path_to(row[(column + 1) % row.size() if wrap_row else mini(row.size() - 1, column + 1)])
			button.focus_neighbor_top = button.get_path_to(_nearest_column(button, rows[maxi(0, row_index - 1)]) if row_index > 0 else button)
			button.focus_neighbor_bottom = button.get_path_to(_nearest_column(button, rows[mini(rows.size() - 1, row_index + 1)]) if row_index + 1 < rows.size() else button)
			var index := order.find(button)
			button.focus_next = button.get_path_to(order[(index + 1) % order.size()])
			button.focus_previous = button.get_path_to(order[posmod(index - 1, order.size())])
	initial.grab_focus()


func _nearest_column(button: Control, row: Array) -> Control:
	var x := button.get_global_rect().get_center().x
	var closest: Control = row[0]
	for item: Control in row:
		if absf(item.get_global_rect().get_center().x - x) < absf(closest.get_global_rect().get_center().x - x):
			closest = item
	return closest


func _focus_controls(node: Node) -> Array:
	var controls: Array = []
	if node is Control and node.focus_mode == Control.FOCUS_ALL and node.is_visible_in_tree() and not (node is Button and node.disabled):
		controls.append(node)
	for child in node.get_children():
		controls.append_array(_focus_controls(child))
	return controls


func _series_select() -> void:
	var pg := _page("Championship", _car_select)
	var content: VBoxContainer = pg["content"]
	_subtitle(content, "Select Championship")
	var items: Array = []
	for i in Catalog.series().size():
		var se: Dictionary = Catalog.series()[i]
		var rx_count := 0
		for si: int in se["stages"]:
			if Catalog.stages()[si].has("rx"):
				rx_count += 1
		var sub := "%s\n%d rounds  ·  %d rallycross" % [se["desc"], se["stages"].size(), rx_count]
		if Game.cups.has(se["id"]):
			sub += "\nBest finish P%d" % int(Game.cups[se["id"]])
		var locked := Game.series_locked(i)
		if locked:
			sub += "\nFinish %s to unlock" % Catalog.series()[i - 1]["name"]
		items.append({"title": se["name"], "title_size": 25, "sub": sub, "sub_size": 15, "size": Vector2(260, 300),
			"image": Catalog.stage_preview(Catalog.stages()[int(se["stages"][0])]), "badge": "LOCKED" if locked else ("NIGHT" if se.get("night", false) else "")})
	var holder := HBoxContainer.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("separation", 8)
	content.add_child(holder)
	var prev := _arrow_button("<", "L")
	holder.add_child(prev)
	var carousel := MenuCards.Carousel.new()
	carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	carousel.custom_minimum_size.y = 370
	carousel.big = Vector2(350, 350)
	carousel.small = Vector2(230, 270)
	holder.add_child(carousel)
	var nxt := _arrow_button(">", "R")
	holder.add_child(nxt)
	carousel.setup(items, clampi(Game.series_index, 0, items.size() - 1))
	var dots := MenuCards.Dots.new()
	dots.setup(ceili(items.size() / 4.0))
	content.add_child(dots)
	dots.show_page(carousel.selected / 4)
	carousel.moved.connect(func(i: int): dots.show_page(i / 4))
	prev.get_child(0).pressed.connect(func(): carousel.select(carousel.selected - 1))
	nxt.get_child(0).pressed.connect(func(): carousel.select(carousel.selected + 1))
	carousel.chosen.connect(func(i: int):
		if Game.series_locked(i):
			Sfx.toggle()
			return
		Sfx.click()
		Game.start_championship(i)
		_champ_intro())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.bar.add_child(spacer)
	_tip_tag("Points per stage: 10 - 8 - 6 - 4 - 2 - 1", pg.bar)
	_focus_rows([carousel.cards, _focus_controls(pg.bar)], carousel.cards[carousel.selected], true)
	await get_tree().process_frame
	for i in carousel.cards.size():
		if absi(i - carousel.selected) <= 2:
			MenuCards.pop_in(carousel.cards[i], 0.04 + absi(i - carousel.selected) * 0.08)


## Championship round confirmation: the same start-first layout as a single stage, with the standings in place of
## the quick picks and a Customise drawer (Conditions, Rivals) for time moving on and the AI.
func _champ_intro() -> void:
	var se := Game.current_series()
	var sd: Dictionary = Catalog.stages()[Game.stage_index]
	var round_open := Game.champ_round == 0
	var ui := {"open": false, "tab": "rivals"}
	_clear_menu()
	_back = _title

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(root)
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.texture = Catalog.stage_preview(sd)
	var tod_mode: int = int(sd.get("tod", 0)) if Game.race_tod() < 0 else Game.race_tod()
	art.modulate = [Color.WHITE, Color(1.0, 0.82, 0.72), Color(0.5, 0.56, 0.85), Color(1.0, 0.9, 0.86)][clampi(tod_mode, 0, 3)]
	root.add_child(art)
	var fade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0.1, 0.05, 0.02, 0.0), Color(0.1, 0.05, 0.02, 0.0), Color(0.1, 0.05, 0.02, 0.82)])
	gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	fade.texture = gt
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)

	var title := PaperTheme.tag("%s  ·  Round %d of %d" % [se["name"], Game.champ_round + 1, Game.champ_total_rounds()], 30)
	title.position = Vector2(36, 24)
	root.add_child(title)
	var stage_tag := PaperTheme.tag(Catalog.stage_title(Game.stage_index), 24)
	stage_tag.position = Vector2(36, 82)
	root.add_child(stage_tag)
	var customise := _button("Customise", func(): pass, 0)
	customise.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	customise.offset_left = -236
	customise.offset_right = -36
	customise.offset_top = 24
	customise.offset_bottom = 82
	root.add_child(customise)

	var standings_holder := VBoxContainer.new()
	standings_holder.position = Vector2(36, 136)
	standings_holder.custom_minimum_size.x = 360
	standings_holder.add_theme_constant_override("separation", 6)
	root.add_child(standings_holder)
	var chips := HBoxContainer.new()
	chips.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	chips.offset_left = 36
	chips.offset_right = -36
	chips.offset_top = -168
	chips.offset_bottom = -112
	chips.add_theme_constant_override("separation", 10)
	root.add_child(chips)
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 36
	bar.offset_right = -36
	bar.offset_top = -94
	bar.offset_bottom = -22
	root.add_child(bar)

	var scrim := ColorRect.new()
	scrim.color = Color(0.08, 0.04, 0.02, 0.5)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.modulate.a = 0.0
	scrim.visible = false
	root.add_child(scrim)
	var drawer := PanelContainer.new()
	drawer.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 4, 0, 10))
	drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	drawer.offset_left = 0
	drawer.offset_right = DRAWER_W
	drawer.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # if the content is ever wider than the slot, grow back onto the screen, not off it
	root.add_child(drawer)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	drawer.add_child(dv)
	var dhead := HBoxContainer.new()
	dv.add_child(dhead)
	var dtitle := Label.new()
	dtitle.text = "Customise"
	dtitle.add_theme_font_size_override("font_size", 32)
	dtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dhead.add_child(dtitle)
	var done := _button("Done", func(): pass, 130)
	dhead.add_child(done)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	dv.add_child(tabs)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	dv.add_child(body)

	var fn := {}
	var look_text := func() -> String:
		var nxt: int = [1, 2, 3, 0][clampi(tod_mode, 0, 3)]
		return "%s → %s" % [Catalog.TOD_NAMES[tod_mode], Catalog.TOD_NAMES[nxt]] if Game.race_moves() else String(Catalog.TOD_NAMES[tod_mode])
	var summary_chips: Array = []
	var refresh_standings := func():
		for c in standings_holder.get_children():
			standings_holder.remove_child(c)
			c.queue_free()
		var cap := Label.new()
		cap.text = "STANDINGS"
		cap.add_theme_font_size_override("font_size", 15)
		cap.add_theme_color_override("font_color", Color("#fff2d1"))
		cap.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02, 0.9))
		cap.add_theme_constant_override("outline_size", 5)
		standings_holder.add_child(cap)
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM, PaperTheme.EDGE, 3, 10, 5))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 16)
		grid.add_theme_constant_override("v_separation", 2)
		panel.add_child(grid)
		var rows := Game.standings()
		for i in rows.size():
			var r: Dictionary = rows[i]
			var you: bool = r["name"] == "You"
			for t: String in [str(i + 1), String(r["name"]), String(Catalog.cars()[int(r["car"])]["name"]), str(r["points"])]:
				var l := Label.new()
				l.text = t
				l.add_theme_font_size_override("font_size", 19)
				if you:
					l.add_theme_color_override("font_color", PaperTheme.ACCENT)
				if t == str(r["points"]):
					l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				grid.add_child(l)
		standings_holder.add_child(panel)
	var refresh_chips := func():
		for c in chips.get_children():
			c.queue_free()
		summary_chips.clear()
		var wx: Dictionary = Catalog.weather(sd["weather"])
		var defs: Array = [
			["%.1f km" % (float(sd["length"]) / 1000.0) if not sd.get("circuit", false) else "%d laps" % Game.circuit_laps, "cond"],
			[look_text.call(), "cond"],
			[String(wx["label"]), "cond"],
			["%d rivals · %s · %s" % [Game.champ_entrants.size() - 1, ("%s class" % Catalog.class_name_of(Game.car_index)) if bool(Settings.g("same_class")) else "any class", ["Easy", "Medium", "Hard"][int(Settings.g("ai_difficulty"))]], "rivals"],
		]
		for d in defs:
			var chip := _button(String(d[0]), func():
				fn.open.call(String(d[1])), 0)
			chip.custom_minimum_size.y = 48
			chip.add_theme_font_size_override("font_size", 21)
			chips.add_child(chip)
			summary_chips.append(chip)
	var refresh_all := func():
		refresh_standings.call()
		refresh_chips.call()

	var cond_tab := func():
		var wx: Dictionary = Catalog.weather(sd["weather"])
		var info := _note("This round runs in %s, %s. The championship sets the conditions; you choose whether the light changes." % [String(Catalog.TOD_NAMES[tod_mode]).to_lower(), String(wx["label"]).to_lower()])
		info.custom_minimum_size.x = 0.0
		body.add_child(info)
		body.add_child(_toggle_button("Time moves on", Game.race_moves(), func(v: bool):
			Settings.set_value("time_moves", v)
			refresh_chips.call()
			fn.rebuild.call()))
		var nxt: int = [1, 2, 3, 0][clampi(tod_mode, 0, 3)]
		var note := _note(("%s becomes %s during the stage." % [Catalog.TOD_NAMES[tod_mode], Catalog.TOD_NAMES[nxt]]) if Game.race_moves() else ("Stays %s the whole way." % String(Catalog.TOD_NAMES[tod_mode]).to_lower()))
		note.custom_minimum_size.x = 0.0
		body.add_child(note)
	var rivals_tab := func():
		body.add_child(_field("AI difficulty", _stepper(["Easy", "Medium", "Hard"], int(Settings.g("ai_difficulty")), func(i: int):
			Settings.set_value("ai_difficulty", i)
			refresh_chips.call())))
		if round_open:
			body.add_child(_field("Opponents", _stepper(OPP_LABELS, _opp_index(), func(i: int):
				Settings.set_value("opponents", OPP_CHOICES[i])
				Game.reset_champ_entrants()
				refresh_all.call())))
			body.add_child(_field("Cars", _stepper(["Any class", "%s only" % Catalog.class_name_of(Game.car_index)], 1 if bool(Settings.g("same_class")) else 0, func(i: int):
				Settings.set_value("same_class", i == 1)
				Game.reset_champ_entrants()
				refresh_all.call())))
		else:
			var fixed := _note("Opponents: %d · %s. The grid is fixed once a championship has started." % [Game.champ_entrants.size() - 1,
				"%s class only" % Catalog.class_name_of(Game.car_index) if bool(Settings.g("same_class")) else "any class"])
			fixed.custom_minimum_size.x = 0.0
			body.add_child(fixed)
		body.add_child(_toggle_button("Impact with AI", Game.ai_contact, func(v: bool): Game.ai_contact = v))
	fn.rebuild = func():
		for c in body.get_children():
			body.remove_child(c)
			c.queue_free()
		for c in tabs.get_children():
			tabs.remove_child(c)
			c.queue_free()
		var group := ButtonGroup.new()
		for t: Array in [["cond", "Conditions"], ["rivals", "Rivals"]]:
			var tb := _button(String(t[1]), func():
				ui.tab = t[0]
				fn.rebuild.call(), 0)
			tb.toggle_mode = true
			tb.button_group = group
			tb.button_pressed = ui.tab == t[0]
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tb.add_theme_font_size_override("font_size", 23)
			tabs.add_child(tb)
		if String(ui.tab) == "cond":
			cond_tab.call()
		else:
			rivals_tab.call()
		_clip_buttons(tabs)
		_clip_buttons(body)
		var rows: Array = [_focus_controls(tabs), _focus_controls(body), [done]]
		_focus_rows(rows.filter(func(r): return not r.is_empty()), (_focus_controls(body)[0] if not _focus_controls(body).is_empty() else done))

	var set_drawer := func(open: bool):
		ui.open = open
		scrim.visible = true
		var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(drawer, "offset_left", -DRAWER_W if open else 0.0, 0.26)
		tw.tween_property(drawer, "offset_right", 0.0 if open else DRAWER_W, 0.26)
		tw.tween_property(scrim, "modulate:a", 1.0 if open else 0.0, 0.26)
		if not open:
			tw.chain().tween_callback(func(): scrim.visible = false)
	fn.open = func(tab: String):
		ui.tab = tab
		set_drawer.call(true)
		fn.rebuild.call()
	var close_drawer := func():
		set_drawer.call(false)
		fn.focus_closed.call()
	fn.focus_closed = func():
		var rows: Array = [summary_chips, _focus_controls(bar), [customise]]
		_focus_rows(rows.filter(func(r): return not r.is_empty()), _focus_controls(bar)[-1])
	customise.pressed.connect(func():
		Sfx.click()
		fn.open.call(String(ui.tab)))
	done.pressed.connect(func():
		Sfx.click()
		close_drawer.call())
	scrim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and bool(ui.open):
			close_drawer.call())

	var back := _button("Back", func():
		if bool(ui.open):
			close_drawer.call()
		else:
			_title(), 0)
	bar.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var start := _button("Start stage", _start_race, 300, true)
	start.custom_minimum_size.y = 72
	start.add_theme_font_size_override("font_size", 32)
	bar.add_child(start)
	_back = func():
		if bool(ui.open):
			close_drawer.call()
		else:
			_title()
	refresh_all.call()
	fn.focus_closed.call()
	for a in DevArgs.all():
		if a.begins_with("--drawer="):
			fn.open.call(a.substr(9))
	if Settings.fx_level() >= 1 and not DevArgs.has("--nohero"):
		var loading_tag := PaperTheme.tag("Loading live preview…", 18)
		loading_tag.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		loading_tag.offset_top = 30
		root.add_child(loading_tag)
		await get_tree().process_frame
		await get_tree().process_frame
		if not is_instance_valid(root):
			return
		_hero_start(Game.stage_index, Game.race_tod(), -1)
		if not is_instance_valid(root):
			return
		loading_tag.queue_free()
		var hide := create_tween()
		hide.tween_property(art, "self_modulate:a", 0.0, 0.7)


func _standings_table(parent: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 30)
	var panel := PanelContainer.new()
	panel.add_child(grid)
	parent.add_child(panel)
	for h in ["Pos", "Driver", "Car", "Points"]:
		grid.add_child(_cell(h, true))
	var rows := Game.standings()
	for i in rows.size():
		var r: Dictionary = rows[i]
		var you: bool = r["name"] == "You"
		grid.add_child(_cell("%d" % (i + 1), you))
		grid.add_child(_cell(r["name"], you))
		grid.add_child(_cell(Catalog.cars()[int(r["car"])]["name"], you))
		grid.add_child(_cell(str(r["points"]), you))


func _cell(t: String, bold: bool) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 22 if not bold else 23)
	if bold:
		l.add_theme_color_override("font_color", PaperTheme.ACCENT)
	return l


# --- pause ----------------------------------------------------------------------------------------

func _pause() -> void:
	if _paused or race == null or race.attract or not _race_open:
		return
	_paused = true
	GameLog.event("PAUSE", "paused")
	get_tree().paused = true
	race.set_overlay_visible(false)
	Haptics.stop()
	_pause_menu()


func _pause_menu() -> void:
	_clear_menu()
	_back = _resume
	var v := _center_box()
	v.add_child(PaperTheme.tag("Paused", 44))
	v.add_child(_button("Resume", _resume, 340))
	v.add_child(_button("Restart stage", _start_race, 340))
	v.add_child(_button("Photo mode", _photo_mode, 340))
	if race and not race.attract:
		v.add_child(_button("Stage map", func(): _topo_view(_pause_menu), 340))
	if _debug_unlocked:
		v.add_child(_button("Debug log", func(): _log_view(_pause_menu), 340))
	v.add_child(_button("Settings", func():
		_settings_return = _pause_menu
		_settings(), 340))
	v.add_child(_button("Quit to menu", func():
		_paused = false
		get_tree().paused = false
		await _start_attract(Game.stage_index)
		_title(), 340))
	_focus_first(v)


func _photo_mode() -> void:
	_clear_menu()
	_back = Callable()
	if race._hud_layer:
		race._hud_layer.visible = false
	var cockpit_view := race.camera.view_index() == ChaseCamera.COCKPIT
	race.player.cockpit(false)
	var orbit := Camera3D.new()
	orbit.fov = 50.0
	orbit.far = race.camera.far
	race.add_child(orbit)
	orbit.global_transform = race.camera.global_transform
	var driving_post := post.material
	post.material = driving_post.duplicate()
	var pm := PhotoMode.new()
	pm.setup(orbit, race.player, post.material)
	orbit.make_current()
	menu.add_child(pm)
	pm.closed.connect(func():
		pm.queue_free()
		race.player.cockpit(cockpit_view)
		race.camera.make_current()
		orbit.queue_free()
		post.material = driving_post
		_apply_post()
		race.camera.snap()
		_pause_menu())


func _resume() -> void:
	_paused = false
	GameLog.event("PAUSE", "resumed")
	if race:
		race.set_overlay_visible(true)
	_clear_menu()
	_back = Callable()
	get_tree().paused = false
	if race:
		race.resume_input()


# --- settings -------------------------------------------------------------------------------------

## Dev preview: the topographic map of the current stage.
func _topo_view(back: Callable = Callable()) -> void:
	var pg := _page("Stage map", back if back.is_valid() else _title, true)
	var tm := TopoMap.new()
	tm.custom_minimum_size = Vector2(900, 420)
	tm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	(pg["content"] as VBoxContainer).add_child(row)
	row.add_child(_button("Zoom to car / whole stage", func():
		tm.zoomed = not tm.zoomed
		tm.queue_redraw(), 420))
	(pg["content"] as VBoxContainer).add_child(tm)
	await get_tree().process_frame
	tm.setup(race.stage.track)
	if race.player:
		tm.set_player(race.player.pos)


## What's new: the changelog as a scrolling page of short entries.
func _changelog_view() -> void:
	var pg := _page("What's new", _title, true)
	var content: VBoxContainer = pg["content"]
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", PaperTheme.box(PaperTheme.CREAM_HI))
	panel.add_child(list)
	scroll.add_child(panel)
	for e: Dictionary in Changelog.ENTRIES:
		var head := Label.new()
		head.text = str(e["title"])
		head.add_theme_font_size_override("font_size", 28)
		list.add_child(head)
		for ln in e["lines"]:
			list.add_child(_note(str(ln)))


## The level log: shows the newest lines and copies the whole thing to the clipboard to paste into a bug report.
func _log_view(back: Callable) -> void:
	var pg := _page("Debug log", back, true)
	var content: VBoxContainer = pg["content"]
	var status := "This level: %d lines recorded." % GameLog.line_count() if GameLog.active else "No level is running. The log of the last level you played is shown."
	content.add_child(_note(status + " The log restarts each time a level loads. It is saved every couple of seconds, so it survives a crash."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	content.add_child(row)
	var export_btn := _button("Export full log to a text file", func(): pass, 520)
	var export_note := _note("")
	export_btn.pressed.connect(func():
		var path := GameLog.export_to_file()
		export_note.text = ("Saved to: " + path + "\nOpen the Files app > Downloads to find it, then send it to me.") if path != "" else "Could not write the file. Use the copy button instead."
		export_btn.text = "Exported")
	content.add_child(export_btn)
	content.add_child(export_note)
	var copy_btn := _button("Copy a short version (last 45 lines)", func(): pass, 520)
	copy_btn.pressed.connect(func():
		var txt := GameLog.compact(GameLog.text())
		DisplayServer.clipboard_set(txt)
		copy_btn.text = "Copied %d KB" % maxi(1, txt.length() / 1024))
	content.add_child(copy_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var lbl := Label.new()
	lbl.text = GameLog.text(150)
	lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 15)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["monospace", "Courier New", "DejaVu Sans Mono"])
	lbl.add_theme_font_override("font", mono)
	scroll.add_child(lbl)


func _settings() -> void:
	var pg := _page("Settings", func(): _settings_return.call(), true, preload("res://ui/previews/pinewood.png"))
	var margins := (pg.top as Control).get_parent().get_parent() as MarginContainer
	var inset := maxi(36, roundi((menu.size.x - 1180.0) * 0.5))
	margins.add_theme_constant_override("margin_left", inset)
	margins.add_theme_constant_override("margin_right", inset)
	menu.set_meta("tabs", true)
	var top: HBoxContainer = pg["top"]
	var tab_btns: Array = []
	_settings_tab = mini(_settings_tab, _tab_count() - 1)
	for i in _tab_count():
		var idx := i
		var b := _button(SETTINGS_TABS[i], func():
			_settings_tab = idx
			_settings())
		(b as PaperButton).active = i == _settings_tab
		top.add_child(b)
		tab_btns.append(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var sheet := PaperSheet.new(18)
	sheet.deco = PaperSheet.Deco.CLIP
	sheet.crease = true
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_child(scroll)
	(pg["content"] as VBoxContainer).add_child(sheet)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	match _settings_tab:
		0:
			var pr := HBoxContainer.new()
			pr.add_theme_constant_override("separation", 12)
			var cur: String = Settings.g("preset")
			var preset_lbl := _label("Quality preset (%s)" % cur.capitalize(), 420)
			pr.add_child(preset_lbl)
			var chip_row := HBoxContainer.new()
			chip_row.add_theme_constant_override("separation", 6)
			chip_row.custom_minimum_size.x = 640   # starts in the same column as every other control below
			pr.add_child(chip_row)
			for p in ["low", "medium", "high", "ultra"]:
				var pn: String = p
				var b := _button(p.capitalize(), func():
					Settings.apply_preset(pn)
					_settings(), 0)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.clip_text = true
				b.add_theme_font_size_override("font_size", 17)
				(b as PaperButton).primary = p == cur
				chip_row.add_child(b)
			# "Custom" lights up by itself when the options below no longer match a preset; tapping it changes nothing.
			var cb := _button("Custom", func(): pass, 0)
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.clip_text = true
			cb.add_theme_font_size_override("font_size", 17)
			chip_row.add_child(cb)
			# The chips follow the settings live: changing any graphics option below lights Custom straight away.
			var chip_names: Array = ["low", "medium", "high", "ultra", "custom"]
			var paint_presets := func(_key = ""):
				var now: String = Settings.g("preset")
				preset_lbl.text = ("Quality preset (%s)" % now.capitalize()).to_upper()
				for ci in chip_row.get_child_count():
					var chb := chip_row.get_child(ci) as Button
					if chb == null:
						continue
					(chb as PaperButton).primary = str(chip_names[ci]) == now
			paint_presets.call()
			Settings.changed.connect(paint_presets)
			chip_row.tree_exiting.connect(func(): Settings.changed.disconnect(paint_presets))
			list.add_child(pr)
			list.add_child(_choice("Pop-up scenery animation", ["Off (static, batched)", "On (unfolds as you drive)"], 1 if Settings.g("popups") else 0,
				func(i): Settings.set_value("popups", i == 1)))
			if Settings.desktop_class_gpu():
				list.add_child(_choice("Supersampling (PC graphics card)", ["Off", "1.25x", "1.5x", "2x"], [1.0, 1.25, 1.5, 2.0].find(float(Settings.g("supersample"))) if [1.0, 1.25, 1.5, 2.0].has(float(Settings.g("supersample"))) else 0,
					func(i): Settings.set_value("supersample", [1.0, 1.25, 1.5, 2.0][i])))
			list.add_child(_slider("Resolution scale", Settings.MIN_RENDER_SCALE, 1.0, 0.05, float(Settings.g("render_scale")), func(v): Settings.set_value("render_scale", v), "%d%%", 100.0))
			list.add_child(_note("Lower draws the 3D scene at fewer pixels: faster on slow phones and tablets, slightly softer. Menus and text stay sharp."))
			list.add_child(_choice("Shadows", ["Off", "Low", "High"], int(Settings.g("shadows")), func(i): Settings.set_value("shadows", i)))
			list.add_child(_choice("Tilt-shift lens blur", ["Off", "Low", "High"], int(Settings.g("tilt_shift")), func(i): Settings.set_value("tilt_shift", i)))
			list.add_child(_choice("Anti-aliasing (MSAA)", ["Off", "2x", "4x"], int(Settings.g("msaa")), func(i): Settings.set_value("msaa", i)))
			list.add_child(_slider("Scenery density", 0.3, 1.0, 0.05, float(Settings.g("density")), func(v): Settings.set_value("density", v), "%d%%", 100.0))
			_next_race_note(list)
			list.add_child(_slider("Draw distance", 60.0, 160.0, 10.0, float(Settings.g("draw_distance")), func(v): Settings.set_value("draw_distance", v), "%d m", 1.0))
			list.add_child(_slider("Weather particles", 0.2, 1.0, 0.1, float(Settings.g("particles")), func(v): Settings.set_value("particles", v), "%d%%", 100.0))
			list.add_child(_choice("Paper fibre & grain detail", ["Off", "On"], 1 if Settings.g("paper_detail") else 0, func(i): Settings.set_value("paper_detail", i == 1)))
			var fps_vals := [30, 60, 90, 120, 0]
			list.add_child(_choice("Frame rate", ["30 fps", "60 fps", "90 fps", "120 fps", "Match display"], maxi(0, fps_vals.find(int(Settings.g("fps")))), func(i): Settings.set_value("fps", fps_vals[i])))
			list.add_child(_choice("Surface relief", ["Off", "On"], 1 if Settings.g("relief") else 0, func(i): Settings.set_value("relief", i == 1)))
			list.add_child(_choice("Glow around bright lights", ["Off", "On"], 1 if Settings.g("glow") else 0, func(i): Settings.set_value("glow", i == 1)))
			list.add_child(_choice("Depth effects", ["Off", "Shading + haze", "Shading, haze + focus"], int(Settings.g("depth_fx")), func(i): Settings.set_value("depth_fx", i)))
			list.add_child(_choice("Ink outlines & layer shadows", ["Off", "On"], 1 if Settings.g("ink_lines") else 0, func(i): Settings.set_value("ink_lines", i == 1)))
			list.add_child(_choice("Paper edge sheen", ["Off", "On"], 1 if Settings.g("edge_sheen") else 0, func(i): Settings.set_value("edge_sheen", i == 1)))
			list.add_child(_choice("Film colour look", ["Off", "On"], 1 if Settings.g("film_look") else 0, func(i): Settings.set_value("film_look", i == 1)))
			list.add_child(_choice("Car paint gloss (clear coat)", ["Off", "Subtle", "Full"], 0 if float(Settings.g("car_gloss")) < 0.2 else (1 if float(Settings.g("car_gloss")) < 0.75 else 2), func(i): Settings.set_value("car_gloss", [0.0, 0.5, 1.0][i])))
			list.add_child(_choice("Season (foliage)", ["Stage default", "Green summer", "Autumn", "Winter (snow)", "Spring (blossom)"], int(Settings.g("season")), func(i): Settings.set_value("season", i)))
			_next_race_note(list)
			list.add_child(_slider("Cockpit field of view", 58, 90, 1, float(Settings.g("cockpit_fov")), func(v): Settings.set_value("cockpit_fov", v), "%d°", 1.0))
			list.add_child(_choice("Speed effects (wider view, shake)", ["Off", "On"], 1 if Settings.g("speed_fx") else 0, func(i): Settings.set_value("speed_fx", i == 1)))
			list.add_child(_choice("Visual car damage (bodywork)", ["Off", "On"], 1 if Settings.g("visual_damage") else 0, func(i): Settings.set_value("visual_damage", i == 1)))
			list.add_child(_choice("Windscreen rain & dust", ["Off", "On"], 1 if Settings.g("glass_fx") else 0, func(i): Settings.set_value("glass_fx", i == 1)))
			_next_race_note(list)
			list.add_child(_choice("Backlit paper", ["Off", "On"], 1 if Settings.g("backlit") else 0, func(i): Settings.set_value("backlit", i == 1)))
			list.add_child(_choice("Drifting dust and pollen", ["Off", "On"], 1 if Settings.g("motes") else 0, func(i): Settings.set_value("motes", i == 1)))
			_next_race_note(list)
			list.add_child(_choice("Light glow (night)", ["Off", "On"], 1 if Settings.g("light_halos") else 0, func(i): Settings.set_value("light_halos", i == 1)))
			list.add_child(_choice("Drone camera on video screens", ["Off", "On"], 1 if Settings.g("drone_screen") else 0, func(i): Settings.set_value("drone_screen", i == 1)))
			list.add_child(_aligned_button("Default (reset graphics)", func():
				Settings.reset_keys(Settings.GRAPHICS_KEYS + Settings.GRAPHICS_EXTRA, true)
				_settings()))
		1:
			list.add_child(_choice("On-screen controls", ["Auto (hide with controller)", "Always show", "Off"], int(Settings.g("touch_controls")), func(i): Settings.set_value("touch_controls", i)))
			var tilt_row := _slider("Tilt sensitivity", 0.5, 2.0, 0.1, float(Settings.g("tilt_sens")), func(v): Settings.set_value("tilt_sens", v), "%.1fx", 1.0)
			var invert_row := _choice("Invert tilt", ["Off", "On"], 1 if Settings.g("tilt_invert") else 0, func(i): Settings.set_value("tilt_invert", i == 1))
			tilt_row.visible = int(Settings.g("touch_mode")) == 1
			invert_row.visible = tilt_row.visible
			list.add_child(_choice("Steering", ["Buttons", "Tilt the phone"], int(Settings.g("touch_mode")), func(i):
				Settings.set_value("touch_mode", i)
				tilt_row.visible = i == 1
				invert_row.visible = i == 1))
			list.add_child(tilt_row)
			list.add_child(invert_row)
			list.add_child(_choice("Camera view", ChaseCamera.VIEWS.map(func(v): return v["name"]), int(Settings.g("camera")), func(i): Settings.set_value("camera", i)))
			list.add_child(_choice("Accelerator trigger", ["Match touch", "Progressive"], int(Settings.g("progressive_trigger")), func(i): Settings.set_value("progressive_trigger", i == 1)))
			list.add_child(_choice("Controller triggers", ["Auto", "Zero rest", "Half rest", "Brake with X only"], int(Settings.g("controller_trigger_mode")), func(i):
				Settings.set_value("controller_trigger_mode", i)))
			var pedal_test := PedalReadout.new()
			pedal_test.add_theme_font_size_override("font_size", 18)
			pedal_test.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(pedal_test)
			list.add_child(_choice("Speed units", ["km/h", "mph"], int(Settings.g("units")), func(i): Settings.set_value("units", i)))
			var pads := Input.get_connected_joypads()
			var pad_txt := "No controller connected." if pads.is_empty() else "Connected: " + ", ".join(pads.map(func(d): return Input.get_joy_name(d)))
			list.add_child(_note(pad_txt + "  Menus: D-pad or left stick to move, A to select, B to go back. Driving: RT/A accelerate, LT/X brake, B/RB handbrake, Y reset, Start pause, Back/LB or the camera icon cycles camera views."))
			list.add_child(_note("Keyboard: W/S or arrows, Space handbrake, R reset, C camera, Esc pause."))
		2:
			list.add_child(_section("Driving aids"))
			list.add_child(_choice("Auto braking", ["None", "Helpful", "Full"], int(Settings.g("auto_brake")), func(i): Settings.set_value("auto_brake", i)))
			list.add_child(_note("Helpful brakes lightly when you are carrying far too much speed into a corner. You still need to brake early and pick your line. Full brakes for every corner for you."))
			list.add_child(_choice("Track assist", ["Off", "On"], 1 if Settings.g("track_assist") else 0, func(i): Settings.set_value("track_assist", i == 1)))
			list.add_child(_note("Posts and a strip on the road show how your speed suits each corner ahead: red means slow down more, yellow means about right, green means you will easily make it."))
			list.add_child(_section("Co-driver"))
			if ResourceLoader.exists(Race.CO_DRIVER_SCRIPT):
				var voice_script := load(Race.CO_DRIVER_SCRIPT)
				var voices: Array[String] = voice_script.available_voices()
				var voice_names: Array = ["Off"]
				voice_names.append_array(voices.map(func(id): return voice_script.PACK_NAMES[id]))
				var voice_index := (voices.find(voice_script.selected_voice(voices)) + 1) if Settings.g("codriver_on") else 0
				list.add_child(_choice("Co-driver voice", voice_names, voice_index,
					func(i):
						Settings.set_value("codriver_on", i > 0)
						if i > 0:
							Settings.set_value("codriver_voice", voices[i - 1])))
				if voices.any(func(id): return id in voice_script.PACK_NAMES):
					list.add_child(_choice("Co-driver call detail", voice_script.DETAIL_NAMES, int(Settings.g("codriver_detail")),
						func(i): Settings.set_value("codriver_detail", i)))
				list.add_child(_choice("Co-driver voice timing", ["Off", "Late", "Normal", "Early"], int(Settings.g("codriver_timing")),
					func(i): Settings.set_value("codriver_timing", i)))
			list.add_child(_section("HUD"))
			list.add_child(_choice("Mini map (circuits only)", ["Off", "Full", "Close"], Settings.minimap_mode(), func(i): Settings.set_value("hud_minimap", i)))
			list.add_child(_note("Full shows the whole circuit. Close zooms in on the stretch of track around you."))
			list.add_child(_choice("Stage progress (stages only)", ["Off", "On"], 1 if Settings.g("hud_progress") else 0, func(i): Settings.set_value("hud_progress", i == 1)))
			list.add_child(_aligned_button("Replay the Joker explainer", func(): _joker_intro(func(): _settings())))
		3:
			list.add_child(_choice("Haptics", ["Off", "On"], 1 if Settings.g("haptics") else 0, func(i): Settings.set_value("haptics", i == 1)))
			list.add_child(_slider("Haptic strength", 0.2, 1.5, 0.1, float(Settings.g("haptic_strength")), func(v):
				Settings.set_value("haptic_strength", v)
				Haptics.impulse(0.6, 0.12), "%d%%", 100.0))
			var vib_row := HBoxContainer.new()
			vib_row.add_theme_constant_override("separation", 12)
			vib_row.add_child(_label("Test vibration"))
			var vib_btn := _button("Test", func(): Haptics.test(), 220)
			vib_row.add_child(vib_btn)
			list.add_child(vib_row)
			list.add_child(_slider("Master volume", 0.0, 1.0, 0.05, float(Settings.g("master_vol")), func(v): Settings.set_value("master_vol", v), "%d%%", 100.0))
			list.add_child(_slider("Effects volume", 0.0, 1.0, 0.05, float(Settings.g("sfx_vol")), func(v): Settings.set_value("sfx_vol", v), "%d%%", 100.0))
			list.add_child(_slider("Engine volume", 0.0, 1.0, 0.05, float(Settings.g("engine_vol")), func(v): Settings.set_value("engine_vol", v), "%d%%", 100.0))
			if Sfx.has_music():
				list.add_child(_slider("Menu music volume", 0.0, 1.0, 0.05, float(Settings.g("music_vol")), func(v): Settings.set_value("music_vol", v), "%d%%", 100.0))
			list.add_child(_slider("Road noise volume", 0.0, 1.0, 0.05, float(Settings.g("road_vol")), func(v): Settings.set_value("road_vol", v), "%d%%", 100.0))
			list.add_child(_slider("Scenery pop-up sound volume", 0.0, 1.0, 0.05, float(Settings.g("popup_vol")), func(v): Settings.set_value("popup_vol", v), "%d%%", 100.0))
			list.add_child(_slider("Exhaust pop volume", 0.0, 1.0, 0.05, float(Settings.g("pop_vol")), func(v): Settings.set_value("pop_vol", v), "%d%%", 100.0))
			if RecordedEngine.has_trial_engines():
				list.add_child(_choice("Engine sound (test banks)", ["Original", "Celica 1989", "Citroën DS3"], int(Settings.g("engine_set")), func(i): Settings.set_value("engine_set", i)))
				list.add_child(_slider("Test engine depth", 0.0, 1.0, 0.05, float(Settings.g("engine_depth")), func(v): Settings.set_value("engine_depth", v), "%d%%", 100.0))
				list.add_child(_slider("Test engine pitch (lower = deeper)", 0.7, 1.1, 0.02, float(Settings.g("engine_pitch")), func(v): Settings.set_value("engine_pitch", v), "%d%%", 100.0))
				list.add_child(_slider("Test engine throttle bark",0.0, 1.0, 0.05, float(Settings.g("engine_bark")), func(v): Settings.set_value("engine_bark", v), "%d%%", 100.0))
			if Sfx.has_trial_pops():
				list.add_child(_choice("Exhaust pop sound", ["Original", "Trial set (5 recorded)"], int(Settings.g("pop_set")), func(i):
					Settings.set_value("pop_set", i)
					Sfx.play("pop_es_0" if i == 1 else "pop_0", -4.5)))
			if ResourceLoader.exists(Race.CO_DRIVER_SCRIPT):
				list.add_child(_slider("Co-driver volume", 0.0, 1.0, 0.05, float(Settings.g("codriver_volume")), func(v): Settings.set_value("codriver_volume", v), "%d%%", 100.0))
			if ResourceLoader.exists(Race.CROSSING_AUDIO_SCRIPT):
				list.add_child(_choice("Crossing sounds", ["Off", "On"], int(Settings.g("crossing_audio")), func(i): Settings.set_value("crossing_audio", i == 1)))
			list.add_child(_aligned_button("Default (reset audio & haptics)", func():
				Settings.reset_keys(Settings.AUDIO_KEYS)
				_settings()))
		4:
			list.add_child(_note("Tools for finding and reporting problems."))
			if Unlock.test_switch_allowed():
				list.add_child(_choice("Version for testing", ["Free game", "Full game"], 1 if Unlock.is_full() else 0, func(i): Unlock.set_full(i == 1, "debug")))
				list.add_child(_note("Switches the locks on or off without a purchase, to test the free game."))
			list.add_child(_button("Automatic test (benchmark, crash hunt and more)", func(): _autotest_view(func(): _settings()), 520))
			list.add_child(_button("Debug log (copy for bug reports)", func(): _log_view(func(): _settings()), 460))
			list.add_child(_choice("Show FPS counter", ["Off", "On"], 1 if Settings.g("show_fps") else 0, func(i): Settings.set_value("show_fps", i == 1)))
			list.add_child(_choice("Debug panel (for bug reports)", ["Off", "On"], 1 if Settings.g("debug_hud") else 0, func(i): Settings.set_value("debug_hud", i == 1)))
			list.add_child(_note("The debug panel shows car, track, sector, surface and speed in the corner of the race screen. Include it in screenshots when reporting a problem."))
	var rows: Array = [tab_btns]
	for child in list.get_children():
		var controls := _focus_controls(child)
		if not controls.is_empty():
			rows.append(controls)
	rows.append(_focus_controls(pg.bar))
	_focus_rows(rows, tab_btns[_settings_tab])


func _label(t: String, w := 420.0) -> Label:
	var l := Label.new()
	l.text = t.to_upper()
	l.custom_minimum_size.x = w
	l.add_theme_font_size_override("font_size", 27)
	return l


var _audio_test_label: Label


## Dev/test: record the current engine set through the real audio path and save it as a WAV (Downloads if the OS allows, else app storage).
func _record_audio_test() -> void:
	if get_node_or_null("AudioTest") != null:
		return
	var scene: Node = load("res://tools/audio_scene.gd").new()
	scene.name = "AudioTest"
	scene.quit_when_done = false
	scene.record = true
	scene.scenes = ["idle", "pull", "lift"]
	scene.style = "gt4"
	scene.label = ["original", "celica", "ds3"][clampi(int(Settings.g("engine_set")), 0, 2)]
	scene.finished.connect(func(path: String) -> void:
		var shown := path
		if path != "":
			var dl := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
			if dl != "" and DirAccess.copy_absolute(path, dl.path_join(path.get_file())) == OK:
				shown = dl.path_join(path.get_file())
		if is_instance_valid(_audio_test_label):
			_audio_test_label.text = ("Saved: " + shown) if shown != "" else "Recording failed (no audio captured)."
		)
	add_child(scene)
	if is_instance_valid(_audio_test_label):
		_audio_test_label.text = "Recording... keep this screen open (about 38 s)."


## A heading that splits a settings page into sections.
func _section(t: String) -> Label:
	var l := Label.new()
	l.text = t.to_upper()
	l.add_theme_font_size_override("font_size", 31)
	l.add_theme_color_override("font_color", Color("#8a4b22"))
	l.custom_minimum_size.y = 52
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return l


## A small line under a setting that only takes effect when the next stage or race loads.
func _next_race_note(list: Control) -> void:
	var l := Label.new()
	l.text = "Applies from the next race."
	l.add_theme_font_override("font", PaperCraft.font("body", 500, true))
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color("#7a6248"))
	list.add_child(l)


func _note(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", PaperCraft.font("body", 500, true))
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Color("#4d3a26"))
	l.custom_minimum_size.x = 600
	# A strip of masking-tape paper with a ragged feel: warm beige, a hair of kraft border.
	var tape := PaperCraft.rounded(Color("#ecdfba"), 3, Color(PaperCraft.KRAFT_LIGHT, 0.8), 1, 0)
	tape.content_margin_left = 18
	tape.content_margin_right = 18
	tape.content_margin_top = 6
	tape.content_margin_bottom = 8
	l.add_theme_stylebox_override("normal", tape)
	return l


## A cycling choice: press (or left / right on a controller) to change.
## AI difficulty and number of opponents, shown on the confirmation screens of Race and Championship events.
func _ai_rows(parent: Control, opponents_locked := false) -> Array:
	var rows: Array = []
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	parent.add_child(line)
	var diff := _choice("AI difficulty", ["Easy", "Medium", "Hard"], int(Settings.g("ai_difficulty")), func(i): Settings.set_value("ai_difficulty", i))
	(diff.get_child(0) as Control).custom_minimum_size.x = 150
	(diff.get_child(1) as Control).custom_minimum_size.x = 200
	line.add_child(diff)
	rows.append(_focus_controls(diff))
	if opponents_locked:
		var fixed := _note("Opponents: %d · %s (fixed for this championship)" % [Game.champ_entrants.size() - 1,
			"%s class only" % Catalog.class_name_of(Game.car_index) if bool(Settings.g("same_class")) else "any class"])
		fixed.custom_minimum_size.x = 0.0
		line.add_child(fixed)
	else:
		var opp := _choice("Opponents", OPP_LABELS, _opp_index(), func(i):
			Settings.set_value("opponents", OPP_CHOICES[i])
			if Game.mode == Game.Mode.CHAMPIONSHIP:
				Game.reset_champ_entrants()
				_champ_intro.call_deferred())
		(opp.get_child(0) as Control).custom_minimum_size.x = 112
		(opp.get_child(1) as Control).custom_minimum_size.x = 110
		line.add_child(opp)
		rows[0].append_array(_focus_controls(opp))
		var grid := _choice("Cars", ["Any class", "%s only" % Catalog.class_name_of(Game.car_index)], 1 if bool(Settings.g("same_class")) else 0, func(i):
			Settings.set_value("same_class", i == 1)
			if Game.mode == Game.Mode.CHAMPIONSHIP:
				Game.reset_champ_entrants()
				_champ_intro.call_deferred())
		(grid.get_child(0) as Control).custom_minimum_size.x = 64
		(grid.get_child(1) as Control).custom_minimum_size.x = 240
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(grid)
		rows[0].append_array(_focus_controls(grid))
	return rows


func _choice(label: String, options: Array, current: int, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label(label))
	var state := {"i": clampi(current, 0, options.size() - 1)}
	var b := PaperButton.new()
	b.custom_minimum_size.x = 520
	b.focus_mode = Control.FOCUS_ALL
	b.chevrons = true
	b.text = str(options[state["i"]]).to_upper()
	var change := func(d: int):
		state["i"] = (state["i"] + d + options.size()) % options.size()
		b.text = str(options[state["i"]]).to_upper()
		Sfx.toggle()
		on_change.call(state["i"])
	# Touch / mouse: the "<" end steps back, the ">" end (and the middle) steps forward. Keys and pad: left / right
	# step, accept steps forward. The press is handled directly so one tap is exactly one step.
	b.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			b.grab_focus()
			change.call(-1 if ev.position.x < b.size.x * 0.3 else 1)
			b.accept_event()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]:
			change.call(-1)
			b.accept_event()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
			change.call(1)
			b.accept_event()
		elif ev.is_action_pressed("ui_left"):
			change.call(-1)
			b.accept_event()
		elif ev.is_action_pressed("ui_right") or ev.is_action_pressed("ui_accept"):
			change.call(1)
			b.accept_event())
	row.add_child(b)
	return row


func _slider(label: String, mn: float, mx: float, stp: float, value: float, on_change: Callable, fmt: String, mul: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_label(label))
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = stp
	s.value = value
	s.custom_minimum_size = Vector2(330, 36)
	s.focus_mode = Control.FOCUS_ALL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var vl := Label.new()
	vl.custom_minimum_size.x = 110
	vl.add_theme_font_size_override("font_size", 26)
	vl.text = fmt % (value * mul)
	row.add_child(vl)
	s.value_changed.connect(func(v):
		vl.text = fmt % (v * mul))
	s.drag_ended.connect(func(_c): on_change.call(s.value))
	s.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_released("ui_left") or ev.is_action_released("ui_right"):
			on_change.call(s.value))
	return row


# --- results ----------------------------------------------------------------------------------------

func _on_race_finished(result: Dictionary) -> void:
	if _at_running:
		return
	if race:
		race.set_overlay_visible(false)
	_last_result = result
	Haptics.stop()
	match Game.mode:
		Game.Mode.TIME_TRIAL:
			_tt_results(result)
		Game.Mode.RACE:
			_race_results(result)
		_:
			Game.record_champ_round(result["rows"])
			_champ_results(result)
	var finished_race: WeakRef = weakref(race)
	var page := _menu_page
	get_tree().create_timer(18.0).timeout.connect(func(): _freeze_results_world(finished_race.get_ref() as Race, page))


func _results_back() -> void:
	# One gentle offer, after the first finished race of the free game.
	if not Unlock.is_full() and not bool(Settings.g("unlock_prompt_seen")):
		Settings.set_value("unlock_prompt_seen", true)
		_unlock_card(_results_back, "Enjoying Paper Rally? The full game adds every car and stage.")
		return
	await _start_attract(Game.stage_index)
	if Game.mode == Game.Mode.CHAMPIONSHIP:
		_title()
	else:
		_stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false)))


## The souvenir-postcard page the result screens share. Returns the Postcard; fill pc.body, add buttons to pc.bar.
func _postcard_page(title: String, subtitle: String, photo: Texture2D = null) -> Postcard:
	_clear_menu()
	var pc := Postcard.new()
	pc.title = title
	pc.subtitle = subtitle
	pc.photo = photo
	pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(pc)
	return pc


func _ticket_bar(pc: Postcard, entries: Array) -> Button:
	# entries: [text, callable, tint, min_width]; the first is the main action and gets focus
	var tilts := [-0.035, 0.02, -0.02, 0.03]
	var fills := [Color("#f6e2d2"), Color("#e4e4dc"), Color("#f1ead6"), Color("#f6e2d2")]
	var first: Button
	for i in entries.size():
		var e: Array = entries[i]
		var t := Postcard.ticket(str(e[0]), e[1], e[2], fills[i % 4], tilts[i % 4], float(e[3]))
		pc.bar.add_child(t)
		if i == 0:
			first = t
	return first


func _tt_results(r: Dictionary) -> void:
	if not r.has("record"):   # the page is built again on the way back from the unlock card: the time counts once
		r["record"] = Game.submit_time(int(r["stage"]), float(r["player_time"]))
	var stg: Dictionary = Catalog.stages()[int(r["stage"])]
	var circuit := bool(stg.get("circuit", false))
	var pc := _postcard_page("CIRCUIT COMPLETE" if circuit else "STAGE COMPLETE", "TIME TRIAL \u2022 " + str(stg.variant_name).to_upper(), Catalog.stage_preview(stg))
	_back = _results_back
	var mi := int(r["medal"])
	var m: Array = r["medals"]
	var medal := Postcard.Rosette.new(mi)
	pc.medal = medal
	pc.add_child(medal)
	var split := Postcard.body_split()
	var left := Control.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = split
	pc.body.add_child(left)
	var rm := MarginContainer.new()
	rm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rm.size_flags_stretch_ratio = 1.0 - split
	rm.add_theme_constant_override("margin_left", 34)
	rm.add_theme_constant_override("margin_right", 10)
	pc.body.add_child(rm)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	rm.add_child(col)
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 12)
	head_row.add_child(Postcard.Stopwatch.new())
	var head := Label.new()
	head.text = Catalog.stage_title(int(r["stage"])).to_upper()
	head.add_theme_font_override("font", PaperCraft.font("cond", 800))
	head.add_theme_color_override("font_color", PaperCraft.INK)
	head.clip_text = true
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_font := PaperCraft.font("cond", 800)
	var head_fs := 42
	while head_fs > 24 and head_font.get_string_size(head.text, HORIZONTAL_ALIGNMENT_LEFT, -1, head_fs).x > 500.0:
		head_fs -= 2
	head.add_theme_font_size_override("font_size", head_fs)
	head_row.add_child(head)
	col.add_child(head_row)
	var rule := ColorRect.new()
	rule.color = Color(PaperCraft.INK, 0.55)
	rule.custom_minimum_size = Vector2(0, 3)
	col.add_child(rule)
	var kick := Label.new()
	kick.text = "BEST LAP" if circuit else "STAGE TIME"
	kick.add_theme_font_override("font", PaperCraft.font("cond", 600))
	kick.add_theme_font_size_override("font_size", 28)
	kick.add_theme_color_override("font_color", PaperCraft.INK)
	col.add_child(kick)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 30)
	var tbox := PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(1, 1, 1, 0.25)
	tsb.border_color = Color(PaperCraft.INK, 0.45)
	tsb.set_border_width_all(2)
	tsb.content_margin_left = 22
	tsb.content_margin_right = 22
	tsb.content_margin_top = 2
	tsb.content_margin_bottom = 2
	tbox.add_theme_stylebox_override("panel", tsb)
	var tl := Label.new()
	tl.text = Game.fmt_time(r["player_time"])
	tl.add_theme_font_override("font", PaperCraft.font("cond", 800, true))
	tl.add_theme_font_size_override("font_size", 66)
	tl.add_theme_color_override("font_color", PaperCraft.INK)
	tbox.add_child(tl)
	trow.add_child(tbox)
	if r["record"]:
		trow.add_child(Postcard.InkStamp.new("NEW RECORD"))
	col.add_child(trow)
	var tiers: Array = ["GOLD", "SILVER", "BRONZE"]
	var tier_cols: Array = [Color("#e0b53f"), Color("#bcc3cc"), Color("#c98a55")]
	var targets := HBoxContainer.new()
	targets.add_theme_constant_override("separation", 14)
	targets.custom_minimum_size.y = 124
	for i in 3:
		var tag := Postcard.Tag.new()
		tag.tier_name = tiers[i]
		tag.col = tier_cols[i]
		tag.time_text = Game.fmt_time(m[i])
		tag.achieved = mi <= i
		targets.add_child(tag)
	col.add_child(targets)
	var pb := Label.new()
	pb.text = "PERSONAL BEST: %s" % Game.fmt_time(Game.best_time(int(r["stage"])))
	pb.add_theme_font_override("font", PaperCraft.font("cond", 600))
	pb.add_theme_font_size_override("font_size", 28)
	pb.add_theme_color_override("font_color", PaperCraft.INK)
	col.add_child(pb)
	var tickets: Array = [
		["Retry", _start_race, Color("#c9483a"), 160],
		["Next stage", func():
			Game.stage_index = Unlock.next_stage(Game.stage_index)
			_start_race(), Color("#5b6b78"), 235],
		["Stages", func():
			await _start_attract(Game.stage_index)
			_stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false))), Color("#3f6a8a"), 185],
		["Menu", func():
			await _start_attract(Game.stage_index)
			_title(), Color("#c9743a"), 150]]
	if not Unlock.is_full():
		var narrower: Array = [140, 212, 160, 135]   # one ticket more to fit on the row
		for i in tickets.size():
			tickets[i][3] = narrower[i]
		tickets.insert(2, ["Unlock all stages", func(): _unlock_card(func(): _tt_results(r)), Color("#2f7a3a"), 304])
	var first := _ticket_bar(pc, tickets)
	_focus_rows([_focus_controls(pc.bar)], first)


func _results_table(parent: Control, rows: Array, with_points: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 5 if with_points else 4
	grid.add_theme_constant_override("h_separation", 30)
	var panel := PanelContainer.new()
	panel.add_child(grid)
	parent.add_child(panel)
	var heads := ["Pos", "Driver", "Car", "Time"]
	if with_points:
		heads.append("Pts")
	for h in heads:
		grid.add_child(_cell(h, true))
	var lead: float = rows[0]["time"]
	for i in rows.size():
		var r: Dictionary = rows[i]
		var you: bool = r["player"]
		grid.add_child(_cell(str(i + 1), you))
		grid.add_child(_cell(r["name"], you))
		grid.add_child(_cell(Catalog.cars()[maxi(int(r["car"]), 0)]["name"], you))
		var t: float = r["time"]
		grid.add_child(_cell(Game.fmt_time(t) if i == 0 else "+%.2f" % (t - lead), you))
		if with_points:
			grid.add_child(_cell(str(Catalog.POINTS[i] if i < Catalog.POINTS.size() else 0), you))


## Your finishing place on the race pages: a rosette on the car photo (a number in the middle).
func _race_photo(pc: Postcard, r: Dictionary, place: int) -> void:
	pc.photo = Catalog.stage_preview(Catalog.stages()[int(r.stage)])
	var cid: String = str(Catalog.cars()[maxi(Game.car_index, 0)].id)
	var path := "res://ui/car_profiles/%s.png" % cid
	if ResourceLoader.exists(path):
		pc.car = load(path)
	var medal := Postcard.Rosette.new(place - 1 if place <= 3 else 3, str(place))
	pc.medal = medal
	pc.add_child(medal)


func _race_place(r: Dictionary) -> int:
	var rows: Array = r["rows"]
	for i in rows.size():
		if rows[i]["player"]:
			return i + 1
	return 1


func _race_results(r: Dictionary) -> void:
	var stg: Dictionary = Catalog.stages()[int(r.stage)]
	var pc := _postcard_page("RACE RESULT", (str(stg.variant_name) + " \u2022 " + Game.mode_name()).to_upper())
	_back = _results_back
	_race_photo(pc, r, _race_place(r))
	var rr := RaceResults.new()
	rr.postcard = true
	rr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.body.add_child(rr.setup(r))
	var first := _ticket_bar(pc, [
		["Race again", _start_race, Color("#c9483a"), 260],
		["Stages", func():
			await _start_attract(Game.stage_index)
			_stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false))), Color("#3f6a8a"), 185],
		["Menu", func():
			await _start_attract(Game.stage_index)
			_title(), Color("#c9743a"), 150]])
	_focus_rows([_focus_controls(pc.bar)], first)


func _champ_results(r: Dictionary) -> void:
	var se := Game.current_series()
	var done := Game.champ_finished()
	var pc := _postcard_page("CHAMPIONSHIP COMPLETE" if done else "ROUND %d RESULT" % Game.champ_round, ("%s \u2022 ROUND %d OF %d" % [str(se["name"]), Game.champ_round, Game.champ_total_rounds()]).to_upper())
	_back = _results_back
	var info := RaceResults.champ_info(r)
	_race_photo(pc, r, int(info["final_pos"]) if done else _race_place(r))
	var rr := RaceResults.new()
	rr.postcard = true
	rr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.body.add_child(rr.setup(r, info))
	var first: Button
	if done:
		first = _ticket_bar(pc, [["Menu", func():
			await _start_attract(Game.stage_index)
			_title(), Color("#c9743a"), 220]])
	else:
		first = _ticket_bar(pc, [["Next stage", func(): _champ_intro(), Color("#c9483a"), 260]])
	_focus_rows([_focus_controls(pc.bar)], first)


# --- automated screenshots (development) -------------------------------------------------------------

func _parse_args() -> void:
	for a in DevArgs.all():
		if a.begins_with("--shot="):
			Game.no_save = true
			_shot["path"] = a.substr(7)
		elif a.begins_with("--tab="):
			_settings_tab = clampi(int(a.substr(6)), 0, SETTINGS_TABS.size() - 1)   # dev: which settings tab a --view=settings shot opens on
			_debug_unlocked = true
		elif a.begins_with("--stage="):
			_shot["stage"] = int(a.substr(8))
		elif a.begins_with("--time="):
			_shot["time"] = float(a.substr(7))
		elif a.begins_with("--view="):
			_shot["view"] = a.substr(7)
		elif a.begins_with("--preset="):
			Settings.apply_preset(a.substr(9))
		elif a.begins_with("--halo="):
			Settings.data["light_halos"] = a.substr(7) == "1"
		elif a == "--introreal":
			_shot["introreal"] = true
		elif a.begins_with("--season="):
			Settings.data["season"] = int(a.substr(9))
		elif a.begins_with("--archlight="):
			Stage.ARCH_STYLE = int(a.substr(12))
		elif a == "--debughud":
			Settings.data["debug_hud"] = true
		elif a.begins_with("--relief="):
			Settings.data["relief"] = a.substr(9) == "1"
		elif a.begins_with("--depthfx="):
			Settings.data["depth_fx"] = int(a.substr(10))
		elif a.begins_with("--carpaint="):
			Settings.data["car_gloss"] = float(a.substr(11))
		elif a.begins_with("--edgesheen="):
			Settings.data["edge_sheen"] = a.substr(12) == "1"
		elif a.begins_with("--engineset="):
			Settings.data["engine_set"] = int(a.substr(12))
		elif a.begins_with("--autobrake="):
			Settings.data["auto_brake"] = int(a.substr(12))
		elif a.begins_with("--trackassist="):
			Settings.data["track_assist"] = a.substr(14) == "1"
		elif a.begins_with("--ink="):
			Settings.data["ink_lines"] = a.substr(6) == "1"
		elif a.begins_with("--filmlook="):
			Settings.data["film_look"] = a.substr(11) == "1"
		elif a.begins_with("--glow="):
			Settings.data["glow"] = a.substr(7) == "1"
		elif a.begins_with("--popups="):
			Settings.data["popups"] = a.substr(9) == "1"
		elif a.begins_with("--camera="):
			Settings.data["camera"] = int(a.substr(9))
		elif a == "--notilt":
			Settings.data["tilt_shift"] = 0
		elif a == "--moves":
			Settings.data["time_moves"] = true
		elif a.begins_with("--tod="):
			Game.time_of_day = int(a.substr(6))
		elif a.begins_with("--weather="):
			Game.weather_override = int(a.substr(10))
		elif a == "--overview":
			_shot["overview"] = true
		elif a == "--nohud":
			_shot["nohud"] = true
		elif a.begins_with("--thumb="):
			_shot["thumb"] = int(a.substr(8))
		elif a.begins_with("--ox="):
			_shot["ox"] = float(a.substr(5))
		elif a.begins_with("--oz="):
			_shot["oz"] = float(a.substr(5))
		elif a.begins_with("--overhead="):
			_shot["overhead"] = float(a.substr(11))
		elif a.begins_with("--lightat="):
			_shot["lightat"] = float(a.substr(10))
		elif a.begins_with("--skyyaw="):
			_shot["skyyaw"] = float(a.substr(9))
		elif a.begins_with("--skypitch="):
			_shot["skypitch"] = float(a.substr(11))
		elif a.begins_with("--skyt="):
			_shot["skyt"] = float(a.substr(7))
		elif a.begins_with("--at="):
			_shot["at"] = float(a.substr(5))
		elif a.begins_with("--lat="):
			_shot["lat"] = float(a.substr(6))
		elif a.begins_with("--zoom="):
			_shot["zoom"] = float(a.substr(7))
		elif a.begins_with("--hazard="):
			_shot["hazard"] = a.substr(9)
		elif a.begins_with("--car="):
			Game.car_index = int(a.substr(6))
		elif a == "--sameclass":
			Settings.data["same_class"] = true
		elif a.begins_with("--mode="):
			Game.mode = int(a.substr(7))


## Test view: every car on a paper plinth.
func _lineup() -> void:
	var w := Node3D.new()
	add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#e6dcc4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#fff0da")
	env.ambient_light_energy = 0.3
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 0.6
	key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	key.shadow_enabled = not Settings.no_shadow_lights()
	w.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.3
	fill.rotation = Vector3(deg_to_rad(-35), deg_to_rad(10), 0)
	w.add_child(fill)
	var mat := ShaderMaterial.new()
	mat.shader = Stage.paper_shader()
	mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var cars := Catalog.cars()
	var pick := ""
	for a in DevArgs.all():
		if a.begins_with("--cars="):
			pick = a.substr(7)
	if pick != "":
		var want := pick.split(",")
		var sel: Array = []
		for c in cars:
			if want.has(str(c.get("style", ""))):
				sel.append(c)
		var cx := 0.0
		for i in sel.size():
			var m2 := CarModel.build(sel[i], i + 1, mat)
			var r2: Node3D = m2["root"]
			r2.position = Vector3(i * 4.2 - (sel.size() - 1) * 2.1, 0, 0)
			r2.rotation.y = 0.6
			w.add_child(r2)
			cx += 1.0
		var cam2 := Camera3D.new()
		cam2.fov = 38
		w.add_child(cam2)
		var span := maxf(4.0, sel.size() * 4.2)
		cam2.position = Vector3(0, 2.6, span * 0.62 + 4.0)
		cam2.look_at(Vector3(0, 0.8, 0))
		cam2.current = true
		post.visible = false
		return
	for i in cars.size():
		var m := CarModel.build(cars[i], i + 1, mat)
		var r: Node3D = m["root"]
		r.position = Vector3((i % 5) * 6.0 - 12.0, 0, (i / 5) * 6.5 - 10.0)
		r.rotation.y = 1.25
		w.add_child(r)
	var cam := Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	cam.position = Vector3(0, 15, 25)
	cam.look_at(Vector3(0, 0, 0))
	cam.current = true
	post.visible = false


## Leave the results screen running: finish a race, then keep the world simulating and log growth.
func _run_soak(list: Array) -> void:
	var secs := _arg_float("--soakfor=", 300.0)
	for si in list:
		Game.mode = Game.Mode.RACE if (Catalog.stages()[si].has("rx") or DevArgs.has("--grid")) else Game.Mode.TIME_TRIAL
		Game.stage_index = si
		await _start_race()
		var res := {}
		race.finished.connect(func(r): res["r"] = r)
		var frames := 0
		if DevArgs.has("--teleport"):
			race.player.place_at(race.stage.track.finish_s - 70.0, 0.0)
		while res.is_empty() and frames < 30 * 1500:
			await get_tree().process_frame
			frames += 1
		print("SOAK stage=%d finished=%s after %d frames" % [si, str(not res.is_empty()), frames])
		if not res.is_empty():
			_on_race_finished(res["r"])
		if DevArgs.has("--manualcam"):
			race.autopilot = false   # like a real player: the orbit camera runs behind the results page
		var t0 := Time.get_ticks_msec()
		var n := 0
		var last_log := 0.0
		while float(n) / 30.0 < secs:
			await get_tree().process_frame
			n += 1
			if float(n) / 30.0 - last_log >= _arg_float("--soakevery=", 30.0):
				last_log = float(n) / 30.0
				if DevArgs.has("--soakshots"):
					get_viewport().get_texture().get_image().save_png("/tmp/soak_%d_%03d.png" % [si, int(last_log)])
				var pl: Car = race.player
				print("SOAK stage=%d t=%ds nodes=%d objs=%d mem=%.0fMB orbit=%.0f race_t=%.0f player s=%.0f v=%.1f pos=%s cam=%s fps=%d draw=%d prims=%d" % [si, int(last_log), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, race._orbit_t, race.race_time, pl.s, pl.v_long, str(pl.global_position.snapped(Vector3.ONE * 0.1)), str(race.camera.global_position.snapped(Vector3.ONE * 0.1)), int(Performance.get_monitor(Performance.TIME_FPS)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])


func _run_bench() -> void:
	# Headless logic check: every stage, autopilot to the finish, in each mode.
	_shot["autopilot"] = true
	Engine.max_fps = 0
	var list: Array = range(Catalog.stages().size())
	if DevArgs.has("--mini"):
		list = [0, 13, 24]
	elif DevArgs.has("--quick"):
		list = range(0, Catalog.stages().size(), 4)
		list.append(35)
	for a in DevArgs.all():
		if a.begins_with("--only="):
			list = [int(a.substr(7))]
		elif a == "--rx":
			list = Catalog.rallycross_indices()
	Game.circuit_laps = 3
	if DevArgs.has("--hazards"):
		Game.mode = Game.Mode.TIME_TRIAL
		for si in list:
			Game.stage_index = si
			await _start_race()
			var tr := race.stage.track
			var hz := ""
			for f: Dictionary in tr.features:
				var fs := float(f.get("s", -1.0))
				var in_j: bool = not tr.joker.is_empty() and fs >= float(tr.joker.s0) - 15.0 and fs <= float(tr.joker.s1) + 15.0
				hz += " %s%s@%.0f%s" % [str(f.get("type")), (":" + str(f.get("kind"))) if f.has("kind") else "", fs, "[IN JOKER]" if in_j else ""]
			print("HAZ %s joker=[%.0f-%.0f] hay_chicanes=%s |%s" % [Catalog.stages()[si]["id"], tr.joker.s0, tr.joker.s1, str(tr.joker_chicane_stations().map(func(x): return roundi(x))), hz])
		get_tree().quit()
		return
	if DevArgs.has("--soak"):
		await _run_soak(list)
		get_tree().quit()
		return
	if DevArgs.has("--rxbump"):
		await _run_rxbump(list)
		return
	if DevArgs.has("--rxcheck"):
		await _run_rxcheck(list)
		get_tree().quit()
		return
	if DevArgs.has("--rxaccel"):
		await _run_rxaccel(list)
		get_tree().quit()
		return
	if DevArgs.has("--rxwall"):
		await _run_rxwall(list)
		get_tree().quit()
		return
	if DevArgs.has("--rxgrind"):
		await _run_rxgrind(list)
		get_tree().quit()
		return
	for si in list:
		for m in ([Game.Mode.TIME_TRIAL] if (si == 35 or DevArgs.has("--ttonly")) else ([Game.Mode.TIME_TRIAL] if Catalog.stages()[si].has("rx") and not DevArgs.has("--grid") else ([Game.Mode.RACE] if Catalog.stages()[si].has("rx") else [Game.Mode.TIME_TRIAL, Game.Mode.RACE]))):
			Game.mode = m
			Game.stage_index = si
			var t0 := Time.get_ticks_msec()
			await _start_race()
			var build_ms := Time.get_ticks_msec() - t0
			if race.drivers.has(race.player):
				race.drivers[race.player].joker_lap = 2
			var tr := race.stage.track
			var res := {}
			race.finished.connect(func(r): res["r"] = r)
			var frames := 0
			var bounce_air := false
			var bounce_gh := 0.0
			var bounce_s := 0.0
			var jokers := {}
			var sec := {}       # lap -> [time at section start, time at section end]
			var prev_s := race.player.s
			var calib_a := -1.0
			var last_us := Time.get_ticks_usec()
			while res.is_empty() and frames < 30 * 1500:
				await get_tree().process_frame
				frames += 1
				if DevArgs.has("--spikes"):
					var now_us := Time.get_ticks_usec()
					if frames > 10 and now_us - last_us > 35000:
						print("SPIKE %.0f ms at t=%.1f s=%.0f lap=%d nodes=%d" % [(now_us - last_us) / 1000.0, race._race_time_for_bench(), race.player.s, race.player.lap, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
					last_us = now_us
				if DevArgs.has("--calib"):
					# Car pace: time to cover 500 m -> 2000 m of the reference stage at full autopilot skill.
					if calib_a < 0.0 and race.player.s >= 500.0:
						calib_a = race._race_time_for_bench()
					elif calib_a >= 0.0 and race.player.s >= 2000.0:
						print("CALIB %s %.2f" % [Catalog.cars()[Game.car_index]["id"], race._race_time_for_bench() - calib_a])
						get_tree().quit()
						return
				if DevArgs.has("--rxbounce"):
					var bp: Car = race.player
					var gh_now: float = race.stage.track.surface_height(bp.pos, bp.s, bp.lat)
					if absf(gh_now - bounce_gh) > 0.10 and frames > 5:
						print("RXJUMP s=%.2f(prev %.2f) lat=%.2f gh=%.2f prev=%.2f idx=%d" % [bp.s, bounce_s, bp.lat, gh_now, bounce_gh, bp.track_i])
					bounce_gh = gh_now
					bounce_s = bp.s
					if bp.airborne != bounce_air:
						if bp.airborne:
							print("RXAIR s=%.0f lat=%.1f lap=%d v=%.1f vy=%.2f" % [bp.s, bp.lat, bp.lap, bp.v_long, bp.vy])
						bounce_air = bp.airborne
				var jt: Dictionary = race.stage.track.joker
				if DevArgs.has("--jokerlog") and not jt.is_empty() and race.player.laps_total > 0:
					var jp: Car = race.player
					var jb := race.stage.track.joker_band(jp.s)
					if not is_nan(jb.x) and jp.lat >= jb.x - 0.5 and jp.lat <= jb.y + 0.5 and jp.s > float(jt.s0) and jp.s < float(jt.s1):
						if not jokers.has("y"):
							jokers["y"] = []
						jokers["y"].append([jp.y, jp.vy, jp.v_long, jp.lat, jp.s, jb.x, jb.y, race.stage.track.surface_height(jp.pos, jp.s, jp.lat)])
				if not jt.is_empty() and race.player.laps_total > 0:
					var a: float = float(jt.s0) - 60.0
					var b: float = minf(float(jt.s1) + 60.0, race.stage.track.length - 4.0)
					var ps: float = race.player.s
					var lp: int = race.player.lap
					if prev_s < a and ps >= a and ps - prev_s < 30.0:
						sec[lp] = [race._race_time_for_bench(), 0.0]
					if prev_s < b and ps >= b and ps - prev_s < 30.0 and sec.has(lp):
						sec[lp][1] = race._race_time_for_bench()
					prev_s = ps
				if frames % 30 == 0 and DevArgs.has("--rxstuck") and race.player.lap >= 1 and absf(race.player.v_long) < 1.5 and race.player.s > 20.0:
					var ps: Car = race.player
					print("RXSTUCK t=%ds lap=%d s=%.0f lat=%.1f v=%.1f y=%.2f airborne=%s on_road=%s steer=%.2f thr=%.2f brk=%.2f walls=%s" % [frames / 30, ps.lap, ps.s, ps.lat, ps.v_long, ps.y, str(ps.airborne), str(ps.on_road), ps.steer, ps.throttle, ps.brake, race.stage.track.barriers_at(ps.s, signf(ps.lat)).map(func(b): return "%s:%.1f" % [b.kind, race.stage.track.barrier_wall(b, ps.s)])])
				if frames % 8 == 0 and DevArgs.has("--rxtrace") and Catalog.stages()[si].has("rx") and race.player.s > _arg_float("--rxlo=", 1250.0) and race.player.s < _arg_float("--rxhi=", 1480.0):
					var pl: Car = race.player
					print("RXPROGRESS t=%ds lap=%d gate=%d s=%.0f lat=%.1f v=%.1f joker=%s on_road=%s steer=%.2f thr=%.2f brk=%.2f gear=%d rpm=%.0f wl=%s wg=%s y=%.2f air=%s slip=%.2f acc=%.2f surf=%.2f grade=%.3f patch=%s h=%.2f tang=%.2f walls=%s hw=%.1f" % [frames / 30, pl.lap, int(race._circuit_progress[pl].gate), pl.s, pl.lat, pl.v_long, pl.joker_taken, pl.on_road, pl.steer, pl.throttle, pl.brake, pl.gear, pl.rpm, pl.wheel_load, pl.wheel_grip, pl.y, pl.airborne, pl.slip, pl.longitudinal_accel, pl.surface, race.stage.track.grade_along(pl.pos, pl.s, pl.lat, pl.fwd()), pl.patch_kind, pl.h, race.stage.track.heading_at(pl.track_i), race.stage.track.barriers_at(pl.s, signf(pl.lat)).map(func(b): return "%s:%.1f" % [b.kind, race.stage.track.barrier_wall(b, pl.s)]), race.stage.track.road_half_width(pl.s)])
			if DevArgs.has("--jokerlog") and jokers.has("y"):
				var ys: Array = jokers["y"]
				var d2 := 0.0
				var maxvy := 0.0
				var n2 := 0
				for q in range(1, ys.size() - 1):
					var dd: float = float(ys[q][0]) - (float(ys[q - 1][0]) + float(ys[q + 1][0])) * 0.5
					d2 += dd * dd
					n2 += 1
					maxvy = maxf(maxvy, absf(float(ys[q][1])))
				var big: Array = ys.filter(func(q): return absf(float(q[1])) > 2.0)
				big.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
				for q in big.slice(0, 8):
					print("JOKERBIG y=%.2f vy=%.2f v=%.1f lat=%.2f s=%.1f band=[%.2f,%.2f] gh=%.2f" % [q[0], q[1], q[2], q[3], q[4], q[5], q[6], q[7]])
				print("JOKERLOG samples=%d y_rms_d2=%.4f max_vy=%.2f" % [ys.size(), sqrt(d2 / maxf(n2, 1)), maxvy])
			if res.is_empty():
				print("BENCH stage=%d mode=%d DID NOT FINISH s=%.0f/%.0f" % [si, m, race.player.s, tr.finish_s])
				continue
			var r: Dictionary = res["r"]
			var rows: Array = r["rows"]
			if DevArgs.has("--gridinfo"):
				print("FIELD ", rows.map(func(x): return "%s:%s=%.1f" % [x["name"], Catalog.cars()[maxi(int(x["car"]), 0)]["id"], float(x["time"])]))
			if race.stage.track.rx:
				var laps_log: Array = race._lap_log[race.player]
				var splits := []
				var last := 0.0
				for t in laps_log:
					splits.append(snappedf(t - last, 0.01))
					last = t
				var sect := []
				for k in sec.keys():
					sect.append(snappedf(float(sec[k][1]) - float(sec[k][0]), 0.01))
				print("RXBENCH %s lap_splits=%s joker_taken=%s joker_target_delta=%.1f section_times=%s" % [Catalog.stages()[si].id, splits, race.player.joker_taken, race.stage.track.rx_info.get("delta", 0.0), sect])
			print("BENCH stage=%d mode=%d len=%.0f corners=%d pieces=%d build=%dms player=%s medals=%s/%s/%s pos=%d/%d slowest=%s" % [si, m, tr.length, tr.corners.size(),
				race.stage.scenery.placements.size(), build_ms, Game.fmt_time(r["player_time"]), Game.fmt_time(r["medals"][0]), Game.fmt_time(r["medals"][1]),
				Game.fmt_time(r["medals"][2]), rows.map(func(x): return x["player"]).find(true) + 1, rows.size(), Game.fmt_time(rows[-1]["time"])])
	get_tree().quit()


## Dev: show the results screen with made-up finishing order (--pos=N sets where "You" finish, --final ends the championship).
func _fake_results(champ_mode: bool) -> void:
	var want := 1
	for a in DevArgs.all():
		if a.begins_with("--pos="):
			want = int(a.substr(6))
	var ents := Game.make_entrants(5)
	var names: Array = ["You"]
	for e in ents:
		if e["name"] != "You":
			names.append(e["name"])
	var rows: Array = []
	var others: Array = names.slice(1)
	var t := 151.3
	for i in 6:
		var is_you := i == want - 1
		var nm: String = "You" if is_you else String(others.pop_front())
		rows.append({"name": nm, "time": t, "car": (i * 3 + 1) % Catalog.cars().size(), "player": is_you})
		t += 1.1 + float(i) * 0.9
	var res := {"rows": rows, "player_time": rows[want - 1]["time"], "medal": 1, "medals": [140.0, 155.0, 170.0], "stage": 0}
	Game.mode = Game.Mode.CHAMPIONSHIP if champ_mode else Game.Mode.RACE
	if champ_mode:
		Game.start_championship(1)
		Game.champ_entrants = ents
		Game.champ_points = {}
		for i in ents.size():
			Game.champ_points[ents[i]["name"]] = (ents.size() - i) * 3
		Game.champ_round = Game.champ_total_rounds() - 1 if DevArgs.has("--final") else 2
		Game.no_save = true
		Game.record_champ_round(rows)
		_champ_results(res)
	else:
		_race_results(res)


func _run_shot() -> void:
	var view: String = _shot.get("view", "race")
	if DevArgs.has("--steppertest"):
		var seen: Array = []
		var row := _choice("Test", ["A", "B", "C"], 0, func(i): seen.append(i))
		menu.add_child(row)
		await get_tree().process_frame
		await get_tree().process_frame
		var btn := row.get_child(1) as Button
		var click := func(x: float):
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.position = Vector2(x, 10)
			btn.gui_input.emit(ev)
		click.call(5.0)       # left end: back (wraps A -> C)
		click.call(btn.size.x - 5.0)   # right end: forward (C -> A)
		click.call(btn.size.x * 0.5)   # middle: forward (A -> B)
		var key := InputEventAction.new()
		key.action = "ui_left"
		key.pressed = true
		btn.gui_input.emit(key)   # B -> A
		print("STEPPER ", seen, " expected [2, 0, 1, 0]")
		get_tree().quit()
		return
	if view == "bench":
		_run_bench()
		return
	if view == "loading" or view == "boot":
		await _loading_stage(Catalog.stages()[int(_shot.get("stage", 0))], view == "boot")
		await get_tree().create_timer(float(_shot.get("time", 0.5))).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot["path"])
		print("SHOT saved ", _shot["path"])
		get_tree().quit()
		return
	if view == "lineup":
		_lineup()
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot["path"])
		get_tree().quit()
		return
	var stage_i: int = _shot.get("stage", 0)
	Game.stage_index = stage_i
	_shot["autopilot"] = true
	if view == "stuck":
		# Dev test: drop the player at a station / lateral offset / heading offset and drive flat out.
		Game.mode = Game.Mode.RACE
		await _start_race()
		var sp: Car = race.player
		for c in race.cars:
			if c != sp:
				c.place_at(5.0, 0.0)
				c.frozen = true
		race.state = Race.State.RACING
		race.drivers.clear()
		sp.frozen = false
		var at_s: float = _shot.get("at", 232.0)
		sp.place_at(at_s, float(_shot.get("lat", -4.77)))
		sp.h += deg_to_rad(_arg_float("--hdg=", 0.0))
		if DevArgs.has("--props"):
			print("STUCK car pos=", sp.pos, " tang=", race.stage.track.tang[sp.track_i])
			var xs: Array = []
			for o in race.stage.scenery.props_near(sp.pos):
				if absf(float(o[1]) - (sp.pos.y + 4.0)) < 2.0 and str(o[5]) == "rx":
					xs.append(float(o[0]))
			xs.sort()
			print("STUCK wall x range ", xs[0] if not xs.is_empty() else 0, " .. ", xs[-1] if not xs.is_empty() else 0, " n=", xs.size(), " road centre x=", race.stage.track.point_at(sp.s).x, " width=", race.stage.track.width)
			for f in race.stage.track.features:
				if absf(float(f.s) - sp.s) < 60.0:
					print("STUCK feature ", f)
		var mode_rev := DevArgs.has("--reverse")
		for k in int(_arg_float("--frames=", 240.0)):
			sp.throttle = 0.0 if mode_rev else 1.0
			sp.brake = 1.0 if mode_rev else 0.0
			sp.steer = _arg_float("--steer=", 0.0)
			await get_tree().process_frame
			if k % 20 == 0:
				print("STUCK k=%d speed=%.1f v_long=%.1f s=%.1f lat=%.2f y=%.2f h=%.2f grounded=%s on_road=%s" % [k, sp.speed(), sp.v_long, sp.s, sp.lat, sp.y, sp.h, str(not sp.airborne), str(sp.on_road)])
		get_tree().quit()
		return
	if view == "crash":
		Game.mode = Game.Mode.RACE
		await _start_race()
		var a: Car = race.cars[0]
		var b: Car = race.cars[1]
		for c in race.cars:
			c.frozen = false
			c.place_at(200.0 + race.cars.find(c) * 40.0, 3.5)
		race.state = Race.State.RACING
		race.drivers.clear()
		a.place_at(300.0, 0.0)
		b.place_at(312.0, 0.6)
		a.vel = a.fwd() * 30.0
		var max_b := 0.0
		var max_a_after := 0.0
		for k in 90:
			a.throttle = 0.0
			await get_tree().process_frame
			max_b = maxf(max_b, b.speed())
			if k > 20:
				max_a_after = maxf(max_a_after, a.speed())
		print("CRASH rear-end: hitter 30.0 -> %.1f, struck car max %.1f, struck car lat %.1f yaw %.2f" % [max_a_after, max_b, b.lat, b.yaw_rate])
		# Into a solid prop at speed.
		var tr := race.stage.track
		var sol: Array = []
		for o in race.stage.scenery.props_near(tr.point_at(600.0)):
			if float(o[2]) > 0.5 and not o[4]:
				sol = o
				break
		if not sol.is_empty():
			var op := Vector2(sol[0], sol[1])
			a.pos = op - Vector2(0, 8)
			a.h = 0.0
			a.vel = Vector2(0, 30)
			var mx := 0.0
			for k in 60:
				await get_tree().process_frame
				if k > 10:
					mx = maxf(mx, a.speed())
			print("CRASH tree at 30 m/s: speed afterwards max %.1f, distance from tree %.1f" % [mx, a.pos.distance_to(op)])
		get_tree().quit()
		return
	if view == "results":
		await _start_race()
		for k in 60:
			await get_tree().process_frame
		_on_race_finished({"rows": [{"name": "You", "time": 35.3, "car": Game.car_index, "player": true}], "player_time": 35.3, "medal": 0,
			"medals": [42.38, 47.91, 54.54], "stage": Game.stage_index})
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot["path"])
		get_tree().quit()
		return
	if view == "race":
		if Game.mode == Game.Mode.CHAMPIONSHIP:
			Game.start_championship(0)
			Game.stage_index = stage_i
		await _start_race()
	else:
		await _start_attract(stage_i)
		match view:
			"title": _title()
			"cars": _car_select()
			"stages": _stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false)))
			"events": _event_type()
			"carousel": _stage_carousel(false, int(_shot.get("stage", 0)))
			"circuits": _stage_carousel(true)
			"jokerintro": _joker_intro(func(): _event_type())
			"series": _series_select()
			"details": _stage_details(int(_shot.get("stage", 0)))
			"settings":
				_settings_tab = int(_arg_float("--tab=", 0.0))
				_settings()
			"changelog": _changelog_view()
			"autotest": _autotest_view(_title, "/storage/emulated/0/Download/PaperRally_log_example.txt")
			"topo": _topo_view()
			"benchmark": _benchmark_ui()
			"champintro":
				Game.mode = Game.Mode.CHAMPIONSHIP
				Game.start_championship(1)
				_champ_intro()
			"raceresults", "champresults": _fake_results(view == "champresults")
			"ttresults":
				var ms := int(_arg_float("--medal=", 0.0))
				_tt_results({"player_time": 35.3, "medal": ms, "medals": [42.38, 47.91, 54.54] if ms == 0 else [30.0, 40.0, 50.0], "stage": int(_shot.get("stage", 0)), "rows": []})
	var t: float = _shot.get("time", 6.0)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	while frames < int(t * 30.0):
		await get_tree().process_frame
		frames += 1
	print("SHOT fps_avg=%.1f frames=%d draws=%d objs=%d" % [frames / t, frames, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
	if race and DevArgs.has("--kinds"):
		var cnt := {}
		for pl in race.stage.scenery.placements:
			cnt[pl["kind"]] = cnt.get(pl["kind"], 0) + 1
		print("SHOT kinds ", cnt)
		var bk := {}
		for bar in race.stage.track.barriers:
			bk[bar["kind"]] = bk.get(bar["kind"], 0) + 1
		print("SHOT barriers ", bk, " player s=", race.player.s)
	if race and race.skids:
		print("SHOT skid marks: %d" % race.skids.multimesh.visible_instance_count)
	if race and race.player:
		print("SHOT player s=%.1f speed=%.1f lat=%.1f pos=%s y=%.1f" % [race.player.s, race.player.speed(), race.player.lat, race.player.pos, race.player.y])
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	if _shot.has("overhead") and race:
		# Debug: look straight down on the player from a height (or from the side with --side).
		var oc := Camera3D.new()
		race.add_child(oc)
		var pp: Vector3 = race.player.global_position
		var hgt: float = _shot["overhead"]
		if _shot.has("overview"):
			var box := race.stage.track.bounds()
			var cen := box.get_center()
			pp = Vector3(cen.x, race.stage.track.elev[0], cen.y)
			hgt = maxf(box.size.x, box.size.y) * 0.62 * float(_shot.get("zoom", 1.0))
		oc.position = pp + Vector3(hgt * float(_shot.get("ox", 0.35)), hgt, hgt * float(_shot.get("oz", 0.35)))
		if DevArgs.has("--aligned") and not _shot.has("overview"):
			# Straight down with the road's sideways direction as screen "up", so a lane lies left to right.
			var ai := race.stage.track.index_at(race.player.s)
			var an: Vector2 = race.stage.track.nrm[ai]
			oc.position = pp + Vector3(0, hgt, 0)
			oc.fov = 60.0
			oc.look_at(pp, Vector3(an.x, 0.0, an.y))
		else:
			oc.look_at(pp)
		oc.current = true
		await get_tree().process_frame
	if DevArgs.has("--party") and race and race.stage.rx_props:
		race.stage.rx_props.celebrate()
		await get_tree().create_timer(2.6).timeout
	if DevArgs.has("--lights") and race and race.stage.rx_props:
		race.stage.rx_props.set_start_lights(4)
		await get_tree().process_frame
	if DevArgs.has("--heli") and race:
		var hc: Helicopter = race.stage.helicopter
		hc._begin(race.player.s + 60.0)
		for k in 20:
			hc.update(0.1, race.player.s)
		var hcam := Camera3D.new()
		hcam.fov = 55
		race.add_child(hcam)
		hcam.global_position = hc.global_position + Vector3(14, 3, 16)
		hcam.look_at(hc.global_position)
		hcam.current = true
		await get_tree().process_frame
	if DevArgs.has("--conetest") and race and race.stage.rx_props:
		var rp: RxProps = race.stage.rx_props
		print("CONETEST cones=", rp.cones.size())
		var cone: Dictionary = rp.cones[0]
		race.player.pos = cone.pos
		race.player.y = float(cone.y)
		race.player.vel = Vector2(0, 12)
		var n0 := rp.knock_cones(race.player)
		await get_tree().create_timer(0.8).timeout
		print("CONETEST hit=", n0, " moved=", (cone.node as Node3D).position.distance_to(Vector3(cone.pos.x, cone.y, cone.pos.y)), " rest=", cone.rest)
	if DevArgs.has("--atboard") and race and not race.stage.debug_board.is_empty():
		var bc: Vector3 = race.stage.debug_board[0]
		var bn: Vector3 = race.stage.debug_board[1]
		var bcam := Camera3D.new()
		bcam.fov = 50
		race.add_child(bcam)
		bcam.global_position = bc + bn * 3.2 + Vector3(0, 0.3, 0)
		bcam.look_at(bc)
		bcam.current = true
		await get_tree().process_frame
	if DevArgs.has("--jokermap") and race:
		var jm := JokerMock.new()
		jm.track = race.stage.track
		jm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var jl := CanvasLayer.new()
		jl.layer = 200
		add_child(jl)
		jl.add_child(jm)
		await get_tree().process_frame
	if DevArgs.has("--atarch") and race and not race.stage.arch_stations.is_empty():
		race.player.place_at(float(race.stage.arch_stations[0]) - 24.0, 0.0)
		race.camera.snap()
		await get_tree().process_frame
	if DevArgs.has("--jokerinfo") and race:
		var jt: Dictionary = race.stage.track.joker
		print("JOKERINFO s0=", jt.s0, " s1=", jt.s1, " len=", race.stage.track.length)
	if DevArgs.has("--atchicane") and race:
		for f in race.stage.track.features:
			if f["type"] == "chicane" and str(f.get("kind", "")) == "tyre":
				print("TCHICANE s=", f["s"])
				race.player.place_at(float(f["s"]) - 22.0, 0.0)
				race.camera.snap()
				break
		await get_tree().process_frame
	if race:
		for ia in DevArgs.all():
			if ia.begins_with("--introat="):
				race._intro_t = float(ia.substr(10)) * Race.INTRO_LEN
				race._intro_camera(0.0)
				await get_tree().process_frame
	if DevArgs.has("--lodstats") and race and race.stage.scenery:
		var cnt := {}
		for pl in race.stage.scenery.placements:
			var kk := "%s|%d" % [pl["kind"], pl["var"]]
			cnt[kk] = int(cnt.get(kk, 0)) + 1
		var total := 0
		for kk in cnt.keys():
			var parts: PackedStringArray = str(kk).split("|")
			var info: Dictionary = race.stage.scenery.lib[parts[0]][int(parts[1])]
			var m: Mesh = info["mesh"]
			var tris := 0
			for sidx in m.get_surface_count():
				var arr := m.surface_get_arrays(sidx)
				tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			total += tris * int(cnt[kk])
			print("LOD ", kk, " count=", cnt[kk], " tris_each=", tris, " total=", tris * int(cnt[kk]))
		print("LOD total_placed_tris=", total)
	if DevArgs.has("--perf") and race:
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		print("PERF draw_calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" objects=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			" prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			" tex_mem_MB=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576,
			" buf_mem_MB=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576)
	if _shot.has("lightat") and race:
		var tr2 := race.stage.track
		race.stage.advance_lighting(lerpf(tr2.start_s, tr2.finish_s, float(_shot["lightat"])))
		race.player.set_headlight_level(race.stage.headlight_level)
		await get_tree().process_frame
		print("LIGHTS level=", race.stage.headlight_level, " n=", race.player._lights.size())
		for lt in race.player._lights:
			print("  ", lt.get_class(), " vis=", lt.visible, " energy=", (lt as Light3D).light_energy, " in_tree=", lt.is_inside_tree(), " broken=", lt.get_meta("broken", false))
	if DevArgs.has("--hero") and race:
		await _hero_setup()
	if _shot.has("skyyaw") and race:
		# Debug: look at the sky from the player's position (yaw 0 = along +Z, degrees).
		var sc := Camera3D.new()
		sc.fov = 75
		race.add_child(sc)
		sc.global_position = race.player.global_position + Vector3(0, 3.0, 0)
		if DevArgs.has("--rainbow") and race.stage:
			race.stage.rainbow_force = 1.0
			var Ls: Vector3 = race.stage.key_light.global_basis.z
			_shot["skyyaw"] = rad_to_deg(atan2(-Ls.x, -Ls.z))
			print("SUN dir ", Ls)
		var yaw := deg_to_rad(float(_shot["skyyaw"]))
		var pit := deg_to_rad(float(_shot.get("skypitch", 20.0)))
		sc.look_at(sc.global_position + Vector3(sin(yaw) * cos(pit), sin(pit), cos(yaw) * cos(pit)))
		sc.current = true
		if _shot.has("skyt") and race.stage:
			race.stage.update(float(_shot["skyt"]), race.player.global_position, 100.0, race.player.s, null)
		await get_tree().process_frame
	if DevArgs.has("--kinds") and race:
		var kc := {}
		for pl in race.stage.scenery.placements:
			kc[pl["kind"]] = int(kc.get(pl["kind"], 0)) + 1
		print("KINDS ", kc)
	if DevArgs.has("--landing") and race:
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if is_instance_valid(race):
				race._shockwave(race.player.global_position + race.player.fwd3() * 0.0, 1.0))
	if DevArgs.has("--scuff") and race:
		var rs2: Vector2 = race.player.right_axis()
		for q in 4:
			race.stage.add_scuff(race.player.pos + rs2 * 2.4 + race.player.fwd() * (q * 1.6 - 2.0), -rs2, 6.0 + q * 3.0, Color("#c8553d"), race.player.y)
	if DevArgs.has("--stones") and race:
		var rs: Vector2 = race.player.right_axis()
		race.stage.knock_stones(race.player.pos + rs * 2.5, -rs, 14.0, race.player.y)
		for q in 80:
			race.stage._stones_step(0.02)
	if DevArgs.has("--tyres") and race and race.stage.rx_props:
		var rr: Vector2 = race.player.right_axis()
		race.stage.rx_props.knock_tyres(race.player.pos + rr * 3.0, -rr, 14.0, race.player.y)
		await get_tree().create_timer(1.2).timeout
		for tt in race.stage.rx_props.tyres:
			print("TYRE pos=", (tt.node as Node3D).global_position, " rest=", tt.rest, " player=", race.player.global_position)
	if DevArgs.has("--fw") and race and race.stage.rx_props:
		var pp3: Vector3 = race.player.global_position
		for q in 3:
			race.stage.rx_props._spawn_firework(pp3 + Vector3(40.0 + q * 6.0, 22.0 + q * 3.0, -14.0 + q * 14.0))
		await get_tree().create_timer(0.5).timeout
	if _shot.has("nohud") and race:
		race.set_overlay_visible(false)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if _shot.has("thumb"):
		var tw: int = _shot["thumb"]
		img.resize(tw, int(tw * 9.0 / 16.0), Image.INTERPOLATE_LANCZOS)
	img.save_png(_shot["path"])
	print("SHOT saved ", _shot["path"])
	if DevArgs.has("--depthpass") and race:
		# Dev: a second capture of the same frame with linear depth, for offline rendering mock-ups.
		Engine.time_scale = 0.0
		post.visible = false
		var dq := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		dq.mesh = qm
		var dm := ShaderMaterial.new()
		dm.shader = load("res://tools/lab/depth_view.gdshader")
		dq.material_override = dm
		dq.extra_cull_margin = 16384.0
		get_viewport().get_camera_3d().add_child(dq)
		dq.position = Vector3(0, 0, -1)
		for _f in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(_shot["path"]).replace(".png", "_depth.png"))
		print("SHOT depth saved")
	get_tree().quit()


## Hero art for the loading screen: the car backlit by the low sun, soft focus, bloom.
func _hero_setup() -> void:
	var car: Car = race.player
	var st: Stage = race.stage
	var sun: Vector3 = st.key_light.global_basis.z
	var flat := Vector3(sun.x, 0.0, sun.z).normalized()
	var yaw_off := deg_to_rad(_arg_float("--heroyaw=", 30.0))
	var face := (-flat).rotated(Vector3.UP, yaw_off)
	car.h = atan2(face.x, face.z) + _arg_float("--carturn=", 0.62)
	car.vel = Vector2.ZERO
	car.frozen = true
	car.sync_now()
	var base := car.global_position
	var cam := Camera3D.new()
	cam.fov = _arg_float("--herofov=", 36.0)
	race.add_child(cam)
	var dist := _arg_float("--herodist=", 8.5)
	cam.global_position = base + face * dist + Vector3(0, _arg_float("--heroh=", 0.85), 0)
	var aim := base + Vector3(0, _arg_float("--heroaim=", 1.55), 0)
	var right := Vector3.UP.cross((aim - cam.global_position).normalized()).normalized()
	cam.look_at(aim + right * _arg_float("--heroshift=", 0.0))
	cam.current = true
	if _arg_float("--herofill=", 0.0) > 0.0:
		# Soft light from the camera side so the car's shadowed flank (the sun is behind it) reads instead of going black.
		var fill := DirectionalLight3D.new()
		fill.light_energy = _arg_float("--herofill=", 0.0)
		fill.light_color = Color(1.0, 0.86, 0.72)
		fill.shadow_enabled = false
		fill.light_cull_mask = 1
		race.add_child(fill)
		fill.look_at_from_position(cam.global_position + Vector3(0, 3, 0), aim)
	race.set_overlay_visible(false)
	if DevArgs.has("--heroanchors"):
		# Where the car's lamps and wheels land in the picture (for HeroFx's pixel-space layout): the 1920x1080 frame.
		await get_tree().process_frame
		var vs := Vector2(get_viewport().get_visible_rect().size)
		var k := Vector2(1920, 1080) / vs
		for i in car._wheels.size():
			var wp: Vector3 = (car._wheels[i] as Node3D).global_position
			print("ANCHOR wheel", i, " ", cam.unproject_position(wp) * k)
		for sx in [-1.0, 1.0]:
			var lp: Vector3 = car.to_global(Vector3(sx * absf(car.lamp_pos.x), car.lamp_pos.y, car.lamp_pos.z))
			print("ANCHOR lamp ", sx, " ", cam.unproject_position(lp) * k)
	var m := post.material as ShaderMaterial
	_apply_post()
	m.set_shader_parameter("taps", 24)
	m.set_shader_parameter("focus_y", _arg_float("--herofocus=", 0.62))
	m.set_shader_parameter("band", 0.16)
	m.set_shader_parameter("ramp", 0.30)
	m.set_shader_parameter("max_blur_px", 26.0 * float(DisplayServer.window_get_size().y) / 1080.0)
	m.set_shader_parameter("near_gain", 1.4)
	_hero_art = true
	m.set_shader_parameter("bloom_peak", 0.0)
	m.set_shader_parameter("bloom_rings", 3)
	m.set_shader_parameter("bloom_n", 10)
	m.set_shader_parameter("bloom", _arg_float("--herobloom=", 0.5))
	m.set_shader_parameter("bloom_px", 22.0 * float(DisplayServer.window_get_size().y) / 1080.0)
	m.set_shader_parameter("bloom_cut", _arg_float("--herocut=", 0.85))
	m.set_shader_parameter("vignette", 0.35)
	if DevArgs.has("--herotitle"):
		var title := Label.new()
		title.text = "Paper Rally"
		title.add_theme_font_override("font", PaperTheme.font())
		title.add_theme_font_size_override("font_size", 120)
		title.add_theme_color_override("font_color", Color("#fff3dc"))
		title.add_theme_color_override("font_shadow_color", Color(0.18, 0.06, 0.1, 0.65))
		title.add_theme_constant_override("shadow_offset_x", 5)
		title.add_theme_constant_override("shadow_offset_y", 7)
		title.add_theme_color_override("font_outline_color", Color(0.18, 0.06, 0.1, 0.85))
		title.add_theme_constant_override("outline_size", 10)
		title.position = Vector2(110, 130)
		var top := CanvasLayer.new()
		top.layer = 100
		add_child(top)
		top.add_child(title)
	await get_tree().create_timer(0.6).timeout


func _arg_str(prefix: String) -> String:
	for a in DevArgs.all():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _arg_float(prefix: String, fallback: float) -> float:
	for a in DevArgs.all():
		if a.begins_with(prefix):
			return float(a.substr(prefix.length()))
	return fallback


## Geometry audit: where the road surface sits against the landscape, across the road and Joker lane.
## Hidden lumps: places where the driving surface rises or dips against its own surroundings within a few metres.
func _run_rxbump(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	var only := ""
	for a in DevArgs.all():
		if a.begins_with("--rxs="):
			only = a.substr(6)
	for si in list:
		if not Catalog.stages()[si].has("rx"):
			continue
		Game.stage_index = si
		await _start_race()
		var tr := race.stage.track
		var found: Array = []
		for lat: float in [-4.0, 0.0, 4.0]:
			var s := 6.0
			while s < tr.length - 6.0:
				if not tr.on_stacked_span(s) and tr.on_road_at(s, lat, 0.0):
					var i := tr.index_at(s)
					var h0 := _surf(tr, s, lat)
					var ha := _surf(tr, s - 3.0, lat)
					var hb := _surf(tr, s + 3.0, lat)
					var bump := h0 - (ha + hb) * 0.5
					if absf(bump) > 0.07:
						found.append([absf(bump), s, lat, bump])
				s += 1.0
		found.sort_custom(func(a, b): return a[0] > b[0])
		var shown := 0
		var last_s := -99.0
		var line := ""
		for f in found:
			if absf(float(f[1]) - last_s) < 6.0:
				continue
			last_s = float(f[1])
			line += " [s=%.0f lat=%.0f bump=%+.2f]" % [f[1], f[2], f[3]]
			shown += 1
			if shown >= 8:
				break
		print("RXBUMP ", Catalog.stages()[si]["name"], " n=", found.size(), line)
		if not tr.joker.is_empty():
			var jf: Array = []
			var js := float(tr.joker.s0)
			var sumsq := 0.0
			var cnt := 0
			while js < float(tr.joker.s1):
				var band := tr.joker_band(js)
				if not is_nan(band.x):
					var jl := (band.x + band.y) * 0.5
					var j0 := _surf(tr, js, jl)
					var jb := j0 - (_surf(tr, js - 3.0, jl) + _surf(tr, js + 3.0, jl)) * 0.5
					sumsq += jb * jb
					cnt += 1
					if absf(jb) > 0.05:
						jf.append([absf(jb), js, jl, jb])
				js += 1.0
			jf.sort_custom(func(a, b): return a[0] > b[0])
			var jl_line := ""
			for k in mini(8, jf.size()):
				jl_line += " [s=%.0f lat=%.1f bump=%+.2f]" % [jf[k][1], jf[k][2], jf[k][3]]
			if DevArgs.has("--jokerprof"):
				var prof := ""
				var ps2 := 368.0
				while ps2 < 392.0:
					var bnd := tr.joker_band(ps2)
					var plat := (bnd.x + bnd.y) * 0.5 if not is_nan(bnd.x) else 0.0
					prof += " %.1f:%.3f" % [ps2, _surf(tr, ps2, plat)]
					ps2 += 1.0
				print("JOKERPROF ", prof)
				var bprof := ""
				var bq := 376.0
				while bq < 379.0:
					bprof += " %.1f:%.4f/%.3f" % [bq, tr.bank_at(bq), tr.road_h(bq)]
					bq += 0.25
				print("JOKERBANK ", bprof)
				print("JOKERFEAT ", str(tr.features.filter(func(f): return absf(float(f.get("s", -999.0)) - 377.0) < 40.0)), " stations=", str(tr.joker_chicane_stations()), " jk=", str([tr.joker.s0, tr.joker.s1]))
			print("JOKERBUMP ", Catalog.stages()[si]["name"], " rms=%.3f n=%d" % [sqrt(sumsq / maxf(cnt, 1)), jf.size()], jl_line)
		if DevArgs.has("--rxprof"):
			var s0 := _arg_float("--rxlo=", 140.0)
			if s0 > tr.length - 20.0:
				var seam := ""
				var q := tr.length - 6.0
				while q < tr.length + 6.0:
					seam += " %.2f:%.3f" % [q, _surf(tr, q, 0.0)]
					q += 0.5
				print("RXSEAM L=", tr.length, " n=", tr.pts.size(), " step=", tr._sample_step, seam)
			var line2 := ""
			var s3 := s0
			var plat := _arg_float("--rxlat=", -4.4)
			while s3 < s0 + 12.0:
				line2 += " %.2f:%.3f" % [s3, _surf(tr, s3, plat)]
				s3 += 0.25
			print("RXPROF lat=-4.4 s:surf/terrain", line2)
			var line3 := ""
			for lt in range(-9, 10):
				line3 += " %d:%.2f" % [lt, _surf(tr, s0 + 10.0, float(lt))]
			print("RXPROF across at s=", s0 + 10.0, line3, " half_w=", tr.road_half_width(s0 + 10.0))
		if DevArgs.has("--rxfine"):
			for lat: float in [-3.0, 0.6, 3.0]:
				var sharp := ""
				var s2 := 4.0
				var last2 := -99.0
				while s2 < tr.length - 4.0:
					if not tr.on_stacked_span(s2) and tr.on_road_at(s2, lat, 0.0):
						var d2 := _surf(tr, s2 + 0.5, lat) - 2.0 * _surf(tr, s2, lat) + _surf(tr, s2 - 0.5, lat)
						if absf(d2) > 0.03 and absf(s2 - last2) > 1.5:
							sharp += " [s=%.1f d2=%+.2f]" % [s2, d2]
							last2 = s2
					s2 += 0.5
				print("RXFINE lat=", lat, sharp)
	get_tree().quit()


func _surf(tr: Track, s: float, lat: float) -> float:
	var i := tr.index_at(fposmod(s, tr.length))
	var p: Vector2 = tr.pts[i] + tr.nrm[i] * lat
	return tr.surface_height(p, fposmod(s, tr.length), lat)


func _run_rxcheck(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		if not Catalog.stages()[si].has("rx"):
			continue
		Game.stage_index = si
		await _start_race()
		var tr := race.stage.track
		var buried := 0
		var perched := 0
		var worst_b := 0.0
		var worst_p := 0.0
		var wb := ""
		var wp := ""
		var total := 0
		var s := 0.0
		while s < tr.length:
			if not tr.on_stacked_span(s):
				var i := tr.index_at(s)
				var ext := tr.road_extent(s)
				var lat := -ext
				while lat <= ext:
					if tr.on_road_at(s, lat, 0.0):
						var p: Vector2 = tr.pts[i] + tr.nrm[i] * lat
						var ry := tr.surface_height(p, s, lat)
						var ty := tr.terrain.height(p)
						total += 1
						if ty > ry + 0.05:
							buried += 1
							if ty - ry > worst_b:
								worst_b = ty - ry
								wb = "s=%.0f lat=%.1f" % [s, lat]
						elif ry - ty > 0.6:
							perched += 1
							if ry - ty > worst_p:
								worst_p = ry - ty
								wp = "s=%.0f lat=%.1f" % [s, lat]
					lat += 2.0
			s += 4.0
		for a in DevArgs.all():
			if a.begins_with("--rxs="):
				var ss := float(a.substr(6))
				var ii := tr.index_at(ss)
				var line := "RXPROBE %s s=%.0f road_h=%.2f ext=%.1f stacked=%s |" % [Catalog.stages()[si].id, ss, tr.road_h(ss), tr.road_extent(ss), tr.on_stacked_span(ss)]
				for off in [0.0, 6.0, 10.0, 14.0, 20.0, 30.0, 45.0]:
					var q: Vector2 = tr.pts[ii] + tr.nrm[ii] * (tr.road_extent(ss) + off)
					line += " +%.0f:%.1f" % [off, tr.terrain.height(q)]
				print(line)
		if DevArgs.has("--rxnodes"):
			var stack: Array = [race.stage]
			while not stack.is_empty():
				var nd: Node = stack.pop_back()
				for ch in nd.get_children():
					stack.append(ch)
				if nd is MeshInstance3D and nd.mesh:
					var bb: AABB = nd.global_transform * nd.mesh.get_aabb()
					if bb.size.y > 12.0 or maxf(bb.size.x, bb.size.z) > 60.0:
						print("RXNODE %s %s size=(%.0f,%.0f,%.0f) pos=(%.0f,%.0f,%.0f)" % [Catalog.stages()[si].id, nd.get_path(), bb.size.x, bb.size.y, bb.size.z, bb.position.x, bb.position.y, bb.position.z])
		var on_road := 0
		var first_bad := ""
		var kinds := {}
		for key in race.stage.scenery.obstacles.keys():
			for o in race.stage.scenery.obstacles[key]:
				var q := Vector2(float(o[0]), float(o[1]))
				var bi := 0
				var bd := 1e18
				for pi in range(0, tr.pts.size(), 2):
					var dd := q.distance_squared_to(tr.pts[pi])
					if dd < bd:
						bd = dd
						bi = pi
				var lt: float = (q - tr.pts[bi]).dot(tr.nrm[bi])
				var st: float = tr.dist[bi]
				var ex := tr.road_half_width(st)
				var bnd := tr.joker_band(st)
				if not is_nan(bnd.x):
					if lt > 0.0 and bnd.y > 0.0:
						ex = maxf(ex, bnd.y)
					elif lt < 0.0 and bnd.x < 0.0:
						ex = maxf(ex, -bnd.x)
				if float(o[2]) > 0.0 and absf(lt) - ex < absf(float(o[2])) and not tr.on_stacked_span(st):
					on_road += 1
					var kk := str(o[5]) if o.size() > 5 else "?"
					kinds[kk] = int(kinds.get(kk, 0)) + 1
					if first_bad == "":
						first_bad = "%s@s=%.0f lat=%.1f ext=%.1f r=%.1f" % [kk, st, lt, ex, float(o[2])]
		var drive := {}
		var drive_n := 0
		var drive_first := ""
		for key in race.stage.scenery.obstacles.keys():
			for o in race.stage.scenery.obstacles[key]:
				var q2 := Vector2(float(o[0]), float(o[1]))
				var bi2 := 0
				var bd2 := 1e18
				for pi in range(0, tr.pts.size(), 2):
					var dd2 := q2.distance_squared_to(tr.pts[pi])
					if dd2 < bd2:
						bd2 = dd2
						bi2 = pi
				var lt2: float = (q2 - tr.pts[bi2]).dot(tr.nrm[bi2])
				var st2: float = tr.dist[bi2]
				if absf(lt2) < tr.road_half_width(st2) - 0.3 and not tr.on_stacked_span(st2):
					var k2 := str(o[5]) if o.size() > 5 else "?"
					drive[k2] = int(drive.get(k2, 0)) + 1
					drive_n += 1
					if drive_first == "":
						drive_first = "%s@s=%.0f lat=%.1f r=%.1f" % [k2, st2, lt2, float(o[2])]
		print("RXDRIVE %s on_driving_surface=%d first=%s kinds=%s" % [Catalog.stages()[si].id, drive_n, drive_first, str(drive)])
		print("RXOBJ %s solid_on_road=%d %s kinds=%s" % [Catalog.stages()[si].id, on_road, first_bad, str(kinds)])
		var nlast := tr.pts.size() - 1
		for pl in race.stage.scenery.placements:
			var ps: float = float(pl.s)
			if minf(absf(ps), absf(ps - tr.length)) < 14.0:
				print("RXNEAR %s kind=%s s=%.1f pos=(%.1f,%.1f)" % [Catalog.stages()[si].id, str(pl.kind), ps, pl.pos.x, pl.pos.y])
		var probe := Vector3(tr.pts[0].x, tr.elev[0] + 0.6, tr.pts[0].y)
		var stack2: Array = [race.stage]
		while not stack2.is_empty():
			var n2: Node = stack2.pop_back()
			for ch in n2.get_children():
				stack2.append(ch)
			if n2 is MeshInstance3D and n2.mesh:
				var bb2: AABB = n2.global_transform * n2.mesh.get_aabb()
				if bb2.grow(0.3).has_point(probe) and bb2.size.y > 0.4:
					print("RXHIT %s %s size=(%.1f,%.1f,%.1f) pos=(%.1f,%.1f,%.1f)" % [Catalog.stages()[si].id, n2.get_path(), bb2.size.x, bb2.size.y, bb2.size.z, bb2.position.x, bb2.position.y, bb2.position.z])
		for bar in tr.barriers:
			var kk := float(bar["s0"])
			while kk < float(bar["s1"]):
				var k2 := minf(kk + 3.0, float(bar["s1"]))
				var q0: Vector2 = tr.pts[tr.index_at(kk)] + tr.nrm[tr.index_at(kk)] * float(bar["side"]) * tr.barrier_wall(bar, kk)
				var q1: Vector2 = tr.pts[tr.index_at(k2)] + tr.nrm[tr.index_at(k2)] * float(bar["side"]) * tr.barrier_wall(bar, k2)
				if q0.distance_to(q1) > 6.0:
					print("RXWALL %s bar kind=%s ref=%s side=%.0f s0=%.1f s1=%.1f seg at k=%.1f..%.1f len=%.1f wall0=%.1f wall1=%.1f idx=%d,%d" % [Catalog.stages()[si].id, bar["kind"], bar.get("ref", ""), float(bar["side"]), float(bar["s0"]), float(bar["s1"]), kk, k2, q0.distance_to(q1), tr.barrier_wall(bar, kk), tr.barrier_wall(bar, k2), tr.index_at(kk), tr.index_at(k2)])
				kk = k2
		var cl := ""
		for cn in tr.corners:
			cl += " [%.0f-%.0f sev%d %s]" % [float(cn.s0), float(cn.s1), int(cn.sev), "L" if float(cn.dir) < 0.0 else "R"]
		if not tr.joker.is_empty():
			var folds := 0
			var worst_f := 0.0
			var where_f := 0.0
			var jside: float = float(tr.joker.side)
			for ji in range(int(tr.joker.i0), int(tr.joker.i1) + 1):
				var band_f := tr.joker_band(tr.dist[ji])
				if is_nan(band_f.x):
					continue
				var far_edge := maxf(absf(band_f.x), absf(band_f.y))
				var ti: float = tr.tang[ji].x * tr.tang[mini(ji + 1, tr.pts.size() - 1)].y - tr.tang[ji].y * tr.tang[mini(ji + 1, tr.pts.size() - 1)].x
				var kk := absf(float(tr.curv[ji]))
				if ti * jside > 0.0 and kk * far_edge > 0.8:
					folds += 1
					if kk * far_edge > worst_f:
						worst_f = kk * far_edge
						where_f = tr.dist[ji]
			print("RXFOLD %s lane %.0f-%.0f (%.0f m) fold_samples=%d worst=%.2f at s=%.0f" % [Catalog.stages()[si].id, float(tr.joker.s0), float(tr.joker.s1), float(tr.joker.s1) - float(tr.joker.s0), folds, worst_f, where_f])
		if not tr.joker.is_empty() and DevArgs.has("--rxband"):
			for sb in range(int(float(tr.joker.s0)) - 10, int(float(tr.joker.s1)) + 10, 8):
				var bd := tr.joker_band(float(sb))
				print("RXBAND %s s=%d hw=%.1f band=(%.1f,%.1f) on_road(lat=-8.2)=%s" % [Catalog.stages()[si].id, sb, tr.road_half_width(float(sb)), bd.x, bd.y, str(tr.on_road_at(float(sb), -8.2 * float(tr.joker.side) * -1.0))])
		var steps := ""
		for sti in range(0, tr.pts.size() - 1):
			var dh := tr.road_h_i(sti + 1) - tr.road_h_i(sti)
			if absf(dh) > 0.3:
				steps += " s=%.0f:%+.2f" % [tr.dist[sti], dh]
		print("RXSTEP %s steps>0.3m/sample:%s" % [Catalog.stages()[si].id, steps])
		for a in DevArgs.all():
			if a.begins_with("--rxnear="):
				var sn := float(a.substr(9))
				var pn: Vector2 = tr.pts[tr.index_at(sn)]
				var out := ""
				for oi in range(0, tr.pts.size(), 3):
					if absf(tr.dist[oi] - sn) > 70.0 and tr.pts[oi].distance_to(pn) < 26.0:
						out += " s=%.0f d=%.1f h=%.1f" % [tr.dist[oi], tr.pts[oi].distance_to(pn), tr.road_h_i(oi)]
				print("RXNEAR2 %s s=%.0f h=%.1f width=%.1f others:%s" % [Catalog.stages()[si].id, sn, tr.road_h(sn), tr.road_half_width(sn) * 2.0, out])
		for a in DevArgs.all():
			if a.begins_with("--rxlat="):
				var sl := float(a.substr(8))
				var il := tr.index_at(sl)
				var line := "RXLAT %s s=%.0f road_h=%.2f hw=%.1f |" % [Catalog.stages()[si].id, sl, tr.road_h(sl), tr.road_half_width(sl)]
				for latv in range(-12, 13, 2):
					var q: Vector2 = tr.pts[il] + tr.nrm[il] * float(latv)
					line += " %d:%.1f(%.1f)" % [latv, tr.terrain.height(q), tr.surface_height(q, sl, float(latv))]
				print(line)
		if DevArgs.has("--rxgaps"):
			for g in tr.joker_gaps():
				var jb := tr.joker_band(float(g.s))
				print("RXGAP %s s=%.0f gap_lat=%.1f band=(%.1f,%.1f)" % [Catalog.stages()[si].id, float(g.s), float(g.lat), jb.x, jb.y])
		print("RXCORNERS %s len=%.0f joker=%s corners=%s" % [Catalog.stages()[si].id, tr.length, str([float(tr.joker.get("s0", 0.0)), float(tr.joker.get("s1", 0.0))]), cl])
		var gl := ""
		var sg := 0.0
		while sg < tr.length:
			gl += " %.0f:%.1f" % [sg, 100.0 * (tr.road_h(sg + 8.0) - tr.road_h(sg - 8.0)) / 16.0]
			sg += 40.0
		print("RXGRADE %s grade%% every 40m:%s" % [Catalog.stages()[si].id, gl])
		print("RXSEAMN %s nrm0=%s nrmN=%s tang0=%s tangN=%s n=%d" % [Catalog.stages()[si].id, str(tr.nrm[0]), str(tr.nrm[nlast]), str(tr.tang[0]), str(tr.tang[nlast]), tr.pts.size()])
		print("RXSEAMGAP %s gap=%.2f start_s=%.1f finish_s=%.1f len=%.1f" % [Catalog.stages()[si].id, tr.pts[nlast].distance_to(tr.pts[0]), tr.start_s, tr.finish_s, tr.length])
		print("RXSEAM %s elev[0]=%.2f elev[last]=%.2f road_h(0)=%.2f road_h(L-1)=%.2f road_h(L-10)=%.2f road_h(10)=%.2f heights0=%.2f heightsN=%.2f bank0=%.3f bankN=%.3f" % [Catalog.stages()[si].id, tr.elev[0], tr.elev[nlast], tr.road_h(0.0), tr.road_h(tr.length - 1.0), tr.road_h(tr.length - 10.0), tr.road_h(10.0), tr.heights[0], tr.heights[nlast], tr.bank_slope(0), tr.bank_slope(nlast)])
		print("RXCROSS %s %s" % [Catalog.stages()[si].id, str(tr.stacked_crossing)])
		print("RXCHECK %s samples=%d buried=%d worst=%.2f@%s perched=%d worst=%.2f@%s" % [Catalog.stages()[si].id, total, buried, worst_b, wb, perched, worst_p, wp])


## Wall test: hold full throttle with the nose angled into the wall and watch speed, then try to drive away.
func _run_rxgrind(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		Game.stage_index = si
		await _start_race()
		var tr := race.stage.track
		var c: Car = race.player
		race.drivers.erase(c)
		while race.state != Race.State.RACING:
			await get_tree().process_frame
		for case_i in 3:
			var s0 := 40.0
			var side := 1.0 if case_i != 1 else -1.0
			c.place_at(s0, side * (tr.road_half_width(s0) - 1.2) if case_i < 2 else 0.0)
			var i := tr.index_at(s0)
			var tang := tr.tang[i]
			c.h = atan2(tang.x, tang.y) + (side * -0.07 if case_i < 2 else 0.0)   # nose slightly toward the wall (case 2: control, no wall)
			c.vel = tang * 20.0
			c.throttle = 1.0
			c.steer = 0.0
			var t := 0.0
			var line := "RXGRIND %s case=%d side=%.0f speed:" % [Catalog.stages()[si].id, case_i, side]
			for f in 480:
				await get_tree().physics_frame
				t += 1.0 / 60.0
				if f % 60 == 59:
					line += " %.1f" % c.vel.length()
				if case_i == 2 and f % 30 == 0 and f < 210:
					print("  GRIND f=%d v=%.1f vl=%.1f lat=%.2f dh=%.3f yaw=%.2f slip=%.2f thr=%.1f grounded=%s" % [f, c.vel.length(), c.v_long, c.lat, wrapf(c.h - atan2(tang.x, tang.y), -PI, PI), c.yaw_rate, c.slip, c.throttle, str(not c.airborne)])
			# Now stop dead against the wall and try to drive off.
			c.place_at(s0 + 40.0, side * tr.road_half_width(s0 + 40.0))
			c.vel = Vector2.ZERO
			c.throttle = 1.0
			c.steer = 0.0
			c.h = atan2(tang.x, tang.y) + side * -0.6
			var start := c.s
			for f in 360:
				await get_tree().physics_frame
			line += " | pinned restart: moved %.1f m, speed %.1f" % [c.s - start, c.vel.length()]
			print(line)


## Standing start, full throttle, straight: time to 50 / 80 / 100 km/h, and speed after 5 s (laps of wet grip included).
func _run_rxaccel(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		Game.stage_index = si
		await _start_race()
		var tr := race.stage.track
		var c: Car = race.player
		race.drivers.erase(c)
		while race.state != Race.State.RACING:
			await get_tree().process_frame
		var s0 := float(_arg_float("--rxaccel_s=", 20.0))
		c.place_at(s0, 0.0)
		c.throttle = 1.0
		c.steer = 0.0
		var t0 := race._race_time_for_bench()
		var t := 0.0
		var marks := {13.9: -1.0, 22.2: -1.0, 27.8: -1.0}
		var line := "RXACCEL %s patch=%s:" % [Catalog.stages()[si].id, c.patch_kind]
		for f in 2400:
			await get_tree().physics_frame
			t = race._race_time_for_bench() - t0
			var v := c.vel.length()
			for m in marks.keys():
				if marks[m] < 0.0 and v >= m:
					marks[m] = t
			if t >= 5.0 and not line.contains("v@5s"):
				line += " v@5s=%.1f s=%.0f lat=%.1f" % [v, c.s, c.lat]
		line += " t50=%.1f t80=%.1f t100=%.1f" % [marks[13.9], marks[22.2], marks[27.8]]
		print(line)


## Drive into every wall from the inside at speed, around the whole circuit, and report any car that ends up beyond it.
func _run_rxwall(list: Array) -> void:
	Game.mode = Game.Mode.TIME_TRIAL
	for si in list:
		Game.stage_index = si
		await _start_race()
		var tr := race.stage.track
		var c: Car = race.player
		race.drivers.erase(c)
		while race.state != Race.State.RACING:
			await get_tree().process_frame
		var tested := 0
		var passed := 0
		var s0 := _arg_float("--rxwall_s=", 30.0)
		var one_only := false
		for a in DevArgs.all():
			if a.begins_with("--rxwall_s=") and not DevArgs.has("--rxwall_range"):
				one_only = true
		var s_end := _arg_float("--rxwall_end=", tr.length - 30.0)
		while s0 < s_end:
			for side in [-1.0, 1.0]:
				var bars := tr.barriers_at(s0, side)
				if bars.is_empty():
					continue
				var wall := 0.0
				for bar in bars:
					wall = maxf(wall, tr.barrier_wall(bar, s0))
				# Start inside the road on that side, aimed at the wall at 45 degrees.
				var start_lat: float = float(side) * maxf(tr.road_half_width(s0) - 2.0, 1.0)
				c.place_at(s0, start_lat)
				var i := tr.index_at(s0)
				var tang := tr.tang[i]
				var nrm := tr.nrm[i]
				var dir: Vector2 = (tang + nrm * float(side)).normalized()
				c.h = atan2(dir.x, dir.y)
				c.vel = dir * 14.0
				c.throttle = 1.0
				c.steer = 0.0
				var worst := 0.0
				for f in 150:
					await get_tree().physics_frame
					if one_only and f % 5 == 0:
						print("  WTRACE side=%.0f f=%d s=%.0f lat=%.2f v=%.1f y=%.2f air=%s wall=%s" % [side, f, c.s, c.lat, c.vel.length(), c.y, str(c.airborne), str(tr.barriers_at(c.s, signf(c.lat)).map(func(b): return "%s/%s:%.1f" % [b.kind, b.get("ref", ""), tr.barrier_wall(b, c.s)]))])
					var bars2 := tr.barriers_at(c.s, signf(c.lat))
					var w2 := 0.0
					for bar in bars2:
						w2 = maxf(w2, tr.barrier_wall(bar, c.s))
					if w2 > 0.0 and absf(c.lat) > w2 + 0.4 and signf(c.lat) == side:
						worst = maxf(worst, absf(c.lat) - w2)
				# Where it came to rest: is the body overlapping the wall?
				var bars3 := tr.barriers_at(c.s, signf(c.lat))
				var wmax := 0.0
				for bar in bars3:
					if str(bar.kind) != "island":
						wmax = maxf(wmax, tr.barrier_wall(bar, c.s))
				var nn := tr.nrm[c.track_i] * signf(c.lat)
				var ext_end := c.half_wid * absf(c.right_axis().dot(nn)) + c.half_len * absf(c.fwd().dot(nn))
				var overlap := absf(c.lat) + ext_end - wmax
				if wmax > 0.0 and overlap > 0.3 and absf(c.lat) < wmax + 1.0:
					print("RXWALLEND %s s=%.0f side=%.0f overlap=%.2f lat=%.2f wall=%.2f speed=%.1f" % [Catalog.stages()[si].id, s0, side, overlap, c.lat, wmax, c.vel.length()])
				tested += 1
				if worst > 0.0:
					passed += 1
					print("RXWALLPASS %s s=%.0f side=%.0f wall=%.1f beyond=%.1f barriers=%s" % [Catalog.stages()[si].id, s0, side, wall, worst, str(bars.map(func(b): return "%s/%s" % [b.kind, b.get("ref", "")]))])
			if one_only:
				break
			s0 += 25.0
		print("RXWALLSUM %s tested=%d passed_through=%d" % [Catalog.stages()[si].id, tested, passed])
