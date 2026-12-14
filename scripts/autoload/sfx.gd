extends Node

signal popped
## Game audio. Engine banks, gravel and exhaust shots come from mechanically recorded sources.
## Short effects combine recorded samples and synthesis.

const RATE := 22050
## Loudness of each tyre-on-surface loop at full speed (1.0 = the gravel loop's level).
const LAYER_LEVEL := {"wet": 0.8, "snow": 0.30, "cobble": 0.8, "tarmac": 0.65, "dirt": 0.6, "grass": 0.4, "sand": 0.45, "ice": 0.3, "bridge": 0.75}
const SKID_OGG := preload("res://audio/kenney/skid.ogg")
const IMPACT_OGG := preload("res://audio/kenney/impact.ogg")
const LAND_OGG := preload("res://audio/kenney/land.ogg")
const AMBIENCE_OGG := preload("res://audio/kenney/ambience.ogg")
const UI_CLICKS := [preload("res://audio/kenney/placement-a.ogg"), preload("res://audio/kenney/placement-b.ogg"), preload("res://audio/kenney/placement-c.ogg")]
const UI_FOCUS := preload("res://audio/kenney/rotate.ogg")
const UI_TOGGLE := preload("res://audio/kenney/toggle.ogg")

const ANTILAG_STYLES := ["quattro", "t16", "integrale", "gt4", "impreza", "evo", "wrc", "rally1", "rally2"]

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _engine_style := ""
var _engine_voice: RecordedEngine
var _skid: AudioStreamPlayer
var _gravel_scrub: AudioStreamPlayer
var _skid_mud: AudioStreamPlayer    # sliding on mud / clay / dirt
var _skid_sand: AudioStreamPlayer   # sliding on sand
var _roll: AudioStreamPlayer
var _gravel_roll: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _amb2: AudioStreamPlayer

var _cabin_filter := AudioEffectLowPassFilter.new()
var _rpm := 900.0
var _prev_thr := 0.0
var _flutter_cd := 0.0
var _turbo_style := false
var _thr := 0.0
var _load := 0.0
var _interior_mix := 0.0
var _voice_duck := 0.0
var _shift_time := 0.0
var _shift_gain := 1.0
var _in_cockpit := false
var _co_driver_speaking := false
var _antilag := false
var _last_flap := 0.0
var _roll_kind := ""
var _surf_mix := {}                  # surface layer -> share of the wheels on it (0..1), set by the race each frame
var _layers := {}                    # surface layer -> looping player
var _layer_gain := {}                # surface layer -> smoothed share
var _gravel_mix := 0.0
var _rolling_speed := 0.0
var _rolling_kind := ""
var _gravel_contact := 0.0
var _gravel_slip := 0.0
var _scrub := 0.0
var _scrub_target := 0.0
var _scrub_kind := ""
var _pebble_t := 0.0
var _pop_cd := 0.0
var _amb_env := ""
var _skid_winter := false
var _amb_kind := ""
var _amb3: AudioStreamPlayer          # stadium announcer murmur
var _cab_rain: AudioStreamPlayer      # rain on the roof, heard only from the cockpit
var _cab_wipers: AudioStreamPlayer
var _squeal: AudioStreamPlayer
var _squeal_k := 0.0
var _squeal_target := 0.0
var _cab_k := 0.0
var _thunder_t := 30.0
var _hb_prev_hand := 0.0
var _bump_cd := 0.0
var _shutter_cd := 0.0
var _was_codriver := false
var _el_pops: Array[AudioStream] = []
var _recent_load := 0.0
var _rng := RandomNumberGenerator.new()
var _synthesis_task := -1
var _srng := RandomNumberGenerator.new()   # synthesis thread only


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 77
	Settings.changed.connect(_on_setting)
	_streams["impact"] = IMPACT_OGG
	_streams["land"] = LAND_OGG
	_streams["roll_wet"] = RecordedEngine.loop_from_file("wet_roll.wav")
	for i in 3:
		_streams["pop_%d" % i] = load("res://audio/recorded/exhaust_pop_%d.wav" % i)
	# Private audition pops (audio/trial is not in the public repo; absent files simply leave this option hidden).
	for i in 5:
		var trial := "res://audio/trial/exhaust_pop_es_%d.wav" % i
		if ResourceLoader.exists(trial):
			_streams["pop_es_%d" % i] = load(trial)
	for i in 4:
		var mp := AudioStreamPlayer.new()
		mp.bus = "Master"   # exhaust pops follow only their own slider, not Effects or Engine volume
		add_child(mp)
		_master_pool.append(mp)
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_cabin_filter.cutoff_hz = 19000.0
	var engine_bus := AudioServer.get_bus_index("Engine")
	if engine_bus >= 0:
		AudioServer.add_bus_effect(engine_bus, _cabin_filter)
	_skid = _looping_player(SKID_OGG, "SFX")
	_gravel_scrub = _looping_player(RecordedEngine.loop_from_file("gravel_scrub.wav"), "SFX")
	_gravel_roll = _looping_player(RecordedEngine.loop_from_file("gravel_roll.wav"), "SFX")
	_skid_mud = _looping_player(_el_ogg("skid_mud", true), "SFX")
	_skid_sand = _looping_player(_el_ogg("skid_sand", true), "SFX")
	_roll = AudioStreamPlayer.new()
	_roll.bus = "SFX"
	add_child(_roll)
	_amb = AudioStreamPlayer.new()
	_amb.bus = "SFX"
	add_child(_amb)
	_amb2 = AudioStreamPlayer.new()
	_amb2.bus = "SFX"
	add_child(_amb2)
	get_viewport().gui_focus_changed.connect(func(_c): _ui(UI_FOCUS, -20.0))
	# Synthesis takes a moment on phones: do it off the main thread.
	_synthesis_task = WorkerThreadPool.add_task(_synth_all)


func _on_setting(key: String) -> void:
	if key == "sound_set":
		_apply_sound_set()
	if (key == "engine_set" or key == "sound_set") and _engine_voice != null and _engine_style != "":
		engine_start(_engine_style)


func _exit_tree() -> void:
	if _synthesis_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_synthesis_task)


var _pending_amb := ""
var _ready_synth := false


func _synth_all() -> void:
	var out := {}
	out["flap"] = _wav(_make_flap(), false)
	out["flutter"] = _wav(_make_flutter(), false)
	out["turbo_flutter"] = _wav(_make_turbo_flutter(), false)
	out["crunch"] = _wav(_make_crunch(), false)
	out["splash"] = _wav(_make_splash(0.4, 1.0), false)
	out["splash_big"] = _wav(_make_splash(1.1, 1.6), false)
	out["tock"] = _wav(_make_tone(620.0, 0.12, 30.0), false)
	out["go"] = _wav(_make_tone(930.0, 0.4, 8.0), false)
	var finish := _make_tone(660.0, 0.12, 19.0)
	finish.append_array(_make_tone(880.0, 0.28, 10.0))
	out["finish"] = _wav(finish, false)
	out["gear"] = _wav(_make_gear(), false)
	out["pebble"] = _wav(_make_pebble(), false)
	out["cheer"] = _wav(_make_cheer(), false)
	out["thud"] = _wav(_make_thud(), false)
	out["rain"] = _wav(_make_rain(), true)
	out["wind"] = _wav(_make_wind(), true)
	out["roll_snow"] = _wav(_make_roll_snow(), true)
	out["roll_cobble"] = _wav(_make_roll_cobble(), true)
	out["roll_tarmac"] = _wav(_make_roll_tarmac(), true)
	out["roll_dirt"] = _wav(_make_roll_dirt(), true)
	out["roll_grass"] = _wav(_make_roll_grass(), true)
	out["roll_sand"] = _wav(_make_roll_sand(), true)
	out["roll_ice"] = _wav(_make_roll_ice(), true)
	out["roll_bridge"] = _wav(_make_roll_bridge(), true)
	call_deferred("_synth_done", out)


func _synth_done(out: Dictionary) -> void:
	for k in out.keys():
		_streams[k] = out[k]
	_ready_synth = true
	_apply_sound_set()
	if _pending_amb != "":
		set_ambience(_pending_amb)


## "New" sound set: swaps in the ElevenLabs-made tyre, weather and impact sounds (audio/el/sfx); "Original" restores the old ones.
const EL_STREAMS := {"roll_tarmac": "roll_tarmac", "roll_snow": "roll_snow", "roll_dirt": "roll_dirt", "roll_wet": "roll_wet",
	"rain": "rain", "wind": "wind", "land": "land", "impact": "crash", "gear": "gear",
	"roll_grass": "roll_grass", "roll_sand": "roll_sand", "roll_ice": "roll_ice", "roll_cobble": "roll_cobble", "roll_bridge": "roll_bridge",
	"splash": "splash_small", "splash_big": "splash_big", "turbo_flutter": "turbo", "cheer": "cheer", "tock": "beep", "go": "go", "finish": "finish"}
const EL_LOOPED := ["roll_tarmac", "roll_snow", "roll_dirt", "roll_wet", "rain", "wind", "roll_grass", "roll_sand", "roll_ice", "roll_cobble", "roll_bridge"]
var _orig_streams := {}
var _orig_players := {}


func _el_ogg(file: String, looped: bool) -> AudioStream:
	var path := "res://audio/el/sfx/%s.ogg" % file
	if not ResourceLoader.exists(path):
		return null
	var st := (load(path) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	st.loop = looped
	return st


## Settings > Audio preview of every exhaust sound in the bank: six single pops, and the pop string.
const POP_PREVIEW := ["Pop 1", "Pop 2", "Pop 3", "Pop 4", "Pop 5", "Pop 6", "Pop string (3 s)"]


func preview_pop(i: int) -> void:
	var file := ("pop_%d" % i) if i < 6 else "pops"
	_play_master(_el_ogg(file, false), 2.0)


var _master_pool: Array[AudioStreamPlayer] = []
var _master_i := 0


func _play_master(st: AudioStream, db: float, pitch := 1.0) -> void:
	if st == null:
		return
	var p := _master_pool[_master_i]
	_master_i = (_master_i + 1) % _master_pool.size()
	p.stream = st
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


var _el_cache := {}

## One-shot from the new sound set; null when the set is off or the file is missing.
func _el_once(file: String) -> AudioStream:
	if int(Settings.g("sound_set")) != 1:
		return null
	if not _el_cache.has(file):
		_el_cache[file] = _el_ogg(file, false)
	return _el_cache[file]


func _play_stream(st: AudioStream, db: float, pitch := 1.0) -> void:
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## A hit on a specific roadside object ("hay", "tyre", "cone", "barrier", "fence") with its own sound; falls back to the generic impact.
func hit(kind: String, k: float) -> void:
	var st := _el_once("hit_" + kind)
	if st == null:
		impact(k, true)
		return
	_play_stream(st, linear_to_db(clampf(k, 0.2, 1.0)) - 2.0, _rng.randf_range(0.92, 1.08))


func _apply_sound_set() -> void:
	var on := int(Settings.g("sound_set")) == 1
	for k: String in EL_STREAMS:
		if not _streams.has(k):
			continue
		if not _orig_streams.has(k):
			_orig_streams[k] = _streams[k]
		var st: AudioStream = _el_ogg(EL_STREAMS[k], k in EL_LOOPED) if on else null
		_streams[k] = st if st != null else _orig_streams[k]
	var players := {"skid": [_skid, "skid_tarmac"], "gravel_roll": [_gravel_roll, "roll_gravel"], "gravel_scrub": [_gravel_scrub, "skid_gravel"]}
	for key: String in players:
		var pl: AudioStreamPlayer = players[key][0]
		if pl == null:
			continue
		if not _orig_players.has(key):
			_orig_players[key] = pl.stream
		var st2: AudioStream = _el_ogg(players[key][1], true) if on else null
		var playing := pl.playing
		pl.stream = st2 if st2 != null else _orig_players[key]
		if playing:
			pl.play()


func _looping_player(src: AudioStream, bus: String) -> AudioStreamPlayer:
	var st: AudioStream = src.duplicate()
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p


## One exhaust pop/backfire bang. The only place a pop is heard, so the Audio setting really silences them.
func exhaust_pop(gain_db := 0.0) -> void:
	var pop_vol := float(Settings.g("pop_vol"))   # exhaust pop volume (Audio settings); 0 = silent
	if pop_vol <= 0.001:
		return
	if int(Settings.g("sound_set")) == 1 and int(Settings.g("pop_set")) == 0:
		if _el_pops.is_empty():
			for i in 6:
				var ps := _el_ogg("pop_%d" % i, false)
				if ps != null:
					_el_pops.append(ps)
		if not _el_pops.is_empty():
			_play_master(_el_pops[_rng.randi_range(0, _el_pops.size() - 1)], 5.0 - _interior_mix * 3.0 + gain_db + linear_to_db(pop_vol), _rng.randf_range(0.93, 1.06))
			return
	var use_trial := int(Settings.g("pop_set")) == 1 and _streams.has("pop_es_0")
	var stream_name := ("pop_es_%d" % _rng.randi_range(0, 4)) if use_trial else ("pop_%d" % _rng.randi_range(0, 2))
	_play_master(_streams.get(stream_name), -4.5 - _interior_mix * 3.0 + gain_db + (4.0 if use_trial else 0.0) + linear_to_db(pop_vol), _rng.randf_range(0.93, 1.06))


## Menu / loading-screen music (a private test track in audio/trial; absent in the public repo, then nothing plays).
const MUSIC_OGG := "res://audio/music/menu_music.ogg"   # the shipped menu track (ElevenLabs Music), looped
const MUSIC_PATH := "res://audio/trial/menu_music.mp3"
var _music: AudioStreamPlayer
var _music_wanted := false
var audio_test := false   # an engine test is recording: keep the music out of it
var _music_gain := 0.0   # 0..1, eased toward the wanted state every frame so a missed call can never leave it stuck off


static func has_music() -> bool:
	return ResourceLoader.exists(MUSIC_OGG) or ResourceLoader.exists(MUSIC_PATH)


func music_on(on: bool) -> void:
	_music_wanted = on


func _music_tick(delta: float) -> void:
	var want := _music_wanted and not audio_test
	if not want and _music_gain <= 0.0:
		return
	if _music == null:
		if not has_music():
			return
		_music = AudioStreamPlayer.new()
		_music.bus = "Music"
		if ResourceLoader.exists(MUSIC_OGG):
			var ost := (load(MUSIC_OGG) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
			ost.loop = true
			_music.stream = ost
		else:
			var st := load(MUSIC_PATH) as AudioStreamMP3
			st.loop = true
			_music.stream = st
		_music.volume_db = -60.0
		add_child(_music)
	_music_gain = move_toward(_music_gain, 1.0 if want else 0.0, delta / (1.5 if want else 0.8))
	if _music_gain > 0.0:
		if not _music.playing:
			_music.play()
		_music.volume_db = linear_to_db(maxf(_music_gain, 0.001))
	elif _music.playing:
		_music.stop()


## Depth for the test engine banks: a low shelf up and a low-pass that follows the revs (bright harmonics roll off, the rumble stays).
func _tune_trial_engine() -> void:
	var bus := AudioServer.get_bus_index("EngineTest")
	if bus < 0:
		return
	var depth := clampf(float(Settings.g("engine_depth")), 0.0, 1.0)
	var shelf := AudioServer.get_bus_effect(bus, 0) as AudioEffectLowShelfFilter
	var bark := AudioServer.get_bus_effect(bus, 1) as AudioEffectDistortion
	var lp := AudioServer.get_bus_effect(bus, 2) as AudioEffectLowPassFilter
	if shelf:
		shelf.cutoff_hz = 200.0   # phone speakers barely reproduce the octave below this, so the weight has to live up here
		shelf.gain = db_to_linear(depth * 4.5)
	if bark:
		# Opening the throttle drives the saturation harder (midrange bark, plus harmonics of the bass that read as depth on small speakers).
		bark.drive = clampf(float(Settings.g("engine_bark")) * (0.10 + 0.55 * _load), 0.0, 0.9)
		bark.post_gain = -2.5 * bark.drive
	if lp:
		# Depth darkens idle and low revs (where the weight is) but lets the top end back in as the revs climb, so a pull still sizzles.
		var base := 19000.0 * pow((200.0 + _rpm * 0.3) / 19000.0, depth)
		var open_top := 19000.0 * pow(0.4, depth)
		lp.cutoff_hz = lerpf(base, maxf(base, open_top), smoothstep(1800.0, 5000.0, _rpm))


static func has_trial_pops() -> bool:
	return ResourceLoader.exists("res://audio/trial/exhaust_pop_es_0.wav")


func play(name: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _streams.has(name):
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func _ui(stream: AudioStream, db: float) -> void:
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = _rng.randf_range(0.95, 1.05)
	p.play()


func click() -> void:
	_ui(UI_CLICKS[_rng.randi() % UI_CLICKS.size()], -6.0)


func toggle() -> void:
	_ui(UI_TOGGLE, -6.0)


## Pop-up flaps: one per gesture, at least 0.5 s apart (papercraft skill sound rule).
func flap(volume_db := -14.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_flap < 0.5:
		return
	_last_flap = now
	var vol := float(Settings.g("popup_vol"))   # the scenery pop-up (unfold) sound; silent by default, slider in Audio settings
	if vol <= 0.001:
		return
	play("flap", volume_db + linear_to_db(vol), _rng.randf_range(0.85, 1.15))


func flutter(volume_db := -12.0) -> void:
	play("flutter", volume_db, _rng.randf_range(0.9, 1.15))


func impact(k: float, paper := false) -> void:
	play("impact", linear_to_db(clampf(k, 0.15, 1.0)) - 1.0, _rng.randf_range(0.8, 1.05) - k * 0.1)
	play("thud", linear_to_db(clampf(k, 0.15, 1.0)) - 4.0, _rng.randf_range(0.9, 1.1))
	if paper:
		play("crunch", linear_to_db(clampf(k, 0.2, 1.0)) - 6.0, _rng.randf_range(0.9, 1.2))
	elif k > 0.4:
		var bar := _el_once("hit_barrier")
		if bar != null:
			_play_stream(bar, linear_to_db(clampf(k, 0.2, 1.0)) - 5.0, _rng.randf_range(0.95, 1.05))


func land(k: float) -> void:
	play("land", linear_to_db(clampf(k, 0.2, 1.0)) + 2.0, 0.7)
	play("thud", linear_to_db(clampf(k, 0.2, 1.0)), 0.8)
	play("impact", linear_to_db(clampf(k, 0.2, 1.0)) - 8.0, 0.7)


func suspension(load: float) -> void:
	var bt := _el_once("bottom")
	if bt != null:
		_play_stream(bt, linear_to_db(clampf(load, 0.1, 0.5)) - 3.0, _rng.randf_range(0.95, 1.1))
		return
	play("thud", linear_to_db(clampf(load, 0.1, 0.5)) - 7.0, 1.18)


func splash(big: bool, k := 1.0) -> void:
	play("splash_big" if big else "splash", linear_to_db(clampf(k, 0.2, 1.0)) - (0.0 if big else 3.0), _rng.randf_range(0.9, 1.1))


func cheer() -> void:
	play("cheer", -9.0, _rng.randf_range(0.95, 1.05))


func engine_start(style: String) -> void:
	_engine_style = style
	if _engine_voice:
		_engine_voice.stop()
	_engine_voice = RecordedEngine.new(self, style, true)
	var starter := _el_once("engine_start")
	if starter != null:
		_play_stream(starter, -9.0)
	_antilag = style in ANTILAG_STYLES
	_turbo_style = RecordedEngine.FAMILIES.get(style, "turbo") == "turbo" or _antilag
	_prev_thr = 0.0
	_flutter_cd = 0.0
	_rpm = 900.0
	_thr = 0.0
	_load = 0.0
	_shift_time = 0.0
	_shift_gain = 1.0
	_pop_cd = 0.0
	_recent_load = 0.0
	_rolling_speed = 0.0
	_gravel_contact = 0.0
	_gravel_mix = 0.0
	_scrub = 0.0
	_scrub_target = 0.0
	_pebble_t = 0.0
	if not _skid.playing:
		_skid.play()
	_gravel_scrub.volume_db = -80.0
	_gravel_scrub.play()
	_gravel_roll.volume_db = -80.0
	_gravel_roll.play()
	for sp: AudioStreamPlayer in [_skid_mud, _skid_sand]:
		sp.volume_db = -80.0
		sp.play()


func engine_stop() -> void:
	if _engine_voice:
		var stopper := _el_once("engine_stop")
		if stopper != null:
			_play_stream(stopper, -10.0)
		_engine_voice.stop()
	_engine_voice = null
	_in_cockpit = false
	_co_driver_speaking = false
	_interior_mix = 0.0
	_voice_duck = 0.0
	_cabin_filter.cutoff_hz = 19000.0
	_skid.stop()
	_gravel_scrub.stop()
	_gravel_roll.stop()
	_skid_mud.stop()
	_skid_sand.stop()
	for pl: AudioStreamPlayer in _layers.values():
		pl.stop()
	_layer_gain.clear()
	_roll_kind = ""


func set_engine(rpm: float, throttle: float, in_cockpit := false, co_driver_speaking := false) -> void:
	_rpm = rpm
	_thr = throttle
	_in_cockpit = in_cockpit
	if co_driver_speaking != _was_codriver:
		_was_codriver = co_driver_speaking
		var hs := _el_once("headset_on" if co_driver_speaking else "headset_off")
		if hs != null and _engine_voice != null:
			_play_stream(hs, -14.0)
	_co_driver_speaking = co_driver_speaking


func engine_shift(upshift := true) -> void:
	if _engine_voice != null:
		if upshift:
			_shift_time = 0.072
		play("gear", -12.0 if upshift else -15.0, _rng.randf_range(0.94, 1.08))


func set_skid(amount: float, kind := "dry") -> void:
	_scrub_target = amount
	_scrub_kind = kind


## Ground contact drives a separate recorded gravel layer underneath the base surface.
func set_surface(kind: String, speed: float, gravel_contact: float, slip: float, mix := {}) -> void:
	_surf_mix = mix
	_rolling_kind = kind
	_rolling_speed = speed
	_gravel_contact = gravel_contact
	_gravel_slip = slip


func _mix_surface(delta: float) -> void:
	var road_vol := float(Settings.g("road_vol"))   # tyre-on-road noise volume (Audio settings)
	var k := clampf(_rolling_speed / 28.0, 0.0, 1.0)
	var roll_gain := pow(k, 0.58) * road_vol
	var tyre_duck := 3.0 * _voice_duck
	_gravel_mix = move_toward(_gravel_mix, _gravel_contact, delta * 6.0)
	_gravel_roll.volume_db = linear_to_db(maxf(0.0001, roll_gain * _gravel_mix * (0.82 + minf(_gravel_slip, 0.5) * 0.20))) - tyre_duck
	_gravel_roll.pitch_scale = 0.76 + k * 0.48
	# One looping layer per surface, faded by how many of the wheels are on it, so crossing from tarmac to dirt to a bridge blends.
	for name: String in LAYER_LEVEL.keys():
		if not _streams.has("roll_" + name):
			continue
		var share: float = move_toward(float(_layer_gain.get(name, 0.0)), float(_surf_mix.get(name, 0.0)) * (1.0 - _gravel_mix * 0.6), delta * 5.0)
		_layer_gain[name] = share
		var pl: AudioStreamPlayer = _layers.get(name)
		if pl == null:
			if share <= 0.001:
				continue
			pl = AudioStreamPlayer.new()
			pl.bus = "SFX"
			pl.stream = _streams["roll_" + name]
			pl.volume_db = -80.0
			add_child(pl)
			_layers[name] = pl
		if share <= 0.001 and pl.playing:
			pl.stop()
			continue
		if share > 0.001 and not pl.playing:
			pl.play()
		pl.volume_db = linear_to_db(maxf(0.0001, roll_gain * float(LAYER_LEVEL[name]) * share)) - tyre_duck
		pl.pitch_scale = 0.8 + k * 0.4
	_scrub = move_toward(_scrub, _scrub_target, delta * (14.0 if _scrub_target > _scrub else 6.0))
	var winter := _scrub_kind == "snow"
	if winter != _skid_winter and int(Settings.g("sound_set")) == 1:
		_skid_winter = winter
		var alt := _el_ogg("skid_snow" if winter else "skid_tarmac", true)
		if alt != null:
			var was := _skid.playing
			_skid.stream = alt
			if was:
				_skid.play()
	# Sliding sounds follow the surface under the wheels: tarmac squeal, gravel scrub, mud slop or sand hiss.
	var mud_share := clampf(float(_surf_mix.get("skid_mud", 0.0)), 0.0, 1.0)
	var sand_share := clampf(float(_surf_mix.get("skid_sand", 0.0)), 0.0, 1.0)
	var other := clampf(1.0 - mud_share - sand_share, 0.0, 1.0)
	var tyre_gain := _scrub * (1.0 - _gravel_mix) * other * (0.26 if winter else 0.95)
	_skid_mud.volume_db = linear_to_db(maxf(0.0001, _scrub * mud_share * 0.9)) - tyre_duck
	_skid_mud.pitch_scale = 0.9 + k * 0.25
	_skid_sand.volume_db = linear_to_db(maxf(0.0001, _scrub * sand_share * 0.9)) - tyre_duck
	_skid_sand.pitch_scale = 0.9 + k * 0.25
	_skid.volume_db = linear_to_db(maxf(0.0001, tyre_gain)) - tyre_duck
	_skid.pitch_scale = (0.72 if winter else 0.84) + _scrub * 0.28
	_gravel_scrub.volume_db = linear_to_db(maxf(0.0001, _scrub * _gravel_mix * (1.0 - mud_share - sand_share) * 0.90)) - tyre_duck
	_gravel_scrub.pitch_scale = 0.85 + k * 0.32
	_pebble_t -= delta
	if _gravel_mix > 0.1 and _gravel_slip > 0.16 and _rolling_speed > 6.0 and _pebble_t <= 0.0:
		play("pebble", -26.0 + k * 6.0, _rng.randf_range(0.7, 1.5))
		_pebble_t = _rng.randf_range(0.13, 0.38) / maxf(k, 0.2)


func set_ambience(kind: String, env := "") -> void:
	_amb2.stop()
	if _amb3 != null:
		_amb3.stop()
	_amb_kind = kind
	_thunder_t = _rng.randf_range(20.0, 50.0)
	_amb_env = env
	if not _ready_synth and kind != "":
		_pending_amb = kind
		return
	if kind == "rain":
		_amb.stream = _streams["rain"]
		_amb.volume_db = -9.0
		_amb.play()
	elif kind == "snow":
		_amb.stream = _streams["wind"]
		_amb.volume_db = -12.0
		_amb.play()
	else:
		var st: AudioStreamOggVorbis = AMBIENCE_OGG.duplicate()
		st.loop = true
		var el_amb := _el_ogg("amb_meadow", true) if int(Settings.g("sound_set")) == 1 else null
		_amb.stream = el_amb if el_amb != null else st
		_amb.volume_db = -14.0
		_amb.play()
	# Place-specific beds from the new sound set: desert and forest replace the meadow bed, and the stadium
	# adds a crowd murmur on the second player so the engine and weather stay audible over it.
	if int(Settings.g("sound_set")) == 1:
		var bed := {"desert": "amb_desert", "forest": "amb_forest"}.get(_amb_env, "") as String
		if bed != "" and kind != "rain" and kind != "snow":
			var b := _el_ogg(bed, true)
			if b != null:
				_amb.stream = b
				_amb.volume_db = -12.0
				_amb.play()
		if _amb_env == "stadium":
			var c := _el_ogg("crowd", true)
			if c != null:
				_amb2.stream = c
				_amb2.volume_db = -13.0
				_amb2.play()
			var an := _el_ogg("announcer", true)
			if an != null:
				if _amb3 == null:
					_amb3 = AudioStreamPlayer.new()
					_amb3.bus = "SFX"
					add_child(_amb3)
				_amb3.stream = an
				_amb3.volume_db = -22.0
				_amb3.play()


func _loop_player(file: String) -> AudioStreamPlayer:
	var st := _el_ogg(file, true)
	if st == null:
		return null
	var pl := AudioStreamPlayer.new()
	pl.bus = "SFX"
	pl.stream = st
	pl.volume_db = -80.0
	add_child(pl)
	pl.play()
	return pl


## New-sound-set extras that run every frame: thunder in the rain, rain and wipers inside the cabin, brake squeal.
func _el_extras(delta: float) -> void:
	_bump_cd -= delta
	_shutter_cd -= delta
	if int(Settings.g("sound_set")) != 1 or _engine_voice == null:
		if _cab_rain != null:
			_cab_rain.volume_db = -80.0
			_cab_wipers.volume_db = -80.0
		if _squeal != null:
			_squeal.volume_db = -80.0
		return
	var raining := _amb_kind == "rain"
	if raining:
		_thunder_t -= delta
		if _thunder_t <= 0.0:
			_thunder_t = _rng.randf_range(30.0, 80.0)
			var th := _el_once("thunder")
			if th != null:
				_play_stream(th, _rng.randf_range(-20.0, -13.0), _rng.randf_range(0.85, 1.1))
		if _cab_rain == null:
			_cab_rain = _loop_player("rain_roof")
			_cab_wipers = _loop_player("wipers")
		_cab_k = move_toward(_cab_k, _interior_mix, delta * 3.0)
		if _cab_rain != null:
			_cab_rain.volume_db = linear_to_db(maxf(0.0001, _cab_k * 0.5))
			_cab_wipers.volume_db = linear_to_db(maxf(0.0001, _cab_k * 0.28))
	elif _cab_rain != null:
		_cab_k = 0.0
		_cab_rain.volume_db = -80.0
		_cab_wipers.volume_db = -80.0
	if _squeal == null and _squeal_target > 0.01:
		_squeal = _loop_player("brake_squeal")
	if _squeal != null:
		_squeal_k = move_toward(_squeal_k, _squeal_target, delta * (8.0 if _squeal_target > _squeal_k else 4.0))
		_squeal.volume_db = linear_to_db(maxf(0.0001, _squeal_k * 0.32)) - 3.0 * _voice_duck
		_squeal.pitch_scale = 0.9 + _squeal_k * 0.2


## Called by the race each frame: hard braking at speed makes the discs squeal.
func set_brake(amount: float, speed: float) -> void:
	_squeal_target = smoothstep(0.55, 1.0, amount) * smoothstep(8.0, 22.0, speed)


func handbrake_pull(level: float) -> void:
	if level > 0.5 and _hb_prev_hand <= 0.5:
		var st := _el_once("handbrake")
		if st != null:
			_play_stream(st, -8.0, _rng.randf_range(0.95, 1.05))
	_hb_prev_hand = level


func car_bump(k: float) -> void:
	if _bump_cd > 0.0:
		return
	var st := _el_once("car_bump")
	if st != null:
		_bump_cd = 0.3
		_play_stream(st, linear_to_db(clampf(k, 0.2, 1.0)) - 3.0, _rng.randf_range(0.92, 1.08))


func glass_crack() -> void:
	var st := _el_once("glass_crack")
	if st != null:
		_play_stream(st, -5.0, _rng.randf_range(0.95, 1.05))


func pass_by(speed: float) -> void:
	var st := _el_once("pass_whoosh")
	if st != null:
		_play_stream(st, linear_to_db(clampf(speed / 40.0, 0.25, 0.9)) - 6.0, _rng.randf_range(0.9, 1.1))


func shutter(db := -16.0) -> void:
	if _shutter_cd > 0.0:
		return
	var st := _el_once("shutter")
	if st != null:
		_shutter_cd = 0.4
		_play_stream(st, db, _rng.randf_range(0.95, 1.1))


func _process(delta: float) -> void:
	_music_tick(delta)
	_el_extras(delta)
	if _engine_voice == null:
		return
	if int(Settings.g("engine_set")) > 0:
		_tune_trial_engine()
	_load = lerpf(_load, _thr, 1.0 - exp(-delta * (10.0 if _thr > _load else 8.0)))
	_interior_mix = move_toward(_interior_mix, float(_in_cockpit), delta * 7.0)
	_voice_duck = move_toward(_voice_duck, float(_co_driver_speaking), delta * (18.0 if _co_driver_speaking else 4.0))
	_cabin_filter.cutoff_hz = lerpf(19000.0, 3400.0, _interior_mix)
	_shift_time = maxf(0.0, _shift_time - delta)
	_shift_gain = 1.0 - 0.35 * smoothstep(0.0, 0.072, _shift_time)
	var idle_level := lerpf(0.72, 1.0, smoothstep(1000.0, 2500.0, _rpm))
	var gain := idle_level * _shift_gain * db_to_linear(-1.5 - 3.5 * _voice_duck + _interior_mix)
	_engine_voice.mix(_rpm, _load, gain)
	_mix_surface(delta)
	# Allow a short high-load window for gradual releases on an analog trigger.
	_pop_cd -= delta
	_recent_load = 0.65 if _thr >= 0.60 and _rpm > 3600.0 else maxf(0.0, _recent_load - delta)
	_prev_thr = _thr
	if _antilag and _recent_load > 0.0 and _thr < 0.24 and _rpm > 3000.0 and _pop_cd <= 0.0:
		_recent_load = 0.0
		_pop_cd = 0.44
		popped.emit()
		exhaust_pop()


# --- synthesis helpers -------------------------------------------------------------------------------

func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _buf(n: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(n)
	return b


## Band-limited noise between lo and hi Hz with an envelope env(t).
func _noise_band(n: int, lo_hz: float, hi_hz: float, env: Callable) -> PackedFloat32Array:
	var out := _buf(n)
	var a_hi := clampf(hi_hz / RATE * TAU, 0.0, 1.0)
	var a_lo := clampf(lo_hz / RATE * TAU, 0.0, 1.0)
	var l1 := 0.0
	var l2 := 0.0
	for i in n:
		var x := _srng.randf() * 2.0 - 1.0
		l1 += (x - l1) * a_hi
		l2 += (l1 - l2) * a_lo
		out[i] = (l1 - l2) * float(env.call(float(i) / RATE))
	return out


func _add_click(out: PackedFloat32Array, at: int, len: int, gain: float, bright: float) -> void:
	var lp := 0.0
	for i in len:
		if at + i >= out.size():
			return
		var x := (_srng.randf() * 2.0 - 1.0)
		lp += (x - lp) * bright
		out[at + i] += (x - lp) * gain * exp(-float(i) / (len * 0.25))


func _seam(out: PackedFloat32Array, fade: int) -> void:
	var n := out.size()
	for i in fade:
		var a := float(i) / fade
		out[i] = out[i] * a + out[n - fade + i] * (1.0 - a)


func _norm(out: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in out:
		m = maxf(m, absf(v))
	for i in out.size():
		out[i] = out[i] / m * peak
	return out


func _make_flap() -> PackedFloat32Array:
	# A card flipping: two soft transients and a little air.
	var n := int(RATE * 0.16)
	var out := _noise_band(n, 500.0, 2800.0, func(t): return 0.5 * exp(-t * 25.0) * minf(1.0, t * 200.0))
	_add_click(out, 0, 160, 0.9, 0.25)
	_add_click(out, int(RATE * 0.035), 140, 0.6, 0.3)
	return _norm(out, 0.8)


func _make_flutter() -> PackedFloat32Array:
	var n := int(RATE * 0.7)
	var out := _buf(n)
	var t := 0.0
	while t < 0.62:
		_add_click(out, int(t * RATE), 220, 0.8 * (1.0 - t * 1.2), 0.18)
		t += _srng.randf_range(0.055, 0.075)
	return _norm(out, 0.7)


## Compressor surge / blow-off flutter on a lift: gated puffs of air that slow down, with a falling whistle underneath.
func _make_turbo_flutter() -> PackedFloat32Array:
	var n := int(RATE * 0.7)
	var out := _noise_band(n, 1600.0, 6500.0, func(t: float) -> float:
		var gate := pow(maxf(0.0, sin(TAU * (19.0 * t - 7.5 * t * t))), 1.4)
		return 0.9 * exp(-t * 3.4) * gate * minf(1.0, t * 300.0))
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * lerpf(3000.0, 1500.0, minf(t / 0.6, 1.0)) / RATE
		out[i] += 0.16 * sin(phase) * exp(-t * 5.5) * minf(1.0, t * 200.0)
	return _norm(out, 0.8)


func _make_crunch() -> PackedFloat32Array:
	var n := int(RATE * 0.3)
	var out := _buf(n)
	for k in 22:
		_add_click(out, _srng.randi_range(0, int(RATE * 0.22)), _srng.randi_range(40, 160), _srng.randf_range(0.3, 1.0), 0.4)
	return _norm(out, 0.7)


func _make_splash(dur: float, size: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := _noise_band(n, 120.0, 1800.0 * size, func(t): return exp(-t * 6.0 / size) * minf(1.0, t * 80.0))
	# Droplets falling back: short pitched blips.
	for k in int(26 * size):
		var at := _srng.randi_range(int(RATE * 0.08), n - 900)
		var f := _srng.randf_range(700.0, 2200.0)
		var g := _srng.randf_range(0.1, 0.3)
		for i in 700:
			var tt := float(i) / RATE
			out[at + i] += sin(TAU * f * (1.0 + tt * 6.0) * tt) * g * exp(-tt * 70.0)
	return _norm(out, 0.9)


func _make_thud() -> PackedFloat32Array:
	var n := int(RATE * 0.3)
	var out := _noise_band(n, 40.0, 500.0, func(t): return exp(-t * 18.0))
	for i in n:
		var t := float(i) / RATE
		out[i] += sin(TAU * (75.0 - t * 80.0) * t) * exp(-t * 14.0) * 0.9
	return _norm(out, 0.9)


func _make_gear() -> PackedFloat32Array:
	var n := int(RATE * 0.09)
	var out := _noise_band(n, 200.0, 1600.0, func(t): return 0.6 * exp(-t * 60.0))
	for i in n:
		var t := float(i) / RATE
		out[i] += sin(TAU * 150.0 * t) * exp(-t * 50.0) * 0.5
	return _norm(out, 0.7)


func _make_pebble() -> PackedFloat32Array:
	var n := int(RATE * 0.06)
	var out := _buf(n)
	var f := _srng.randf_range(2200.0, 3400.0)
	for i in n:
		var t := float(i) / RATE
		out[i] = (sin(TAU * f * t) * 0.6 + sin(TAU * f * 1.73 * t) * 0.3) * exp(-t * 120.0)
	_add_click(out, 0, 60, 0.6, 0.6)
	return _norm(out, 0.6)


func _make_tone(hz: float, dur: float, decay: float) -> PackedFloat32Array:
	var n := int(RATE * dur)
	var out := _buf(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = (sin(TAU * hz * t) * 0.6 + sin(TAU * hz * 2.01 * t) * 0.15) * exp(-t * decay) * minf(1.0, t * 300.0) * 0.6
	return out


func _make_cheer() -> PackedFloat32Array:
	# A crowd: many voices as formant-filtered noise, swelling then fading.
	var n := int(RATE * 2.2)
	var out := _buf(n)
	for v in 5:
		var f1 := _srng.randf_range(450.0, 800.0)
		var part := _noise_band(n, f1 * 0.7, f1 * 1.5, func(t): return sin(clampf(t / 2.2, 0.0, 1.0) * PI) * (0.7 + 0.3 * sin(t * 9.0 + v)))
		for i in n:
			out[i] += part[i]
	return _norm(out, 0.6)


func _make_rain() -> PackedFloat32Array:
	var n := RATE * 3
	var out := _noise_band(n, 300.0, 5000.0, func(_t): return 0.35)
	var low := _noise_band(n, 40.0, 400.0, func(_t): return 0.25)
	for i in n:
		out[i] += low[i]
	for k in 420:
		_add_click(out, _srng.randi_range(0, n - 200), _srng.randi_range(30, 110), _srng.randf_range(0.1, 0.45), 0.5)
	_seam(out, 1200)
	return _norm(out, 0.6)


func _make_wind() -> PackedFloat32Array:
	var n := RATE * 4
	var out := _noise_band(n, 50.0, 420.0, func(t): return 0.5 + 0.35 * sin(TAU * t / 4.0) + 0.15 * sin(TAU * t * 0.9))
	var hi := _noise_band(n, 600.0, 1400.0, func(t): return 0.12 * maxf(0.0, sin(TAU * t / 4.0)))
	for i in n:
		out[i] += hi[i]
	_seam(out, 1500)
	return _norm(out, 0.6)


func _make_roll_snow() -> PackedFloat32Array:
	var n := RATE * 2
	var out := _noise_band(n, 120.0, 1000.0, func(t): return 0.25 + 0.25 * absf(sin(TAU * t * 7.0)))
	for k in 260:
		_add_click(out, _srng.randi_range(0, n - 200), _srng.randi_range(80, 200), _srng.randf_range(0.1, 0.3), 0.12)
	_seam(out, 800)
	return _norm(out, 0.6)


func _make_roll_tarmac() -> PackedFloat32Array:
	# Smooth road: a steady mid-band hiss with a faint tyre hum (whole cycles, so the loop is seamless).
	var n := RATE * 2
	var out := _noise_band(n, 220.0, 2600.0, func(t): return 0.34 + 0.08 * sin(TAU * t * 3.0))
	for i in n:
		var t := float(i) / RATE
		out[i] += sin(TAU * 190.0 * t) * 0.035 + sin(TAU * 380.0 * t) * 0.018
	_seam(out, 800)
	return _norm(out, 0.55)


func _make_roll_dirt() -> PackedFloat32Array:
	# Packed earth: a low rumble with soft crumbling.
	var n := RATE * 2
	var out := _noise_band(n, 60.0, 650.0, func(t): return 0.5 + 0.3 * absf(sin(TAU * t * 5.0)))
	for k in 160:
		_add_click(out, _srng.randi_range(0, n - 300), _srng.randi_range(120, 300), _srng.randf_range(0.05, 0.16), 0.07)
	_seam(out, 800)
	return _norm(out, 0.6)


func _make_roll_grass() -> PackedFloat32Array:
	# Verge and grass: a soft swish.
	var n := RATE * 2
	var out := _noise_band(n, 400.0, 3200.0, func(t): return 0.22 + 0.2 * pow(sin(TAU * t * 2.0), 2.0))
	_seam(out, 800)
	return _norm(out, 0.5)


func _make_roll_sand() -> PackedFloat32Array:
	# Sand: a bright, gritty hiss.
	var n := RATE * 2
	var out := _noise_band(n, 900.0, 5200.0, func(_t): return 0.3)
	for k in 420:
		_add_click(out, _srng.randi_range(0, n - 100), _srng.randi_range(40, 100), _srng.randf_range(0.04, 0.1), 0.4)
	_seam(out, 800)
	return _norm(out, 0.5)


func _make_roll_ice() -> PackedFloat32Array:
	# Ice: thin high-frequency hiss with a faint ring.
	var n := RATE * 2
	var out := _noise_band(n, 2200.0, 7500.0, func(_t): return 0.25)
	for i in n:
		out[i] += sin(TAU * 1400.0 * float(i) / RATE) * 0.012
	_seam(out, 800)
	return _norm(out, 0.45)


func _make_roll_bridge() -> PackedFloat32Array:
	# Planks: a deep hollow thump as each board passes (ten per loop, so it repeats evenly).
	var n := RATE * 2
	var out := _noise_band(n, 40.0, 300.0, func(_t): return 0.18)
	for j in 10:
		var at := int(j * 0.2 * RATE)
		for i in 1800:
			if at + i < n:
				var tt := float(i) / RATE
				out[at + i] += sin(TAU * 78.0 * tt) * exp(-tt * 26.0) * 0.8 + sin(TAU * 150.0 * tt) * exp(-tt * 40.0) * 0.25
		_add_click(out, at, 160, 0.2, 0.2)
	_seam(out, 800)
	return _norm(out, 0.6)


func _make_roll_cobble() -> PackedFloat32Array:
	var n := RATE * 2
	var out := _noise_band(n, 40.0, 500.0, func(_t): return 0.45)
	var t := 0.0
	while t < 1.95:
		var at := int(t * RATE)
		for i in 600:
			if at + i < n:
				var tt := float(i) / RATE
				out[at + i] += sin(TAU * 60.0 * tt) * exp(-tt * 40.0) * 0.5
		t += _srng.randf_range(0.06, 0.1)
	_seam(out, 800)
	return _norm(out, 0.6)
