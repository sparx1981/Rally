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
	var ssr: bool = str(Settings.g("preset")) == "ultra" and rainy and DepthFx.wanted() == 0 and not DepthFx.ink_wanted() and not OS.get_cmdline_user_args().has("--nossr")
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
var _wind_leaves: CPUParticles3D
var leaf_litter: LeafLitter
var birds: Birds
var _tunnel_roofs: Array[MeshInstance3D] = []
var _stacked_deck: MeshInstance3D
var _stacked_road: MeshInstance3D
var _tunnel_fades: Array = []   # per tunnel: fade entries for the roof and its shoulder strip
var _fade_shaders := {}   # base Shader -> its dithering twin (compiled once, shared by every faded chunk)
var _fade_clock := 0
var _helix_chunks: Array = []   # corkscrew road chunks {mi, y}: the turns above the car hide when the camera looks down on it
var _stacked_extras: Array[MeshInstance3D] = []   # upper-road barrier chunks that hide with the deck
var _road_chunks: Array = []   # {mi, arr, i0, i1}: kept so the verge blend can be switched off where buildings crowd the road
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
var debug_board: Array = []
var arch_stations: Array = []
static var ARCH_STYLE := 2   # night lighting: 0 none, 1 glowing name and trim, 2 LED underside and base glow, 3 floodlit
var _crowd_boost := 0.0
## Trackside pieces built as one mesh (marshal posts, the landmark) that unfold like scenery: [pivot, spring, ground position].
var _hinged: Array = []
var _crowd: Array = []   # [node, base, phase, is_stand]: spectators that cheer when the action is near
var _car_mat: ShaderMaterial
var _puddle_pts: Array = []
var _ripples: Array = []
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
		_overhead_crossing()
	if def.loc_id == "alpine":
		_avalanche_gallery()
	_make_ground()
	_make_gorge_outcrops()
	_make_road()
	if track.rx:
		_rx_supports()
	_make_gantries()
	if track.rx:
		_make_rx_surfaces()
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
	_make_puddles()
	if not track.rx:
		_apply_verge_openness()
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
		_make_circuit_stands()
	else:
		_make_parc_ferme()
	_make_bridges()
	_make_helix_structure()
	_make_switchback_tunnel()
	_make_hazards()
	_make_barriers()
	_make_edge_banks()
	if Settings.fx_level() >= 1:
		_make_sponsor_arches()
	if Settings.fx_level() >= 1:
		_make_markers()
		_make_road_markings()
	if Settings.fx_level() >= 2:
		_make_verge_detail()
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
	_make_weather()
	_make_ambient()
	Atmosphere.build(self)
	_make_birds()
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
		track.terrain.flatten_disc(parc_center(), 26.0, track.road_h_i(track.index_at(track.length - PARC_BACK)) - 0.1)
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
		m.set_shader_parameter("variation", 1.0 if Settings.fx_level() >= 1 and not OS.get_cmdline_user_args().has("--novar") else 0.0)
	road_mat.set_shader_parameter("rings", 1.0 if str(Settings.g("preset")) == "ultra" else 0.0)   # raindrop rings on puddles
	var sh := int(Settings.g("shadows"))
	_sync_key_shadow()
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if sh <= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key_light.directional_shadow_max_distance = 48.0 if sh <= 1 else 75.0
	if scenery:
		scenery.shadow_min_h = _shadow_min_h()   # applies to chunks built from now on
	apply_haze()
	if _particles:
		_particles.amount = maxi(16, int(_particles.get_meta("base_amount") * float(Settings.g("particles"))))
	if leaf_litter:
		var quality := float(Settings.g("particles"))
		var amount := roundi(lerpf(24.0, 75.0, quality))
		if _wind_leaves and _wind_leaves.amount != amount:
			_wind_leaves.amount = amount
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
const EYE_SHADOW_FAR := 35.0   # m: sun shadow reach in cockpit, bonnet and low views with "eye_shadow_short"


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
	lamp.shadow_enabled = int(Settings.g("shadows")) >= 2 and not OS.has_feature("android") and not OS.get_cmdline_user_args().has("--phonelike") and not Settings.no_shadow_lights()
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
	if OS.get_cmdline_user_args().has("--lamptest"):   # dev: eight invented lamps around the car, to see the wet-road streaks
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
		_make_weather(true)
		_rain_amt_step = -1
	elif not want_rain and _rain_built and not _to_rain:
		_rain_built = false
		_make_weather(true)       # the rain has stopped: take the streaks away
		_particles = null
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
	_update_turn(0.0)


## Fixed-pattern surface relief (roof tiles, brick, plank edges, tarmac grain, gravel, plough lines, rock strata). A prototype
## switch while we compare it with and without.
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


## Baked relief maps (tools/blender/make_relief.py): lit bumps on the road and the ground, Medium effects and up; parallax on High and Ultra.
func _uses_tarmac_base() -> bool:
	var rx: Dictionary = def.get("rx", {})
	return str(def.get("loc_id", "")) in ["harbour", "alpine", "cliffs"] or (
		track.rx and (bool(rx.get("stadium", false)) or rx.get("surface", "") == "tarmac"))


func _apply_road_relief(on: float) -> void:
	var tar: bool = _uses_tarmac_base()
	var rtex := "res://assets/textures/subcraft_fine_tarmac.png" if tar else "res://assets/textures/relief_gravel.png"
	var have := on > 0.0 and ResourceLoader.exists(rtex) and not OS.get_cmdline_user_args().has("--norelieftex")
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
	var ghave := on > 0.0 and ResourceLoader.exists(ground_tex) and not OS.get_cmdline_user_args().has("--norelieftex")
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
		if on > 0.0 and ptex != "" and not OS.get_cmdline_user_args().has("--norelieftex") and ResourceLoader.exists("res://assets/textures/%s.png" % ptex):
			pm.set_shader_parameter("relief_tex", load("res://assets/textures/%s.png" % ptex))
			pm.set_shader_parameter("relief_k", pstrength)
		else:
			pm.set_shader_parameter("relief_k", 0.0)
	_sync_patch_mats()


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
	var surf_on := 1.0 if Settings.fx_level() >= 1 and not OS.get_cmdline_user_args().has("--nosurf") else 0.0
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
	# Low sun: longer, softer, stronger shadows.
	var low_sun := 1.0 - smoothstep(10.0, 40.0, altitude)
	key_light.shadow_blur = lerpf(1.6, 3.4, low_sun) if Settings.fx_level() >= 1 else 1.6
	var shade_far := 48.0 if int(Settings.g("shadows")) <= 1 else 75.0
	_shadow_far_base = lerpf(shade_far, shade_far * 1.6, low_sun) if Settings.fx_level() >= 1 else shade_far
	key_light.directional_shadow_max_distance = _shadow_far_base
	_apply_cockpit_shadow_focus()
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
	if is_coastal():
		# The sea: a flat sheet out to the horizon, edged with paper surf where it meets the land.
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/water.gdshader")
		sm.set_shader_parameter("paper_tint", sea_color())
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
		_make_coast_dressing()


const ROAD_VERTICES_PER_ROW := 14   # 0-1 top, 2-5 skirts, 6-11 shoulders, 12-13 underside


## A corkscrew's supports: a stout central column with a radial beam under each raised turn, reaching the inner edge of the deck.
func _make_helix_structure() -> void:
	if track.helix.is_empty():
		return
	var c: Vector2 = track.helix.center
	var i0 := int(track.helix.i0)
	var i1 := int(track.helix.i1)
	var base_y := INF
	var top_y := -INF
	for i in range(i0, i1 + 1):
		base_y = minf(base_y, track.road_h_i(i))
		top_y = maxf(top_y, track.road_h_i(i))
	var ground := track.terrain.height(c)
	var b := PaperKit.Builder.new(11)
	var concrete := Color("#c4bdae")
	var dark := Color("#8f887a")
	var col_h := top_y + ROAD_Y - ground + 2.5
	for k in 4:
		var xf := Transform3D(Basis(Vector3.UP, float(k) * PI / 8.0), Vector3(c.x, ground, c.y))
		b.box(Vector3(0, col_h * 0.5, 0), Vector3(8.4, col_h, 8.4), xf, concrete)
	for lvl in range(1, 4):
		var y_band := base_y + 8.4 * float(lvl) - 1.1
		if y_band > top_y + 1.0:
			break
		for k in 2:
			var xf2 := Transform3D(Basis(Vector3.UP, float(k) * PI / 4.0), Vector3(c.x, y_band, c.y))
			b.box(Vector3.ZERO, Vector3(10.4, 0.7, 10.4), xf2, dark)
	for i in range(i0, i1 + 1, 5):
		var hy := track.road_h_i(i)
		if hy < base_y + 3.5:
			continue
		var out := track.pts[i] - c
		var r := out.length()
		if r < 6.0:
			continue
		var dir := out / r
		var inner := r - track.road_half_width(track.dist[i]) + 0.4
		var length := inner - 4.0
		if length < 1.0:
			continue
		var mid := c + dir * (4.0 + length * 0.5)
		var rib := Transform3D(Basis(Vector3.UP, -atan2(dir.y, dir.x)), Vector3(mid.x, ROAD_Y + hy - 1.55, mid.y))
		b.box(Vector3.ZERO, Vector3(length, 1.1, 1.7), rib, concrete)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = worn_material("rust")
	add_child(mi)


func _make_road() -> void:
	var n := track.pts.size()
	var chunk := 60
	var i0 := 0
	var stack_start := -1
	var stack_end := -1
	if not track.stacked_crossing.is_empty():
		var middle: float = track.stacked_crossing.upper
		var half: float = track.stacked_crossing.half
		stack_start = track.index_at(middle-half)
		stack_end = track.index_at(middle+half)
	var hx0 := int(track.helix.i0) if not track.helix.is_empty() else -1
	var hx1 := int(track.helix.i1) if not track.helix.is_empty() else -1
	while i0 < n - 1:
		var i1 := mini(i0 + (12 if (hx0 >= 0 and i0 >= hx0 and i0 < hx1) else chunk), n - 1)   # short chunks in a corkscrew: one turn's road can hide separately
		if hx0 > i0 and hx0 < i1:
			i1 = hx0
		if hx1 > i0 and hx1 < i1:
			i1 = hx1
		if stack_start > i0 and stack_start < i1:
			i1 = stack_start
		elif i0 == stack_start:
			i1 = stack_end
		if i1 <= i0:
			push_warning("road chunk range is empty (%d..%d); stopping the road build" % [i0, i1])
			break   # never loop forever on a bad span
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		var idx := PackedInt32Array()
		var shoulder_idx := PackedInt32Array()
		var lifted := {}   # row -> the road stands clear of the ground here, so its underside can be seen
		for i in range(i0, i1 + 1):
			var p := track.pts[i]
			var hw := track.road_half_width(track.dist[i])
			var l := p + track.nrm[i] * hw
			var r := p - track.nrm[i] * hw
			var vv := track.dist[i] / track.width
			var base := v.size()
			var hy = ROAD_Y + track.road_h_i(i)
			var slope = (track.road_h_i(mini(i + 1, n - 1)) - track.road_h_i(maxi(i - 1, 0))) / (2.0 * Track.STEP)
			var bank := track.bank_slope(i)
			var tilt := bank * hw   # banked roads rise on one edge and fall on the other
			var low = minf(track.elev[i] - 0.6, hy - absf(tilt) - 0.6)
			var tn := Vector3(-slope * track.tang[i].x - bank * track.nrm[i].x, 1.0, -slope * track.tang[i].y - bank * track.nrm[i].y).normalized()
			# top-left, top-right, then the side skirts (a built paper ramp where the road rises)
			v.append(Vector3(l.x, hy + tilt, l.y)); nn.append(tn); uv.append(Vector2(0, vv)); col.append(Color.WHITE)
			v.append(Vector3(r.x, hy - tilt, r.y)); nn.append(tn); uv.append(Vector2(1, vv)); col.append(Color.WHITE)
			var on := Vector3(track.nrm[i].x, 0, track.nrm[i].y)
			v.append(Vector3(l.x, hy + tilt, l.y)); nn.append(on); uv.append(Vector2(0, vv)); col.append(Color.BLACK)
			v.append(Vector3(l.x, low, l.y)); nn.append(on); uv.append(Vector2(0, vv)); col.append(Color.BLACK)
			v.append(Vector3(r.x, hy - tilt, r.y)); nn.append(-on); uv.append(Vector2(1, vv)); col.append(Color.BLACK)
			v.append(Vector3(r.x, low, r.y)); nn.append(-on); uv.append(Vector2(1, vv)); col.append(Color.BLACK)
			for side: float in [1.0, -1.0]:
				var reach := track.shoulder_width(track.dist[i], side)
				for band: float in [0.0, 0.43, 1.0]:
					var lat := side * (hw + reach * band)
					var xy := p + track.nrm[i] * lat
					var height := track.shoulder_height(xy, track.dist[i], lat) + lerpf(ROAD_Y, 0.012, band)
					v.append(Vector3(xy.x, height, xy.y))
					var ground_normal := track.terrain.normal_at(xy)
					nn.append(tn.lerp(ground_normal, band).normalized())
					uv.append(Vector2(band, vv))
					col.append(Color(track.dist[i] / track.dist[-1], 1, 0))
			# The underside of a raised road (a corkscrew turn, a ramp): seen from below, from the cockpit, it must not be open sky.
			v.append(Vector3(l.x, low, l.y)); nn.append(Vector3(0, 0.55, 0).normalized()); uv.append(Vector2(0, vv)); col.append(Color.BLACK)
			v.append(Vector3(r.x, low, r.y)); nn.append(Vector3(0, 0.55, 0).normalized()); uv.append(Vector2(1, vv)); col.append(Color.BLACK)
			lifted[i] = hy - absf(tilt) - track.terrain.height(p) > 0.9
			if i > i0:
				var pb := base - ROAD_VERTICES_PER_ROW
				_quad_idx(idx, v, pb + 0, pb + 1, base + 1, base + 0, Vector3.UP)
				# The bridge mesh already supplies its fascia and underside.
				if i0 != stack_start:
					_quad_idx(idx, v, pb + 2, base + 2, base + 3, pb + 3, on)
					_quad_idx(idx, v, pb + 4, pb + 5, base + 5, base + 4, -on)
					if lifted[i] and lifted[i - 1]:
						_quad_idx(idx, v, pb + 12, pb + 13, base + 13, base + 12, Vector3.DOWN)
				for side: float in [1.0, -1.0]:
					if not track.has_road_shoulder(track.dist[i], side) or not track.has_road_shoulder(track.dist[i - 1], side):
						continue
					var row := 6 if side > 0.0 else 9
					for band in range(row, row + 2):
						_quad_idx(shoulder_idx, v, pb + band, pb + band + 1, base + band + 1, base + band, Vector3.UP)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var mi := MeshInstance3D.new()
		var material := fade_road_mat() if i0 == stack_start else road_mat
		mi.mesh = _road_mesh(arr, material, shoulder_idx)
		_road_chunks.append({"mi": mi, "arr": arr, "i0": i0, "i1": i1, "material": material, "shoulders": shoulder_idx})
		if hx0 >= 0 and i0 >= hx0 and i1 <= hx1:
			_helix_chunks.append(_fade_entry(mi, track.road_h_i((i0 + i1) / 2), [material, ground_mat] if not shoulder_idx.is_empty() else [material], false, false))
		terrain_cast(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if i0 == stack_start:
			_stacked_road = mi
			terrain_cast(mi)
		i0 = i1


## The soft road edge (grit and verge colour creeping in) only belongs in open country: where houses, barns and
## other buildings crowd the road the edge stays crisp. Written into the green channel of the road's top vertices.
func _apply_verge_openness() -> void:
	var n := track.pts.size()
	var crowd := PackedFloat32Array()
	crowd.resize(n)
	var reach := int(42.0 / Track.STEP)
	for pl in scenery.placements:
		var k := str(pl["kind"])
		if not (k in ["house", "barn", "cabin"] or k in Pieces.BUILDINGS):
			continue
		var ic := track.index_at(float(pl["s"]))
		# Distant farmhouses and hillside villages do not define a kerb.
		if track.pts[ic].distance_to(pl.pos) > track.road_half_width(track.dist[ic]) + 13.0:
			continue
		for j in range(maxi(0, ic - reach), mini(n, ic + reach + 1)):
			crowd[j] += 1.0 - float(absi(j - ic)) / float(reach + 1)
	for ch in _road_chunks:
		var arr: Array = ch["arr"]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		for i in range(int(ch["i0"]), int(ch["i1"]) + 1):
			var base := (i - int(ch["i0"])) * ROAD_VERTICES_PER_ROW
			var open := 1.0 - smoothstep(1.5, 3.5, crowd[i])
			if not track.bridge_at(track.dist[i], 0.).is_empty() or track.on_stacked_span(track.dist[i]):
				open = 0.
			col[base] = Color(1, open, 1, 1)
			col[base + 1] = Color(1, open, 1, 1)
		arr[Mesh.ARRAY_COLOR] = col
		(ch["mi"] as MeshInstance3D).mesh = _road_mesh(arr, ch["material"], ch["shoulders"])
	_road_chunks.clear()


func _road_mesh(arr: Array, material: ShaderMaterial, shoulder_idx: PackedInt32Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, material)
	if not shoulder_idx.is_empty():
		var shoulder := arr.duplicate()
		shoulder[Mesh.ARRAY_INDEX] = shoulder_idx
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shoulder)
		m.surface_set_material(1, ground_mat)
	return m


func _quad_idx(idx: PackedInt32Array, v: PackedVector3Array, a: int, b: int, c: int, d: int, want: Vector3) -> void:
	var flip := (v[b] - v[a]).cross(v[c] - v[a]).dot(want) > 0.0
	if flip:
		idx.append_array([a, c, b, a, d, c])
	else:
		idx.append_array([a, b, c, a, c, d])


## Rallycross surface sectors (chalk, clay, granite ...) laid over the tarmac, the Joker lane and kerbs.
func _make_rx_surfaces() -> void:
	for pt in track.patches:
		if not pt.get("rx", false) or pt.kind == "tarmac":
			continue
		if pt.lat0 > 0.0 or pt.lat1 < 0.0:
			continue   # the Joker lane surface is drawn with the lane
		_surface_strip(float(pt.s0), float(pt.s1), Color(Rallycross.SURFACES[pt.kind].color), str(pt.kind))
		_surface_relief(float(pt.s0), float(pt.s1), Color(Rallycross.SURFACES[pt.kind].color), str(pt.kind))
	if not track.joker.is_empty():
		_make_joker_lane()
	_tarmac_wear()
	_make_kerbs()


## A coloured strip over the whole road width for one sector. The ends fade over a few metres, and
## two darker racing grooves run down it.
func _surface_strip(s0: float, s1: float, col: Color, kind: String) -> void:
	var i0 := track.index_at(s0)
	var i1 := track.index_at(s1)
	var chunk := 40
	var i := i0
	while i < i1:
		var j := mini(i + chunk, i1)
		var b := PaperKit.Builder.new(i)
		var uv := PackedVector2Array()
		for k in range(i, j):
			var d0 := minf(track.dist[k] - s0, s1 - track.dist[k])
			var d1 := minf(track.dist[k + 1] - s0, s1 - track.dist[k + 1])
			var f0 := clampf(d0 / 30.0, 0.0, 1.0)
			var f1 := clampf(d1 / 30.0, 0.0, 1.0)
			var cm0 := PaperKit.lin(col, f0)
			var cm1 := PaperKit.lin(col, f1)
			var hw0 := track.road_half_width(track.dist[k])
			var hw1 := track.road_half_width(track.dist[k + 1])
			# Match the road's full-width triangles exactly. Subdividing a twisted,
			# banked quad created intersecting planes and moving grey islands.
			var stops := [-1.0, 1.0]
			var cols0 := [cm0]
			var cols1 := [cm1]
			for q in 1:
				var a0 := _road_point(k, stops[q] * hw0, 0.045)
				var a1 := _road_point(k + 1, stops[q] * hw1, 0.045)
				var b0 := _road_point(k, stops[q + 1] * hw0, 0.045)
				var b1 := _road_point(k + 1, stops[q + 1] * hw1, 0.045)
				# Lit like the road under it: the quad's own slope and bank, not a flat up (on a ramp or crest a flat normal made the
				# overlay come out far darker or lighter than the road beside it).
				var qn := (a1 - a0).cross(b0 - a0)
				if qn.y < 0.0:
					qn = -qn
				qn = qn.normalized() if qn.length() > 0.0001 else Vector3.UP
				var first := b.v.size()
				b.quad4(a0, a1, b1, b0, qn, cols0[q], cols1[q], cols1[q], cols0[q])
				for vertex in range(first,b.v.size()):
					var left := b.v[vertex] == a0 or b.v[vertex] == a1
					uv.append(Vector2(0. if left else 1., 1. if _natural_road() else 0.))
		var mi := MeshInstance3D.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.v
		arrays[Mesh.ARRAY_NORMAL] = b.n
		arrays[Mesh.ARRAY_COLOR] = b.c
		arrays[Mesh.ARRAY_TEX_UV] = uv
		var strip := ArrayMesh.new()
		strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mi.mesh = strip
		mi.material_override = patch_material(kind)
		if not track.stacked_crossing.is_empty():
			# An overlay lying on the upper deck dissolves with it, or it would hide the car passing underneath.
			var up: float = track.stacked_crossing.upper
			var hf: float = track.stacked_crossing.half + 4.0
			if track.dist[j] > up - hf and track.dist[i] < up + hf:
				mi.material_override = fade_patch_mat(kind)
		terrain_cast(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		i = j


const BANK_CHUNK := 36
var _snow_bank_start := 0
var _snow_banks: Array[MeshInstance3D] = []
var _snow_compaction: Dictionary[Vector2i, float] = {}
var _dirty_snow_banks: Dictionary[int, bool] = {}


## Snow banks sit over the terrain shoulder and keep a record of tyre impacts.
var _sand_banks := false

func _make_edge_banks() -> void:
	if track.rx:
		return
	var snowy: bool = str(def.get("loc_id", "")) in ["alpine", "lakes", "taiga"] or kind() == "snow"
	_sand_banks = not snowy and def.loc_id in ["canyon","gorge"]
	if not snowy and not _sand_banks:
		return
	var i := track.index_at(track.start_s)
	var i_end := track.index_at(track.finish_s)
	_snow_bank_start = i
	while i < i_end:
		var j := mini(i + BANK_CHUNK, i_end)
		var mi := MeshInstance3D.new()
		mi.mesh = _snow_bank_mesh(i, j)
		mi.material_override = paper_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 260.0
		add_child(mi)
		_snow_banks.append(mi)
		i = j


func _bank_clear(s: float, side: int) -> bool:
	return track.barriers_at(s, side).is_empty() and track.bridge_at(s, 14.0).is_empty() and not track.on_stacked_span(s) and track.feature_at(s, "splash", 1.5).is_empty()


func _snow_bank_mesh(first: int, last: int) -> ArrayMesh:
	var col := Color(def.pal.ground).lerp(Color("#e6b479"),.35) if _sand_banks else Color("#f3f4f8")
	var crushed := col.darkened(.24) if _sand_banks else Color("#cdd8e9")
	var b := PaperKit.Builder.new(first)
	for side: int in [-1, 1]:
		var row := _bank_row(first, side)
		for i in range(first, last):
			var j := i + 1
			var next := _bank_row(j, side)
			if _bank_clear(track.dist[i], side) and _bank_clear(track.dist[j], side):
				var amount := maxf(_snow_compaction.get(Vector2i(i, side), 0.0), _snow_compaction.get(Vector2i(j, side), 0.0))
				for k in row.size()-1:
					var normal := (next[k]-row[k]).cross(row[k+1]-row[k]).normalized()
					if normal.y < 0:
						normal = -normal
					var tint := col.lerp(crushed,amount).darkened(.08*absf(normal.y-1.))
					b.quad(row[k],next[k],next[k+1],row[k+1],normal,PaperKit.lin(tint))
			row = next
	return b.mesh()


func _bank_row(i: int, side: int) -> PackedVector3Array:
	var s := track.dist[i]
	var hw := track.road_half_width(s)
	var cut: float = _snow_compaction.get(Vector2i(i, side), 0.0)
	var crest := 0.42 * (0.5 + 0.9 * absf(sin(s * 0.11 + float(def.seed))))
	var reach := track.shoulder_width(s, side)
	var row := PackedVector3Array()
	# Fade out before the ford so the shoulder cannot dam the water.
	var ford := track.feature_at(s, "splash", 8.)
	if not ford.is_empty():
		crest *= smoothstep(5.,11.,absf(s-float(ford.s)))
	if _sand_banks:
		crest *= .64 * smoothstep(-.7,.35,sin(s*.037+side))
	for k in 9:
		var u := k / 8.
		var offset := lerpf(.06,reach,u)
		var lat := side * (hw + offset)
		var xy := track.pts[i] + track.nrm[i] * lat
		var base := track.surface_height(xy,s,lat) + lerpf(ROAD_Y,.012,u)
		var profile := sin(PI*u)
		# Displaced loose material builds a smaller rolled lip on the far side.
		var lift := profile*profile*crest*(1.-cut*.92) + cut*crest*.32*exp(-65.*pow(absf(u-.76),2.))
		row.append(Vector3(xy.x,base+lift-.012,xy.y))
	return row


func bank_surface(s: float, lat: float) -> String:
	if _snow_banks.is_empty() or s < track.start_s or s > track.finish_s:
		return ""
	var side := 1 if lat > 0. else -1
	var beyond := absf(lat) - track.road_half_width(s)
	if beyond < .06 or beyond > track.shoulder_width(s,side) or not _bank_clear(s,side):
		return ""
	if _sand_banks and sin(s*.037+side) <= -.7:
		return ""
	return "sand" if _sand_banks else "deep snow"


func compact_snow_bank(s: float, lat: float, speed: float) -> void:
	if _snow_banks.is_empty() or speed < 0.25:
		return
	var side := 1 if lat > 0.0 else -1
	var beyond := absf(lat) - track.road_half_width(s)
	if beyond < 0.02 or beyond > track.shoulder_width(s,side) or not _bank_clear(s, side):
		return
	var end := track.index_at(track.finish_s)
	var near := track.index_at(s)
	var pressure := lerpf(0.55, 1.0, smoothstep(0.8, 9.0, speed))
	for i in range(maxi(near - 2, _snow_bank_start), mini(near + 3, end + 1)):
		var key := Vector2i(i, side)
		var amount := pressure * (1.0 - smoothstep(0.55, 3.2, absf(track.dist[i] - s)))
		if amount <= float(_snow_compaction.get(key, 0.0)) + 0.035:
			continue
		_snow_compaction[key] = amount
		# Both chunks share their boundary row.
		for row: int in [maxi(i - 1, _snow_bank_start), i]:
			@warning_ignore("integer_division")
			var chunk := (row - _snow_bank_start) / BANK_CHUNK
			if chunk < _snow_banks.size():
				_dirty_snow_banks[chunk] = true


func refresh_snow_banks() -> void:
	for chunk: int in _dirty_snow_banks:
		var first := _snow_bank_start + chunk * BANK_CHUNK
		var last := mini(first + BANK_CHUNK, track.index_at(track.finish_s))
		_snow_banks[chunk].mesh = _snow_bank_mesh(first, last)
	_dirty_snow_banks.clear()


## Sponsor arches spanning the road (like the slot-car track arches): a black tyre-band arch with yellow side
## trim and the sponsor's name across the front. A few per stage, on straight clear stretches.
## Solid footings for an arch or gantry: the legs stop the car like any other solid prop.
func _arch_leg_solids(base: Vector2, nrm: Vector2, leg_offset: float, r: float, kind := "arch") -> void:
	for sx: float in [-1.0, 1.0]:
		var q := base + nrm * sx * leg_offset
		var cell := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		if not scenery.obstacles.has(cell):
			scenery.obstacles[cell] = []
		scenery.obstacles[cell].append([q.x, q.y, r, -1, false, kind])


func _make_sponsor_arches() -> void:
	var want := 3
	var picked: Array = []
	var s := track.start_s + 90.0
	var cands: Array = []
	while s < track.finish_s - 60.0:
		var ok := track.bridge_at(s, 45).is_empty() and _clear_of_crossing(s, 16.0) == s
		for f: Dictionary in track.features:
			if absf(float(f.get("s", -999.0)) - s) < 60.0:
				ok = false
		if ok and not track.joker.is_empty() and s > float(track.joker.s0) - 40.0 and s < float(track.joker.s1) + 40.0:
			ok = false
		if ok and track.rx and absf(fposmod(s, track.length)) < 120.0:
			ok = false
		if ok:
			var k := 0.0
			for off in range(-3, 4):
				k += absf(float(track.curv[track.index_at(s + off * 5.0)]))
			cands.append([k, s])
		s += 10.0
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c: Array in cands:
		var far := true
		var cp := track.point_at(float(c[1]))
		for q: float in picked:
			var dq := absf(q - float(c[1]))
			if track.circuit:
				dq = minf(dq, track.length - dq)
			# Far apart along the lap and not close together on the map (a switchback can fold the road back).
			if dq < 220.0 or track.point_at(q).distance_to(cp) < 170.0:
				far = false
		if far:
			picked.append(float(c[1]))
		if picked.size() >= want:
			break
	var b := PaperKit.Builder.new(303)
	var n := 0
	arch_stations = picked.duplicate()
	for st: float in picked:
		var i := track.index_at(st)
		var hw := track.road_half_width(st) + 3.5
		var tan2 := track.tang[i]
		var base := track.pts[i]
		var nrm2 := track.nrm[i]
		var y0 := track.road_h_i(i)
		var height := 6.6
		var segs := 14
		var band := 1.5
		var depth := 1.1
		var black := PaperKit.lin(Color("#26262b"), 1.0)
		var black2 := PaperKit.lin(Color("#34343a"), 1.0)
		var night_arch := tod > 0 and ARCH_STYLE >= 1
		var yellow := PaperKit.lin(Color("#f2c630"), 0.0 if night_arch else 1.0)
		var fwd3 := Vector3(tan2.x, 0.0, tan2.y)
		var side3 := Vector3(nrm2.x, 0.0, nrm2.y)
		var base3 := Vector3(base.x, y0, base.y)
		_arch_leg_solids(base, nrm2, hw - band * 0.5, 1.1)
		for q in segs:
			var a0 := PI * float(q) / segs
			var a1 := PI * float(q + 1) / segs
			var o0 := base3 + side3 * cos(a0) * hw + Vector3(0, sin(a0) * height, 0)
			var o1 := base3 + side3 * cos(a1) * hw + Vector3(0, sin(a1) * height, 0)
			var i0 := base3 + side3 * cos(a0) * (hw - band) + Vector3(0, sin(a0) * (height - band), 0)
			var i1 := base3 + side3 * cos(a1) * (hw - band) + Vector3(0, sin(a1) * (height - band), 0)
			var df := fwd3 * depth * 0.5
			var col := black if q % 2 == 0 else black2
			# front and back faces, outer and inner surfaces
			b.quad(o0 + df, o1 + df, i1 + df, i0 + df, fwd3, col)
			b.quad(o1 - df, o0 - df, i0 - df, i1 - df, -fwd3, col)
			var am := (a0 + a1) * 0.5
			var up := (side3 * cos(am) + Vector3.UP * sin(am)).normalized()
			b.quad(o0 - df, o1 - df, o1 + df, o0 + df, up, col)
			b.quad(i1 - df, i0 - df, i0 + df, i1 + df, -up, col)
			# yellow trim fins along both edges of the outer face
			var fin := up * 0.12
			for sgn: float in [-1.0, 1.0]:
				var d2 := df * sgn
				b.quad(o0 + d2, o1 + d2, o1 + d2 + fin, o0 + d2 + fin, fwd3 * sgn, yellow)
		# feet
		for sx: float in [-1.0, 1.0]:
			b.box(base3 + side3 * sx * (hw - band * 0.5) + Vector3(0, 0.15, 0), Vector3(band + 0.4, 0.3, depth + 0.5), Transform3D(), Color("#1a1a1d"))
		# On a viaduct the feet stand beyond the deck: carry them on a shelf from the deck edge and a pier down to the ground.
		var arch_xf := Transform3D(Basis(Vector3.UP, track.heading_at(i)), base3)
		var shelf_c := Color("#a9a49a")
		for sx: float in [-1.0, 1.0]:
			var foot_xz := base + nrm2 * sx * (hw - band * 0.5)
			var ground := track.terrain.height(foot_xz) if track.terrain else y0
			if y0 - ground > 1.2:
				var inner := hw - 3.5
				var mid := (inner + hw) * 0.5
				b.box(Vector3(sx * mid, -0.2, 0), Vector3(hw - inner + 0.4, 0.5, depth + 1.4), arch_xf, shelf_c)
				b.box(Vector3(sx * (hw - band * 0.5), -(y0 - ground) * 0.5 - 0.3, 0), Vector3(1.5, y0 - ground - 0.4, 1.5), arch_xf, shelf_c)
		var sp: Array = Pieces.SPONSORS[(n + int(def.seed)) % Pieces.SPONSORS.size()]
		var word := String(sp[0]).to_upper()
		var rxm := hw - band * 0.5
		var rym := height - band * 0.5
		# Letter widths (metres) so the word can be laid along the arch.
		var widths: Array = []
		var total := 0.0
		for ch in word:
			var wch := Pieces.text_width(String(ch), 72) * (0.0105 / 0.009) * 1.08 + 0.04
			widths.append(wch)
			total += wch
		for fb: float in [1.0, -1.0]:
			var dirn := 1.0 if fb > 0.0 else -1.0   # reading direction along increasing/decreasing angle
			var consumed := 0.0
			for li in word.length():
				var centre_o: float = consumed + float(widths[li]) * 0.5 - total * 0.5
				consumed += float(widths[li])
				# Angle at arc distance centre_o from the apex (small steps of the ellipse).
				var ang := PI * 0.5
				var rem := absf(centre_o)
				var sgn := 1.0 if centre_o >= 0.0 else -1.0
				while rem > 0.0:
					var dsda := sqrt(pow(rxm * sin(ang), 2.0) + pow(rym * cos(ang), 2.0))
					var stp := minf(rem, dsda * 0.02)
					ang += sgn * dirn * (stp / dsda)
					rem -= stp
				var lpos := base3 + side3 * cos(ang) * rxm + Vector3(0, sin(ang) * rym, 0)
				var tangent := (-side3 * sin(ang) * rxm + Vector3.UP * cos(ang) * rym).normalized() * dirn
				var zf := fwd3 * fb
				var xdir := tangent
				var ydir := zf.cross(xdir).normalized()
				var label := Label3D.new()
				label.text = String(word[li])
				label.font_size = 72
				label.pixel_size = 0.0105
				label.modulate = Color("#fff2c8") if night_arch else Color("#f4efe4")
				label.outline_size = 0
				label.double_sided = false
				label.shaded = false
				label.transform = Transform3D(Basis(xdir, ydir, zf), lpos + zf * (depth * 0.5 + 0.03))
				add_child(label)
		# Night lighting variants.
		if tod > 0 and ARCH_STYLE >= 1:
			var apex := base3 + Vector3(0, height - band * 0.5, 0)
			var warm := Color("#ffd9a0")
			if ARCH_STYLE == 1:
				var hz := LightHalo.make(warm, 4.5, 0.55)
				add_child(hz)
				hz.global_position = apex + fwd3 * 0.8
			elif ARCH_STYLE == 2:
				# LED strip under the arch (a row of glowing dots) and a pool of light on the road beneath.
				for q in 16:
					var aa := PI * (float(q) + 0.5) / 16.0
					var dot := LightHalo.make(Color("#ffe2a8"), 0.9, 0.9)
					add_child(dot)
					dot.global_position = base3 + side3 * cos(aa) * (hw - band) + Vector3(0, sin(aa) * (height - band) - 0.1, 0)
				var pool := LightHalo.street(Color("#ffd9a0"), height - band, hw * 0.75, 0.55)
				add_child(pool)
				pool.global_position = base3 + Vector3(0, height - band, 0)
				# A real light as well, so the cars passing underneath are lit by the strip and not only the road.
				var under := OmniLight3D.new()
				under.light_color = Color("#ffd9a0")
				under.light_energy = 1.6
				under.omni_range = height * 1.7 + 3.0
				under.omni_attenuation = 1.3
				under.shadow_enabled = false
				fade_far_light(under, 60.0, 15.0)
				add_child(under)
				under.global_position = base3 + Vector3(0, height - band - 0.6, 0)
			else:
				# Floodlit from the feet: a lamp each side throwing warm light up the arch.
				for sx: float in [-1.0, 1.0]:
					var foot := base3 + side3 * sx * (hw - band * 0.5) + fwd3 * 1.2 + Vector3(0, 0.3, 0)
					var lamp := OmniLight3D.new()
					lamp.light_color = warm
					lamp.light_energy = 2.2
					lamp.omni_range = height
					lamp.position = foot + Vector3(0, 0.6, 0)
					fade_far_light(lamp, 60.0, 15.0)
					add_child(lamp)
					var gl := LightHalo.make(warm, 2.2, 0.9)
					add_child(gl)
					gl.global_position = foot
		n += 1
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Circuits: a chequered start line, painted grid boxes, and white dashes and direction arrows on tarmac straights.
func _rp(st: float, lat: float, lift: float) -> Vector3:
	var i := track.index_at(st)
	var p := track.point_at(st) + track.nrm[i] * lat
	return Vector3(p.x, ROAD_Y + track.road_h(st) + lat * track.bank_at(st) + lift, p.y)


func _paint(b: PaperKit.Builder, s0: float, s1: float, l0: float, l1: float, col: Color, lift := 0.048) -> void:
	# Painted lines wear: cut into small cells that each fade towards the road colour, with a few chipped away entirely
	# (more where cars drive, along the middle of the road). Dark paint (the chequers) stays crisp.
	if col.get_luminance() < 0.5 or Settings.fx_level() < 1:
		b.quad(_rp(s0, l0, lift), _rp(s1, l0, lift), _rp(s1, l1, lift), _rp(s0, l1, lift), Vector3.UP, col)
		return
	var road_c := PaperKit.lin(Color(def["pal"]["road"]), 1.0).lerp(Color(0.45, 0.45, 0.45), 0.5)
	var ns := maxi(int(ceilf((s1 - s0) / 0.5)), 1)
	var nl := maxi(int(ceilf((l1 - l0) / 0.5)), 1)
	for i in ns:
		for j in nl:
			var a0 := lerpf(s0, s1, float(i) / ns)
			var a1 := lerpf(s0, s1, float(i + 1) / ns)
			var m0 := lerpf(l0, l1, float(j) / nl)
			var m1 := lerpf(l0, l1, float(j + 1) / nl)
			var h := fposmod(sin(a0 * 12.9898 + m0 * 78.233 + float(def.seed % 97)) * 43758.5453, 1.0)
			var wear := h * h
			if wear > 0.9 and ns * nl > 3:
				continue
			b.quad(_rp(a0, m0, lift), _rp(a1, m0, lift), _rp(a1, m1, lift), _rp(a0, m1, lift), Vector3.UP, col.lerp(road_c, wear * 0.55))


func _make_road_markings() -> void:
	if not track.rx:
		return
	var white := PaperKit.lin(Color("#f4f0e4"), 1.0)
	var black := PaperKit.lin(Color("#2b2b2e"), 1.0)
	var b := PaperKit.Builder.new(404)
	var tarmac_only := func(st: float) -> bool:
		var pt: Dictionary = track.patch_at(st, 0.0)
		return pt.is_empty() or str(pt.get("kind", "tarmac")) == "tarmac"
	# Start/finish line: a chequered strip two squares deep.
	var hw0 := track.road_half_width(0.0) - 0.2
	var cells := 16
	for c in cells:
		for row in 2:
			var l0 := lerpf(-hw0, hw0, float(c) / cells)
			var l1 := lerpf(-hw0, hw0, float(c + 1) / cells)
			_paint(b, float(row) * 0.6, float(row + 1) * 0.6, l0, l1, white if (c + row) % 2 == 0 else black)
	# Grid boxes behind the line, where the cars actually stand.
	for row in 6:
		for col in 2:
			var s_c := fposmod(-5.0 - float(row) * 12.5 - (6.25 if col == 0 else 0.0), track.length)
			var lat_c := -2.7 if col == 0 else 2.7
			var half_l := 2.3
			var half_w := 1.15
			var e := 0.1
			_paint(b, s_c - half_l, s_c + half_l, lat_c - half_w, lat_c - half_w + e, white)
			_paint(b, s_c - half_l, s_c + half_l, lat_c + half_w - e, lat_c + half_w, white)
			_paint(b, s_c - half_l, s_c - half_l + e, lat_c - half_w, lat_c + half_w, white)
	# Dashes down the middle of tarmac straights.
	var sd := 40.0
	while sd < track.length - 40.0:
		var k := 0.0
		for off in range(-1, 3):
			k += absf(float(track.curv[track.index_at(sd + off * 4.0)]))
		var in_joker := not track.joker.is_empty() and sd > float(track.joker.s0) - 30.0 and sd < float(track.joker.s1) + 30.0
		if k < 0.012 and tarmac_only.call(sd) and tarmac_only.call(sd + 3.0) and not track.on_stacked_span(sd) and not in_joker:
			_paint(b, sd, sd + 3.0, -0.12, 0.12, white)
		sd += 9.0
	# Direction arrows before corners.
	for c: Dictionary in track.corners:
		var sa := float(c.s0) - 45.0
		if sa < 20.0 or not tarmac_only.call(sa):
			continue
		var turn := _turn_sign_marker(int(c.apex))
		for k2 in 3:
			var ss := sa - float(k2) * 6.0
			var lat_a := -turn * (track.road_half_width(ss) * 0.4)
			_paint(b, ss, ss + 2.6, lat_a - 0.4, lat_a + 0.4, white)
			b.quad(_rp(ss + 2.6, lat_a - 1.0, 0.048), _rp(ss + 4.2, lat_a, 0.048), _rp(ss + 2.6, lat_a + 1.0, 0.048), _rp(ss + 2.6, lat_a + 1.0, 0.048), Vector3.UP, white)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _turn_sign_marker(i: int) -> float:
	var a := track.tang[maxi(i - 6, 0)]
	var c := track.tang[mini(i + 6, track.tang.size() - 1)]
	return signf(a.x * c.y - a.y * c.x)


## Rally stages: crumbling road edge with scattered chips, and grass tufts and gravel spilling onto the verge.
func _make_verge_detail() -> void:
	if track.rx:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.seed) * 3 + 41
	var road := Color(def["pal"]["road"])
	var grass := Color(def["pal"]["f_mid"]) if def["pal"].has("f_mid") else Color("#6f9a4e")
	var s := track.start_s + 6.0
	var count := 0
	var b := PaperKit.Builder.new(505)
	while s < track.finish_s - 6.0:
		if track.bridge_at(s, 8).is_empty():
			for side: float in [-1.0, 1.0]:
				if not track.has_road_shoulder(s, side) or not track.barriers_at(s, side).is_empty():
					continue
				for piece in 2:
					var at := s + rng.randf_range(-2.0, 2.0)
					var i := track.index_at(at)
					var off := rng.randf_range(-0.18, 0.6) if piece == 0 else rng.randf_range(0.12, track.shoulder_width(at, side) * 0.80)
					var lat := (track.road_half_width(at) + off) * side
					var base := track.pts[i] + track.nrm[i] * lat
					var road_lift := ROAD_Y * (1.0 - smoothstep(0.0, track.shoulder_width(at, side), off))
					var y := track.surface_height(base, at, lat) + road_lift
					var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(base.x, y, base.y))
					if piece == 0 or rng.randf() < 0.2:
						var sz := rng.randf_range(0.08, 0.3) * (1.0 - off * 0.12)
						b.box(Vector3(0, sz * 0.3, 0), Vector3(sz * 1.4, sz * 0.6, sz), xf, road.darkened(rng.randf_range(0.0, 0.3)).lerp(Color("#8d8a82"), rng.randf() * 0.5))
					if piece == 1 and rng.randf() < 0.7:
						# grass clump: more and taller blades the further it sits from the tarmac
						var nb := 3 + int(off)
						for blade in nb:
							var bh := 0.2 + rng.randf() * 0.14 + off * 0.07
							var bx := Transform3D(Basis(Vector3.UP, blade * 1.1), Vector3.ZERO)
							b.box(Vector3((blade - nb * 0.5) * 0.05, bh * 0.5, 0), Vector3(0.035, bh, 0.035), xf * bx * Transform3D(Basis(Vector3.BACK, (blade - nb * 0.5) * 0.3), Vector3.ZERO), grass.lerp(Color("#c9b878"), rng.randf() * 0.4))
						if rng.randf() < 0.12:   # the odd wildflower
							b.box(Vector3(0.04, 0.34 + off * 0.05, 0), Vector3(0.06, 0.06, 0.06), xf, [Color("#e8d04a"), Color("#d56fa0"), Color("#f2efe4")][rng.randi() % 3])
				count += 1
		s += rng.randf_range(3.0, 6.0)
		if count % 40 == 39:
			var mi := MeshInstance3D.new()
			mi.mesh = b.mesh()
			mi.material_override = paper_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 120.0
			add_child(mi)
			b = PaperKit.Builder.new(505 + count)
			count += 1
	var last := MeshInstance3D.new()
	last.mesh = b.mesh()
	last.material_override = paper_mat
	last.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	last.visibility_range_end = 120.0
	add_child(last)


## Reflector posts close to the road edge, alternating sides every ~20 m: nearby fast-moving objects are what
## makes speed readable. (Circuits already have walls.)
func _make_markers() -> void:
	if track.rx:
		return
	var b := PaperKit.Builder.new(77)
	var cream := Color("#efe8d6")
	var red := Color("#c8553d")
	var chunk_start := 0
	var side := 1.0
	var s := track.start_s + 14.0
	var count := 0
	var meshes: Array = []
	while s < track.finish_s - 10.0:
		var i := track.index_at(s)
		if track.barriers_at(s, side).is_empty() and track.bridge_at(s, 10).is_empty() and not track.on_stacked_span(s):
			var p: Vector2 = track.pts[i] + track.nrm[i] * side * (track.road_half_width(s) + 1.1)
			var y := (track.terrain.height(p) if track.terrain else track.elev[i]) + 0.0
			var xf := Transform3D(Basis(Vector3.UP, track.heading_at(i)), Vector3(p.x, y, p.y))
			b.box(Vector3(0, 0.45, 0), Vector3(0.11, 0.9, 0.11), xf, cream)
			b.box(Vector3(0, 0.78, 0), Vector3(0.12, 0.16, 0.12), xf, red)
			b.box(Vector3(0, 0.9, 0), Vector3(0.09, 0.03, 0.09), xf, Color("#2b2b2e"))
			count += 1
			if count % 40 == 0:
				var mi := MeshInstance3D.new()
				mi.mesh = b.mesh()
				mi.material_override = paper_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 200.0
				add_child(mi)
				b = PaperKit.Builder.new(77 + count)
		side = -side
		s += 20.0
	var last := MeshInstance3D.new()
	last.mesh = b.mesh()
	last.material_override = paper_mat
	last.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	last.visibility_range_end = 200.0
	add_child(last)


var _wear: Array = []   # [lap needed, MeshInstance3D] grooves that darken as laps pass


## Circuits: the racing grooves in loose sectors get darker and wider lap by lap.
func set_lap_wear(lap: int) -> void:
	for w: Array in _wear:
		(w[1] as MeshInstance3D).visible = lap >= int(w[0])


## Cheap relief for loose sectors (no per-pixel work): loose berms along both shoulders, scattered stones and,
## on mud, dark puddles. It is all plain geometry in the one paper material.
func _surface_relief(s0: float, s1: float, col: Color, kind: String) -> void:
	if kind in ["tarmac", "ford"] or Settings.fx_level() < 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s0 * 7.0) + kind.hash()
	var b := PaperKit.Builder.new(int(s0) + 3)
	var soft := PaperKit.Builder.new(int(s0) + 5)   # flat soft-edged pieces (berms, rut lips, puddles): alpha-blended by the patch shader
	var i0 := track.index_at(s0)
	var i1 := track.index_at(s1)
	var light_c := col.lightened(0.16)
	var dark_c := col.darkened(0.22)
	var hmax: float = float({"sand": 0.045, "mud": 0.07, "snow": 0.16, "chalk": 0.07, "fine_gravel": 0.07}.get(kind, 0.09))
	for k in range(i0, i1):
		if track.on_stacked_span(track.dist[k], 1.5):
			continue   # the bridge deck dissolves as a whole: loose berms on it would stay behind as floating strips
		var d0 := minf(track.dist[k] - s0, s1 - track.dist[k])
		var d1 := minf(track.dist[k + 1] - s0, s1 - track.dist[k + 1])
		var f0 := clampf(d0 / 8.0, 0.0, 1.0)
		var f1 := clampf(d1 / 8.0, 0.0, 1.0)
		var hw0 := track.road_half_width(track.dist[k]) - 0.15
		var hw1 := track.road_half_width(track.dist[k + 1]) - 0.15
		# A berm that wanders a little in height, so it reads as heaped loose material.
		var w0 := 0.7 + 0.5 * absf(sin(track.dist[k] * 0.37 + s0))
		var w1 := 0.7 + 0.5 * absf(sin(track.dist[k + 1] * 0.37 + s0))
		for side: float in [-1.0, 1.0]:
			var a0 := _road_point(k, side * hw0 * 0.78, 0.045)
			var a1 := _road_point(k + 1, side * hw1 * 0.78, 0.045)
			var c0 := _road_point(k, side * hw0 * 0.88, 0.045 + hmax * f0 * w0)
			var c1 := _road_point(k + 1, side * hw1 * 0.88, 0.045 + hmax * f1 * w1)
			var e0 := _road_point(k, side * hw0 * 0.99, 0.045)
			var e1 := _road_point(k + 1, side * hw1 * 0.99, 0.045)
			# The inner edge of the berm is transparent, so it rises out of the surface instead of starting on a line.
			var fk0 := minf(f0 * 1.6, 1.0)
			var fk1 := minf(f1 * 1.6, 1.0)
			soft.quad4(a0, a1, c1, c0, Vector3.UP, PaperKit.lin(light_c, 0.0), PaperKit.lin(light_c, 0.0), PaperKit.lin(light_c, fk1), PaperKit.lin(light_c, fk0))
			soft.quad4(c0, c1, e1, e0, Vector3.UP, PaperKit.lin(dark_c, fk0), PaperKit.lin(dark_c, fk1), PaperKit.lin(dark_c, fk1 * 0.7), PaperKit.lin(dark_c, fk0 * 0.7))
	# Deep ruts in mud and snow: a raised lip along each side of both wheel tracks, and (on circuits) darker
	# worn grooves that appear as laps pass.
	if kind in ["mud", "snow"]:
		var lip_col := PaperKit.lin(col.darkened(0.1) if kind == "mud" else col.lightened(0.04), 1.0)   # (alpha set per corner below)
		var rut_wear := [PaperKit.Builder.new(int(s0) + 9), PaperKit.Builder.new(int(s0) + 10)]
		for k in range(i0, i1):
			var fk0 := clampf(minf(track.dist[k] - s0, s1 - track.dist[k]) / 6.0, 0.0, 1.0)
			var fk1 := clampf(minf(track.dist[k + 1] - s0, s1 - track.dist[k + 1]) / 6.0, 0.0, 1.0)
			var hwk0 := track.road_half_width(track.dist[k]) - 0.15
			var hwk1 := track.road_half_width(track.dist[k + 1]) - 0.15
			for rut: float in [-0.37, 0.37]:
				for edge: float in [-0.3, 0.3]:
					var la0 := rut * hwk0 + edge
					var la1 := rut * hwk1 + edge
					var lip_h := 0.055 * fk0
					var lip_h2 := 0.055 * fk1
					var q0 := _road_point(k, la0 - 0.09, 0.045)
					var q1 := _road_point(k + 1, la1 - 0.09, 0.045)
					var q2 := _road_point(k + 1, la1, 0.045 + lip_h2)
					var q3 := _road_point(k, la0, 0.045 + lip_h)
					var q4 := _road_point(k + 1, la1 + 0.09, 0.045)
					var q5 := _road_point(k, la0 + 0.09, 0.045)
					var lc_edge := Color(lip_col.r, lip_col.g, lip_col.b, 0.0)
					var lc_top := Color(lip_col.r, lip_col.g, lip_col.b, fk0)
					var lc_top2 := Color(lip_col.r, lip_col.g, lip_col.b, fk1)
					soft.quad4(q0, q1, q2, q3, Vector3.UP, lc_edge, lc_edge, lc_top2, lc_top)
					soft.quad4(q3, q2, q4, q5, Vector3.UP, lc_top, lc_top2, lc_edge, lc_edge)
				if track.circuit:
					for lvl in 2:
						var wb: PaperKit.Builder = rut_wear[lvl]
						var wd := 0.32 + 0.12 * lvl
						var w0 := rut * hwk0
						var w1 := rut * hwk1
						var dark_w := PaperKit.lin(col.darkened(0.38), 1.0)
						wb.quad(_road_point(k, w0 - wd, 0.049), _road_point(k + 1, w1 - wd, 0.049),
							_road_point(k + 1, w1 + wd, 0.049), _road_point(k, w0 + wd, 0.049), Vector3.UP, dark_w)
		if track.circuit:
			for lvl in 2:
				var wm := MeshInstance3D.new()
				wm.mesh = (rut_wear[lvl] as PaperKit.Builder).mesh()
				wm.material_override = paper_mat
				wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wm.visible = false
				add_child(wm)
				_wear.append([2 if lvl == 0 else 4, wm])
	# Stones and clods, gathering toward the shoulders where tyres throw them.
	var s := s0 + 3.0
	while s < s1 - 3.0 and kind != "snow":
		var i := track.index_at(s)
		var hw := track.road_half_width(s) - 0.3
		if track.on_stacked_span(s, 1.5):
			s += 2.6
			continue
		for q in 4:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var lat := side * hw * lerpf(0.15, 0.97, pow(rng.randf(), 0.55))
			var size := rng.randf_range(0.09, 0.26)
			var pos := _road_point(i, lat, 0.045 + size * 0.3)
			var tone := col.darkened(rng.randf_range(-0.1, 0.35))
			b.box(Vector3.ZERO, Vector3(size * rng.randf_range(0.8, 1.5), size * 0.6, size * rng.randf_range(0.8, 1.4)),
				Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos), tone)
		s += 2.6
	if kind == "mud":
		var sp := s0 + 6.0
		while sp < s1 - 8.0:
			if track.on_stacked_span(sp, 8.0):
				sp += 12.0
				continue
			var im := track.index_at(sp)
			var lat_m := rng.randf_range(-0.6, 0.6) * (track.road_half_width(sp) - 1.0)
			var len_m := rng.randf_range(3.0, 7.0)
			var wid := rng.randf_range(1.0, 2.4)
			var pud := PaperKit.lin(col.darkened(0.38), 0.85)
			var rim := Color(pud.r, pud.g, pud.b, 0.0)
			# A puddle is a ragged blob that is darkest at its heart, not a rectangle.
			var heart := _road_point(im, lat_m, 0.05)
			var ring: Array[Vector3] = []
			for ang in 12:
				var th := TAU * float(ang) / 12.0
				var jit := 0.8 + 0.4 * fposmod(sin(float(ang) * 7.3 + sp) * 43.7, 1.0)
				ring.append(_road_point(track.index_at(sp + len_m * 0.5 + sin(th) * len_m * 0.5 * jit), lat_m + cos(th) * wid * 0.5 * jit, 0.05))
			heart = _road_point(track.index_at(sp + len_m * 0.5), lat_m, 0.05)
			for ang in 12:
				soft.tri3(heart, ring[ang], ring[(ang + 1) % 12], Vector3.UP, pud, rim, rim)
			sp += rng.randf_range(10.0, 22.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var smi := MeshInstance3D.new()
	smi.mesh = soft.mesh()
	smi.material_override = patch_material(kind)
	terrain_cast(smi)
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)


## Tarmac wear: darker repair patches and thin cracks scattered round the lap (geometry only).
func _tarmac_wear() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.seed) * 13 + 5
	var b := PaperKit.Builder.new(41)
	var patch_col := PaperKit.lin(Color(Rallycross.SURFACES["tarmac"].color).darkened(0.05), 1.0)
	var crack_col := PaperKit.lin(Color(Rallycross.SURFACES["tarmac"].color).darkened(0.38), 1.0)
	var s := 24.0
	while s < track.length - 24.0:
		var pt: Dictionary = track.patch_at(s, 0.0)
		var tarmac_here: bool = pt.is_empty() or str(pt.get("kind", "tarmac")) == "tarmac"
		if tarmac_here and not track.on_stacked_span(s):
			var i := track.index_at(s)
			var hw := track.road_half_width(s) - 1.0
			if false:
				var lat := rng.randf_range(-0.7, 0.7) * hw
				var len_p := rng.randf_range(2.5, 6.0)
				var wid := rng.randf_range(1.6, 3.4)
				var i2 := track.index_at(s + len_p)
				b.quad(_road_point(i, lat - wid * 0.5, 0.036), _road_point(i2, lat - wid * 0.5, 0.036),
					_road_point(i2, lat + wid * 0.5, 0.036), _road_point(i, lat + wid * 0.5, 0.036), Vector3.UP, patch_col)
			if rng.randf() < 0.5:
				# A crack: a short zig-zag of thin strips.
				var lat_c := rng.randf_range(-0.8, 0.8) * hw
				var step_c := rng.randf_range(0.5, 1.1)
				var cur := lat_c
				var ss := s
				for seg in 5:
					var nxt := cur + rng.randf_range(-0.6, 0.6)
					var ia := track.index_at(ss)
					var ib := track.index_at(ss + step_c)
					b.quad(_road_point(ia, cur - 0.02, 0.037), _road_point(ib, nxt - 0.02, 0.037),
						_road_point(ib, nxt + 0.02, 0.037), _road_point(ia, cur + 0.02, 0.037), Vector3.UP, crack_col)
					cur = nxt
					ss += step_c
		s += rng.randf_range(12.0, 30.0)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## World point at a lateral offset from the centre line, following altitude and banking.
func _road_point(i: int, lat: float, lift: float) -> Vector3:
	var p := track.pts[i] + track.nrm[i] * lat
	return Vector3(p.x, ROAD_Y + track.road_h_i(i) + lat * track.bank_slope(i) + lift, p.y)


## The Joker lane: its own paper road beside the main one, with skirts down to the ground.
func _make_joker_lane() -> void:
	var jk := track.joker
	var col := Color(Rallycross.SURFACES[jk.surf].color)
	var side_col := PaperKit.lin(col.darkened(0.45), 1.0)
	var top := PaperKit.lin(col, 1.0)
	var groove := PaperKit.lin(col.darkened(0.09), 1.0)
	var b := PaperKit.Builder.new(91)
	var finish := PaperKit.Builder.new(92)
	var side := float(jk.side)
	for k in range(int(jk.i0), int(jk.i1)):
		var inner0 := side * float(jk.lo[k])
		var inner1 := side * float(jk.lo[k + 1])
		var outer0 := side * float(jk.hi[k])
		var outer1 := side * float(jk.hi[k + 1])
		var edge0 := _road_point(k, side * track.widths[k] * 0.5, 0)
		var edge1 := _road_point(k + 1, side * track.widths[k + 1] * 0.5, 0)
		var in0 := _road_point(k, inner0, 0)
		var in1 := _road_point(k + 1, inner1, 0)
		var out0 := _road_point(k, outer0, 0)
		var out1 := _road_point(k + 1, outer1, 0)
		b.quad(edge0, edge1, in1, in0, Vector3.UP, groove)
		b.quad(in0, in1, out1, out0, Vector3.UP, top)
		var normal := (out1 - in0).cross(out0 - in1).normalized()
		if normal.y < 0:
			normal = -normal
		var lift := Vector3.UP * 0.035
		finish.quad(in0 + lift, in1 + lift, out1 + lift, out0 + lift, normal, top)
		var toe0 := _road_point(k, outer0 + side * 1.8, 0)
		var toe1 := _road_point(k + 1, outer1 + side * 1.8, 0)
		toe0.y = track.terrain.height(Vector2(toe0.x, toe0.z))
		toe1.y = track.terrain.height(Vector2(toe1.x, toe1.z))
		b.quad(out0, out1, toe1, toe0, Vector3.UP, side_col)
	for builder: PaperKit.Builder in [b, finish]:
		var mi := MeshInstance3D.new()
		mi.mesh = builder.mesh()
		mi.material_override = paper_mat if builder == b else patch_material(str(jk.surf))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Rumble strips on the inside of the marked corners: raised, domed red and white blocks with their own
## end faces and a darker edge, standing proud of the tarmac like real rumble kerbs.
func _make_kerbs() -> void:
	var b := PaperKit.Builder.new(33)
	var made := false
	for range_f: Array in def.rx.get("kerbs", []):
		var s0 := float(range_f[0]) * track.length
		var s1 := float(range_f[1]) * track.length
		var k := s0
		var n := 0
		while k < s1:
			var i := track.index_at(k)
			var i2 := track.index_at(k + 2.0)
			var base := Color("#c8553d") if n % 2 == 0 else PaperKit.CREAM
			var top := PaperKit.lin(base, 1.0)
			var face := PaperKit.lin(base.darkened(0.22), 1.0)
			for side in [-1.0, 1.0]:
				var hw := track.road_half_width(k)
				var hw2 := track.road_half_width(k + 2.0)
				# Profile across the strip: flush at the inner edge, a ridge in the middle, a lower rounded lip outside.
				var offs := [1.15, 0.65, 0.12]
				var lifts := [0.02, 0.14, 0.07]
				var p0: Array[Vector3] = []
				var p1: Array[Vector3] = []
				for q in 3:
					p0.append(_road_point(i, side * (hw - offs[q]), lifts[q]))
					p1.append(_road_point(i2, side * (hw2 - offs[q]), lifts[q]))
				# Two sloped top faces (inner flank and outer flank).
				b.quad(p0[0], p1[0], p1[1], p0[1], Vector3.UP, top)
				b.quad(p0[1], p1[1], p1[2], p0[2], Vector3.UP, top)
				# Outer lip face down to the road, and the two end faces that give each block its depth.
				var down0 := _road_point(i, side * (hw - offs[2]), 0.0)
				var down1 := _road_point(i2, side * (hw2 - offs[2]), 0.0)
				b.quad(p0[2], p1[2], down1, down0, Vector3(side, 0, 0), face)
				var inner0 := _road_point(i, side * (hw - offs[0]), 0.0)
				var mid0 := _road_point(i, side * (hw - offs[1]), 0.0)
				var inner1 := _road_point(i2, side * (hw2 - offs[0]), 0.0)
				var mid1 := _road_point(i2, side * (hw2 - offs[1]), 0.0)
				b.quad(inner0, p0[0], p0[1], mid0, Vector3(0, 0, -1), face)
				b.quad(mid0, p0[1], p0[2], down0, Vector3(0, 0, -1), face)
				b.quad(p1[0], inner1, mid1, p1[1], Vector3(0, 0, 1), face)
				b.quad(p1[1], mid1, down1, p1[2], Vector3(0, 0, 1), face)
				made = true
			k += 2.0
			n += 1
	if made:
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = paper_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Slides a station out of the stacked crossing (both its roads, with a margin) so arches and banners never stand under or inside the bridge.
func _clear_of_crossing(s: float, margin := 14.0) -> float:
	if track.stacked_crossing.is_empty():
		return s
	var half: float = float(track.stacked_crossing.half) + margin
	for key in ["lower", "upper"]:
		var c: float = track.stacked_crossing[key]
		if absf(s - c) < half:
			return c + (half if s >= c else -half)
	return s


func _make_gantries() -> void:
	if track.rx:
		return   # circuits have their own braced start gantry (RxProps); a second arch would double up
	var timing_lines := [[track.start_s, false]] if track.circuit else [[track.start_s, false], [track.finish_s, true]]
	for pair in timing_lines:
		var s_line: float = pair[0]
		var s: float = _clear_of_crossing(s_line)
		var i := track.index_at(s)
		var p := track.pts[i]
		var mi := MeshInstance3D.new()
		mi.mesh = Pieces.arch(track.road_half_width(s) * 2.0 + 1.4, pair[1])
		mi.material_override = paper_mat
		mi.position = Vector3(p.x, track.elev[i], p.y)
		mi.rotation.y = track.heading_at(i)
		add_child(mi)
		_arch_leg_solids(p, track.nrm[i], track.road_half_width(s) + 0.7, 0.9, "gantry")
		_marshal_post(s, "finish" if pair[1] else "start")
		# Painted line across the road.
		var line := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(track.road_half_width(s) * 2.0, 0.01, 0.5)
		line.mesh = bm
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color("#efe3c8")
		lm.roughness = 1.0
		lm.metallic_specular = 0.0
		line.material_override = lm
		var il := track.index_at(s_line)
		line.position = Vector3(track.pts[il].x, track.road_h_i(il) + ROAD_Y + 0.006, track.pts[il].y)
		line.rotation.y = track.heading_at(il)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(line)
		var rng := RandomNumberGenerator.new()
		rng.seed = int(def.seed) + i
		for row in 3:
			var approach := s + (row+1)*6.0 * (-1.0 if pair[1] else 1.0)
			var j := track.index_at(approach)
			for side: float in [-1,1]:
				var xy := track.pts[j] + track.nrm[j]*side*(track.width*0.5+1.4)
				if not track.terrain.supports_prop(xy, 1.0):
					continue
				var flag := MeshInstance3D.new()
				flag.mesh = Pieces.feather_flag(rng).mesh
				flag.material_override = paper_mat
				flag.position = Vector3(xy.x, track.terrain.height(xy), xy.y)
				flag.rotation.y = track.heading_at(j) + PI
				add_child(flag)
		var j := track.index_at(_clear_of_crossing(s + (-30 if pair[1] else 30)))
		var portal := MeshInstance3D.new()
		portal.mesh = Pieces.split_gantry(track.width+4.0)
		portal.position = Vector3(track.pts[j].x,track.road_h_i(j),track.pts[j].y)
		portal.rotation.y = track.heading_at(j)
		portal.material_override = paper_mat
		add_child(portal)
		var sponsor := Label3D.new()
		sponsor.text = "Polyform Studio" if pair[1] else "Paper Rally"
		sponsor.font_size = 64
		sponsor.pixel_size = 0.011
		sponsor.position = Vector3(0,4.5,-0.18)
		sponsor.rotation.y = PI
		portal.add_child(sponsor)
	# Intermediate split banners on clear sections of the organised road rallies.
	if def["loc_id"] in ["meadow", "harbour", "alpine", "autumn"]:
		for fraction: float in [0.34, 0.69]:
			var split := track.length * fraction
			for attempt in 16:
				var idx := track.index_at(split)
				var at := track.pts[idx]
				if track.bridge_at(split, 20).is_empty() and _clear_of_crossing(split, 8.0) == split and not track.overlaps_water(at, track.width) and absf(track.heights[idx]) < 0.1 and track.feature_at(split, "chicane", 20).is_empty():
					var gantry := MeshInstance3D.new()
					gantry.mesh = Pieces.split_gantry(track.width + 4.0)
					gantry.material_override = paper_mat
					gantry.position = Vector3(at.x, track.road_h_i(idx), at.y)
					gantry.rotation.y = track.heading_at(idx)
					add_child(gantry)
					var sign_text := Label3D.new()
					sign_text.text = "SPLIT  1" if fraction < 0.5 else "SPLIT  2"
					sign_text.font_size = 64
					sign_text.pixel_size = 0.011
					sign_text.modulate = PaperKit.CREAM
					sign_text.outline_size = 0
					sign_text.position = Vector3(0, 4.5, -0.18)
					sign_text.rotation.y = PI
					gantry.add_child(sign_text)
					_marshal_post(split,"split")
					break
				split += 10.0


## A round fade from solid to fully clear at the edge of the square it is drawn on. (The glow texture used before kept full
## opacity and only darkened its colour, so its edge showed as a dark square on the road.)
static var _disc_tex: GradientTexture2D


static func _soft_disc() -> GradientTexture2D:
	if _disc_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_disc_tex = GradientTexture2D.new()
		_disc_tex.gradient = g
		_disc_tex.fill = GradientTexture2D.FILL_RADIAL
		_disc_tex.fill_from = Vector2(0.5, 0.5)
		_disc_tex.fill_to = Vector2(1.0, 0.5)
		_disc_tex.width = 128
		_disc_tex.height = 128
	return _disc_tex


func _make_puddles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def["seed"]) + 99
	var meshes: Array = []
	for i in 3:
		meshes.append(Pieces.puddle(rng))
	for pd in scenery.puddles:
		var p: Vector2 = pd[0]
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[rng.randi() % meshes.size()]
		mi.material_override = paper_mat
		var ps: float = track.project(p, track.nearest_global(p))[1]
		mi.position = Vector3(p.x, track.road_h(ps) + ROAD_Y + 0.012, p.y)
		var tangent := track.tang[track.index_at(ps)]
		var slope := (track.road_h(ps + 1.0) - track.road_h(ps - 1.0)) * 0.5
		var normal := Vector3(-tangent.x * slope, 1.0, -tangent.y * slope).normalized()
		mi.basis = Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, rng.randf() * TAU)
		var sc: float = pd[1] / 1.5
		mi.scale = Vector3(sc, 1.0, sc)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = float(Settings.g("draw_distance"))
		add_child(mi)
		_puddle_pts.append(mi)
		if Settings.fx_level() >= 1:
			# A feathered wet margin round the printed puddle, so its edge melts into the road instead of ending in a cut line.
			var rim := MeshInstance3D.new()
			var rq := QuadMesh.new()
			rq.size = Vector2(5.4, 5.4)
			var rm := StandardMaterial3D.new()
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rm.albedo_texture = _soft_disc()
			rm.albedo_color = Color(0.20, 0.24, 0.27, 0.55)
			rm.cull_mode = BaseMaterial3D.CULL_DISABLED
			rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			rm.roughness = 1.0
			rim.mesh = rq
			rim.material_override = rm
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rim.rotation = Vector3(-PI * 0.5, 0, 0)
			rim.position = Vector3(0, -0.006, 0)
			mi.add_child(rim)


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


func patch_color(label: String) -> Color:
	var base_road := Color(def.pal.road)
	return {"gravel": base_road.lightened(0.18), "mud": Color("#86694c"), "ice": Color("#c9dcea"), "deep snow": Color("#f4f5f8"), "bare road": Color("#66625b")}[label]


## Visuals for the hazards: water splashes, chicane bales (solid), surface patches, ramp struts.
func _make_hazards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def["seed"]) + 501
	var lay := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	for f in track.features:
		var i: int = f.get("i", track.index_at(f["s"]))
		var p := track.pts[i]
		var hd := track.heading_at(i)
		match f["type"]:
			"splash":
				var wl := float(f.reach)
				var stream := _water_sheet(wl * 2.0, 3.6, Color("#7895a4"), i, track.width * 0.5)
				stream.position = Vector3(p.x, float(f["water_y"]), p.y)
				stream.rotation.y = hd + PI * 0.5
				add_child(stream)
				_riverbanks(stream, wl * 2.0, 3.6, i, track.width * 0.5 + 1.0)
			"jump", "crest":
				# Posts under the ramp edges so it reads as a built paper ramp.
				for s_off in range(int(f["s0"]) + 2, int(f["s1"]), 3):
					var j := track.index_at(s_off)
					var h := track.heights[j]
					if h < 0.25:
						continue
					for side in [1.0, -1.0]:
						var q = track.pts[j] + track.nrm[j] * side * (track.road_half_width(s_off) - 0.15)
						var post := MeshInstance3D.new()
						var bm := BoxMesh.new()
						bm.size = Vector3(0.18, h, 0.18)
						post.mesh = bm
						post.material_override = _flat_mat(Color("#6a4a32"))
						bm.size = Vector3(0.18, h + 0.6, 0.18)
						post.position = Vector3(q.x, track.elev[j] - 0.6 + (h + 0.6) * 0.5, q.y)
						add_child(post)
	for pt in track.patches:
		if pt.get("rx", false) or OS.get_cmdline_user_args().has("--nopatch"):
			continue   # rallycross sectors are drawn by _make_rx_surfaces
		var b := PaperKit.Builder.new(rng.randi())
		var len_s: float = float(pt["s1"]) - float(pt["s0"])
		var col := patch_color(pt.kind)
		# A patch fades into the road instead of starting on a line: along its ends over about 14 m, and across any edge that
		# is not the road's own edge over about 1.8 m. Every corner carries its own alpha; the patch shader frays it with noise.
		var half_w := track.width * 0.5
		var muddy: bool = pt.kind == "mud"
		var steps := maxi(2, ceili(len_s / (.65 if muddy else 2.)))
		var cols_n := maxi(2, ceili((float(pt.lat1) - float(pt.lat0)) / (.17 if muddy else 1.3)))
		var weight := func(sv: float, lv: float) -> float:
			var w := clampf(minf(sv - float(pt.s0), float(pt.s1) - sv) / 14.0, 0.0, 1.0)
			if float(pt.lat0) > -half_w + 0.05:
				w = minf(w, smoothstep(0.0, 1.8, lv - float(pt.lat0)))
			if float(pt.lat1) < half_w - 0.05:
				w = minf(w, smoothstep(0.0, 1.8, float(pt.lat1) - lv))
			return w
		for k in steps:
			var s_a := lerpf(pt.s0, pt.s1, k / float(steps))
			var s_b := lerpf(pt.s0, pt.s1, (k + 1) / float(steps))
			var na := track.nrm[track.index_at(s_a)]
			var nb := track.nrm[track.index_at(s_b)]
			var pa := track.point_at(s_a)
			var pb := track.point_at(s_b)
			var y_a := track.road_h(s_a) + ROAD_Y + 0.027
			var y_b := track.road_h(s_b) + ROAD_Y + 0.027
			for c in cols_n:
				var l0 := lerpf(pt.lat0, pt.lat1, c / float(cols_n))
				var l1 := lerpf(pt.lat0, pt.lat1, (c + 1) / float(cols_n))
				var w00: float = weight.call(s_a, l0)
				var w01: float = weight.call(s_a, l1)
				var w10: float = weight.call(s_b, l0)
				var w11: float = weight.call(s_b, l1)
				if maxf(maxf(w00, w01), maxf(w10, w11)) < 0.03:
					continue
				var q0 := pa + na * l0
				var q1 := pa + na * l1
				var q2 := pb + nb * l1
				var q3 := pb + nb * l0
				var a0 := Vector3(q0.x,y_a+l0*track.bank_at(s_a),q0.y)
				var a1 := Vector3(q1.x,y_a+l1*track.bank_at(s_a),q1.y)
				var b0 := Vector3(q3.x,y_b+l0*track.bank_at(s_b),q3.y)
				var b1 := Vector3(q2.x,y_b+l1*track.bank_at(s_b),q2.y)
				if muddy:
					a0.y += w00*Track.rut_height(s_a,l0)
					a1.y += w01*Track.rut_height(s_a,l1)
					b0.y += w10*Track.rut_height(s_b,l0)
					b1.y += w11*Track.rut_height(s_b,l1)
				var norm := (b0-a0).cross(a1-a0).normalized()
				b.quad4(a0,b0,b1,a1,norm if norm.y>0 else -norm,
					PaperKit.lin(col,w00),PaperKit.lin(col,w10),PaperKit.lin(col,w11),PaperKit.lin(col,w01))
				var wm: float = weight.call((s_a + s_b) * 0.5, (l0 + l1) * 0.5)
				if wm > 0.9 and pt.kind == "ice" and k % 4 == 2 and c == cols_n / 2:
					var ia := pa + na * lerpf(pt.lat0, pt.lat1, 0.27)
					var ib := pb + nb * lerpf(pt.lat0, pt.lat1, 0.46)
					var slim := Vector3(na.x, 0, na.y) * 0.045
					b.quad(Vector3(ia.x, y_a + 0.009, ia.y) - slim, Vector3(ia.x, y_a + 0.009, ia.y) + slim, Vector3(ib.x, y_b + 0.009, ib.y) + slim, Vector3(ib.x, y_b + 0.009, ib.y) - slim, Vector3.UP, PaperKit.lin(Color("#e0ebee"), 0.6))
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = patch_material(str(pt["kind"]))
		terrain_cast(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var relief_kind: String = {"gravel": "fine_gravel", "mud": "mud", "deep snow": "snow"}.get(str(pt["kind"]), "")
		if relief_kind != "":
			_surface_relief(float(pt["s0"]), float(pt["s1"]), col, relief_kind)


const BARRIER_LAT := 0.75   # metres outside the road edge

var _bar_meshes := {}


## A Blender barrier section (assets/props), optionally with its #ff00ff stripe repainted; null when the glb is unavailable.
func _bar_mesh(prop: String, paint := Color(0, 0, 0, 0)) -> ArrayMesh:
	var key := prop + paint.to_html()
	if not _bar_meshes.has(key):
		_bar_meshes[key] = PropLib.tinted(prop, paint) if paint.a > 0.0 else PropLib.mesh(prop)
	return _bar_meshes[key]


## Lay a section of length L (along local x, road side at -z) between two wall points, stretched to fit.
func _bar_xf(p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, length: float) -> Transform3D:
	var along := Vector3(p1.x - p0.x, y1 - y0, p1.y - p0.y)
	var seg_len := along.length()
	if seg_len < 0.05:
		return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	along /= seg_len
	var zdir := along.cross(Vector3.UP).normalized()
	if zdir.dot(Vector3(out.x, 0.0, out.y)) < 0.0:
		along = -along
		zdir = -zdir
	var ydir := zdir.cross(along).normalized()
	return Transform3D(Basis(along * (seg_len / length), ydir, zdir), Vector3((p0.x + p1.x) * 0.5, (y0 + y1) * 0.5, (p0.y + p1.y) * 0.5))


## Fill shallow cuts beneath the wall's footprint, including mid-segment dips between terrain cells.
func _barrier_footing(b: PaperKit.Builder, a: Vector2, z: Vector2, ya: float, yz: float, out: Vector2, width: float) -> void:
	var shade := PaperKit.lin(Color(def.pal.ground).darkened(0.13))
	for side: float in [-1.0, 1.0]:
		var offset := out * width * side * 0.86
		var n := Vector3(out.x * side, 0.0, out.y * side)
		for j in 4:
			var u := j * 0.25
			var v := u + 0.25
			var p0 := a.lerp(z, u) + offset
			var p1 := a.lerp(z, v) + offset
			var h0 := lerpf(ya, yz, u) + 0.09
			var h1 := lerpf(ya, yz, v) + 0.09
			var low0 := minf(h0, track.terrain.height(p0) - 0.08)
			var low1 := minf(h1, track.terrain.height(p1) - 0.08)
			if maxf(h0 - low0, h1 - low1) < 0.105:
				continue
			# Footings only fill shallow cuts; a deck standing on piers must not get a curtain down to the floor.
			if minf(h0 - low0, h1 - low1) > 2.5:
				continue
			if side > 0. and maxf(h0-low0,h1-low1) > .16:
				var across := Vector3(offset.x,0,offset.y)*2.
				var top0 := Vector3(p0.x,h0,p0.y)
				var top1 := Vector3(p1.x,h1,p1.y)
				b.quad(top0,top1,top1-across,top0-across,Vector3.UP,shade)
			b.quad(Vector3(p0.x, low0, p0.y), Vector3(p1.x, low1, p1.y),
				Vector3(p1.x, h1, p1.y), Vector3(p0.x, h0, p0.y), n, shade)


## Armco (galvanised paper strip with a pressed groove on stubby posts) and post-and-rail fences.
func _make_barriers() -> void:
	var shadow_b := PaperKit.Builder.new(5)
	var board_b := PaperKit.Builder.new(6)
	var board_count := 0
	var next_board := 0.0
	for bar in track.barriers:
		next_board = float(bar["s0"]) + 14.0
		var s0: float = bar["s0"]
		var s1: float = bar["s1"]
		var side: float = bar["side"]
		if bar["kind"] in ["parapet", "tunnel"]:
			continue   # drawn with its bridge
		var kind: String = bar["kind"]
		var armco: bool = kind == "armco"
		var fence_style := posmod(int(s0 * 0.37 + float(side) * 3.0), 6)   # 0 split rail, 1 pickets, 2 woven wattle, 3 round-log rails, 4 nailed planks, 5 wire (Blender)
		if fence_style == 5 and _bar_mesh("wire_fence_seg") == null:
			fence_style = 1
		var fragile: bool = kind == "fence" and fence_style != 5 and not bar.has("join_s")
		if fragile:
			bar.panels = []
		var next_gate := s0 + 40.0 + fmod(s0 * 1.3, 50.0)
		var s := s0
		while s < s1:
			var in_helix := not track.helix.is_empty() and s >= float(track.helix.s0) - 30.0 and s <= float(track.helix.s1) + 30.0
			var s_end := minf(s + (20.0 if in_helix else 60.0), s1)   # a corkscrew's rails come in short pieces so a turn's rail can hide with its road
			var b := PaperKit.Builder.new(int(s))
			var armco_mesh: ArrayMesh = _bar_mesh("armco_seg") if armco else null
			var wire_mesh: ArrayMesh = _bar_mesh("wire_fence_seg") if kind == "fence" and fence_style == 5 else null
			var step := 2.0 if not (kind in ["tyre", "jersey", "island", "hedge"]) else 3.0
			if armco_mesh != null or wire_mesh != null:
				step = 4.0
			var hedge_st: SurfaceTool = null
			var hedge_mesh: Mesh = PropLib.mesh("hedge_seg") if kind == "hedge" else null
			if hedge_mesh != null:
				hedge_st = SurfaceTool.new()
				hedge_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var spans := []
			var k := s
			var post_every := 4.0 if armco else 3.0
			var next_post := k
			while k < s_end:
				var first_vertex := b.v.size()
				var sign_node: Node3D
				var k2 := minf(k + step, s_end)
				if kind in ["tyre", "jersey", "island", "hay"] and track.on_stacked_span((k + k2) * 0.5):
					# The truss rails form the visible barrier along the upper deck.
					k = k2
					continue
				var i0 := track.index_at(k)
				var i1 := track.index_at(k2)
				# Rallycross walls are solid blocks: the collision line is their road-side face, so the block stands behind it.
				var thick: float = {"tyre": 0.5, "jersey": 0.3, "island": 0.5, "hay": 0.55}.get(kind, 0.0)
				var lat0 := side * (track.barrier_wall(bar, k) + thick)
				var lat1 := side * (track.barrier_wall(bar, k2) + thick)
				var p0 := track.edge_point(k, lat0)
				var p1 := track.edge_point(k2, lat1)
				if bar.has("join_s"):
					if is_equal_approx(k,bar.join_s):
						p0 = bar.join_point
					if is_equal_approx(k2,bar.join_s):
						p1 = bar.join_point
				var y0 := track.surface_height(p0, k, lat0) - 0.065
				var y1 := track.surface_height(p1, k2, lat1) - 0.065
				if bar.has("join_s"):
					y0 = lerpf(track.road_h(k),y0,smoothstep(0.,5.,absf(k-bar.join_s)))
					y1 = lerpf(track.road_h(k2),y1,smoothstep(0.,5.,absf(k2-bar.join_s)))
				if armco:
					# Armco protects the road edge, including beside excavated drops.
					y0 = maxf(y0, track.road_h(k) + lat0 * track.bank_at(k) - 0.065)
					y1 = maxf(y1, track.road_h(k2) + lat1 * track.bank_at(k2) - 0.065)
				# Seat the supports on actual terrain, including the downhill side
				# of the shoulder. Never fill an underpass with a foundation.
				if kind in ["armco","wall","fence","hedge"] and not track.on_stacked_span((k+k2)*.5) and track.bridge_at((k+k2)*.5,0.).is_empty():
					var footing_width := .32 if kind in ["wall","hedge"] else .13
					var out := track.nrm[i0]*side
					var shift := out*.45 if hedge_st != null else Vector2.ZERO
					_barrier_footing(b,p0+shift,p1+shift,y0,y1,out,footing_width)
				if kind == "hedge":
					var along3 := Vector3(p1.x - p0.x, y1 - y0, p1.y - p0.y)
					var seg_len := along3.length()
					if hedge_st != null and seg_len > 0.1:
						along3 = along3 / seg_len
						var out2 := track.nrm[i0] * side
						var hc := (p0 + p1) * 0.5 + out2 * 0.45
						var hb := Basis(along3 * (seg_len / 3.0), Vector3.UP, along3.cross(Vector3.UP).normalized())
						hedge_st.append_from(hedge_mesh, 0, Transform3D(hb, Vector3(hc.x, (y0 + y1) * 0.5 + 0.08, hc.y)))
					else:
						_rail_fence(b, p0, p1, y0, y1, track.nrm[i0] * side, k, fence_style, k >= next_post, false)
				elif kind == "wall":
					var stoop_here := k >= next_gate and k - s0 > 10.0 and s1 - k > 10.0
					if stoop_here:
						next_gate = k + 110.0 + fmod(k * 2.3, 50.0)
					_stone_wall(b, p0, p1, y0, y1, track.nrm[i0] * side, k, stoop_here)
				elif kind in ["tyre", "jersey", "island", "hay"]:
					_rx_wall(b, kind, p0, p1, y0, y1, track.nrm[i0] * side, int(k / step))
					# Upper-deck walls sit on the bridge. A terrain footing here becomes a solid curtain across the underpass.
					if not track.on_stacked_span(k) and not track.on_stacked_span(k2):
						_barrier_footing(b, p0, p1, y0, y1, track.nrm[i0] * side, thick)
					# Soft contact shadow on the road in front of the wall.
					var toward := -track.nrm[i0] * side
					var toward1 := -track.nrm[i1] * side
					var w_in := 0.35
					var w_out := 2.0 if kind != "hay" else 1.4
					var dark := Color(0.08, 0.06, 0.09, 0.62)
					var clear := Color(0.08, 0.06, 0.09, 0.0)
					var lift := 0.06
					shadow_b.quad4(
						Vector3(p0.x + toward.x * w_in, y0 + 0.1 + lift, p0.y + toward.y * w_in),
						Vector3(p1.x + toward1.x * w_in, y1 + 0.1 + lift, p1.y + toward1.y * w_in),
						Vector3(p1.x + toward1.x * w_out, y1 + 0.1 + lift, p1.y + toward1.y * w_out),
						Vector3(p0.x + toward.x * w_out, y0 + 0.1 + lift, p0.y + toward.y * w_out),
						Vector3.UP, dark, dark, clear, clear)
					# Sponsor boards on long straight runs.
					if kind in ["tyre", "jersey"] and k >= next_board and board_count < 70:
						var ahead := track.index_at(minf(k + 12.0, s1))
						var behind := track.index_at(maxf(k - 12.0, s0))
						if absf(wrapf(track.heading_at(ahead) - track.heading_at(behind), -PI, PI)) < 0.05 and s1 - s0 > 60.0:
							var sp: Array = Pieces.SPONSORS[(board_count + int(side) + 3) % Pieces.SPONSORS.size()]
							var mid := (p0 + p1) * 0.5
							var face := 0.5 if kind == "tyre" else 0.36
							var bc := Vector3(mid.x + toward.x * (face + 0.04), (y0 + y1) * 0.5 + (0.55 if kind == "tyre" else 0.5), mid.y + toward.y * (face + 0.04))
							_sponsor_board(board_b, bc, Vector2(toward.x, toward.y), sp, 0.72 if kind == "tyre" else 0.6)
							board_count += 1
							next_board = k + 30.0
				elif armco and armco_mesh != null:
					b.add_mesh(armco_mesh, _bar_xf(p0, p1, y0, y1, track.nrm[i0] * side, 4.0))
					if in_helix:
						# A poured kerb under the rail on a raised turn: the rail sits on the deck edge instead of hovering over it.
						_structural_member(b, Vector3(p0.x, y0 + 0.12, p0.y), Vector3(p1.x, y1 + 0.12, p1.y), 0.5, 0.58, Color("#b3ad9f"))
				elif armco:
					RxProps.guardrail(b,p0,p1,y0,y1,-track.nrm[i0]*side,-track.nrm[i1]*side,k>=next_post)
				elif wire_mesh != null:
					b.add_mesh(wire_mesh, _bar_xf(p0, p1, y0, y1, track.nrm[i0] * side, 4.0))
				else:
					var gate_here := k >= next_gate and k - s0 > 12.0 and s1 - k > 12.0
					if gate_here:
						next_gate = k + 150.0 + fmod(k * 1.7, 60.0)
					_rail_fence(b, p0, p1, y0, y1, track.nrm[i0] * side, k, fence_style, k >= next_post, gate_here)
				if kind in ["armco", "fence"] and k >= next_board and board_count < 70 and s1 - s0 > 80.0:
					var ahead2 := track.index_at(minf(k + 12.0, s1))
					var behind2 := track.index_at(maxf(k - 12.0, s0))
					if absf(wrapf(track.heading_at(ahead2) - track.heading_at(behind2), -PI, PI)) < 0.04:
						var sp2: Array = Pieces.SPONSORS[(board_count + int(side) + 1) % Pieces.SPONSORS.size()]
						var mid2 := (p0 + p1) * 0.5
						var tw2 := -track.nrm[i0] * side
						var bc2 := Vector3(mid2.x + tw2.x * 0.16, (y0 + y1) * 0.5 + (0.6 if kind == "armco" else 0.72), mid2.y + tw2.y * 0.16)
						_sponsor_board(b if fragile else board_b, bc2, Vector2(tw2.x, tw2.y), sp2, 0.5 if kind == "armco" else 0.62)
						board_count += 1
						if fragile:
							sign_node = get_child(-1)
						next_board = k + 36.0
				if k >= next_post and (kind == "armco" or kind == "fence"):
					if armco and armco_mesh == null:   # fences draw their own posts
						var ph := 0.85
						var pp := p0 + track.nrm[i0] * side * 0.08
						b.box(Vector3(pp.x, y0 + ph * 0.5 - 0.2, pp.y), Vector3(0.14, ph + 0.4, 0.14), Transform3D(), Color("#6d7174"))
					next_post += post_every
				if fragile:
					spans.append({"first": first_vertex, "end": b.v.size(), "sign": sign_node, "broken": false})
				k = k2
			var mi := MeshInstance3D.new()
			for span: Dictionary in spans:
				span.node = mi
				bar.panels.append(span)
			mi.mesh = hedge_st.commit() if hedge_st != null else b.mesh()
			if hedge_st != null and not b.v.is_empty():
				# The authored hedge and its generated footing use different vertex formats.
				mi.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.mesh().surface_get_arrays(0))
			var on_stack := not track.stacked_crossing.is_empty() and s < float(track.stacked_crossing.upper) + float(track.stacked_crossing.half) + 4.0 and s_end > float(track.stacked_crossing.upper) - float(track.stacked_crossing.half) - 4.0
			mi.material_override = fade_paper_mat() if on_stack else paper_mat
			mi.position = Vector3.ZERO
			# Far fence, rail and wall sections drop out of view: they are thin lines by then.
			if kind in ["armco", "fence", "wall", "hedge"]:
				mi.visibility_range_end = 240.0 + 120.0 * Settings.fx_level()
				mi.visibility_range_end_margin = 20.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			add_child(mi)
			if on_stack:
				_stacked_extras.append(mi)
			if in_helix and kind == "armco" and track.on_stacked_span((s + s_end) * 0.5):
				_helix_chunks.append(_fade_entry(mi, track.road_h((s + s_end) * 0.5), [mi.material_override], true, false))
			s = s_end

	var smi := MeshInstance3D.new()
	smi.mesh = shadow_b.mesh()
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smi.material_override = sm
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smi)
	var bmi := MeshInstance3D.new()
	bmi.mesh = board_b.mesh()
	bmi.material_override = paper_mat
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bmi)


## A sponsor board hung on a barrier: a printed card facing the road with its name on it.
func _sponsor_board(b: PaperKit.Builder, centre: Vector3, toward: Vector2, sp: Array, height: float) -> void:
	var n3 := Vector3(toward.x, 0.0, toward.y).normalized()
	if debug_board.is_empty():
		debug_board = [centre, n3]
	var right := Vector3.UP.cross(n3).normalized()
	var art: String = Pieces.SPONSOR_ART.get(sp[0], "")
	var width := height * 4.0 if art != "" else clampf(Pieces.text_width(sp[0], 64) + 0.5, 2.2, 3.6)
	var basis := Basis(right, Vector3.UP, n3)
	var xf := Transform3D(basis, centre)
	b.card(PaperKit.rrect(width, height, 0.04, 0, -height * 0.5), xf, Color("#efe3c8") if art != "" else Color(sp[1]), {"thick": 0.04, "edge": 0.03, "lip": 0.0, "glow": tod > 0})
	if art != "":
		# The sponsor's printed banner artwork (the same print as the roadside A-frames), laid on the card.
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width - 0.06, height - 0.04)
		q.mesh = qm
		q.material_override = Scenery.decal_material("res://assets/sponsors/%s_banner.png" % art)
		q.transform = Transform3D(basis, centre + n3 * 0.047)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visibility_range_end = 150.0
		add_child(q)
		return
	var label := Label3D.new()
	label.text = String(sp[0])
	label.font_size = 64
	label.pixel_size = height * 0.5 / 64.0
	label.modulate = Color(sp[2])
	label.outline_size = 0
	label.double_sided = false
	label.transform = Transform3D(basis, centre + n3 * 0.05)
	add_child(label)



## Rallycross edge walls: belted tyre stacks, FIA concrete with a catch fence, foam blocks, hay.
func _rx_wall(b: PaperKit.Builder, kind: String, p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, n: int) -> void:
	var dir := p1 - p0
	var seg := dir.length()
	if seg < 0.01:
		return
	var along := Vector3(dir.x, y1-y0, dir.y) / seg
	var frame := Transform3D(Basis(Vector3(dir.y,0,-dir.x)/seg, Vector3.UP, along),
			Vector3((p0.x + p1.x) * 0.5, (y0 + y1) * 0.5, (p0.y + p1.y) * 0.5))
	match kind:
		"tyre":
			var red_stack := _bar_mesh("tyre_stack_red")
			var white_stack := _bar_mesh("tyre_stack_white")
			var stacks := maxi(1,roundi(seg/.95))
			for k in stacks:
				var t := (k+.5)/stacks
				var xy := p0.lerp(p1,t)
				var pos := Vector3(xy.x,lerpf(y0,y1,t),xy.y)
				var ink := Color("#b45140") if (n+k)%2==0 else Color("#ccc5b6")
				if red_stack != null and white_stack != null:
					# Blender stacks, belted, stood on the wall line; the strap faces the road.
					b.add_mesh(red_stack if (n + k) % 2 == 0 else white_stack, Transform3D(Basis.looking_at(Vector3(out.x, 0.0, out.y), Vector3.UP), pos))
				else:
					RxProps.tyre_stack(b,pos,ink,Vector3(out.x,0,out.y))
		"jersey":
			var jersey := _bar_mesh("jersey_seg", Color("#c8553d") if n % 2 == 0 else Color("#3f6fa8"))
			if jersey != null:
				b.add_mesh(jersey, _bar_xf(p0, p1, y0, y1, out, 3.0))
			else:
				b.box(Vector3(0, 0.50, 0), Vector3(0.55, 1.0, seg + 0.02), frame, Color("#bfbab0"), Color("#d0cbc0"))
				b.box(Vector3(0, 0.12, 0), Vector3(0.75, 0.24, seg + 0.02), frame, Color("#aaa59b"))
			# Catch fence on posts above the block.
			if n % 2 == 0:
				b.box(Vector3(0, 1.75, 0), Vector3(0.07, 1.5, 0.07), frame, Color("#5a5d62"))
			b.box(Vector3(0, 2.2, 0), Vector3(0.04, 0.5, seg), frame, Color("#8d9298"))
			b.box(Vector3(0, 1.45, 0), Vector3(0.04, 0.5, seg), frame, Color("#8d9298"))
		"island":
			# Interlocking foam blocks, alternating red and white.
			b.box(Vector3(0, 0.55, 0), Vector3(1.0, 1.1, seg + 0.02), frame, Color("#c8553d") if n % 2 == 0 else PaperKit.CREAM)
		"hay":
			b.box(Vector3(0, 0.45, 0), Vector3(1.1, 0.9, seg + 0.02), frame, Color("#d6b45a"), Color("#e6c870"))
			b.box(Vector3(0, 0.45, 0), Vector3(1.12, 0.07, seg + 0.04), frame, Color("#b8963e"))


## Dry-stone wall: a rough grey core, irregular face stones in mixed tones on both faces, and a
## row of upright coping stones along the top (the classic British field wall).
func _stone_wall(b: PaperKit.Builder, p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, seed_s: float, stoop := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_s * 13.0) + 7
	# Dry-stone: mixed greys and honey stone, the odd lichen-green block.
	var tones := [Color("#a39b8c"), Color("#b7ae9c"), Color("#8f887b"), Color("#c3bba8"), Color("#9c9384"), Color("#7f8088"), Color("#b5a47c")]
	var lichen := Color("#8f9a6a")
	var dir := (p1 - p0)
	var seg := dir.length()
	if seg < 0.01:
		return
	var along := Vector3(dir.x, y1 - y0, dir.y) / seg
	var face := Vector3(-dir.y, 0, dir.x) / seg
	if face.dot(Vector3(out.x, 0, out.y)) > 0.0:
		face = -face
	var start := Vector3(p0.x, y0, p0.y)
	var frame := Transform3D(Basis(Vector3(dir.y, 0, -dir.x) / seg, Vector3.UP, along), start)
	b.box(Vector3(0, 0.40, seg * 0.5), Vector3(0.50, 0.86, seg + 0.015), frame, Color("#6f675c"))
	# Five staggered courses of uneven stones; each stands proud of the core by a different amount and the big
	# through-stones are taller, so the face reads as stacked rock rather than a regular brick pattern.
	var y_row := 0.015
	for row in 5:
		var row_h := rng.randf_range(0.15, 0.19)
		var u := 0.0
		while u < seg - 0.04:
			var w := minf(rng.randf_range(0.30, 0.92), seg - u)
			if u == 0.0 and row % 2 == 1:
				w *= 0.5
			var h := row_h * rng.randf_range(0.9, 1.3)
			var chip := minf(w * 0.18, rng.randf_range(0.04, 0.10))
			var col: Color = tones[rng.randi_range(0, tones.size() - 1)]
			if rng.randf() < 0.07:
				col = col.lerp(lichen, 0.6)
			for side: float in [-1.0, 1.0]:
				var n := face * side
				var proud := rng.randf_range(0.255, 0.30)
				var base := start + along * u + Vector3.UP * (y_row + rng.randf_range(-0.012, 0.012)) + n * proud
				var lo := base + along * 0.014
				var hi := base + along * (w - 0.014)
				var a := lo + Vector3.UP * (h - chip)
				var d := hi + Vector3.UP * (h - chip * 0.65)
				var crown_l := a + along * chip + Vector3.UP * chip - n * 0.02
				var crown_r := d - along * chip + Vector3.UP * (chip * 0.65) - n * 0.02
				b.quad(lo + along * chip * 0.4, hi - along * chip * 0.3, d, a, n, PaperKit.lin(col))
				b.quad(a, d, crown_r, crown_l, (n + Vector3.UP * 0.4).normalized(), PaperKit.lin(col.lightened(0.09)))
				# Shadowed gap under every stone, the joint that makes dry-stone read.
				b.quad(lo, hi, hi + Vector3.UP * 0.03, lo + Vector3.UP * 0.03, n, PaperKit.lin(col.darkened(0.42)))
			u += w
		y_row += row_h * 1.05
	# Top: upright "cockscomb" stones on edge in some runs, flat capstones in others.
	var upright := int(seed_s / 40.0) % 2 == 0
	var t := 0.0
	while t < seg - 0.04:
		var w := minf(rng.randf_range(0.18, 0.36) if upright else rng.randf_range(0.26, 0.46), seg - t)
		var cap := frame.translated_local(Vector3(0, y_row + 0.06, t + w * 0.5))
		var col: Color = tones[rng.randi_range(0, tones.size() - 1)]
		if upright:
			cap.basis = cap.basis * Basis(Vector3.FORWARD, rng.randf_range(-0.18, 0.18)) * Basis(Vector3.RIGHT, rng.randf_range(-0.10, 0.10))
			b.box(Vector3(0, rng.randf_range(0.0, 0.05), 0), Vector3(rng.randf_range(0.16, 0.24), rng.randf_range(0.26, 0.42), w * 0.9), cap, col, col.lightened(0.10))
		else:
			cap.basis = cap.basis * Basis(Vector3.FORWARD, rng.randf_range(-0.10, 0.10))
			b.box(Vector3.ZERO, Vector3(0.57, rng.randf_range(0.16, 0.26), w * 0.95), cap, col, col.lightened(0.09))
		t += w
	if stoop:
		# A tall gate stoop: one dressed stone standing proud of the wall end, with its drilled hinge hole.
		var post := frame.translated_local(Vector3(0, 0.80, 0.05))
		post.basis = post.basis * Basis(Vector3.FORWARD, 0.02)
		var pc := Color("#9a9a96")
		b.box(Vector3.ZERO, Vector3(0.34, 1.65, 0.24), post, pc, pc.lightened(0.12))
		b.box(Vector3(0.0, 0.25, 0.0), Vector3(0.36, 0.05, 0.26), post, Color("#8f9a6a"))
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(0, 0.4, 0), Vector3(0.36 if side > 0 else 0.35, 0.07, 0.07), post, Color("#3a3836"))


## Post-and-rail fencing, in five styles: 0 hewn split rail on mortised posts, 1 weathered pickets, 2 woven
## wattle on stakes, 3 round-log rails with a loose diagonal, 4 cartoon nailed planks with a broken section. `post` puts a post at the start of this segment; `gate` swaps the segment for a five-bar gate.
func _rail_fence(b: PaperKit.Builder, p0: Vector2, p1: Vector2, y0: float, y1: float, out: Vector2, seed_s: float, style: int, post: bool, gate: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_s * 17.0) + 3
	var dir := p1 - p0
	var seg := dir.length()
	if seg < 0.01:
		return
	var along := Vector3(dir.x, y1 - y0, dir.y) / seg
	var face := Vector3(-dir.y, 0, dir.x) / seg
	if face.dot(Vector3(out.x, 0, out.y)) > 0.0:
		face = -face   # face = toward the road
	var frame := Transform3D(Basis(Vector3(dir.y, 0, -dir.x) / seg, Vector3.UP, along), Vector3(p0.x, y0, p0.y))
	var woods := [Color("#b08a5c"), Color("#c09a68"), Color("#a07c52"), Color("#c8a674")]
	var grey := [Color("#c4a878"), Color("#b89c70"), Color("#d0b888"), Color("#a88e66")]
	var flip := face.dot(Vector3(frame.basis.x)) > 0.0
	var to_road := 1.0 if flip else -1.0   # local +x points toward the road when to_road = +1
	if gate:
		var gcol := Color("#b09068")
		for zz: float in [0.0, seg]:
			b.box(Vector3(0, 0.74, zz), Vector3(0.26, 1.50, 0.26), frame, woods[1].darkened(0.05), woods[1].lightened(0.12))
			b.box(Vector3(to_road * 0.12, 1.05, zz), Vector3(0.04, 0.1, 0.1), frame, Color("#3a3836"))   # hinge / latch iron
			b.box(Vector3(to_road * 0.12, 0.45, zz), Vector3(0.04, 0.1, 0.1), frame, Color("#3a3836"))
		for y: float in [0.28, 0.58, 0.88, 1.18]:
			b.box(Vector3(to_road * 0.05, y, seg * 0.5), Vector3(0.06, 0.1, seg - 0.2), frame, gcol)
		for k in 2:
			b.box(Vector3(to_road * 0.05, 0.4 + k * 0.6, seg * (0.25 + k * 0.5)), Vector3(0.06, 0.1, 0.1), frame, gcol.darkened(0.2))
		# diagonal brace and the two uprights at the free end
		var diag := Basis(Vector3.RIGHT, atan2(0.9, seg - 0.3))
		b.box(Vector3.ZERO, Vector3(0.06, 0.09, sqrt(pow(seg - 0.3, 2) + 0.81)), frame * Transform3D(diag, Vector3(to_road * 0.08, 0.73, seg * 0.5)), gcol.darkened(0.08))
		return
	if post:
		var lean := Basis(Vector3.FORWARD, rng.randf_range(-0.03, 0.03))
		var pt := frame * Transform3D(lean, Vector3(0, 0.55, 0))
		var wcol: Color = woods[rng.randi_range(0, 3)] if style != 2 else Color("#8a7458")
		var pw: float = [0.16, 0.10, 0.08, 0.17, 0.13][mini(style, 4)]
		var ph: float = [1.30, 1.15, 1.12, 1.35, 1.2][mini(style, 4)]
		if style == 4:
			pt = frame * Transform3D(Basis(Vector3.FORWARD, rng.randf_range(-0.10, 0.10)) * Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), Vector3(0, 0.55, 0))
			ph += rng.randf_range(-0.12, 0.1)
		b.box(Vector3.ZERO, Vector3(pw, ph, pw), pt, wcol, wcol.lightened(0.14))
		if style == 3:   # a second box turned 45 degrees makes the round log read as an octagon
			b.box(Vector3.ZERO, Vector3(pw, ph, pw), pt * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO), wcol, wcol.lightened(0.14))
		b.box(Vector3(0, ph * 0.5 + 0.02, 0), Vector3(pw * 0.75, 0.05, pw * 0.75), pt, wcol.lightened(0.18))   # bevelled top
		if style == 0:
			for y: float in [0.32, 0.72, 1.12]:   # mortise slots the rail ends sit in
				b.box(Vector3(to_road * pw * 0.5, y - 0.55, 0), Vector3(0.03, 0.12, 0.09), pt, wcol.darkened(0.55))
	match style:
		0:
			# Rough hewn rails: each is two lengths with a kink and a slightly swollen middle, resting in the mortises.
			for ri in 3:
				var ry := 0.32 + ri * 0.40
				var col: Color = woods[rng.randi_range(0, 3)]
				var sway := rng.randf_range(-0.03, 0.03)
				for half in 2:
					var z0 := seg * 0.5 * half
					var zc := z0 + seg * 0.25
					var tilt := Basis(Vector3.RIGHT, (sway if half == 0 else -sway) * 0.5) * Basis(Vector3.FORWARD, rng.randf_range(-0.04, 0.04))
					b.box(Vector3.ZERO, Vector3(0.10, 0.11 + rng.randf_range(0.0, 0.025), seg * 0.5 + 0.03), frame * Transform3D(tilt, Vector3(to_road * 0.09, ry + (sway if half == 0 else -sway * 0.3), zc)), col, col.lightened(0.10))
		1:
			# Weathered pickets: leaning, uneven heights, a few missing, over two sagging rails.
			for ri in 2:
				b.box(Vector3(-to_road * 0.05, 0.35 + ri * 0.50, seg * 0.5), Vector3(0.05, 0.08, seg + 0.02), frame, Color("#6a655a"))
			var z := 0.1
			while z < seg - 0.06:
				if rng.randf() > 0.12:
					var h := rng.randf_range(0.78, 1.08)
					var col: Color = grey[rng.randi_range(0, 3)]
					var tilt := Basis(Vector3.FORWARD, rng.randf_range(-0.09, 0.09))
					b.box(Vector3.ZERO, Vector3(0.025, h, 0.095), frame * Transform3D(tilt, Vector3(to_road * 0.02, h * 0.5 - 0.04, z)), col, col.lightened(0.12))
				z += 0.16
		3:
			# Round logs: two octagonal rails between the posts, one bay with a loose rail leaning diagonally.
			var loose := rng.randf() < 0.15
			for ri in 2:
				var ry3 := 0.52 + ri * 0.46
				var col3: Color = woods[rng.randi_range(0, 3)]
				for oct in 2:
					var rb := Basis(Vector3.BACK, PI * 0.25 * oct)
					if loose and ri == 1:
						continue
					b.box(Vector3.ZERO, Vector3(0.12, 0.12, seg + 0.05), frame * Transform3D(rb, Vector3(to_road * 0.11, ry3 + rng.randf_range(-0.02, 0.02), seg * 0.5)), col3, col3.lightened(0.1))
			if loose:
				var rise := 0.9
				var tilt3 := Basis(Vector3.RIGHT, -atan2(rise, seg))
				var dl := sqrt(seg * seg + rise * rise)
				for oct in 2:
					b.box(Vector3.ZERO, Vector3(0.11, 0.11, dl), frame * Transform3D(tilt3 * Basis(Vector3.BACK, PI * 0.25 * oct), Vector3(to_road * 0.12, 0.56 + rise * 0.5, seg * 0.5)), woods[2], woods[2].lightened(0.1))
		4:
			# Cartoon nailed planks: two wide boards per bay, wonky, with nail heads at the posts and the odd broken board.
			var broken := rng.randf() < 0.3
			for ri in 2:
				var ry4 := 0.45 + ri * 0.40
				var col4: Color = woods[rng.randi_range(0, 3)].lightened(0.05)
				if broken and ri == 1:
					# one end torn off its nail and hanging down
					var hang := Basis(Vector3.RIGHT, 0.45)
					b.box(Vector3.ZERO, Vector3(0.04, 0.2, seg * 0.55), frame * Transform3D(hang, Vector3(to_road * 0.08, ry4 - 0.12, seg * 0.28)), col4.darkened(0.08), col4.lightened(0.08))
					b.box(Vector3(to_road * 0.08, ry4, seg * 0.88), Vector3(0.04, 0.2, seg * 0.24), frame, col4, col4.lightened(0.1))
					continue
				var sway4 := rng.randf_range(-0.025, 0.025)
				b.box(Vector3.ZERO, Vector3(0.04, 0.2 + rng.randf_range(0.0, 0.04), seg + 0.05), frame * Transform3D(Basis(Vector3.RIGHT, sway4), Vector3(to_road * 0.08, ry4, seg * 0.5)), col4, col4.lightened(0.1))
				for zz2: float in [0.0, seg]:
					b.box(Vector3(to_road * 0.105, ry4 + 0.02, zz2), Vector3(0.02, 0.04, 0.04), frame, Color("#2a2826"))   # nail head
		2:
			# Woven wattle: stakes and seven courses of withies that swap sides between stakes.
			for zz: float in [seg * 0.5]:
				b.box(Vector3(0, 0.56, zz), Vector3(0.07, 1.1, 0.07), frame, Color("#6a5a45"), Color("#8a7458"))
			for ri in 8:
				var col2: Color = Color("#a87a50").lerp(Color("#c49a64"), rng.randf())
				var ry2 := 0.10 + ri * 0.13
				for sub in 3:
					var off := (0.05 if (ri + sub) % 2 == 0 else -0.05)
					b.box(Vector3(off, ry2, seg * (sub + 0.5) / 3.0), Vector3(0.05, 0.075, seg / 3.0 + 0.04), frame, col2)


## A cut-paper channel with pale shallows, a wandering deep seam and long facets.
## Local Z follows the current for both the geometry and the moving ink marks.
func _water_sheet(length: float, half_width: float, water: Color, seed_v: int, ford_half_road := 0.0) -> MeshInstance3D:
	var b := PaperKit.Builder.new(seed_v)
	var steps := maxi(2, ceili(length / 3.5))
	var last := PackedVector3Array()
	var shallows := water.lerp(Color("#b2b39a"), 0.48)
	var depths := [shallows, water.lightened(0.06), water.darkened(0.22), water.darkened(0.17), water, shallows]
	for i in steps + 1:
		var z := length * (float(i) / steps - 0.5)
		var section := PackedVector3Array()
		for x: float in [-1.0, -0.68, -0.24, 0.26, 0.72, 1.0]:
			var breadth := half_width
			if ford_half_road > 0.0:
				breadth = Track.ford_width(z, ford_half_road)
			section.append(Vector3(Track.channel_x(z, x, breadth, seed_v), 0, z))
		if i > 0:
			for j in range(depths.size() - 1):
				var c := PaperKit.lin(depths[j])
				var d := PaperKit.lin(depths[j + 1])
				b.quad4(last[j], last[j + 1], section[j + 1], section[j], Vector3.UP, c, d, d, c)
		last = section
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/water.gdshader")
	mat.render_priority = 3   # after the road's surface overlays (priority 1), or the gravel painted over a ford hides the water lying on it
	mat.set_shader_parameter("rain_k", 1.0 if kind() == "rain" else 0.0)
	var sh_lin := PaperKit.lin(shallows)
	mat.set_shader_parameter("shallow_col", Vector3(sh_lin.r, sh_lin.g, sh_lin.b))
	_water_mats.append(mat)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# Keep mesh edges and bank toes on exactly the same sampled curve.
func _riverbanks(sheet: MeshInstance3D, length: float, width: float, seed_v: int, ford_gap := 0.0) -> void:
	var b := PaperKit.Builder.new(seed_v)
	var steps := maxi(2, ceili(length / 3.5))
	var mud := PaperKit.lin(Color(def["pal"]["ground2"]).lerp(Color(def["pal"]["stone"]), 0.30).darkened(0.34))
	var gravel := PaperKit.lin(Color(def["pal"]["stone"]).lerp(Color(def["pal"]["ground2"]), 0.42))
	var turf := PaperKit.Builder.new(seed_v)
	var colors := [mud, gravel]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for side: float in [-1.0, 1.0]:
		var last := PackedVector3Array()
		for i in steps + 1:
			var z := length * (float(i) / steps - 0.5)
			if absf(z) < ford_gap:
				last.clear()
				continue
			var breadth := Track.ford_width(z,ford_gap-1.) if ford_gap > 0. else width
			var edge := Track.channel_x(z, side, breadth, seed_v)
			var spread := .5 + .5*sin(z*.27 + seed_v + side)
			var outer := Vector3(edge + side * (5.1 + 1.7*spread), 0, z)
			var world := sheet.transform * outer
			outer.y = track.terrain.height(Vector2(world.x, world.z)) - sheet.position.y - 0.15
			var taper := smoothstep(0.0, 5.0, length * 0.5 - absf(z))
			if ford_gap > 0:
				taper *= smoothstep(ford_gap, ford_gap + 6.0, absf(z))
			var ridge := ((1.12 if ford_gap == 0.0 else 0.66) + 0.20 * sin(z * 0.43 + side)) * taper
			# Short gravel bars build up on one bank, tapering back into the flow.
			var shelf := pow(maxf(0, sin(z * 0.21 + seed_v % 9 + side * 2.0)), 3.0)
			var toe := edge - side * (0.13 + shelf * 1.35)
			var strand := edge + side * (0.48 - shelf * 1.1)
			var row := PackedVector3Array([Vector3(toe, -0.055, z), Vector3(strand, 0.13, z),
				Vector3(edge + side * (1.05 + .38*spread), maxf(ridge*.57, outer.y*.29), z),
				Vector3(edge + side * (2.15 + .85*spread), maxf(ridge, outer.y*.58), z),
				Vector3(edge + side * (3.28 + 1.2*spread), maxf(ridge*.78, outer.y*.82), z), outer])
			if not last.is_empty():
				for j in row.size()-1:
					var normal := (row[j] - last[j]).cross(last[j + 1] - last[j]).normalized()
					if normal.y < 0:
						normal = -normal
					if j >= 2:
						turf.quad(last[j], row[j], row[j + 1], last[j + 1], normal, Color.WHITE)
					else:
						b.quad(last[j], row[j], row[j + 1], last[j + 1], normal, colors[j])
			if shelf > 0.25 and i > 0 and i < steps:
				for k in 3:
					var stone_z := z + rng.randf_range(-0.65, 0.65)
					var x := strand + side * rng.randf_range(-0.22, 0.35)
					var pebble := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)), Vector3(x, 0.13, stone_z))
					var radius := rng.randf_range(0.10, 0.23)
					b.card(PaperKit.circle(radius, 0, 0, 6), pebble * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), Color(def["pal"]["stone"]).lightened(rng.randf_range(0.02, 0.18)), {"thick": radius * 0.55, "lip": 0.0, "edge": 0.012})
			last = row
	var banks := MeshInstance3D.new()
	banks.mesh = b.mesh()
	banks.material_override = paper_mat
	sheet.add_child(banks)
	var turf_mesh := MeshInstance3D.new()
	turf_mesh.mesh = turf.mesh()
	turf_mesh.material_override = ground_mat
	terrain_cast(turf_mesh)
	sheet.add_child(turf_mesh)


## Bridges and their rivers.
func _make_bridges() -> void:
	for br in track.bridges:
		var hw := track.road_half_width(br.s) + (0.0 if br.kind == "stone" else BARRIER_LAT)
		var b := PaperKit.Builder.new(int(br["s"]))
		var sc: float = br["s"]
		var half: float = br["half"]
		var ci: int = br["i"]
		var wy: float = br["water_y"]
		var t2 := track.tang[ci]
		var n2 := track.nrm[ci]
		var c2 := track.pts[ci]
		var a: Vector2 = br["a"]
		var e: Vector2 = br["b"]
		var mid := (a + e) * 0.5
		var along := e - a
		var water := Color("#5d8fae") if def["weather"].begins_with("dry") else Color("#5b7f90")
		if not br.dry:
			var river := _water_sheet(along.length(), br.channel, water, int(sc))
			river.position = Vector3(mid.x, wy, mid.y)
			river.rotation.y = atan2(along.x, along.y)
			add_child(river)
			_riverbanks(river, along.length(), br.channel, int(sc))
		# Local frame at the centre of the deck: x along the road, z across it, y up.
		var ybase := track.road_h_i(ci) - 0.85 if br["kind"] == "stone" else track.road_h_i(ci)
		var org := Vector3(c2.x, 0.0, c2.y)
		var fx := Vector3(t2.x, 0, t2.y)
		var fz := Vector3(n2.x, 0, n2.y)
		if br["kind"] == "stone":
			_stone_bridge(b, org, fx, fz, sc, half, hw, wy, ybase)
		elif br.kind in ["truss", "girder"]:
			_long_bridge(b, br, hw)
		else:
			_covered_bridge(b, org, fx, fz, sc, half, hw, wy, ybase)
		if br.get("stacked", false):
			# The deck follows the road's own height and banking, a hair below its surface, so the two are level.
			var steps := maxi(4, int(half * 2.0 / 3.0))
			var prev_a := Vector3.ZERO
			var prev_b := Vector3.ZERO
			for k in steps + 1:
				var sk := sc - half + half * 2.0 * k / float(steps)
				var ik := track.index_at(sk)
				var yk := ROAD_Y + track.road_h_i(ik) - 0.37
				var tilt_k := track.bank_slope(ik) * hw
				var a_pt := track.pts[ik] - track.nrm[ik] * hw
				var b_pt := track.pts[ik] + track.nrm[ik] * hw
				var va := Vector3(a_pt.x, yk - tilt_k, a_pt.y)
				var vb := Vector3(b_pt.x, yk + tilt_k, b_pt.y)
				if k > 0:
					b.slab(prev_a, va, vb, prev_b, 0.6, Color("#66636b"))
				prev_a = va
				prev_b = vb
			# Concrete piers under both ends of the span, so the deck is plainly held up.
			for end_sign in [-1.0, 1.0]:
				var se: float = sc + end_sign * (half - 1.5)
				var ie := track.index_at(se)
				for side_p in [-1.0, 1.0]:
					var q: Vector2 = track.pts[ie] + track.nrm[ie] * side_p * (hw - 0.9)
					var top: float = ROAD_Y + track.road_h_i(ie) + track.bank_slope(ie) * side_p * (hw - 0.9) - 0.7
					var bottom: float = track.terrain.height(q) - 0.6
					if top - bottom > 0.8:
						b.box(Vector3.ZERO, Vector3(1.3, top - bottom, 1.3), Transform3D(Basis(), Vector3(q.x, (top + bottom) * 0.5, q.y)), Color("#a9a49a"))
				var ia := track.pts[ie] - track.nrm[ie] * (hw - 0.9)
				var ib := track.pts[ie] + track.nrm[ie] * (hw - 0.9)
				var yb := ROAD_Y + track.road_h_i(ie) - 0.95
				b.box(Vector3.ZERO, Vector3(hw * 2.0, 0.7, 1.2), Transform3D(Basis(Vector3.UP, track.heading_at(ie)), Vector3((ia.x + ib.x) * 0.5, yb, (ia.y + ib.y) * 0.5)), Color("#a9a49a"))
		var mi := MeshInstance3D.new()
		mi.mesh = b.mesh()
		mi.material_override = fade_paper_mat() if br.get("stacked", false) else paper_mat
		add_child(mi)
		if br.get("stacked", false):
			mi.name = "StackedBridge"
			_stacked_deck = mi


const STONE := Color("#d3c9b6")
const STONE_DARK := Color("#ada08a")


func _stone_bridge(b: PaperKit.Builder, org: Vector3, fx: Vector3, fz: Vector3, sc: float, half: float, hw: float, wy: float, ybase: float) -> void:
	var L := half + 2.5
	var arch_a := half - 3.2
	var crown := track.road_h(sc) - 0.75
	var spring := wy + 0.4
	for side: float in [-1.0, 1.0]:
		# The card's printed face is +z. On one side that points into the bridge, so that side is turned half way round
		# (mirroring the outline to match) and both faces end up dressed the same, facing out.
		var out_z := signf(fx.cross(Vector3.UP).dot(fz)) * side
		var flip := out_z < 0.0
		var mx := -1.0 if flip else 1.0
		# Spandrel face with the arch cut out of it.
		var poly := PackedVector2Array()
		var u := -L
		while u <= L + 0.01:
			poly.append(Vector2(u * mx, track.road_h(sc + u) - 0.05))
			u += 1.0
		poly.append(Vector2(L * mx, wy - 1.2))
		poly.append(Vector2(arch_a * mx, wy - 1.2))
		for k in range(0, 13):
			var th := float(k) / 12.0 * PI
			poly.append(Vector2(cos(th) * arch_a * mx, spring + sin(th) * (crown - spring)))
		poly.append(Vector2(-arch_a * mx, wy - 1.2))
		poly.append(Vector2(-L * mx, wy - 1.2))
		var basis := Basis(fx, Vector3.UP, fx.cross(Vector3.UP))
		if flip:
			basis = Basis(-fx, Vector3.UP, -fx.cross(Vector3.UP))
		var xf := Transform3D(basis, org + fz * side * (hw + 0.25))
		b.card(poly, xf, STONE, {"thick": 0.5, "edge": 0.08, "lip": 0.12, "back": STONE})
		# Voussoirs: darker stones ringing the arch.
		for k in range(0, 11):
			var th0 := (float(k) + 0.1) / 11.0 * PI
			var th1 := (float(k) + 0.9) / 11.0 * PI
			var r0 := Vector2(arch_a, crown - spring)
			var r1 := Vector2(arch_a + 0.55, crown - spring + 0.55)
			var q := PackedVector2Array([
				Vector2(cos(th0) * r0.x * mx, spring + sin(th0) * r0.y), Vector2(cos(th0) * r1.x * mx, spring + sin(th0) * r1.y),
				Vector2(cos(th1) * r1.x * mx, spring + sin(th1) * r1.y), Vector2(cos(th1) * r0.x * mx, spring + sin(th1) * r0.y)])
			b.card(q, xf * Transform3D(Basis(), Vector3(0, 0, 0.27)), STONE_DARK, {"thick": 0.04, "edge": 0.03, "lip": 0.0})
		# Parapet wall and its coping, following the hump.
		var k2 := -L
		while k2 < L - 0.01:
			var k3 := minf(k2 + 1.5, L)
			var y0 := track.road_h(sc + k2)
			var y1 := track.road_h(sc + k3)
			var p0: Vector3 = org + fx * k2 + fz * side * hw
			var p1: Vector3 = org + fx * k3 + fz * side * hw
			b.slab(p0 + Vector3(0, y0 - 0.1, 0), p1 + Vector3(0, y1 - 0.1, 0), p1 + Vector3(0, y1 + 0.9, 0), p0 + Vector3(0, y0 + 0.9, 0), 0.42, STONE)
			b.slab(p0 + Vector3(0, y0 + 0.92, 0) - fz * side * 0.28, p1 + Vector3(0, y1 + 0.92, 0) - fz * side * 0.28, p1 + Vector3(0, y1 + 0.92, 0) + fz * side * 0.28, p0 + Vector3(0, y0 + 0.92, 0) + fz * side * 0.28, 0.1, STONE_DARK)
			k2 = k3
	# Arch soffit (the underside of the barrel vault).
	for k in range(0, 12):
		var th0 := float(k) / 12.0 * PI
		var th1 := float(k + 1) / 12.0 * PI
		var p0 := org + fx * cos(th0) * arch_a + Vector3(0, spring + sin(th0) * (crown - spring), 0)
		var p1 := org + fx * cos(th1) * arch_a + Vector3(0, spring + sin(th1) * (crown - spring), 0)
		b.slab(p0 - fz * (hw + 0.2), p1 - fz * (hw + 0.2), p1 + fz * (hw + 0.2), p0 + fz * (hw + 0.2), 0.08, STONE_DARK)
	# Abutment piers down into the water.
	for sgn: float in [-1.0, 1.0]:
		var pc: Vector3 = org + fx * sgn * (arch_a + 0.6)
		b.box(Vector3.ZERO, Vector3(1.6, 1.6, (hw + 0.6) * 2.0), Transform3D(Basis(fx, Vector3.UP, fx.cross(Vector3.UP)), pc + Vector3.UP*(wy-0.4)), STONE_DARK)


func _covered_bridge(b: PaperKit.Builder, org: Vector3, fx: Vector3, fz: Vector3, sc: float, half: float, hw: float, wy: float, ybase: float) -> void:
	var wood := Color("#b0663f")
	var wood_dark := Color("#875038")
	var roof := Color("#8a7a70")
	var y := track.road_h(sc)
	var H := 4.2
	var bas := Basis(fx, Vector3.UP, fx.cross(Vector3.UP))
	# Side walls with a row of windows.
	for side: float in [-1.0, 1.0]:
		var wpos: Vector3 = org + fz * side * (hw + 0.15)
		var poly := PackedVector2Array([Vector2(-half, y - 0.4), Vector2(half, y - 0.4), Vector2(half, y + H), Vector2(-half, y + H)])
		var xf := Transform3D(bas, wpos)
		b.card(poly, xf, wood, {"thick": 0.16, "edge": 0.06, "lip": 0.1, "back": wood.darkened(0.15)})
		var u := -half + 2.5
		while u < half - 2.0:
			var win := PaperKit.rect(1.1, 0.7, u, y + 2.0)
			b.card(win, xf * Transform3D(Basis(), Vector3(0, 0, side * 0.1)), Color("#2a221c"), {"thick": 0.02, "edge": 0.0, "lip": 0.0})
			b.card(win, xf * Transform3D(Basis(), Vector3(0, 0, -side * 0.1)), Color("#2a221c"), {"thick": 0.02, "edge": 0.0, "lip": 0.0})
			u += 3.2
		# Vertical board battens.
		var v := -half + 0.8
		while v < half:
			b.box(wpos + fx * v + fz * side * 0.1 + Vector3(0, y + H * 0.5 - 0.2, 0), Vector3(0.12, H + 0.4, 0.05), Transform3D(bas, Vector3.ZERO), wood_dark)
			v += 1.6
	# Gable ends: portal openings big enough for the cars.
	var gw := hw + 0.45
	for sgn: float in [-1.0, 1.0]:
		var gpos: Vector3 = org + fx * sgn * half
		var gx := Basis(fz, Vector3.UP, fz.cross(Vector3.UP))
		var poly := PackedVector2Array([
			Vector2(-gw, y + H), Vector2(0, y + H + 2.2), Vector2(gw, y + H), Vector2(gw, y + H - 0.6),
			Vector2(gw - 0.6, y + H - 0.6), Vector2(gw - 0.6, y + H - 0.2), Vector2(-gw + 0.6, y + H - 0.2), Vector2(-gw + 0.6, y + H - 0.6), Vector2(-gw, y + H - 0.6)])
		b.card(poly, Transform3D(gx, gpos), wood_dark, {"thick": 0.16, "edge": 0.06, "lip": 0.1, "back": wood_dark})
	# Roof.
	var ov := 0.9
	for side: float in [-1.0, 1.0]:
		var e0: Vector3 = org + fz * side * (gw + 0.5) + Vector3(0, y + H - 0.3, 0)
		var r0 := org + Vector3(0, y + H + 2.25, 0)
		b.slab(e0 - fx * (half + ov), e0 + fx * (half + ov), r0 + fx * (half + ov), r0 - fx * (half + ov), 0.14, roof)
	# Stone abutments and timber trestles.
	for sgn: float in [-1.0, 1.0]:
		b.box(org + fx * sgn * (half - 1.0) + Vector3(0, (y + wy - 1.2) * 0.5, 0), Vector3(2.2, y - wy + 1.2, (hw + 0.6) * 2.0), Transform3D(bas, Vector3.ZERO), STONE_DARK)
	for u in [-half * 0.35, half * 0.35]:
		b.box(org + fx * u + Vector3(0, (y + wy - 1.0) * 0.5 - 0.3, 0), Vector3(0.5, y - wy + 0.4, (hw + 0.2) * 2.0), Transform3D(bas, Vector3.ZERO), wood_dark)
	# Deck underside.
	b.slab(org - fx * half - fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), org + fx * half - fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), org + fx * half + fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), org - fx * half + fz * (hw + 0.2) + Vector3(0, y - 0.45, 0), 0.3, wood_dark)


func is_coastal() -> bool:
	return def.has("coast")


func sea_color() -> Color:
	var c := Color("#4f86a8") if wx.get("kind", "dry") == "dry" else Color("#557886")
	return c if tod == 0 else (c.darkened(0.3) if tod == 1 else c.darkened(0.85))


## Surf lines along the shore, boats on the water, a lighthouse on the headlands and, at the
## harbour, stone quays with moored fishing boats near the start.
func _make_coast_dressing() -> void:
	var tr := track.terrain
	var cst: Dictionary = def["coast"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def["seed"]) + 404
	var b := PaperKit.Builder.new(int(def["seed"]))
	var lay := Basis(Vector3.RIGHT, -PI * 0.5)
	var surf := Color("#eef2ee")
	var shore: Array = []      # sea cells touching land, near enough to the road to be seen
	var open_sea: Array = []
	for z in range(1, tr.nz - 1):
		for x in range(1, tr.nx - 1):
			var k := z * tr.nx + x
			if tr.sea[k] != 1 or tr._mind[k] > track.width * 0.5 + 260.0:
				continue
			var p := Vector2(tr.origin.x + x * tr.cell, tr.origin.y + z * tr.cell)
			if tr.sea[k - 1] == 0 or tr.sea[k + 1] == 0 or tr.sea[k - tr.nx] == 0 or tr.sea[k + tr.nx] == 0:
				shore.append(p)
			elif tr._mind[k] > 40.0:
				open_sea.append(p)
	# Surf: short pale cut strips hugging the shoreline.
	for p in shore:
		if rng.randf() < 0.55:
			var yaw := rng.randf() * TAU
			b.card(PaperKit.rrect(rng.randf_range(2.5, 5.5), 0.45, 0.2, 0, -0.22), Transform3D(Basis(Vector3.UP, yaw) * lay, Vector3(p.x + rng.randf_range(-2, 2), tr.sea_y + 0.05, p.y + rng.randf_range(-2, 2))), surf, {"thick": 0.02, "edge": 0.0, "lip": 0.0, "sides": false})
	# Wave dashes further out.
	for i in mini(open_sea.size(), 260):
		var p: Vector2 = open_sea[rng.randi() % open_sea.size()]
		b.card(PaperKit.rrect(rng.randf_range(1.5, 3.5), 0.22, 0.1, 0, -0.11), Transform3D(Basis(Vector3.UP, 0.5) * lay, Vector3(p.x + rng.randf_range(-3, 3), tr.sea_y + 0.04, p.y + rng.randf_range(-3, 3))), sea_color().lightened(0.25), {"thick": 0.02, "edge": 0.0, "lip": 0.0, "sides": false})
	# Boats out on the water.
	var station := 75.0
	while station < track.finish_s:
		var i := track.index_at(station)
		var placed := false
		for offset: float in [38.0, 50.0, 64.0, 80.0]:
			for side: float in [-1.0, 1.0]:
				var p := track.pts[i] + track.nrm[i] * offset * side
				if _boat_fits(p):
					_boat(b, Vector3(p.x, tr.sea_y, p.y), rng.randf() * TAU, rng, rng.randf() < 0.56)
					placed = true
					break
			if placed:
				break
		station += rng.randf_range(230.0, 410.0) if placed else 45.0
	# Lighthouses on headlands: land cells beside the sea, well clear of the road.
	if cst.get("lighthouse", false):
		var placed: Array = []
		shore.shuffle()
		for p in shore:
			if placed.size() >= maxi(1, int(track.length / 4000.0)):
				break
			if track.clearance(p) < 40.0:
				continue
			var land := Vector2.ZERO
			var found := false
			for d in [Vector2(tr.cell, 0), Vector2(-tr.cell, 0), Vector2(0, tr.cell), Vector2(0, -tr.cell)]:
				if tr.supports_prop(p + d * 2.0,3.0):
					land = p + d * 2.0
					found = true
					break
			if not found or track.clearance(land) < 35.0:
				continue
			var far_enough := true
			for q in placed:
				if q.distance_to(land) < 900.0:
					far_enough = false
			if far_enough:
				placed.append(land)
				_lighthouse(b, Vector3(land.x, tr.height(land), land.y))
	# Harbour: quays and moored boats near the start of the stage.
	if cst.get("harbour", false):
		var start := track.pts[0]
		shore.sort_custom(func(a, c): return a.distance_to(start) < c.distance_to(start))
		var quays := 0
		var used: Array = []
		for p in shore:
			if quays >= 3:
				break
			var ok := true
			for q in used:
				if q.distance_to(p) < 45.0:
					ok = false
			if not ok:
				continue
			# Point the quay from the land out to sea.
			var out := Vector2.ZERO
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				if tr.is_sea(p + d * tr.cell * 3.0):
					out += d
			if out.length() < 0.5:
				continue
			out = out.normalized()
			used.append(p)
			quays += 1
			var yaw := atan2(out.x, out.y)
			var qb := Basis(Vector3.UP, yaw)
			var qc := Vector3(p.x, tr.sea_y, p.y) + Vector3(out.x, 0, out.y) * 6.0
			b.box(Vector3(0, 0.4, 0), Vector3(4.0, 2.2, 26.0), Transform3D(qb, qc), Color("#b8b2a4"), Color("#cfc8b8"))
			for k in 4:
				var bollard := qc + qb * Vector3(1.6, 1.7, -9.0 + k * 6.0)
				b.box(bollard, Vector3(0.3, 0.5, 0.3), Transform3D(), Color("#3a3a40"))
			for side in [-1.0, 1.0]:
				for k in 2:
					var bp := qc + qb * Vector3(side * 4.4, 0.0, -6.0 + k * 9.0)
					if not _boat_fits(Vector2(bp.x, bp.z)):
						continue
					_boat(b, bp, yaw + rng.randf_range(-0.1, 0.1), rng, false)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _boat_fits(p: Vector2) -> bool:
	for point: Vector2 in [Vector2.ZERO, Vector2(-4, -4), Vector2(-4, 4), Vector2(4, -4), Vector2(4, 4)]:
		if not track.terrain.is_sea(p + point) or track.terrain.height(p + point) >= track.terrain.sea_y:
			return false
	return true


## A little paper fishing boat (or sailing dinghy) sitting on the water.
func _boat(b: PaperKit.Builder, at: Vector3, yaw: float, rng: RandomNumberGenerator, sail: bool) -> void:
	var cols := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a"), Color("#ece6d8")]
	var hull: Color = cols[rng.randi() % cols.size()]
	var L := rng.randf_range(4.5, 7.0)
	var bas := Basis(Vector3.UP, yaw)
	var boat := Transform3D(bas, at)
	var xf := Transform3D(bas * Basis(Vector3.UP, PI * 0.5), at)
	# Hull: a side-profile prism (bow raked up), extruded across the beam.
	var prof := PackedVector2Array([Vector2(-L * 0.5, 0.75), Vector2(-L * 0.42, -0.15), Vector2(L * 0.3, -0.15), Vector2(L * 0.5, 0.95)])
	b.card(prof, xf, hull, {"thick": 1.9, "edge": 0.06, "lip": 0.1, "back": hull})
	b.box(Vector3(0, 0.8, 0), Vector3(1.6, 0.06, L * 0.85), boat, Color("#d8c8a8"))
	if sail:
		b.box(Vector3(0, 3.0, 0.3), Vector3(0.1, 4.4, 0.1), boat, Color("#6e5038"))
		var sp := PackedVector2Array([Vector2(0, 1.2), Vector2(0, 5.0), Vector2(-L * 0.4, 1.3)])
		b.card(sp, Transform3D(bas * Basis(Vector3.UP, PI * 0.5), at + bas * Vector3(0, 0, 0.3)), Color("#f4efe2"), {"thick": 0.02, "edge": 0.03, "lip": 0.0})
		var jib := PackedVector2Array([Vector2(0.18, 1.25), Vector2(0.18, 4.7), Vector2(L * 0.36, 1.45)])
		b.card(jib, xf.translated_local(Vector3(0, 0, 0.04)), hull.lightened(0.2), {"thick": 0.02, "edge": 0.025, "lip": 0.0})
	else:
		# Wheelhouse and a short mast.
		b.box(Vector3(0, 1.45, -L * 0.1), Vector3(1.3, 1.3, 1.5), boat, Color("#ece6d8"), Color("#4a5a6a"))
		b.box(Vector3(0, 1.6, -L * 0.1 - 0.76), Vector3(0.9, 0.4, 0.02), boat, Color("#2a3440"))
		b.box(Vector3(0, 2.6, L * 0.2), Vector3(0.08, 2.6, 0.08), boat, Color("#6e5038"))


## A striped lighthouse with a lamp room.
func _lighthouse(b: PaperKit.Builder, at: Vector3) -> void:
	var sides := 8
	for band in 6:
		var y0 := band * 2.6
		var r0 := 2.4 - band * 0.22
		var r1 := 2.4 - (band + 1) * 0.22
		var col := Color("#c8553d") if band % 2 == 1 else Color("#f1ece2")
		for k in sides:
			var a0 := float(k) / sides * TAU
			var a1 := float(k + 1) / sides * TAU
			b.slab(at + Vector3(cos(a0) * r0, y0, sin(a0) * r0), at + Vector3(cos(a1) * r0, y0, sin(a1) * r0),
				at + Vector3(cos(a1) * r1, y0 + 2.6, sin(a1) * r1), at + Vector3(cos(a0) * r1, y0 + 2.6, sin(a0) * r1), 0.08, col)
	var top := at + Vector3(0, 15.6, 0)
	b.box(top + Vector3(0, 0.15, 0), Vector3(3.6, 0.3, 3.6), Transform3D(), Color("#3a3a40"))
	b.box(top + Vector3(0, 1.1, 0), Vector3(1.8, 1.6, 1.8), Transform3D(), Color("#ffe9a8"), Color(-1, 0, 0), tod > 0)
	b.box(top + Vector3(0, 2.2, 0), Vector3(2.2, 0.6, 2.2), Transform3D(), Color("#3a3a40"))
	b.box(at + Vector3(3.2, 1.4, 0), Vector3(4.0, 2.8, 3.2), Transform3D(), Color("#f1ece2"), Color("#4a5a6a"))
	# At dusk and night the lamp room is a glowing core with a beam sweeping round the sea and coast.
	if tod > 0 or changing_light():
		var core := LightHalo.make(Color("#ffe9a8"), 7.0, 1.0)
		core.position = top + Vector3(0, 1.1, 0)
		add_child(core)
		_lit_beacons.append(core)
		var sweep := Node3D.new()
		sweep.position = top + Vector3(0, 1.1, 0)
		add_child(sweep)
		for side in [0.0, PI]:
			var beam := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 9.0
			cm.bottom_radius = 0.3
			cm.height = 150.0
			cm.radial_segments = 10
			cm.rings = 1
			cm.cap_top = false
			cm.cap_bottom = false
			beam.mesh = cm
			var bm := ShaderMaterial.new()
			bm.shader = preload("res://shaders/beam_cone.gdshader")
			bm.set_shader_parameter("col", Vector3(1.0, 0.92, 0.65))
			bm.set_shader_parameter("k", 0.55)
			beam.material_override = bm
			beam.rotation = Vector3(PI * 0.5, side, 0.0)
			beam.position = Vector3(sin(side) * 0.0, 0, 0)
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var arm := Node3D.new()
			arm.rotation.y = side
			sweep.add_child(arm)
			beam.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			beam.position = Vector3(0, 0, 75.0)
			arm.add_child(beam)
		_beacons.append(sweep)


## Parc fermé layout: the lot covers the last stretch of road past the flying finish.
const PARC_BACK := 16.0          # lot centre, metres before the road's end
const PARC_LATS := [-10.0, 10.0, -5.0, 5.0]


## Centre of the parc fermé lot.
func parc_center() -> Vector2:
	return track.point_at(track.length - PARC_BACK)


## Parking bay k (in order of arrival): [stop distance along the road, lateral offset].
static func parc_bay(length: float, k: int) -> Array:
	return [length - 8.0 - (k / 4) * 7.0, PARC_LATS[k % 4]]


## Parc fermé: a flat gravel lot where the road ends, with marked parking bays, service gazebos and
## vans, a PARC FERMÉ gantry, and spectators behind tape.
func _make_parc_ferme() -> void:
	var c := parc_center()
	var i := track.index_at(track.length - PARC_BACK)
	var hd := track.heading_at(i)
	var y := track.road_h_i(i)
	var root := Node3D.new()
	root.position = Vector3(c.x, y, c.y)
	root.rotation.y = hd
	add_child(root)
	var b := PaperKit.Builder.new(int(def["seed"]))
	var lay := Basis(Vector3.RIGHT, -PI * 0.5)
	var gravel: Color = Color(def["pal"]["road"]).lightened(0.12)
	# Gravel lot (local +z = direction of travel).
	b.card(PaperKit.rrect(34.0, 36.0, 2.0, 0, -18.0), Transform3D(lay, Vector3(0, ROAD_Y - 0.02, 0)), gravel, {"thick": 0.06, "edge": 0.08, "lip": 0.1})
	# Bay lines for two rows of four.
	for row in 2:
		var zc := 8.0 - row * 7.0
		for lx in [-12.5, -7.5, -2.5, 2.5, 7.5, 12.5]:
			b.box(Vector3(lx, ROAD_Y + 0.05, zc), Vector3(0.16, 0.02, 5.2), Transform3D(), PaperKit.CREAM)
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(side * 7.5, ROAD_Y + 0.05, zc + 2.6), Vector3(10.0, 0.02, 0.16), Transform3D(), PaperKit.CREAM)
	# Service gazebos past the end of the road, each with a van and a tyre stack.
	var cols := [Color("#c8553d"), Color("#3f6fa8"), Color("#e8b04a"), Color("#2f8a8a")]
	for k in 4:
		var gx := -13.5 + k * 9.0
		var gz := 22.0
		for px in [-1.4, 1.4]:
			for pz in [-1.4, 1.4]:
				b.box(Vector3(gx + px, 1.25, gz + pz), Vector3(0.08, 2.5, 0.08), Transform3D(), Color("#d8d4cc"))
		var cc: Color = cols[k]
		b.slab(Vector3(gx - 1.7, 2.5, gz - 1.7), Vector3(gx + 1.7, 2.5, gz - 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc)
		b.slab(Vector3(gx + 1.7, 2.5, gz + 1.7), Vector3(gx - 1.7, 2.5, gz + 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc.darkened(0.12))
		b.slab(Vector3(gx + 1.7, 2.5, gz - 1.7), Vector3(gx + 1.7, 2.5, gz + 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc.lightened(0.1))
		b.slab(Vector3(gx - 1.7, 2.5, gz + 1.7), Vector3(gx - 1.7, 2.5, gz - 1.7), Vector3(gx, 3.3, gz), Vector3(gx, 3.3, gz), 0.04, cc.lightened(0.05))
		b.box(Vector3(gx - 0.6, 0.45, gz), Vector3(1.6, 0.9, 0.7), Transform3D(), Color("#8a6a48"))
		b.box(Vector3(gx + 0.4, 1.15, gz + 5.2), Vector3(2.1, 2.3, 4.8), Transform3D(), PaperKit.CREAM, Color("#d8d4cc"))
		b.box(Vector3(gx + 0.4, 1.0, gz + 2.79), Vector3(2.12, 0.35, 0.02), Transform3D(), cc)
		for t in 3:
			b.box(Vector3(gx + 1.2, 0.15 + t * 0.3, gz - 0.9), Vector3(0.7, 0.28, 0.7), Transform3D(), Color("#2b2420"))
	# Tape lines down both sides with spectators behind them.
	for side: float in [-1.0, 1.0]:
		for z in range(-16, 18, 4):
			b.box(Vector3(side * 16.5, 0.5, z), Vector3(0.06, 1.0, 0.06), Transform3D(), Color("#d8d4cc"))
		b.box(Vector3(side * 16.5, 0.9, 0.0), Vector3(0.02, 0.08, 32.0), Transform3D(), Color("#e8b04a"))
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	root.add_child(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def["seed"]) + 77
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var crowd: Dictionary = Pieces.spectators(def["pal"], rng)
			var smi := MeshInstance3D.new()
			smi.mesh = crowd["mesh"]
			smi.material_override = paper_mat
			smi.position = Vector3(side * (18.0 + rng.randf() * 1.0), 0.0, -12.0 + k * 6.5 + rng.randf() * 1.5)
			smi.rotation.y = -side * PI * 0.5
			root.add_child(smi)
			_crowd.append([smi, smi.position.y, rng.randf() * TAU, false])
	# PARC FERMÉ gantry over the entrance, lettered on both faces.
	var gate := MeshInstance3D.new()
	gate.mesh = Pieces.arch(track.width + 3.0, false)
	gate.material_override = paper_mat
	gate.position = Vector3(0, 0, -17.0)
	root.add_child(gate)
	for face in [0, 1]:
		var l := Label3D.new()
		l.text = "PARC FERMÉ"
		l.font = PaperTheme.font()
		l.font_size = 96
		l.pixel_size = 0.01
		l.modulate = Color("#2b2b2b")
		l.outline_size = 0
		l.shaded = true
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.position = Vector3(0, 5.15, -17.0 + (0.09 if face == 1 else -0.09))
		l.rotation.y = 0.0 if face == 1 else PI
		root.add_child(l)
	parc_root = root


var parc_root: Node3D
var _flat_mats := {}
func _flat_mat(c: Color) -> Material:
	if not _flat_mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		m.metallic_specular = 0.0
		_flat_mats[c] = m
	return _flat_mats[c]


## Autumn: dry leaves gusting across the road around the camera, tumbling as they go.
## Gentle ambient life near the camera: dust and pollen motes in dry weather, light flurries on snowy stages that
## are not actually snowing. (Autumn already has falling leaves.)
func _make_ambient() -> void:
	var snowy_loc: bool = str(def.get("loc_id", "")) in ["alpine", "lakes", "taiga"]
	var raining: bool = kind() == "rain"
	var snowing: bool = kind() == "snow"
	if raining or snowing or not weather_fx or Settings.fx_level() < 1:
		return
	var p := CPUParticles3D.new()
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)   # fine dust specks (they were flake-sized)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.45) if snowy_loc else Color(1.0, 0.92, 0.7, 0.35)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.mesh = q
	p.amount = roundi(lerpf(10.0, 30.0, float(Settings.g("particles"))))   # occasional, not a flurry
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 3.0, 18)
	p.direction = Vector3(1, -0.1, 0.4)
	p.spread = 70.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.2, -0.25 if snowy_loc else 0.04, 0.1)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0 if snowy_loc else 0.8
	p.position = Vector3(0, 2.0, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = RenderLayers.SMALL_LAYER
	weather_fx.add_child(p)
	p.emitting = true


func _make_leaves() -> void:
	var lp := CPUParticles3D.new()
	lp.local_coords = false
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	# A leaf: a pointed oval cut from paper.
	var leaf := PackedVector2Array()
	for k in 10:
		var a := TAU * k / 10.0
		leaf.append(Vector2(cos(a) * 0.11, sin(a) * 0.17 * (1.0 + 0.35 * signf(sin(a)) * absf(sin(a)))))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in leaf.size():
		var a0 := leaf[k]
		var a1 := leaf[(k + 1) % leaf.size()]
		st.set_normal(Vector3(0, 0, 1))
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(a1.x, a1.y, 0))
		st.add_vertex(Vector3(a0.x, a0.y, 0))
	var lm := st.commit()
	lm.surface_set_material(0, mat)
	lp.mesh = lm
	lp.amount = roundi(lerpf(24.0, 75.0, float(Settings.g("particles"))))
	lp.lifetime = 5.0
	lp.preprocess = 5.0
	lp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	lp.emission_box_extents = Vector3(28, 0.8, 28)
	lp.position = Vector3(0, 1.1, 0)
	lp.direction = Vector3(1.0, 0.1, 0.35)
	lp.spread = 35.0
	lp.initial_velocity_min = 2.5
	lp.initial_velocity_max = 6.0
	lp.gravity = Vector3(0.8, -0.4, 0.25)
	lp.damping_min = 0.2
	lp.damping_max = 0.6
	lp.angular_velocity_min = -320.0
	lp.angular_velocity_max = 320.0
	lp.angle_min = 0.0
	lp.angle_max = 360.0
	lp.scale_amount_min = 0.8
	lp.scale_amount_max = 1.5
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 0.85, 1.0])
	g.colors = PackedColorArray([Color("#c8553d"), Color("#e8a040"), Color("#d0682e"), Color("#a8452e"), Color("#e8c05a")])
	lp.color_initial_ramp = g
	lp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lp.layers = RenderLayers.SMALL_LAYER
	weather_fx.add_child(lp)
	_wind_leaves = lp


func _make_weather(rebuild := false) -> void:
	if weather_fx != null:
		weather_fx.queue_free()
	weather_fx = Node3D.new()
	add_child(weather_fx)
	var kind: String = wx["particles"]
	var amb_env := ""
	var amb_id := str(def.get("loc_id", ""))
	if track.circuit and bool(def.get("rx", {}).get("stadium", false)):
		amb_env = "stadium"
	elif amb_id in ["canyon", "arena"] or str(def.get("id", "")).begins_with("sandstone"):
		amb_env = "desert"
	elif amb_id in ["pinewood", "moor", "taiga", "lakes", "autumn"]:
		amb_env = "forest"
	Sfx.set_ambience(kind, amb_env)
	if (def.get("leaves", false) or (def.loc_id in ["autumn","pinewood"] and kind != "snow")) and not rebuild:
		if def.get("leaves", false):
			_make_leaves()
		leaf_litter = LeafLitter.new()
		leaf_litter.name = "LeafLitter"
		add_child(leaf_litter)
		leaf_litter.build(track, int(def.seed))
	if kind == "":
		return
	_particles = CPUParticles3D.new()
	_particles.local_coords = false
	var qm := QuadMesh.new()
	if kind == "rain":
		qm.size = Vector2(0.05, 1.1)
		var streak := ShaderMaterial.new()
		streak.shader = preload("res://shaders/rain.gdshader")
		streak.set_shader_parameter("dim", _air_dim())
		qm.material = streak
		_particles.set_meta("base_amount", 900)
		_particles.lifetime = 0.9
		_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_particles.emission_box_extents = Vector3(32, 1, 32)
		_particles.direction = Vector3(0.12, -1, 0.05)
		_particles.spread = 2.0
		_particles.gravity = Vector3.ZERO
		_particles.initial_velocity_min = 26.0
		_particles.initial_velocity_max = 30.0
		_particles.position = Vector3(0, 22, 0)
	else:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/snow.gdshader")
		mat.set_shader_parameter("dim", _air_dim())
		qm.material = mat
		qm.size = Vector2(0.2, 0.2)
		_particles.set_meta("base_amount", 700)
		_particles.lifetime = 7.0
		_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_particles.emission_box_extents = Vector3(32, 1, 32)
		_particles.direction = Vector3(0.3, -1, 0.1)
		_particles.spread = 25.0
		_particles.gravity = Vector3(0.2, -0.25, 0)
		_particles.initial_velocity_min = 2.0
		_particles.initial_velocity_max = 3.2
		_particles.angular_velocity_min = -200.0
		_particles.angular_velocity_max = 200.0
		_particles.angle_min = 0.0
		_particles.angle_max = 360.0
		_particles.scale_amount_min = 0.6
		_particles.scale_amount_max = 1.3
		_particles.position = Vector3(0, 16, 0)
	_particles.mesh = qm
	_particles.amount = int(_particles.get_meta("base_amount"))
	_particles.preprocess = _particles.lifetime
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.layers = RenderLayers.SMALL_LAYER
	weather_fx.add_child(_particles)


## Rain and snow are drawn unlit, so at dusk and night they are dimmed by hand; drops inside the headlight beam then glow.
func _air_dim() -> float:
	return 0.55 if tod == 2 else (0.82 if tod == 1 else 1.0)


## Isolated banks in wet or dawn valleys. Their spacing is seeded per stage.
func _make_fog_banks() -> void:
	var wet_valley := kind() == "rain" and str(def["loc_id"]) in ["moor", "pinewood", "alpine", "lakes", "autumn", "taiga"]
	if track.rx or is_coastal() or not (_morning or wet_valley):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.seed) + 903
	var s := track.start_s + rng.randf_range(150.0, 310.0)
	var col := Color("#d6dadc") if tod < 2 else Color("#454e66")
	while s < track.finish_s - 80.0:
		var i := track.index_at(s)
		var offset := rng.randf_range(24.0, 40.0)
		var p := track.pts[i] + track.nrm[i] * offset
		var ground := track.terrain.height(p)
		var opposite := track.pts[i] - track.nrm[i] * offset
		var other_ground := track.terrain.height(opposite)
		if other_ground < ground:
			p = opposite
			ground = other_ground
		if track.bridge_at(s, 12.0).is_empty():
			var radius := Vector3(rng.randf_range(18.0, 33.0), rng.randf_range(4.8, 7.0), rng.randf_range(18.0, 33.0))
			var centre := Vector3(p.x, ground + radius.y * 0.48, p.y)
			_add_mist(s, centre, radius, col, rng.randf(), false)
			# Overlap the softer road volumes around bends and over crests.
			# Keep the seeded roadside banks in their original locations.
			var count := 5 if def.loc_id == "moor" else 3
			for j in count:
				var station := s + 55.0 * j
				if station > track.finish_s - 65.0:
					break
				if track.tunnel_at(station, 40.0) or not track.bridge_at(station, 12.0).is_empty():
					continue
				var road := track.point_at(station)
				var origin := Vector3(road.x, track.road_h(station) + 1.2, road.y)
				_add_mist(station, origin, Vector3(54, 11, 54), col, 0.0, true)
			s += rng.randf_range(740.0, 1080.0)
		else:
			s += 95.0


func _add_mist(station: float, centre: Vector3, radius: Vector3, col: Color, variation: float, road_mist: bool) -> void:
	var box := BoxMesh.new()
	box.size = radius * 2.0
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/mist.gdshader")
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("seed", variation)
	m.set_shader_parameter("road_mist", road_mist)
	m.render_priority = -20
	var mi := MeshInstance3D.new()
	mi.name = ("RoadMist%d" if road_mist else "ValleyFogBank%d") % roundi(station)
	mi.mesh = box
	mi.material_override = m
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	add_child(mi)


func _make_birds() -> void:
	birds = Birds.new()
	birds.name = "Birds"
	add_child(birds)
	birds.setup(track, paper_mat, int(def["seed"]), wx["kind"] == "rain", def["loc_id"])


## Per-frame: keep weather and birds around the focus, aim the frontal fill along the camera.
var _bonnet := false


## Bonnet view looks at the horizon: give it a pale paper sky and a soft fog so the edge of the
## printed ground never shows.
func _ground_bg() -> Color:
	var g: Color = sea_color() if is_coastal() else Color(def["pal"]["ground"])
	return g if tod < 2 else g.darkened(0.85)


## Distance haze: far hills fade toward the sky colour; at dawn a thicker low mist lies over the valleys.
## The paper material for cars: identical to the stage's, with a thin rim of sky-tinted light on panel edges.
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


func _sync_variants() -> void:
	_sync_fades()
	for key in _variants.keys():
		var parts: PackedStringArray = str(key).split("|")
		variant_material(parts[0] == "true", float(parts[1]), parts.size() > 2 and parts[2] == "true", parts.size() > 3 and parts[3] == "true")
	_sync_car_mat()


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
		if nm in ["dirt", "dirt_col", "car_detail_tex", "car_detail", "car_detail_bias", "car_finish", "marten_finish_maps", "fleet_finish_maps"]:
			continue   # the cars' own mud, not the world's; the cars' own detail atlas
		_car_mat.set_shader_parameter(nm, paper_mat.get_shader_parameter(nm))
	if _car_mat.get_shader_parameter("car_detail_tex") == null and ResourceLoader.exists(CAR_DETAIL_ATLAS):
		_car_mat.set_shader_parameter("car_detail_tex", load(CAR_DETAIL_ATLAS))
	if _tunnel_finish != null:
		if _tunnel_finish.shader != paper_mat.shader:
			_tunnel_finish.shader = paper_mat.shader
		_tunnel_lining_material()
	_car_mat.set_shader_parameter("car_detail", 1.0 if Settings.fx_level() >= 1 else 0.0)   # SubCraft wear/mud/dust masks: off on Low
	_car_mat.set_shader_parameter("car_detail_bias", 1.0 if Settings.fx_level() == 1 else 0.0)   # Medium reads one mip down (half resolution)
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
			if u.name not in ["dirt", "dirt_col", "rub_extent", "rub_map"]:
				rival.set_shader_parameter(u.name, _car_mat.get_shader_parameter(u.name))
		preload("res://scripts/car/hopper_exterior.gd").sync_finish(rival)
	if _cockpit_mat != null:
		for u in _car_mat.shader.get_shader_uniform_list():
			var cn: String = u["name"]
			if cn not in ["dirt","dirt_col","rub_extent","rub_map"]:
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


## Crowds near the action jump and wave for a couple of seconds (jumps, splashes).
var _sea_mat: ShaderMaterial
var _water_mats: Array = []     # river and ford sheets, so rain can start or stop on them
var _beacons: Array = []        # lighthouse sweeps
var _lit_beacons: Array = []
var rainbow_force := 0.0   # dev: show the rainbow at once
var _storm_next := 9.0
var _flash := 0.0
var _thunder_in := -1.0
var _base_key := 0.0


## Storm stages: now and then a flash lights the sky and the scene, and thunder rolls in a little later.
func _update_storm(dt: float) -> void:
	if kind() != "rain" or key_light == null or Settings.fx_level() < 1:
		return
	_storm_next -= dt
	if _storm_next <= 0.0 and _flash <= 0.0:
		_storm_next = randf_range(9.0, 24.0)
		_flash = 1.0
		_thunder_in = randf_range(0.8, 3.2)
		_base_key = key_light.light_energy
		_spawn_bolt()
	if _thunder_in >= 0.0:
		_thunder_in -= dt
		if _thunder_in < 0.0:
			Sfx.play("thud", -3.0, 0.42)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 3.2)
		# Two quick pulses.
		var pulse := _flash * (0.6 + 0.4 * sin(_flash * 22.0))
		if _sky_mat:
			_sky_mat.set_shader_parameter("flash", pulse)
		key_light.light_energy = maxf(_base_key, 0.0) + pulse * 1.6
		env.ambient_light_energy = float(wx.amb_e) * 0.95 + pulse * 0.6
		if _flash <= 0.0:
			if _sky_mat:
				_sky_mat.set_shader_parameter("flash", 0.0)
			key_light.light_energy = _base_key
			env.ambient_light_energy = float(wx.amb_e) * 0.95


# Reuse the bounded fieldstone simulation. Only the struck fence batch changes.
func _scatter(pos: Vector3, velocity: Vector3, tint: Color, radius: float, wood := false) -> void:
	var n := MeshInstance3D.new()
	if wood:
		var b := PaperKit.Builder.new()
		var length := randf_range(.22,.95)
		b.card(PackedVector2Array([Vector2(-length*.5,-radius),Vector2(length*.5,-radius),
			Vector2(length*.32,0),Vector2(length*.44,radius),Vector2(-length*.5,radius)]),
			Transform3D.IDENTITY,tint,{"thick":.045,"lip":0.,"edge":0.})
		n.mesh = b.mesh()
		n.material_override = paper_mat
	else:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 7
		sphere.rings = 3
		sphere.radius = radius
		sphere.height = radius*2.
		var finish := StandardMaterial3D.new()
		finish.albedo_color = tint
		finish.roughness = .87
		sphere.material = finish
		n.mesh = sphere
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = pos
	add_child(n)
	_stones.append({"node":n,"vel":velocity,"axis":Vector3(1,randf(),randf()).normalized(),
		"spin":randf_range(4.,11.),"rest":false,"age":0.,"radius":radius,"gravity":9.81})
	_trim_debris()


func tree_impact(idx: int, at: Vector2, direction: Vector2) -> void:
	var drop := scenery.struck_tree(idx,_winter > .5 or wx.kind == "snow",direction)
	if drop.is_empty():
		return
	for j in (4 if Settings.fx_level() < 2 else 8):
		var d := Vector2.from_angle(j*2.4)*randf_range(.35,1.)
		var radius := randf_range(.11,.19) if drop.snow else randf_range(.065,.10)
		_scatter(Vector3(at.x+d.x,drop.height+randf_range(-.5,.5),at.y+d.y),
			Vector3(d.x,randf_range(-1.,.4),d.y),drop.color,radius)


func break_fence(bar: Dictionary, station: float, reach: float, velocity: Vector2) -> bool:
	var panels: Array = bar.panels
	var dirty := {}
	var start := maxi(0,floori((station-reach-bar.s0)*.5))
	var last := mini(panels.size()-1,floori((station+reach-bar.s0)*.5))
	for i in range(start,last+1):
		var part: Dictionary = panels[i]
		if part.broken:
			continue
		part.broken = true
		if part.sign != null:
			part.sign.hide()
		var node: MeshInstance3D = part.node
		if not dirty.has(node):
			dirty[node] = node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = dirty[node][Mesh.ARRAY_VERTEX]
		# Collapse only this panel's triangles, retaining offsets for subsequent hits.
		for j in range(part.first+1,part.end):
			verts[j] = verts[part.first]
		dirty[node][Mesh.ARRAY_VERTEX] = verts
	for node: MeshInstance3D in dirty:
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,dirty[node])
		node.mesh = replacement
	if dirty.is_empty():
		return false
	var at := track.edge_point(station,bar.side*track.barrier_wall(bar,station))
	var v := velocity.limit_length(20.)*.35
	for j in 7:
		var along := track.tang[track.index_at(station)]*randf_range(-reach,reach)
		_scatter(Vector3(at.x+along.x,track.terrain.height(at)+randf_range(.3,.8),at.y+along.y),
			Vector3(v.x+randf_range(-2.,2.),randf_range(2.,5.),v.y+randf_range(-2.,2.)),
			Color("#985d36").lightened(randf()*.32),.045,true)
	return true


func _trim_debris() -> void:
	while _stones.size() > 24:
		var old: Dictionary = _stones.pop_front()
		(old.node as Node3D).queue_free()


## Fieldstones knocked off a stone wall by a car: they fly towards the road, tumble, settle and are tidied away after a while.
var _stones: Array = []
var _stone_meshes: Array = []


func knock_stones(at: Vector2, toward_road: Vector2, strength: float, ground_y: float) -> void:
	if _stone_meshes.is_empty():
		var tones := [Color("#a39b8c"), Color("#b7ae9c"), Color("#8f887b"), Color("#c3bba8"), Color("#9c9384")]
		for k in tones.size():
			var sb := PaperKit.Builder.new(900 + k)
			sb.box(Vector3.ZERO, Vector3(0.50 - 0.04 * k, 0.26, 0.30 + 0.03 * k), Transform3D(), tones[k])
			_stone_meshes.append(sb.mesh())
	var count := 1 + (1 if strength > 5.0 else 0) + (1 if strength > 9.0 else 0) + (1 if strength > 14.0 else 0)
	var side := Vector2(-toward_road.y, toward_road.x)
	for i in count:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _stone_meshes[randi() % _stone_meshes.size()]
		mi.material_override = paper_mat
		n.add_child(mi)
		add_child(n)
		var p := at + side * randf_range(-0.8, 0.8) + toward_road * 0.3
		n.position = Vector3(p.x, ground_y + 0.45 + i * 0.3, p.y)
		var spd := 2.6 + strength * 0.5 + randf_range(0.0, 1.5)
		var dir := (toward_road + side * randf_range(-0.5, 0.5)).normalized()
		_stones.append({"node": n, "vel": Vector3(dir.x * spd, randf_range(2.0, 4.0), dir.y * spd), "axis": Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized(),
			"spin": randf_range(3.0, 8.0), "rest": false, "age": 0.0})
	_trim_debris()
	Sfx.play("thud", -8.0, 1.2)


func _stones_step(dt: float) -> void:
	if _stones.is_empty():
		return
	for st: Dictionary in _stones:
		var n: Node3D = st.node
		st.age = float(st.age) + dt
		if st.rest:
			continue
		var v: Vector3 = st.vel
		v.y -= float(st.get("gravity",22.0)) * dt
		n.position += v * dt
		n.rotate(st.axis, float(st.spin) * dt)
		var gy := track.terrain.height(Vector2(n.position.x, n.position.z)) + float(st.get("radius",.13))
		if n.position.y <= gy and v.y < 0.0:
			n.position.y = gy
			if Vector2(v.x, v.z).length() < 1.0 and absf(v.y) < 2.0:
				st.rest = true
				var e := n.rotation
				n.rotation = Vector3(snappedf(e.x, PI * 0.5), e.y, snappedf(e.z, PI * 0.5))
			else:
				v.y = -v.y * 0.3
				v.x *= 0.6
				v.z *= 0.6
				st.spin = float(st.spin) * 0.6
		st.vel = v
	# Old stones sink away so they never pile up.
	for i in range(_stones.size() - 1, -1, -1):
		var st: Dictionary = _stones[i]
		if float(st.age) > 25.0:
			(st.node as Node3D).position.y -= dt * 0.3
			if float(st.age) > 29.0:
				(st.node as Node3D).queue_free()
				_stones.remove_at(i)


## Scrapes left on walls by hard hits. A fixed ring of scuffs: the oldest is reused.
var _scuffs: Array = []
var _scuff_tex: Texture2D
const MAX_SCUFFS := 70


func add_scuff(at: Vector2, toward_road: Vector2, strength: float, paint: Color, ground_y: float, span := .8) -> void:
	if _scuff_tex == null:
		var img := Image.create(96,32,false,Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 408
		for row in 32:
			var stripe := rng.randf_range(.18,1.) if row not in [9,14,20] else 0.
			for x in 96:
				var distance := Vector2(x/48.-1.,row/16.-1.).length()
				var opacity := (1.-smoothstep(.5,1.,distance))*stripe*rng.randf_range(.6,1.)
				img.set_pixel(x,row,Color(1,1,1,opacity))
		img.generate_mipmaps()
		_scuff_tex = ImageTexture.create_from_image(img)
	var node: MeshInstance3D
	if _scuffs.size() < MAX_SCUFFS:
		node = MeshInstance3D.new()
		node.mesh = QuadMesh.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_scuffs.append(node)
	else:
		node = _scuffs.pop_front()
		_scuffs.append(node)
	var len_m := clampf(span + strength * 0.09, 0.8, 2.4)
	(node.mesh as QuadMesh).size = Vector2(len_m, clampf(0.08 + strength * 0.025, 0.10, 0.38))
	var m := node.material_override as StandardMaterial3D
	if m == null:
		m = StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _scuff_tex
	m.albedo_color = Color("#1c1612").lerp(paint, clampf(.23 + strength*.045,.23,.68))
	m.albedo_color.a = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	node.material_override = m
	node.visible = true
	# Lay it on the wall face: facing the road, along the wall, about the height of a bumper.
	var n3 := Vector3(toward_road.x, 0.0, toward_road.y).normalized()
	var along := Vector3(-n3.z, 0.0, n3.x)
	node.global_transform = Transform3D(Basis(along, Vector3.UP, n3), Vector3(at.x, ground_y + 0.40, at.y) + n3 * 0.02)


## A visible bolt in the sky ahead, somewhere in the camera's view, with the flash.
func _spawn_bolt(fixed_yaw := 99.0) -> LightningBolt:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.35:
		# Looking nearly straight down (the high camera): "ahead" on the ground is the top of the picture. Without this the
		# direction collapsed to nothing and the bolt landed right on the car.
		fwd = cam.global_basis.y
		fwd.y = 0.0
	fwd = fwd.normalized()
	var yaw := randf_range(-0.55, 0.55) if fixed_yaw > 90.0 else fixed_yaw
	var dir := fwd.rotated(Vector3.UP, yaw)
	# Always a long way off: a strike near the road is vanishingly unlikely and looks wrong, so the foot of the bolt sits
	# 260 to 430 m away, on the real ground there (not at the camera's height, which could float or sink on hills).
	var dist := randf_range(260.0, 430.0)
	var ground_p := cam.global_position + dir * dist
	ground_p.y = track.terrain.height(Vector2(ground_p.x, ground_p.z)) if track != null and track.terrain != null else cam.global_position.y - 4.0
	var top := ground_p + Vector3(randf_range(-40.0, 40.0), randf_range(180.0, 240.0), randf_range(-40.0, 40.0))
	return LightningBolt.strike(self, cam.global_position, top, ground_p, randi())


## Rain on puddles: expanding rings on the nearest few.
func _update_ripples(focus: Vector3) -> void:
	if kind() != "rain" or Settings.fx_level() < 1 or _puddle_pts.is_empty():
		return
	if _ripples.is_empty():
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		rm.albedo_color = Color(1, 1, 1, 0.5)
		rm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		for i in 14:
			var ring := MeshInstance3D.new()
			var rmesh := TorusMesh.new()
			rmesh.inner_radius = 0.9
			rmesh.outer_radius = 1.0
			rmesh.rings = 14
			rmesh.ring_segments = 3
			ring.mesh = rmesh
			ring.material_override = rm.duplicate()
			ring.scale = Vector3(0.01, 0.01, 0.01)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ring)
			_ripples.append({"node": ring, "t": randf() * 1.4, "puddle": null})
	for r: Dictionary in _ripples:
		r.t = float(r.t) + get_process_delta_time()
		if float(r.t) > 1.4 or r.puddle == null:
			r.t = randf() * 0.2
			var pick: MeshInstance3D = _puddle_pts[randi() % _puddle_pts.size()]
			if pick.global_position.distance_to(focus) < 45.0:
				r.puddle = pick
				var ring: MeshInstance3D = r.node
				ring.global_position = pick.global_position + Vector3(randf_range(-0.5, 0.5), 0.03, randf_range(-0.5, 0.5)) * pick.scale.x
			else:
				r.puddle = null
		if r.puddle != null:
			var ring2: MeshInstance3D = r.node
			var k := float(r.t) / 1.4
			var rad := lerpf(0.08, 0.55, k) * (r.puddle as MeshInstance3D).scale.x
			ring2.scale = Vector3(rad, 1.0, rad)
			(ring2.material_override as StandardMaterial3D).albedo_color.a = (1.0 - k) * 0.55
		else:
			(r.node as MeshInstance3D).scale = Vector3(0.001, 0.001, 0.001)


func cheer_crowd() -> void:
	_crowd_boost = 2.2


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


func update(dt: float, focus: Vector3, radius: float, player_s: float, cam: Camera3D, car_y := NAN) -> void:
	_time += dt
	_stones_step(dt)
	_update_turn(dt)
	for bc: Node3D in _beacons:
		bc.rotation.y += dt * 0.7
	if _sky_mat:
		_sky_mat.set_shader_parameter("t", _time)
	if helicopter:
		helicopter.update(dt, player_s)
	_crowd_boost = maxf(0.0, _crowd_boost - dt)
	_update_storm(dt)
	if _sky_mat:
		var bow := 0.0
		if kind() == "rain" and tod == 0 and Settings.fx_level() >= 1:
			bow = clampf((_time - 40.0) / 30.0, 0.0, 1.0)
		_sky_mat.set_shader_parameter("rainbow", maxf(bow, rainbow_force))
	_update_ripples(focus)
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


func _long_bridge(b: PaperKit.Builder, br: Dictionary, hw: float) -> void:
	var paint := Color("#586e70") if br.kind == "truss" else Color("#835f4f")
	for side: float in [-1, 1]:
		for bay in 8:
			var ends: Array[Vector3] = []
			for k in [bay, bay + 1]:
				var s := float(br.s) + lerpf(-float(br.half), float(br.half), k / 8.0)
				var i := track.index_at(s)
				var xy := track.pts[i] + track.nrm[i] * hw * side
				ends.append(Vector3(xy.x, track.road_h_i(i), xy.y))
			var a := ends[0]
			var z := ends[1]
			var rise := Vector3.UP * (3.4 if br.kind == "truss" else 1.0)
			if br.kind == "truss" and PropLib.mesh("truss_bay_0") != null:
				# Blender-built riveted panel (chords, post, diagonal, gussets), stretched to this bay's length.
				var dir := a.direction_to(z)
				var basis := Basis.looking_at(dir, Vector3.UP) * Basis.from_scale(Vector3(1, 1, a.distance_to(z) / 5.5))
				var bay_mi := PropLib.place(self, "truss_bay_%d" % (bay % 2), Transform3D(basis, a), fade_paper_mat() if br.get("stacked", false) else paper_mat)
				if bay_mi != null and br.get("stacked", false):
					_stacked_extras.append(bay_mi)
				if bay in [1, 7]:
					var bearing := Transform3D(Basis(Vector3.UP, atan2(z.x - a.x, z.z - a.z)), a)
					b.box(Vector3(0, -.84, 0), Vector3(.94, .18, 1.18), bearing, Color("#454449"))
					b.box(Vector3(0, -.98, 0), Vector3(1.22, .13, 1.42), bearing, STONE_DARK)
				if bay == 7:
					_structural_member(b, z, z + rise, 0.15, 0.16, Color("#a4412f"))
				if bay in [1, 7]:
					var footing_t := track.terrain.height(Vector2(a.x, a.z)) - 1.6
					_structural_member(b, Vector3(a.x, minf(footing_t, a.y - 1.0), a.z), a, 1.45, 1.6, STONE_DARK)
				continue
			_structural_member(b, a - Vector3.UP*0.42, z - Vector3.UP*0.42, 0.38, 0.85, paint)
			_structural_member(b, a + rise, z + rise, 0.16, 0.19, paint)
			_structural_member(b, a, a + rise, 0.15, 0.16, paint)
			if br.kind == "truss":
				_structural_member(b, a + rise if bay % 2 else a, z if bay % 2 else z + rise, 0.14, 0.16, paint)
			var joint := Transform3D(Basis(Vector3.UP,atan2(z.x-a.x,z.z-a.z)),a)
			for height: float in [0.,rise.y]:
				b.box(Vector3(0,height,0),Vector3(.21,.32,.44),joint,paint.darkened(.14))
				for bolt: float in [-.14,.14]:
					b.box(Vector3(0,height,bolt),Vector3(.238,.041,.041),joint,Color("#a49d8e"))
			if bay in [1,7]:
				b.box(Vector3(0,-.84,0),Vector3(.94,.18,1.18),joint,Color("#454449"))
				b.box(Vector3(0,-.98,0),Vector3(1.22,.13,1.42),joint,STONE_DARK)
			if bay == 7:
				_structural_member(b, z, z + rise, 0.15, 0.16, paint)
			if bay in [1, 7]:
				var footing := track.terrain.height(Vector2(a.x,a.z)) - 1.6
				_structural_member(b, Vector3(a.x, minf(footing, a.y-1.0), a.z), a, 1.45, 1.6, STONE_DARK)


func _structural_member(b: PaperKit.Builder, a: Vector3, z: Vector3, w: float, h: float, ink: Color) -> void:
	var dir := a.direction_to(z)
	var up := Vector3.BACK if absf(dir.y) > 0.98 else Vector3.UP
	b.box(Vector3.ZERO, Vector3(w,h,a.distance_to(z)), Transform3D(Basis.looking_at(dir,up), (a+z)*0.5), ink)


func _overhead_crossing() -> void:
	var ski: bool = def.loc_id == "alpine"
	var choice := -1
	var score := -INF
	var start_fraction := 0.38 if ski else 0.26
	var end_fraction := 0.64 if ski else 0.75
	for i in range(track.index_at(track.finish_s * start_fraction), track.index_at(track.finish_s * end_fraction), 5):
		var s := track.dist[i]
		if not track.bridge_at(s, 35).is_empty() or absf(track.heights[i]) > 0.05 or track.overlaps_water(track.pts[i], 18):
			continue
		var slope := absf(track.terrain.height(track.pts[i]+track.nrm[i]*19)-track.terrain.height(track.pts[i]-track.nrm[i]*19))
		var rank := slope - 50.0*track.curv_abs[i]
		if rank > score:
			choice = i
			score = rank
	if choice < 0:
		return
	var center := track.pts[choice]
	var origin := Vector3(center.x,track.road_h_i(choice),center.y)
	var t := track.tang[choice]
	var span := Vector3(-t.y,0,t.x)
	var along := Vector3(t.x,0,t.y)
	var b := PaperKit.Builder.new(choice)
	var steel := Color("#576566")
	var half := 19.0 if ski else 12.0
	var deck := 10.0 if ski else 6.3
	if ski:
		scenery.tower_approach = track.point_at(track.dist[choice]-48.0)
		scenery.tower_position = center + track.nrm[choice] * half
	for side: float in [-1,1]:
		var post := span * half * side
		var floor_y := track.terrain.height(center+Vector2(post.x,post.z)) - origin.y
		if not ski:
			var toe := post + span*side*11.0
			var toe_y := track.terrain.height(center+Vector2(toe.x,toe.z))-origin.y
			var lip := post + Vector3.UP*(deck-0.2)
			toe.y = toe_y
			b.slab(lip-along*2.25,lip+along*2.25,toe+along*2.25,toe-along*2.25,0.35,STONE_DARK)
			for edge: float in [-1,1]:
				b.slab(lip+along*edge*2.25,toe+along*edge*2.25,toe+along*edge*3.4-Vector3.UP,post+along*edge*3.4+Vector3.UP*(floor_y-1),0.15,STONE_DARK)
		for rail: float in [-1,1]:
			var base := post + along * rail * 1.6
			var xy := center + Vector2(base.x,base.z)
			scenery.fixed_supports.append(Vector3(xy.x,xy.y,0.46 if ski else 0.95))
			_structural_member(b,base+Vector3.UP*(minf(floor_y,deck-1)-0.4),base+Vector3.UP*deck,0.32 if ski else 1.3,0.35 if ski else 1.4,steel)
		_structural_member(b,post-along*2.1+Vector3.UP*deck,post+along*2.1+Vector3.UP*deck,0.4,0.4,steel)
	for rail: float in [-1,1]:
		var offset := along*rail*1.6
		for section in 10:
			var a := lerpf(-half,half,section/10.0)
			var z := lerpf(-half,half,(section+1)/10.0)
			var left := span*a+offset+Vector3.UP*(deck - (1.1*(1.0-pow(a/half,2)) if ski else 0.0))
			var right := span*z+offset+Vector3.UP*(deck - (1.1*(1.0-pow(z/half,2)) if ski else 0.0))
			_structural_member(b,left,right,0.064 if ski else 0.32,0.064 if ski else 0.65,steel)
			if ski and section % 4 == (1 if rail<0 else 3):
				_structural_member(b,left,left-Vector3.UP*1.65,0.09,0.09,steel)
				_structural_member(b,left-Vector3.UP*1.65-along*0.75,left-Vector3.UP*1.65+along*0.75,0.62,0.15,Color("#b95443"))
				_structural_member(b,left-Vector3.UP*1.43-along*0.75-span*0.26,left-Vector3.UP*1.43+along*0.75-span*0.26,0.12,0.45,steel)
			elif not ski:
				for sleeper in 3:
					var at := left.lerp(right,sleeper/3.0)
					_structural_member(b,at-along*rail*1.6,at+along*rail*0.4,0.28,0.16,Color("#916e53"))
	var uphill := 1.0 if track.terrain.height(center+Vector2(span.x,span.z)*half) > track.terrain.height(center-Vector2(span.x,span.z)*half) else -1.0
	var at := span*half*uphill+along*4.6
	var xy := center+Vector2(at.x,at.z)
	at.y = track.terrain.height(xy)-origin.y
	var frame := Transform3D(Basis(along,Vector3.UP,along.cross(Vector3.UP)),at)
	if ski:
		b.box(Vector3(0,1.18,0),Vector3(3.7,2.36,3.2),frame,Color("#a25d4d"))
		b.box(Vector3(0,2.47,0),Vector3(4.1,0.27,3.7),frame,PaperKit.CREAM)
		b.box(Vector3(0,1.48,-uphill*1.62),Vector3(1.32,0.92,0.09),frame,Color("#cbd6b7"))
		for k in 3:
			b.box(Vector3((k-1)*0.27,1.47+(k%2)*0.15,-uphill*1.68),Vector3(0.21,0.09,0.035),frame,Color("#4d807c"))
		for rail: float in [-1,1]:
			var pulley := span*uphill*half+along*rail*1.6+Vector3.UP*(deck-0.04)
			b.card(PaperKit.circle(0.43,0,0,12),Transform3D(frame.basis.rotated(Vector3.UP,PI/2),pulley),Color("#484f51"),{"thick":0.18})
		for k in 3:
			var q := at+along*(2.6+k*1.2)-span*uphill*1.0
			q.y = track.terrain.height(center+Vector2(q.x,q.z))-origin.y
			_structural_member(b,q,q+Vector3.UP*1.0,0.09,0.09,steel)
			if k < 2:
				var next := q+along*1.2
				next.y = track.terrain.height(center+Vector2(next.x,next.z))-origin.y
				_structural_member(b,q+Vector3.UP*0.82,next+Vector3.UP*0.82,0.055,0.055,Color("#aa6144"))
	else:
		# The disused platform and ballast follow the railway off the deck.
		for k in 12:
			var off := half+0.65+k*1.2
			var p := span*uphill*off
			var rail_xy := center+Vector2(p.x,p.z)
			var ground := track.terrain.height(rail_xy)-origin.y
			if ground > deck+0.4 and track.clearance(rail_xy)>track.width*0.5+5.5:
				var cut := minf(ground,deck+0.4)
				track.terrain.flatten_disc(rail_xy,2.15,origin.y+cut,2.5)
				ground = cut
			p.y = lerpf(deck,ground+0.18,smoothstep(half,half+11.0,off))
			var bed := Transform3D(frame.basis,p)
			b.box(Vector3.ZERO,Vector3(3.6,0.32,1.26),bed,STONE_DARK)
			b.box(Vector3(0,0.20,0),Vector3(2.4,0.13,0.24),bed,Color("#76604d"))
			for rail: float in [-0.78,0.78]:
				b.box(Vector3(rail,0.30,0),Vector3(0.09,0.13,1.28),bed,steel)
			if k < 7:
				b.box(Vector3(2.45,0.52,0),Vector3(1.8,0.9,1.25),bed,Color("#948678"))
				var landing := center+Vector2(p.x+along.x*2.45,p.z+along.z*2.45)
				scenery.fixed_supports.append(Vector3(landing.x,landing.y,0.97))
	if ski:
		scenery.fixed_supports.append(Vector3(xy.x,xy.y,2.1))
	var mi := MeshInstance3D.new()
	mi.name = "Chairlift" if ski else "RailOverpass"
	mi.mesh = b.mesh()
	mi.position = origin
	mi.material_override = paper_mat
	add_child(mi)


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


func _marshal_post(s: float, role: String) -> void:
	var i := track.index_at(s)
	var preferred := -1.0 if role == "finish" else 1.0
	var side := preferred
	var xy := Vector2.ZERO
	var supported := false
	var stations := PackedFloat32Array([0.0])
	for distance in range(4, 49, 4):
		stations.append(-distance)
		stations.append(distance)
	for offset in stations:
		i = track.index_at(clampf(s + offset, 0.0, track.dist[-1]))
		for setback: float in [4.2, 2.8, 6.5, 9.0, 12.0]:
			for bank: float in [preferred, -preferred]:
				xy = track.pts[i] + track.nrm[i] * bank * (track.width * 0.5 + setback)
				if track.terrain.supports_prop(xy, 2.0) and not track.overlaps_water(xy, 2.0):
					side = bank
					supported = true
					break
			if supported:
				break
		if supported:
			break
	if not supported:
		return
	var b := PaperKit.Builder.new(i)
	var frame := Transform3D.IDENTITY
	var cover := Vector3(side*1.0,0.48,0)
	var steel := Color("#505c61")
	b.box(cover,Vector3(0.4,0.96,3.1),frame,Color("#a99c83"))
	var tripod := Vector3(side*0.42,1.28,-0.8)
	for k in 3:
		var dir := Vector2.from_angle(k*TAU/3)
		_structural_member(b,tripod,Vector3(tripod.x+dir.x*0.4,0,tripod.z+dir.y*0.4),0.055,0.055,steel)
	b.box(tripod+Vector3.UP*0.12,Vector3(0.31,0.27,0.33),frame,steel)
	for coil in 3:
		var xf := Transform3D(Basis(Vector3.RIGHT,-PI/2),Vector3(0.84,0.06+coil*0.06,-1.1))
		b.card(PaperKit.circle(0.27,0,0,12),xf,steel,{"thick":0.035})
		b.card(PaperKit.circle(0.17,0,0,12),xf.translated_local(Vector3.BACK*0.025),STONE_DARK,{"thick":0.015})
	for k in 3:
		b.box(Vector3(0.85,0.37,0.55+k*0.14),Vector3(0.68,0.09,0.12),frame,PaperKit.CREAM if k%2 else Color("#bf6b49"))
	var person := Vector3(0,0,0.32)
	var skin: Color = Pieces.SKIN[i % Pieces.SKIN.size()]
	var fig := PropLib.tint_map("marshal_" + ("start" if role == "start" else ("finish" if role == "finish" else "stand")), {Color("#ff8000"): skin})
	if fig != null:
		b.add_mesh(fig, Transform3D(Basis(), person))
	else:
		for leg: float in [-0.12,0.12]:
			b.box(person+Vector3(leg,0.39,0),Vector3(0.15,0.76,0.21),frame,steel)
		b.box(person+Vector3.UP*1.06,Vector3(0.49,0.64,0.28),frame,Color("#d58344"))
		b.box(person+Vector3.UP*1.03,Vector3(0.51,0.08,0.29),frame,PaperKit.CREAM)
		b.box(person+Vector3.UP*1.54,Vector3(0.27,0.32,0.24),frame,Color("#ae8369"))
		b.box(person+Vector3.UP*1.71,Vector3(0.31,0.10,0.31),frame,steel)
		var hand := person+Vector3(-0.39,1.6 if role=="start" else 1.08,0.21)
		_structural_member(b,person+Vector3(-0.22,1.30,0),hand,0.14,0.14,Color("#b47244"))
		_structural_member(b,person+Vector3(0.22,1.30,0),person+Vector3(0.16,1.04,0.23),0.13,0.13,Color("#b47244"))
		if role == "start":
			b.box(hand+Vector3.UP*0.2,Vector3(0.038,0.48,0.038),frame,steel)
			b.box(hand+Vector3(0.13,0.4,0),Vector3(0.26,0.21,0.035),frame,Color("#72935a"))
		elif role == "finish":
			b.box(hand,Vector3(0.32,0.08,0.38),frame,PaperKit.CREAM)
		else:
			b.box(hand,Vector3(0.09,0.23,0.1),frame,steel)
	var mi := MeshInstance3D.new()
	mi.name = "Marshal_"+role
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.position = Vector3(xy.x,track.terrain.height(xy),xy.y)
	mi.rotation.y = track.heading_at(i)
	mi.visibility_range_end = 135
	add_child(mi)
	_hinge(mi, xy, track.nrm[i] * side, 0.35)
	scenery.fixed_supports.append(Vector3(xy.x,xy.y,1.55))


func _avalanche_gallery() -> void:
	var best := -INF
	var chosen := 0
	var side := 1.0
	for i in range(track.index_at(track.finish_s*0.12),track.index_at(track.finish_s*0.25),4):
		if not track.bridge_at(track.dist[i],24).is_empty() or absf(track.heights[i]) > 0.05:
			continue
		var offset := track.nrm[i]*12
		var slope := track.terrain.height(track.pts[i]+offset)-track.terrain.height(track.pts[i]-offset)
		var score := absf(slope)-100*track.curv_abs[i]
		if score > best:
			best = score
			chosen = i
			side = signf(slope) if slope else 1.0
	if not chosen:
		return
	var b := PaperKit.Builder.new(chosen)
	var origin := track.pts[chosen]
	var prev: Array[Vector3] = []
	for bay in 7:
		var i := chosen+(bay-3)*2
		var p := track.pts[i]-origin
		var ends: Array[Vector3] = []
		for flank: float in [-1,1]:
			var offset := track.nrm[i]*flank*side*(track.width*0.5+1.7)
			var xy := track.pts[i]+offset
			var top := Vector3(p.x+offset.x,track.road_h_i(i)+5.6+flank*0.20,p.y+offset.y)
			var base := Vector3(top.x,minf(track.terrain.height(xy)-0.45,top.y-1),top.z)
			_structural_member(b,base,top,0.55,0.55,STONE_DARK)
			scenery.fixed_supports.append(Vector3(xy.x,xy.y,0.43))
			ends.append(top)
		if bay:
			b.slab(prev[0],prev[1],ends[1],ends[0],0.32,PaperKit.CREAM)
			b.slab(prev[1],ends[1],ends[1]-Vector3.UP*5.9,prev[1]-Vector3.UP*5.9,0.32,STONE_DARK)
			var mid := (prev[1]+ends[1])*0.5
			scenery.fixed_supports.append(Vector3(origin.x+mid.x,origin.y+mid.z,1.88))
		prev = ends
	var mi := MeshInstance3D.new()
	mi.name = "AvalancheGallery"
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	mi.position = Vector3(origin.x,0,origin.y)
	mi.visibility_range_end = 220
	add_child(mi)

## Keep the bore open to the driving and photo cameras when viewed from above.
## 0..1: how much the road is covered at this station (tunnel, covered bridge, sponsor arch), for the camera's eye adaptation.
func cover_at(station: float) -> float:
	var c := 0.0
	if track.tunnel_at(station, 0.0):
		c = 1.0
	for br in track.bridges:
		if str(br.get("kind", "")) == "covered" and absf(station - float(br.s)) <= float(br.get("half", 8.0)):
			c = 1.0
	for a in arch_stations:
		var d := absf(station - float(a))
		if d < 5.0:
			c = maxf(c, 0.4 * (1.0 - d / 5.0))
	return c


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
		_fade_sync_t -= 0.016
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


func _make_switchback_tunnel() -> void:
	for extent in track.tunnels:
		_make_tunnel_span(extent)


## All authored and procedural tunnels share this lining, including reverse stages.
## Their road-conforming shell, roof cutaway and lighting stay in the stage builder.
var _tunnel_finish: ShaderMaterial

func _tunnel_lining_material() -> ShaderMaterial:
	if _tunnel_finish == null:
		_tunnel_finish = paper_mat.duplicate() as ShaderMaterial
		_tunnel_finish.set_shader_parameter("craft_finish", preload("res://assets/textures/subcraft_tunnel_lining.png"))
	for uniform in paper_mat.shader.get_shader_uniform_list():
		var name: String = uniform.name
		if not name.begins_with("craft_finish"):
			_tunnel_finish.set_shader_parameter(name, paper_mat.get_shader_parameter(name))
	_tunnel_finish.set_shader_parameter("craft_finish_world", true)
	_tunnel_finish.set_shader_parameter("craft_finish_scale", .48)
	_tunnel_finish.set_shader_parameter("craft_finish_strength", .74 if Settings.fx_level() >= 1 else 0.0)
	return _tunnel_finish


func _make_tunnel_span(extent: Dictionary) -> void:
	var walls := PaperKit.Builder.new(int(extent.s0))
	var roof := PaperKit.Builder.new(int(extent.s0) + 31)
	var cap := PaperKit.Builder.new(int(extent.s0) + 61)
	var entry_ink := Color("#ad865e") if def.loc_id == "canyon" else Color("#9a9da2")
	var wall_ink := entry_ink.darkened(0.24)
	var cap_ink: Color = def.pal.ground2
	var mouth := track.width * 0.5 + 0.9
	var past := PackedVector3Array()
	var first := track.index_at(extent.s0)
	var last := track.index_at(extent.s1)
	for i in range(first, last + 1):
		var p := track.pts[i]
		var lateral := track.nrm[i]
		var y := track.road_h_i(i) + ROAD_Y
		var ring := PackedVector3Array()
		# A straight lower wall and angled shoulders leave 4.6 m over the lanes.
		for point: Vector2 in [Vector2(-mouth, -0.3), Vector2(-mouth, 3.4),
				Vector2(-mouth + 1.35, 4.6), Vector2(mouth - 1.35, 4.6), Vector2(mouth, 3.4), Vector2(mouth, -0.3)]:
			var xy := p + lateral * point.x
			ring.append(Vector3(xy.x, y + point.y, xy.y))
		if not past.is_empty():
			for j in range(5):
				var builder := walls if j in [0, 4] else roof
				builder.slab(past[j], past[j+1], ring[j+1], ring[j], 0.28, wall_ink.lightened((i % 4) * 0.016))
			for side: float in [-1, 1]:
				var back := p + lateral * side * (mouth + 5.2)
				var last_back := track.pts[i-1] + track.nrm[i-1] * side * (mouth + 5.2)
				var slope := Vector3(back.x, track.terrain.height(back) + 0.06, back.y)
				var last_slope := Vector3(last_back.x, track.terrain.height(last_back) + 0.06, last_back.y)
				var j := 1 if side < 0.0 else 4
				cap.slab(past[j] + Vector3.UP * 0.16, last_slope, slope, ring[j] + Vector3.UP * 0.16, 0.17, cap_ink)
		if i == first or i == last:
			for j in 5:
				_structural_member(walls, ring[j], ring[j+1], 0.56, 0.56, entry_ink.lightened(0.16))
			for side: float in [-1, 1]:
				var xy := p + lateral * side * (mouth + 0.48)
				var face := Transform3D(Basis(Vector3.UP, track.heading_at(i)), Vector3(xy.x, y, xy.y))
				for band in 6:
					walls.box(Vector3(0, 0.30 + band * 0.22, 0), Vector3(0.27, 0.225, 0.74), face,
						PaperKit.CREAM if band % 2 else Color("#aa6245"))
		if (i - first) % 5 == 2:
			for side: float in [-1, 1]:
				var xy := p + lateral * side * (mouth - 0.20)
				var lamp := Vector3(xy.x, y + 2.9, xy.y)
				var lens := MeshInstance3D.new()
				var lens_mesh := BoxMesh.new()
				lens_mesh.size = Vector3(0.35,0.14,0.42)
				lens.mesh = lens_mesh
				var glow := StandardMaterial3D.new()
				glow.albedo_color = Color("#ffe6b6")
				glow.emission_enabled = true
				glow.emission = Color("#ffe0a0")
				glow.emission_energy_multiplier = 1.2
				lens.material_override = glow
				lens.position = lamp
				add_child(lens)
			var light := OmniLight3D.new()
			light.name = "TunnelLamp"
			light.position = Vector3(p.x, y + 3.5, p.y)
			light.light_color = Color("#ffe4b6")
			light.light_energy = 0.85
			light.omni_range = 12.0
			light.omni_attenuation = 1.3
			configure_local_light(light)
			add_child(light)
		if (i - first) % 12 == 6:
			for side: float in [-1, 1]:
				var xy := p + lateral * side * (mouth - 0.3)
				var centre := Vector3(xy.x, y + 1.85, xy.y)
				var toward := -lateral * side
				_sponsor_board(walls, centre, toward, Pieces.SPONSORS[(i / 12) % Pieces.SPONSORS.size()], 1.6)
				_tunnel_sponsor_lamp(walls, centre, toward)
		past = ring
	var lining := MeshInstance3D.new()
	lining.name = "TunnelPortalsAndWalls"
	lining.mesh = walls.mesh()
	lining.material_override = _tunnel_lining_material()
	add_child(lining)
	var cover := MeshInstance3D.new()
	cover.name = "TunnelRoof"
	cover.mesh = roof.mesh()
	cover.material_override = _tunnel_lining_material()
	add_child(cover)
	var shoulders := MeshInstance3D.new()
	shoulders.mesh = cap.mesh()
	shoulders.material_override = paper_mat
	cover.add_child(shoulders)
	_tunnel_roofs.append(cover)
	_tunnel_fades.append([_fade_entry(cover, 0.0, [_tunnel_lining_material()], true, true), _fade_entry(shoulders, 0.0, [paper_mat], true, true)])


## A short, warm wall wash makes the sponsor print readable at night.
func _tunnel_sponsor_lamp(b: PaperKit.Builder, centre: Vector3, toward: Vector2) -> void:
	var normal := Vector3(toward.x, 0.0, toward.y).normalized()
	var origin := centre + normal * 0.73 + Vector3.UP * 1.22
	var fixture := Transform3D(Basis.looking_at(-normal, Vector3.UP), origin)
	b.box(Vector3.ZERO, Vector3(0.48, 0.12, 0.25), fixture, Color("#373b41"))
	b.box(Vector3.DOWN * 0.067, Vector3(0.40, 0.028, 0.18), fixture, Color("#ffe6bc"), Color(-1, 0, 0), true)
	var lamp := SpotLight3D.new()
	lamp.name = "TunnelSponsorLamp"
	lamp.transform = Transform3D(Basis.looking_at(origin.direction_to(centre), Vector3.UP), origin - Vector3.UP * 0.09)
	lamp.light_color = Color("#ffe7bd")
	lamp.light_energy = 0.72
	lamp.spot_range = 3.8
	lamp.spot_angle = 58.0
	lamp.spot_attenuation = 1.4
	lamp.shadow_enabled = false
	fade_far_light(lamp, 40.0, 12.0)
	add_child(lamp)


## Route-based rock forms reinforce the three printed terrain sections.
func _make_gorge_outcrops() -> void:
	if def.loc_id != "gorge":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.seed) + 83
	for chapter in 3:
		for cluster in 3:
			var fraction := (float(chapter) + 0.30 + 0.22 * cluster) / 3.0
			var i := track.index_at(track.finish_s * fraction)
			var b := PaperKit.Builder.new(i)
			var base := track.pts[i]
			for sign_v: float in [1.0, -1.0]:
				for slab in 8:
					var at := base + track.nrm[i] * sign_v * rng.randf_range(11.0, 24.0) + track.tang[i] * rng.randf_range(-14, 14)
					if track.clearance(at) < 9.5 or track.overlaps_water(at, 2.8):
						continue
					var y := track.terrain.height(at)
					var width := rng.randf_range(1.1, 2.8)
					var height := rng.randf_range(1.5, 3.4) if chapter == 1 else rng.randf_range(0.35, 1.65)
					if height > 1.1:
						scenery.fixed_supports.append(Vector3(at.x, at.y, width * 0.54))
					var ink := [Color("#ae8968"), Color("#55515f"), Color("#d5c4aa")][chapter] as Color
					var lean := rng.randf_range(-0.30, 0.30)
					var tilt := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.FORWARD, lean)
					var origin := Vector3(at.x-base.x, y + height*0.29, at.y-base.y)
					b.box(Vector3.ZERO, Vector3(width, height, 0.65 if chapter == 1 else width * 0.62), Transform3D(tilt, origin), ink.lightened(rng.randf_range(-0.12, 0.08)))
					if chapter == 2:
						b.box(Vector3.UP * height * 0.29, Vector3(width * 0.95, 0.12, width * 0.66), Transform3D(tilt, origin), Color("#efe0c7"))
			var outcrop := MeshInstance3D.new()
			outcrop.mesh = b.mesh()
			outcrop.material_override = paper_mat
			outcrop.position = Vector3(base.x, 0, base.y)
			outcrop.visibility_range_end = 190.0
			add_child(outcrop)


func _make_circuit_stands() -> void:
	if def.get("rx", {}).get("stadium", false):
		return
	var b := PaperKit.Builder.new(47)
	for station: float in [16.0, 47.0]:
		var i := track.index_at(station)
		# Stands go on the left verge, unless the Joker lane runs along that side there (reversed circuits): then on the right.
		var sd := -1.0
		if not track.joker.is_empty() and float(track.joker.side) < 0.0 and station > float(track.joker.s0) - 40.0 and station < float(track.joker.s1) + 40.0:
			sd = 1.0
		var p := track.pts[i] + track.nrm[i] * sd * (track.width * 0.5 + 8.0)
		var xf := Transform3D(Basis(Vector3.UP, track.heading_at(i) + sd * PI * 0.5),
			Vector3(p.x, track.terrain.height(p) - 0.35, p.y))
		var stand_basis := (xf.basis * Basis(Vector3.UP, PI)) * Basis.from_scale(Vector3.ONE * 0.96)
		var stand_xf := Transform3D(stand_basis, xf * Vector3(0.0, 0.0, 2.25))
		if PropLib.place(self, "grandstand", stand_xf, paper_mat) != null:
			continue
		var frame := Color("#736456")
		b.box(Vector3(0, 0.45, 0), Vector3(24.0, 1.8, 6.8), xf, frame)
		for tier in 5:
			var h := 1.42 + tier * 0.45
			b.box(Vector3(0, h - 0.6, 2.35 - tier * 1.08), Vector3(23.5, 1.2, 1.15), xf, Color("#b49d7e"))
			for seat in 31:
				if absi(seat-15)<=1 or (tier * 13 + seat * 7) % 9 < 3:
					continue
				var col: Color = [Color("#c8553d"), Color("#2f8a8a"), Color("#e8b04a"), Color("#526d9d")][(tier + seat) % 4]
				var at := Vector3((seat - 15) * 0.71, h + 0.32, 2.35 - tier * 1.08)
				b.box(at, Vector3(0.28, 0.54, 0.26), xf, col)
				b.box(at + Vector3.UP * 0.35, Vector3(0.18, 0.18, 0.19), xf, Color("#d7ab82"))
			b.box(Vector3(0,h+.025,2.78-tier*1.08),Vector3(1.58,.05,.10),xf,Color("#d5a752"))
		for flank: float in [-1,1]:
			for post in 5:
				var foot := Vector3(flank*.93,1.42+post*.45,2.35-post*1.08)
				b.box(foot+Vector3.UP*.48,Vector3(.064,.96,.064),xf,frame)
			_structural_member(b,xf*Vector3(flank*.93,2.38,2.35),xf*Vector3(flank*.93,4.18,-1.97),.064,.064,frame)
		for x: float in [-11.5, 0.0, 11.5]:
			b.box(Vector3(x, 2.65, -2.8), Vector3(0.21, 6.0, 0.24), xf, frame)
		b.box(Vector3(0, 5.64, -0.38), Vector3(24.8, 0.20, 6.3), xf, Color("#a64b37"))
		b.box(Vector3(0, 5.43, 2.7), Vector3(24.8, 0.35, 0.19), xf, Color("#e6c68e"))
	var fallback := b.mesh()
	if fallback.get_surface_count() == 0:
		return
	var stand := MeshInstance3D.new()
	stand.mesh = fallback
	stand.material_override = paper_mat
	add_child(stand)
	_crowd.append([stand, 1.0, randf() * TAU, true])


## A pier or cross beam must never pass through another stretch of road: where a raised road crosses over a lower one
## (a corkscrew's turns, the lap's exit over its entry) the deck is left to span the gap.
func _pier_blocked(s: float, left: Vector2, right: Vector2, deck_c: float) -> bool:
	var n := track.pts.size()
	for j in range(0, n, 2):
		if absf(track.dist[j] - s) < 40.0:
			continue   # the same road
		var reach := track.road_half_width(track.dist[j]) + 1.8
		var hj := track.road_h_i(j)
		if hj > deck_c - 0.8 or hj < track.terrain.height(track.pts[j]) - 1.0:
			continue
		for q: Vector2 in [left, right, (left + right) * 0.5]:
			if track.pts[j].distance_to(q) < reach:
				return true
	return false


## Rallycross: concrete piers and a cross beam under any stretch of road that stands clear of the ground,
## so no deck or ramp appears to float.
func _rx_supports() -> void:
	var b := PaperKit.Builder.new(4242)
	var concrete := Color("#a9a49a")
	var count := 0
	var s := 8.0
	while s < track.length - 8.0:
		if not track.on_stacked_span(s, 2.0):
			var i := track.index_at(s)
			var hw := track.road_half_width(s)
			var deck_c := track.road_h_i(i)
			var floor_c := track.terrain.height(track.pts[i])
			if deck_c - floor_c > 1.8:
				var left := track.pts[i] - track.nrm[i] * (hw - 1.4)
				var right := track.pts[i] + track.nrm[i] * (hw - 1.4)
				if _pier_blocked(s, left, right, deck_c):
					s += 12.0
					continue
				for q: Vector2 in [left, right]:
					var lat := (q - track.pts[i]).dot(track.nrm[i])
					var top := deck_c + lat * track.bank_slope(i) - 0.5
					var bottom := minf(track.terrain.height(q), top - 0.5) - 0.3
					_structural_member(b, Vector3(q.x, bottom, q.y), Vector3(q.x, top, q.y), 1.1, 1.1, concrete)
				# The cross beam follows the road's tilt: a level beam under a banked deck pokes up through the low side.
				var tilt := track.bank_slope(i) * (hw - 1.4)
				_structural_member(b, Vector3(left.x, deck_c - tilt - 0.9, left.y), Vector3(right.x, deck_c + tilt - 0.9, right.y), 0.8, 0.8, concrete)
				count += 1
		s += 12.0
	if count == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "RxSupports"
	mi.mesh = b.mesh()
	mi.material_override = paper_mat
	add_child(mi)
