extends RefCounted
## Paint for the five concept cars: three designs each, drawn for that body. A design is a list of shapes with straight edges that are pushed
## through the car from above or from the side, and the painted bodywork is cut along them. The colour goes into the panels themselves, so it
## keeps their shading, wear and dirt and adds nothing that could flicker on top. The same file paints the cars in Paper Racers.

const DARK := Color("#24272b")
const FAR := 3.0

## "name" is shown on the livery button; colours left out stay as the car left the works.
const LOOKS := {
	"concept_apex": [{"name": "Hillclimb"},
		{"name": "Night climb", "body": Color("#26365c"), "accent": Color("#e08a3c"), "stripe": Color("#ecd9b0")},
		{"name": "Alpine", "body": Color("#8fc3ab"), "accent": Color("#7a2f35"), "stripe": Color("#f0e7d0")}],
	"concept_halo": [{"name": "Sash"},
		{"name": "Sunrise", "body": Color("#c9473a"), "accent": Color("#f3dfae"), "stripe": Color("#f0b23f")},
		{"name": "Blocks", "body": Color("#ebe4d2"), "accent": Color("#24272b"), "stripe": Color("#e0654a")}],
	"concept_aurelia": [{"name": "Circuit"},
		{"name": "Shards", "body": Color("#ece8de"), "accent": Color("#5b4a93"), "stripe": Color("#e46a55")},
		{"name": "Fade", "body": Color("#3b3a6c"), "accent": Color("#f0a63c"), "stripe": Color("#efe6d2")}],
	"concept_relay": [{"name": "Twin stripe"},
		{"name": "Grand tour", "body": Color("#ede3ca"), "accent": Color("#2b4f7f"), "stripe": Color("#b5382f")},
		{"name": "Two-tone", "body": Color("#7f2b33"), "accent": Color("#efe4c8"), "stripe": Color("#d3a548")}],
	"concept_wedge": [{"name": "Fold"},
		{"name": "Origami", "body": Color("#eee9df"), "accent": Color("#d9503f"), "stripe": Color("#f0a48c")},
		{"name": "Signal", "body": Color("#2a59b0"), "accent": Color("#f2c335"), "stripe": Color("#eee6d3")}],
}


## One shape of a design: everything behind all its planes takes the colour.
class Cut:
	var planes: Array[Plane] = []
	var box := AABB()
	var colour := Color.WHITE
	var outline: Array      # what it was drawn from, and which way it is pushed: the paint shop in Paper Racers draws it flat
	var axis: int

	func _init(points: Array, along: int, from: float, to: float, col: Color) -> void:
		colour = col
		outline = points
		axis = along
		var middle := Vector2.ZERO
		for p: Vector2 in points:
			middle += p / points.size()
		var deep := Vector3.ZERO
		deep[along] = 1.0
		for i in points.size():
			var a: Vector2 = points[i]
			var b: Vector2 = points[(i + 1) % points.size()]
			var out := (b - a).orthogonal().normalized()
			if out.dot(a - middle) < 0.0:
				out = -out
			planes.append(Plane(_lift(out, along, 0.0), out.dot(a)))
			for d: float in [from, to]:
				var corner := _lift(a, along, d)
				box = box.expand(corner) if i > 0 or d == to else AABB(corner, Vector3.ZERO)
		planes.append(Plane(deep, to))
		planes.append(Plane(-deep, -from))

	## Seen from above a point is (x, z); from the side it is (z, y).
	func _lift(p: Vector2, along: int, d: float) -> Vector3:
		return Vector3(p.x, d, p.y) if along == 1 else Vector3(d, p.y, p.x)


static func has(style: String) -> bool:
	return LOOKS.has(style)


static func title(style: String, i: int) -> String:
	return LOOKS[style][i % 3].name


## The car in its design `i`.
static func dressed(car: Dictionary, i: int) -> Dictionary:
	var c := car.duplicate()
	var look: Dictionary = LOOKS[str(car.style)][i % 3]
	for key: String in ["body", "accent", "stripe"]:
		if look.has(key):
			c[key] = look[key]
	c["look"] = i % 3
	return c


## A shape seen from above, points (x, z), through everything between two heights.
static func _top(out: Array[Cut], colour: Color, points: Array, from := -FAR, to := FAR) -> void:
	out.append(Cut.new(points, 1, from, to, colour))


## The same on both halves of the car.
static func _pair(out: Array[Cut], colour: Color, points: Array, from := -FAR, to := FAR) -> void:
	_top(out, colour, points, from, to)
	_top(out, colour, points.map(func(p: Vector2) -> Vector2: return Vector2(-p.x, p.y)), from, to)


## A shape seen from the side, points (z, y). With `from` only what is further out than that, on both flanks.
static func _side(out: Array[Cut], colour: Color, points: Array, from := -FAR, to := FAR) -> void:
	out.append(Cut.new(points, 0, from, to, colour))
	if from > 0.0:
		out.append(Cut.new(points, 0, -to, -from, colour))


static func _disc(out: Array[Cut], colour: Color, at: Vector2, r: float, from := -FAR) -> void:
	var points: Array = []
	for k in 20:
		points.append(at + Vector2.from_angle(TAU * k / 20.0) * r)
	_top(out, colour, points, from)


## An arrow band across the car: its point at `z` on the middle line, running back (or forward) by `sweep` at `wide`.
static func _arrow(out: Array[Cut], colour: Color, z: float, deep: float, sweep: float, wide: float, from := -FAR) -> void:
	_pair(out, colour, [Vector2(0, z), Vector2(0, z - deep), Vector2(wide, z - deep + sweep), Vector2(wide, z + sweep)], from)


## The shapes of a car's design; later ones lie on top of earlier ones.
static func shapes(car: Dictionary) -> Array[Cut]:
	var out: Array[Cut] = []
	var look: int = car.get("look", 0)
	var a: Color = car.accent
	var s: Color = car.stripe
	match str(car.style):
		"concept_apex": _apex(out, look, a, s)
		"concept_halo": _halo(out, look, a, s)
		"concept_aurelia": _aurelia(out, look, a, s)
		"concept_relay": _relay(out, look, a, s)
		"concept_wedge": _wedge(out, look, a, s)
	return out


static func _apex(out: Array[Cut], look: int, a: Color, s: Color) -> void:
	match look:
		0:   # a red arrowhead dipped over the needle nose, answered by the tail
			_arrow(out, a, 1.34, -1.30, 0.42, 0.70)
			_arrow(out, DARK, 1.24, 0.075, 0.42, 0.70)
			_top(out, a, [Vector2(-0.10, -0.90), Vector2(0.10, -0.90), Vector2(0.05, -2.40), Vector2(-0.05, -2.40)], -FAR, 0.95)
			_side(out, a, [Vector2(-0.70, 1.0), Vector2(-0.94, 0.1), Vector2(-1.40, 0.1), Vector2(-1.40, 1.0)], 0.545, 0.94)
			_side(out, DARK, [Vector2(-0.56, 1.0), Vector2(-0.62, 1.0), Vector2(-0.86, 0.1), Vector2(-0.80, 0.1)], 0.545, 0.94)
		1:   # chevrons climbing the nose like bends on a mountain road
			for k in 4:
				_arrow(out, a if k % 2 == 0 else s, 2.08 - k * 0.27, 0.13 + k * 0.012, -0.24, 0.62)
			_pair(out, a, [Vector2(0.10, -0.92), Vector2(0.24, -0.92), Vector2(0.10, -2.36), Vector2(0.04, -2.36)], -FAR, 0.95)
			_side(out, s, [Vector2(0.40, 0.46), Vector2(-1.30, 0.60), Vector2(-1.30, 0.1), Vector2(0.40, 0.1)], 0.545, 0.94)
			_side(out, a, [Vector2(0.40, 0.50), Vector2(-1.30, 0.64), Vector2(-1.30, 0.58), Vector2(0.40, 0.45)], 0.545, 0.94)
		2:   # cream underneath, rising to the back, with an oxblood line and nose ring
			_side(out, s, [Vector2(2.60, 0.27), Vector2(-1.00, 0.55), Vector2(-1.00, -0.2), Vector2(2.60, -0.2)])
			_side(out, s, [Vector2(-1.00, 0.55), Vector2(-2.50, 0.42), Vector2(-2.50, -0.2), Vector2(-1.00, -0.2)])
			_side(out, a, [Vector2(2.60, 0.27), Vector2(-1.00, 0.55), Vector2(-1.00, 0.585), Vector2(2.60, 0.295)])
			_side(out, a, [Vector2(-1.00, 0.55), Vector2(-2.50, 0.42), Vector2(-2.50, 0.45), Vector2(-1.00, 0.585)])
			_top(out, a, [Vector2(-0.6, 1.98), Vector2(0.6, 1.98), Vector2(0.6, 1.72), Vector2(-0.6, 1.72)])
			_top(out, s, [Vector2(-0.6, 1.67), Vector2(0.6, 1.67), Vector2(0.6, 1.60), Vector2(-0.6, 1.60)])


static func _halo(out: Array[Cut], look: int, a: Color, s: Color) -> void:
	match look:
		0:   # a sash worn over one shoulder, from the left headlamp to the right tail lamp
			for band: Array in [[-0.10, 0.62, s], [0.0, 0.52, a], [0.62, 0.70, a]]:
				_top(out, band[2], [Vector2(1.35 - band[0], 2.6), Vector2(1.35 - band[1], 2.6), Vector2(-0.35 - band[1], -2.6), Vector2(-0.35 - band[0], -2.6)], -FAR, 1.07)
		1:   # layers of evening paper, light at the nose and glowing down to the tail
			var bands := [a, s, Color("#e8853a"), Color("#d9603a")]
			for k in 4:
				_arrow(out, bands[3 - k], 0.62 + k * 0.42, -3.0, 0.60, 1.40)
			_arrow(out, Color("#8e2f3c"), -1.28, 3.0, -0.30, 1.40)
		2:   # big blocks of plain colour, a different one on every corner
			var teal := Color("#2a7f7c")
			_top(out, teal, [Vector2(0.585, 0.88), Vector2(1.5, 0.88), Vector2(1.5, 2.6), Vector2(0.585, 2.6)], -FAR, 1.07)
			_top(out, s, [Vector2(-0.585, -0.84), Vector2(-1.5, -0.84), Vector2(-1.5, -2.6), Vector2(-0.585, -2.6)], -FAR, 1.07)
			_top(out, Color("#e9b53f"), [Vector2(-0.585, 1.62), Vector2(0.10, 1.62), Vector2(0.10, 2.6), Vector2(-0.585, 2.6)], -FAR, 1.07)
			_top(out, a, [Vector2(0.10, 1.10), Vector2(0.585, 1.10), Vector2(0.585, 2.6), Vector2(0.10, 2.6)], -FAR, 1.07)
			_top(out, a, [Vector2(-1.5, -0.40), Vector2(-0.585, -0.40), Vector2(-0.585, -0.76), Vector2(-1.5, -0.76)])
			_top(out, teal, [Vector2(-0.10, -1.72), Vector2(0.585, -1.72), Vector2(0.585, -2.6), Vector2(-0.10, -2.6)], -FAR, 1.07)


static func _aurelia(out: Array[Cut], look: int, a: Color, s: Color) -> void:
	match look:
		0:   # twin hoops over every wheel and a cream spear along the pods
			for z: float in [1.36, -1.44]:
				for k in 2:
					_side(out, a if k == 0 else s, [Vector2(z - k * 0.20, 0.3), Vector2(z - k * 0.20 - 0.13 + k * 0.06, 0.3), Vector2(z - k * 0.20 - 0.33 + k * 0.06, 1.2), Vector2(z - k * 0.20 - 0.20, 1.2)], 0.79, 1.345)
			_side(out, a, [Vector2(0.70, 0.60), Vector2(-1.10, 0.72), Vector2(-1.10, 0.55)], 0.75, 1.12)
			_pair(out, a, [Vector2(0.09, 2.50), Vector2(0.60, 2.50), Vector2(0.60, 1.90), Vector2(0.09, 1.10)], 0.2, 0.72)
			_pair(out, s, [Vector2(0.09, 1.02), Vector2(0.09, 0.90), Vector2(0.60, 1.70), Vector2(0.60, 1.82)], 0.2, 0.72)
		1:   # splinters of coloured card thrown back from the nose
			var ink := Color("#2f2b45")
			var gold := Color("#efb14a")
			for t: Array in [[a, 0.05, 2.5, 0.55, 1.75, -0.12, 0.95], [s, -0.05, 2.5, -0.62, 2.1, -0.30, 1.02], [gold, -0.62, 1.95, -0.62, 1.2, -0.34, 1.05],
				[ink, 0.62, 1.62, 0.62, 0.95, 0.08, 1.02], [a, -0.55, -0.9, 0.05, -1.05, -0.35, -2.4], [s, 0.60, -0.85, 0.16, -1.1, 0.34, -2.1], [ink, 0.12, -1.3, 0.24, -2.4, -0.12, -2.4]]:
				_top(out, t[0], [Vector2(t[1], t[2]), Vector2(t[3], t[4]), Vector2(t[5], t[6])])
			for t: Array in [[a, 2.2, 0.45, 1.55, 1.3, 1.25, 0.3], [gold, 1.62, 1.3, 1.12, 1.3, 1.22, 0.55], [s, 0.62, 0.45, -0.28, 0.95, -0.10, 0.3], [ink, -0.26, 0.95, -0.72, 0.95, -0.52, 0.3],
				[a, -0.70, 0.95, -1.15, 0.95, -1.05, 0.36], [s, -0.90, 0.6, -1.62, 1.3, -1.42, 0.9], [ink, -1.60, 1.3, -2.02, 1.3, -1.74, 0.85], [gold, -2.0, 1.3, -2.4, 1.0, -2.2, 0.5]]:
				_side(out, t[0], [Vector2(t[1], t[2]), Vector2(t[3], t[4]), Vector2(t[5], t[6])], 0.62)
		2:   # an amber tail that breaks up into ever thinner bars
			var bars := [[-3.0, -1.62], [-1.50, -1.22], [-1.08, -0.86], [-0.70, -0.54], [-0.36, -0.25], [-0.05, 0.02]]
			for k in bars.size():
				_side(out, a, [Vector2(bars[k][0], 0.1), Vector2(bars[k][1], 0.1), Vector2(bars[k][1] - 0.30, 1.0), Vector2(bars[k][0] - 0.30, 1.0)], -FAR, FAR)
			_arrow(out, a, 1.72, 0.16, 0.30, 0.62, 0.2)
			_arrow(out, s, 1.50, 0.06, 0.30, 0.62, 0.2)


static func _relay(out: Array[Cut], look: int, a: Color, s: Color) -> void:
	match look:
		0:   # two stripes from grille to tail, and a roundel for the number
			_pair(out, a, [Vector2(0.045, 2.6), Vector2(0.155, 2.6), Vector2(0.155, 0.4), Vector2(0.045, 0.4)], 0.45)
			_pair(out, a, [Vector2(0.045, -0.9), Vector2(0.155, -0.9), Vector2(0.080, -2.7), Vector2(0.023, -2.7)], 0.45)
			_disc(out, a, Vector2(0, 1.235), 0.250, 0.45)
			_disc(out, s, Vector2(0, 1.235), 0.225, 0.45)
		1:   # a broad stripe with a fine one either side, nose and wing tips dipped to match
			_top(out, a, [Vector2(-0.17, 2.6), Vector2(0.17, 2.6), Vector2(0.17, 0.4), Vector2(-0.17, 0.4)], 0.45)
			_top(out, a, [Vector2(-0.17, -0.9), Vector2(0.17, -0.9), Vector2(0.06, -2.7), Vector2(-0.06, -2.7)], 0.45)
			_pair(out, s, [Vector2(0.200, 2.6), Vector2(0.225, 2.6), Vector2(0.225, 0.4), Vector2(0.200, 0.4)], 0.45)
			_pair(out, s, [Vector2(0.200, -0.9), Vector2(0.225, -0.9), Vector2(0.090, -2.7), Vector2(0.075, -2.7)], 0.45)
			_top(out, a, [Vector2(-0.6, 2.6), Vector2(0.6, 2.6), Vector2(0.6, 2.03), Vector2(-0.6, 2.03)])
			_top(out, s, [Vector2(-0.6, 1.99), Vector2(0.6, 1.99), Vector2(0.6, 1.955), Vector2(-0.6, 1.955)])
			_side(out, a, [Vector2(2.6, 0.1), Vector2(2.05, 0.1), Vector2(2.05, 1.2), Vector2(2.6, 1.2)], 0.75)
			_side(out, a, [Vector2(-1.95, 0.1), Vector2(-2.8, 0.1), Vector2(-2.8, 1.2), Vector2(-1.95, 1.2)], 0.75)
		2:   # ivory above the waist, wine below, and a gold line where they meet
			_side(out, s, [Vector2(2.6, 0.415), Vector2(1.0, 0.515), Vector2(1.0, 1.3), Vector2(2.6, 1.3)], -0.70, 0.70)
			_side(out, a, [Vector2(2.6, 0.445), Vector2(1.0, 0.545), Vector2(1.0, 1.3), Vector2(2.6, 1.3)], -0.70, 0.70)
			_side(out, s, [Vector2(1.0, 0.515), Vector2(-1.0, 0.585), Vector2(-1.0, 1.3), Vector2(1.0, 1.3)], -0.70, 0.70)
			_side(out, a, [Vector2(1.0, 0.545), Vector2(-1.0, 0.615), Vector2(-1.0, 1.3), Vector2(1.0, 1.3)], -0.70, 0.70)
			_side(out, s, [Vector2(-1.0, 0.585), Vector2(-2.8, 0.470), Vector2(-2.8, 1.3), Vector2(-1.0, 1.3)], -0.70, 0.70)
			_side(out, a, [Vector2(-1.0, 0.615), Vector2(-2.8, 0.500), Vector2(-2.8, 1.3), Vector2(-1.0, 1.3)], -0.70, 0.70)
			_side(out, s, [Vector2(2.6, 0.72), Vector2(-2.8, 0.72), Vector2(-2.8, 1.3), Vector2(2.6, 1.3)], 0.75)
			_side(out, a, [Vector2(2.6, 0.75), Vector2(-2.8, 0.75), Vector2(-2.8, 1.3), Vector2(2.6, 1.3)], 0.75)


static func _wedge(out: Array[Cut], look: int, a: Color, s: Color) -> void:
	match look:
		0:   # arrows folded into one another down the nose, echoed on the pods
			for k in 3:
				_arrow(out, a if k < 2 else s, 2.12 - k * 0.25, 0.15 - k * 0.035, -0.62, 0.79)
			for k in 3:
				_side(out, a if k < 2 else s, [Vector2(0.02 - k * 0.24, 0.45), Vector2(-0.12 - k * 0.24 + k * 0.03, 0.45), Vector2(-0.40 - k * 0.24 + k * 0.03, 0.1), Vector2(-0.26 - k * 0.24, 0.1)], 0.88, 1.2)
		1:   # the shaded faces of a folded crane
			var deep := Color("#a83a35")
			_top(out, a, [Vector2(0, 2.5), Vector2(1.2, 1.95), Vector2(0.30, 1.30)], 0.0, 0.62)
			_top(out, s, [Vector2(0, 2.5), Vector2(-1.2, 1.95), Vector2(-0.30, 1.30)], 0.0, 0.62)
			_top(out, deep, [Vector2(0, 2.10), Vector2(0.30, 1.30), Vector2(0, 0.55)], 0.2, 0.75)
			_top(out, a, [Vector2(0, 2.10), Vector2(-0.30, 1.30), Vector2(0, 0.55)], 0.2, 0.75)
			_side(out, a, [Vector2(0.62, 0.40), Vector2(-0.10, 0.75), Vector2(-0.10, 0.1)], 0.60, 1.2)
			_side(out, s, [Vector2(-0.10, 0.75), Vector2(-0.10, 0.1), Vector2(-0.62, 0.50)], 0.60, 1.2)
			_side(out, deep, [Vector2(-0.62, 0.50), Vector2(-1.10, 0.80), Vector2(-1.10, 0.1)], 0.60, 1.2)
			_side(out, s, [Vector2(1.74, 0.6), Vector2(1.74, 1.1), Vector2(2.2, 1.1), Vector2(2.2, 0.6)], 0.79)
			_side(out, deep, [Vector2(1.18, 0.6), Vector2(1.18, 1.1), Vector2(0.8, 1.1), Vector2(0.8, 0.6)], 0.79)
			_pair(out, a, [Vector2(0.46, -1.8), Vector2(1.2, -1.8), Vector2(1.2, -2.6)], 1.0)
		2:   # signal bars: broad yellow slants over the nose and the pods
			for k in 3:
				_top(out, a, [Vector2(-1.3, 2.62 - k * 0.62), Vector2(1.3, 1.42 - k * 0.62), Vector2(1.3, 1.12 - k * 0.62), Vector2(-1.3, 2.32 - k * 0.62)], 0.0, 0.62)
				_side(out, a if k != 1 else s, [Vector2(0.10 - k * 0.36, 0.9), Vector2(-0.08 - k * 0.36, 0.9), Vector2(-0.42 - k * 0.36, 0.1), Vector2(-0.24 - k * 0.36, 0.1)], 0.60, 1.2)
			_side(out, a, [Vector2(1.18, 0.6), Vector2(1.18, 1.1), Vector2(0.8, 1.1), Vector2(0.8, 0.6)], 0.79)
			_pair(out, a, [Vector2(0.60, -1.7), Vector2(0.86, -1.7), Vector2(0.86, -2.6), Vector2(0.60, -2.6)], 1.0)


## Cuts one triangle along the shapes. Returns [[corners, colour], ...]: each corner as shares of the triangle's own three, so whatever
## the triangle carries can be carried over; a null colour is plain bodywork. Empty when nothing touches it.
static func cut(a: Vector3, b: Vector3, c: Vector3, design: Array[Cut]) -> Array:
	var box := AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.0001)
	var done: Array = []
	var rest: Array[PackedVector3Array] = []
	for k in range(design.size() - 1, -1, -1):
		var shape := design[k]
		if not shape.box.intersects(box):
			continue
		var far: Array[Vector3] = []   # how far outside each plane the three corners are
		var misses := false
		for p in shape.planes:
			var d := Vector3(p.distance_to(a), p.distance_to(b), p.distance_to(c))
			if minf(d.x, minf(d.y, d.z)) > -0.0001:
				misses = true
				break
			if maxf(d.x, maxf(d.y, d.z)) > 0.0001:
				far.append(d)
		if misses:
			continue
		if rest.is_empty():
			rest.append(PackedVector3Array([Vector3.RIGHT, Vector3.UP, Vector3.BACK]))
		var left: Array[PackedVector3Array] = []
		for piece in rest:
			var inside := piece
			var off: Array[PackedVector3Array] = []
			for d in far:
				var halves := _halve(inside, d)
				if halves[1].size() > 2:
					off.append(halves[1])
				inside = halves[0]
				if inside.size() < 3:
					break
			if inside.size() < 3:
				left.append(piece)   # it only came near: keep it whole
			else:
				done.append([inside, shape.colour])
				left.append_array(off)
		rest = left
		if rest.is_empty():
			break
	if done.is_empty():
		return []
	for piece in rest:
		done.append([piece, null])
	return done


## As cut(), for a triangle that takes one colour all over.
static func _covered(at: Vector3, design: Array[Cut]) -> Array:
	for k in range(design.size() - 1, -1, -1):
		if design[k].box.has_point(at) and design[k].planes.all(func(p: Plane) -> bool: return p.distance_to(at) <= 0.0):
			return [[PackedVector3Array([Vector3.RIGHT, Vector3.UP, Vector3.BACK]), design[k].colour]]
	return []


## Both sides of a cut: [inside, outside].
static func _halve(piece: PackedVector3Array, d: Vector3) -> Array[PackedVector3Array]:
	var inside := PackedVector3Array()
	var outside := PackedVector3Array()
	for i in piece.size():
		var p := piece[i]
		var q := piece[(i + 1) % piece.size()]
		var u := p.dot(d)
		var v := q.dot(d)
		if u <= 0.00005:
			inside.append(p)
		if u >= -0.00005:
			outside.append(p)
		if (u > 0.00005 and v < -0.00005) or (u < -0.00005 and v > 0.00005):
			var m := p.lerp(q, u / (u - v))
			inside.append(m)
			outside.append(m)
	return [inside, outside]


## Paints a car's plain triangles with a design. `shade` says how strongly each corner takes the body colour (below zero: not bodywork).
## Triangles smaller than `whole` take one colour, whatever covers their middle: far away nobody sees the steps. `uv` and `klass` may be
## empty. Returns the five lists again, with the cut triangles in place of the old ones.
static func paint(design: Array[Cut], body: Color, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray,
		shade: PackedFloat32Array, uv := PackedVector2Array(), klass := PackedFloat32Array(), whole := 0.0) -> Array:
	var v2 := PackedVector3Array()
	var n2 := PackedVector3Array()
	var c2 := PackedColorArray()
	var uv2 := PackedVector2Array()
	var klass2 := PackedFloat32Array()
	var from := PaperKit.lin(body)
	# Most triangles lie within one slice of the car, and only need the shapes that reach into it.
	var slices: Array[Array] = []
	for k in 24:
		var from_z := -FAR + k * 0.25
		slices.append(design.filter(func(shape: Cut) -> bool:
			return shape.box.position.z <= from_z + 0.2501 and shape.box.end.z >= from_z - 0.0001))
	var copied := 0
	var copy := func(first: int, to: int) -> void:   # everything untouched since the last cut, in one go
		v2.append_array(v.slice(first, to))
		n2.append_array(n.slice(first, to))
		c2.append_array(c.slice(first, to))
		uv2.append_array(uv.slice(first, to))
		klass2.append_array(klass.slice(first, to))
	for i in range(0, v.size(), 3):
		var pieces: Array = []
		if shade[i] >= 0.0:
			var first := floori((v[i].z + FAR) * 4.0)
			var one := first >= 0 and first < 24 and floori((v[i + 1].z + FAR) * 4.0) == first and floori((v[i + 2].z + FAR) * 4.0) == first
			var near: Array[Cut] = slices[first] if one else design
			if whole > 0.0 and (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).length() < 2.0 * whole:
				pieces = _covered((v[i] + v[i + 1] + v[i + 2]) / 3.0, near)
			else:
				pieces = cut(v[i], v[i + 1], v[i + 2], near)
		if pieces.is_empty():
			continue
		copy.call(copied, i)
		copied = i + 3
		for piece: Array in pieces:
			var corners: PackedVector3Array = piece[0]
			var change := PaperKit.lin(piece[1]) - from if piece[1] != null else Color(0, 0, 0, 0)
			for k in range(1, corners.size() - 1):
				for w: Vector3 in [corners[0], corners[k], corners[k + 1]]:
					var much := w.x * shade[i] + w.y * shade[i + 1] + w.z * shade[i + 2]
					var tint := c[i] * w.x + c[i + 1] * w.y + c[i + 2] * w.z
					v2.append(v[i] * w.x + v[i + 1] * w.y + v[i + 2] * w.z)
					n2.append((n[i] * w.x + n[i + 1] * w.y + n[i + 2] * w.z).normalized())
					c2.append(Color(clampf(tint.r + change.r * much, 0.0, 1.0), clampf(tint.g + change.g * much, 0.0, 1.0),
						clampf(tint.b + change.b * much, 0.0, 1.0), c[i].a))
					if not uv.is_empty():
						uv2.append(uv[i] * w.x + uv[i + 1] * w.y + uv[i + 2] * w.z)
					if not klass.is_empty():
						klass2.append(klass[i])
	copy.call(copied, v.size())
	return [v2, n2, c2, uv2, klass2]
