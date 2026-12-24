extends RefCounted
## The five concept cars' own bodywork: Apex the open-wheel needle, Halo the enclosed endurance car, Aurelia the finned biplane racer, Relay
## the round retro roadster and Wedge the folded-card blade. Metres, +Z nose, +X the driver's side. They share only the floor, the crew's
## tub and the wishbone mounts (see concept_coachwork.gd), so handling, damage and the cockpit fit all five.
## The same file builds the cars in Paper Racers.

const C := preload("res://scripts/car/coachwork.gd")
const DARK := Color("#20262b")
const CARBON := Color("#2c3136")
const STEEL := Color("#9ca8b0")
const CHROME := Color("#c9ced0")
const CREAM := Color("#e9e8db")
const LENS := Color("#f6f4e6")
const RED := Color("#df3025")
const I := Transform3D.IDENTITY

## What the rest of the car needs to know about each body. "exhaust": where it smokes. "brake": centre and size of the driver's-side tail
## lamp, and how far back it sits. "wing": the box the rear wing breaks off along, if there is one. "plate": the number plate. "number": the
## race number on the flank, and how far its face leans back. "lamps": the front lamps on the driver's side, as centre, tilt up, turn
## outwards, width and height; equal width and height is a round one.
const LAYOUT := {
	"concept_apex": {"exhaust": Vector3(0.0, 0.62, -2.42), "brake": Rect2(0.905, 0.99, 0.035, 0.20), "brake_z": -2.335,
		"wing": AABB(Vector3(-1.02, 1.02, -2.40), Vector3(2.04, 0.36, 0.62)), "plate": Vector3(0, 0.335, -2.335),
		"number": Vector3(0.922, 0.425, -0.45), "lean": 0.03, "beam": Vector3(0.27, 0.36, 2.30),
		"lamps": [[Vector3(0.27, 0.365, 2.262), 0.0, 0.0, 0.125, 0.125]]},
	"concept_halo": {"exhaust": Vector3(-0.30, 0.42, -2.42), "brake": Rect2(0.78, 0.66, 0.66, 0.045), "brake_z": -2.395,
		"wing": AABB(Vector3(-1.30, 1.00, -2.45), Vector3(2.60, 0.24, 0.56)), "plate": Vector3(0, 0.45, -2.40),
		"number": Vector3(1.250, 0.41, -0.05), "lean": 0.0, "beam": Vector3(0.98, 0.66, 2.10),
		"lamps": [[Vector3(0.985, 0.845, 2.105), 0.62, 0.14, 0.40, 0.20]]},
	"concept_aurelia": {"exhaust": Vector3(0.0, 0.44, -2.42), "brake": Rect2(0.52, 0.60, 0.13, 0.13), "brake_z": -2.352,
		"wing": AABB(Vector3(-1.10, 0.95, -2.46), Vector3(2.20, 0.60, 0.57)), "plate": Vector3(0, 0.275, -2.335),
		"number": Vector3(1.092, 0.56, -0.50), "lean": 0.04, "beam": Vector3(1.06, 0.60, 2.12),
		"lamps": [[Vector3(1.06, 0.858, 2.012), 0.72, 0.0, 0.30, 0.085], [Vector3(1.06, 0.774, 2.076), 0.56, 0.0, 0.30, 0.085],
			[Vector3(1.06, 0.672, 2.128), 0.38, 0.0, 0.30, 0.085]]},
	"concept_relay": {"exhaust": Vector3(-0.86, 0.33, -1.02), "brake": Rect2(1.06, 0.60, 0.13, 0.13), "brake_z": -2.678,
		"plate": Vector3(0, 0.262, -2.50),
		"number": Vector3(0.525, 0.722, -1.32), "lean": 0.74, "beam": Vector3(1.06, 0.58, 2.36),
		"lamps": [[Vector3(1.06, 0.575, 2.330), 0.10, 0.0, 0.27, 0.27]]},
	"concept_wedge": {"exhaust": Vector3(-0.20, 0.72, -2.34), "brake": Rect2(0.47, 0.60, 0.34, 0.05), "brake_z": -2.262,
		"wing": AABB(Vector3(-1.16, 0.96, -2.50), Vector3(2.32, 0.40, 0.66)), "plate": Vector3(0, 0.36, -2.335),
		"number": Vector3(1.078, 0.582, -0.38), "lean": 0.657, "beam": Vector3(0.62, 0.32, 2.36),
		"lamps": [[Vector3(0.46, 0.262, 2.335), 0.0, 0.0, 0.17, 0.055], [Vector3(0.68, 0.262, 2.335), 0.0, 0.0, 0.17, 0.055]]},
}


static func beams(style: String) -> PackedVector3Array:
	var at: Vector3 = LAYOUT[style].beam
	return PackedVector3Array([Vector3(-at.x, at.y, at.z), at])


## Where a wishbone or damper meets the body: inside the skin, so only the arm shows.
static func arm_mount(side: float, hub: Vector3, upper: bool, fore: float) -> Vector3:
	return Vector3(side * 0.22, hub.y + (0.03 if upper else -0.06), hub.z + fore)


static func panel(b: PaperKit.Builder, a: Vector3, c: Vector3, d: Vector3, e: Vector3, out: Vector3, colour: Color) -> void:
	C.panel(b, a, c, d, e, out, colour)


## A smooth hull through `stations` (z, height of the shoulder, half width, rise of the crown), each side of `x`. `power` 1 is an ellipse and
## less is boxier. The sides drop to `floor_y`, tucking in a little. `well` (front z, rear z) leaves the crown open for the crew.
static func hull(b: PaperKit.Builder, stations: Array, colour: Color, x := 0.0, floor_y := 0.24, power := 1.0, well := Vector2.ZERO, steps := 16) -> void:
	var rows: Array[PackedVector3Array] = []
	var fine := _smooth(stations)
	for s: Vector4 in fine:
		var row := PackedVector3Array([Vector3(x + s.z * 0.93, minf(floor_y, s.y), s.x)])
		for k in steps + 1:
			var angle := PI * k / steps
			var c := cos(angle)
			row.append(Vector3(x + s.z * signf(c) * pow(absf(c), power), s.y + s.w * pow(maxf(sin(angle), 0.0), power), s.x))
		row.append(Vector3(x - s.z * 0.93, minf(floor_y, s.y), s.x))
		rows.append(row)
	var open_from := roundi(steps * 0.25) + 1
	var open_to := steps - roundi(steps * 0.25) + 1
	for j in rows.size() - 1:
		var core := Vector3(x, (fine[j] as Vector4).y - 0.05, 0.0)
		var open := (fine[j] as Vector4).x <= well.x + 0.001 and (fine[j + 1] as Vector4).x >= well.y - 0.001
		for k in steps + 2:
			if open and k >= open_from and k < open_to:
				continue
			var mid := (rows[j][k] + rows[j + 1][k + 1]) * 0.5 - core
			panel(b, rows[j][k], rows[j + 1][k], rows[j + 1][k + 1], rows[j][k + 1], Vector3(mid.x, mid.y, 0.0), colour)
		if open:
			for k: int in [open_from, open_to]:   # the tub's inner walls
				var a := rows[j][k]
				var c := rows[j + 1][k]
				panel(b, a, c, Vector3(c.x, 0.33, c.z), Vector3(a.x, 0.33, a.z), Vector3(-signf(a.x), 0, 0), CARBON)
	for end: int in [0, rows.size() - 1]:   # closed ends
		var row := rows[end]
		var out := Vector3(0, 0, 1.0 if end == 0 else -1.0)
		for k in range(1, row.size() - 1):
			b.tri3(row[0], row[k], row[k + 1], out, PaperKit.lin(colour), PaperKit.lin(colour), PaperKit.lin(colour))
	if well != Vector2.ZERO:
		var wide: float = 0.60
		panel(b, Vector3(-wide, 0.33, well.x), Vector3(wide, 0.33, well.x), Vector3(wide, 0.33, well.y), Vector3(-wide, 0.33, well.y), Vector3.UP, DARK)
		for z: float in [well.x, well.y]:
			panel(b, Vector3(-0.42, 0.33, z), Vector3(0.42, 0.33, z), Vector3(0.42, 0.585, z), Vector3(-0.42, 0.585, z),
				Vector3(0, 0, signf(-z)), CARBON)


## A band painted along a rounded hull, so that it follows every curve: from `start` to `stop`, each (z, inner edge, outer edge).
static func band(b: PaperKit.Builder, stations: Array, side: float, start: Vector3, stop: Vector3, colour: Color, steps := 14) -> void:
	var fine := _smooth(stations)
	var last := PackedVector3Array()
	for j in steps + 1:
		var at := start.lerp(stop, float(j) / steps)
		var i := 0
		while i < fine.size() - 2 and at.x < (fine[i + 1] as Vector4).x:
			i += 1
		var a: Vector4 = fine[i]
		var s := a.lerp(fine[i + 1], clampf(inverse_lerp(a.x, (fine[i + 1] as Vector4).x, at.x), 0.0, 1.0))
		var row := PackedVector3Array()
		for x: float in [at.y, lerpf(at.y, at.z, 0.5), at.z]:
			row.append(Vector3(side * x, s.y + s.w * sqrt(maxf(1.0 - pow(x / s.z, 2.0), 0.0)) + 0.007, at.x))
		if j > 0:
			for k in 2:
				panel(b, last[k], row[k], row[k + 1], last[k + 1], Vector3(side * 0.3, 1, 0), colour)
		last = row


## Two extra stations between each pair, on a smooth curve through them all.
static func _smooth(stations: Array) -> Array:
	var out := []
	for j in stations.size() - 1:
		var a: Vector4 = stations[j]
		var e: Vector4 = stations[j + 1]
		var before: Vector4 = stations[maxi(j - 1, 0)]
		var after: Vector4 = stations[mini(j + 2, stations.size() - 1)]
		out.append(a)
		for t: float in [0.34, 0.67]:
			var p := a.cubic_interpolate(e, before, after, t)
			p.x = lerpf(a.x, e.x, t)
			out.append(p)
	out.append(stations[-1])
	return out


## A mudguard over one wheel. `stations` run from front to back: degrees round the axle (0 ahead, 90 on top), distance from it, inner edge,
## outer edge. `bulge` rounds the crown and `lip` is how far the outer face reaches down. Few `steps` give folded flats.
static func guard(b: PaperKit.Builder, side: float, axle: Vector2, stations: Array, bulge: float, lip: float, colour: Color, steps := 20) -> void:
	const ACROSS := 7
	var last := PackedVector3Array()
	var count := stations.size() - 1
	for j in steps + 1:
		var at := float(j) / steps * count
		var i := mini(floori(at), count - 1)
		var t := at - i
		var s: Vector4 = (stations[i] as Vector4).cubic_interpolate(stations[i + 1], stations[maxi(i - 1, 0)], stations[mini(i + 2, count)], t)
		var angle := deg_to_rad(s.x)
		var radial := Vector3(0, sin(angle), cos(angle))
		var hub := Vector3(0, axle.x, axle.y)
		var row := PackedVector3Array([hub + radial * (s.y - 0.055) + Vector3(side * s.z, 0, 0)])
		for k in ACROSS:
			var u := float(k) / (ACROSS - 1)
			row.append(hub + radial * (s.y + bulge * pow(sin(PI * u), 0.7)) + Vector3(side * lerpf(s.z, s.w, u), 0, 0))
		row.append(hub + radial * (s.y - lip) + Vector3(side * (s.w - 0.012), 0, 0))
		row.append(hub + radial * (s.y - lip) + Vector3(side * (s.w - 0.045), 0, 0))
		if j > 0:
			var out := (radial + Vector3(0, last[1].y - hub.y, last[1].z - hub.z).normalized()).normalized()
			for k in row.size() - 1:
				var lean := Vector3(-side, 0, 0) if k == 0 else (Vector3(side, 0, 0) if k == ACROSS else (-out if k > ACROSS else out))
				panel(b, last[k], row[k], row[k + 1], last[k + 1], lean, colour if k <= ACROSS else colour.darkened(0.45))
			# The dark underside.
			var inner_a := hub + (last[1] - hub) - out * 0.03
			var inner_b := hub + (row[1] - hub) - out * 0.03
			panel(b, inner_a, inner_b, row[ACROSS] - out * 0.03, last[ACROSS] - out * 0.03, -out, DARK)
		if j == 0 or j == steps:
			var face := Vector3(0, -cos(angle), sin(angle)) * (1.0 if j == 0 else -1.0)
			for k in range(1, row.size() - 1):
				b.tri3(row[0], row[k], row[k + 1], face, PaperKit.lin(colour.darkened(0.12)), PaperKit.lin(colour.darkened(0.12)), PaperKit.lin(colour.darkened(0.12)))
		last = row


## Folded flats between outlines, each a (z, points) pair; `points` run (x, y) from the middle or inner edge to the bottom outer edge.
static func folds(b: PaperKit.Builder, rings: Array, colour: Color, sides: Array) -> void:
	for side: float in sides:
		for j in rings.size() - 1:
			var a: PackedVector2Array = rings[j][1]
			var e: PackedVector2Array = rings[j + 1][1]
			var za: float = rings[j][0]
			var ze: float = rings[j + 1][0]
			for k in a.size() - 1:
				var run := a[k + 1] - a[k]
				var out := Vector3(-run.y * side, run.x, 0.0) if run.length() > 0.001 else Vector3.UP
				panel(b, Vector3(a[k].x * side, a[k].y, za), Vector3(e[k].x * side, e[k].y, ze), Vector3(e[k + 1].x * side, e[k + 1].y, ze),
					Vector3(a[k + 1].x * side, a[k + 1].y, za), out, colour.lightened(0.05) if k % 2 == 1 else colour)
		for end: int in [0, rings.size() - 1]:
			var p: PackedVector2Array = rings[end][1]
			var z: float = rings[end][0]
			var tint := PaperKit.lin(colour.darkened(0.12))
			for k in range(1, p.size() - 1):
				b.tri3(Vector3(p[0].x * side, p[-1].y, z), Vector3(p[k - 1].x * side, p[k - 1].y, z), Vector3(p[k].x * side, p[k].y, z),
					Vector3(0, 0, 1.0 if end == 0 else -1.0), tint, tint, tint)


## A flat piece standing along the car, cut to `outline` (z, y), `thick` wide.
static func fin(b: PaperKit.Builder, x: float, outline: PackedVector2Array, thick: float, colour: Color) -> void:
	b.card(outline, Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x, 0, 0)), colour, {"thick": thick, "edge": 0.010, "lip": 0.006})


## One aerofoil across the car: a curved plane with a pale upper face, an accent stripe and a small upright flap behind.
static func plane(b: PaperKit.Builder, half: float, at: Vector2, chord: float, tilt: float, colour: Color, trim: Color, rise := 0.0) -> void:
	const CUTS := 5
	for side: float in [-1.0, 1.0]:
		for k in CUTS:
			var t := float(k) / CUTS
			var u := float(k + 1) / CUTS
			var fore := Vector2(at.y + chord * (0.5 - t), at.x - tilt * chord * (0.5 - t) - 0.10 * chord * sin(PI * t))
			var aft := Vector2(at.y + chord * (0.5 - u), at.x - tilt * chord * (0.5 - u) - 0.10 * chord * sin(PI * u))
			for skin: float in [1.0, -1.0]:
				var h := 0.014 * skin
				panel(b, Vector3(0, fore.y + h, fore.x), Vector3(side * half, fore.y + h + rise, fore.x), Vector3(side * half, aft.y + h + rise, aft.x),
					Vector3(0, aft.y + h, aft.x), Vector3(0, skin, 0), (trim if k == 3 else colour) if skin > 0.0 else colour.darkened(0.35))
		var nose := Vector3(0, at.x - tilt * chord * 0.5, at.y + chord * 0.5)
		var heel := Vector3(0, at.x + tilt * chord * 0.5, at.y - chord * 0.5)
		var end := Vector3(side * half, rise, 0)
		panel(b, nose + Vector3.UP * 0.014, nose + end + Vector3.UP * 0.014, nose + end - Vector3.UP * 0.014, nose - Vector3.UP * 0.014, Vector3.BACK, colour)
		for face: float in [1.0, -1.0]:
			var off := Vector3(0, 0, face * 0.006)
			panel(b, heel + off - Vector3.UP * 0.014, heel + end + off - Vector3.UP * 0.014, heel + end + off + Vector3.UP * 0.040, heel + off + Vector3.UP * 0.040,
				Vector3(0, 0, face), trim)


## Dark slots across a sloping face, each with a folded paint lip in front.
static func slots(b: PaperKit.Builder, start: Vector3, step: Vector3, count: int, width: float, paint: Color) -> void:
	var slope := Basis(Vector3.RIGHT, atan2(-step.y, step.z) if step.z > 0.0 else atan2(step.y, -step.z))
	for k in count:
		var xf := Transform3D(slope, start + step * k)
		b.box(Vector3(0, 0.004, 0), Vector3(width, 0.010, step.length() * 0.42), xf, DARK)
		b.box(Vector3(0, 0.013, step.length() * 0.32), Vector3(width + 0.02, 0.008, step.length() * 0.30), xf, paint.lightened(0.08))


## A framed opening with upright vanes, facing `turn` round the vertical.
static func intake(b: PaperKit.Builder, at: Vector3, size: Vector2, turn: float, frame: Color, vanes: int, radius := 0.03, tilt := 0.0) -> void:
	var face := Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -tilt), at)
	b.card(PaperKit.rrect(size.x + 0.036, size.y + 0.036, minf(radius + 0.012, size.y * 0.5), 0, -(size.y + 0.036) * 0.5), face, frame, {"thick": 0.030, "edge": 0.008, "lip": 0.006})
	b.card(PaperKit.rrect(size.x, size.y, minf(radius, size.y * 0.49), 0, -size.y * 0.5), face.translated_local(Vector3(0, 0, 0.018)), DARK, {"thick": 0.004, "edge": 0.0, "lip": 0.0})
	for k in vanes:
		b.box(Vector3(size.x * ((k + 0.5) / vanes - 0.5) * 0.94, 0, 0.022), Vector3(0.008, size.y * 0.90, 0.012), face, STEEL.darkened(0.45))


## Each front lamp: a dark housing, a bright bowl and a lit bulb or strip. Photo mode and the car page lay a clear lens over it.
static func lamps(b: PaperKit.Builder, style: String) -> void:
	for lamp: Array in LAYOUT[style].lamps:
		for side: float in [-1.0, 1.0]:
			var face := lamp_face(lamp, side)
			var size := Vector2(lamp[3], lamp[4])
			if is_equal_approx(size.x, size.y):
				b.card(PaperKit.circle(size.x * 0.60, 0, 0, 20), face, DARK if style != "concept_relay" else CHROME, {"thick": 0.05, "edge": 0.012, "lip": 0.008})
				_bowl(b, face.translated_local(Vector3(0, 0, 0.027)), size.x * 0.5)
			else:
				b.card(PaperKit.rrect(size.x + 0.03, size.y + 0.03, size.y * 0.34, 0, -(size.y + 0.03) * 0.5), face, DARK, {"thick": 0.04, "edge": 0.008, "lip": 0.0})
				if size.y > 0.12:
					for k in 3:
						_bowl(b, face.translated_local(Vector3((k - 1) * side * size.x * 0.31, 0, 0.022)), size.y * (0.40 - 0.05 * k))
					b.box(Vector3(0, -size.y * 0.46, 0.026), Vector3(size.x * 0.9, 0.010, 0.008), face, LENS, Color(-1, 0, 0), true)
				else:
					b.box(Vector3(0, 0, 0.023), Vector3(size.x * 0.92, size.y * 0.74, 0.008), face, Color("#6d7378"))
					b.box(Vector3(0, 0, 0.029), Vector3(size.x * 0.84, size.y * 0.42, 0.010), face, LENS, Color(-1, 0, 0), true)


static func lamp_face(lamp: Array, side: float) -> Transform3D:
	var at: Vector3 = lamp[0]
	return Transform3D(Basis(Vector3.UP, side * float(lamp[2])) * Basis(Vector3.RIGHT, -float(lamp[1])), Vector3(at.x * side, at.y, at.z))


static func _bowl(b: PaperKit.Builder, face: Transform3D, radius: float) -> void:
	var light := PaperKit.lin(LENS, 0.0)
	var out := face.basis.z
	for k in 16:
		var u := Vector2.from_angle(TAU * k / 16.0) * radius
		var v := Vector2.from_angle(TAU * (k + 1) / 16.0) * radius
		var shade := STEEL.darkened(0.30).lerp(Color("#f4ead0"), 0.5 + 0.5 * sin(TAU * k / 16.0))
		panel(b, face * Vector3(u.x, u.y, 0.006), face * Vector3(v.x, v.y, 0.006), face * Vector3(v.x * 0.30, v.y * 0.30, 0.001), face * Vector3(u.x * 0.30, u.y * 0.30, 0.001), out, shade)
		b.tri3(face * Vector3(0, 0, 0.003), face * Vector3(u.x * 0.30, u.y * 0.30, 0.003), face * Vector3(v.x * 0.30, v.y * 0.30, 0.003), out, light, light, light)


## A round tail lamp: steel ring, red lens.
static func tail_round(b: PaperKit.Builder, at: Vector3, radius: float, colour: Color) -> void:
	var face := Transform3D(Basis(Vector3.UP, PI), at)
	b.card(PaperKit.circle(radius * 1.25, 0, 0, 18), face, CHROME, {"thick": 0.030, "edge": 0.006, "lip": 0.004})
	b.card(PaperKit.circle(radius, 0, 0, 18), face.translated_local(Vector3(0, 0, 0.018)), colour, {"thick": 0.010, "edge": 0.0, "lip": 0.0, "glow": true})


static func pipe(b: PaperKit.Builder, points: Array, radius: float, colour: Color) -> void:
	for j in points.size() - 1:
		C.rod(b, points[j], points[j + 1], radius, colour)


## Diffuser: a folded ramp and upright fences, on the part that comes away in a crash.
static func diffuser(rear: PaperKit.Builder, half: float, fences: int, z: float, colour: Color) -> void:
	panel(rear, Vector3(-half, 0.17, z + 0.42), Vector3(half, 0.17, z + 0.42), Vector3(half, 0.40, z), Vector3(-half, 0.40, z), Vector3(0, 1, -0.5), CARBON)
	panel(rear, Vector3(-half, 0.165, z + 0.42), Vector3(half, 0.165, z + 0.42), Vector3(half, 0.395, z), Vector3(-half, 0.395, z), Vector3(0, -1, 0.5), DARK)
	for k in fences:
		var x := lerpf(-half, half, float(k) / (fences - 1))
		fin(rear, x, PackedVector2Array([Vector2(z + 0.42, 0.15), Vector2(z + 0.42, 0.20), Vector2(z - 0.02, 0.42), Vector2(z - 0.04, 0.19)]), 0.016, colour if k in [0, fences - 1] else DARK)


static func build(b: PaperKit.Builder, front: PaperKit.Builder, rear: PaperKit.Builder, length: float, car: Dictionary) -> void:
	var paint: Color = car.body
	var accent: Color = car.accent
	var stripe: Color = car.stripe
	var tip := length * 0.5
	match str(car.style):
		"concept_apex": _apex(b, front, rear, tip, paint, accent, stripe)
		"concept_halo": _halo(b, front, rear, tip, paint, accent, stripe)
		"concept_aurelia": _aurelia(b, front, rear, tip, paint, accent, stripe)
		"concept_relay": _relay(b, front, rear, tip, paint, accent, stripe)
		"concept_wedge": _wedge(b, front, rear, tip, paint, accent, stripe)
	lamps(b, str(car.style))


# --- Apex: a needle nose, slim waist and bare wheels, like a hillclimb single-seater ----------------------------------------------------

static func _apex(b: PaperKit.Builder, front: PaperKit.Builder, rear: PaperKit.Builder, tip: float, paint: Color, accent: Color, stripe: Color) -> void:
	var tub := [Vector4(tip + 0.06, .315, .055, .035), Vector4(tip - .28, .33, .17, .085), Vector4(1.80, .36, .285, .115), Vector4(1.50, .39, .36, .13), Vector4(1.12, .44, .44, .125),
		Vector4(.52, .505, .565, .085), Vector4(-.10, .515, .60, .085), Vector4(-.76, .515, .56, .085), Vector4(-1.05, .515, .46, .10)]
	hull(b, tub, paint, 0.0, .24, 1.0, Vector2(.52, -.76))
	# The spine: engine cover falling to a thin tail, with a sharp crest.
	hull(b, [Vector4(-.98, .58, .40, .30), Vector4(-1.30, .55, .34, .33), Vector4(-1.78, .48, .22, .27), Vector4(-2.28, .43, .10, .15)], paint, 0.0, .30)
	fin(b, 0.0, PackedVector2Array([Vector2(-1.02, .84), Vector2(-1.12, .97), Vector2(-1.86, .80), Vector2(-1.92, .66)]), .022, accent)
	for side: float in [-1.0, 1.0]:
		# Slim pods set well back, open at the front.
		hull(b, [Vector4(.22, .47, .125, .12), Vector4(-.10, .47, .175, .15), Vector4(-.62, .46, .175, .15), Vector4(-1.12, .42, .085, .09)], paint, side * .735, .26, .72, Vector2.ZERO, 12)
		intake(b, Vector3(side * .735, .475, .235), Vector2(.21, .17), 0.0, accent, 4, .05)
		slots(b, Vector3(side * .735, .600, -.40), Vector3(0, -.006, -.075), 5, .16, paint)
		# Turning vanes in the gap ahead of the pods.
		for k in 3:
			fin(b, side * (.70 + k * .085), PackedVector2Array([Vector2(.62 - k * .05, .22), Vector2(.56 - k * .05, .40 - k * .05), Vector2(.40 - k * .05, .43 - k * .05), Vector2(.34 - k * .05, .22)]), .014, DARK if k < 2 else accent)
		b.box(Vector3(side * .80, .225, -.25), Vector3(.46, .026, 2.05), I, CARBON)
		b.box(Vector3(side * 1.02, .245, -.25), Vector3(.018, .060, 1.90), I, stripe)
		# Pinstripe from the nose to the canopy.
		band(b, tub, side, Vector3(tip - .02, .022, .045), Vector3(1.10, .165, .215), stripe)
		band(b, tub, side, Vector3(1.62, .215, .232), Vector3(1.10, .235, .252), DARK)
		# Exposed exhausts sweep out of the waist and meet in one central pipe.
		pipe(b, [Vector3(side * .34, .52, -1.22), Vector3(side * .36, .47, -1.62), Vector3(side * .20, .55, -2.02), Vector3(0, .62, -2.22)], .045, STEEL)
		# Rear wing: planted on two swan necks that hang it from above.
		pipe(b, [Vector3(side * .12, .62, -1.72), Vector3(side * .17, 1.10, -1.80), Vector3(side * .18, 1.32, -1.95), Vector3(side * .18, 1.29, -2.08), Vector3(side * .18, 1.20, -2.10)], .021, DARK)
		fin(b, side * .905, PackedVector2Array([Vector2(-1.80, 1.06), Vector2(-1.84, 1.30), Vector2(-2.36, 1.36), Vector2(-2.38, 1.12), Vector2(-2.28, .84), Vector2(-2.12, .84)]), .020, paint)
		b.box(Vector3(side * .905, .99, -2.330), Vector3(.034, .20, .022), I, RED, Color(-1, 0, 0), true)
		# Front wing: main plane, two flaps each side and a curled end plate, all hung from the nose.
		for k in 2:
			var hinge := Transform3D(Basis(Vector3.RIGHT, .26 + k * .20), Vector3(side * (.66 - k * .02), .235 + k * .055, tip - .22 - k * .12))
			front.box(Vector3.ZERO, Vector3(.74 - k * .10, .016, .15), hinge, paint if k == 0 else accent)
		fin(front, side * 1.045, PackedVector2Array([Vector2(tip + .10, .15), Vector2(tip + .06, .30), Vector2(tip - .28, .40), Vector2(tip - .46, .36), Vector2(tip - .46, .15)]), .020, paint)
		front.box(Vector3(side * 1.045, .200, tip - .18), Vector3(.030, .034, .50), I, stripe)
		front.box(Vector3(side * .10, .255, tip - .06), Vector3(.020, .14, .20), I, DARK)
		pipe(b, [Vector3(side * .12, .35, tip - .10), Vector3(side * .27, .365, tip - .10)], .020, DARK)
	front.box(Vector3(0, .185, tip - .08), Vector3(2.08, .024, .30), I, CARBON)
	plane(b, .90, Vector2(1.17, -2.09), .44, .16, paint, accent)
	b.card(PaperKit.circle(.068, 0, 0, 16), Transform3D(Basis(Vector3.UP, PI), Vector3(0, .62, -2.30)), STEEL, {"thick": .16, "edge": .008, "lip": .0})
	b.card(PaperKit.circle(.050, 0, 0, 16), Transform3D(Basis(Vector3.UP, PI), Vector3(0, .62, -2.385)), DARK, {"thick": .006, "edge": .0, "lip": .0})
	diffuser(rear, .52, 5, -2.30, accent)
	# The single upright rain lamp of an open-wheel racer.
	rear.box(Vector3(0, .475, -2.315), Vector3(.095, .16, .030), I, DARK)
	rear.box(Vector3(0, .475, -2.333), Vector3(.062, .125, .014), I, RED, Color(-1, 0, 0), true)


# --- Halo: every wheel enclosed, low and wide, like a Le Mans prototype ------------------------------------------------------------------

static func _halo(b: PaperKit.Builder, front: PaperKit.Builder, rear: PaperKit.Builder, tip: float, paint: Color, accent: Color, stripe: Color) -> void:
	hull(b, [Vector4(tip - .02, .27, .52, .07), Vector4(tip - .32, .31, .56, .13), Vector4(1.45, .38, .56, .15), Vector4(.95, .47, .58, .12),
		Vector4(.52, .51, .60, .085), Vector4(-.10, .515, .62, .085), Vector4(-.76, .52, .62, .10), Vector4(-1.05, .56, .60, .16)], paint, 0.0, .20, .70, Vector2(.52, -.76))
	hull(b, [Vector4(-.98, .60, .60, .26), Vector4(-1.45, .60, .62, .24), Vector4(-2.02, .57, .62, .18), Vector4(-2.36, .54, .62, .13)], paint, 0.0, .30, .62)
	slots(b, Vector3(0, .862, -1.16), Vector3(0, -.012, -.095), 8, .62, paint)
	# A cream sash over the nose, edged in the stripe colour.
	for side: float in [-1.0, 1.0]:
		var line := [Vector2(.352, tip - .06), Vector2(.452, tip - .34), Vector2(.538, 1.45), Vector2(.597, .96)]
		for j in 3:
			var p: Vector2 = line[j]
			var q: Vector2 = line[j + 1]
			panel(b, Vector3(0, p.x, p.y), Vector3(0, q.x, q.y), Vector3(side * .13, q.x, q.y), Vector3(side * .13, p.x, p.y), Vector3.UP, accent)
			panel(b, Vector3(side * .15, p.x, p.y), Vector3(side * .15, q.x, q.y), Vector3(side * .18, q.x - .001, q.y), Vector3(side * .18, p.x - .001, p.y), Vector3.UP, stripe)
		guard(b, side, Vector2(.43, 1.525), [Vector4(-19, .80, .60, 1.22), Vector4(12, .70, .60, 1.29), Vector4(45, .625, .62, 1.32), Vector4(90, .565, .64, 1.33),
			Vector4(135, .64, .62, 1.32), Vector4(176, .86, .58, 1.28)], .040, .19, paint)
		guard(b, side, Vector2(.43, -1.525), [Vector4(4, .84, .58, 1.28), Vector4(45, .68, .60, 1.33), Vector4(90, .585, .60, 1.345), Vector4(135, .665, .60, 1.33),
			Vector4(172, .87, .60, 1.30), Vector4(190, .885, .60, 1.27)], .045, .24, paint)
		# The door: a waisted flank between the two haunches, with an intake cut into its shoulder.
		hull(b, [Vector4(.86, .42, .33, .10), Vector4(.40, .44, .31, .12), Vector4(-.15, .47, .31, .14), Vector4(-.80, .50, .34, .14)], paint, side * .93, .19, .55, Vector2.ZERO, 12)
		intake(b, Vector3(side * .93, .640, -.60), Vector2(.36, .10), 0.0, accent, 5, .04, .55)
		b.box(Vector3(side * 1.262, .215, .02), Vector3(.030, .050, 1.62), I, accent)
		# Vents over the front wheels let the arch breathe.
		slots(b, Vector3(side * .99, 1.036, 1.60), Vector3(0, -.002, -.062), 5, .36, paint)
		# The low wing stands on the haunches.
		fin(b, side * 1.255, PackedVector2Array([Vector2(-1.86, .92), Vector2(-1.94, 1.19), Vector2(-2.42, 1.21), Vector2(-2.44, 1.02), Vector2(-2.34, .60), Vector2(-2.10, .82)]), .026, paint)
		pipe(b, [Vector3(side * .30, .42, -2.10), Vector3(side * .30, .42, -2.41)], .062, STEEL)
		pipe(b, [Vector3(side * .30, .42, -2.36), Vector3(side * .30, .42, -2.415)], .048, DARK)
		rear.box(Vector3(side * .78, .66, -2.375), Vector3(.74, .080, .030), I, DARK)
		rear.box(Vector3(side * .78, .66, -2.393), Vector3(.68, .036, .014), I, RED, Color(-1, 0, 0), true)
		front.box(Vector3(side * .98, .262, tip + .055), Vector3(.030, .17, .30), I, accent)
	rear.box(Vector3(0, .66, -2.372), Vector3(.86, .022, .020), I, RED, Color(-1, 0, 0), true)
	plane(b, 1.245, Vector2(1.10, -2.16), .40, .10, paint, stripe)
	front.box(Vector3(0, .165, tip - .02), Vector3(2.44, .030, .42), I, CARBON)
	front.box(Vector3(0, .182, tip + .180), Vector3(2.40, .012, .022), I, accent)
	intake(front, Vector3(0, .268, tip + .010), Vector2(.86, .12), 0.0, paint, 12, .05)
	diffuser(rear, .86, 7, -2.36, accent)


# --- Aurelia: tall fin, two wings and louvred arches, like a time-attack racer -----------------------------------------------------------

static func _aurelia(b: PaperKit.Builder, front: PaperKit.Builder, rear: PaperKit.Builder, tip: float, paint: Color, accent: Color, stripe: Color) -> void:
	hull(b, [Vector4(tip, .27, .36, .045), Vector4(tip - .28, .31, .40, .10), Vector4(1.50, .37, .42, .15), Vector4(1.02, .46, .50, .125),
		Vector4(.52, .51, .59, .085), Vector4(-.10, .515, .62, .085), Vector4(-.76, .515, .60, .085), Vector4(-1.05, .53, .52, .12)], paint, 0.0, .22, .80, Vector2(.52, -.76))
	hull(b, [Vector4(-.98, .60, .46, .27), Vector4(-1.42, .57, .42, .29), Vector4(-1.95, .52, .36, .22), Vector4(-2.30, .48, .30, .15)], paint, 0.0, .28, .80)
	# A twin-nostril nose with a raised centre rib.
	fin(b, 0.0, PackedVector2Array([Vector2(tip - .10, .33), Vector2(tip - .34, .435), Vector2(1.50, .545), Vector2(.98, .605), Vector2(.98, .55), Vector2(tip - .10, .29)]), .050, stripe)
	# Roof scoop feeding the engine, and the fin that runs back from it to the wing.
	hull(b, [Vector4(-.14, 1.225, .155, .13), Vector4(-.42, 1.23, .15, .13), Vector4(-.82, 1.10, .11, .15), Vector4(-1.25, .90, .055, .13)], paint, 0.0, 1.13, .70, Vector2.ZERO, 12)
	intake(b, Vector3(0, 1.268, -.128), Vector2(.23, .115), 0.0, accent, 2, .05)
	fin(b, 0.0, PackedVector2Array([Vector2(-.62, 1.28), Vector2(-.98, 1.40), Vector2(-1.72, 1.47), Vector2(-2.18, 1.47), Vector2(-2.26, .98), Vector2(-2.24, .62), Vector2(-1.30, .82), Vector2(-.80, 1.10)]), .030, accent)
	for side: float in [-1.0, 1.0]:
		guard(b, side, Vector2(.43, 1.525), [Vector4(4, .60, .80, 1.31), Vector4(40, .575, .80, 1.325), Vector4(90, .56, .80, 1.33), Vector4(135, .575, .80, 1.32), Vector4(163, .64, .82, 1.27)], .028, .09, paint)
		slots(b, Vector3(side * 1.06, 1.012, 1.70), Vector3(0, .004, -.070), 6, .34, paint)
		guard(b, side, Vector2(.43, -1.525), [Vector4(14, .72, .80, 1.24), Vector4(48, .605, .80, 1.31), Vector4(90, .565, .80, 1.33), Vector4(140, .60, .80, 1.31), Vector4(172, .76, .80, 1.24)], .028, .09, paint)
		# Two canards on each front arch, one above the other.
		for k in 2:
			b.box(Vector3.ZERO, Vector3(.16, .014, .24), Transform3D(Basis(Vector3.BACK, side * .20) * Basis(Vector3.RIGHT, .30), Vector3(side * 1.36, .50 + k * .15, 2.11 - k * .05)), DARK if k == 0 else accent)
		# Deep pods with a tall mouth, undercut below.
		hull(b, [Vector4(.58, .55, .20, .13), Vector4(.20, .55, .26, .17), Vector4(-.40, .56, .28, .19), Vector4(-1.02, .58, .25, .17)], paint, side * .80, .40, .60, Vector2.ZERO, 12)
		hull(b, [Vector4(.50, .38, .12, .06), Vector4(-.20, .39, .17, .06), Vector4(-1.02, .40, .20, .06)], CARBON, side * .74, .22, .60, Vector2.ZERO, 8)
		intake(b, Vector3(side * .80, .545, .592), Vector2(.30, .20), 0.0, accent, 3, .04)
		for k in 4:   # gills behind the front wheel
			b.box(Vector3(side * 1.066, .60, -.02 - k * .075), Vector3(.018, .16 - k * .018, .030), Transform3D.IDENTITY, DARK)
		b.box(Vector3(side * .98, .205, -.25), Vector3(.26, .026, 1.72), I, CARBON)
		b.box(Vector3(side * 1.105, .235, -.25), Vector3(.016, .075, 1.62), I, stripe)
		# Two wings, one above the other, between tall plates.
		fin(b, side * 1.045, PackedVector2Array([Vector2(-1.90, .90), Vector2(-1.96, 1.46), Vector2(-2.40, 1.52), Vector2(-2.42, 1.10), Vector2(-2.30, .74), Vector2(-2.08, .74)]), .024, paint)
		b.box(Vector3(side * 1.045, 1.20, -2.16), Vector3(.034, .055, .44), I, stripe)
		pipe(b, [Vector3(side * .34, .68, -1.98), Vector3(side * .36, .99, -2.10)], .022, DARK)
		for k in 2:
			tail_round(rear, Vector3(side * (.52 + k * .205), .60, -2.335), .065, RED if k == 0 else Color("#e88a30"))
		front.box(Vector3(side * .60, .225, tip - .10), Vector3(.62, .016, .20), Transform3D(Basis(Vector3.RIGHT, .16), Vector3.ZERO).translated(Vector3(0, .34, .02)), accent)
		fin(front, side * 1.03, PackedVector2Array([Vector2(tip + .10, .14), Vector2(tip + .08, .27), Vector2(tip - .34, .36), Vector2(tip - .34, .14)]), .020, paint)
		intake(front, Vector3(side * .19, .262, tip + .016), Vector2(.25, .085), 0.0, stripe, 4, .04)
	rear.box(Vector3(0, .60, -2.305), Vector3(1.66, .19, .030), I, CARBON)
	plane(b, 1.035, Vector2(1.00, -2.14), .36, .20, paint, accent)
	plane(b, 1.035, Vector2(1.38, -2.18), .40, .10, paint, stripe)
	front.box(Vector3(0, .150, tip - .02), Vector3(2.04, .026, .40), I, CARBON)
	pipe(b, [Vector3(0, .44, -2.10), Vector3(0, .44, -2.40)], .085, STEEL)
	pipe(b, [Vector3(0, .44, -2.36), Vector3(0, .44, -2.405)], .068, DARK)
	diffuser(rear, .74, 7, -2.32, stripe)


# --- Relay: round wings, chrome lamps and side pipes, like a sixties road racer ----------------------------------------------------------

static func _relay(b: PaperKit.Builder, front: PaperKit.Builder, rear: PaperKit.Builder, tip: float, paint: Color, accent: Color, stripe: Color) -> void:
	hull(b, [Vector4(tip + .02, .36, .36, .125), Vector4(tip - .12, .36, .46, .185), Vector4(tip - .55, .37, .53, .235), Vector4(1.42, .41, .55, .215), Vector4(.98, .46, .57, .155),
		Vector4(.52, .505, .60, .090), Vector4(-.10, .515, .62, .085), Vector4(-.76, .52, .61, .10), Vector4(-1.05, .53, .60, .24)], paint, 0.0, .23, 1.0, Vector2(.52, -.76))
	# The long rounded tail, drawn out to a point.
	hull(b, [Vector4(-.98, .54, .60, .33), Vector4(-1.45, .52, .57, .355), Vector4(-1.95, .48, .46, .315), Vector4(-2.32, .45, .30, .23), Vector4(-2.55, .44, .14, .115)], paint, 0.0, .34)
	var mouth := Transform3D(Basis(), Vector3(0, .385, tip + .024))
	b.card(PaperKit.scaled(PaperKit.circle(.36, 0, 0, 28), 1.0, Vector2.ZERO), Transform3D(Basis.from_scale(Vector3(1, .32, 1)), mouth.origin), CHROME, {"thick": .040, "edge": .012, "lip": .008})
	b.card(PaperKit.circle(.32, 0, 0, 28), Transform3D(Basis.from_scale(Vector3(1, .28, 1)), mouth.origin + Vector3(0, 0, .022)), DARK, {"thick": .004, "edge": .0, "lip": .0})
	for k in 11:
		var x := (k - 5) * .056
		b.box(Vector3(x, .385, tip + .050), Vector3(.010, .17 * sqrt(maxf(1.0 - pow(x / .33, 2.0), .05)), .012), I, CHROME.darkened(.15))
	b.card(PaperKit.circle(.050, 0, 0, 18), mouth.translated_local(Vector3(0, 0, .036)), stripe, {"thick": .014, "edge": .006, "lip": .004})
	# Twin stripes and the race roundel, printed on the bonnet.
	for side: float in [-1.0, 1.0]:
		var line := [Vector2(.536, tip - .13), Vector2(.612, tip - .55), Vector2(.634, 1.42), Vector2(.622, 1.00)]
		for j in 3:
			var p: Vector2 = line[j]
			var q: Vector2 = line[j + 1]
			panel(b, Vector3(side * .045, p.x, p.y), Vector3(side * .045, q.x, q.y), Vector3(side * .125, q.x - .004, q.y), Vector3(side * .125, p.x - .006, p.y), Vector3.UP, accent)
		var tail := [Vector2(.884, -1.02), Vector2(.888, -1.45), Vector2(.807, -1.95), Vector2(.690, -2.31)]
		for j in 3:
			var p: Vector2 = tail[j]
			var q: Vector2 = tail[j + 1]
			panel(b, Vector3(side * .045, p.x, p.y), Vector3(side * .045, q.x, q.y), Vector3(side * .115, q.x - .008, q.y), Vector3(side * .115, p.x - .003, p.y), Vector3.UP, accent)
		# Leather straps hold the bonnet down.
		for k in 9:
			var a := PI * (.5 + side * (.06 + k * .042))
			var e := PI * (.5 + side * (.06 + (k + 1) * .042))
			var u := Vector3(-cos(a) * .558, .403 + sin(a) * .230, 1.62)
			var v := Vector3(-cos(e) * .558, .403 + sin(e) * .230, 1.62)
			panel(b, u, v, v - Vector3(0, 0, .035), u - Vector3(0, 0, .035), Vector3(-cos(a), sin(a), 0), Color("#6b4428"))
		# Teardrop wings, front and rear, standing clear of the body.
		guard(b, side, Vector2(.43, 1.65), [Vector4(-12, .56, .90, 1.22), Vector4(14, .60, .85, 1.27), Vector4(50, .575, .83, 1.29), Vector4(90, .545, .83, 1.29),
			Vector4(135, .64, .85, 1.27), Vector4(171, 1.00, .93, 1.19)], .075, .05, paint)
		guard(b, side, Vector2(.43, -1.65), [Vector4(9, 1.00, .92, 1.18), Vector4(45, .655, .85, 1.27), Vector4(90, .555, .83, 1.29), Vector4(130, .625, .83, 1.28),
			Vector4(165, .89, .88, 1.22), Vector4(184, .955, .92, 1.19)], .075, .05, paint)
		for zsign: float in [-1.0, 1.0]:   # stays between wing and body
			pipe(b, [Vector3(side * .50, .56, zsign * 1.65), Vector3(side * .86, .90, zsign * 1.65)], .018, CHROME)
		# Four pipes out of the flank into one long silencer with a pierced guard.
		for k in 4:
			pipe(b, [Vector3(side * .58, .54, .34 - k * .13), Vector3(side * .74, .50, .30 - k * .13), Vector3(side * .84, .36, .14 - k * .13)], .026, CHROME)
		pipe(b, [Vector3(side * .86, .33, .20), Vector3(side * .86, .33, -.92)], .058, STEEL)
		pipe(b, [Vector3(side * .86, .33, -.88), Vector3(side * .86, .33, -1.00)], .044, DARK)
		for k in 9:
			b.box(Vector3(side * .922, .345, .06 - k * .095), Vector3(.014, .058, .052), I, CHROME)
		b.box(Vector3(side * .80, .235, -.20), Vector3(.40, .030, 1.36), I, DARK)
		# Fins on the rear wings, each ending in two round lamps.
		fin(b, side * 1.06, PackedVector2Array([Vector2(-1.72, .99), Vector2(-2.44, 1.10), Vector2(-2.60, 1.03), Vector2(-2.60, .66), Vector2(-2.30, .74)]), .034, paint)
		tail_round(b, Vector3(side * 1.06, .60, -2.656), .065, RED)
		tail_round(b, Vector3(side * 1.06, .435, -2.686), .046, Color("#e88a30"))
		front.box(Vector3(side * .60, .235, tip - .08), Vector3(.62, .040, .07), I, CHROME)
		front.box(Vector3(side * .30, .265, tip + .010), Vector3(.045, .16, .050), I, CHROME)
		rear.box(Vector3(side * .30, .335, -2.445), Vector3(.62, .045, .06), I, CHROME)
	front.box(Vector3(0, .235, tip - .045), Vector3(.62, .040, .07), I, CHROME)
	# The filler cap, behind the driver's shoulder.
	b.card(PaperKit.circle(.070, 0, 0, 18), Transform3D(Basis(Vector3.RIGHT, -PI * .5), Vector3(.26, .850, -1.22)), CHROME, {"thick": .034, "edge": .010, "lip": .006})


# --- Wedge: flat folded card, a full-width light bar and the engine on show --------------------------------------------------------------

static func _wedge(b: PaperKit.Builder, front: PaperKit.Builder, rear: PaperKit.Builder, tip: float, paint: Color, accent: Color, stripe: Color) -> void:
	# The nose is one wide blade that steps in ahead of the wheels.
	folds(front, [[tip + .02, PackedVector2Array([Vector2(0, .300), Vector2(.98, .300), Vector2(1.00, .285), Vector2(1.00, .215)])],
		[tip - .30, PackedVector2Array([Vector2(0, .352), Vector2(.94, .352), Vector2(1.04, .310), Vector2(1.04, .215)])]], paint, [-1.0, 1.0])
	folds(b, [[tip - .28, PackedVector2Array([Vector2(0, .352), Vector2(.40, .352), Vector2(.50, .29), Vector2(.50, .22)])],
		[1.12, PackedVector2Array([Vector2(0, .515), Vector2(.36, .515), Vector2(.54, .40), Vector2(.54, .22)])],
		[.52, PackedVector2Array([Vector2(0, .585), Vector2(.44, .585), Vector2(.66, .47), Vector2(.66, .22)])]], paint, [-1.0, 1.0])
	folds(b, [[-.76, PackedVector2Array([Vector2(0, .60), Vector2(.44, .60), Vector2(.68, .48), Vector2(.68, .22)])],
		[-1.02, PackedVector2Array([Vector2(0, .72), Vector2(.36, .72), Vector2(.62, .56), Vector2(.62, .22)])]], paint, [-1.0, 1.0])
	for side: float in [-1.0, 1.0]:
		# The tub's shoulders either side of the crew.
		panel(b, Vector3(side * .44, .585, .52), Vector3(side * .44, .60, -.76), Vector3(side * .68, .48, -.76), Vector3(side * .66, .47, .52), Vector3(side, 1, 0), paint)
		panel(b, Vector3(side * .44, .585, .52), Vector3(side * .44, .60, -.76), Vector3(side * .44, .33, -.76), Vector3(side * .44, .33, .52), Vector3(-side, 0, 0), CARBON)
		# Arrow-shaped pods with a raked mouth.
		folds(b, [[.60, PackedVector2Array([Vector2(.62, .44), Vector2(.80, .44), Vector2(.88, .36), Vector2(.88, .20)])],
			[.10, PackedVector2Array([Vector2(.62, .62), Vector2(1.00, .62), Vector2(1.13, .46), Vector2(1.10, .20)])],
			[-.70, PackedVector2Array([Vector2(.62, .68), Vector2(1.00, .68), Vector2(1.14, .50), Vector2(1.11, .20)])],
			[-1.00, PackedVector2Array([Vector2(.58, .60), Vector2(.84, .60), Vector2(.94, .44), Vector2(.92, .20)])]], paint, [side])
		b.box(Vector3.ZERO, Vector3(.26, .012, .30), Transform3D(Basis(Vector3.RIGHT, .345), Vector3(side * .78, .545, .335)), DARK)
		for k in 3:
			b.box(Vector3(0, .010, -.10 + k * .10), Vector3(.28, .014, .022), Transform3D(Basis(Vector3.RIGHT, .345), Vector3(side * .78, .545, .335)), accent)
		panel(b, Vector3(side * 1.128, .40, .06), Vector3(side * 1.142, .33, -.72), Vector3(side * 1.128, .27, -.72), Vector3(side * 1.112, .33, .06), Vector3(side, 0, 0), accent)
		# A chevron on the nose, cut from two colours.
		panel(b, Vector3(0, .420, 1.72), Vector3(0, .392, 1.90), Vector3(side * .385, .490, 1.26), Vector3(side * .385, .512, 1.13), Vector3.UP, accent)
		panel(b, Vector3(0, .385, 1.95), Vector3(0, .374, 2.02), Vector3(side * .385, .474, 1.36), Vector3(side * .385, .483, 1.31), Vector3.UP, stripe)
		# Folded blades over the front wheels; the rear wheels stay bare.
		guard(b, side, Vector2(.43, 1.525), [Vector4(28, .60, .80, 1.29), Vector4(66, .575, .80, 1.31), Vector4(112, .585, .80, 1.31), Vector4(158, .72, .84, 1.24)], .0, .10, paint, 4)
		b.box(Vector3(side * 1.05, 1.012, 1.51), Vector3(.10, .010, .34), I, accent)
		pipe(b, [Vector3(side * .50, .50, 1.30), Vector3(side * .84, .88, 1.36)], .020, DARK)
		# Engine bay: a tube frame round a block with open trumpets and two turbos.
		var hoop := [Vector3(side * .52, .62, -.98), Vector3(side * .46, .90, -1.30), Vector3(side * .44, .80, -1.95), Vector3(side * .42, .46, -2.22)]
		pipe(b, hoop, .030, accent)
		pipe(b, [Vector3(side * .52, .34, -1.00), Vector3(side * .42, .36, -2.22)], .030, accent)
		pipe(b, [Vector3(side * .46, .90, -1.30), Vector3(side * .47, .35, -1.62), Vector3(side * .44, .80, -1.95)], .022, accent)
		pipe(b, [Vector3(side * .45, .86, -1.55), Vector3(-side * .45, .86, -1.55)], .022, accent)
		for k in 4:
			var stack := Vector3(side * .115, .80, -1.20 - k * .135)
			pipe(b, [stack, stack + Vector3(side * .02, .13, 0)], .040, CHROME)
			b.card(PaperKit.circle(.052, 0, 0, 12), Transform3D(Basis(Vector3.RIGHT, -PI * .5), stack + Vector3(side * .02, .135, 0)), DARK, {"thick": .010, "edge": .004, "lip": .004})
			pipe(b, [Vector3(side * .23, .62, -1.20 - k * .135), Vector3(side * .36, .56, -1.26 - k * .135), Vector3(side * .37, .54, -1.80)], .024, Color("#8d6a4c"))
		b.card(PaperKit.circle(.120, 0, 0, 20), Transform3D(Basis(Vector3.UP, side * PI * .5), Vector3(side * .37, .57, -1.86)), STEEL, {"thick": .10, "edge": .020, "lip": .010})
		b.card(PaperKit.circle(.060, 0, 0, 16), Transform3D(Basis(Vector3.UP, side * PI * .5), Vector3(side * .425, .57, -1.86)), DARK, {"thick": .014, "edge": .004, "lip": .0})
		pipe(b, [Vector3(side * .30, .62, -1.92), Vector3(side * .20, .72, -2.08), Vector3(side * .20, .72, -2.32)], .062, STEEL)
		pipe(b, [Vector3(side * .20, .72, -2.28), Vector3(side * .20, .72, -2.33)], .048, DARK)
		# The wing dips in the middle and its end plates lean back.
		pipe(b, [Vector3(side * .44, .82, -1.92), Vector3(side * .46, 1.07, -2.10)], .026, DARK)
		pipe(b, [Vector3(side * .42, .50, -2.20), Vector3(side * .46, 1.07, -2.20)], .020, DARK)
		fin(b, side * 1.115, PackedVector2Array([Vector2(-1.84, 1.02), Vector2(-2.02, 1.33), Vector2(-2.46, 1.33), Vector2(-2.30, .98)]), .026, paint)
		b.box(Vector3(side * 1.115, 1.285, -2.24), Vector3(.034, .026, .40), I, accent)
		rear.box(Vector3(side * .47, .60, -2.235), Vector3(.40, .085, .040), I, DARK)
		rear.box(Vector3(side * .47, .60, -2.260), Vector3(.34, .038, .014), I, RED, Color(-1, 0, 0), true)
	panel(b, Vector3(-.50, .33, .52), Vector3(.50, .33, .52), Vector3(.50, .33, -.76), Vector3(-.50, .33, -.76), Vector3.UP, DARK)
	b.box(Vector3(0, .56, -1.42), Vector3(.40, .40, .66), I, STEEL.darkened(.40))
	b.box(Vector3(0, .765, -1.40), Vector3(.17, .035, .62), I, stripe)
	b.box(Vector3(0, .48, -1.98), Vector3(.30, .28, .46), I, STEEL.darkened(.25))
	for k in 5:
		b.box(Vector3(0, .48, -1.82 - k * .08), Vector3(.34, .31, .018), I, STEEL)
	plane(b, 1.105, Vector2(1.10, -2.16), .44, .14, paint, accent, .10)
	# One thin light runs the whole width of the nose.
	front.box(Vector3(0, .318, tip + .030), Vector3(1.86, .012, .014), I, LENS, Color(-1, 0, 0), true)
	front.box(Vector3(0, .185, tip - .06), Vector3(2.12, .024, .36), I, CARBON)
	front.box(Vector3(0, .262, tip + .024), Vector3(.52, .070, .014), I, DARK)
	diffuser(rear, .80, 6, -2.32, accent)
