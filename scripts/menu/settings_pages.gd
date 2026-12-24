class_name SettingsPages
extends RefCounted
## The settings page and the plain text pages beside it: what's new, the stage map and the debug log.

const PAD_WAYS := [0, 2, 3]   # the settings in the order they are offered: whatever answers, by report, off (see PadMotor)

var app: App


func _init(for_app: App) -> void:
	app = for_app


## The topographic map of the current stage.
func _topo_view(back: Callable = Callable()) -> void:
	var pg := app._page("Stage map", back if back.is_valid() else app._title, true)
	var tm := TopoMap.new()
	tm.custom_minimum_size = Vector2(900, 420)
	tm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	(pg["content"] as VBoxContainer).add_child(row)
	row.add_child(app.menu_parts._button("Zoom to car / whole stage", func():
		tm.zoomed = not tm.zoomed
		tm.queue_redraw(), 420))
	(pg["content"] as VBoxContainer).add_child(tm)
	await app.get_tree().process_frame
	tm.setup(app.race.stage.track)
	if app.race.player:
		tm.set_player(app.race.player.pos)


## What's new: the changelog as a scrolling page of short entries.
func _changelog_view() -> void:
	var pg := app._page("What's new", app._title, true)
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
			list.add_child(app.menu_parts._note(str(ln)))


## The level log: shows the newest lines and copies the whole thing to the clipboard to paste into a bug report.
func _log_view(back: Callable) -> void:
	var pg := app._page("Debug log", back, true)
	var content: VBoxContainer = pg["content"]
	var status := "This level: %d lines recorded." % GameLog.line_count() if GameLog.active else "No level is running. The log of the last level you played is shown."
	content.add_child(app.menu_parts._note(status + " The log restarts each time a level loads. It is saved every couple of seconds, so it survives a crash."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	content.add_child(row)
	var export_btn := app.menu_parts._button("Export full log to a text file", func(): pass, 520)
	var export_note := app.menu_parts._note("")
	export_btn.pressed.connect(func():
		var path := GameLog.export_to_file()
		export_note.text = ("Saved to: " + path + "\nOpen the Files app > Downloads to find it, then send it to me.") if path != "" else "Could not write the file. Use the copy button instead."
		export_btn.text = "Exported")
	content.add_child(export_btn)
	content.add_child(export_note)
	var copy_btn := app.menu_parts._button("Copy a short version (last 45 lines)", func(): pass, 520)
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
	var pg := app._page("Settings", func(): app._settings_return.call(), true, preload("res://ui/previews/pinewood.png"))
	var margins := (pg.top as Control).get_parent().get_parent() as MarginContainer
	var inset := maxi(36, roundi((app.menu.size.x - 1180.0) * 0.5))
	margins.add_theme_constant_override("margin_left", inset)
	margins.add_theme_constant_override("margin_right", inset)
	app.menu.set_meta("tabs", true)
	var top: HBoxContainer = pg["top"]
	var tab_btns: Array = []
	app._settings_tab = mini(app._settings_tab, app._tab_count() - 1)
	for i in app._tab_count():
		var idx := i
		var b := app.menu_parts._button(App.SETTINGS_TABS[i], func():
			app._settings_tab = idx
			_settings())
		(b as PaperButton).active = i == app._settings_tab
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
	match app._settings_tab:
		0:
			var pr := HBoxContainer.new()
			pr.add_theme_constant_override("separation", 12)
			var cur: String = Settings.g("preset")
			var preset_lbl := app.menu_parts._label("Quality preset (%s)" % cur.capitalize(), 420)
			pr.add_child(preset_lbl)
			var chip_row := HBoxContainer.new()
			chip_row.add_theme_constant_override("separation", 6)
			chip_row.custom_minimum_size.x = 640   # starts in the same column as every other control below
			pr.add_child(chip_row)
			for p in ["low", "medium", "high", "ultra"]:
				var pn: String = p
				var b := app.menu_parts._button(p.capitalize(), func():
					Settings.apply_preset(pn)
					_settings(), 0)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.clip_text = true
				b.add_theme_font_size_override("font_size", 17)
				(b as PaperButton).primary = p == cur
				chip_row.add_child(b)
			# "Custom" lights up by itself when the options below no longer match a preset; tapping it changes nothing.
			var cb := app.menu_parts._button("Custom", func(): pass, 0)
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
			list.add_child(app.menu_parts._choice("Pop-up scenery animation", ["Off (static, batched)", "On (unfolds as you drive)"], 1 if Settings.g("popups") else 0,
				func(i): Settings.set_value("popups", i == 1)))
			if Settings.desktop_class_gpu():
				list.add_child(app.menu_parts._choice("Supersampling (PC graphics card)", ["Off", "1.25x", "1.5x", "2x"], [1.0, 1.25, 1.5, 2.0].find(float(Settings.g("supersample"))) if [1.0, 1.25, 1.5, 2.0].has(float(Settings.g("supersample"))) else 0,
					func(i): Settings.set_value("supersample", [1.0, 1.25, 1.5, 2.0][i])))
			list.add_child(app.menu_parts._slider("Resolution scale", Settings.MIN_RENDER_SCALE, 1.0, 0.05, float(Settings.g("render_scale")), func(v): Settings.set_value("render_scale", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._note("Lower draws the 3D scene at fewer pixels: faster on slow phones and tablets, slightly softer. Menus and text stay sharp."))
			list.add_child(app.menu_parts._choice("Shadows", ["Off", "Low", "High"], int(Settings.g("shadows")), func(i): Settings.set_value("shadows", i)))
			list.add_child(app.menu_parts._choice("Tilt-shift lens blur", ["Off", "Low", "High"], int(Settings.g("tilt_shift")), func(i): Settings.set_value("tilt_shift", i)))
			list.add_child(app.menu_parts._choice("Anti-aliasing (MSAA)", ["Off", "2x", "4x"], int(Settings.g("msaa")), func(i): Settings.set_value("msaa", i)))
			list.add_child(app.menu_parts._slider("Scenery density", 0.3, 1.0, 0.05, float(Settings.g("density")), func(v): Settings.set_value("density", v), "%d%%", 100.0))
			_next_race_note(list)
			list.add_child(app.menu_parts._slider("Draw distance", 60.0, 160.0, 10.0, float(Settings.g("draw_distance")), func(v): Settings.set_value("draw_distance", v), "%d m", 1.0))
			list.add_child(app.menu_parts._slider("Weather particles", 0.2, 1.0, 0.1, float(Settings.g("particles")), func(v): Settings.set_value("particles", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._choice("Paper fibre & grain detail", ["Off", "On"], 1 if Settings.g("paper_detail") else 0, func(i): Settings.set_value("paper_detail", i == 1)))
			var fps_vals := [30, 60, 90, 120, 0]
			list.add_child(app.menu_parts._choice("Frame rate", ["30 fps", "60 fps", "90 fps", "120 fps", "Match display"], maxi(0, fps_vals.find(int(Settings.g("fps")))), func(i): Settings.set_value("fps", fps_vals[i])))
			list.add_child(app.menu_parts._choice("Surface relief", ["Off", "On"], 1 if Settings.g("relief") else 0, func(i): Settings.set_value("relief", i == 1)))
			list.add_child(app.menu_parts._choice("Glow around bright lights", ["Off", "On"], 1 if Settings.g("glow") else 0, func(i): Settings.set_value("glow", i == 1)))
			list.add_child(app.menu_parts._choice("Depth effects", ["Off", "Shading + haze", "Shading, haze + focus"], int(Settings.g("depth_fx")), func(i): Settings.set_value("depth_fx", i)))
			list.add_child(app.menu_parts._choice("Ink outlines & layer shadows", ["Off", "On"], 1 if Settings.g("ink_lines") else 0, func(i): Settings.set_value("ink_lines", i == 1)))
			list.add_child(app.menu_parts._choice("Paper edge sheen", ["Off", "On"], 1 if Settings.g("edge_sheen") else 0, func(i): Settings.set_value("edge_sheen", i == 1)))
			list.add_child(app.menu_parts._choice("Film colour look", ["Off", "On"], 1 if Settings.g("film_look") else 0, func(i): Settings.set_value("film_look", i == 1)))
			list.add_child(app.menu_parts._choice("Car paint gloss (clear coat)", ["Off", "Subtle", "Full"], 0 if float(Settings.g("car_gloss")) < 0.2 else (1 if float(Settings.g("car_gloss")) < 0.75 else 2), func(i): Settings.set_value("car_gloss", [0.0, 0.5, 1.0][i])))
			list.add_child(app.menu_parts._choice("Season (foliage)", ["Stage default", "Green summer", "Autumn", "Winter (snow)", "Spring (blossom)"], int(Settings.g("season")), func(i): Settings.set_value("season", i)))
			_next_race_note(list)
			list.add_child(app.menu_parts._slider("Cockpit field of view", 58, 90, 1, float(Settings.g("cockpit_fov")), func(v): Settings.set_value("cockpit_fov", v), "%d°", 1.0))
			list.add_child(app.menu_parts._choice("Speed effects (wider view, shake)", ["Off", "On"], 1 if Settings.g("speed_fx") else 0, func(i): Settings.set_value("speed_fx", i == 1)))
			list.add_child(app.menu_parts._choice("Visual car damage (bodywork)", ["Off", "On"], 1 if Settings.g("visual_damage") else 0, func(i): Settings.set_value("visual_damage", i == 1)))
			list.add_child(app.menu_parts._choice("Windscreen rain & dust", ["Off", "On"], 1 if Settings.g("glass_fx") else 0, func(i): Settings.set_value("glass_fx", i == 1)))
			list.add_child(app.menu_parts._choice("Windscreen drops", ["Painted (fast)", "Bend the view (slow)"], 1 if Settings.g("glass_bend") else 0, func(i): Settings.set_value("glass_bend", i == 1)))
			_next_race_note(list)
			list.add_child(app.menu_parts._choice("Backlit paper", ["Off", "On"], 1 if Settings.g("backlit") else 0, func(i): Settings.set_value("backlit", i == 1)))
			list.add_child(app.menu_parts._choice("Drifting dust and pollen", ["Off", "On"], 1 if Settings.g("motes") else 0, func(i): Settings.set_value("motes", i == 1)))
			_next_race_note(list)
			list.add_child(app.menu_parts._choice("Light glow (night)", ["Off", "On"], 1 if Settings.g("light_halos") else 0, func(i): Settings.set_value("light_halos", i == 1)))
			list.add_child(app.menu_parts._choice("Drone camera on video screens", ["Off", "On"], 1 if Settings.g("drone_screen") else 0, func(i): Settings.set_value("drone_screen", i == 1)))
			list.add_child(app.menu_parts._aligned_button("Default (reset graphics)", func():
				Settings.reset_keys(Settings.GRAPHICS_KEYS + Settings.GRAPHICS_EXTRA, true)
				_settings()))
		1:
			list.add_child(app.menu_parts._choice("On-screen controls", ["Auto (hide with controller)", "Always show", "Off"], int(Settings.g("touch_controls")), func(i): Settings.set_value("touch_controls", i)))
			var tilt_row := app.menu_parts._slider("Tilt sensitivity", 0.5, 2.0, 0.1, float(Settings.g("tilt_sens")), func(v): Settings.set_value("tilt_sens", v), "%.1fx", 1.0)
			var invert_row := app.menu_parts._choice("Invert tilt", ["Off", "On"], 1 if Settings.g("tilt_invert") else 0, func(i): Settings.set_value("tilt_invert", i == 1))
			tilt_row.visible = int(Settings.g("touch_mode")) == 1
			invert_row.visible = tilt_row.visible
			list.add_child(app.menu_parts._choice("Steering", ["Buttons", "Tilt the phone"], int(Settings.g("touch_mode")), func(i):
				Settings.set_value("touch_mode", i)
				tilt_row.visible = i == 1
				invert_row.visible = i == 1))
			list.add_child(tilt_row)
			list.add_child(invert_row)
			list.add_child(app.menu_parts._choice("Camera view", ChaseCamera.VIEWS.map(func(v): return v["name"]), int(Settings.g("camera")), func(i): Settings.set_value("camera", i)))
			list.add_child(app.menu_parts._choice("Accelerator trigger", ["Match touch", "Progressive"], int(Settings.g("progressive_trigger")), func(i): Settings.set_value("progressive_trigger", i == 1)))
			list.add_child(app.menu_parts._choice("Controller triggers", ["Auto", "Zero rest", "Half rest", "Brake with X only"], int(Settings.g("controller_trigger_mode")), func(i):
				Settings.set_value("controller_trigger_mode", i)))
			var pedal_test := PedalReadout.new()
			pedal_test.add_theme_font_size_override("font_size", 18)
			pedal_test.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(pedal_test)
			list.add_child(app.menu_parts._choice("Speed units", ["km/h", "mph"], int(Settings.g("units")), func(i): Settings.set_value("units", i)))
			var pads := Input.get_connected_joypads()
			var pad_txt := "No controller connected." if pads.is_empty() else "Connected: " + ", ".join(pads.map(func(d): return Input.get_joy_name(d)))
			list.add_child(app.menu_parts._note(pad_txt + "  Menus: D-pad or left stick to move, A to select, B to go back. Driving: RT/A accelerate, LT/X brake, B/RB handbrake, Y reset, Start pause, Back/LB or the camera icon cycles camera views."))
			list.add_child(app.menu_parts._note("Keyboard: W/S or arrows, Space handbrake, R reset, C camera, Esc pause."))
		2:
			list.add_child(app.menu_parts._section("Driving aids"))
			list.add_child(app.menu_parts._choice("Auto braking", ["None", "Helpful", "Full"], int(Settings.g("auto_brake")), func(i): Settings.set_value("auto_brake", i)))
			list.add_child(app.menu_parts._note("Helpful brakes lightly when you are carrying far too much speed into a corner. You still need to brake early and pick your line. Full brakes for every corner for you."))
			list.add_child(app.menu_parts._choice("Track assist", ["Off", "On"], 1 if Settings.g("track_assist") else 0, func(i): Settings.set_value("track_assist", i == 1)))
			list.add_child(app.menu_parts._note("Posts and a strip on the road show how your speed suits each corner ahead: red means slow down more, yellow means about right, green means you will easily make it."))
			list.add_child(app.menu_parts._section("Co-driver"))
			if ResourceLoader.exists(Race.CO_DRIVER_SCRIPT):
				var voice_script := load(Race.CO_DRIVER_SCRIPT)
				var voices: Array[String] = voice_script.available_voices()
				var voice_names: Array = ["Off"]
				voice_names.append_array(voices.map(func(id): return voice_script.PACK_NAMES[id]))
				var voice_index := (voices.find(voice_script.selected_voice(voices)) + 1) if Settings.g("codriver_on") else 0
				list.add_child(app.menu_parts._choice("Co-driver voice", voice_names, voice_index,
					func(i):
						Settings.set_value("codriver_on", i > 0)
						if i > 0:
							Settings.set_value("codriver_voice", voices[i - 1])))
				if voices.any(func(id): return id in voice_script.PACK_NAMES):
					list.add_child(app.menu_parts._choice("Co-driver call detail", voice_script.DETAIL_NAMES, int(Settings.g("codriver_detail")),
						func(i): Settings.set_value("codriver_detail", i)))
				list.add_child(app.menu_parts._choice("Co-driver voice timing", ["Off", "Late", "Normal", "Early"], int(Settings.g("codriver_timing")),
					func(i): Settings.set_value("codriver_timing", i)))
			list.add_child(app.menu_parts._section("HUD"))
			list.add_child(app.menu_parts._choice("Mini map (circuits only)", ["Off", "Full", "Close"], Settings.minimap_mode(), func(i): Settings.set_value("hud_minimap", i)))
			list.add_child(app.menu_parts._note("Full shows the whole circuit. Close zooms in on the stretch of track around you."))
			list.add_child(app.menu_parts._choice("Stage progress (stages only)", ["Off", "On"], 1 if Settings.g("hud_progress") else 0, func(i): Settings.set_value("hud_progress", i == 1)))
			list.add_child(app.menu_parts._aligned_button("Replay the Joker explainer", func(): app.events._joker_intro(func(): _settings())))
		3:
			list.add_child(app.menu_parts._choice("Haptics", ["Off", "On"], 1 if Settings.g("haptics") else 0, func(i): Settings.set_value("haptics", i == 1)))
			list.add_child(app.menu_parts._slider("Haptic strength", 0.2, 1.5, 0.1, float(Settings.g("haptic_strength")), func(v):
				Settings.set_value("haptic_strength", v)
				Haptics.impulse(0.6, 0.12), "%d%%", 100.0))
			var vib_row := HBoxContainer.new()
			vib_row.add_theme_constant_override("separation", 12)
			vib_row.add_child(app.menu_parts._label("Test vibration"))
			var vib_btn := app.menu_parts._button("Test", func(): Haptics.test(), 220)
			vib_row.add_child(vib_btn)
			list.add_child(vib_row)
			list.add_child(app.menu_parts._choice("Razer Kishi feedback", ["Way 1", "Way 2", "Off"], PAD_WAYS.find(int(Settings.g("pad_way"))), func(i):
				Settings.set_value("pad_way", PAD_WAYS[i])
				Haptics.pad.taste()))
			var pad_note := app.menu_parts._note(Haptics.pad.how())
			var pad_clock := Timer.new()   # the line follows the controller while the page is open
			pad_clock.autostart = true
			pad_clock.timeout.connect(func(): pad_note.text = Haptics.pad.how())
			pad_note.add_child(pad_clock)
			list.add_child(pad_note)
			list.add_child(app.menu_parts._note("For a Kishi without the Razer Nexus app. If you feel nothing with Way 1, try Way 2. Android asks once whether the game may use the controller."))
			if Haptics.has_controller():
				list.add_child(app.menu_parts._aligned_button("Copy controller report", func(): DisplayServer.clipboard_set(Haptics.pad.report())))
			list.add_child(app.menu_parts._slider("Master volume", 0.0, 1.0, 0.05, float(Settings.g("master_vol")), func(v): Settings.set_value("master_vol", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._slider("Effects volume", 0.0, 1.0, 0.05, float(Settings.g("sfx_vol")), func(v): Settings.set_value("sfx_vol", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._slider("Engine volume", 0.0, 1.0, 0.05, float(Settings.g("engine_vol")), func(v): Settings.set_value("engine_vol", v), "%d%%", 100.0))
			if Sfx.has_music():
				list.add_child(app.menu_parts._slider("Menu music volume", 0.0, 1.0, 0.05, float(Settings.g("music_vol")), func(v): Settings.set_value("music_vol", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._slider("Road noise volume", 0.0, 1.0, 0.05, float(Settings.g("road_vol")), func(v): Settings.set_value("road_vol", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._slider("Scenery pop-up sound volume", 0.0, 1.0, 0.05, float(Settings.g("popup_vol")), func(v): Settings.set_value("popup_vol", v), "%d%%", 100.0))
			list.add_child(app.menu_parts._slider("Exhaust pop volume", 0.0, 1.0, 0.05, float(Settings.g("pop_vol")), func(v): Settings.set_value("pop_vol", v), "%d%%", 100.0))
			if Sfx.has_trial_pops():
				list.add_child(app.menu_parts._choice("Exhaust pop sound", ["Original", "Trial set (5 recorded)"], int(Settings.g("pop_set")), func(i):
					Settings.set_value("pop_set", i)
					Sfx.play("pop_es_0" if i == 1 else "pop_0", -4.5)))
			if ResourceLoader.exists(Race.CO_DRIVER_SCRIPT):
				list.add_child(app.menu_parts._slider("Co-driver volume", 0.0, 1.0, 0.05, float(Settings.g("codriver_volume")), func(v): Settings.set_value("codriver_volume", v), "%d%%", 100.0))
			if ResourceLoader.exists(Race.CROSSING_AUDIO_SCRIPT):
				list.add_child(app.menu_parts._choice("Crossing sounds", ["Off", "On"], int(Settings.g("crossing_audio")), func(i): Settings.set_value("crossing_audio", i == 1)))
			list.add_child(app.menu_parts._aligned_button("Default (reset audio & haptics)", func():
				Settings.reset_keys(Settings.AUDIO_KEYS)
				_settings()))
		4:
			list.add_child(app.menu_parts._note("Tools for finding and reporting problems."))
			if Unlock.test_switch_allowed():
				list.add_child(app.menu_parts._choice("Version for testing", ["Free game", "Full game"], 1 if Unlock.is_full() else 0, func(i): Unlock.set_full(i == 1, "debug")))
				list.add_child(app.menu_parts._note("Switches the locks on or off without a purchase, to test the free game."))
			list.add_child(app.menu_parts._button("Automatic test (benchmark, crash hunt and more)", func(): app.bench._autotest_view(func(): _settings()), 520))
			list.add_child(app.menu_parts._button("Debug log (copy for bug reports)", func(): _log_view(func(): _settings()), 460))
			list.add_child(app.menu_parts._choice("Show FPS counter", ["Off", "On"], 1 if Settings.g("show_fps") else 0, func(i): Settings.set_value("show_fps", i == 1)))
			list.add_child(app.menu_parts._choice("Debug panel (for bug reports)", ["Off", "On"], 1 if Settings.g("debug_hud") else 0, func(i): Settings.set_value("debug_hud", i == 1)))
			list.add_child(app.menu_parts._note("The debug panel shows car, track, sector, surface and speed in the corner of the race screen. Include it in screenshots when reporting a problem."))
	var rows: Array = [tab_btns]
	for child in list.get_children():
		var controls := app.menu_parts._focus_controls(child)
		if not controls.is_empty():
			rows.append(controls)
	rows.append(app.menu_parts._focus_controls(pg.bar))
	app.menu_parts._focus_rows(rows, tab_btns[app._settings_tab])


## A small line under a setting that only takes effect when the next stage or race loads.
func _next_race_note(list: Control) -> void:
	var l := Label.new()
	l.text = "Applies from the next race."
	l.add_theme_font_override("font", PaperCraft.font("body", 500, true))
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color("#7a6248"))
	list.add_child(l)
