class_name RivalEngines
extends Node
## The engines of the rivals nearest to the camera, each heard from the side it is on. More than two at once cannot be told
## apart, and every engine is nine loops to run.

const GROUP := &"rival_engines"
const TUNES: Array[float] = [0.985, 1.013]    # one voice for each
const GAIN := 0.29
const NEAR := 12.7
const REACH := 65.0
const CHOOSE_EVERY := 0.2     # seconds

var _voices: Array[EngineVoice] = []
var _cars: Array[Car] = []
var _wanted: Array[bool] = []    # whether the voice's car is still one of the nearest
var _choose_in := 0.0


func _ready() -> void:
	for tune in TUNES:
		var voice := EngineVoice.new(tune)
		add_child(voice)
		_voices.append(voice)
		_cars.append(null)
		_wanted.append(false)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var hush := camera == null or get_tree().paused
	_choose_in -= delta
	if _choose_in <= 0.0 and not hush:
		_choose_in = CHOOSE_EVERY
		_choose(camera.global_position)
	for i in _voices.size():
		var car: Car = _cars[i] if is_instance_valid(_cars[i]) else null
		if hush or car == null or not _wanted[i]:
			_voices[i].loud = LoopPlayer.SILENT
		else:
			_voices[i].run(delta, car.acoustic_rpm, car.throttle, GAIN * _voices[i].place(car.global_position, camera, NEAR, REACH))


## Gives the voices to the nearest cars. A voice only changes cars once the last one has died away.
func _choose(ear: Vector3) -> void:
	for i in _cars.size():
		if not is_instance_valid(_cars[i]):
			_cars[i] = null
	var nearest := _nearest(ear)
	for i in _voices.size():
		if not _cars[i] in nearest and not _voices[i].heard():
			_cars[i] = null
			for car in nearest:
				if car not in _cars:
					_cars[i] = car
					_voices[i].fit(Engines.of(car.stats))
					break
		_wanted[i] = _cars[i] in nearest


func _nearest(ear: Vector3) -> Array[Car]:
	var found: Array[Car] = []
	var rivals := get_tree().get_nodes_in_group(GROUP)
	for k in _voices.size():
		var best: Car = null
		var best_away := REACH
		for node in rivals:
			var car := node as Car
			if car in found:
				continue
			# A car that is being heard keeps its voice until another is clearly nearer.
			var away := car.global_position.distance_to(ear) * (0.8 if car in _cars else 1.0)
			if away < best_away:
				best_away = away
				best = car
		if best == null:
			break
		found.append(best)
	return found
