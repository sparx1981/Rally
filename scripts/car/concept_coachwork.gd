extends RefCounted
## The concept cars' and dune buggies' shared parts: floor, wishbone mounts, canopy and seats. Metres, +Z nose. Each concept's own bodywork
## is in concept_bodies.gd.
const C := preload("res://scripts/car/coachwork.gd")
const Bodies := preload("res://scripts/car/concept_bodies.gd")
const DARK := Color("#20262b")
const METAL := Color("#9ca8b0")
const I := Transform3D.IDENTITY

static func handles(style: String) -> bool:
	return style.begins_with("concept_") or style in ["scorpion", "sandrail"]

static func profile(style: String) -> Dictionary:
	var buggy := style in ["scorpion", "sandrail"]
	var relay := style == "concept_relay"
	# Canopy height: Apex and Wedge sit lower than the rest so the five prototypes read differently.
	var cab := .88 if buggy else (.60 if style == "concept_apex" else (.58 if style == "concept_wedge" else .70))
	return {"L": 4.6 if buggy else (4.9 if relay else 4.65), "W": 2.18 if buggy else 2.14,
		"low": .32 if buggy else .36, "nose": .22 if buggy else .12, "bon": 1.7,
		"tail": .34, "deck": .7, "cab": cab, "cab_f": .72,
		"cab_r": -1.02, "rake": .47, "back": .22, "ride": .48 if buggy else .20,
		"wr": .62 if buggy else .43, "ww": .46 if buggy else .38, "axle_extra": .16 if buggy else .09,
		"wing": "none", "arches": false, "lamps": "rect"}

static func panel(b: PaperKit.Builder, a: Vector3, bb: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	C.panel(b,a,bb,c,d,n,col)

static func rod(b: PaperKit.Builder, a: Vector3, end: Vector3, r: float, col: Color) -> void:
	var axis := (end-a).normalized()
	var t := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(t)
	for j in 10:
		var u := r*(t*cos(TAU*j/10.)+v*sin(TAU*j/10.))
		var w := r*(t*cos(TAU*(j+1)/10.)+v*sin(TAU*(j+1)/10.))
		panel(b,a+u,end+u,end+w,a+w,u+w,col)

static func spring(b: PaperKit.Builder, a: Vector3, end: Vector3, col: Color) -> void:
	rod(b,a,end,.027,METAL)
	var axis := (end-a).normalized()
	var u := axis.cross(Vector3.FORWARD).normalized()
	var v := axis.cross(u)
	var previous := a+u*.073
	for j in range(1,65):
		var t := j/64.
		var point := a.lerp(end,t)+.073*(u*cos(t*TAU*8.)+v*sin(t*TAU*8.))
		C.rod(b,previous,point,.014,col)
		previous=point
	rod(b,a-axis*.035,a+axis*.045,.085,DARK)
	rod(b,end-axis*.045,end+axis*.035,.085,DARK)

## Smooth longitudinal loft with an elliptical upper cross section.
static func loft(b: PaperKit.Builder, sections: Array, col: Color, center_x := 0.0, steps := 20, skirts := true, floor_y := .24) -> void:
	for j in range(sections.size()-1):
		var a: Vector4 = sections[j]
		var e: Vector4 = sections[j+1]
		for k in steps:
			var t := PI*k/steps
			var u := PI*(k+1)/steps
			panel(b,Vector3(center_x+a.z*cos(t),a.y+a.w*sin(t),a.x),Vector3(center_x+e.z*cos(t),e.y+e.w*sin(t),e.x),
				Vector3(center_x+e.z*cos(u),e.y+e.w*sin(u),e.x),Vector3(center_x+a.z*cos(u),a.y+a.w*sin(u),a.x),Vector3(cos((t+u)/2),sin((t+u)/2),0),col)
		if not skirts:
			continue
		for side: float in [-1,1]:
			panel(b,Vector3(center_x+side*a.z,a.y,a.x),Vector3(center_x+side*e.z,e.y,e.x),Vector3(center_x+side*e.z,floor_y,e.x),Vector3(center_x+side*a.z,floor_y,a.x),Vector3.RIGHT*side,col)

# Each station gives longitudinal position, half-width and rise above the sill.
# Lower powers flatten the crown and bring the sides closer to vertical.
const CANOPIES := {
	"concept_apex": {"power": 1.00, "sections": [
		Vector3(1.09, 0.12, 0.025),
		Vector3(0.75, 0.32, 0.13),
		Vector3(0.28, 0.47, 0.389),
		Vector3(-0.17, 0.54, 0.555),
		Vector3(-0.47, 0.55, 0.58),
		Vector3(-0.78, 0.49, 0.49),
		Vector3(-1.03, 0.24, 0.2)]},
	"concept_halo": {"power": 0.87, "sections": [
		Vector3(0.85, 0.19, 0.03),
		Vector3(0.72, 0.48, 0.31),
		Vector3(0.48, 0.585, 0.565),
		Vector3(0.12, 0.614, 0.73),
		Vector3(-0.37, 0.604, 0.722),
		Vector3(-0.77, 0.522, 0.54),
		Vector3(-1.03, 0.24, 0.2)]},
	"concept_relay": {"power": 0.51, "sections": [
		Vector3(0.79, 0.44, 0.03),
		Vector3(0.66, 0.55, 0.16),
		Vector3(0.45, 0.58, 0.39),
		Vector3(0.17, 0.595, 0.65),
		Vector3(-0.51, 0.595, 0.66),
		Vector3(-0.75, 0.56, 0.61),
		Vector3(-1.03, 0.38, 0.22)]},
	"concept_wedge": {"power": 0.57, "sections": [
		Vector3(0.98, 0.27, 0.025),
		Vector3(0.7, 0.42, 0.135),
		Vector3(0.31, 0.51, 0.295),
		Vector3(-0.31, 0.535, 0.555),
		Vector3(-0.57, 0.53, 0.56),
		Vector3(-0.79, 0.48, 0.525),
		Vector3(-0.91, 0.39, 0.17)]},
	"concept_aurelia": {"power": 1.00, "sections": [
		Vector3(0.86, 0.12, 0.025),
		Vector3(0.64, 0.39, 0.21),
		Vector3(0.34, 0.55, 0.48),
		Vector3(-0.04, 0.58, 0.67),
		Vector3(-0.48, 0.56, 0.65),
		Vector3(-0.82, 0.46, 0.48),
		Vector3(-1.03, 0.24, 0.2)]},
}

static func _glass_point(section: Vector3, j: int, power: float) -> Vector3:
	var angle := PI * j / 28.0
	var x := cos(angle)
	return Vector3(section.y * signf(x) * pow(absf(x), power),
			.58 + section.z * pow(maxf(0., sin(angle)), power), section.x)

static func _canopy(b: PaperKit.Builder, glass: PaperKit.Builder, style: String, paint: Color) -> void:
	var shape: Dictionary = CANOPIES[style]
	var sections: Array = shape.sections
	var previous := PackedVector3Array()
	for n in sections.size():
		var row := PackedVector3Array()
		for j in 29:
			row.append(_glass_point(sections[n], j, shape.power))
		for j in 28:
			if n > 0:
				var angle := PI * (j + .5) / 28.
				panel(glass, previous[j], row[j], row[j+1], previous[j+1],
						Vector3(cos(angle), sin(angle), 0), Color("#344c59"))
			if n in [0, 3, 5, 6]:
				var lift := Vector3.UP * .006
				rod(b, row[j] + lift, row[j+1] + lift, .012 if n == 3 else .018, paint if n == 5 else DARK)
		previous = row
	for side: float in [-1, 1]:
		if style == "concept_aurelia":
			rod(b, Vector3(side*.43,.59,.65), Vector3(side*.56,.59,-.65), .017, DARK)
		else:
			rod(b, Vector3(side*sections[1].y,.585,sections[1].x),
					Vector3(side*sections[4].y,.585,sections[4].x), .017, DARK)

static func build(b: PaperKit.Builder, glass: PaperKit.Builder, det: Dictionary, p: Dictionary, car: Dictionary) -> void:
	var style: String = car.style
	var paint: Color = car.body
	var accent: Color = car.accent
	var buggy := style in ["scorpion", "sandrail"]
	var length: float = p.L
	var axle := length*.5-.8
	var wheel_x := float(p.W)*.5-.1+float(p.axle_extra)
	var radius: float = p.wr
	# Lower tub, carbon splitter, individual diffuser fences and undercut sills.
	b.box(Vector3(0,.25 if not buggy else .52,0),Vector3(1.36,.10,length*.86),I,DARK)
	# The buggies show where their arms are held; the smooth bodies hide it.
	for side: float in ([-1,1] if buggy else []):
		for zsign: float in [-1,1]:
			for level: float in [-.12,.12]:
				for fore: float in [-.27,.27]:
					var inner := Vector3(side*.39,radius+level+.08,axle*zsign+fore)
					rod(b,inner-Vector3(0,0,.035),inner+Vector3(0,0,.035),.051,DARK)
	if buggy:
		_build_buggy(b,p,car)
	else:
		Bodies.build(b, det.bf, det.br, length, car)
		_canopy(b, glass, style, paint)
		for side: float in [-1,1]:
			b.box(Vector3(side*.29,.51,-.30),Vector3(.36,.10,.52),I,DARK)
			b.box(Vector3(side*.29,.73,-.56),Vector3(.36,.44,.09),Transform3D(Basis(Vector3.RIGHT,-.16),Vector3.ZERO),DARK)
			rod(b,Vector3(side*.62,.68,.16),Vector3(side*.85,.77,.16),.025,DARK)
			b.box(Vector3(side*.86,.79,.16),Vector3(.18,.075,.12),I,paint)
		if style == "concept_relay":
			rod(b,Vector3(0,1.24,-.5),Vector3(0,1.81,-.5),.008,DARK)
			b.box(Vector3(0,1.25,-.5),Vector3(.26,.052,.07),I,accent)
		return
	# Flush fasteners along each sill and scuttle.
	for side: float in [-1,1]:
		for j in 12:
			var z := .3-j*.14
			rod(b,Vector3(side*.755,.48,z),Vector3(side*.774,.48,z),.014,METAL)


static func _build_buggy(b: PaperKit.Builder,p: Dictionary,car: Dictionary) -> void:
	var paint: Color=car.body
	var accent: Color=car.accent
	var scorpion: bool=car.style=="scorpion"
	for side: float in [-1,1]:
		var x:=side*.63
		var points: Array[Vector3]=[Vector3(x,.63,1.85),Vector3(x,.72,.7),Vector3(x*.86,1.68,.10),Vector3(x*.86,1.68,-.65),Vector3(x,.68,-1.55)]
		for j in range(points.size()-1):
			rod(b,points[j],points[j+1],.044,DARK)
		rod(b,Vector3(x,.62,1.3),Vector3(x,.62,-1.65),.048,DARK)
		rod(b,Vector3(x,.62,.7),Vector3(x,1.3,-.60),.035,DARK)
		if scorpion:
			loft(b,[Vector4(.80,.78,.15,.06),Vector4(.40,.90,.17,.16),Vector4(-.40,1.03,.18,.15),Vector4(-1.40,1.15,.21,.14)],paint,side*.48,10,true,.72)
			for zsign: float in [-1,1]:
				var face:=Transform3D(Basis(Vector3.UP,PI*.5*side),Vector3(side*.88,.68,zsign*.93))
				b.card(PaperKit.rrect(.53,.19,.09,0,0),face,accent,{"thick":.10,"edge":.02,"lip":.01})
				b.card(PaperKit.circle(.09,0,0,24),face.translated_local(Vector3(0,0,.06)),DARK,{"thick":.015,"edge":.008})
				for j in 6:
					b.card(PaperKit.circle(.015,cos(j*TAU/6)*.13,sin(j*TAU/6)*.13,8),face.translated_local(Vector3(0,0,.065)),METAL,{"thick":.005})
		b.box(Vector3(side*.29,.70,-.23),Vector3(.42,.13,.55),I,DARK)
		b.box(Vector3(side*.29,1.02,-.51),Vector3(.42,.61,.10),I,DARK)
		for z in [.1,-.65]:
			rod(b,Vector3(-.54,1.68,z),Vector3(.54,1.68,z),.044,DARK)
		rod(b,Vector3(side*.54,1.68,-.65),Vector3(-side*.60,.70,-1.3),.035,DARK)
	loft(b,[Vector4(2.23,.75,.35,.04),Vector4(1.36,.82,.31,.08),Vector4(.7,.90,.42,.05)],paint,0.,12,false)
	if scorpion:
		loft(b,[Vector4(-.75,1.20,.55,.08),Vector4(-1.4,1.23,.63,.10),Vector4(-2.03,1.16,.48,.05)],paint,0.,16,true,.93)
	else:
		b.box(Vector3(0,1.71,-.25),Vector3(1.12,.04,.83),I,paint)
	b.box(Vector3(0,.80,-1.5),Vector3(.70,.44,.59),I,METAL.darkened(.4))
	for side: float in [-1,1]:
		var face:=Transform3D(Basis(Vector3.UP,PI),Vector3(side*.27,1.03,-1.86))
		b.card(PaperKit.circle(.20,0,0,24),face,DARK,{"thick":.06,"edge":.01})
		b.box(Vector3(side*.46,1.11,-2.06),Vector3(.21,.06,.025),I,Color("#d82e22"),Color(-1,0,0),true)
		C.reflector(b,Vector3(side*.25,.81,2.25),.075,.075)
	rod(b,Vector3(-.48,1.29,-1.45),Vector3(-.48,2.14,-1.45),.009,DARK)

## The fixed housings are in the shell. Only the impellers turn.
static func fan_rotors(body: Node3D, style: String, mat: Material) -> Array[Node3D]:
	var rotors: Array[Node3D] = []
	if style not in ["scorpion", "sandrail"]:
		return rotors
	var b := PaperKit.Builder.new()
	b.card(PaperKit.circle(.044, 0, 0, 14), I, DARK, {"thick": .024, "lip": .002})
	for blade in 7:
		var xf := Transform3D(Basis(Vector3.BACK, TAU * blade / 7.0), Vector3.ZERO)
		b.box(Vector3(.095, .012, 0), Vector3(.158, .042, .018), xf, METAL)
	var mesh := b.mesh(true)
	for side: float in [-1.0, 1.0]:
		var rotor := Node3D.new()
		rotor.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(side * .27, 1.03, -1.903))
		var blades := MeshInstance3D.new()
		blades.mesh = mesh
		blades.material_override = mat
		rotor.add_child(blades)
		body.add_child(rotor)
		rotors.append(rotor)
	return rotors


static func prints(car: Dictionary, number: int) -> ArrayMesh:
	var b := PaperKit.Builder.new(21)
	var buggy: bool = car.style in ["scorpion", "sandrail"]
	var paint: Color = car.body
	var accent: Color = car.accent
	for side: float in [-1, 1]:
		var x := side * .99
		var y := .46
		var z := -.32
		if buggy:
			x = side * .712
			y = .92
			z = -.15
			var armour := Transform3D(Basis(Vector3.UP, side * PI * .5), Vector3(x, y, z))
			b.card(PaperKit.rrect(.92, .34, .09, 0, 0), armour,
				paint, {"thick": .045, "edge": .012, "lip": .008})
			b.box(Vector3(x + side * .018, y - .13, z), Vector3(.014, .046, .67), I, accent)
			x += side * .032
			y += .17   # the middle of the plate
		var lean := 0.0
		if not buggy:
			var layout: Dictionary = Bodies.LAYOUT[car.style]
			var at: Vector3 = layout.number
			x = side * at.x
			y = at.y
			z = at.z
			lean = layout.lean
		var face := Transform3D(Basis(Vector3.UP, side * PI * .5) * Basis(Vector3.RIGHT, -lean), Vector3(x, y, z))
		b.card(PaperKit.rrect(.29, .23, .018, 0, -.115), face, Color("#e9e8db"),
			{"thick": .006, "edge": 0., "lip": 0.})
		CarModel._print_number(b, number, face.translated_local(Vector3(0, 0, .009)), .19, DARK)
	if car.style == "concept_relay" and int(car.get("look", 0)) == 0:
		# The bonnet roundel (concept_liveries.gd) carries the number as well.
		CarModel._print_number(b, number, Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -PI * .5 + .05), Vector3(0, .645, 1.235)), .24, DARK)
	if car.style == "scorpion":
		b.box(Vector3(0, 1.716, -.28), Vector3(1.08, .044, .78), I, paint)
	return b.mesh()
