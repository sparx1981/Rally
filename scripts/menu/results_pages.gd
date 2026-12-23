class_name ResultsPages
extends RefCounted
## The pages after the finish line, for time trials, races and championships.

var app: App
var _last_result: Dictionary = {}


func _init(for_app: App) -> void:
	app = for_app


func _on_race_finished(result: Dictionary) -> void:
	if app.bench._at_running:
		return
	if app.race:
		app.race.set_overlay_visible(false)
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
	var finished_race: WeakRef = weakref(app.race)
	var page := app._menu_page
	app.get_tree().create_timer(18.0).timeout.connect(func(): app._freeze_results_world(finished_race.get_ref() as Race, page))


func _results_back() -> void:
	# One gentle offer, after the first finished race of the free game.
	if not Unlock.is_full() and not bool(Settings.g("unlock_prompt_seen")):
		Settings.set_value("unlock_prompt_seen", true)
		app._unlock_card(_results_back, "Enjoying Paper Rally? The full game adds every car and stage.")
		return
	await app._start_attract(Game.stage_index)
	if Game.mode == Game.Mode.CHAMPIONSHIP:
		app._title()
	else:
		app.events._stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false)))


## The souvenir-postcard page the result screens share. Returns the Postcard; fill pc.body, add buttons to pc.bar.
func _postcard_page(title: String, subtitle: String, photo: Texture2D = null) -> Postcard:
	app._clear_menu()
	var pc := Postcard.new()
	pc.title = title
	pc.subtitle = subtitle
	pc.photo = photo
	pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.menu.add_child(pc)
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
	app._back = _results_back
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
		["Retry", app._start_race, Color("#c9483a"), 160],
		["Next stage", func():
			Game.stage_index = Unlock.next_stage(Game.stage_index)
			app._start_race(), Color("#5b6b78"), 235],
		["Stages", func():
			await app._start_attract(Game.stage_index)
			app.events._stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false))), Color("#3f6a8a"), 185],
		["Menu", func():
			await app._start_attract(Game.stage_index)
			app._title(), Color("#c9743a"), 150]]
	if not Unlock.is_full():
		var narrower: Array = [140, 212, 160, 135]   # one ticket more to fit on the row
		for i in tickets.size():
			tickets[i][3] = narrower[i]
		tickets.insert(2, ["Unlock all stages", func(): app._unlock_card(func(): _tt_results(r)), Color("#2f7a3a"), 304])
	var first := _ticket_bar(pc, tickets)
	app.menu_parts._focus_rows([app.menu_parts._focus_controls(pc.bar)], first)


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
	app._back = _results_back
	_race_photo(pc, r, _race_place(r))
	var rr := RaceResults.new()
	rr.postcard = true
	rr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.body.add_child(rr.setup(r))
	var first := _ticket_bar(pc, [
		["Race again", app._start_race, Color("#c9483a"), 260],
		["Stages", func():
			await app._start_attract(Game.stage_index)
			app.events._stage_carousel(bool(Catalog.stages()[Game.stage_index].get("circuit", false))), Color("#3f6a8a"), 185],
		["Menu", func():
			await app._start_attract(Game.stage_index)
			app._title(), Color("#c9743a"), 150]])
	app.menu_parts._focus_rows([app.menu_parts._focus_controls(pc.bar)], first)


func _champ_results(r: Dictionary) -> void:
	var se := Game.current_series()
	var done := Game.champ_finished()
	var pc := _postcard_page("CHAMPIONSHIP COMPLETE" if done else "ROUND %d RESULT" % Game.champ_round, ("%s \u2022 ROUND %d OF %d" % [str(se["name"]), Game.champ_round, Game.champ_total_rounds()]).to_upper())
	app._back = _results_back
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
			await app._start_attract(Game.stage_index)
			app._title(), Color("#c9743a"), 220]])
	else:
		first = _ticket_bar(pc, [["Next stage", func(): app.events._champ_intro(), Color("#c9483a"), 260]])
	app.menu_parts._focus_rows([app.menu_parts._focus_controls(pc.bar)], first)
