extends RefCounted
## The fine finish on a car's bodywork: panel gaps that show on any paint, lamp surrounds, louvres, rivets, handles, a rear wiper,
## a registration plate and the car's name on its bumper. Everything is laid on the finished shell as flat paper strips, in the same
## frame as the body, and goes into the body's own mesh, so it costs triangles but no extra draw.

const Bodies := preload("res://scripts/car/concept_bodies.gd")
const Coachwork := preload("res://scripts/car/coachwork.gd")

const STEEL := Color("#c3c1b8")
const INK := Color("#211e1d")
const PLATE := Color("#f3eee0")
const GAP := 0.015          # width of the dark part of a panel gap, metres
const LIP := 0.011          # width of the lit edge beside it

## Letters and figures as pen strokes on a grid 2 wide and 4 tall: pairs of digits are x and y, a bar lifts the pen.
const STROKES := {
	"A": "0003142320|0222", "B": "000414231202|12211000", "C": "231403011021", "D": "00041423211000", "E": "24040020|0212",
	"F": "240400|0212", "G": "2314030110212212", "H": "0004|2024|0222", "I": "1014", "J": "24211001", "K": "0004|240220",
	"L": "040020", "M": "0004122420", "N": "00042024", "O": "01031423211001", "P": "000414231202", "Q": "01031423211001|1120",
	"R": "000414231202|1220", "S": "23140312211001", "T": "0424|1410", "U": "04002024", "V": "041024", "W": "0400122024",
	"X": "0024|0420", "Y": "041224|1210", "Z": "04240020",
	"0": "01031423211001", "1": "031410", "2": "0314230020", "3": "042412211001", "4": "10140121", "5": "24040212211000",
	"6": "14020110211202", "7": "042410", "8": "120314231201102112", "9": "0110212314030222",
}


## Pen-stroke lettering centred on `face`. `height` is the capital height; the text is squeezed to fit `most`. Alpha 0 makes it glow.
static func write(b: PaperKit.Builder, face: Transform3D, text: String, height: float, most: float, ink: Color, alpha := 1.0) -> void:
	var step := minf(height * 0.86, most / maxf(1.0, text.length()))
	var unit := Vector2(step * 0.60 / 2.0, height / 4.0)
	var pen := minf(height * 0.085, step * 0.12)
	var colour := PaperKit.lin(ink, alpha)
	for i in text.length():
		var left := (i - (text.length() - 1) * 0.5) * step - unit.x
		for run: String in String(STROKES.get(text[i], "")).split("|", false):
			for k in range(0, run.length() - 2, 2):
				var a := Vector2(left + run[k].to_int() * unit.x, (run[k + 1].to_int() - 2) * unit.y)
				var z := Vector2(left + run[k + 2].to_int() * unit.x, (run[k + 3].to_int() - 2) * unit.y)
				var along := (z - a).normalized() * pen
				var side := along.orthogonal()
				# Each stroke runs on by half its width, so corners close.
				a -= along
				z += along
				b.quad(face * _flat(a - side), face * _flat(z - side), face * _flat(z + side), face * _flat(a + side), face.basis.z, colour)


static func _flat(p: Vector2) -> Vector3:
	return Vector3(p.x, p.y, 0.0)


## The registration: a fresh face over the plate moulded into the shell, a coloured band at one end, and letters from the car's id.
static func plate(b: PaperKit.Builder, face: Transform3D, width: float, car: Dictionary, number: int) -> void:
	_patch(b, face.translated_local(Vector3(0, 0, 0.034)), Vector2.ZERO, Vector2(width, 0.112), PLATE)
	_patch(b, face.translated_local(Vector3(0, 0, 0.036)), Vector2(-width * 0.5 + 0.018, 0), Vector2(0.036, 0.112), Color(car["accent"]).darkened(0.1))
	write(b, face.translated_local(Vector3(0.018, 0, 0.037)), String(car["id"]).left(3).to_upper() + " " + str(number), 0.074, width - 0.07, INK)


static func _patch(b: PaperKit.Builder, face: Transform3D, centre: Vector2, size: Vector2, colour: Color) -> void:
	var h := size * 0.5
	b.quad(face * Vector3(centre.x - h.x, centre.y - h.y, 0), face * Vector3(centre.x + h.x, centre.y - h.y, 0),
		face * Vector3(centre.x + h.x, centre.y + h.y, 0), face * Vector3(centre.x - h.x, centre.y + h.y, 0), face.basis.z, PaperKit.lin(colour))


## One panel gap from `a` to `z` on a face looking along `out`: a dark cut, with a paler edge on its `lit` side. The dark line reads on pale
## paint and the pale edge reads on dark paint.
static func gap(b: PaperKit.Builder, a: Vector3, z: Vector3, out: Vector3, lit: Vector3, paint: Color) -> void:
	var across := (z - a).cross(out).normalized()
	if across.dot(lit) < 0.0:
		across = -across
	var cut := across * GAP * 0.5
	var edge := cut + across * LIP
	b.quad(a - cut, z - cut, z + cut, a + cut, out, PaperKit.lin(paint.darkened(0.72)))
	b.quad(a + cut, z + cut, z + edge, a + edge, out, PaperKit.lin(_lift(paint)))


## The colour of a folded edge catching the light. Dark paint needs far more of a lift before an edge shows.
static func _lift(paint: Color) -> Color:
	return paint.lightened(lerpf(0.62, 0.32, paint.v))


## A raised surround: a front face and an outer side on each of the four edges.
static func _surround(b: PaperKit.Builder, face: Transform3D, size: Vector2, rim: float, deep: float, colour: Color) -> void:
	var o := size * 0.5 + Vector2(rim, rim)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var normals := [Vector3.DOWN, Vector3.RIGHT, Vector3.UP, Vector3.LEFT]
	for k in 4:
		var p: Vector2 = corners[k]
		var q: Vector2 = corners[(k + 1) % 4]
		var op := face * Vector3(p.x * o.x, p.y * o.y, deep)
		var oq := face * Vector3(q.x * o.x, q.y * o.y, deep)
		var tone := colour if k == 2 else colour.darkened(0.12)
		b.quad(op, oq, face * Vector3(q.x * size.x * 0.5, q.y * size.y * 0.5, deep), face * Vector3(p.x * size.x * 0.5, p.y * size.y * 0.5, deep),
			face.basis.z, PaperKit.lin(tone))
		b.quad(op, oq, face * Vector3(q.x * o.x, q.y * o.y, 0), face * Vector3(p.x * o.x, p.y * o.y, 0),
			(face.basis * (normals[k] as Vector3)).normalized(), PaperKit.lin(colour.darkened(0.2)))


## Cut louvres: dark slots, each with a paler blade folded out along its top.
static func _louvres(b: PaperKit.Builder, face: Transform3D, size: Vector2, slots: int, paint: Color) -> void:
	var pitch := size.y / slots
	for k in slots:
		var y := (k + 0.5) * pitch - size.y * 0.5
		_patch(b, face, Vector2(0, y), Vector2(size.x, pitch * 0.5), INK)
		var top := y + pitch * 0.42
		var out := pitch * 0.45
		b.quad(face * Vector3(-size.x * 0.5, top, 0), face * Vector3(size.x * 0.5, top, 0), face * Vector3(size.x * 0.5, top - pitch * 0.3, out),
			face * Vector3(-size.x * 0.5, top - pitch * 0.3, out), (face.basis * Vector3(0, 0.8, 0.6)).normalized(), PaperKit.lin(_lift(paint)))


## Everything for one closed car, except the bumper lettering. `p` is the style's shape table.
static func body(b: PaperKit.Builder, car: Dictionary, p: Dictionary, meta: Dictionary, taper: float) -> void:
	var paint := Color(car["body"])
	_sides(b, p, paint)
	_top(b, String(car["style"]), p, paint)
	_rear(b, p, meta, paint, taper)
	if p.arches:
		_rivets(b, String(car["style"]), p)


static func _sides(b: PaperKit.Builder, p: Dictionary, paint: Color) -> void:
	var top: float = p.ride + p.low
	var opening: float = p.L * 0.5 - 0.8 - p.wr - 0.075
	var foot: float = p.ride + 0.115
	var head := top - 0.072
	var fore := minf(opening - 0.04, p.cab_f)
	var aft := -opening + 0.06
	for s: float in [-1.0, 1.0]:
		var out := Vector3.RIGHT * s
		var x: float = s * (p.W * 0.5 + 0.027)
		var a := Vector3(x, head, fore)
		var z := Vector3(x, head, aft)
		var a_foot := Vector3(x, foot, fore * 0.87)
		var z_foot := Vector3(x, foot, aft * 0.87)
		gap(b, a, a_foot, out, Vector3.FORWARD, paint)
		gap(b, z, z_foot, out, Vector3.BACK, paint)
		gap(b, a, z, out, Vector3.DOWN, paint)
		gap(b, a_foot, z_foot, out, Vector3.UP, paint)
		# A bright pull over the dark recess the shell already has.
		var pull: float = (p.cab_r + p.cab_f) * 0.5 - 0.22
		b.box(Vector3(s * (p.W * 0.5 + 0.036), top - 0.076, pull), Vector3(0.016, 0.014, 0.125), Transform3D.IDENTITY, STEEL)
		var wall := Basis(Vector3.UP, s * PI * 0.5)
		# Hot air leaves behind the front wheel wherever there is a wing panel to cut, with an amber repeater above it.
		var wing := opening - fore
		if wing > 0.1:
			var at := Transform3D(wall, Vector3(s * (p.W * 0.5 + 0.026), lerpf(foot, head, 0.42), (opening + fore) * 0.5 + 0.01))
			_louvres(b, at, Vector2(minf(wing * 0.62, 0.22), p.low * 0.34), 4, paint)
		b.box(Vector3(s * (p.W * 0.5 + 0.006), head - 0.005, fore + 0.035), Vector3(0.018, 0.028, 0.05), Transform3D.IDENTITY, Color("#e8a53a"))


static func _top(b: PaperKit.Builder, style: String, p: Dictionary, paint: Color) -> void:
	var top: float = p.ride + p.low
	var front: float = p.L * 0.5
	var x: float = p.W * 0.283
	# Bonnet: down both sides and across the nose, following its fall of 4 cm.
	var hinge: float = maxf(p.cab_f, front - p.bon) + 0.03
	var nose := front - 0.27
	for s: float in [-1.0, 1.0]:
		gap(b, Vector3(s * x, top + 0.011, hinge), Vector3(s * x, top - 0.028, nose), Vector3.UP, Vector3(-s, 0, 0), paint)
	gap(b, Vector3(-x, top - 0.028, nose), Vector3(x, top - 0.028, nose), Vector3.UP, Vector3.FORWARD, paint)
	if style == "truck":
		return   # an open load bed, not a boot
	# Boot lid, where the deck is long enough to have one.
	var deck_end: float = -front + p.deck
	var lid: float = p.cab_r - 0.05
	if lid - deck_end > 0.12:
		for s: float in [-1.0, 1.0]:
			gap(b, Vector3(s * x, top + 0.008, lid), Vector3(s * x, top + 0.008, deck_end), Vector3.UP, Vector3(-s, 0, 0), paint)
			gap(b, Vector3(s * x, top + 0.008, deck_end), Vector3(s * x, p.ride + p.tail + 0.048, -front + 0.12), Vector3.UP, Vector3(-s, 0, 0), paint)
		gap(b, Vector3(-x, top + 0.008, lid), Vector3(x, top + 0.008, lid), Vector3.UP, Vector3.FORWARD, paint)
	# Roof seams just inside each fold, and a high brake lamp on the trailing edge.
	var half: float = p.W * 0.42 * float((Coachwork.SECTIONS.get(style, Vector3(0.85, 0, 0)) as Vector3).x) * 0.74
	var roof: float = top + p.cab_h + Coachwork.ROOF_CROWN + 0.004
	var from: float = p.cab_f - p.rake - 0.02
	var to: float = p.cab_r + p.back + 0.02
	for s: float in [-1.0, 1.0]:
		gap(b, Vector3(s * half, roof, from), Vector3(s * half, roof, to), Vector3.UP, Vector3(s, 0, 0), paint)
	b.box(Vector3(0, roof - 0.022, to - 0.026), Vector3(0.22, 0.02, 0.022), Transform3D.IDENTITY, Color("#c5352a"))
	# Upright tailgates get a wiper, parked across the glass.
	if p.back <= 0.26:
		var base := Vector3(0, top + 0.05, p.cab_r + p.back * 0.08 - 0.028)
		var reach := Vector3(p.W * 0.2, p.cab_h * 0.34, p.back * 0.34)
		b.box(base, Vector3(0.05, 0.04, 0.035), Transform3D.IDENTITY, INK)
		Coachwork.rod(b, base, base + reach, 0.008, INK)
		Coachwork.rod(b, base + reach * 0.3 + Vector3(0, -0.02, -0.012), base + reach * 1.35 + Vector3(0, -0.02, -0.012), 0.011, INK)


static func _rear(b: PaperKit.Builder, p: Dictionary, meta: Dictionary, paint: Color, taper: float) -> void:
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -p.L * 0.5 - 0.012))
	var plate_y: float = p.ride + p.tail * 0.60
	var inner: float = p.W * 0.5
	for lens: Array in meta["rear_lenses"]:
		# The lens table is measured after the tail was folded in; this mesh has still to be folded.
		var at := Vector3(float(lens[0]) / (1.0 - taper), float(lens[1]), -0.012)
		var wide := float(lens[2]) / (1.0 - taper)
		var tall := float(lens[3])
		# Just clear of the black gasket already round each lens.
		var size := Vector2(maxf(wide * 1.14, wide + 0.038), maxf(tall * 1.25, tall + 0.028)) + Vector2(0.004, 0.004)
		inner = minf(inner, absf(at.x) - size.x * 0.5)
		_surround(b, back.translated_local(at), size, 0.011, 0.03, STEEL)
	# The tailgate's shut line drops between the lamps and passes under the plate.
	var edge := maxf(p.W * 0.14 + 0.03, inner - 0.035)
	var high: float = p.ride + p.tail - 0.04
	var low := plate_y - 0.10
	for s: float in [-1.0, 1.0]:
		gap(b, back * Vector3(s * edge, high, 0.004), back * Vector3(s * edge, low, 0.004), back.basis.z, back.basis * Vector3(-s, 0, 0), paint)
	gap(b, back * Vector3(-edge, low, 0.004), back * Vector3(edge, low, 0.004), back.basis.z, Vector3.UP, paint)
	# Mud and hot air leave through slots behind each rear wheel.
	var stub: float = 0.8 - p.wr - 0.075
	for s: float in [-1.0, 1.0]:
		var at := Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(s * (p.W * 0.5 + 0.006), p.ride + p.low * 0.42, -p.L * 0.5 + stub * 0.42))
		_louvres(b, at, Vector2(stub * 0.4, p.low * 0.26), 3, paint)


## Rivet heads round the bolted-on arch flares, set where each flare meets the wing.
static func _rivets(b: PaperKit.Builder, style: String, p: Dictionary) -> void:
	var section: Vector3 = Coachwork.SECTIONS.get(style, Vector3(0.86, 0.075, 0.06))
	var reach: float = p.wr + 0.075
	for s: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			for k in 5:
				var angle := PI * (k + 1) / 6.0
				var ridge := Vector3(section.y + 0.012, sin(angle) * (reach + section.z * 0.58), (reach + 0.055) * cos(angle))
				var shoulder := Vector3(0.0, sin(angle) * (reach + section.z), (reach + 0.14) * cos(angle))
				var spot := ridge.lerp(shoulder, 0.32)
				var out := Vector3(s, 0.35 * sin(angle), 0.35 * cos(angle)).normalized()
				var at := Vector3(s * (p.W * 0.5 + 0.004 + spot.x), p.wr + spot.y, end * (p.L * 0.5 - 0.8) + spot.z) + out * 0.006
				var head := Transform3D(Basis.looking_at(-out, Vector3.UP), at)
				_patch(b, head, Vector2(0.002, -0.003), Vector2(0.027, 0.027), INK)
				_patch(b, head.translated_local(Vector3(0, 0, 0.005)), Vector2.ZERO, Vector2(0.018, 0.018), STEEL)


## The open cars have no tail panel: they carry a plate on the frame, and a rim round each lamp.
static func open_rear(b: PaperKit.Builder, car: Dictionary, number: int) -> void:
	var style := String(car["style"])
	var back := Basis(Vector3.UP, PI)
	var at := Vector3(0, 0.352, -2.315)
	var lamp := Vector3(0.67, 0.48, -2.316)
	var size := Vector2(0.424, 0.054)
	if Bodies.LAYOUT.has(style):
		at = Bodies.LAYOUT[style].plate
	elif style in ["scorpion", "sandrail"]:
		at = Vector3(0, 0.50, -2.0)
		lamp = Vector3(0.46, 1.11, -2.066)
		size = Vector2(0.214, 0.064)
	elif style == "buggy":
		# Its bolt-on kit already has lamp rims and a blank plate, which only wants its letters.
		write(b, Transform3D(back, Vector3(0, 0.585, -1.805)), String(car["id"]).left(3).to_upper() + " " + str(number), 0.066, 0.33, PLATE)
		return
	var face := Transform3D(back, at)
	b.box(Vector3(0, 0, 0.018), Vector3(0.47, 0.14, 0.028), face, INK)
	plate(b, face, 0.43, car, number)
	if Bodies.LAYOUT.has(style):
		return   # their lamps come with their own frames
	for side: float in [-1.0, 1.0]:
		_surround(b, Transform3D(back, Vector3(lamp.x * side, lamp.y, lamp.z)), size, 0.011, 0.012, STEEL)


## The car's name across the middle of the rear bumper, on the styles with a full moulded bumper (a chrome one has a rubber strip there).
static func bumper_name(b: PaperKit.Builder, car: Dictionary, p: Dictionary, variant: String) -> void:
	if variant == "":
		return
	var tall := 0.13 if variant == "wide" else 0.15
	var deep := 0.085 if variant == "wide" else 0.12
	# Nudged clear of the tow loop, which stands proud of the shallow bumpers.
	var face := Transform3D(Basis(Vector3.UP, PI), Vector3(-0.05 if variant == "wide" else 0.0, p.ride + 0.118, -p.L * 0.5 - deep - 0.006))
	write(b, face, String(car["name"]).split(" ")[0].to_upper(), tall * 0.42, p.W * 0.36, Color("#e9e4d6"))
