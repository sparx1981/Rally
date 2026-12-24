extends Node3D
## The co-driver's notes on the dashboard: a notebook, clipboard, ring binder, map roller, card stack or tablet to suit the car's age. The
## page shows the stage's own notes, five at a time, and a marker sits beside the next one. The stand is part of the cockpit's mesh; only
## the writing and the marker are drawn on top, and the writing is rebuilt only when the page turns.

const Trim := preload("res://scripts/car/car_trim.gd")
const Coachwork := preload("res://scripts/car/coachwork.gd")

const ROWS := 5
const PAGE := Vector2(0.245, 0.200)
const INK := Color("#2b3350")
const RED := Color("#b8362a")
const WORDS := {"jump": "JUMP", "crest": "CREST", "splash": "FORD", "chicane": "CHICANE", "bridge": "BRIDGE", "tunnel": "TUNNEL",
	"underpass": "UNDER", "ice": "ICE", "truss": "BRIDGE", "finish": "FINISH"}
## What each body style carries: the kind of notes, the lean of the page and the colour of the paper.
const KINDS := {
	"classic": ["cards", 0.62, "#f1e3bf"], "mini": ["spiral", 0.70, "#f6efdc"], "beetle": ["board", 0.60, "#f4e8c8"],
	"berlinette": ["cards", 0.55, "#eadcb6"], "escort": ["spiral", 0.66, "#f3ead2"], "capri": ["board", 0.52, "#f7f0de"],
	"gtv6": ["spiral", 0.55, "#efe6cf"], "stratos": ["cards", 0.52, "#f2e6c4"], "estate": ["binder", 0.62, "#f6f1e4"],
	"m1": ["board", 0.45, "#f0ead8"], "r5": ["binder", 0.66, "#f5edd6"], "quattro": ["spiral", 0.68, "#f7f2e2"],
	"t16": ["board", 0.66, "#f4ecd4"], "sixr4": ["binder", 0.66, "#efe8d2"], "groupb_rwd": ["spiral", 0.52, "#f3e9cc"],
	"celica": ["binder", 0.56, "#f7f1e0"], "gt4": ["spiral", 0.56, "#f2ebd8"], "cossie": ["board", 0.62, "#f7f3e6"],
	"e36": ["binder", 0.60, "#f4eedc"], "integrale": ["spiral", 0.68, "#f6eed8"], "impreza": ["board", 0.62, "#f3ecd8"],
	"evo": ["spiral", 0.66, "#f8f3e4"], "pikes": ["board", 0.50, "#f1e8cc"],
	"suv": ["roller", 0.72, "#f0e2bd"], "patrol": ["roller", 0.72, "#efe0b8"], "truck": ["roller", 0.74, "#f2e4c0"],
	"groups": ["tablet", 0.52, "#132028"], "wrc": ["tablet", 0.60, "#10202a"], "rally1": ["tablet", 0.56, "#161b2b"],
	"rally2": ["tablet", 0.64, "#1a2320"],
}

var _notes: Array = []
var _page := -1
var _row := -1
var _next := 0
var _lit := false
var _lines := MeshInstance3D.new()
var _marker := MeshInstance3D.new()
var _seed := 0


## Where the page stands: on the dash at `x`, beside the dials, turned to the driver and kept clear of the raked windscreen.
static func place(style: String, p: Dictionary, x: float, dash_top: float, dash_z: float) -> Transform3D:
	var lean: float = KINDS.get(style, KINDS.evo)[1]
	var size := clampf(float(p.cab) * 1.75, 0.78, 1.0)
	if style == "beetle":   # its upright screen brings the whole dash close to the driver
		size = 0.66
		x += 0.10
	var rise := PAGE.y * size * sin(lean)
	var run := PAGE.y * size * cos(lean)
	var sill: float = float(p.ride) + float(p.low)
	var glass: float = float(p.cab_f) - float(p.rake) * (dash_top + rise + 0.05 - sill) / float(p.cab)
	var at := Vector3(x, dash_top + 0.022 + rise * 0.5, minf(dash_z + 0.05, glass - run * 0.5 - 0.02))
	var face := Basis(Vector3.LEFT, Vector3(0, sin(lean), cos(lean)), Vector3(0, cos(lean), -sin(lean)))
	return Transform3D(Basis(Vector3.UP, -0.34) * face.scaled(Vector3.ONE * size), at)


## The stand and paper, in the cockpit's own mesh.
static func stand(b: PaperKit.Builder, face: Transform3D, style: String, car: Dictionary) -> void:
	var kind: String = KINDS.get(style, KINDS.evo)[0]
	var paper := Color(KINDS.get(style, KINDS.evo)[2])
	var accent := Color(car["accent"])
	if accent.get_luminance() < 0.12:
		accent = Color(car["stripe"])
	var steel := Color("#a9a69c")
	var dark := Color("#322f30")
	var w := PAGE.x
	var h := PAGE.y
	# A folded card foot behind the page.
	b.box(Vector3(0, -h * 0.30, -0.028), Vector3(w * 0.5, h * 0.36, 0.030), face, dark)
	match kind:
		"spiral":
			b.box(Vector3(0, 0, -0.011), Vector3(w + 0.018, h + 0.014, 0.008), face, accent)
			_sheets(b, face, paper, 3)
			for k in 11:
				var x := (k - 5) * w * 0.088
				b.box(Vector3(x, h * 0.5 + 0.003, 0.003), Vector3(0.006, 0.020, 0.012), face, steel)
		"board":
			b.box(Vector3(0, 0.004, -0.010), Vector3(w + 0.028, h + 0.036, 0.008), face, Color("#8a6238"))
			_sheets(b, face, paper, 2)
			b.box(Vector3(0, h * 0.5 + 0.004, 0.004), Vector3(w * 0.36, 0.022, 0.014), face, steel)
			b.box(Vector3(0, h * 0.5 + 0.016, 0.006), Vector3(w * 0.15, 0.016, 0.012), face, steel.darkened(0.15))
			# A pencil on a string down the side.
			b.box(Vector3(w * 0.5 + 0.006, -0.010, 0.004), Vector3(0.008, h * 0.62, 0.008), face, Color("#e0a030"))
			b.box(Vector3(w * 0.5 + 0.006, -0.010 - h * 0.34, 0.004), Vector3(0.006, h * 0.06, 0.006), face, dark)
		"binder":
			b.box(Vector3(0, 0, -0.012), Vector3(w + 0.034, h + 0.020, 0.010), face, accent.darkened(0.12))
			_sheets(b, face, paper, 4)
			for k in 3:
				b.box(Vector3(-w * 0.5 + 0.004, (k - 1) * h * 0.32, 0.004), Vector3(0.024, 0.007, 0.012), face, steel)
			for k in 4:   # index tabs down the right-hand side
				b.box(Vector3(w * 0.5 + 0.008, h * (0.34 - k * 0.20), -0.003), Vector3(0.018, h * 0.15, 0.002), face,
					[Color("#c8553d"), Color("#e0a83c"), Color("#5b8f6a"), Color("#4a78a8")][k])
		"cards":
			for k in 4:   # a loose stack held by a bulldog clip and a rubber band
				var turn := face * Transform3D(Basis(Vector3.BACK, [0.05, -0.04, 0.02, 0.0][k]), Vector3(0, 0, -0.010 + k * 0.003))
				b.box(Vector3.ZERO, Vector3(w, h, 0.0022), turn, paper.darkened(0.12 - k * 0.04))
			b.box(Vector3(-w * 0.34, h * 0.5 + 0.001, 0.002), Vector3(0.040, 0.026, 0.016), face, dark)
			b.box(Vector3(0, -h * 0.5 + 0.010, 0.0012), Vector3(w + 0.006, 0.006, 0.0022), face, accent)
		"roller":
			b.box(Vector3(0, 0, -0.016), Vector3(w + 0.050, h + 0.050, 0.018), face, Color("#6b5a44"))
			_sheets(b, face, paper, 1)
			for end: float in [-1.0, 1.0]:
				var axle := Vector3(0, end * (h * 0.5 + 0.006), -0.002)
				Coachwork.rod(b, face * (axle - Vector3.RIGHT * w * 0.5), face * (axle + Vector3.RIGHT * w * 0.5), 0.015, paper.darkened(0.10))
				b.box(axle + Vector3(w * 0.5 + 0.018, 0, 0), Vector3(0.016, 0.030, 0.030), face, dark)
				b.box(axle - Vector3(w * 0.5 + 0.018, 0, 0), Vector3(0.016, 0.030, 0.030), face, dark)
		"tablet":
			b.box(Vector3(0, 0, -0.009), Vector3(w + 0.030, h + 0.030, 0.014), face, Color("#17181b"))
			b.quad(face * Vector3(-w * 0.5, -h * 0.5, 0), face * Vector3(w * 0.5, -h * 0.5, 0), face * Vector3(w * 0.5, h * 0.5, 0),
				face * Vector3(-w * 0.5, h * 0.5, 0), face.basis.z.normalized(), PaperKit.lin(paper, 0.0))
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:   # rubber bumpers
				b.box(Vector3(corner.x * (w * 0.5 + 0.010), corner.y * (h * 0.5 + 0.010), -0.008), Vector3(0.026, 0.026, 0.022), face, accent)


## `count` sheets, each a little out of line with the one below; the top one is ruled.
static func _sheets(b: PaperKit.Builder, face: Transform3D, paper: Color, count: int) -> void:
	for k in count:
		var off := (count - 1 - k) * 0.0025
		b.box(Vector3(off, -off, -0.003 - off), Vector3(PAGE.x, PAGE.y, 0.002), face, paper.darkened(off * 24.0))


func setup(style: String, car: Dictionary, notes: Array, mat: Material) -> void:
	_lit = KINDS.get(style, KINDS.evo)[0] == "tablet"
	_seed = hash(str(car["id"]))
	_notes = notes.duplicate()
	if _notes.is_empty():   # a preview without a stage
		for k in 5:
			_notes.append({"kind": "corner", "sev": [4, 2, 6, 3, 5][k], "dir": 1.0 if k % 2 else -1.0, "hairpin": false, "s0": k * 90.0, "s1": k * 90.0 + 30.0})
	_notes.append({"kind": "finish", "s0": INF, "s1": INF})
	for mi: MeshInstance3D in [_lines, _marker]:
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var b := PaperKit.Builder.new(61)
	var tint := PaperKit.lin(Color("#ffb03a") if _lit else RED, 0.0 if _lit else 1.0)
	b.tri3(Vector3(-0.007, 0.010, 0), Vector3(-0.007, -0.010, 0), Vector3(0.009, 0, 0), Vector3.BACK, tint, tint, tint)
	_marker.mesh = b.mesh()
	advance(0.0)


## Called every few metres with the car's place on the stage.
func advance(s: float) -> void:
	if _next > 0 and float(_notes[_next - 1].s1) > s + 30.0:
		_next = 0   # a new lap, or put back on the road further behind
	while _next < _notes.size() - 1 and float(_notes[_next].s1) < s:
		_next += 1
	var page := floori(float(_next) / ROWS)
	if page != _page:
		_page = page
		_lines.mesh = _write_page()
	var row := _next % ROWS
	if row != _row:
		_row = row
		_marker.position = Vector3(-PAGE.x * 0.5 + 0.012, _line_y(row), 0.0025)


func _line_y(row: int) -> float:
	return PAGE.y * (0.5 - (row + 0.72) / (ROWS + 0.45))


func _write_page() -> ArrayMesh:
	var b := PaperKit.Builder.new(62)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + _page
	var ink := Color("#e8f1ee") if _lit else INK
	var glow := 0.0 if _lit else 1.0
	var first := _page * ROWS
	var left := -PAGE.x * 0.5
	for row in ROWS:
		var y := _line_y(row)
		var rule := PaperKit.lin(Color("#2f4a56") if _lit else Color("#a9b9c4"), glow)
		_stroke(b, Vector2(left + 0.024, y - 0.0165), Vector2(-left - 0.008, y - 0.0165), 0.0006, rule)
		if first + row >= _notes.size():
			continue
		var note: Dictionary = _notes[first + row]
		# A hand never writes quite level.
		var lean := 0.0 if _lit else rng.randf_range(-0.035, 0.035)
		var line := Transform3D(Basis(Vector3.BACK, lean), Vector3(0, y + (0.0 if _lit else rng.randf_range(-0.0015, 0.0015)), 0.0015))
		if note.kind == "corner":
			var tight := bool(note.hairpin) or int(note.sev) <= 2
			var tint := (Color("#ff7a5c") if _lit else RED) if tight else ink
			var side := -1.0 if float(note.dir) < 0.0 else 1.0
			_arrow(b, Vector2(left + 0.044, y - 0.014), side, PI * 0.95 if note.hairpin else lerpf(2.1, 0.4, (clampf(note.sev, 1, 6) - 1.0) / 5.0), PaperKit.lin(tint, glow))
			Trim.write(b, line.translated_local(Vector3(-0.017, 0, 0)), ("HP" if note.hairpin else str(int(note.sev))) + ("L" if side < 0.0 else "R"), 0.027, 0.07, tint, glow)
		else:
			var word: String = WORDS.get(str(note.kind), str(note.kind).to_upper())
			Trim.write(b, line.translated_local(Vector3(-0.026, 0, 0)), word, 0.022, 0.125, ink, glow)
		if first + row + 1 < _notes.size() - 1:
			var gap := roundi((float(_notes[first + row + 1].s0) - float(note.s1)) * 0.1) * 10
			if gap >= 20:
				Trim.write(b, line.translated_local(Vector3(0.083, 0, 0)), str(gap), 0.019, 0.052, ink.lerp(Color("#7f8a90"), 0.45), glow)
	return b.mesh()


static func _stroke(b: PaperKit.Builder, a: Vector2, z: Vector2, half: float, colour: Color) -> void:
	var side := (z - a).normalized().orthogonal() * half
	b.quad(Vector3(a.x - side.x, a.y - side.y, 0.0012), Vector3(z.x - side.x, z.y - side.y, 0.0012), Vector3(z.x + side.x, z.y + side.y, 0.0012),
		Vector3(a.x + side.x, a.y + side.y, 0.0012), Vector3.BACK, colour)


## A road arrow: straight up, then round by `bend` radians to the `side`, with a head.
static func _arrow(b: PaperKit.Builder, foot: Vector2, side: float, bend: float, colour: Color) -> void:
	var at := foot
	var heading := 0.0
	for k in 5:
		var step := Vector2(side * sin(heading), cos(heading)) * (0.0098 if k == 0 else 0.0070)
		_stroke(b, at - step * 0.12, at + step * 1.12, 0.0022, colour)
		at += step
		heading += bend * 0.25
	var ahead := Vector2(side * sin(heading - bend * 0.25), cos(heading - bend * 0.25))
	var across := ahead.orthogonal() * 0.0070
	var tip := at + ahead * 0.0110
	b.tri3(Vector3(at.x - across.x, at.y - across.y, 0.0012), Vector3(at.x + across.x, at.y + across.y, 0.0012), Vector3(tip.x, tip.y, 0.0012),
		Vector3.BACK, colour, colour, colour)
