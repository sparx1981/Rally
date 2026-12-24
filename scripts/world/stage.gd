class_name Stage
extends Node3D
## Assembles one rally stage: light set, printed ground, road strip, start/finish gantries,
## puddles, scenery and weather (paper rain streaks / paper snow flakes), plus a few paper birds.

const PAPER_SOURCE := preload("res://shaders/paper.gdshader")
static var _paper_variant: Shader


## The paper material's shader. The baked-car PBR look and road grime are left out on Android: the Adreno shader
## compiler crashed the app on them at the first menu frame.
static func paper_shader() -> Shader:
	if _paper_variant == null:
		if OS.has_feature("android"):
			_paper_variant = Shader.new()
			var lean := int(Settings.data.get("android_lean", 0))
			var defs := "#define SHADOW_LEAN\n"
			var nw := int(Settings.data.get("android_nowind", 0))
			if nw == 1:
				defs += "#define NOWIND\n"
			elif nw == 2:
				defs += "#define NOFLUTTER\n"
			elif nw == 3:
				defs += "#define NOSWAY\n"
			elif nw == 4:
				defs += "#define NOPUSH\n"
			for li in range(1, lean + 1):
				defs += "#define L%d\n" % li
			_paper_variant.code = PAPER_SOURCE.code.replace("//DEFINES", defs)
		else:
			_paper_variant = Shader.new()
			_paper_variant.code = PAPER_SOURCE.code.replace("//DEFINES", "#define PBR_CARS")
	return recv_safe(_paper_variant, false)
const GROUND_SHADER := preload("res://shaders/ground.gdshader")
const ROAD_SHADER := preload("res://shaders/road.gdshader")
const CAR_DETAIL_ATLAS := "res://assets/cars/detail_atlas.png"
static var _no_recv := {}


## Android: roads, ground and surface patches never cast shadows (their shadow pass crashes the Adreno shader compiler; they are
## flat, so nothing visible is lost).
static func terrain_cast(mi: GeometryInstance3D) -> void:
	mi.layers |= GROUND_LAYER
	if OS.has_feature("android"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Android shadow test level 1: the big surface shaders skip shadow reception (their shadow-receiving variants are the
## suspects for the Adreno compiler crash). Everyone else gets the shader unchanged.
static func recv_safe(sh: Shader, terrain := true) -> Shader:
	# Android shadow test levels: 1 nothing receives, 3 only props receive, 4 only road/ground receive, 2 everything receives.
	var lv := Settings.android_shadow_level() if OS.has_feature("android") else 2
	var exempt := lv == 1 or (lv == 3 and terrain) or (lv == 4 and not terrain)
	if not exempt:
		return sh
	if not _no_recv.has(sh):
		var v := Shader.new()
		v.code = sh.code.replace("\nrender_mode ", "\nrender_mode shadows_disabled, ")
		_no_recv[sh] = v
	return _no_recv[sh]
const ROAD_Y := 0.07
const SWITCHBACK_TUNNELS := {
	"canyon_sprint": Vector2(3804, 16),
	"autumn_classic": Vector2(4074, 20),
	"alpine_classic": Vector2(318, 16)
}
const SWITCHBACK_BRIDGES := {"canyon_classic": 2190.0}

static var _noise_tex: NoiseTexture2D
static var _fibre_tex: NoiseTexture2D

var def: Dictionary
var wx: Dictionary
var track := Track.new()
var scenery: Scenery
## The builders, one file each. They are created with the stage and hold what they made (for example `edge_banks.bank_surface`).
var road_parts := StageRoad.new(self)
var edge_banks := StageBanks.new(self)
var barrier_parts := StageBarriers.new(self)
var bridge_parts := StageBridges.new(self)
var tunnel_parts := StageTunnels.new(self)
var coast := StageCoast.new(self)
var roadside := StageRoadside.new(self)
var weather_parts := StageWeather.new(self)
var debris := StageDebris.new(self)
var paper_mat: ShaderMaterial
var ground_mat: ShaderMaterial
var road_mat: ShaderMaterial
var _road_ssr_shader: Shader
var _road_ssr_defs := ""


## Ultra on a rain stage (or one that can turn to rain) gets the road variant that mirrors the screen in wet patches; everyone
## else keeps the plain opaque road. Needs the screen texture, so that road is drawn after the opaque scene.
func _road_shader() -> Shader:
	var rainy: bool = wx["kind"] == "rain" or bool(Settings.g("weather_turns"))
	# A screen-reading road is absent from the opaque color/depth copies used by Depth effects.
	var ssr: bool = str(Settings.g("preset")) == "ultra" and rainy and DepthFx.wanted() == 0 and not DepthFx.ink_wanted() and not DevArgs.has("--nossr")
	var defs := ("#define SSR\n" if ssr else "") + "#define VERGE_BLEND\n"
	if _road_ssr_shader == null or _road_ssr_defs != defs:
		_road_ssr_shader = Shader.new()
		_road_ssr_shader.code = ROAD_SHADER.code.replace("//DEFINES", defs)
		_road_ssr_defs = defs
	return recv_safe(_road_ssr_shader)
var key_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var env: Environment
var weather_fx: Node3D
var _particles: CPUParticles3D
var leaf_litter: LeafLitter
var _tunnel_roofs: Array[MeshInstance3D] = []
var _stacked_deck: MeshInstance3D
var _stacked_road: MeshInstance3D
var _tunnel_fades: Array = []   # per tunnel: fade entries for the roof and its shoulder strip
var _fade_shaders := {}   # base Shader -> its dithering twin (compiled once, shared by every faded chunk)
var _fade_clock := 0
var _helix_chunks: Array = []   # corkscrew road chunks {mi, y}: the turns above the car hide when the camera looks down on it
var _stacked_extras: Array[MeshInstance3D] = []   # upper-road barrier chunks that hide with the deck
var _time := 0.0


static func noise_tex() -> NoiseTexture2D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.012
		n.fractal_octaves = 3
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.width = 256
		_noise_tex.height = 256
		_noise_tex.seamless = true
		_noise_tex.generate_mipmaps = true
		_noise_tex.noise = n
	return _noise_tex


static func fibre_tex() -> NoiseTexture2D:
	if _fibre_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX
		n.frequency = 0.09
		n.fractal_octaves = 2
		_fibre_tex = NoiseTexture2D.new()
		_fibre_tex.width = 128
		_fibre_tex.height = 128
		_fibre_tex.seamless = true
		_fibre_tex.generate_mipmaps = true
		_fibre_tex.noise = n
	return _fibre_tex


var tod := 0
var rx_props: RxProps
var _lighting_mode := 0
var _light_presets: Array[Dictionary] = []
var _light_progress := 0.0
var headlight_level := 0.0
var _sky_mat: ShaderMaterial
var helicopter: Helicopter
var _crowd_boost := 0.0
## Trackside pieces built as one mesh (marshal posts, the landmark) that unfold like scenery: [pivot, spring, ground position].
var _hinged: Array = []
var _crowd: Array = []   # [node, base, phase, is_stand]: spectators that cheer when the action is near
var _car_mat: ShaderMaterial
var _puddle_pts: Array = []
var _reflect_t := 0.0
var _lamp_level := 0.0
var _head_cache := PackedVector3Array()


## Time of day is a fixed look (dawn, day, dusk, night); "time moves on" then drifts it one step forward over the
## event: dawn -> day -> dusk -> night -> dawn. Phases: 0 day, 1 dusk or dawn, 2 night.
var _moves := false
var _from_phase := 0.0
var _to_phase := 0.0
var _morning := false
var _cur_phase := 0.0


func build(stage_def: Dictionary, time_of_day := -1, moves := false) -> void:
	def = Catalog.with_season(stage_def, int(Settings.g("season")))
	_lighting_mode = int(def.get("tod", 0)) if time_of_day < 0 else time_of_day
	_moves = moves
	_from_phase = [0.0, 1.0, 2.0, 1.0][clampi(_lighting_mode, 0, 3)]
	_to_phase = _from_phase
	if _moves:
		_to_phase = [1.0, 2.0, 1.0, 0.0][clampi(_lighting_mode, 0, 3)]
	_morning = _lighting_mode == Catalog.DAWN or (_lighting_mode == 2 and _moves)
	_cur_phase = _from_phase
	tod = clampi(roundi(_from_phase), 0, 2)
	_light_presets = [Catalog.lighting(def.weather, 0), Catalog.lighting(def.weather, 1), Catalog.lighting(def.weather, 2)]
	if _moves or _lighting_mode == Catalog.DAWN:
		_light_presets[1].elev = 9.0
	wx = _light_presets[tod].duplicate()
	build_track_geometry()
	_make_materials()
	_make_lights()
	helicopter = Helicopter.new()
	helicopter.name = "Helicopter"
	add_child(helicopter)
	helicopter.setup(track, paper_mat, tod > 0)
	var landmark: RegionalLandmark
	if def["loc_id"] in RegionalLandmark.REGIONS and not track.rx:
		landmark = RegionalLandmark.new()
		if landmark.build(def["loc_id"], track, paper_mat):
			add_child(landmark)
			var lm_at := landmark.origin()
			var lm_near: Vector2 = track.pts[track.nearest_global(lm_at)]
			var lm_out := (lm_at - lm_near).normalized()
			_hinge(landmark, lm_at, lm_out if lm_out != Vector2.ZERO else Vector2.RIGHT, 0.7)
		else:
			landmark.free()
			landmark = null
	scenery = Scenery.new()
	scenery.name = "Scenery"
	scenery.landmark = landmark
	scenery.lights_on = changing_light() or bool(wx.headlights)
	scenery.lamp_level = 0.0 if tod == 0 else 1.0
	add_child(scenery)
	if def.loc_id in ["alpine", "gorge"]:
		bridge_parts._overhead_crossing()
	if def.loc_id == "alpine":
		tunnel_parts._avalanche_gallery()
	_make_ground()
	roadside._make_gorge_outcrops()
	road_parts._make_road()
	if track.rx:
		roadside._rx_supports()
	roadside._make_gantries()
	if track.rx:
		road_parts._make_rx_surfaces()
	_apply_relief()
	scenery.sway_material = variant_material(true, 0.0)
	scenery.big_material = variant_material(false, 0.5, false, true)
	scenery.flutter_material = variant_material(false, 0.0, true)
	scenery.shadow_min_h = _shadow_min_h()
	# Rain and dusk fog hides the far edge anyway: High and Ultra stop drawing scenery a little sooner there.
	var scenery_reach := float(Settings.g("draw_distance"))
	if int(Settings.g("shadows")) >= 2 and (kind() == "rain" or tod == 1):
		scenery_reach = minf(scenery_reach, 112.0)
	scenery.setup(track, def, paper_mat, float(Settings.g("density")), scenery_reach, bool(Settings.g("popups")))
	road_parts._make_puddles()
	if not track.rx:
		road_parts._apply_verge_openness()
	if str(def.get("loc_id", "")) == "harbour":
		road_mat.set_shader_parameter("cobble", 1.0)
	if str(def.get("loc_id", "")) in ["canyon", "arena"] or str(def.get("id", "")).begins_with("sandstone"):
		ground_mat.set_shader_parameter("ripples", 1.0)
		ground_mat.set_shader_parameter("wind_dir", Vector2(0.8, 0.6))
	var stony := false
	for bar in track.barriers:
		if str(bar["kind"]) == "wall" or str(bar["kind"]) == "parapet":
			stony = true
	for br in track.bridges:
		if str(br["kind"]) == "stone":
			stony = true
	if stony and Settings.fx_level() >= 1:
		paper_mat.set_shader_parameter("stone_relief", 1.0)
	if track.circuit:
		roadside._make_circuit_stands()
	else:
		roadside._make_parc_ferme()
	bridge_parts._make_bridges()
	road_parts._make_helix_structure()
	tunnel_parts._make_switchback_tunnel()
	road_parts._make_hazards()
	barrier_parts._make_barriers()
	edge_banks._make_edge_banks()
	if Settings.fx_level() >= 1:
		roadside._make_sponsor_arches()
	if Settings.fx_level() >= 1:
		roadside._make_markers()
		roadside._make_road_markings()
	if Settings.fx_level() >= 2:
		roadside._make_verge_detail()
	if track.circuit:
		rx_props = RxProps.new()
		rx_props.scenery = scenery
		rx_props.name = "RallycrossProps"
		add_child(rx_props)
		rx_props.brick_material = worn_material("brick")
		rx_props.stone_material = worn_material("plaster")
		rx_props.hall_brick_material = worn_material("old_brick")
		rx_props.build(track, def, paper_mat, tod > 0 or changing_light())
		rx_props.set_lamp_level(_lamp_level)
		for sd: Array in rx_props.solids:
			var sp: Vector2 = sd[0]
			var cell := Vector2i(floori(sp.x / 8.0), floori(sp.y / 8.0))
			if not scenery.obstacles.has(cell):
				scenery.obstacles[cell] = []
			scenery.obstacles[cell].append([sp.x, sp.y, float(sd[1]), -1, false, str(sd[2]) if sd.size() > 2 else "rx"])
	weather_parts._make_weather()
	weather_parts._make_ambient()
	Atmosphere.build(self)
	weather_parts._make_birds()
	apply_settings()
	Settings.changed.connect(_on_settings_changed)


## Build physics geometry independently of rendering for route audits.
func build_track_geometry() -> void:
	track.build_stage_route(def, wx.kind)
	CarModel.tyre_kind = _tyre_kind()
	var ep: Dictionary = def.get("elev", {})
	if not track.rx:
		track.build_barriers(int(def["seed"]), def.get("barriers", []))
	track.terrain = Terrain.new()
	var bank_height: float = {"gorge": 8.5, "canyon": 6.4, "alpine": 7.2, "moor": 3.2, "autumn": 4.2, "pinewood": 2.6}.get(def["loc_id"], 0.0)
	track.terrain.build(track, float(ep.get("hills", 10.0)), int(def["seed"]) + 5, 1.0, bank_height, def["loc_id"] in ["meadow", "moor", "pinewood", "autumn"], str(def.get("landform", "")))
	if def.has("coast"):
		var cst: Dictionary = def["coast"]
		var lo := INF
		for e in track.elev:
			lo = minf(lo, e)
		track.terrain.make_coast(track, lo + float(cst["sea"]), float(cst["edge"]), bool(cst.get("beach", false)), int(def["seed"]) + 9)
	if not track.stacked_crossing.is_empty():
		var center: Vector2 = track.stacked_crossing.center
		track.terrain.flatten_disc(center, 14.5, track.road_h(track.stacked_crossing.lower) - 0.20, 11.0)
	var helix_base := INF
	if not track.helix.is_empty():
		# A corkscrew stands on level ground at the height of its lowest turn.
		for hi in range(int(track.helix.i0), int(track.helix.i1) + 1):
			helix_base = minf(helix_base, track.road_h_i(hi))
		track.terrain.flatten_disc(track.helix.center, float(track.helix.R) + 8.0, helix_base - 0.2, 14.0)
	if track.rx:
		track.terrain.conform_to_road(track, 44.0 if bool(def.get("rx", {}).get("stadium", false)) else 0.0, helix_base if not track.helix.is_empty() else INF)
	if not track.helix.is_empty():
		# The embankments of the neighbouring raised road must not spill over the turns: level the footprint again.
		track.terrain.flatten_disc(track.helix.center, float(track.helix.R) + 6.0, helix_base - 0.2, 10.0)
	track.index_watercourses()
	for br in track.bridges:
		if br.get("stacked", false):
			continue
		track.terrain.carve_river(br["a"], br["b"], br["water_y"], br.channel,1.65,not br.dry)
	for f in track.features:
		if f["type"] == "splash":
			var i: int = f["i"]
			var reach := track.nrm[i] * float(f.reach)
			track.terrain.carve_river(track.pts[i] - reach, track.pts[i] + reach, f["water_y"], 3.6, 0.38, true)
	if not track.circuit:
		track.terrain.flatten_disc(roadside.parc_center(), 26.0, track.road_h_i(track.index_at(track.length - StageRoadside.PARC_BACK)) - 0.1)
	for stream in track.watercourses:
		for side: float in [-1.,1.]:
			var end := stream.middle + stream.flow*side*stream.length*.5
			track.terrain.cover_stream_end(track,end,stream.flow,stream.width,stream.level)
	track.add_cliff_barriers()


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)


func _on_settings_changed(key: String) -> void:
	if key == "popups":
		scenery.rebuild_visuals(bool(Settings.g("popups")))
	apply_settings()


## Height below which scenery stays out of the shadow pass (every caster is another draw call in the shadow render).
func _shadow_min_h() -> float:
	var sh := int(Settings.g("shadows"))
	if OS.has_feature("android") and Settings.android_shadow_level() > 0 and int(Settings.data.get("android_casters", 0)) == 1:
		return 1.0e9   # test: no scenery casts
	var base := 0.0 if sh <= 0 else (3.0 if sh == 1 else 1.6)
	# Rain and dusk light is soft and low: only the taller pieces throw a shadow worth its draw call.
	if sh >= 2 and (kind() == "rain" or tod == 1):
		base = 3.0
	return base


func apply_settings() -> void:
	var road_shader := _road_shader()
	if road_mat.shader != road_shader:
		road_mat.shader = road_shader
	_apply_relief()
	var detail := bool(Settings.g("paper_detail"))
	for m in [paper_mat, ground_mat, road_mat]:
		m.set_shader_parameter("fibre_amount", 0.09 if detail else 0.0)
	# Noise-blended variation (rotated second grain, tone patches): off on Low.
	for m in [ground_mat, road_mat]:
		m.set_shader_parameter("variation", 1.0 if Settings.fx_level() >= 1 and not DevArgs.has("--novar") else 0.0)
	road_mat.set_shader_parameter("rings", 1.0 if str(Settings.g("preset")) == "ultra" else 0.0)   # raindrop rings on puddles
	var sh := int(Settings.g("shadows"))
	_sync_key_shadow()
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if sh <= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_apply_shadow_reach()
	if scenery:
		scenery.shadow_min_h = _shadow_min_h()   # applies to chunks built from now on
	apply_haze()
	if _particles:
		_particles.amount = maxi(16, int(_particles.get_meta("base_amount") * float(Settings.g("particles"))))
	if leaf_litter:
		var quality := float(Settings.g("particles"))
		var amount := roundi(lerpf(24.0, 75.0, quality))
		if weather_parts._wind_leaves and weather_parts._wind_leaves.amount != amount:
			weather_parts._wind_leaves.amount = amount
		leaf_litter.configure(quality, float(Settings.g("draw_distance")))


## Which tread the cars run: snow tyres in the snow, road tyres on tarmac, knobbly lugs on everything loose.
func _tyre_kind() -> String:
	var loc := str(def.get("loc_id", ""))
	if str(def.get("weather", "")).contains("snow") or loc in ["taiga"]:
		return "snow"
	if loc in ["harbour", "cliffs", "alpine"] or (track.rx and str(def.get("rx", {}).get("surface", "")) == "tarmac"):
		return "tarmac"
	return "gravel"


func _natural_road() -> bool:
	if not track.rx:
		return true
	var circuit: Dictionary = def.get("rx", {})
	return not circuit.get("stadium", false) and circuit.get("kit", "") != "D"


func _make_materials() -> void:
	var leak: Color = wx["leak"]
	var wrap_v: float = wx["wrap"]
	paper_mat = ShaderMaterial.new()
	paper_mat.shader = paper_shader()
	paper_mat.set_shader_parameter("fibre", fibre_tex())
	paper_mat.set_shader_parameter("leak", leak)
	paper_mat.set_shader_parameter("wrap", wrap_v)
	paper_mat.set_shader_parameter("glow", float(wx["glow"]))
	var pal: Dictionary = def["pal"]
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = recv_safe(GROUND_SHADER)
	ground_mat.set_shader_parameter("noise", noise_tex())
	ground_mat.set_shader_parameter("fibre", fibre_tex())
	ground_mat.set_shader_parameter("leak", leak)
	ground_mat.set_shader_parameter("wrap", wrap_v)
	ground_mat.set_shader_parameter("g0", pal["ground"])
	ground_mat.set_shader_parameter("g1", pal["ground2"])
	ground_mat.set_shader_parameter("sea_y", track.terrain.sea_y if def.has("coast") else -10000.0)
	if not track.chapters.is_empty():
		var gorge: bool = def.loc_id == "gorge"
		ground_mat.set_shader_parameter("chapter_style", 2 if gorge else 1)
		if not gorge:
			ground_mat.set_shader_parameter("chapter_first", track.chapters[0].ink)
			ground_mat.set_shader_parameter("chapter_middle", track.chapters[1].ink)
			ground_mat.set_shader_parameter("chapter_last", track.chapters[2].ink)
	ground_mat.set_shader_parameter("rock_amount", 0.9 if def.has("coast") else 0.55)
	ground_mat.set_shader_parameter("rock", Color(pal["stone"]).lightened(0.25))
	ground_mat.set_shader_parameter("g2", pal["ground3"])
	ground_mat.set_shader_parameter("cloud_tex", preload("res://assets/textures/fx_clouds.png"))
	ground_mat.set_shader_parameter("cloud_amount", 0.0 if wx["kind"] == "rain" else 0.16)
	road_mat = ShaderMaterial.new()
	road_mat.shader = _road_shader()
	road_mat.set_shader_parameter("noise", noise_tex())
	road_mat.set_shader_parameter("fibre", fibre_tex())
	road_mat.set_shader_parameter("leak", leak)
	road_mat.set_shader_parameter("wrap", wrap_v)
	road_mat.set_shader_parameter("road", pal["road"])
	if _natural_road():
		road_mat.set_shader_parameter("verge_col", pal["ground"])
		road_mat.set_shader_parameter("verge_mix", 1.0)
		if str(def["loc_id"]) in ["meadow", "moor", "autumn", "pinewood", "cliffs"]:
			for material in [road_mat, ground_mat]:
				material.set_shader_parameter("verge_grass", pal["f_mid"])
				material.set_shader_parameter("verge_grass_amount", 0.53)
	road_mat.set_shader_parameter("rut", pal["rut"])
	road_mat.set_shader_parameter("edge_col", Color(pal["road"]).lerp(Color(0.24, 0.15, 0.09), 0.7))
	road_mat.set_shader_parameter("wet", 1.0 if wx["kind"] == "rain" else 0.0)
	paper_mat.set_shader_parameter("wet_stone", 1.0 if wx["kind"] == "rain" else 0.0)


## True while the cockpit camera is active: the sun's shadow map is pulled in around the cabin so the wheel, switches, gauges
## and pillar throw crisp contact shadows onto the dash. High shadow quality keeps a second cascade for the road and
## scenery; the single-map Low setting just covers a shorter distance meanwhile.
var cockpit_view := false


func set_cockpit_view(on: bool) -> void:
	cockpit_view = on
	_apply_cockpit_shadow_focus()


var _shadow_far_base := 70.0
var _low_sun := 0.0   # 1 when the sun is near the horizon
const EYE_SHADOW_FAR := 35.0   # m: sun shadow reach in cockpit, bonnet and low views with "eye_shadow_short"


## How far and how softly the sun's shadows fall: a low sun throws longer, softer ones, and the views from the car pull them in.
func _apply_shadow_reach() -> void:
	var soft := Settings.fx_level() >= 1
	key_light.shadow_blur = lerpf(1.6, 3.4, _low_sun) if soft else 1.6
	var shade_far := 48.0 if int(Settings.g("shadows")) <= 1 else 75.0
	_shadow_far_base = lerpf(shade_far, shade_far * 1.6, _low_sun) if soft else shade_far
	_apply_cockpit_shadow_focus()


func _apply_cockpit_shadow_focus() -> void:
	if key_light == null:
		return
	var eye := cockpit_view or _bonnet
	key_light.directional_shadow_max_distance = minf(_shadow_far_base, EYE_SHADOW_FAR) if eye and bool(Settings.g("eye_shadow_short")) else _shadow_far_base
	if key_light.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL:
		if cockpit_view:
			key_light.directional_shadow_max_distance = 9.0
	else:
		key_light.directional_shadow_split_1 = 0.04 if cockpit_view else 0.1
	if cockpit_view:
		key_light.shadow_blur = minf(key_light.shadow_blur, 1.0)


func _make_lights() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	add_child(we)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	_sky_mat = sky_mat
	sky_mat.set_shader_parameter("layers", Settings.fx_level() + 1)
	var stormy := kind() == "rain"
	sky_mat.set_shader_parameter("cover", 0.34 if stormy else 0.54)
	sky_mat.set_shader_parameter("storm", 1.0 if stormy else 0.0)
	var wind_dir := float(def.seed % 360) * PI / 180.0
	var wind_speed := 0.030 if stormy else 0.013
	sky_mat.set_shader_parameter("wind", Vector2(cos(wind_dir), sin(wind_dir)) * wind_speed)
	sky_mat.set_shader_parameter("peaks", def.loc_id in ["gorge", "alpine", "canyon"])
	sky_mat.set_shader_parameter("snowcaps", def.loc_id == "alpine")
	sky_mat.set_shader_parameter("offset", Vector2(float(def.seed % 197) / 197.0, float(def.loc) * 0.08))
	sky_mat.set_shader_parameter("paper_noise", noise_tex())
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	if changing_light():
		env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
		env.sky.radiance_size = Sky.RADIANCE_SIZE_64

	key_light = DirectionalLight3D.new()
	key_light.shadow_enabled = not Settings.no_shadow_lights()
	key_light.directional_shadow_blend_splits = true   # no visible seam where the shadow cascades meet
	key_light.shadow_blur = 1.6
	key_light.shadow_bias = 0.04
	key_light.shadow_normal_bias = 1.2
	key_light.directional_shadow_max_distance = 70.0
	key_light.directional_shadow_fade_start = 0.85
	key_light.layers = RenderLayers.SUN_LAYER
	add_child(key_light)
	fill_light = DirectionalLight3D.new()
	fill_light.shadow_enabled = false
	add_child(fill_light)
	_apply_lighting(_from_phase)


## Fixed lamps that are far from the racing camera drop out entirely. The phone renderer lights each frame with at most 32 lights and
## each surface with at most 8, so a night stadium full of floodlights could crowd the car's own headlamps off the road.
static func fade_far_light(lamp: Light3D, begin := 70.0, length := 18.0) -> void:
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = begin
	lamp.distance_fade_length = length
	_fixture_lights.append(lamp)


## Every fixed lamp in the stage (floodlights, street lamps, arch and tunnel lamps). Only the few nearest the car are allowed to
## light the scenery at any moment (see _budget_fixture_lights), so the car's own headlamps always have a slot.
static var _fixture_lights: Array = []
const FIXTURE_BUDGET := 4   # fixed lamps that may light the world at once; the car's lamps use the rest of the 12 per surface
const ALL_LAYERS := 0xFFFFF
const GROUND_LAYER := 1 << 16   # road and terrain: with "lamps_road_only" the fixed lamps light only these (one extra pass each, not one per prop)


# Distances stay sorted and bounded. Return the same insertion index for the
# paired fixture or reflection position, or -1 when it would fall outside the budget.
static func _nearest_slot(distances: PackedFloat64Array, d: float, limit: int) -> int:
	var slot := distances.size()
	while slot > 0 and distances[slot - 1] > d:
		slot -= 1
	if slot >= limit:
		return -1
	if distances.size() == limit:
		distances.resize(limit - 1)
	distances.insert(slot, d)
	return slot


func _budget_fixture_lights(focus: Vector3) -> void:
	# Compact streamed-out fixtures in place. Keep just the four best distances instead
	# of allocating and sorting a pair for every lamp around the circuit.
	var count := 0
	var enabled := bool(Settings.g("scene_lights"))
	var lit_mask := GROUND_LAYER if bool(Settings.g("lamps_road_only")) else ALL_LAYERS
	var nearest: Array[Light3D] = []
	var distances := PackedFloat64Array()
	for item: Variant in _fixture_lights:
		if not is_instance_valid(item):
			continue
		var lamp := item as Light3D
		if not lamp.is_inside_tree():
			continue
		_fixture_lights[count] = lamp
		count += 1
		if enabled and lamp.has_meta("budget_hidden"):
			lamp.visible = true
			lamp.remove_meta("budget_hidden")
		if not enabled or not lamp.is_visible_in_tree() or (lamp.light_energy <= 0.01 and not _lamp_fades.has(lamp)):
			continue
		var d := lamp.global_position.distance_squared_to(focus)
		if lamp.light_cull_mask != 0:
			d *= 0.6 # Keep incumbents until another lamp is clearly closer.
		var slot := _nearest_slot(distances, d, FIXTURE_BUDGET)
		if slot >= 0:
			if nearest.size() == FIXTURE_BUDGET:
				nearest.pop_back()
			nearest.insert(slot, lamp)
	_fixture_lights.resize(count)
	for l: Light3D in _fixture_lights:
		var want := lit_mask if nearest.has(l) else 0
		if not enabled:
			if l.visible:
				l.set_meta("budget_hidden", true)
				l.visible = false
			l.light_cull_mask = 0
			if _lamp_fades.has(l):
				l.light_energy = float(_lamp_fades[l][0])
				_lamp_fades.erase(l)
			continue
		var is_new := not l.has_meta("budgeted")
		if is_new:
			l.set_meta("budgeted", true)
		if l.light_cull_mask == want:
			if want != 0 and _lamp_fades.has(l):
				var fade: Array = _lamp_fades[l]
				if not bool(fade[2]):
					# Reverse from the current brightness, including when the last chunk unloads.
					fade[1] = 1.0 - float(fade[1])
					fade[2] = true
			continue
		var fading: Array = _lamp_fades.get(l, [])
		if is_new or (l.light_energy <= 0.01 and fading.is_empty()):
			l.light_cull_mask = want   # nothing visible to fade: a lamp's first sort, or a lamp that is off anyway
		elif want == 0:
			if fading.is_empty():
				_lamp_fades[l] = [l.light_energy, 0.0, false]
			elif bool(fading[2]):
				# Still brightening when it dropped out of the budget: turn round from where it is.
				fading[1] = 1.0 - clampf(float(fading[1]), 0.0, 1.0)
				fading[2] = false
		else:
			l.light_cull_mask = want
			_lamp_fades[l] = [l.light_energy, 0.0, true]
			l.light_energy = 0.0


## Lamps change in and out of the budget over a short fade, so the light on the road and props does not snap on or off as the car
## passes. The cull mask only changes once a dimming lamp is fully dark.
static var _lamp_fades := {}   # Light3D -> [rated energy, progress 0..1, brightening]
const LAMP_FADE_TIME := 0.4


# Daylight and flicker change the target energy, not the current point in a fade.
static func set_fixture_energy(lamp: Light3D, energy: float) -> void:
	if _lamp_fades.has(lamp):
		_lamp_fades[lamp][0] = energy
	else:
		lamp.light_energy = energy


func _lamp_fade_step(dt: float) -> void:
	if _lamp_fades.is_empty():
		return
	for key: Variant in _lamp_fades.keys():
		if not is_instance_valid(key):
			_lamp_fades.erase(key)   # the stage was rebuilt and this lamp freed
			continue
		var l := key as Light3D
		var f: Array = _lamp_fades[key]
		f[1] = float(f[1]) + dt / LAMP_FADE_TIME
		var k := clampf(float(f[1]), 0.0, 1.0)
		var up := bool(f[2])
		l.light_energy = float(f[0]) * (k if up else 1.0 - k)
		if k >= 1.0:
			if not up:
				l.light_cull_mask = 0
				l.light_energy = float(f[0])
			_lamp_fades.erase(key)


## Fixed local lights fade out beyond the racing camera. Only nearby lights
## use shadow maps on desktop High/Ultra. Keep the Android caster guard.
static func configure_local_light(lamp: Light3D) -> void:
	_fixture_lights.append(lamp)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 70.
	lamp.distance_fade_length = 18.
	lamp.distance_fade_shadow = 22.
	lamp.shadow_enabled = int(Settings.g("shadows")) >= 2 and not OS.has_feature("android") and not DevArgs.has("--phonelike") and not Settings.no_shadow_lights()
	lamp.shadow_opacity = .68


func _cache_lamp_heads() -> void:
	if _head_cache.is_empty():
		if rx_props:
			_head_cache.append_array(rx_props.lamp_heads)
		if scenery:
			_head_cache.append_array(scenery.lamp_heads())
		if _head_cache.is_empty():
			_head_cache.append(Vector3(0, -1000, 0))


## Rain at dusk or night: feed the nearest lamp heads to the road so they mirror in the wet surface.
func _update_wet_reflections(focus: Vector3) -> void:
	if kind() != "rain" or _lamp_level < 0.3 or Settings.fx_level() < 2:
		road_mat.set_shader_parameter("refl", 0.0)
		return
	_cache_lamp_heads()
	var distances := PackedFloat64Array()
	var pts := PackedVector3Array()
	for h in _head_cache:
		var d := Vector2(h.x - focus.x, h.z - focus.z).length_squared()
		if d >= 90000.0:
			continue
		var slot := _nearest_slot(distances, d, 8)
		if slot >= 0:
			if pts.size() == 8:
				pts.resize(7)
			pts.insert(slot, h)
	if DevArgs.has("--lamptest"):   # dev: eight invented lamps around the car, to see the wet-road streaks
		pts.clear()
		for k in 8:
			var ang := float(k) * 0.785 + 0.3
			pts.append(focus + Vector3(cos(ang), 0.0, sin(ang)) * (22.0 + 14.0 * float(k % 2)) + Vector3(0, 5.0, 0))
	var n := pts.size()
	while pts.size() < 8:
		pts.append(Vector3.ZERO)
	var sodium: bool = def.loc_id in ["harbour","cliffs","canyon"]
	road_mat.set_shader_parameter("lamp_tint",Color("#daeaff") if rx_props else Color("#ffa850") if sodium else Color("#ffd9a8"))
	road_mat.set_shader_parameter("lamp_pts", pts)
	road_mat.set_shader_parameter("lamp_n", n)
	road_mat.set_shader_parameter("refl", _lamp_level if n > 0 else 0.0)
	road_mat.set_shader_parameter("streak", 1.0 if str(Settings.g("preset")) == "ultra" else 0.0)


## --- Weather that turns mid-stage: a dry stage clouds over and rain moves in ------------------------------------------
signal weather_turning
var turn_enabled := false
var weather_t := 0.0                # 0 dry .. 1 raining
var _turn_len := 0.0
var _turn_wait := 0.0
const TURN_EVERY := 0.1             # seconds between steps of the change
var _dry_presets: Array = []
var _rain_presets: Array = []
var _rain_built := false
var _rain_amt_step := -1


var _to_rain := true
var rain_amount := 0.0              # how hard it is raining right now (0..1), whichever way the weather is turning


func enable_turn() -> void:
	if turn_enabled or (kind() != "dry" and kind() != "rain"):
		return
	turn_enabled = true
	_to_rain = kind() == "dry"
	var from_name: String = str(def.weather)
	var to_name := "rain_overcast" if _to_rain else "dry_day"
	_dry_presets = _light_presets.duplicate(true)
	_rain_presets = [Catalog.lighting(to_name, 0), Catalog.lighting(to_name, 1), Catalog.lighting(to_name, 2)]
	if _moves or _lighting_mode == Catalog.DAWN:
		_rain_presets[1].elev = 9.0
	rain_amount = 0.0 if _to_rain else 1.0
	_rain_built = not _to_rain          # clearing starts with the rain already falling


## True when the change in progress is rain moving in; false when it is clearing.
func turning_to_rain() -> bool:
	return _to_rain


## Start the change; `seconds` is how long the sky takes to turn.
func begin_turn(seconds: float) -> void:
	if turn_enabled and _turn_len <= 0.0:
		_turn_len = seconds
		weather_turning.emit()


static func _blend_preset(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := a.duplicate()
	for k in a.keys():
		var va: Variant = a[k]
		var vb: Variant = b.get(k, va)
		if va is float or va is int:
			out[k] = lerpf(float(va), float(vb), t)
		elif va is Color or va is Vector3:
			out[k] = va.lerp(vb, t)
		elif t > 0.5:
			out[k] = vb
	return out


func _update_turn(dt: float) -> void:
	if _turn_len <= 0.0 or weather_t >= 1.0:
		return
	weather_t = minf(1.0, weather_t + dt / _turn_len)
	# The sky takes half a minute to turn, and each step copies the light to every car and prop material: ten steps a second is plenty.
	_turn_wait -= dt
	if _turn_wait > 0.0 and weather_t < 1.0:
		return
	_turn_wait = TURN_EVERY
	for i in 3:
		_light_presets[i] = _blend_preset(_dry_presets[i], _rain_presets[i], weather_t)
	rain_amount = weather_t if _to_rain else 1.0 - weather_t
	if _to_rain:
		wx["kind"] = "rain" if weather_t > 0.45 else "dry"
		wx["particles"] = "rain" if weather_t > 0.15 else ""
	else:
		wx["kind"] = "dry" if weather_t > 0.55 else "rain"
		wx["particles"] = "rain" if weather_t < 0.85 else ""
	wx["grip"] = lerpf(float(_dry_presets[tod]["grip"]), float(_rain_presets[tod]["grip"]), weather_t)
	_apply_lighting(_cur_phase)
	road_mat.set_shader_parameter("wet", rain_amount)
	_apply_wear_tint()
	_sync_patch_mats()
	for wm: ShaderMaterial in _water_mats:
		wm.set_shader_parameter("rain_k", rain_amount)
	paper_mat.set_shader_parameter("wet_stone", rain_amount)
	var want_rain: bool = wx["particles"] == "rain"
	if want_rain and not _rain_built:
		_rain_built = true
		weather_parts._make_weather(true)
		_rain_amt_step = -1
	elif not want_rain and _rain_built and not _to_rain:
		_rain_built = false
		_particles = null
		weather_parts._make_weather(true)       # the rain has stopped: take the streaks away
	if _particles != null:
		var step := int(clampf(rain_amount, 0.1, 1.0) * 8.0)
		if step != _rain_amt_step:
			_rain_amt_step = step
			_particles.amount = maxi(16, int(float(_particles.get_meta("base_amount")) * float(Settings.g("particles")) * (float(step) / 8.0)))


## Dev: jump straight to a point in the change.
func dev_turn(t: float) -> void:
	enable_turn()
	_turn_len = 1.0e9   # held there: the change does not carry on
	weather_t = clampf(t, 0.0, 0.999)
	_turn_wait = 0.0
	_update_turn(0.0)


## Weathering (rust, moss, grime streaks baked into the props) takes a tint from the stage: warm and orange in the desert,
## cold and blue-grey in snow, green and damp in forest and moor, salty and pale on the coast, and darker when it rains.
func _apply_wear_tint() -> void:
	if paper_mat == null or wx.is_empty():
		return
	var id := str(def.get("loc_id", ""))
	var t := Vector3(1, 1, 1)
	if kind() == "snow":
		t = Vector3(0.86, 0.93, 1.04)
	elif id in ["canyon", "arena"] or str(def.get("id", "")).begins_with("sandstone"):
		t = Vector3(1.18, 0.96, 0.76)
	elif id in ["pinewood", "moor", "taiga", "lakes", "autumn"]:
		t = Vector3(0.88, 1.06, 0.86)
	elif id in ["harbour", "cliffs"]:
		t = Vector3(0.95, 1.0, 1.06)
	if kind() == "rain":
		t *= 0.82
	paper_mat.set_shader_parameter("wear_tint", t)


func _uses_tarmac_base() -> bool:
	var rx: Dictionary = def.get("rx", {})
	return str(def.get("loc_id", "")) in ["harbour", "alpine", "cliffs"] or (
		track.rx and (bool(rx.get("stadium", false)) or rx.get("surface", "") == "tarmac"))


## Baked relief maps (tools/blender/make_relief.py): lit bumps on the road and the ground, Medium effects and up; parallax on High and Ultra.
func _apply_road_relief(on: float) -> void:
	var tar: bool = _uses_tarmac_base()
	var rtex := "res://assets/textures/subcraft_fine_tarmac.png" if tar else "res://assets/textures/relief_gravel.png"
	var have := on > 0.0 and ResourceLoader.exists(rtex) and not DevArgs.has("--norelieftex")
	if have:
		road_mat.set_shader_parameter("relief_tex", load(rtex))
	var mud_tex := "res://assets/textures/relief_mud.png"
	var have_mud := have and not tar and ResourceLoader.exists(mud_tex)
	if have_mud:
		road_mat.set_shader_parameter("mud_relief_tex", load(mud_tex))
	road_mat.set_shader_parameter("mud_relief_k", 1.0 if have_mud else 0.0)
	var clay_tex := "res://assets/textures/subcraft_clay.png"
	var have_clay := have_mud and ResourceLoader.exists(clay_tex)
	road_mat.set_shader_parameter("clay_enabled", 1.0 if have_clay else 0.0)
	if have_clay:
		road_mat.set_shader_parameter("clay_maps", load(clay_tex))
	var road_strength := 0.28 if kind() == "snow" else (0.7 if tar else 0.63)
	road_mat.set_shader_parameter("relief_k", road_strength if have else 0.0)
	road_mat.set_shader_parameter("parallax", 1.0 if Settings.fx_level() >= 2 else 0.0)
	var ground_tex := "res://assets/textures/relief_sand.png" if str(def.get("loc_id", "")) in ["canyon", "arena"] or str(def.get("id", "")).begins_with("sandstone") else "res://assets/textures/relief_dirt.png"
	var ghave := on > 0.0 and ResourceLoader.exists(ground_tex) and not DevArgs.has("--norelieftex")
	if ghave:
		ground_mat.set_shader_parameter("relief_tex", load(ground_tex))
	ground_mat.set_shader_parameter("relief_k", 0.35 if ghave else 0.0)
	for pm in patch_mats:
		# Each sector gets the relief of its own material: clods and cracks in mud, pebbles in gravel, grain on bare road.
		var pk := int(pm.get_shader_parameter("kind"))
		var ptex: String = ["relief_gravel", "subcraft_clay", "relief_mud", "", "subcraft_fine_tarmac"][clampi(pk, 0, 4)]
		if pm.has_meta("fine_gravel"):
			ptex = "subcraft_fine_gravel"
		var pstrength: float = [0.8, 0.95, 0.3, 0.0, 0.7][clampi(pk, 0, 4)]
		if pk == 6:
			ptex = "relief_sand"
			pstrength = 0.3
		pm.set_shader_parameter("mud_parallax", 1.0 if pk == 1 and Settings.fx_level() >= 2 else 0.0)
		if on > 0.0 and ptex != "" and not DevArgs.has("--norelieftex") and ResourceLoader.exists("res://assets/textures/%s.png" % ptex):
			pm.set_shader_parameter("relief_tex", load("res://assets/textures/%s.png" % ptex))
			pm.set_shader_parameter("relief_k", pstrength)
		else:
			pm.set_shader_parameter("relief_k", 0.0)
	_sync_patch_mats()


## Fixed-pattern surface relief: roof tiles, brick, plank edges, tarmac grain, gravel, plough lines, rock strata.
func _apply_relief() -> void:
	var on := 1.0 if bool(Settings.g("relief")) and Settings.fx_level() >= 1 else 0.0
	if paper_mat == null or road_mat == null or ground_mat == null:
		return
	paper_mat.set_shader_parameter("relief", on)
	paper_mat.set_shader_parameter("car_relief", on)   # (read only by the car copy of this material)
	paper_mat.set_shader_parameter("roof_lin", Vector3(PaperKit.lin(Color(def["pal"]["roof"])).r, PaperKit.lin(Color(def["pal"]["roof"])).g, PaperKit.lin(Color(def["pal"]["roof"])).b) if def.has("pal") and def["pal"].has("roof") else Vector3(0.45, 0.09, 0.04))
	if def.has("pal") and def["pal"].has("wall"):
		var wl := PaperKit.lin(Color(def["pal"]["wall"]))
		paper_mat.set_shader_parameter("wall_lin", Vector3(wl.r, wl.g, wl.b))
	# Baked surface prints (tools/blender/make_textures.py), on from Medium effects up.
	var surf_on := 1.0 if Settings.fx_level() >= 1 and not DevArgs.has("--nosurf") else 0.0
	if surf_on > 0.0 and ResourceLoader.exists("res://assets/textures/surf_road.png"):
		road_mat.set_shader_parameter("surf_tex", load("res://assets/textures/surf_road.png"))
		road_mat.set_shader_parameter("decal_tex", load("res://assets/textures/fx_roaddecals.png"))
		ground_mat.set_shader_parameter("surf_tex", load("res://assets/textures/surf_ground.png"))
	else:
		surf_on = 0.0
	road_mat.set_shader_parameter("surf_amount", surf_on)
	_sync_patch_mats()
	ground_mat.set_shader_parameter("surf_amount", surf_on)
	road_mat.set_shader_parameter("relief", on)
	_apply_road_relief(1.0 if Settings.fx_level() >= 1 else 0.0)
	_apply_wear_tint()
	road_mat.set_shader_parameter("tarmac", 1.0 if _uses_tarmac_base() else 0.0)
	ground_mat.set_shader_parameter("relief", on)
	ground_mat.set_shader_parameter("plough", 1.0 if str(def.get("loc_id", "")) in ["meadow", "autumn"] else 0.0)
	for vm: ShaderMaterial in _variants.values():
		vm.set_shader_parameter("relief", on)
		vm.set_shader_parameter("roof_lin", paper_mat.get_shader_parameter("roof_lin"))
		vm.set_shader_parameter("wall_lin", paper_mat.get_shader_parameter("wall_lin"))
	if scenery:
		scenery.update_detail("relief", on)
		scenery.update_detail("roof_lin", paper_mat.get_shader_parameter("roof_lin"))
		scenery.update_detail("wall_lin", paper_mat.get_shader_parameter("wall_lin"))
	var paint := float(Settings.g("car_gloss"))   # clear-coat sheen on car paint: 0 off, 0.5 subtle, 1 full (Ultra default); dev flag --carpaint=<n>
	paper_mat.set_shader_parameter("car_paint", paint)
	paper_mat.set_shader_parameter("edge_sheen", 1.0 if bool(Settings.g("edge_sheen")) and Settings.fx_level() >= 2 else 0.0)
	if _car_mat != null:
		_car_mat.set_shader_parameter("relief", on)
		_car_mat.set_shader_parameter("car_relief", on)
		_car_mat.set_shader_parameter("car_paint", paint)


var _reflecting_tails := false


## The player's tail lamps for the wet-road reflection (only used on rain stages in low light).
func set_tails(car: Car, brake: float) -> void:
	var dark := maxf(_lamp_level, 0.35 if tod > 0 else 0.0)
	if kind() != "rain" or dark < 0.05 or Settings.fx_level() < 1 or car == null:
		if _reflecting_tails:
			road_mat.set_shader_parameter("tail_k", 0.0)
			_reflecting_tails = false
		return
	_reflecting_tails = true
	var f3 := car.fwd3()
	var r3 := Vector3(f3.z, 0.0, -f3.x)
	var base := car.global_position - f3 * car.half_len + Vector3(0.0, 0.85, 0.0)
	road_mat.set_shader_parameter("tail_pts", PackedVector3Array([base + r3 * 0.6, base - r3 * 0.6]))
	road_mat.set_shader_parameter("tail_k", dark * (0.5 + 0.5 * clampf(brake, 0.0, 1.0)))


func changing_light() -> bool:
	return _moves


## How hard the cars' own lamps should run right now. A stage whose light moves follows the sky; a fixed dusk or night stage
## has its lamps simply on at full strength (and fixed daylight has them off).
func car_lamp_level() -> float:
	if _moves:
		return headlight_level
	return 1.0 if wx.get("headlights", false) else 0.0


## Advance the sky with completed course distance, so a retry starts at the
## same light and backing up or resetting cannot roll the sky back.
func advance_lighting(station: float) -> bool:
	if not changing_light():
		return false
	var progress := clampf(inverse_lerp(track.start_s, track.finish_s, station) / 0.94, 0.0, 1.0)
	var next := floorf(progress * 180.0) / 180.0
	if next <= _light_progress:
		return false
	_light_progress = next
	var journey := lerpf(_from_phase, _to_phase, next)
	_apply_lighting(journey)
	return true


func _sky_colors(index: int) -> Array[Color]:
	var stormy := kind() == "rain"
	if index == 2:
		return [Color("#2c3a66"), Color("#070c24"), Color("#3a4468")]
	if index == 1:
		if _morning:
			# Dawn: a cooler, paler sky than dusk, peach at the horizon and blue-grey overhead.
			if stormy:
				return [Color("#cbb2a4"), Color("#5f6684"), Color("#858592")]
			return [Color("#f6c8a2"), Color("#6c84b4"), Color("#d6b2b4")]
		if stormy:
			return [Color("#c9967c"), Color("#5a5878"), Color("#7e7886")]
		return [Color("#f3a46c"), Color("#5f5c94"), Color("#b98a98")]
	match kind():
		"rain": return [Color("#aab6b6"), Color("#566878"), Color("#7e8b92")]
		"snow": return [Color("#e3e7ed"), Color("#8499b8"), Color("#f4f1ea")]
	if def.loc_id in ["cliffs","harbour","lakes","alpine","taiga"]:
		return [Color("#c1d7df"),Color("#477faa"),Color("#f3f5f6")]
	if def.loc_id in ["gorge","canyon","arena"] or def.get("rx",{}).get("kit","") == "C":
		return [Color("#ead5b8"),Color("#5189af"),Color("#fff1df")]
	return [Color("#d3dfdf"), Color("#5388b8"), Color("#fff8eb")]


func _apply_lighting(phase: float) -> void:
	_cur_phase = phase
	var lower := mini(floori(phase), 1)
	var mix_amount := smoothstep(0.0, 1.0, phase - lower)
	var left: Dictionary = _light_presets[lower]
	var right: Dictionary = _light_presets[lower + 1]
	for key: String in ["key", "fill", "amb", "leak", "vig_col", "tint"]:
		wx[key] = left[key].lerp(right[key], mix_amount)
	for key: String in ["key_e", "fill_e", "amb_e", "wrap", "glow", "vig", "contrast", "exposure", "sat", "green_pull"]:
		wx[key] = lerpf(left[key], right[key], mix_amount)

	# The low sun must not wash the picture out: exposure eases down as the sky warms, and the haze is capped.
	wx["exposure"] = float(wx["exposure"]) * (1.0 - 0.16 * sin(clampf(phase, 0.0, 2.0) * PI * 0.5) * (1.0 - smoothstep(1.0, 2.0, phase)))
	var altitude := lerpf(left.elev, right.elev, mix_amount)
	var azimuth := lerpf(left.azim, right.azim, mix_amount)
	var sun := _sky_direction(altitude, azimuth)
	var darkness := smoothstep(1.0, 2.0, phase)
	# Soft bounce from the lit stands, including during weather transitions.
	if track and track.rx and def.rx.get("stadium", false):
		wx.amb = Color(wx.amb).lerp(Color("#c4d3ef"), darkness * .82)
		wx.amb_e = lerpf(wx.amb_e, .58, darkness)
	var sky_mat := env.sky.sky_material as ShaderMaterial
	var warm := _sky_colors(lower)
	var cool := _sky_colors(lower + 1)
	var horizon := warm[0].lerp(cool[0], mix_amount)
	sky_mat.set_shader_parameter("horizon", horizon)
	sky_mat.set_shader_parameter("zenith", warm[1].lerp(cool[1], mix_amount))
	sky_mat.set_shader_parameter("cloud_ink", warm[2].lerp(cool[2], mix_amount))
	var glow := sin(clampf(phase, 0.0, 2.0) * PI * 0.5)
	var stormy := kind() == "rain"
	var zen: Color = warm[1].lerp(cool[1], mix_amount)
	var mid_col := horizon.lerp(zen, 0.45).lerp(Color("#d98a92"), glow * 0.32 * (0.35 if stormy else 1.0))
	sky_mat.set_shader_parameter("mid_ink", mid_col)
	road_mat.set_shader_parameter("sky_tint", horizon.lerp(zen, 0.3))
	paper_mat.set_shader_parameter("rim_color", horizon.lerp(Color.WHITE, 0.35))
	var glazing := CarModel._glass_material()
	glazing.set_shader_parameter("horizon", horizon)
	glazing.set_shader_parameter("zenith", zen)
	paper_mat.set_shader_parameter("glass_horizon", horizon)
	paper_mat.set_shader_parameter("glass_zenith", zen)
	paper_mat.set_shader_parameter("glass_night", darkness)
	sky_mat.set_shader_parameter("glow_amount", minf(glow, 0.7))
	sky_mat.set_shader_parameter("glow_ink", Color("#ffd8ac").lerp(Color("#ff9c78") if _morning else Color("#ff6a38"), glow))
	sky_mat.set_shader_parameter("moon_ink", Color("#d4e0ff"))
	sky_mat.set_shader_parameter("light_dir", _sky_direction(lerpf(altitude, -6.0, darkness), azimuth))
	sky_mat.set_shader_parameter("moon_dir", _sky_direction(_light_presets[2].elev, azimuth))
	sky_mat.set_shader_parameter("light_ink", Color("#fff2d1").lerp(Color("#ffa660"), smoothstep(0.0, 1.0, phase)))
	sky_mat.set_shader_parameter("night_amount", darkness)

	env.fog_light_color = horizon.darkened(0.14 * glow)   # a warm veil, not a white one
	if _winter > 0.0:
		call_deferred("_tint_winter")
	env.ambient_light_color = wx.amb
	env.ambient_light_energy = float(wx.amb_e) * 0.95
	key_light.basis = Basis.looking_at(-sun, Vector3.UP if absf(sun.y) < 0.99 else Vector3.FORWARD)
	paper_mat.set_shader_parameter("sun_to", sun)
	paper_mat.set_shader_parameter("backlit", (0.45 + 0.55 * glow) * (1.0 - darkness) if bool(Settings.g("backlit")) and Settings.fx_level() >= 1 else 0.0)
	paper_mat.set_shader_parameter("sun_tint", Color(wx.key).lerp(Color("#ff9a50"), glow * 0.5))
	key_light.light_color = wx.key
	key_light.light_energy = float(wx.key_e) * 0.6
	_low_sun = 1.0 - smoothstep(10.0, 40.0, altitude)
	_apply_shadow_reach()
	fill_light.light_color = wx.fill
	fill_light.light_energy = float(wx.fill_e) * 1.7
	for material in [paper_mat, ground_mat, road_mat]:
		material.set_shader_parameter("leak", wx.leak)
		material.set_shader_parameter("wrap", wx.wrap)
	_sync_patch_mats()
	paper_mat.set_shader_parameter("glow", wx.glow)
	headlight_level = 0.34 * smoothstep(0.42, 1.0, phase) + 0.66 * darkness
	_lamp_level = smoothstep(0.45, 1.26, phase)
	if scenery:
		scenery.lamp_level = _lamp_level
		scenery.update_detail("leak", wx.leak)
		scenery.update_detail("wrap", wx.wrap)
		scenery.update_detail("glow", wx.glow)
		scenery.update_detail("glass_night", darkness)
	for vm: ShaderMaterial in _variants.values():
		vm.set_shader_parameter("leak", wx.leak)
		vm.set_shader_parameter("wrap", wx.wrap)
		vm.set_shader_parameter("glow", wx.glow)
		vm.set_shader_parameter("glass_night", darkness)
	_sync_car_mat()
	if rx_props:
		rx_props.set_lamp_level(_lamp_level)
	if env != null and _morning:
		apply_haze()
	_sync_key_shadow()
	_sync_glitter()


## Sparkles on the sea follow the sun by day and the moon at night, and fade with cloud.
func _sync_glitter() -> void:
	if _sea_mat == null or key_light == null:
		return
	var night := tod == 2 or _cur_phase > 1.3
	var dir: Vector3 = key_light.global_basis.z if not night else (_sky_mat.get_shader_parameter("moon_dir") if _sky_mat != null else Vector3(0.3, 0.6, -0.5))
	_sea_mat.set_shader_parameter("glint_dir", dir)
	_sea_mat.set_shader_parameter("glint_col", Color(0.82, 0.88, 1.0) if night else Color(1.0, 0.92, 0.74))
	_sea_mat.set_shader_parameter("glitter", 0.0 if kind() != "dry" else (0.55 if night else 1.0))


## The moon is too dim to show a shadow, so at deep night the key light's shadow pass is skipped (it costs a full extra
## render of the scene; the car's headlights keep their own shadows).
func _sync_key_shadow() -> void:
	if key_light != null:
		key_light.shadow_enabled = int(Settings.g("shadows")) > 0 and key_light.light_energy > 0.16 and not Settings.no_shadow_lights()


func _sky_direction(elevation: float, azimuth: float) -> Vector3:
	var el := deg_to_rad(elevation)
	var az := deg_to_rad(azimuth)
	return Vector3(cos(el) * sin(az), sin(el), cos(el) * cos(az))


func _make_ground() -> void:
	var holder := Node3D.new()
	holder.name = "Terrain"
	add_child(holder)
	track.terrain.build_meshes(holder, ground_mat, 28, track)
	for g: Node in holder.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).layers |= GROUND_LAYER
	# A wide base sheet far below, so high views never see past the landscape edge.
	var b = track.bounds().grow(900.0)
	var pm := PlaneMesh.new()
	pm.size = b.size
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = ground_mat
	terrain_cast(mi)
	mi.position = Vector3(b.get_center().x, track.terrain.min_h - 3.0, b.get_center().y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if coast.is_coastal():
		# The sea: a flat sheet out to the horizon, edged with paper surf where it meets the land.
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/water.gdshader")
		sm.set_shader_parameter("paper_tint", coast.sea_color())
		sm.set_shader_parameter("rain_k", 1.0 if kind() == "rain" else 0.0)
		_water_mats.append(sm)
		_sea_mat = sm
		var sea := MeshInstance3D.new()
		var sp := PlaneMesh.new()
		sp.size = b.size * 3.0
		sea.mesh = sp
		sea.material_override = sm
		sea.position = Vector3(b.get_center().x, track.terrain.sea_y, b.get_center().y)
		sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sea)
		coast._make_coast_dressing()


var _wear: Array = []   # [lap needed, MeshInstance3D] grooves that darken as laps pass


## Circuits: the racing grooves in loose sectors get darker and wider lap by lap.
func set_lap_wear(lap: int) -> void:
	for w: Array in _wear:
		(w[1] as MeshInstance3D).visible = lap >= int(w[0])


## Surface sectors laid over the road (mud, gravel, snow, ice, clay ...) share road_patch.gdshader: alpha-blended with a ragged
## fringe and the road's own baked grain. One material per kind of surface, all kept in step with the road material.
var patch_mats: Array[ShaderMaterial] = []
var _patch_by_kind := {}


func _patch_kind_id(kind_name: String) -> float:
	match kind_name:
		"mud", "clay", "dirt":
			return 1.0
		"deep snow", "snow":
			return 2.0
		"ice":
			return 3.0
		"bare road":
			return 4.0
		"sand":
			return 6.0
	return 0.0


# Fine gravel shares the gravel shader branch, with its own baked tile.
func _patch_material_key(kind_name: String) -> int:
	return 5 if kind_name == "fine_gravel" else int(_patch_kind_id(kind_name))


func patch_material(kind_name: String) -> ShaderMaterial:
	var id := _patch_kind_id(kind_name)
	var key := _patch_material_key(kind_name)
	if not _patch_by_kind.has(key):
		var m := ShaderMaterial.new()
		m.shader = recv_safe(preload("res://shaders/road_patch.gdshader"))
		m.set_shader_parameter("noise", noise_tex())
		m.set_shader_parameter("kind", id)
		if kind_name == "fine_gravel":
			m.set_meta("fine_gravel", true)
		m.render_priority = 1   # always after the road: on Ultra rain the road reads the screen and is sorted with the transparent things
		_patch_by_kind[key] = m
		patch_mats.append(m)
		_sync_patch_mats()
		_apply_road_relief(1.0 if Settings.fx_level() >= 1 else 0.0)
	return _patch_by_kind[key]


func _sync_patch_mats() -> void:
	if road_mat == null:
		return
	for m in patch_mats:
		for nm in ["leak", "wrap", "wet", "surf_tex", "surf_amount"]:
			m.set_shader_parameter(nm, road_mat.get_shader_parameter(nm))
		m.set_shader_parameter("raggedness", 1.0 if Settings.fx_level() >= 1 else 0.0)
		m.set_shader_parameter("dbg", int(Settings.g("patch_debug")))


var _bonnet := false


## The cockpit's own copy: the same, but with the sun's shadows mostly washed out so dial rings stop flickering.
var _cockpit_mat: ShaderMaterial


func cockpit_material() -> ShaderMaterial:
	if _cockpit_mat == null:
		_cockpit_mat = car_material().duplicate() as ShaderMaterial
		_cockpit_mat.set_shader_parameter("rub_extent",Vector4.ZERO)
	_sync_car_mat()
	return _cockpit_mat


var _rival_materials: Array[ShaderMaterial] = []


func rival_material() -> ShaderMaterial:
	var mat := car_material().duplicate() as ShaderMaterial
	mat.set_shader_parameter("rub_extent",Vector4.ZERO)
	_rival_materials.append(mat)
	return mat


## The paper material for cars: identical to the stage's, with a thin rim of sky-tinted light on panel edges.
func car_material() -> ShaderMaterial:
	if _car_mat == null:
		_car_mat = paper_mat.duplicate() as ShaderMaterial
	_sync_car_mat()
	return _car_mat


## Cached copies of the paper material with plant sway and/or a darkened edge switched on.
var _fade_paper: ShaderMaterial
var _fade_road: ShaderMaterial
var _fade_sync_t := 0.0
var _fade_patch := {}   # kind id -> dithered copy of the surface-overlay material, used where an overlay lies on the upper deck
const FADE_DITHER := "uniform float fade = 1.0;\nvoid fragment() {\n\tif (fade < 0.999) { float dth = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))); if (dth >= fade) { discard; } }\n"


func _fade_copy(base: ShaderMaterial) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = base.shader.code.replace("void fragment() {\n", FADE_DITHER)
	var m := ShaderMaterial.new()
	m.shader = sh
	_copy_params(m, base)
	return m


func _copy_params(dst: ShaderMaterial, src: ShaderMaterial) -> void:
	for u in src.shader.get_shader_uniform_list():
		var nm: String = u["name"]
		if nm != "fade":
			dst.set_shader_parameter(nm, src.get_shader_parameter(nm))


## Paper and road materials that dither away (the stacked-crossing cutaway fades rather than snapping).
func fade_paper_mat() -> ShaderMaterial:
	if _fade_paper == null:
		_fade_paper = _fade_copy(paper_mat)
	return _fade_paper


func fade_road_mat() -> ShaderMaterial:
	if _fade_road == null:
		_fade_road = _fade_copy(road_mat)
	return _fade_road


func fade_patch_mat(kind_name: String) -> ShaderMaterial:
	var key := _patch_material_key(kind_name)
	if not _fade_patch.has(key):
		var base := patch_material(kind_name)
		var m := _fade_copy(base)
		if base.has_meta("fine_gravel"):
			m.set_meta("fine_gravel", true)
		m.render_priority = base.render_priority
		_fade_patch[key] = m
		patch_mats.append(m)   # tracks, wetness and lighting reach the copy like the others
	return _fade_patch[key]


func _sync_fades() -> void:
	for key in _fade_patch:
		_copy_params(_fade_patch[key], _patch_by_kind[key])
	if _fade_paper != null:
		_copy_params(_fade_paper, paper_mat)
	if _fade_road != null:
		_copy_params(_fade_road, road_mat)


## A dithering twin of a material: same shader plus a `fade` uniform. The twin shader is built once per base shader.
func _fade_twin(base: ShaderMaterial) -> ShaderMaterial:
	var sh: Shader = _fade_shaders.get(base.shader)
	if sh == null:
		sh = Shader.new()
		sh.code = base.shader.code.replace("void fragment() {\n", FADE_DITHER)
		_fade_shaders[base.shader] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = base.render_priority
	_copy_params(m, base)
	return m


## A chunk that can fade out: it keeps its normal materials until a fade starts, so only chunks mid-fade pay for a twin.
func _fade_entry(mi: MeshInstance3D, y: float, bases: Array, override: bool, shadow: bool) -> Dictionary:
	return {"mi": mi, "y": y, "f": 1.0, "state": 0, "bases": bases, "override": override, "shadow": shadow, "twins": []}


func _fade_apply(e: Dictionary, mats: Array) -> void:
	var mi: MeshInstance3D = e.mi
	if bool(e.override):
		mi.material_override = mats[0]
	else:
		for k in mats.size():
			mi.mesh.surface_set_material(k, mats[k])


## Moves one chunk's fade toward its target (about half a second end to end). Fully in: plain materials. Fully out: not drawn.
func _fade_step(e: Dictionary, target: float, dt: float) -> void:
	var f := move_toward(float(e.f), target, dt * 2.2)
	if f == float(e.f) and (int(e.state) == 0) == (f >= 0.999):
		return
	e.f = f
	if f >= 0.999:
		if int(e.state) != 0:
			_fade_apply(e, e.bases)
			e.state = 0
		(e.mi as MeshInstance3D).visible = true
		return
	if f <= 0.01:
		if bool(e.shadow):   # a roof that is gone still shades the road: keep it as a shadow caster only (the caller sets the cast mode)
			_fade_apply(e, e.bases)
		else:
			(e.mi as MeshInstance3D).visible = false
		e.state = 2
		return
	if int(e.state) != 1:
		if (e.twins as Array).is_empty():
			var twins: Array = []
			for b: ShaderMaterial in e.bases:
				twins.append(_fade_twin(b))
			e.twins = twins
		else:   # weather and lighting may have moved on since the last fade
			for k in (e.twins as Array).size():
				_copy_params(e.twins[k], e.bases[k])
		_fade_apply(e, e.twins)
	e.state = 1
	(e.mi as MeshInstance3D).visible = true
	for t: ShaderMaterial in e.twins:
		t.set_shader_parameter("fade", f)


var _variants := {}


## Android: the plant push from the car travels as a plain uniform on the paper materials (the global uniform crashes Adreno).
func set_push(v: Vector4) -> void:
	paper_mat.set_shader_parameter("car_push", v)
	for key: String in _variants:
		_variants[key].set_shader_parameter("car_push", v)
	if scenery:
		scenery.push_detail(v)


func variant_material(swaying: bool, edge: float, cloth := false, building := false) -> ShaderMaterial:
	var key := "%s|%.2f|%s|%s" % [swaying, edge, cloth, building]
	if not _variants.has(key):
		var m := paper_mat.duplicate() as ShaderMaterial
		_variants[key] = m
	var vm: ShaderMaterial = _variants[key]
	for u in paper_mat.shader.get_shader_uniform_list():
		var nm: String = u["name"]
		vm.set_shader_parameter(nm, paper_mat.get_shader_parameter(nm))
	var windy := 1.0 + (1.2 if kind() == "rain" else 0.0)
	vm.set_shader_parameter("sway", windy if swaying and Settings.fx_level() >= 1 else 0.0)
	vm.set_shader_parameter("edge_dark", edge if Settings.fx_level() >= 1 else 0.0)
	var flag_wind := 0.32 if kind() == "rain" else 0.22
	vm.set_shader_parameter("flutter", flag_wind if cloth and Settings.fx_level() >= 1 else 0.0)
	vm.set_shader_parameter("building", 1.0 if building else 0.0)   # only buildings get brick, roof tiles and plank relief
	return vm


## Old, weathered finishes baked in SubCraft (tools/subcraft/bake_worn.py): rusty concrete and sooty brick. They are the paper
## material with a world-space colour-ratio tile on top, kept in step with it like the tunnel lining.
const WORN := {
	"rust": ["res://assets/textures/subcraft_worn_rust.png", 0.16, 0.95],
	"brick": ["res://assets/textures/subcraft_brick_soot.png", 0.15, 1.3],
	"old_brick": ["res://assets/textures/subcraft_old_red_brick.png", 0.17, 1.0],   # the Blender hall: red / orange / purple-brown bricks, limewash, cream mortar
	"plaster": ["res://assets/textures/subcraft_stained_plaster.png", 0.2, 0.85],   # cream stone: damp, mould streaks, run-off, flaked paint
}
var _worn_mats := {}

func worn_material(kind: String) -> ShaderMaterial:
	if not _worn_mats.has(kind):
		_worn_mats[kind] = paper_mat.duplicate() as ShaderMaterial
	var m: ShaderMaterial = _worn_mats[kind]
	if m.shader != paper_mat.shader:
		m.shader = paper_mat.shader
	for uniform in paper_mat.shader.get_shader_uniform_list():
		var nm: String = uniform.name
		if not nm.begins_with("craft_finish"):
			m.set_shader_parameter(nm, paper_mat.get_shader_parameter(nm))
	var spec: Array = WORN[kind]
	m.set_shader_parameter("craft_finish", load(spec[0]))
	m.set_shader_parameter("craft_finish_world", true)
	m.set_shader_parameter("craft_finish_tone", true)
	m.set_shader_parameter("craft_finish_scale", float(spec[1]))
	m.set_shader_parameter("craft_finish_strength", float(spec[2]) if Settings.fx_level() >= 1 else 0.0)
	return m


func _sync_car_mat() -> void:
	for kind: String in _worn_mats.keys():
		worn_material(kind)
	if _car_mat == null:
		return
	for u in paper_mat.shader.get_shader_uniform_list():
		var nm: String = u["name"]
		if nm in ["dirt", "dirt_col", "dust_col", "dirt_wet", "axles", "car_detail_tex", "car_detail", "car_detail_bias", "car_finish", "marten_finish_maps", "fleet_finish_maps"]:
			continue   # the cars' own mud, not the world's; the cars' own detail atlas
		_car_mat.set_shader_parameter(nm, paper_mat.get_shader_parameter(nm))
	if _car_mat.get_shader_parameter("car_detail_tex") == null and ResourceLoader.exists(CAR_DETAIL_ATLAS):
		_car_mat.set_shader_parameter("car_detail_tex", load(CAR_DETAIL_ATLAS))
	if tunnel_parts._tunnel_finish != null:
		if tunnel_parts._tunnel_finish.shader != paper_mat.shader:
			tunnel_parts._tunnel_finish.shader = paper_mat.shader
		tunnel_parts._tunnel_lining_material()
	_car_mat.set_shader_parameter("car_detail", 1.0 if Settings.fx_level() >= 1 else 0.0)   # SubCraft wear/mud/dust masks: off on Low
	_car_mat.set_shader_parameter("car_detail_bias", [1.0, 0.5, 0.0, -0.7][Settings.fx_level()])   # Medium reads softer, cheaper mips; Ultra the sharpest
	var finish_path := "res://assets/cars/marten_finish.png"
	var finish_on := Settings.fx_level() >= 1 and ResourceLoader.exists(finish_path)
	if finish_on and _car_mat.get_shader_parameter("fleet_finish_maps") == null:
		_car_mat.set_shader_parameter("fleet_finish_maps", load("res://assets/cars/fleet_finish.png"))
	if finish_on and _car_mat.get_shader_parameter("marten_finish_maps") == null:
		_car_mat.set_shader_parameter("marten_finish_maps", load(finish_path))
	_car_mat.set_shader_parameter("car_finish", 1.0 if finish_on else 0.0)
	_car_mat.set_shader_parameter("rim", (1.9 if kind() == "rain" else 1.0) if Settings.fx_level() >= 1 else 0.0)
	_car_mat.set_shader_parameter("edge_dark", 0.55 if Settings.fx_level() >= 1 else 0.0)
	preload("res://scripts/car/hopper_exterior.gd").sync_finish(_car_mat)
	for rival in _rival_materials:
		rival.shader = _car_mat.shader
		for u in _car_mat.shader.get_shader_uniform_list():
			if u.name not in ["dirt", "dirt_col", "dust_col", "dirt_wet", "axles", "rub_extent", "rub_map"]:
				rival.set_shader_parameter(u.name, _car_mat.get_shader_parameter(u.name))
		preload("res://scripts/car/hopper_exterior.gd").sync_finish(rival)
	if _cockpit_mat != null:
		for u in _car_mat.shader.get_shader_uniform_list():
			var cn: String = u["name"]
			if cn not in ["dirt", "dirt_col", "dust_col", "dirt_wet", "axles", "rub_extent","rub_map"]:
				_cockpit_mat.set_shader_parameter(cn, _car_mat.get_shader_parameter(cn))
		_cockpit_mat.set_shader_parameter("craft_finish", preload("res://assets/textures/subcraft_cockpit_laminate.png"))
		_cockpit_mat.set_shader_parameter("craft_finish_scale", 2.4)
		_cockpit_mat.set_shader_parameter("craft_finish_strength", .33 if Settings.fx_level() >= 1 else 0.0)
		_cockpit_mat.set_shader_parameter("cockpit_flat", 1.0)
		_cockpit_mat.set_shader_parameter("leak", Color(0.30, 0.33, 0.40))   # cool slate shadows keep the paper grain readable
		_cockpit_mat.set_shader_parameter("car_finish", 0.0)
		_cockpit_mat.set_shader_parameter("rim", 0.3 if Settings.fx_level() >= 1 else 0.0)   # edge light barely lifts the interior
		if _cockpit_mat.has_meta("hopper_finish"):
			_copy_params(_cockpit_mat.get_meta("hopper_finish"), _cockpit_mat)
			_copy_params(_cockpit_mat.get_meta("wheel_finish"), _cockpit_mat)
	# The level only changes when lighting is reapplied. Keep this exterior
	# parameter off the cockpit material copied above.
	var lift := clampf(headlight_level, 0.0, 1.0) * 0.32
	_car_mat.set_shader_parameter("night_lift", lift)
	for rival in _rival_materials:
		rival.set_shader_parameter("night_lift", lift)


var _sea_mat: ShaderMaterial
var _water_mats: Array = []     # river and ford sheets, so rain can start or stop on them
var _beacons: Array = []        # lighthouse sweeps
var rainbow_force := 0.0   # dev: show the rainbow at once


## Crowds near the action jump and wave for a couple of seconds (jumps, splashes).
func cheer_crowd() -> void:
	_crowd_boost = 2.2


## Distance haze: far hills fade toward the sky colour; at dawn a thicker low mist lies over the valleys.
func apply_haze() -> void:
	if _bonnet:
		return
	var lvl := Settings.fx_level()
	env.fog_enabled = lvl >= 1
	var dawn := 0.0
	if _morning:
		dawn = clampf(1.0 - absf(_cur_phase - 1.0) * 1.6, 0.0, 1.0)   # thickest at first light, burns off towards day
	elif tod == 1 and not _moves:
		dawn = 0.3
	env.fog_density = (.0027 if kind() in ["rain","snow"] else .00135) + .0026*dawn
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0


## Season blend (0 = the stage's own look, 1 = full winter): snow settles on everything that faces up, foliage greys,
## the sky and light go cool. One value drives all of it, so it can ease in and out.
var _winter := 0.0


func set_winter(amount: float) -> void:
	_winter = amount
	for m in [paper_mat, ground_mat, road_mat]:
		if m != null:
			m.set_shader_parameter("winter", amount)
	_tint_winter()


func _tint_winter() -> void:
	var amount := _winter
	var cool := _sky_colors_for_kind("snow")
	var sm := env.sky.sky_material as ShaderMaterial
	sm.set_shader_parameter("horizon", Color(sm.get_shader_parameter("horizon")).lerp(cool[0], amount))
	sm.set_shader_parameter("zenith", Color(sm.get_shader_parameter("zenith")).lerp(cool[1], amount))
	sm.set_shader_parameter("cloud_ink", Color(sm.get_shader_parameter("cloud_ink")).lerp(cool[2], amount))
	key_light.light_color = key_light.light_color.lerp(Color("#e6eeff"), amount * 0.7)
	env.ambient_light_color = env.ambient_light_color.lerp(Color("#dfe6f2"), amount * 0.6)
	env.fog_light_color = env.fog_light_color.lerp(cool[0], amount)


func _sky_colors_for_kind(k: String) -> Array[Color]:
	if k == "snow":
		return [Color("#e3e7ed"), Color("#8499b8"), Color("#f4f1ea")]
	if def.loc_id in ["cliffs","harbour","lakes","alpine","taiga"]:
		return [Color("#c1d7df"),Color("#477faa"),Color("#f3f5f6")]
	if def.loc_id in ["gorge","canyon","arena"] or def.get("rx",{}).get("kit","") == "C":
		return [Color("#ead5b8"),Color("#5189af"),Color("#fff1df")]
	return [Color("#d3dfdf"), Color("#5388b8"), Color("#fff8eb")]


func set_bonnet(on: bool) -> void:
	if on == _bonnet:
		return
	_bonnet = on
	_apply_cockpit_shadow_focus()
	if _sky_mat:
		_sky_mat.set_shader_parameter("haze_gain", 0.04 if on else 1.0)   # no blinding sun from the cockpit, bonnet or low view
	env.fog_enabled = on
	env.fog_density = 0.0042 if tod < 2 else 0.003
	env.fog_sky_affect = 0.16
	if not on:
		apply_haze()


## Per-frame: keep weather and birds around the focus, aim the frontal fill along the camera.
func update(dt: float, focus: Vector3, radius: float, player_s: float, cam: Camera3D, car_y := NAN) -> void:
	_time += dt
	debris._stones_step(dt)
	_update_turn(dt)
	for bc: Node3D in _beacons:
		bc.rotation.y += dt * 0.7
	if _sky_mat:
		_sky_mat.set_shader_parameter("t", _time)
	if helicopter:
		helicopter.update(dt, player_s)
	_crowd_boost = maxf(0.0, _crowd_boost - dt)
	weather_parts._update_storm(dt)
	if _sky_mat:
		var bow := 0.0
		if kind() == "rain" and tod == 0 and Settings.fx_level() >= 1:
			bow = clampf((_time - 40.0) / 30.0, 0.0, 1.0)
		_sky_mat.set_shader_parameter("rainbow", maxf(bow, rainbow_force))
	weather_parts._update_ripples(focus)
	if tod > 0 or changing_light():
		LightHalo.flicker_windows(_time)
	if rx_props:
		rx_props.set_focus(focus)
	for c: Array in _crowd:
		var cn: Node3D = c[0]
		var near := cn.global_position.distance_to(focus) < 70.0
		var boost := 1.0 + 3.5 * clampf(_crowd_boost, 0.0, 1.0)
		var cheer := absf(sin(_time * 7.0 * (1.0 + 0.5 * clampf(_crowd_boost, 0.0, 1.0)) + float(c[2]))) * (1.0 if near else 0.0)
		if bool(c[3]):
			cn.scale.y = 1.0 + 0.012 * cheer * boost
		else:
			cn.position.y = float(c[1]) + 0.07 * cheer * boost
	_reflect_t -= dt
	if _reflect_t <= 0.0:
		_reflect_t = 0.25
		_update_wet_reflections(focus)
		_budget_fixture_lights(focus)
	if scenery:
		scenery.update(Vector2(focus.x, focus.z), radius, dt)
	_hinged_step(focus, radius, dt)
	_lamp_fade_step(dt)
	if leaf_litter:
		leaf_litter.advance(dt)
	weather_fx.position = focus
	if cam:
		fill_light.global_basis = cam.global_basis
		update_tunnel_roof(cam, player_s, car_y)


func grip() -> float:
	return float(wx["grip"])


func kind() -> String:
	return wx["kind"]


func _structural_member(b: PaperKit.Builder, a: Vector3, z: Vector3, w: float, h: float, ink: Color) -> void:
	var dir := a.direction_to(z)
	var up := Vector3.BACK if absf(dir.y) > 0.98 else Vector3.UP
	b.box(Vector3.ZERO, Vector3(w,h,a.distance_to(z)), Transform3D(Basis.looking_at(dir,up), (a+z)*0.5), ink)


## Hinges an already-built node so it lies flat until the car comes near, then unfolds like the scenery pieces (pop-ups on only).
## `out` is the ground direction it falls toward (away from the road); `at` the ground point it hinges on.
func _hinge(node: Node3D, at: Vector2, out: Vector2, size: float) -> void:
	if not bool(Settings.g("popups")):
		return
	var parent := node.get_parent()
	var pivot := Node3D.new()
	pivot.position = Vector3(at.x, node.position.y, at.y)
	var yaw := atan2(out.x, out.y)
	pivot.rotation.y = yaw
	var offset := Vector3(node.position.x - at.x, 0.0, node.position.z - at.y)
	parent.remove_child(node)
	parent.add_child(pivot)
	pivot.add_child(node)
	node.position = offset.rotated(Vector3.UP, -yaw)
	node.rotation.y -= yaw
	pivot.rotation.x = PI * 0.5
	pivot.visible = false
	var sp := FlapSpring.new(size, 0.0)
	sp.reset(0.0)
	_hinged.append([pivot, sp, at])


func _hinged_step(focus: Vector3, radius: float, dt: float) -> void:
	var c := Vector2(focus.x, focus.z)
	for h: Array in _hinged:
		var sp: FlapSpring = h[1]
		var d := c.distance_to(h[2] as Vector2)
		if d < radius and sp.target < 1.0:
			sp.set_target(1.0)
		elif d > radius + 14.0 and sp.target > 0.0:
			sp.set_target(0.0)
		if sp.at_rest and (sp.p >= 1.0 or sp.p <= 0.0):
			continue
		var p := sp.step(dt * FlapSpring.SCENERY_TIME_SCALE)
		var pv: Node3D = h[0]
		pv.rotation.x = (1.0 - p) * PI * 0.5
		pv.visible = p > 0.01


## 0..1: how much the road is covered at this station (tunnel, covered bridge, sponsor arch), for the camera's eye adaptation.
func cover_at(station: float) -> float:
	var c := 0.0
	if track.tunnel_at(station, 0.0):
		c = 1.0
	for br in track.bridges:
		if str(br.get("kind", "")) == "covered" and absf(station - float(br.s)) <= float(br.get("half", 8.0)):
			c = 1.0
	for a in roadside.arch_stations:
		var d := absf(station - float(a))
		if d < 5.0:
			c = maxf(c, 0.4 * (1.0 - d / 5.0))
	return c


## Keep the bore open to the driving and photo cameras when viewed from above.
func update_tunnel_roof(cam: Camera3D, station: float, car_y := NAN) -> void:
	# The cut-aways (corkscrew turns above the car, the upper bridge deck, tunnel roofs) exist so an outside camera can see the car.
	# From the cockpit or the bonnet the driver looks along the road, so every deck, underside and roof stays in place.
	var mounted := cam is ChaseCamera and ChaseCamera.is_mounted((cam as ChaseCamera).view_index())
	var now := Time.get_ticks_usec()
	var fdt := clampf(float(now - _fade_clock) / 1000000.0, 0.0, 0.1) if _fade_clock > 0 else 0.016
	_fade_clock = now
	if not _helix_chunks.is_empty() and not is_nan(car_y):
		# Looking down on a corkscrew, the turns above the car would hide it: they drop out while the car is among them.
		var among := not mounted and track.on_stacked_span(station, 12.0) and cam.global_position.y > car_y + 3.5
		for ch: Dictionary in _helix_chunks:
			_fade_step(ch, 0.0 if among and float(ch.y) > car_y + 5.0 else 1.0, fdt)
	if _stacked_deck:
		# Seen from above, the upper bridge dissolves as the car nears the crossing and returns as it leaves.
		var lower: float = track.stacked_crossing.lower
		var near := 1.0 - smoothstep(16.0, 36.0, absf(station - lower))
		var high := smoothstep(0.5, 3.0, cam.global_position.y - track.road_h(lower))   # any camera above the lower road: the deck would otherwise hide the car
		if mounted or (cam is ChaseCamera and ChaseCamera.is_ground_level((cam as ChaseCamera).view_index())):
			high = 0.0
		var upper_s: float = track.stacked_crossing.upper
		var on_top := 1.0 - smoothstep(60.0, 90.0, absf(station - upper_s))   # car on the bridge: the deck is never hidden
		# The car's own height settles it: a car riding the bridge (well above the lower road) keeps the deck whole, whatever station
		# the lap tracker reports for it at the crossing.
		if not is_nan(car_y) and car_y > track.road_h(lower) + 2.5 and absf(station - lower) < 60.0:
			on_top = 1.0
		var cut := near * high * (1.0 - on_top)
		var keep := 1.0 - cut
		_fade_sync_t -= fdt
		if _fade_sync_t <= 0.0:   # always, not only near the crossing: the copy would otherwise keep the look it was made with
			_fade_sync_t = 0.4
			_sync_fades()
		fade_paper_mat().set_shader_parameter("fade", keep)
		fade_road_mat().set_shader_parameter("fade", keep)
		for key in _fade_patch:
			(_fade_patch[key] as ShaderMaterial).set_shader_parameter("fade", keep)
		_stacked_road.visible = cut < 0.995
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if cut > 0.995 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_stacked_deck.cast_shadow = mode
		for extra in _stacked_extras:
			extra.cast_shadow = mode
	if _tunnel_roofs.is_empty():
		return
	var overhead := not mounted and cam.global_position.y > track.road_h(station) + 4.9
	for i in _tunnel_roofs.size():
		var span := track.tunnels[i]
		var hidden: bool = overhead and station >= span.s0 - 3.0 and station <= span.s1 + 3.0
		var parts: Array = _tunnel_fades[i]
		var gone := true
		for e: Dictionary in parts:
			_fade_step(e, 0.0 if hidden else 1.0, fdt)
			gone = gone and float(e.f) <= 0.01
		# While the roof dissolves it still shades the road; once gone it only casts its shadow.
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if gone else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var cover := _tunnel_roofs[i]
		cover.cast_shadow = mode
		for part in cover.get_children():
			if part is MeshInstance3D:
				part.cast_shadow = mode
