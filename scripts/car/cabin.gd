extends RefCounted
## The inside of a closed car as seen from outside: a tub sunk between the doors, with a dash, seats, tunnel and rear bay. It goes into
## the body's own mesh, so it costs triangles but no extra draw. The body panel that used to run through the cabin at window height is
## cut out of the baked cars by tools/blender/open_cabin.py, which reads the same measurements as plan().

const Coachwork := preload("res://scripts/car/coachwork.gd")

const CARPET := Color("#575257")
const TRIM := Color("#726c6a")
const CARD := Color("#8f8780")
const SEAT := Color("#6a6364")
const METAL := Color("#ada99d")
const DARK := Color("#3b383d")
const LOW := 0.80      # vertex alpha at the bottom of the tub: the shader reads it as shade in a deep fold


## Where the tub fits, in body space. The rear wheels need the outer part of the car behind `mid`, so the bay is narrower there unless
## the arches end well below the windows.
static func plan(p: Dictionary, style: String) -> Dictionary:
	var half: float = float(p.W) * 0.5
	var sill: float = float(p.ride) + float(p.low)
	var axle: float = float(p.L) * 0.5 - 0.8
	var arch: float = float(p.wr) + 0.075
	var section: Vector3 = Coachwork.SECTIONS.get(style, Vector3(0.85, 0.075, 0.06))
	var hump := float(p.wr) + arch + 0.03
	var low_arch := hump < sill - 0.03
	return {"half": half, "sill": sill, "floor": float(p.ride) + 0.09, "wide": half * 0.80, "slim": half * 0.545,
		"front": minf(float(p.cab_f) - 0.02, axle - arch - 0.01), "back": float(p.cab_r) + 0.03,
		"mid": maxf(float(p.cab_r) + 0.03, arch - axle + 0.01), "scuttle": float(p.cab_f), "low_arch": low_arch,
		"cab_r": float(p.cab_r), "back_run": float(p.back), "roof": float(p.cab), "rake": float(p.rake),
		"hump": hump if low_arch else maxf(sill, hump + 0.015 + section.z * 0.5)}


## `eye` is the centre of the driver's helmet as CarModel.seat_place() gives it, so the seat and wheel meet the driver.
static func build(car: Dictionary, p: Dictionary, style: String, eye: Vector3) -> ArrayMesh:
	var b := PaperKit.Builder.new(59)
	var at := plan(p, style)
	# Short cabins (the city car, the beetle) have the wheel right under the windscreen: the dash gives way, never the glass.
	var dash: float = minf(maxf(minf(float(at.scuttle) - 0.30, float(at.front) - 0.05), eye.z + 0.45), float(at.scuttle) - 0.22)
	_tub(b, at)
	_dash(b, at, dash, eye)
	var here := Transform3D.IDENTITY
	var deep: float = at.floor
	var tail: float = maxf(float(at.mid), eye.z - 0.25)
	var tunnel: float = dash + 0.05 - tail
	b.box(Vector3(0, deep + 0.08, tail + tunnel * 0.5), Vector3(0.20, 0.16, tunnel), here, TRIM)
	b.box(Vector3(0, deep + 0.25, eye.z + 0.30), Vector3(0.014, 0.20, 0.014), here, METAL)
	b.box(Vector3(0, deep + 0.36, eye.z + 0.30), Vector3(0.046, 0.046, 0.046), here, DARK)
	b.box(Vector3(0.06, deep + 0.20, eye.z + 0.06), Vector3(0.026, 0.024, 0.24), here, METAL.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		_seat(b, Vector3(side * absf(eye.x), eye.y, eye.z), at, Color(car["stripe"]))
	# The extinguisher stands in the passenger's footwell.
	var bottle := Vector3(-absf(eye.x), deep + 0.12, minf(eye.z + 0.42, dash - 0.02))
	b.box(bottle, Vector3(0.09, 0.22, 0.09), here, Color("#c23b2d"))
	b.box(bottle + Vector3.UP * 0.125, Vector3(0.05, 0.03, 0.05), here, METAL)
	var room: float = eye.z - 0.32 - float(at.back)
	if room > 0.66:
		_spare(b, Vector3(0, deep + 0.14, float(at.back) + room * 0.5), minf(0.29, float(at.slim) - 0.05))
	return b.mesh()


static func _shade(c: Color, a: float) -> Color:
	return PaperKit.lin(c, a)


## An upright wall, lit at the top and shaded towards the floor.
static func _wall(b: PaperKit.Builder, a: Vector3, c: Vector3, top: float, facing: Vector3, col: Color) -> void:
	b.quad4(a, c, Vector3(c.x, top, c.z), Vector3(a.x, top, a.z), facing, _shade(col, LOW), _shade(col, LOW), _shade(col, 1.0), _shade(col, 1.0))


static func _level(b: PaperKit.Builder, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, shade: float) -> void:
	b.quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, _shade(col, shade))


static func _tub(b: PaperKit.Builder, at: Dictionary) -> void:
	var deep: float = at.floor
	var sill: float = at.sill
	var wide: float = at.wide
	var slim: float = at.slim
	var mid: float = at.mid
	var front: float = at.front
	var back: float = at.back
	var here := Transform3D.IDENTITY
	_level(b, -wide, wide, mid, front, deep, CARPET, LOW)
	_wall(b, Vector3(-wide, deep, front), Vector3(wide, deep, front), sill, Vector3.FORWARD, DARK)
	var bay := mid > back + 0.04
	var step := deep + 0.14
	for side: float in [-1.0, 1.0]:
		var inward := Vector3.LEFT * side
		_wall(b, Vector3(side * wide, deep, mid), Vector3(side * wide, deep, front), sill, inward, TRIM)
		# Door card, armrest and pull.
		var door := front - mid
		var middle := front - door * 0.45
		b.box(Vector3(side * (wide - 0.012), lerpf(deep, sill, 0.62), middle), Vector3(0.024, (sill - deep) * 0.52, door * 0.74), here, CARD)
		b.box(Vector3(side * (wide - 0.04), lerpf(deep, sill, 0.66), middle - 0.04), Vector3(0.05, 0.035, 0.26), here, DARK)
		b.box(Vector3(side * (wide - 0.03), sill - 0.07, middle + door * 0.22), Vector3(0.022, 0.022, 0.11), here, METAL)
		if bay:
			var hump: float = at.hump
			_wall(b, Vector3(side * slim, step, back), Vector3(side * slim, step, mid), hump, inward, TRIM)
			_wall(b, Vector3(side * slim, deep, mid), Vector3(side * wide, deep, mid), hump, Vector3.BACK, TRIM)
			_level(b, side * slim, side * wide, back, mid, hump, CARD, 1.0)
			if at.low_arch:
				_wall(b, Vector3(side * wide, hump, back), Vector3(side * wide, hump, mid), sill, inward, TRIM)
	if bay:
		_level(b, -slim, slim, back, mid, step, CARPET, 0.8)
		_wall(b, Vector3(-slim, deep, mid), Vector3(slim, deep, mid), step, Vector3.BACK, TRIM)
		_wall(b, Vector3(-wide, step, back), Vector3(wide, step, back), sill, Vector3.BACK, TRIM)
	else:
		_wall(b, Vector3(-wide, deep, back), Vector3(wide, deep, back), sill, Vector3.BACK, TRIM)


static func _dash(b: PaperKit.Builder, at: Dictionary, dash: float, eye: Vector3) -> void:
	var here := Transform3D.IDENTITY
	var wide: float = at.wide
	var top: float = float(at.sill) + 0.015
	var scuttle: float = float(at.scuttle) - 0.03
	_level(b, -wide, wide, dash, scuttle, top, TRIM, 1.0)
	# The face leans away from the crew, with a pale trim strip and a dark kick panel under it.
	var edge := Vector3(wide, top, dash)
	var chin := Vector3(wide, top - 0.15, dash + 0.03)
	var knee := Vector3(wide, top - 0.27, dash + 0.12)
	var flip := Vector3(-1, 1, 1)
	Coachwork.panel(b, edge * flip, edge, chin, chin * flip, Vector3.FORWARD, CARD)
	Coachwork.panel(b, chin * flip, chin, knee, knee * flip, Vector3.FORWARD, DARK)
	b.box(Vector3(0, top - 0.035, dash + 0.002), Vector3(wide * 1.96, 0.014, 0.012), here, METAL)
	b.box(Vector3(0, top - 0.20, dash + 0.06), Vector3(0.24, 0.30, 0.12), here, TRIM)
	for k in 3:
		b.box(Vector3(-0.06 + k * 0.06, top - 0.12, dash - 0.004), Vector3(0.03, 0.03, 0.02), here, Color("#e2763a") if k == 1 else PaperKit.CREAM)
	# Instrument hood with two dials, and the co-driver's trip meter.
	var deep := minf(0.16, float(at.scuttle) - float(at.rake) * 0.11 / float(at.roof) - 0.05 - dash)   # up to the raked glass
	b.box(Vector3(eye.x, top + 0.035, dash + 0.02 + deep * 0.5), Vector3(0.32, 0.07, deep), here, DARK)
	for side: float in [-1.0, 1.0]:
		var dial := Transform3D(Basis(Vector3.UP, PI), Vector3(eye.x + side * 0.075, top + 0.034, dash + 0.018))
		b.card(PaperKit.circle(0.03, 0, 0, 8), dial, PaperKit.CREAM, {"thick": 0.006, "edge": 0.0, "lip": 0.0})
	b.box(Vector3(-absf(eye.x), top + 0.03, dash + 0.02 + deep * 0.25), Vector3(0.18, 0.06, deep * 0.5), here, DARK)
	b.box(Vector3(-absf(eye.x), top + 0.03, dash + 0.018), Vector3(0.13, 0.03, 0.006), here, Color("#b8e0a0"))
	wheel(b, eye + Vector3(0, -0.30, 0.405))


## The steering wheel, where the driver's hands are.
static func wheel(b: PaperKit.Builder, hub: Vector3) -> void:
	for i in 10:
		var a := Vector2.from_angle(i * TAU / 10.0)
		var d := Vector2.from_angle((i + 1) * TAU / 10.0)
		var u := Vector3(a.x, a.y, -0.24 * a.y)
		var v := Vector3(d.x, d.y, -0.24 * d.y)
		Coachwork.panel(b, hub + u * 0.135, hub + v * 0.135, hub + v * 0.16, hub + u * 0.16, Vector3.FORWARD, SEAT)
	b.box(hub, Vector3(0.285, 0.047, 0.03), Transform3D.IDENTITY, SEAT)
	Coachwork.rod(b, hub, hub + Vector3(0, -0.06, 0.16), 0.022, DARK)


## A bucket seat on a plinth: base, thigh rolls, reclined back with shoulder wings, head rest and two harness straps.
static func _seat(b: PaperKit.Builder, eye: Vector3, at: Dictionary, straps: Color) -> void:
	var here := Transform3D.IDENTITY
	var deep: float = at.floor
	var base := maxf(eye.y - 0.60, deep + 0.10)
	b.box(Vector3(eye.x, (deep + base) * 0.5, eye.z + 0.05), Vector3(0.34, base - deep, 0.36), here, DARK)
	b.box(Vector3(eye.x, base + 0.025, eye.z + 0.07), Vector3(0.40, 0.07, 0.46), here, SEAT)
	var back := Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(eye.x, base, eye.z - 0.155))
	# Fastbacks slope down close behind the crew: the head rest stays under the rear glass.
	var behind: float = eye.z - 0.30 - float(at.cab_r)
	var glass: float = float(at.sill) + float(at.roof) * clampf(behind / maxf(float(at.back_run), 0.01), 0.0, 1.0)
	var tall := minf(eye.y - 0.06, glass - 0.20) - base
	b.box(Vector3(0, tall * 0.5, -0.02), Vector3(0.44, tall, 0.07), back, SEAT)
	b.box(Vector3(0, tall + 0.05, -0.02), Vector3(0.25, 0.20, 0.075), back, SEAT.lightened(0.06))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(eye.x + side * 0.20, base + 0.075, eye.z + 0.07), Vector3(0.05, 0.08, 0.42), here, SEAT.lightened(0.10))
		b.box(Vector3(side * 0.215, tall * 0.66, 0.035), Vector3(0.04, tall * 0.52, 0.10), back, SEAT.lightened(0.10))
		b.box(Vector3(side * 0.075, tall * 0.56, 0.019), Vector3(0.042, tall * 0.84, 0.010), back, straps)


## The spare, strapped down flat behind the seats.
static func _spare(b: PaperKit.Builder, foot: Vector3, radius: float) -> void:
	var flat := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), foot + Vector3.UP * 0.15)
	var tyre := {"thick": 0.15, "edge": 0.0, "lip": 0.0}
	b.card(PaperKit.circle(radius, 0, 0, 12), flat, DARK, tyre)
	b.card(PaperKit.circle(radius * 0.60, 0, 0, 10), flat.translated_local(Vector3.BACK * 0.008), METAL, {"thick": 0.01, "edge": 0.0, "lip": 0.0})
	b.box(foot + Vector3.UP * 0.168, Vector3(radius * 2.3, 0.012, 0.05), Transform3D.IDENTITY, Color("#e2763a"))
