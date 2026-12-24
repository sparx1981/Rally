class_name App
extends Node
## App shell: start-up, the live diorama behind the menus, starting and clearing races, the title, pause and purchase
## cards, and the post-process lens. The other pages live in scripts/menu/.

const BURN_SHADER := preload("res://shaders/burn_overlay.gdshader")
const POST_SHADER := preload("res://shaders/post.gdshader")

## The menu pages and tools, one file each.
var menu_parts := MenuParts.new(self)
var events := EventPages.new(self)
var settings_pages := SettingsPages.new(self)
var results_pages := ResultsPages.new(self)
var bench := BenchmarkPages.new(self)
var dev_shots := DevShots.new(self)
var dev_rx := DevRallycross.new(self)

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
		bench._autotest_boot()
		if not bench._at_running and not bench._at_cli and not AutoTest.load_state().get("active", false):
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
				var bolt: LightningBolt = race.stage.weather_parts._spawn_bolt(0.12)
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
	race.finished.connect(results_pages._on_race_finished)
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
		await ShaderWarmup.run(race.camera, race.player)   # compile the rarely used effect shaders now, behind the loading screen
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
	m.set_shader_parameter("car_sharpen", 0.6 if ts > 0 else 0.0)
	_keep_car_sharp = ts > 0 and not bonnet and not depth_focus and race != null and not race.attract
	m.set_shader_parameter("car_window", Vector4.ZERO)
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
	_rest_stage(false)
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
		settings_pages._settings()
	elif event.is_action_pressed("ui_tab_prev") and menu.has_meta("tabs"):
		_settings_tab = wrapi(_settings_tab - 1, 0, _tab_count())
		settings_pages._settings()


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
		var bb := menu_parts._button("Back", back)
		bar.add_child(bb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	return {"top": top, "content": content, "bar": bar}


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
			settings_pages._settings()]]
	if not OS.has_feature("web"):
		items.append(["Quit", _quit_prompt])
	var ribbon := PaperBox.make(PaperCraft.RED, PaperCraft.RED_DARK, {"radius": 6.0, "fold": 16.0, "flap": Color("#f08a74"), "shadow": 0.5, "light": 0.8})
	var plain := PaperTheme.card(PaperTheme.CREAM, PaperTheme.EDGE, 3, 1)
	for it: Array in items:
		var tb := menu_parts._button(String(it[0]), it[1], 340)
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
	menu_parts._focus_first(v)


func _quit_prompt() -> void:
	_clear_menu()
	_back = _title
	var v := _center_box()
	v.add_child(PaperTheme.tag("Quit Paper Rally?", 36))
	v.add_child(menu_parts._button("Keep playing", _title, 300))
	v.add_child(menu_parts._button("Quit", _quit_game, 300))
	menu_parts._focus_first(v)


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
		events._champ_continue()
		return
	Game.mode = m
	_car_select()


## The "Unlock the full game" card. `back` returns to the screen the player came from; `reason` says what they ran into.
## What is free and what is locked is listed in scripts/autoload/unlock.gd. The price and the purchase come from Google Play.
func _unlock_card(back: Callable, reason := "") -> void:
	_clear_menu()
	_back = back
	var v := _center_box()
	Unlock.forget_answer()
	v.add_child(PaperTheme.tag("Unlock the full game", 40))
	if reason != "":
		v.add_child(menu_parts._note(reason))
	v.add_child(menu_parts._note("All 38 cars  ·  every location in all four lengths, forward and reverse\nRallycross circuits  ·  Championship\nOne purchase. No ads, no subscription."))
	var msg := menu_parts._note("")
	msg.visible = false
	var say := func(t: String):
		msg.text = t
		msg.visible = t != ""
	var buy := menu_parts._button("Unlock full game", func(): say.call(Unlock.purchase()), 420)
	v.add_child(buy)
	v.add_child(msg)
	v.add_child(menu_parts._button("Restore purchase", func(): say.call(Unlock.restore()), 420))
	if _debug_unlocked and Unlock.test_switch_allowed():
		v.add_child(menu_parts._button("Test unlock (debug menu only)", func(): Unlock.set_full(true, "debug"), 420))
	v.add_child(menu_parts._button("Not now", back, 420))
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
	menu_parts._focus_first(v)


# --- car select ----------------------------------------------------------------------------------

func _car_select() -> void:
	_clear_menu()
	_back = _title
	_rest_stage(true)
	var page := CarPage.new()
	page.note = Game.mode_name()
	page.left.connect(_title)
	page.locked_picked.connect(func(): _unlock_card(_car_select, "This car is part of the full game."))
	page.picked.connect(func():
		Game.save()
		if Game.mode == Game.Mode.CHAMPIONSHIP:
			events._series_select()
		else:
			events._event_type())
	menu.add_child(page)
	menu_parts._focus_rows(page.focus_rows(), page.first_focus())


## Pages with a full picture of their own cover the live stage behind the menus: it need not be drawn or driven meanwhile.
func _rest_stage(on: bool) -> void:
	if race != null and race.attract:
		race.visible = not on
		race.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


var governor: PerfGovernor
var _blur := 0.0
var _keep_car_sharp := false   # the lens blur is on and the view shows the player's car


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
	if _keep_car_sharp and race != null and not get_tree().paused:
		pm.set_shader_parameter("car_window", CarFocus.window(race.camera, race.player, get_viewport().get_visible_rect().size))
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
	v.add_child(menu_parts._button("Resume", _resume, 340))
	v.add_child(menu_parts._button("Restart stage", _start_race, 340))
	v.add_child(menu_parts._button("Photo mode", _photo_mode, 340))
	if race and not race.attract:
		v.add_child(menu_parts._button("Stage map", func(): settings_pages._topo_view(_pause_menu), 340))
	if _debug_unlocked:
		v.add_child(menu_parts._button("Debug log", func(): settings_pages._log_view(_pause_menu), 340))
	v.add_child(menu_parts._button("Settings", func():
		_settings_return = _pause_menu
		settings_pages._settings(), 340))
	v.add_child(menu_parts._button("Quit to menu", func():
		_paused = false
		get_tree().paused = false
		await _start_attract(Game.stage_index)
		_title(), 340))
	menu_parts._focus_first(v)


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
			StageRoadside.ARCH_STYLE = int(a.substr(12))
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


## The probes in tools/ extend this script and replace this function with their own run.
func _run_shot() -> void:
	await dev_shots._run_shot()
