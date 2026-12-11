class_name RecordedEngine
extends RefCounted
## Crossfades the adjacent RPM bands in each of two recorded throttle banks.

const RPM_BANDS := [950.0, 1800.0, 3200.0, 4700.0, 6400.0]
const FAMILIES := {
	"classic": "compact", "mini": "compact", "escort": "compact", "estate": "compact",
	"impreza": "boxer", "gt4": "boxer", "wrc": "boxer", "rally2": "boxer", "rally1": "boxer",
	"truck": "heavy", "suv": "heavy", "buggy": "heavy",
}
## Heavy bodies need more weight than the shared recordings give: a louder, lower voice, and (for the
## truck) a sub-octave layer of the same engine so it rumbles.
const GAIN_MUL := {"truck": 1.75, "suv": 1.35, "buggy": 1.3}
const PITCH_MUL := {"truck": 0.8, "suv": 0.9}
## "New" sound set (audio/el/engine): every body style picks one of nine engine voices and a pitch offset, so most cars sound different.
const EL_STYLE := {
	"concept_apex": ["v8", 1.12], "concept_halo": ["v6", 1.18], "concept_aurelia": ["v8", 1.22],
	"concept_relay": ["v6", 1.05], "concept_wedge": ["v8", 1.16],
	"scorpion": ["buggy", 0.93], "sandrail": ["buggy", 1.08],
	"classic": ["classic", 1.0], "mini": ["mini", 1.0], "escort": ["mini", 0.9], "estate": ["diesel", 1.1],
	"stratos": ["stratos", 1.0], "groupb_rwd": ["strega", 1.0], "quattro": ["tempest", 1.0], "t16": ["lince", 1.0],
	"groups": ["grpb", 1.12], "integrale": ["boxer", 1.12], "gt4": ["boxer", 0.92], "impreza": ["boxer", 1.0],
	"evo": ["five", 1.16], "wrc": ["wrc", 1.0], "rally2": ["rally2", 1.0], "rally1": ["grpb", 0.88],
	"suv": ["diesel", 0.9], "truck": ["diesel", 0.78], "buggy": ["buggy", 1.0], "beetle": ["bug", 0.95],
	"e36": ["classic", 1.12], "capri": ["v6", 0.86], "cossie": ["five", 1.06], "pikes": ["v8", 1.14],
	"berlinette": ["stratos", 0.9], "gtv6": ["v6", 1.0], "m1": ["classic", 1.2], "r5": ["rook", 1.0],
	"sixr4": ["marmot", 1.0], "celica": ["mini", 1.22], "patrol": ["diesel", 0.84],
}
const BUS := &"Engine"
static var _loops := {}

var _voices: Array[Node] = []
var _levels := PackedFloat32Array()
var _with_coast: bool
var _gain_mul := 1.0
var _pitch_mul := 1.0
var _trial := false
var _sub: Array[Node] = []


func _init(parent: Node, style: String, with_coast: bool, exhaust_position := Vector3.ZERO) -> void:
	_with_coast = with_coast
	var family: String = FAMILIES.get(style, "turbo")
	var el_pitch := 1.0
	if use_el():
		var e: Array = EL_STYLE.get(style, ["five", 1.0])
		family = "el/engine/" + String(e[0])
		el_pitch = float(e[1])
	var trial := trial_family()
	if trial != "":
		family = trial   # a private test bank replaces every car's engine
	_gain_mul = float(GAIN_MUL.get(style, 1.0))
	_pitch_mul = float(PITCH_MUL.get(style, 1.0))
	if family.begins_with("el/"):
		_gain_mul = 1.0
		_pitch_mul = el_pitch
	_trial = trial != ""
	var states := ["power", "coast"] if with_coast else ["power"]
	for state: String in states:
		for band in RPM_BANDS.size():
			# One stream per band keeps pitch and gain independently adjustable.
			var voice: Node
			if with_coast:
				voice = AudioStreamPlayer.new()
			else:
				var exhaust := AudioStreamPlayer3D.new()
				exhaust.unit_size = 4.5
				exhaust.max_distance = 65.0
				exhaust.position = exhaust_position
				voice = exhaust
			voice.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
			voice.bus = &"EngineTest" if trial != "" else BUS
			voice.stream = loop_from_file("%s_%s_%d.%s" % [family, state, band, "ogg" if family.begins_with("el/") else "wav"])
			voice.volume_db = -80.0
			parent.add_child(voice)
			_voices.append(voice)
	_levels.resize(_voices.size())
	if style == "truck" and not family.begins_with("el/"):
		# Sub-octave rumble: the two lowest bands again, an octave down.
		for band in [0, 1, 2]:
			var sub: Node
			if with_coast:
				sub = AudioStreamPlayer.new()
			else:
				var ex := AudioStreamPlayer3D.new()
				ex.unit_size = 4.5
				ex.max_distance = 65.0
				ex.position = exhaust_position
				sub = ex
			sub.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
			sub.bus = &"EngineTest" if trial != "" else BUS
			sub.stream = loop_from_file("%s_power_%d.wav" % [family, band])
			sub.volume_db = -80.0
			sub.set_meta("band", band)
			parent.add_child(sub)
			_sub.append(sub)


func stop() -> void:
	for sv in _sub:
		sv.stop()
		sv.queue_free()
	_sub.clear()
	for voice in _voices:
		voice.stop()
		voice.queue_free()
	_voices.clear()


## Test engine banks (audio/trial, not in the public repo): Settings "engine_set" 1 = Celica, 2 = DS3. "" = the normal banks.
const TRIAL_SETS := ["", "celica", "ds3"]


static func trial_family() -> String:
	var i := clampi(int(Settings.g("engine_set")), 0, TRIAL_SETS.size() - 1)
	if i > 0 and ResourceLoader.exists("res://audio/trial/%s_power_0.wav" % TRIAL_SETS[i]):
		return "trial/" + TRIAL_SETS[i]
	return ""


static func has_trial_engines() -> bool:
	return ResourceLoader.exists("res://audio/trial/celica_power_0.wav") or ResourceLoader.exists("res://audio/trial/ds3_power_0.wav")


static func use_el() -> bool:
	return int(Settings.g("sound_set")) == 1 and ResourceLoader.exists("res://audio/el/engine/classic_power_0.ogg")


static func loop_from_file(file: String) -> AudioStream:
	if file.begins_with("el/"):
		if not _loops.has(file):
			var ogg := (load("res://audio/" + file) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
			ogg.loop = true
			_loops[file] = ogg
		return _loops[file]
	if not _loops.has(file):
		var path := ("res://audio/%s" % file) if file.begins_with("trial/") else ("res://audio/recorded/" + file)
		var sample := load(path) as AudioStreamWAV
		sample.loop_begin = 0
		sample.loop_end = roundi(sample.get_length() * sample.mix_rate)
		sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_loops[file] = sample
	return _loops[file]


func mix(rpm: float, load_amount: float, gain: float) -> void:
	if _voices.is_empty():
		return
	var low := 0
	var last := RPM_BANDS.size() - 1
	while low < last - 1 and rpm >= RPM_BANDS[low + 1]:
		low += 1
	var high := low + 1
	var blend := smoothstep(RPM_BANDS[low], RPM_BANDS[high], rpm)
	# Keep the loaded recording present on overrun. The separate coast
	# layer changes the character without swapping the whole engine voice.
	gain *= _gain_mul
	# Test banks: a lower pitch multiplier makes the same recording sound bigger and deeper at every rev.
	var pitch_mul := _pitch_mul * (clampf(float(Settings.g("engine_pitch")), 0.6, 1.2) if _trial else 1.0)
	var power := sqrt(lerpf(0.11, 1.0, load_amount)) if _with_coast else 1.0
	_levels.fill(0.0)
	_levels[low] = gain * power * sqrt(1.0 - blend)
	_levels[high] = gain * power * sqrt(blend)
	if _with_coast:
		var coast := sqrt(1.0 - load_amount) * 0.64
		_levels[low + RPM_BANDS.size()] = gain * coast * sqrt(1.0 - blend)
		_levels[high + RPM_BANDS.size()] = gain * coast * sqrt(blend)

	for i in _voices.size():
		var amplitude := _levels[i]
		var voice := _voices[i]
		# Keep the player's loops running quietly between uses. A second
		# throttle press then returns to the current phase of each loop.
		if amplitude < 0.001 and not _with_coast:
			if voice.playing:
				voice.stop()
			continue
		voice.pitch_scale = clampf(rpm / RPM_BANDS[i % RPM_BANDS.size()] * pitch_mul, 0.5, 1.95)
		voice.volume_db = linear_to_db(maxf(0.0001, amplitude))
		if not _with_coast:
			(voice as AudioStreamPlayer3D).max_db = voice.volume_db - 9.0
		if not voice.playing:
			voice.play()
	for sv in _sub:
		var band: int = int(sv.get_meta("band"))
		# Each sub layer follows its own band's weight in the crossfade.
		var weight := 0.0
		if band == low:
			weight = sqrt(1.0 - blend)
		elif band == high:
			weight = sqrt(blend)
		var amp := gain * 0.6 * power * weight
		if amp < 0.001 and not _with_coast:
			if sv.playing:
				sv.stop()
			continue
		sv.pitch_scale = clampf(rpm / RPM_BANDS[band] * pitch_mul * 0.5, 0.3, 1.2)
		sv.volume_db = linear_to_db(maxf(0.0001, amp))
		if not _with_coast:
			(sv as AudioStreamPlayer3D).max_db = sv.volume_db - 9.0
		if not sv.playing:
			sv.play()
