class_name Engines
extends RefCounted
## The four engines, shared with Paper Racers, and which car has which. Keep the two games in step: the sounds are made by
## tools/engines.py in that project. Each engine is nine loops: ticking over, five pulling from low revs to the red line, and
## three with the throttle shut. All are on the same note and in step, so one player runs the nine together and only their
## loudness and speed change.

const NOTE := 120.0          # firings a second on every loop
const REDLINE := 7000.0
const IDLE := 1050.0         # the slowest the loops are meant to be heard at
const PULL := 5
const LIFT := 3
const OVER := 64             # the beginning goes on for this many samples behind the end of each loop

## top: firings a second at the red line. pull, lift: the lowest and highest note the loops were taken from.
## gears: how loud its gearbox whines.
const PACKS := {
	"boxer": {"top": 225.0, "pull": Vector2(72, 251), "lift": Vector2(124, 240), "gears": 0.5},        # flat four, off-beat burble
	"groupb": {"top": 272.0, "pull": Vector2(80, 251), "lift": Vector2(102, 214), "gears": 0.8},       # five-cylinder 1980s turbo
	"twincam": {"top": 285.0, "pull": Vector2(74, 247), "lift": Vector2(89, 213), "gears": 0.45},      # 1970s racing engine, no turbo
	"modern": {"top": 248.0, "pull": Vector2(127, 265), "lift": Vector2(101, 238), "gears": 1.0},      # hard metallic bark
}
## By how the car's class begins; anything else is "modern".
const CLASSES := {
	"1960s": "twincam", "1970s": "twincam", "1990s Touring": "twincam", "1980s": "groupb", "Group S": "groupb", "Hill-climb": "groupb",
	"Dune Buggy": "boxer", "Off-road": "boxer", "Fun": "boxer",
}
const CARS := {"nimbus": "boxer", "scarab": "boxer", "gallo": "twincam", "scorpion": "modern"}

static var _kept := {}


static func of(car: Dictionary) -> String:
	if CARS.has(car["id"]):
		return CARS[car["id"]]
	for start: String in CLASSES:
		if String(car["class"]).begins_with(start):
			return CLASSES[start]
	return "modern"


## All the loops of an engine as one sound. Each asker gets one of their own, as the loudness of the loops is kept in it.
static func stream(pack: String) -> AudioStreamSynchronized:
	var names: Array[String] = ["idle"]
	for k in PULL:
		names.append("pull%d" % k)
	for k in LIFT:
		names.append("lift%d" % k)
	var all := AudioStreamSynchronized.new()
	all.stream_count = names.size()
	for i in names.size():
		all.set_sync_stream(i, loop("%s_%s" % [pack, names[i]]))
		all.set_sync_stream_volume(i, LoopPlayer.SILENT)
	return all


static func loop(file: String) -> AudioStreamWAV:
	if not _kept.has(file):
		var sound := load("res://audio/engines/%s.wav" % file) as AudioStreamWAV
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_begin = 0
		sound.loop_end = roundi(sound.get_length() * sound.mix_rate) - OVER
		_kept[file] = sound
	return _kept[file]


## How loud each loop is at these revs, with the throttle this far open (0 to 1).
static func mix(pack: String, all: AudioStreamSynchronized, revs: float, pull: float) -> void:
	var p: Dictionary = PACKS[pack]
	var note := revs / REDLINE * float(p["top"])
	var idle := 1.0 - smoothstep(1100.0, 2300.0, revs)
	var on := sqrt(1.0 - idle * 0.85)
	_put(all, 0, sqrt(idle) * 0.9)
	_blend(all, 1, PULL, p["pull"], note, on * sqrt(pull))
	_blend(all, 1 + PULL, LIFT, p["lift"], note, on * sqrt(1.0 - pull) * 0.6)


static func _blend(all: AudioStreamSynchronized, first: int, count: int, span: Vector2, note: float, gain: float) -> void:
	var at := clampf(log(note / span.x) / log(span.y / span.x), 0.0, 1.0) * float(count - 1)
	for k in count:
		_put(all, first + k, gain * cos(clampf(absf(at - float(k)), 0.0, 1.0) * PI * 0.5))


static func _put(all: AudioStreamSynchronized, i: int, gain: float) -> void:
	all.set_sync_stream_volume(i, maxf(linear_to_db(maxf(gain, 0.0001)), LoopPlayer.SILENT))


static func speed(pack: String, revs: float) -> float:
	return clampf(revs / REDLINE * float(PACKS[pack]["top"]) / NOTE, 0.2, 3.0)
