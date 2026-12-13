extends "res://scripts/car/hopper_exterior.gd"
## Each fixed fitting is baked into a single batch. The wheel face is
## instanced four times under the original, independently rotating pivots.
var mounts: Array[Dictionary] = []
var hub_style := "Rally"
var hub_pose := Transform3D.IDENTITY


func mount(part: String, p: Vector3, size := Vector3.ONE, rot := Basis.IDENTITY) -> void:
	mounts.append({"part":part,"pose":Transform3D(rot * Basis.from_scale(size),p)})


func configure(meta: Dictionary, profile: Dictionary, wheel: ArrayMesh, taper: float) -> void:
	kit_name = "Fleet"
	kit_prefix = "hopper_exterior_fleet_"
	finish_key = "fleet_exterior"
	var style := str(meta.style)
	var half: float = meta.length * .5
	var width: float = meta.width
	var radius: float = meta.wheel_r
	var buggy := style in ["scorpion","sandrail"]
	var concept := style.begins_with("concept_")
	var utility := style in ["suv","patrol","truck"]
	var heritage := style in ["classic","beetle","mini","escort","berlinette","capri","gtv6"]
	if buggy or utility:
		hub_style = "Cross"
	elif concept:
		hub_style = "Centre"
	elif heritage:
		hub_style = "Classic"
	var face := 0.0
	var bound := wheel.get_aabb()
	for v: Vector3 in wheel.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if Vector2(v.y,v.z).length() < radius*.225:
			face = maxf(face,v.x)
	var scale_r := radius/.4
	hub_pose = Transform3D(Basis.from_scale(Vector3(scale_r,scale_r,scale_r)),
			Vector3(clampf(face,bound.end.x-.035,bound.end.x),0,0))
	if buggy:
		for side: float in [-1,1]:
			mount("FanGuard",Vector3(.27*side,1.03,-1.95))
			mount("Outlet",Vector3(.36*side,.68,-1.90))
			mount("Brace",Vector3(.63*side,.62,0),Vector3(1.45,1.45,1.45),Basis(Vector3.UP,PI*.5))
			mount("Latch",Vector3(.54*side,1.68,-.68),Vector3(1.15,1.0,1.4),Basis(Vector3.RIGHT,PI*.5))
		mount("Cooler",Vector3(0,.744,2.214),Vector3(.49,.46,.7),Basis(Vector3.UP,PI))
		mount("Vent",Vector3(0,.899,1.39),Vector3(1.36,.86,1.36),Basis(Vector3.RIGHT,.109))
		mount("Cooler",Vector3(0,.733,-1.806),Vector3(.97,.94,1))
		mount("Brace",Vector3(0,.584,-1.79),Vector3(1.19,1.4,1.4))
		mount("Tow",Vector3(0,.56,-1.82))
		return
	if concept:
		for side: float in [-1,1]:
			mount("Outlet",Vector3(.47*side,.45,-2.325))
			if style != "concept_relay":
				mount("Latch",Vector3(.56*side,.951,-2.054))
			mount("Brace",Vector3(side*.977,.297,-.37),Vector3(1.22,.76,.67),Basis(Vector3.UP,-side*PI*.5))
			mount("Cooler",Vector3(side*.988,.48,-.35),Vector3(.64,.87,.47),Basis(Vector3.UP,-side*PI*.5))
			mount("Fin",Vector3(1.055*side,.30,half-.14),Vector3(1.5,1.21,1.64))
		mount("Cooler",Vector3(0,.479,-2.229),Vector3(1.11,.87,1.40))
		mount("Brace",Vector3(0,.343,-2.293),Vector3(1.72,.68,.6))
		return
	var ride: float = profile.ride
	var rear := -half
	mount("Outlet",Vector3(meta.exhaust[0]*(1.0-taper),ride+.015,rear-.177),Vector3(1.0-taper,1,1))
	var run: float = profile.bon-.25
	var tilt := Basis(Vector3.RIGHT,atan2(.04,run))
	for side: float in [-1,1]:
		var flap_z := rear+.8-radius-.12
		var fold := 1.0-taper*smoothstep(0.0,.42,absf(flap_z)-half+.42)
		var flap_h := (ride+.08)*.55
		mount("Flap",Vector3(side*(width*.5-.2)*fold,.13+flap_h*.5,flap_z-.019),
				Vector3(.93*fold,flap_h/.28,1))
		var length := maxf(.32,2*(half-.8-radius-.105))
		mount("Brace",Vector3(side*(width*.5+.047),ride+.061,0),
				Vector3(length,.62,.56),Basis(Vector3.UP,-side*PI*.5))
		if not heritage and not profile.get("louvres",false):
			mount("Vent",Vector3(side*width*.175,ride+float(profile.low)-.019,half-.25-run*.53),
					Vector3(.83,.84,minf(1.15,run*1.8)),tilt)
		if heritage or utility:
			mount("Latch",Vector3(side*width*.168*(1-taper),ride+float(profile.tail)*.77,rear-.009),Vector3.ONE*.86)
	if not heritage:
		mount("Tow",Vector3(width*.19,ride+.042,rear-.087),Vector3.ONE*.85)


func _build_parts(source: Node) -> void:
	var fixed := SurfaceTool.new()
	fixed.begin(Mesh.PRIMITIVE_TRIANGLES)
	for item in mounts:
		fixed.append_from(source.get_node(item.part).mesh,0,item.pose)
	mesh = _prepare(fixed.commit())
	var rotating := SurfaceTool.new()
	rotating.begin(Mesh.PRIMITIVE_TRIANGLES)
	rotating.append_from(source.get_node(hub_style).mesh,0,hub_pose)
	var trim := _prepare(rotating.commit())
	for hub in hubs:
		hub.mesh = trim
