class_name LoadingDossier
extends Control

const PAGE := Vector2(1360, 765)
const INK := Color("#302319")
var page := Control.new()
var car := TextureRect.new()
var progress: Label
var _ticket_group: Control
var _confirm := false
var _info := {}
var _photo: Polygon2D
var _photo_tex: Texture2D   # a stand-in picture (the live preview); otherwise the stage's still

const PHOTO_SIZE := Vector2(581, 338)
const TICKET_CENTRE := Vector2(1016, 416)   # the records ticket in the art: centre and clockwise tilt (radians)
const TICKET_TILT := 0.022
const NOTE_CENTRE := Vector2(240, 622)       # the yellow sticky note: centre, size and tilt (anticlockwise)
const NOTE_SIZE := Vector2(160, 164)
const NOTE_TILT := -0.12


## confirm = the same page as the level confirmation screen (no loading strip or pacenote). info may hold
## "conditions" (text for the conditions ticket) and "laps".
func setup(stage_def: Dictionary, tip: String, confirm := false, info := {}) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	page.size = PAGE
	resized.connect(_fit)
	_fit()
	_confirm = confirm
	_info = info
	_build(stage_def, tip)


## Redraw for another stage or settings (confirmation screen).
func update_page(stage_def: Dictionary, info := {}) -> void:
	if page.get_parent() == null:
		setup(stage_def, "", true, info)
		return
	_info = info
	_photo_tex = null
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	_build(stage_def, "")


func set_photo_tint(c: Color) -> void:
	if _photo != null:
		_photo.color = c


func set_photo(tex: Texture2D) -> void:
	_photo_tex = tex
	if _photo != null and tex != null:
		_photo.texture = tex
		_photo.uv = _photo_uv(tex.get_size())


func _photo_uv(tex_size: Vector2) -> PackedVector2Array:
	var uv := PackedVector2Array()
	for pt in _photo.polygon:
		uv.append((pt - Vector2(284, 249)) / PHOTO_SIZE * tex_size)
	return uv


func _build(stage_def: Dictionary, tip: String) -> void:
	var stock := TextureRect.new()
	stock.texture = preload("res://ui/loading_dossier.jpg")
	stock.size = PAGE
	page.add_child(stock)
	var circuit := bool(stage_def.get("circuit", false))
	var bauxite := str(stage_def.get("preview_id", stage_def.id)) == "bauxite"
	var number := Catalog.stages().find(stage_def)
	var stage_no := Game.champ_round + 1 if Game.mode == Game.Mode.CHAMPIONSHIP else number + 1
	_text(("STAGE BRIEFING" if _confirm else "LOADING STAGE %02d" % stage_no), Rect2(479, 38, 400, 56), 35)
	if bauxite and not stage_def.get("reverse", false):
		var title := TextureRect.new()
		title.texture = preload("res://ui/loading_bauxite_type.jpg")
		title.position = Vector2(310, 98)
		page.add_child(title)
	else:
		var nameplate := _text(str(stage_def.name).to_upper(), Rect2(292, 83, 764, 99), 67)
		nameplate.add_theme_font_override("font", preload("res://assets/fonts/SairaStencilOne.ttf"))
		nameplate.add_theme_color_override("font_color", Color("#f7e9c9"))
		nameplate.add_theme_color_override("font_outline_color", Color("#8f3124"))
		nameplate.add_theme_constant_override("outline_size", 8)
		var face := nameplate.get_theme_font("font")
		var fs := 67
		while face.get_string_size(nameplate.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 735 and fs > 24:
			fs -= 1
		nameplate.add_theme_font_size_override("font_size", fs)
	var spans: Array = stage_def.get("rx", {}).get("surf", [])
	var surface := str(stage_def.get("surface", Catalog.weather(stage_def.weather).label)).replace("_", " ")
	if circuit:
		surface = "Asphalt"
		if not spans.is_empty():
			surface = str(spans[0][2]).replace("_", " ") + " & asphalt"
	_text("%s • %s • %.2f KM" % ["RALLYCROSS" if circuit else "RALLY STAGE", surface.to_upper(), float(stage_def.length) / 1000], Rect2(388,174,585,46), 24)
	_stage_photo(stage_def)
	# The route card and the records ticket are tilted on the page, so their text sits in a matching rotated group.
	var card: Control = null
	if not _confirm:
		card = _group(Vector2(744, 338), -0.03)
		_text("TRACK ROUTE", Rect2(650,267,184,30), 22, HORIZONTAL_ALIGNMENT_CENTER, card)
		_text("%d LAPS%s" % [int(_info.get("laps", Game.circuit_laps)), " • JOKER LAP" if stage_def.get("rx", {}).has("joker") else ""] if circuit else str(stage_def.variant_name).to_upper(), Rect2(648,294,189,25), 16, HORIZONTAL_ALIGNMENT_CENTER, card)
		if circuit:
			var map := MenuCards.RouteMap.new(stage_def)
			map.position = Vector2(653,322) - card.position
			map.size = Vector2(182,76)
			card.add_child(map)
		else:
			_text("%.2f KM" % (float(stage_def.length) / 1000), Rect2(652,325,182,65), 30, HORIZONTAL_ALIGNMENT_CENTER, card)
	_ticket_group = _group(TICKET_CENTRE, TICKET_TILT)
	var model := Car.new()
	var environment := Stage.new()
	environment.wx = Catalog.weather(stage_def.weather)
	model.stage = environment
	model.stats = Catalog.cars()[Game.car_index]
	var track := Track.new()
	track.build_stage_route(stage_def, environment.wx.kind)
	var ideal := track.ideal_time(Car.BASE_MU * float(model.stats.grip) * environment.grip() * 0.95, model.profile_braking() * 0.85, model.profile_acceleration() * 0.75, model.top_speed())
	model.free()
	environment.free()
	_ticket("GOLD TARGET", Game.fmt_time(ideal * 1.06), 318.0, 72.0)
	var best := Game.best_time(number)
	_ticket("BEST TIME", Game.fmt_time(best) if best > 0 else "--:--.--", 391.0, 70.0)
	var breakdown := surface.to_upper()
	if spans.size() == 1:
		var percent := roundi((float(spans[0][1]) - float(spans[0][0])) * 100)
		breakdown = "%d%% %s\n%d%% ASPHALT" % [percent, str(spans[0][2]).replace("_"," ").to_upper(), 100-percent]
	if _info.has("conditions") and not circuit:
		breakdown = str(_info.conditions).to_upper()
	_ticket("SURFACE" if circuit else "CONDITIONS", breakdown, 462.0, 93.0)
	if _confirm:
		return
	var note := _text("PACENOTE TIP\n" + tip + "\n— Co-driver", Rect2(NOTE_CENTRE - NOTE_SIZE * 0.5, NOTE_SIZE), 20)
	note.pivot_offset = NOTE_SIZE * 0.5
	note.rotation = NOTE_TILT
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_override("font", PaperCraft.font("hand", 700))
	note.size = NOTE_SIZE
	car.texture = load("res://ui/car_profiles/%s.png" % str(Catalog.cars()[Game.car_index].id))
	car.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	car.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	car.size = Vector2(95,49)
	page.add_child(car)
	progress = _text("", Rect2(464,688,434,39), 25)
	set_progress(0)


func _stage_photo(def: Dictionary) -> void:
	var photo := Polygon2D.new()
	_photo = photo
	if _confirm:
		photo.texture = _photo_tex if _photo_tex != null else Catalog.stage_preview(def)   # the confirmation screen feeds its own live picture
	else:
		var preview := SubViewport.new()
		preview.size = Vector2i(720, 420)
		preview.own_world_3d = true
		preview.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(preview)
		var demo := Race.new()
		preview.add_child(demo)
		var index := Catalog.stages().find(def)
		demo.setup(index, Game.Mode.RACE, [{"name":"Preview", "car":Game.car_index, "skill":0.95, "player":false}], true, Game.race_tod())
		demo.start_hero()
		demo._hero_loop = 1
		demo._hero_restart()
		photo.texture = preview.get_texture()
	if not photo.texture:
		photo.free()
		_photo = null
		return
	if _confirm:
		photo.polygon = PackedVector2Array([Vector2(284,281),Vector2(852,255),Vector2(865,557),Vector2(333,587),Vector2(325,519),Vector2(292,523)])   # whole picture: no route card on the confirmation page
	else:
		photo.polygon = PackedVector2Array([Vector2(284,281),Vector2(838,249),Vector2(838,262),Vector2(639,271),Vector2(649,416),Vector2(848,405),Vector2(839,263),Vector2(852,255),Vector2(865,557),Vector2(333,587),Vector2(325,519),Vector2(292,523)])
	photo.uv = _photo_uv(photo.texture.get_size())
	page.add_child(photo)


func _group(center: Vector2, rot: float) -> Control:
	var g := Control.new()
	g.position = center
	g.rotation = rot
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(g)
	return g


## One slot of the records ticket. y and h are the slot's top and height between the ticket's printed rules, measured
## on the straightened ticket art (the group is tilted to match the paper).
func _ticket(caption: String, value: String, y: float, h: float) -> void:
	_text(caption, Rect2(931.0, y + 3.0, 172.0, 26.0), 20, HORIZONTAL_ALIGNMENT_LEFT, _ticket_group)
	var entry := _text(value, Rect2(931.0, y + 29.0, 172.0, h - 33.0), 24, HORIZONTAL_ALIGNMENT_LEFT, _ticket_group)
	entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _text(value: String, area: Rect2, fs: int, align := HORIZONTAL_ALIGNMENT_CENTER, parent: Control = null) -> Label:
	var l := Label.new()
	l.text = value
	l.position = area.position - (parent.position if parent != null else Vector2.ZERO)
	l.size = area.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", PaperCraft.font("cond", 800))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", INK)
	(parent if parent != null else page).add_child(l)
	return l


func _fit() -> void:
	# The page fills the whole screen width (no side bands); wide screens stretch the art a little sideways.
	page.scale = Vector2(size.x / PAGE.x, size.y / PAGE.y)
	page.position = Vector2.ZERO


func set_progress(value: float) -> void:
	if progress == null or car.texture == null:
		return
	car.position = Vector2(lerpf(458,900,value)-car.size.x*0.5, 620)
	progress.text = "FOLDING THE TRACK… %d%%" % roundi(value*100)
