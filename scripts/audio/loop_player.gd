class_name LoopPlayer
extends AudioStreamPlayer
## A sound that goes round and round while its loudness keeps changing: engines, tyres, rain, music.
##
## Set `loud`, never `volume_db`. Changing the volume of a playing sound makes Godot 4.4 throw away a record two drawn frames
## later, whether or not the sound thread has finished reading it (godotengine/godot pull request 126635), which can stop the
## game with a memory fault. Its 3D sounds do the same by themselves all the time. So each loop has a mixer channel of its own
## and that is turned up and down instead: it is only a number, and nothing is thrown away.
## It starts by itself when there is something to hear and rests when there is not.

const SILENT := -80.0
const FOLLOW := 45.0       # how quickly the loudness follows, so that there are no clicks
const REST_AFTER := 0.6    # seconds of silence before the loop stops running
const PAN := 0.6           # how far to one side a sound beside you goes

static var _spare: Array[int] = []

var loud := SILENT         # decibels, what the loop is to be heard at
var _now := 0.0            # as heard, 0 to 1
var _sent := INF
var _quiet := 0.0
var _channel := -1
var _panner: AudioEffectPanner


func _init(sound: AudioStream, group: StringName) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stream = sound
	# Channels are kept and used again, as taking one away would disturb the sound thread.
	if _spare.is_empty():
		_channel = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(_channel, "Loop%d" % _channel)
	else:
		_channel = _spare.pop_back()
		while AudioServer.get_bus_effect_count(_channel) > 0:
			AudioServer.remove_bus_effect(_channel, 0)
	AudioServer.set_bus_volume_db(_channel, SILENT)
	AudioServer.set_bus_send(_channel, group)
	bus = AudioServer.get_bus_name(_channel)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _channel >= 0:
		_spare.append(_channel)


func heard() -> bool:
	return _now > 0.002


## How strongly (0 to 1) a sound at `from` reaches the camera: full up to `near` metres away, gone at `reach`.
## It is also moved to the side it comes from.
func place(from: Vector3, camera: Camera3D, near: float, reach: float) -> float:
	if _panner == null:
		_panner = AudioEffectPanner.new()
		AudioServer.add_bus_effect(_channel, _panner)
	var to := from - camera.global_position
	var away := maxf(to.length(), 1.0)
	_panner.pan = clampf(to.dot(camera.global_basis.x) / away, -1.0, 1.0) * PAN
	return minf(near / away, 1.0) * maxf(1.0 - away / reach, 0.0)


func _process(delta: float) -> void:
	var want := db_to_linear(loud) if loud > SILENT else 0.0
	_quiet = 0.0 if want > 0.0002 or heard() else _quiet + delta
	if _quiet == 0.0 and not playing and stream != null:
		play()
	elif _quiet > REST_AFTER and playing:
		stop()
	_now = lerpf(_now, want, 1.0 - exp(-delta * FOLLOW))
	var db := maxf(linear_to_db(maxf(_now, 0.0001)), SILENT)
	if absf(db - _sent) > 0.05:
		_sent = db
		AudioServer.set_bus_volume_db(_channel, db)
