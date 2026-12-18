extends Node
## Player settings: graphics presets plus individual options, controls, audio and haptics.
## Saved to user://settings.cfg. Emits `changed(key)` when anything changes.

signal changed(key: String)

const PATH := "user://settings.cfg"

const AUDIO_KEYS := ["master_vol", "sfx_vol", "engine_vol", "pop_vol", "pop_set", "engine_set", "sound_set", "engine_depth", "engine_bark", "engine_pitch", "lift_flutter", "music_vol", "road_vol", "popup_vol", "haptics", "haptic_strength", "phone_vibration"]
const GRAPHICS_EXTRA := ["fps", "show_fps", "season", "supersample", "speed_fx", "glass_fx", "visual_damage", "backlit", "motes", "light_halos", "drone_screen", "popups", "cockpit_fov"]
var _defaults := {}
const GRAPHICS_KEYS := ["render_scale", "shadows", "tilt_shift", "density", "draw_distance", "msaa", "particles", "paper_detail", "relief", "glow", "depth_fx", "car_gloss", "film_look", "ink_lines", "edge_sheen"]

const PRESETS := {
	"low": {"shadows": 0, "tilt_shift": 0, "density": 0.45, "draw_distance": 80.0, "msaa": 0, "particles": 0.4, "paper_detail": false, "relief": false, "glow": false, "depth_fx": 0, "car_gloss": 0.0, "film_look": false, "ink_lines": false, "edge_sheen": false},
	"medium": {"shadows": 1, "tilt_shift": 1, "density": 0.7, "draw_distance": 110.0, "msaa": 1, "particles": 0.7, "paper_detail": true, "relief": false, "glow": false, "depth_fx": 0, "car_gloss": 0.0, "film_look": false, "ink_lines": false, "edge_sheen": false},
	"high": {"shadows": 2, "tilt_shift": 2, "density": 1.0, "draw_distance": 150.0, "msaa": 2, "particles": 1.0, "paper_detail": true, "relief": false, "glow": false, "depth_fx": 0, "car_gloss": 0.0, "film_look": true, "ink_lines": false, "edge_sheen": false},
	# Ultra: everything High has plus the depth effects (contact shading and haze), surface relief (roof tiles, brick, gravel, ploughed fields, rock beds, car tread and weave) and glow around bright lights.
	"ultra": {"shadows": 2, "tilt_shift": 2, "density": 1.0, "draw_distance": 150.0, "msaa": 2, "particles": 1.0, "paper_detail": true, "relief": true, "glow": true, "depth_fx": 2, "car_gloss": 1.0, "film_look": true, "ink_lines": true, "edge_sheen": true},
}

var data := {
	"preset": "medium",
	"android_shadows": 0, "android_casters": 0, "android_lean": 0, "android_nowind": 0, "patch_debug": 0,   # Android shadow test options (must be listed here or they are not loaded)
	"render_scale": 1.0, "shadows": 1, "tilt_shift": 1, "density": 0.7, "draw_distance": 110.0, "msaa": 1,
	"particles": 0.7, "paper_detail": true,
	"car_real_lights": true, "car_shadows": true,   # test toggles: the car's own lights and shadow
	"dbg_shadow_proxy": true,   # test toggle: trees and bushes cast shadows from a simplified copy
	"dbg_pools": true,         # test toggle: soft contact pools under props
	"lamps_road_only": false,   # preview switch: street and stadium lamps light only the road and ground
	"eye_shadow_short": true,  # preview switch: sun shadows reach 35 m in cockpit, bonnet and low views
	"interior_simple": true,   # preview switch: small interior parts cast no sun shadows
	"unlock_prompt_seen": false,   # the one-time "unlock the full game" offer has been shown
	"scene_lights": true,      # test toggle: lamps, windows and floodlights in the scenery
	"popups": true,            # pop-up / unfolding scenery animation (test toggle)
	"fps": 60, "show_fps": false, "debug_hud": false, "speed_fx": true, "season": 0, "benchmarked": false, "joker_intro_seen": false, "light_halos": true, "drone_screen": true,
	"ai_difficulty": 1, "opponents": 5, "same_class": true, "time_moves": false, "weather_turns": false, "glass_fx": true, "visual_damage": true, "snow_depth": true, "relief": false, "glow": false, "depth_fx": 0, "car_gloss": 0.0, "film_look": false, "ink_lines": false, "edge_sheen": false, "dirt_depth": true, "backlit": true, "motes": true, "camera": 0, "units": 0,
	"progressive_trigger": false, "controller_trigger_mode": 0, "cockpit_fov": 70.0, "mirror": 1, "mirror_view": 1,
	"auto_brake": 0, "track_assist": false, "hud_minimap": true, "hud_progress": true,
	"touch_mode": 0, "tilt_sens": 1.0, "tilt_invert": false, "touch_controls": 0,
	"haptics": true, "haptic_strength": 1.0, "phone_vibration": true,
	"master_vol": 0.8, "sfx_vol": 0.8, "engine_vol": 0.7, "pop_vol": 0.8, "pop_set": 0, "engine_set": 0, "sound_set": 1, "engine_depth": 0.8, "engine_bark": 0.5, "engine_pitch": 1.0, "lift_flutter": 0.5, "music_vol": 0.5, "road_vol": 1.0, "popup_vol": 0.0, "preset_rev": 4, "base_preset": "medium", "supersample": 1.0,
	"codriver_on": true, "codriver_voice": "ellis", "codriver_detail": 0, "codriver_timing": 2, "codriver_volume": 0.5, "crossing_audio": true,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_defaults = data.duplicate(true)
	_setup_buses()
	_setup_input()
	load_settings()
	_shadow_test_guard()
	data["camera"] = clampi(int(data["camera"]), 0, 5)
	data["sound_set"] = 1   # the original synthesised set has been retired
	if not FileAccess.file_exists(PATH) and OS.has_feature("mobile"):
		# New installs start on Medium (the Adreno 840 benchmark holds 60+ fps there in every scene).
		apply_preset("medium")
	apply()


## Real-time shadows crash the shader compiler of the Adreno 840 test phone, so Android draws none until the cause is found.
const ANDROID_SHADOWS_OFF := false


## Android shadow test: 0 = off, 1 = on but road/ground/patch shaders do not receive them, 2 = everything receives.
## Test level "None": shadows count as on, but no light casts any (isolates whether the shadow passes crash the phone).
func no_shadow_lights() -> bool:
	return OS.has_feature("android") and android_shadow_level() > 0 and int(data.get("android_casters", 0)) == 3


## Crash-loop guard for the Android shadow test: a flag file is written at launch and removed after 12 s of running. If it is
## still there at the next launch the last run crashed, so the shadow test is switched off again.
func _shadow_test_guard() -> void:
	if not OS.has_feature("android"):
		return
	var flag := "user://shadow_test_pending"
	if FileAccess.file_exists(flag):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(flag))
		data["android_shadows"] = 0
		data["android_casters"] = 0
		save_settings()
		return
	if android_shadow_level() > 0:
		var f := FileAccess.open(flag, FileAccess.WRITE)
		if f != null:
			f.store_string("1")
			f.close()
		get_tree().create_timer(12.0).timeout.connect(func(): DirAccess.remove_absolute(ProjectSettings.globalize_path(flag)))


## A crash never delivers these, so the flag only survives a real crash.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if OS.has_feature("android") and FileAccess.file_exists("user://shadow_test_pending"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://shadow_test_pending"))


func android_shadow_level() -> int:
	var v = data.get("android_shadows", 0)
	if v is bool:
		return 2 if v else 0
	return int(v)


## Puts the given settings back to their shipped defaults (the Default buttons in Settings).
func reset_keys(keys: Array, graphics := false) -> void:
	for k: String in keys:
		if _defaults.has(k):
			data[k] = _defaults[k]
	if graphics:
		apply_preset("medium")
	save_settings()
	apply()
	for k: String in keys:
		changed.emit(k)


## Mini map: 0 off, 1 full circuit, 2 close (zoomed on the player). Older saves stored on/off as a bool.
func minimap_mode() -> int:
	var v: Variant = data.get("hud_minimap", 1)
	if v is bool:
		return 1 if v else 0
	return clampi(int(v), 0, 2)


func g(key: String) -> Variant:
	if key == "shadows" and ANDROID_SHADOWS_OFF and OS.has_feature("android") and android_shadow_level() == 0:
		return 0
	return data.get(key)


func set_value(key: String, value: Variant) -> void:
	data[key] = value
	if key in GRAPHICS_KEYS:
		data["preset"] = _matching_preset()
		if data["preset"] != "custom":
			data["base_preset"] = data["preset"]
	save_settings()
	apply()
	changed.emit(key)


## Visual-effects tier from the quality preset: 0 low, 1 medium, 2 high. Heavy extras check this.
var fresh_install := false


func fx_level() -> int:
	# A tweaked ("custom") setup keeps the effects tier of the preset it started from, so changing one option on Ultra
	# does not switch every High/Ultra-only effect off.
	var p := str(data.get("preset", "medium"))
	if p == "custom":
		p = str(data.get("base_preset", "medium"))
	return {"low": 0, "medium": 1, "high": 2, "ultra": 2}.get(p, 1)


func apply_preset(name: String) -> void:
	if not PRESETS.has(name):
		return
	for k in PRESETS[name].keys():
		data[k] = PRESETS[name][k]
	data["preset"] = name
	data["base_preset"] = name
	save_settings()
	apply()
	changed.emit("preset")


func _matching_preset() -> String:
	for name in PRESETS.keys():
		var ok := true
		for k in PRESETS[name].keys():
			if not is_equal_approx(float(PRESETS[name][k]), float(data[k])):
				ok = false
				break
		if ok:
			return name
	return "custom"


func apply() -> void:
	var vp := get_viewport()
	if vp:
		# A test's own scale wins, then the player's Resolution scale, then PC supersampling. If a run below 100%
		# ends in a crash, GameLog puts the player's scale back to 100% on the next launch.
		var rs := clampf(float(data["render_scale"]), MIN_RENDER_SCALE, 1.0)
		vp.scaling_3d_scale = scale_override if scale_override < 1.0 else (rs if rs < 1.0 else supersample_factor())
		var m: int = int(data["msaa"])
		# Use a single depth sample for the mobile depth effects to avoid
		# the reported stale silhouettes during multisampled depth resolves.
		if OS.has_feature("android") and (int(data["depth_fx"]) > 0 or bool(data["ink_lines"])):
			m = 0
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(m, 0, 2)]
	Engine.max_fps = int(data["fps"])
	var sh: int = int(data["shadows"])
	RenderingServer.directional_shadow_atlas_set_size(1024 if sh <= 1 else 2048, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_LOW if sh <= 1 else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	_set_bus("Master", float(data["master_vol"]))
	_set_bus("Music", float(data.get("music_vol", 0.5)))
	_set_bus("SFX", float(data["sfx_vol"]))
	_set_bus("Engine", float(data["engine_vol"]))


func _set_bus(name: String, lin: float) -> void:
	var i := AudioServer.get_bus_index(name)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(lin, 0.0001)))
		AudioServer.set_bus_mute(i, lin <= 0.001)


func _setup_buses() -> void:
	for name in ["SFX", "Engine", "Voice", "Music"]:
		if AudioServer.get_bus_index(name) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, name)
			AudioServer.set_bus_send(i, "Master")
	# Test engine banks (audio/trial) play through their own bus so depth and level can be tuned live: it feeds the Engine bus.
	if AudioServer.get_bus_index("EngineTest") == -1:
		AudioServer.add_bus()
		var ti := AudioServer.bus_count - 1
		AudioServer.set_bus_name(ti, "EngineTest")
		AudioServer.set_bus_send(ti, "Engine")
		AudioServer.add_bus_effect(ti, AudioEffectLowShelfFilter.new())
		var bark := AudioEffectDistortion.new()   # throttle "bark": harder drive under load adds midrange harmonics
		bark.mode = AudioEffectDistortion.MODE_ATAN
		bark.keep_hf_hz = 4000.0
		bark.drive = 0.0
		AudioServer.add_bus_effect(ti, bark)
		AudioServer.add_bus_effect(ti, AudioEffectLowPassFilter.new())
		AudioServer.set_bus_volume_db(ti, -13.4)   # these banks are far louder than the originals at the same slider
	# Pace notes: +3 dB make-up gain into a limiter, so calls stay loud over the engine without ever
	# clipping, whatever the volume slider or the clip's own level.
	var voice_bus := AudioServer.get_bus_index("Voice")
	if voice_bus >= 0 and AudioServer.get_bus_effect_count(voice_bus) == 0:
		var voice_limiter := AudioEffectHardLimiter.new()
		voice_limiter.pre_gain_db = 3.0
		voice_limiter.ceiling_db = -1.0
		voice_limiter.release = 0.12
		AudioServer.add_bus_effect(voice_bus, voice_limiter)
	# Safety net on the final mix: engine, tyres, weather and voice summing past full scale used to
	# clip and sound garbled.
	if AudioServer.get_bus_effect_count(0) == 0:
		var master_limiter := AudioEffectHardLimiter.new()
		master_limiter.ceiling_db = -0.5
		master_limiter.release = 0.1
		AudioServer.add_bus_effect(0, master_limiter)


## While an automatic test runs it changes graphics settings for its scenarios; none of that may reach the settings file, or
## a test that is closed half way would leave the player on Low or Custom for good.
var hold_saves := false
## Only the automatic resolution test sets this below 1.0; everything else renders at 100%.
var scale_override := 1.0
const MIN_RENDER_SCALE := 0.5


## True on a PC-class graphics card (a PC, or an Android emulator running on one). Phone GPUs are left alone: changing the render size
## made the game go black on the test phone, so supersampling is only offered where it cannot do that.
func desktop_class_gpu() -> bool:
	var n := RenderingServer.get_video_adapter_name().to_lower()
	if n == "":
		return false
	for phone in ["adreno", "mali", "powervr", "immortalis", "xclipse", "videocore", "tegra"]:
		if n.contains(phone):
			return false
	for pc in ["nvidia", "geforce", "radeon", "amd", "intel", "apple", "rtx", "arc"]:
		if n.contains(pc):
			return true
	return false


## Render at more than the window's pixel size and scale it down (a sharper, smoother picture). 1.0 = off; only on PC-class GPUs.
func supersample_factor() -> float:
	var f := clampf(float(data.get("supersample", 1.0)), 1.0, 2.0)
	return f if (f > 1.0 and desktop_class_gpu()) else 1.0


func save_settings() -> void:
	if hold_saves:
		return
	var cf := ConfigFile.new()
	for k in data.keys():
		cf.set_value("settings", k, data[k])
	cf.save(PATH)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		fresh_install = true
		return
	if cf.has_section_key("settings", "benchmarked") == false:
		data["benchmarked"] = true   # existing players keep their chosen preset
	var saved_rev := int(cf.get_value("settings", "preset_rev", 0))
	var saved_preset := str(cf.get_value("settings", "preset", "custom"))
	for k in data.keys():
		if cf.has_section_key("settings", k):
			data[k] = cf.get_value("settings", k)
	if saved_rev < 4:
		# A preset gained settings (Ultra now has all the depth effects and ink outlines on): players on a plain preset move
		# to its new values; anyone on Custom keeps their own choices.
		if PRESETS.has(saved_preset):
			for k in PRESETS[saved_preset].keys():
				data[k] = PRESETS[saved_preset][k]
		data["preset_rev"] = 4
	if not cf.has_section_key("settings", "mirror_view") and int(data["mirror"]) == 0:
		data["mirror_view"] = 0   # the old single option had its own Off: it is now the Off of the new setting
		data["mirror"] = 1
	data["mirror"] = clampi(int(data["mirror"]), 1, 3)
	data["mirror_view"] = clampi(int(data["mirror_view"]), 0, 2)
	data["render_scale"] = clampf(float(data["render_scale"]), MIN_RENDER_SCALE, 1.0)
	data["preset"] = _matching_preset()
	if data["preset"] != "custom":
		data["base_preset"] = data["preset"]
	elif not cf.has_section_key("settings", "base_preset"):
		data["base_preset"] = "high" if int(data["shadows"]) >= 2 else ("medium" if int(data["shadows"]) == 1 else "low")


# --- Input map (keyboard + Bluetooth / USB-C game controllers) ---------------------------------------

func _setup_input() -> void:
	_action("accelerate", 0.1)
	_key("accelerate", KEY_W); _key("accelerate", KEY_UP)

	_action("brake", 0.1)
	_key("brake", KEY_S); _key("brake", KEY_DOWN)

	_action("steer_left", 0.12)
	_key("steer_left", KEY_A); _key("steer_left", KEY_LEFT)
	_joy_axis("steer_left", JOY_AXIS_LEFT_X, -1.0); _joy_btn("steer_left", JOY_BUTTON_DPAD_LEFT)

	_action("steer_right", 0.12)
	_key("steer_right", KEY_D); _key("steer_right", KEY_RIGHT)
	_joy_axis("steer_right", JOY_AXIS_LEFT_X, 1.0); _joy_btn("steer_right", JOY_BUTTON_DPAD_RIGHT)

	_action("handbrake", 0.3)
	_key("handbrake", KEY_SPACE); _joy_btn("handbrake", JOY_BUTTON_B); _joy_btn("handbrake", JOY_BUTTON_RIGHT_SHOULDER)

	_action("reset_car", 0.5)
	_key("reset_car", KEY_R); _joy_btn("reset_car", JOY_BUTTON_Y)

	_action("pause", 0.5)
	_key("pause", KEY_ESCAPE); _key("pause", KEY_P); _joy_btn("pause", JOY_BUTTON_START)

	_action("camera", 0.5)
	_key("camera", KEY_C); _joy_btn("camera", JOY_BUTTON_BACK); _joy_btn("camera", JOY_BUTTON_LEFT_SHOULDER)

	# Bind the standard Android gamepad layout for every device ID, including hot-plugged pads.
	for action in ["ui_accept", "ui_cancel", "ui_left", "ui_right", "ui_up", "ui_down"]:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				InputMap.action_erase_event(action, event)
	_joy_btn("ui_accept", JOY_BUTTON_A)
	_joy_btn("ui_cancel", JOY_BUTTON_B)
	# D-pad and stick directions come from the PadNav autoload (debounced, with repeat), not from raw bindings.

	# Menus: shoulder buttons page through tabs.
	_action("ui_tab_prev", 0.5)
	_key("ui_tab_prev", KEY_Q); _joy_btn("ui_tab_prev", JOY_BUTTON_LEFT_SHOULDER)
	_action("ui_tab_next", 0.5)
	_key("ui_tab_next", KEY_E); _joy_btn("ui_tab_next", JOY_BUTTON_RIGHT_SHOULDER)


func _action(name: String, deadzone: float) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name, deadzone)


func _key(action: String, code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	InputMap.action_add_event(action, e)


func _joy_btn(action: String, btn: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = btn
	e.device = -1
	InputMap.action_add_event(action, e)


func _joy_axis(action: String, axis: JoyAxis, sign_v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = sign_v
	e.device = -1
	InputMap.action_add_event(action, e)
