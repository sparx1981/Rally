class_name EventPages
extends RefCounted
## Choosing what to drive: event type, stage and circuit rows, stage details, and the championship pages.

var app: App


func _init(for_app: App) -> void:
	app = for_app


## A championship was left part way through: carry on, or start another. The unfinished one is kept until the first round of
## a new one has been driven, so changing your mind here loses nothing.
func _champ_continue() -> void:
	app._clear_menu()
	app._back = app._title
	var v := app._center_box()
	v.add_child(PaperTheme.tag("Championship in progress", 40))
	var place := Game.standings().map(func(r: Dictionary) -> String: return str(r["name"])).find("You") + 1
	v.add_child(app.menu_parts._note("%s  ·  Round %d of %d\nYou are P%d with %d points, driving the %s." % [Game.current_series()["name"], Game.champ_round + 1,
		Game.champ_total_rounds(), place, int(Game.champ_points.get("You", 0)), Catalog.cars()[Game.car_index]["name"]]))
	v.add_child(app.menu_parts._button("Continue", _champ_intro, 420))
	v.add_child(app.menu_parts._button("Start new", app._car_select, 420))
	v.add_child(app.menu_parts._button("Back", app._title, 420))
	app.menu_parts._focus_first(v)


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
	var pg := app._page(Game.mode_name(), app._car_select)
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
				app._unlock_card(_event_type, "Rallycross circuits are part of the full game.")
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
	app.menu_parts._focus_rows([cards, app.menu_parts._focus_controls(pg.bar)], cards[1 if Game.stage_index >= arena_index else 0])
	await app.get_tree().process_frame
	for i in cards.size():
		MenuCards.pop_in(cards[i], 0.05 + i * 0.1)


## First visit to Circuits: the animated Joker explainer, then on to the circuit carousel.
func _joker_intro(done: Callable) -> void:
	var intro := JokerIntro.new()
	app.menu.add_child(intro)
	intro.finished.connect(func():
		Settings.set_value("joker_intro_seen", true)
		intro.queue_free()
		done.call())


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


## A sliding carousel of locations (or circuits) with previews and page dots.
func _stage_carousel(circuits: bool, focus := -1, focus_reverse := false) -> void:
	var pg := app._page(Game.mode_name(), _event_type)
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
	var prev := app.menu_parts._arrow_button("<", "L")
	holder.add_child(prev)
	var carousel := MenuCards.Carousel.new()
	carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	carousel.custom_minimum_size.y = 350
	holder.add_child(carousel)
	var nxt := app.menu_parts._arrow_button(">", "R")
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
			app._unlock_card(func(): _stage_carousel(circuits, int(picked.param), bool(picked.reverse)), "This stage is part of the full game.")
			return
		_stage_details(int(picked.param), bool(picked.reverse)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pg.bar.add_child(spacer)
	_tip_tag(_navigation_tip("circuits" if circuits else "stages"), pg.bar)
	app.menu_parts._focus_rows([carousel.cards, app.menu_parts._focus_controls(pg.bar)], carousel.cards[start], true)
	await app.get_tree().process_frame
	for i in carousel.cards.size():
		if absi(i - start) <= 2:
			MenuCards.pop_in(carousel.cards[i], 0.04 + absi(i - start) * 0.08)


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
	app._clear_menu()

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.menu.add_child(root)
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
	var customise := app.menu_parts._button("Customise", func(): pass, 0)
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
	drawer.offset_right = App.DRAWER_W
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
	var done := app.menu_parts._button("Done", func(): pass, 130)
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
			var chip := app.menu_parts._button(String(d[0]), func():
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
			body.add_child(app.menu_parts._field("Laps", app.menu_parts._stepper(lap_names, int(selection.laps) - 3, func(i: int):
				selection.laps = i + 3
				refresh_chips.call())))
			var circuit_note := app.menu_parts._note("Rallycross circuit. Take the Joker lane once per race or lose 15 s.")
			circuit_note.custom_minimum_size.x = 0.0
			body.add_child(circuit_note)
		else:
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 8)
			var group := ButtonGroup.new()
			for i in distance_names.size():
				var db := app.menu_parts._button(distance_names[i] + ("" if Unlock.variant_open(i) else " · FULL GAME"), func():
					if not Unlock.variant_open(i):
						app._unlock_card(func(): _stage_details(location, reverse), "Longer stages are part of the full game.")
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
			body.add_child(app.menu_parts._field("Distance", grid))
		if not ai_race:
			body.add_child(app.menu_parts._toggle_button("Show ghost", bool(selection.ghost), func(v: bool):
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
		body.add_child(app.menu_parts._field("Time of day", app.menu_parts._stepper(time_names, time_start, func(i: int):
			selection.time = -1 if i == 0 else int(Catalog.TOD_ORDER[i - 1])
			refresh_bg.call()
			refresh_chips.call()
			fn.rebuild.call())))
		body.add_child(app.menu_parts._field("Weather", app.menu_parts._stepper(weather_names, int(selection.weather) + 1, func(i: int):
			selection.weather = i - 1
			refresh_bg.call()
			refresh_chips.call())))
		body.add_child(app.menu_parts._toggle_button("Time moves on", bool(selection.moves), func(v: bool):
			selection.moves = v
			refresh_chips.call()
			fn.rebuild.call()))
		body.add_child(app.menu_parts._toggle_button("Weather turns", bool(selection.turns), func(v: bool):
			selection.turns = v
			refresh_chips.call()))
		body.add_child(app.menu_parts._note("About a third of the way through, a dry stage clouds over and the rain moves in (grip drops, the road shines, the glass fills), and a rainy stage clears and starts to dry. Snow stages stay as they are."))
		var mode: int = int(sd.get("tod", 0)) if int(selection.time) < 0 else int(selection.time)
		var nxt: int = [1, 2, 3, 0][clampi(mode, 0, 3)]
		var moves_note := app.menu_parts._note(("%s becomes %s during the event." % [Catalog.TOD_NAMES[mode], Catalog.TOD_NAMES[nxt]]) if bool(selection.moves) else ("Stays %s the whole way." % String(Catalog.TOD_NAMES[mode]).to_lower()))
		moves_note.custom_minimum_size.x = 0.0
		body.add_child(moves_note)
	var rivals_tab := func():
		body.add_child(app.menu_parts._field("AI difficulty", app.menu_parts._stepper(["Easy", "Medium", "Hard"], int(Settings.g("ai_difficulty")), func(i: int):
			Settings.set_value("ai_difficulty", i)
			refresh_chips.call())))
		body.add_child(app.menu_parts._field("Opponents", app.menu_parts._stepper(App.OPP_LABELS, app._opp_index(), func(i: int):
			Settings.set_value("opponents", App.OPP_CHOICES[i])
			refresh_chips.call())))
		body.add_child(app.menu_parts._field("Cars", app.menu_parts._stepper(["Any class", "%s only" % Catalog.class_name_of(Game.car_index)], 1 if bool(Settings.g("same_class")) else 0, func(i: int):
			Settings.set_value("same_class", i == 1)
			refresh_chips.call())))
		body.add_child(app.menu_parts._toggle_button("Impact with AI", bool(selection.contact), func(v: bool): selection.contact = v))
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
			var tb := app.menu_parts._button(String(t[1]), func():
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
		app.menu_parts._clip_buttons(tabs)
		app.menu_parts._clip_buttons(body)
		var rows: Array = [app.menu_parts._focus_controls(tabs), app.menu_parts._focus_controls(body), [done]]
		app.menu_parts._focus_rows(rows.filter(func(r): return not r.is_empty()), (app.menu_parts._focus_controls(body)[0] if not app.menu_parts._focus_controls(body).is_empty() else done))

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
			if c is Camera3D and is_instance_valid(app.race) and not app.race.is_queued_for_deletion():
				c.reparent(app.race, false)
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
		await app.get_tree().process_frame
		await app.get_tree().process_frame
		if not is_instance_valid(root):
			return
		for c in svp.get_children():
			svp.remove_child(c)
			c.queue_free()
		app._hero_start(stage_index.call(), int(selection.time), int(selection.weather))
		if not is_instance_valid(root):
			return
		if app.race != null and app.race.camera != null:
			app.race.camera.reparent(svp, false)
			app.race.camera.make_current()
			live.tex = svp.get_texture()
			dossier.set_photo(live.tex)
		loading_tag.visible = false

	# Open / close.
	var set_drawer := func(open: bool):
		ui.open = open
		scrim.visible = true
		var tw := app.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(drawer, "offset_left", -App.DRAWER_W if open else 0.0, 0.26)
		tw.tween_property(drawer, "offset_right", 0.0 if open else App.DRAWER_W, 0.26)
		tw.tween_property(scrim, "modulate:a", 1.0 if open else 0.0, 0.26)
		if not open:
			tw.chain().tween_callback(func(): scrim.visible = bool(ui.open))   # it may have been opened again meanwhile
	fn.open = func(tab: String):
		ui.tab = tab
		set_drawer.call(true)
		fn.rebuild.call()
	var close_drawer := func():
		set_drawer.call(false)
		fn.focus_closed.call()
		fn.hero.call()
	fn.focus_closed = func():
		var rows: Array = [summary_chips, [customise], app.menu_parts._focus_controls(bar)]
		app.menu_parts._focus_rows(rows.filter(func(r): return not r.is_empty()), app.menu_parts._focus_controls(bar)[-1])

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
	var back := app.menu_parts._button("Back", func():
		if bool(ui.open):
			close_drawer.call()
		else:
			back_to_carousel.call(), 0)
	place.call(back, Rect2(16, 14, 150, 56))
	bar.add_child(back)
	var start := app.menu_parts._button("Start run" if Game.mode == Game.Mode.TIME_TRIAL else "Start race", func():
		if not Unlock.stage_open(stage_index.call()):
			app._unlock_card(func(): _stage_details(location, reverse), "This stage is part of the full game.")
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
		app._start_race(), 300, true)
	place.call(start, Rect2(435, 628, 496, 80))
	start.add_theme_font_size_override("font_size", 34)
	bar.add_child(start)
	app._back = func():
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


func _series_select() -> void:
	var pg := app._page("Championship", app._car_select)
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
	var prev := app.menu_parts._arrow_button("<", "L")
	holder.add_child(prev)
	var carousel := MenuCards.Carousel.new()
	carousel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	carousel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	carousel.custom_minimum_size.y = 370
	carousel.big = Vector2(350, 350)
	holder.add_child(carousel)
	var nxt := app.menu_parts._arrow_button(">", "R")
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
	app.menu_parts._focus_rows([carousel.cards, app.menu_parts._focus_controls(pg.bar)], carousel.cards[carousel.selected], true)
	await app.get_tree().process_frame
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
	app._clear_menu()
	app._back = app._title

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.menu.add_child(root)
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
	var customise := app.menu_parts._button("Customise", func(): pass, 0)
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
	drawer.offset_right = App.DRAWER_W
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
	var done := app.menu_parts._button("Done", func(): pass, 130)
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
			var chip := app.menu_parts._button(String(d[0]), func():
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
		var info := app.menu_parts._note("This round runs in %s, %s. The championship sets the conditions; you choose whether the light changes." % [String(Catalog.TOD_NAMES[tod_mode]).to_lower(), String(wx["label"]).to_lower()])
		info.custom_minimum_size.x = 0.0
		body.add_child(info)
		body.add_child(app.menu_parts._toggle_button("Time moves on", Game.race_moves(), func(v: bool):
			Settings.set_value("time_moves", v)
			refresh_chips.call()
			fn.rebuild.call()))
		var nxt: int = [1, 2, 3, 0][clampi(tod_mode, 0, 3)]
		var note := app.menu_parts._note(("%s becomes %s during the stage." % [Catalog.TOD_NAMES[tod_mode], Catalog.TOD_NAMES[nxt]]) if Game.race_moves() else ("Stays %s the whole way." % String(Catalog.TOD_NAMES[tod_mode]).to_lower()))
		note.custom_minimum_size.x = 0.0
		body.add_child(note)
	var rivals_tab := func():
		body.add_child(app.menu_parts._field("AI difficulty", app.menu_parts._stepper(["Easy", "Medium", "Hard"], int(Settings.g("ai_difficulty")), func(i: int):
			Settings.set_value("ai_difficulty", i)
			refresh_chips.call())))
		if round_open:
			body.add_child(app.menu_parts._field("Opponents", app.menu_parts._stepper(App.OPP_LABELS, app._opp_index(), func(i: int):
				Settings.set_value("opponents", App.OPP_CHOICES[i])
				Game.reset_champ_entrants()
				refresh_all.call())))
			body.add_child(app.menu_parts._field("Cars", app.menu_parts._stepper(["Any class", "%s only" % Catalog.class_name_of(Game.car_index)], 1 if bool(Settings.g("same_class")) else 0, func(i: int):
				Settings.set_value("same_class", i == 1)
				Game.reset_champ_entrants()
				refresh_all.call())))
		else:
			var fixed := app.menu_parts._note("Opponents: %d · %s. The grid is fixed once a championship has started." % [Game.champ_entrants.size() - 1,
				"%s class only" % Catalog.class_name_of(Game.car_index) if bool(Settings.g("same_class")) else "any class"])
			fixed.custom_minimum_size.x = 0.0
			body.add_child(fixed)
		body.add_child(app.menu_parts._toggle_button("Impact with AI", Game.ai_contact, func(v: bool): Game.ai_contact = v))
	fn.rebuild = func():
		for c in body.get_children():
			body.remove_child(c)
			c.queue_free()
		for c in tabs.get_children():
			tabs.remove_child(c)
			c.queue_free()
		var group := ButtonGroup.new()
		for t: Array in [["cond", "Conditions"], ["rivals", "Rivals"]]:
			var tb := app.menu_parts._button(String(t[1]), func():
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
		app.menu_parts._clip_buttons(tabs)
		app.menu_parts._clip_buttons(body)
		var rows: Array = [app.menu_parts._focus_controls(tabs), app.menu_parts._focus_controls(body), [done]]
		app.menu_parts._focus_rows(rows.filter(func(r): return not r.is_empty()), (app.menu_parts._focus_controls(body)[0] if not app.menu_parts._focus_controls(body).is_empty() else done))

	var set_drawer := func(open: bool):
		ui.open = open
		scrim.visible = true
		var tw := app.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(drawer, "offset_left", -App.DRAWER_W if open else 0.0, 0.26)
		tw.tween_property(drawer, "offset_right", 0.0 if open else App.DRAWER_W, 0.26)
		tw.tween_property(scrim, "modulate:a", 1.0 if open else 0.0, 0.26)
		if not open:
			tw.chain().tween_callback(func(): scrim.visible = bool(ui.open))   # it may have been opened again meanwhile
	fn.open = func(tab: String):
		ui.tab = tab
		set_drawer.call(true)
		fn.rebuild.call()
	var close_drawer := func():
		set_drawer.call(false)
		fn.focus_closed.call()
	fn.focus_closed = func():
		var rows: Array = [summary_chips, app.menu_parts._focus_controls(bar), [customise]]
		app.menu_parts._focus_rows(rows.filter(func(r): return not r.is_empty()), app.menu_parts._focus_controls(bar)[-1])
	customise.pressed.connect(func():
		Sfx.click()
		fn.open.call(String(ui.tab)))
	done.pressed.connect(func():
		Sfx.click()
		close_drawer.call())
	scrim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and bool(ui.open):
			close_drawer.call())

	var back := app.menu_parts._button("Back", func():
		if bool(ui.open):
			close_drawer.call()
		else:
			app._title(), 0)
	bar.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var start := app.menu_parts._button("Start stage", app._start_race, 300, true)
	start.custom_minimum_size.y = 72
	start.add_theme_font_size_override("font_size", 32)
	bar.add_child(start)
	app._back = func():
		if bool(ui.open):
			close_drawer.call()
		else:
			app._title()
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
		await app.get_tree().process_frame
		await app.get_tree().process_frame
		if not is_instance_valid(root):
			return
		app._hero_start(Game.stage_index, Game.race_tod(), -1)
		if not is_instance_valid(root):
			return
		loading_tag.queue_free()
		var hide := app.create_tween()
		hide.tween_property(art, "self_modulate:a", 0.0, 0.7)
