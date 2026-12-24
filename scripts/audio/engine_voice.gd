class_name EngineVoice
extends LoopPlayer
## One engine running: the player's, or a rival's.

var pack := ""
var _tune := 1.0         # a hair off the others, so that two of the same engine do not sound like one
var _time := 0.0


func _init(tune := 1.0) -> void:
	super(null, &"Engine")
	_tune = tune


func fit(wanted: String) -> void:
	if wanted != pack:
		pack = wanted
		stream = Engines.stream(pack)


## `pull` is how far the throttle is open, 0 to 1, and `gain` how loud it is flat out.
func run(delta: float, rpm: float, pull: float, gain: float) -> void:
	_time += delta
	var revs := maxf(rpm, Engines.IDLE)
	# No engine runs like a clock: it hunts a little, most when it is ticking over.
	var hunt := 1.0 + (0.006 + 0.02 * (1.0 - smoothstep(1000.0, 2500.0, revs))) * sin(_time * 7.3 + sin(_time * 3.1) * 2.0)
	Engines.mix(pack, stream as AudioStreamSynchronized, revs, pull)
	pitch_scale = Engines.speed(pack, revs * hunt * _tune)
	loud = linear_to_db(maxf(gain * lerpf(0.55, 1.0, pull) * lerpf(0.6, 1.0, smoothstep(1000.0, 6500.0, revs)), 0.0001))
