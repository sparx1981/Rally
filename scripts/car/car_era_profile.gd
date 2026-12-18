class_name CarEraProfile
extends RefCounted
## Era-based chassis, tyre and drivetrain tuning. A car's class ("1970s Group 4", "Modern Rally1" ...) picks one of four baseline
## presets, so a seventies car rolls, dives and lifts its inside wheel while a modern one stays flat and bites hard.
##
## All numbers are relative to the game's own units (the 1990s WRC preset matches how every car handled before eras existed):
##   spring       suspension stiffness, 1.0 = the old fixed spring
##   bump_damp / rebound_damp   damper rates when the wheel compresses / extends (old fixed values 14 / 20)
##   bump_stop    stiffness of the bump stop at the end of travel (old fixed value 420); low = a soft, progressive stop
##   arb          anti-roll bar stiffness, 0 = none (the two wheels of an axle move independently)
##   travel_scale suspension travel against the stage's base travel; the inside wheel leaves the road once the body has rolled
##                further than this travel allows ("max droop")
##   lift_roll    body roll (rad) at which the inside front wheel leaves the road and the body meets its bump stop; the inside
##                rear wheel follows once the roll reaches lift_rear times this, so a hard corner lifts one wheel and then two
##   com_h        centre of mass height in metres: raises weight transfer in corners, braking and acceleration
##   pitch_gain   how far the body dives and squats for a given weight shift
##   roll_freq / roll_zeta   natural frequency (rad/s) and damping ratio of the body's roll motion
##   grip_peak    peak tyre grip against the car's own grip stat
##   slip_peak    slip angle (rad) at which the tyre gives its peak force; beyond it grip falls to slip_tail by slip_far
##   slip_snap    <1 makes the fall-off after the peak abrupt, >1 gradual
##   load_exp     tyre load sensitivity: below 1 a heavily loaded tyre gives less than its share, so weight transfer costs grip
##   unload_knee  fraction of static wheel load below which grip collapses (earlier on old tyres)
##   aero         extra grip at top speed from downforce, growing with speed squared
##   diff_2wd / diff_awd   torque bias of the axle differential (1 = open: an unloaded wheel takes all the torque)
##   diff_preload fraction of an axle's total grip the differential can always send through, even with the inside wheel light or in the
##                air (a clutch-pack or active diff); 0 = a plain torque-bias diff that gives up as soon as one wheel does
##   corner_hold  share of the sideways-sliding speed scrub that full throttle cancels, so a powerful car keeps driving through a
##                power slide instead of bogging down
##   circle_relief how much of the drive force a tyre can carry without costing it cornering grip (traction-vectoring diffs and modern
##                tyres): 0 = a strict friction circle where full throttle leaves a driven axle no lateral grip
##   abs          0 none (hard braking locks the wheels and the car stops steering) .. 1 full

const CLASSIC := {
	"lift_roll": 0.085, "lift_rear": 1.18,
	"id": "1970s_Classic", "spring": 0.62, "bump_damp": 6.5, "rebound_damp": 8.5, "bump_stop": 170.0, "arb": 0.05,
	"travel_scale": 1.25, "com_h": 0.52, "pitch_gain": 1.9, "roll_freq": 5.0, "roll_zeta": 0.34,
	"grip_peak": 0.97, "slip_peak": 0.26, "slip_far": 0.70, "slip_tail": 0.86, "slip_snap": 1.7, "load_exp": 0.82, "unload_knee": 0.65,
	"aero": 0.0, "diff_2wd": 1.0, "diff_awd": 1.4, "abs": 0.0, "diff_preload": 0.0, "corner_hold": 0.0, "circle_relief": 0.0,
}
const GROUP_B := {
	"lift_roll": 0.11, "lift_rear": 1.12,
	"id": "1980s_GroupB", "spring": 0.85, "bump_damp": 10.0, "rebound_damp": 14.0, "bump_stop": 280.0, "arb": 0.5,
	"travel_scale": 1.1, "com_h": 0.46, "pitch_gain": 1.3, "roll_freq": 7.0, "roll_zeta": 0.5,
	"grip_peak": 0.99, "slip_peak": 0.20, "slip_far": 0.60, "slip_tail": 0.80, "slip_snap": 1.2, "load_exp": 0.88, "unload_knee": 0.5,
	"aero": 0.05, "diff_2wd": 1.5, "diff_awd": 2.2, "abs": 0.0, "diff_preload": 0.10, "corner_hold": 0.35, "circle_relief": 0.12,
}
const WRC := {
	"lift_roll": 0.16, "lift_rear": 1.08,
	"id": "1990s_WRC", "spring": 1.1, "bump_damp": 14.0, "rebound_damp": 20.0, "bump_stop": 420.0, "arb": 0.9,
	"travel_scale": 1.0, "com_h": 0.44, "pitch_gain": 1.0, "roll_freq": 9.0, "roll_zeta": 0.65,
	"grip_peak": 1.0, "slip_peak": 0.15, "slip_far": 0.50, "slip_tail": 0.72, "slip_snap": 0.9, "load_exp": 0.92, "unload_knee": 0.35,
	"aero": 0.12, "diff_2wd": 2.2, "diff_awd": 3.0, "abs": 0.5, "diff_preload": 0.20, "corner_hold": 0.6, "circle_relief": 0.26,
}
const MODERN := {
	"lift_roll": 0.22, "lift_rear": 1.0,
	"id": "2020s_Modern", "spring": 1.35, "bump_damp": 18.0, "rebound_damp": 25.0, "bump_stop": 600.0, "arb": 1.3,
	"travel_scale": 0.9, "com_h": 0.40, "pitch_gain": 0.75, "roll_freq": 11.0, "roll_zeta": 0.8,
	"grip_peak": 1.03, "slip_peak": 0.12, "slip_far": 0.45, "slip_tail": 0.62, "slip_snap": 0.6, "load_exp": 0.95, "unload_knee": 0.25,
	"aero": 0.20, "diff_2wd": 3.0, "diff_awd": 4.0, "abs": 1.0, "diff_preload": 0.32, "corner_hold": 0.85, "circle_relief": 0.42,
}
const PRESETS := {"1970s_Classic": CLASSIC, "1980s_GroupB": GROUP_B, "1990s_WRC": WRC, "2020s_Modern": MODERN}


## The preset a car's class belongs to. 1960s and 70s cars are Classic, the 80s Group B, the 90s WRC and the modern classes
## Modern; the 2000s sit between WRC and Modern. A car may name a preset directly with an "era" entry.
static func for_stats(stats: Dictionary) -> Dictionary:
	var named := str(stats.get("era", ""))
	if PRESETS.has(named):
		return resolve(PRESETS[named])
	var cls := str(stats.get("class", ""))
	var decade := 0
	if cls.length() >= 5 and cls.substr(4, 1) == "s" and cls.substr(0, 4).is_valid_int():
		decade = int(cls.substr(0, 4))
	if decade == 0:
		if cls.begins_with("Modern") or cls == "Concept":
			return resolve(MODERN)
		if cls == "Group S Prototype":
			return resolve(GROUP_B)
		return resolve(GROUP_B)   # off-road trucks, buggies, hill-climb specials: a middle-of-the-road chassis
	if decade <= 1970:
		return resolve(CLASSIC)
	if decade == 1980:
		return resolve(GROUP_B)
	if decade == 1990:
		return resolve(WRC)
	return resolve(blend(WRC, MODERN, 0.5))


static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key: String in a:
		out[key] = lerpf(float(a[key]), float(b[key]), t) if a[key] is float else (a[key] if t < 0.5 else b[key])
	return out


## Adds the values derived from the raw ones: the body's roll per unit of cornering force.
static func resolve(p: Dictionary) -> Dictionary:
	var out := p.duplicate()
	# Roll stiffness comes from the springs and the anti-roll bars together; the body rolls more with a higher centre of mass.
	out["roll_grad"] = 0.06 * (float(p.com_h) / 0.45) / (0.5 * float(p.spring) + 0.5 * float(p.arb) + 0.35)
	return out


## Tyre force available at a body slip angle: full up to the peak, then falling to slip_tail by slip_far.
static func slip_curve(p: Dictionary, angle: float) -> float:
	var peak: float = p.slip_peak
	if angle <= peak:
		return 1.0
	var t := smoothstep(peak, float(p.slip_far), angle)
	return lerpf(1.0, float(p.slip_tail), pow(t, float(p.slip_snap)))


## How much of a tyre's grip is left at this wheel load (1 = static share). Collapses quickly as the wheel unloads, and unloads
## earlier on old tyres; zero when the wheel has left the ground.
static func unload_factor(p: Dictionary, load_fraction: float) -> float:
	return smoothstep(0.0, float(p.unload_knee), load_fraction)


## Differential torque bias for a class and drive layout, as the catalog records it on each car.
static func diff_bias(cls: String, drive: String) -> float:
	var p := for_stats({"class": cls})
	return float(p.diff_awd if drive == "awd" else p.diff_2wd)
