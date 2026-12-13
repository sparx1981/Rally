extends RefCounted
## Folded exterior panels. Dimensions and axle centres use the same frame as the driving model.

# Roof width relative to the sill, wing projection and crown height, in metres for the last two.
const SECTIONS := {
	"classic": Vector3(.74,.075,.115), "mini": Vector3(.93,.045,.045),
	"escort": Vector3(.82,.095,.09), "stratos": Vector3(.65,.115,.09),
	"groupb_rwd": Vector3(.72,.14,.14), "quattro": Vector3(.88,.125,.09),
	"t16": Vector3(.82,.17,.12), "groups": Vector3(.63,.16,.16),
	"integrale": Vector3(.91,.105,.08), "gt4": Vector3(.73,.09,.07),
	"impreza": Vector3(.82,.095,.10), "evo": Vector3(.87,.105,.07),
	"wrc": Vector3(.79,.135,.10), "rally2": Vector3(.87,.09,.065),
	"rally1": Vector3(.76,.16,.13), "estate": Vector3(.95,.045,.04),
	"suv": Vector3(.95,.095,.075), "truck": Vector3(.83,.145,.15),
}

static func panel(b: PaperKit.Builder, a: Vector3, c: Vector3, d: Vector3, e: Vector3, outward: Vector3, color: Color) -> void:
	var normal := (c-a).cross(e-a).normalized()
	if normal.is_zero_approx():
		normal = (d-c).cross(a-c).normalized()
	if normal.dot(outward) < 0:
		normal = -normal
	b.quad(a,c,d,e,normal,PaperKit.lin(color))


static func rod(b: PaperKit.Builder, a: Vector3, end: Vector3, radius: float, color: Color) -> void:
	var axis := (end-a).normalized()
	var tangent := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var side := axis.cross(tangent)
	for i in 6:
		var angle := TAU*i/6
		var u := radius*(tangent*cos(angle)+side*sin(angle))
		var v := radius*(tangent*cos(angle+TAU/6)+side*sin(angle+TAU/6))
		panel(b,a+u,end+u,end+v,a+v,u+v,color)


# Each bead joins the outer opening to the body side with three folded surfaces.
static func wing(b: PaperKit.Builder, style: String, p: Dictionary, side: float, axle: float, color: Color,
		inner_skin: PaperKit.Builder = null) -> void:
	var section: Vector3 = SECTIONS.get(style,Vector3(.86,.075,.06))
	var block := style in ["quattro","integrale","groupb_rwd","groups","t16","suv","truck"]
	var r: float = p.wr+.075
	var projection := section.y*(1.24 if axle<0 and style in ["groups","stratos","t16","groupb_rwd"] else 1.)
	var previous: Array[Vector3] = []
	var previous_deck := 0.0
	for j in 15:
		var angle := PI*clampf((j-1)/12.,0,1)
		var lift := -.065 if j==0 or j==14 else 0.
		var arc := sin(angle)
		var crown := minf(1.,arc*1.24) if block else arc
		var base := Vector3(side*(p.W*.5+.004),p.wr+lift,axle)
		var radial := Vector3(0,arc,cos(angle))
		var outside := Vector3.RIGHT*side
		var lip := base+radial*r+outside*projection
		var ridge := base+Vector3(0,crown*(r+section.z*.58),(r+.055)*cos(angle))+outside*(projection+.012)
		var shoulder := base+Vector3(0,crown*(r+section.z),(r+.14)*cos(angle))
		var z := shoulder.z
		var front := float(p.L)*.5
		var deck_y := float(p.ride)+float(p.low)
		if z>front-.25:
			deck_y=lerpf(deck_y-.04,float(p.ride)+float(p.nose),clampf((z-front+.25)/.25,0.,1.))
		elif z < -front+float(p.deck):
			deck_y=lerpf(float(p.ride)+float(p.tail),deck_y,clampf((z+front)/float(p.deck),0.,1.))
		var landing := Vector3(side*p.W*.35,maxf(deck_y-.022,shoulder.y-.14),z)
		var row: Array[Vector3] = [base+radial*r-outside*.085,lip,ridge,shoulder,landing]
		if j and b != null:
			panel(b,previous[0],row[0],row[1],previous[1],-radial,color.darkened(.49))
			panel(b,previous[1],row[1],row[2],previous[2],outside,color.darkened(.09))
			panel(b,previous[2],row[2],row[3],previous[3],radial+outside,color)
			if arc>.1:
				panel(b,previous[3],row[3],row[4],previous[4],Vector3.UP,color)
		if j and inner_skin != null:
			# Close the seat-facing end of the arch behind its crown.
			if j == 9:
				for k in range(2,4):
					var left := row[k]
					var right := row[k+1]
					var drop := Vector3.DOWN * .58
					panel(inner_skin, left, right, right+drop, left+drop, Vector3.FORWARD, color.darkened(.22))
			# Return the overhanging lip into the body at the scuttle cut.
			if j > 9:
				var inset := -outside * .25 + Vector3.DOWN * .25
				panel(inner_skin, previous[2], ridge, ridge+inset, previous[2]+inset,
					Vector3.FORWARD - outside, color.darkened(.35))
			var a := previous[4]
			var end := landing
			panel(inner_skin, a, end, Vector3(end.x - side * 0.028, deck_y - 0.067, end.z),
				Vector3(a.x - side * 0.028, previous_deck - 0.067, a.z), -outside, color.darkened(0.13))
		previous=row
		previous_deck = deck_y


# Cut a real opening in each panel. The rubber seal lies between the paint and a single glazed quad.
static func window(b: PaperKit.Builder, glazing: PaperKit.Builder, corners: Array[Vector3], normal: Vector3, paint: Color, border: Vector2) -> void:
	var frame: Array[Vector3] = []
	var aperture: Array[Vector3] = []
	for i in 4:
		var across := corners[[1,0,3,2][i]]-corners[i]
		var vertical := corners[3-i]-corners[i]
		frame.append(corners[i]+across*border.x+vertical*border.y)
		aperture.append(frame[i]+across.normalized()*.013+vertical.normalized()*.013)
	for i in 4:
		var j := (i+1)%4
		panel(b,corners[i],corners[j],frame[j],frame[i],normal,paint)
		panel(b,frame[i],frame[j],aperture[j],aperture[i],normal,Color("#454341"))
	panel(glazing,aperture[0],aperture[1],aperture[2],aperture[3],normal,Color.WHITE)


const ROOF_CROWN := 0.043


static func cabin(b: PaperKit.Builder, glazing: PaperKit.Builder, style: String, cab: PackedVector2Array, width: float, paint: Color, belts: Color) -> void:
	var cfg: Vector3 = SECTIONS.get(style,Vector3(.85,.075,.06))
	var half := width*.5
	var outline: Array[Vector3] = []
	for i in 4:
		outline.append(Vector3(half if i<2 else half*cfg.x,cab[i].y,cab[i].x))
	var rear := outline[0]
	var front := outline[1]
	var header := outline[2]
	var rail := outline[3]
	var mirror := Vector3(-1,1,1)
	window(b,glazing,[front*mirror,front,header,header*mirror],Vector3.BACK,paint,Vector2(.045,.075))
	window(b,glazing,[rear,rear*mirror,rail*mirror,rail],Vector3.FORWARD,paint,Vector2(.05,.09))
	var top := Vector3.UP * ROOF_CROWN
	var ridge_f := Vector3(header.x*.79,header.y,header.z)+top
	var ridge_r := Vector3(rail.x*.79,rail.y,rail.z)+top
	panel(b,ridge_f*mirror,ridge_f,ridge_r,ridge_r*mirror,Vector3.UP,paint)
	for ends: Array in [[header,ridge_f,Vector3.BACK],[rail,ridge_r,Vector3.FORWARD]]:
		var edge: Vector3 = ends[0]
		var ridge: Vector3 = ends[1]
		var normal: Vector3 = ends[2]
		panel(b,edge*mirror,edge,ridge,ridge*mirror,normal,paint)
	var metal := Color("#ada99d")
	var trim := Color("#49484a")
	for s: float in [-1,1]:
		var flip := Vector3(s,1,1)
		panel(b,header*flip,rail*flip,ridge_r*flip,ridge_f*flip,Vector3.UP,paint)
		var sill_rear := rear*flip
		var sill_front := front*flip
		var upper_front := header*flip
		var upper_rear := rail*flip
		var count := 3 if style in ["estate","suv","integrale"] else (1 if style in ["stratos","groups","classic","truck"] else 2)
		for j in count:
			var lo := float(j)/count
			var hi := float(j+1)/count
			window(b,glazing,[sill_rear.lerp(sill_front,lo),sill_rear.lerp(sill_front,hi),upper_rear.lerp(upper_front,hi),upper_rear.lerp(upper_front,lo)],Vector3.RIGHT*s,paint,Vector2(.041,.085))
		var seat := Vector3(s*half*.49,front.y+.10,lerpf(front.z,rear.z,.58))
		var h := header.y-front.y
		var recline := Transform3D(Basis(Vector3.RIGHT,-.17),seat)
		var bucket := PackedVector2Array([Vector2(-.17,.03),Vector2(-.16,h*.39),Vector2(-.11,h*.51),Vector2(.11,h*.51),Vector2(.16,h*.39),Vector2(.17,.03)])
		b.card(bucket,recline,trim,{"thick":.115,"lip":.012,"edge":.018})
		for bolster: float in [-1,1]:
			var edge := Vector3(bolster*.134,h*.26,.058)
			rod(b,recline*edge,recline*(edge+Vector3(bolster*.026,h*.20,.04)),.027,trim.lightened(.14))
		b.box(Vector3(0,h*.56,-.013),Vector3(width*.13,h*.20,.11),recline,trim.lightened(.1))
		for strap: float in [-.05,.05]:
			b.box(Vector3(strap,h*.24,.057),Vector3(.033,h*.4,.012),recline,belts)
		rod(b,upper_rear*Vector3(.9,1,1)-Vector3.UP*.055,sill_front*Vector3(.81,1,1),.021,metal)
		rod(b,upper_rear*Vector3(.9,1,1)-Vector3.UP*.055,sill_rear*mirror*.99,.023,metal)
	b.box(Vector3(0,front.y+.045,front.z-.17),Vector3(width*.87,.1,.21),Transform3D(),trim)
	b.box(Vector3(0,front.y+.02,(front.z+rear.z)*.5),Vector3(width*.93,.045,front.z-rear.z),Transform3D(),trim.darkened(.2))

	# The deck under the windows is a flat slab, so give the cabin depth and things to look at: door cards with armrests,
	# a raised centre tunnel with gear lever and handbrake, rubber floor mats, pedals, a dash hood, an extinguisher
	# and a rear parcel shelf.
	var floor_top := front.y + .045
	var cabin_len := front.z - rear.z
	var card_col := trim.lightened(.10)
	var tunnel_col := trim.lightened(.05)
	for s2: float in [-1, 1]:
		var wall_x := s2 * (half - .04)
		b.box(Vector3(wall_x, front.y + .045, (front.z + rear.z) * .5 + .02), Vector3(.03, .07, cabin_len - .34), Transform3D(), card_col)                 # door card, flush with the sill
		b.box(Vector3(wall_x - s2 * .02, front.y + .06, front.z - .30), Vector3(.02, .035, .15), Transform3D(), metal.darkened(.25))                          # door pull
		for k in 3:
			b.box(Vector3(wall_x - s2 * .02, front.y + .032 + k * .014, rear.z + .5), Vector3(.01, .008, .13), Transform3D(), trim.darkened(.4))              # speaker slots
		b.box(Vector3(s2 * half * .49, floor_top + .006, front.z - .66), Vector3(half * .72, .012, .95), Transform3D(), trim.lightened(.12))                  # floor mat
		for rib in 6:
			b.box(Vector3(s2 * half * .49, floor_top + .014, front.z - .30 - rib * .15), Vector3(half * .66, .006, .04), Transform3D(), trim.darkened(.25))   # mat ribs
	b.box(Vector3(0, floor_top + .05, (front.z + rear.z) * .5), Vector3(.2, .1, cabin_len - .5), Transform3D(), tunnel_col)
	b.box(Vector3(0, floor_top + .095, (front.z + rear.z) * .5 + .12), Vector3(.012, .12, .012), Transform3D(), metal)                                   # gear lever
	b.box(Vector3(0, floor_top + .16, (front.z + rear.z) * .5 + .12), Vector3(.045, .045, .045), Transform3D(), trim.darkened(.5))                        # knob
	b.box(Vector3(.065, floor_top + .1, (front.z + rear.z) * .5 - .12), Vector3(.025, .02, .22), Transform3D(), metal.darkened(.2))                      # handbrake
	for k in 3:
		b.box(Vector3(half * .48 - .07 + k * .07, floor_top + .02, front.z - .2 + k * 0.0), Vector3(.045 if k else .06, .012, .05), Transform3D().rotated(Vector3.RIGHT, -.5), metal)   # pedals
	b.box(Vector3(half * .48, front.y + .13, front.z - .15), Vector3(.34, .05, .1), Transform3D(), trim.darkened(.25))                                       # instrument hood
	b.box(Vector3(-half * .50, floor_top + .1, front.z - .42), Vector3(.075, .19, .075), Transform3D(), Color("#c23b2d"))                                    # extinguisher
	b.box(Vector3(-half * .50, floor_top + .205, front.z - .42), Vector3(.05, .025, .05), Transform3D(), metal)
	b.box(Vector3(0, front.y + .055, rear.z + .2), Vector3(width * .8, .03, .3), Transform3D(), trim.darkened(.1))                                         # parcel shelf

	var wheel := Vector3(half*.48,front.y+.135,front.z-.32)
	var wheel_top := Vector3(0,.89,-.46)
	for k in 16:
		var a := TAU*k/16.
		var d := a+TAU/16.
		rod(b,wheel+.112*(Vector3.RIGHT*cos(a)+wheel_top*sin(a)),wheel+.112*(Vector3.RIGHT*cos(d)+wheel_top*sin(d)),.012,trim)
	for k in 3:
		var a := TAU*k/3.-PI*.5
		rod(b,wheel,wheel+.11*(Vector3.RIGHT*cos(a)+wheel_top*sin(a)),.012,metal)


static func equipment(b: PaperKit.Builder, style: String, p: Dictionary, paint: Color, accent: Color) -> void:
	var w: float = p.W
	var axle: float = p.L*.5-.8
	var top: float = p.ride+p.low
	var charcoal := Color("#423e3a")
	var alloy := Color("#b1afa5")
	for s: float in [-1,1]:
		if style in ["buggy","truck","suv"]:
			for z: float in [axle,-axle]:
				var hub := Vector3(s*(w*.5-.13),p.wr,z)
				for arm: float in [-.25,.25]:
					rod(b,Vector3(s*w*.19,p.wr-.08,z+arm),hub-Vector3.UP*.07,.032,alloy)
				var tower := Vector3(s*w*.29,p.wr+.36,z-.08)
				rod(b,tower,hub,.042,charcoal)
				rod(b,tower,tower.lerp(hub,.58),.062,accent)
		if style in ["groups","t16","groupb_rwd","stratos","rally1","wrc"]:
			var base := Transform3D(Basis(Vector3.UP,s*PI*.5),Vector3(s*(w*.5+.045),top-.09,-axle+.54))
			var duct := PackedVector2Array([Vector2(-.22,-.07),Vector2(.18,-.055),Vector2(.25,.14),Vector2(-.19,.10)])
			b.card(duct,base,charcoal,{"thick":.045,"edge":.01,"lip":.0})
			for fin in 3:
				b.box(Vector3(0,-.03+fin*.046,.032),Vector3(.35,.012,.032),base,paint)
		if style=="mini":
			for y: float in [.22,.41]:
				b.box(Vector3(s*(w*.5+.031),p.ride+y,.42),Vector3(.045,.032,.105),Transform3D(),alloy)
		if style=="truck":
			rod(b,Vector3(s*w*.36,top+.48,p.cab_r),Vector3(s*w*.34,top+.09,-axle-.2),.049,charcoal)
		if style in ["suv","truck"]:
			b.box(Vector3(s*w*.28,p.ride+.024,p.L*.5+.10),Vector3(.085,.09,.12),Transform3D(),accent)

	# The exposed trailing edge is visible from the chase camera. Desert cars carry
	# a turned-up stone guard, while the latest works cars have a finned exit ramp.
	var desert := style in ["buggy", "truck", "suv"]
	if desert or style in ["rally1", "wrc", "groups"]:
		var back: float = -p.L * .5
		var exit := Vector3(0, p.ride + .065, back - .055)
		var inlet := Vector3(0, p.ride - .018, back + .38)
		var span := Vector3.RIGHT * w * (.34 if desert else .40)
		panel(b, exit - span, exit + span, inlet + span, inlet - span,
			Vector3(0, -1, -.25), alloy if desert else charcoal)
		rod(b, exit - span, exit + span, .014, alloy if desert else charcoal)
		for fraction: float in [-.78, -.26, .26, .78]:
			var offset := span * fraction
			if desert:
				rod(b, exit + offset, inlet + offset, .012, alloy.darkened(.24))
			else:
				panel(b, exit + offset, inlet + offset, inlet + offset - Vector3.UP * .025,
					exit + offset - Vector3.UP * .089, Vector3.RIGHT, charcoal)


## Loft the bonnet from a narrow centre panel out over both wheel openings.
## Axle stations and deck corners are sampled exactly so the arch bead and bonnet print meet the skin.
static func shell(b: PaperKit.Builder, style: String, p: Dictionary, deck: PackedVector2Array, paint: Color) -> void:
	var spec: Vector3 = SECTIONS.get(style,Vector3(.85,.075,.06))
	var half: float = p.W*.5
	var wz: float = p.L*.5-.8
	var radius: float = p.wr+.075
	var floor_y: float = p.ride+.05
	var stations: Array[float] = []
	for corner in deck:
		stations.append(corner.x)
	for s: float in [-1,1]:
		for j in 13:
			stations.append(s*wz+radius*cos(PI*j/12.))
	stations.sort()
	for s: float in [-1,1]:
		var last: Array[Vector3] = []
		var last_z := -INF
		for z in stations:
			if absf(z-last_z)<.0001:
				continue
			last_z=z
			var y := deck[-1].y
			for i in deck.size()-1:
				if z>=deck[i+1].x-.0001 and z<=deck[i].x+.0001:
					y=remap(z,deck[i].x,deck[i+1].x,deck[i].y,deck[i+1].y)
					break
			var gap := absf(absf(z)-wz)
			var arch := floor_y
			if gap<=radius+.0001:
				arch=maxf(floor_y,p.wr+sqrt(maxf(0,radius*radius-gap*gap)))
			var rise := exp(-pow(gap/(radius*1.07),2.0))
			var crest := maxf(arch+.045,y-.012+rise*spec.z)
			var xdir := Vector3.RIGHT*s
			var row: Array[Vector3] = [Vector3(0,y,z),Vector3(s*half*.58,y,z),
				Vector3(s*half*.81,lerpf(y,crest,.85),z),Vector3(s*half*.93,crest,z),
				Vector3(s*half,maxf(arch+.009,crest-.065),z),Vector3(s*half,arch,z),
				Vector3(s*half*.55,arch,z),Vector3(s*half*.55,floor_y,z),Vector3(0,floor_y,z)]
			for i in row.size()-1:
				if last.size():
					var normal := Vector3.UP if i<4 else (xdir if i in [4,6] else Vector3.DOWN)
					panel(b,last[i],row[i],row[i+1],last[i+1],normal,paint if i<5 else paint.darkened(.55))
			if last.is_empty() or z==stations[-1]:
				var end_dir := Vector3.BACK*signf(z)
				for i in 4:
					var a := row[i]
					var d := row[i+1]
					panel(b,a,d,Vector3(d.x,floor_y,z),Vector3(a.x,floor_y,z),end_dir,paint)
			last=row


## A pressed reflector bowl, rolled bezel and warm central bulb, all in the shell draw call.
static func reflector(b: PaperKit.Builder, center: Vector3, rx: float, ry: float) -> void:
	var bulb := center+Vector3.BACK*.014
	var light := PaperKit.lin(Color("#fff3cf"),0.)
	for k in 20:
		var a := Vector2.from_angle(TAU*k/20.)
		var d := Vector2.from_angle(TAU*(k+1)/20.)
		var u := Vector3(a.x*rx,a.y*ry,0)
		var v := Vector3(d.x*rx,d.y*ry,0)
		var lip := center+Vector3.BACK*.036
		panel(b,center+u*1.13,center+v*1.13,lip+v,lip+u,Vector3.BACK,Color("#c1bcb2"))
		var shell := Color("#c5bdaa").lerp(Color("#fcf5dd"),.5+.45*sin(TAU*k/20.))
		panel(b,lip+u,lip+v,bulb+v*.24,bulb+u*.24,Vector3.BACK,shell)
		b.tri3(bulb,bulb+u*.24,bulb+v*.24,Vector3.BACK,light,light,light)


static func nose_details(b: PaperKit.Builder, style: String, p: Dictionary, body: Color, accent: Color) -> void:
	var half: float = p.L*.5
	var w: float = p.W
	var top: float = p.ride+p.low
	var base: float = p.ride
	var dark := Color("#433f3f")
	var face := Transform3D(Basis.IDENTITY,Vector3(0,0,half+.044))
	if style in ["rally1","wrc","rally2","impreza","evo","groups","groupb_rwd","quattro","t16"]:
		var height := .105 if style in ["groups","groupb_rwd"] else .17
		var width := w*(.55 if style in ["rally1","wrc","groups"] else .44)
		var bottom := base+.048
		var duct := PackedVector2Array([Vector2(-width*.50,bottom),Vector2(width*.50,bottom),Vector2(width*.43,bottom+height),Vector2(-width*.43,bottom+height)])
		b.card(duct,face,dark,{"thick":.045,"edge":.018,"lip":.01})
		for k in 3:
			b.box(Vector3(0,bottom+.023+k*height*.29,.027),Vector3(width*.82,.009,.012),face,Color("#9a9990"))
		for k in 6:
			b.box(Vector3((k-2.5)*width*.136,bottom+height*.5,.031),Vector3(.008,height*.86,.013),face,dark)
	for s: float in [-1,1]:
		if style in ["groups","groupb_rwd","rally1","evo","gt4","wrc"]:
			var z: float = half-p.bon*.48
			var hood := Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(s*w*.20,top+.012,z))
			var cut := PackedVector2Array([Vector2(-.12,-.19),Vector2(.12,-.16),Vector2(.095,.20),Vector2(-.09,.20)])
			b.card(cut,hood,dark,{"thick":.015,"edge":.012,"lip":.0})
			for blade in 4:
				b.box(Vector3(0,-.13+blade*.075,.019),Vector3(.177,.018,.026),hood,body)
		if style in ["rally1","groups"]:
			for tier in 2:
				var a := Vector3(s*w*.44,base+.09+tier*.12,half-.04)
				var tip := a+Vector3(s*.13,.045,-.28)
				b.slab(a,a+Vector3(0,0,-.36),tip+Vector3(0,0,-.18),tip,.018,dark if tier else accent)
		if style=="classic":
			var z := half-.24
			var x := s*w*.33
			var shell := PackedVector2Array([Vector2(z-.49,top-.04),Vector2(z-.24,top+.075),Vector2(z,top+.06),Vector2(half,base+p.nose-.012),Vector2(z,base+p.nose-.08)])
			b.prism(shell,x-.12,x+.12,Transform3D(),body)


static func buggy_frame(b: PaperKit.Builder, p: Dictionary, paint: Color, accent: Color) -> void:
	var floor_y: float = p.ride
	for s: float in [-1,1]:
		var sill := Vector3(s*.57,floor_y+.16,.62)
		var hoop := Vector3(s*.48,floor_y+1.17,-.48)
		rod(b,sill,hoop,.034,paint)
		rod(b,hoop,Vector3(s*.50,floor_y+.36,-1.42),.041,paint)
		var seat := Transform3D(Basis(Vector3.RIGHT,-.16),Vector3(s*.26,floor_y+.25,-.23))
		b.box(Vector3.ZERO,Vector3(.37,.14,.40),seat,Color("#434146"))
		b.box(Vector3(0,.22,-.15),Vector3(.34,.40,.085),seat,Color("#565156"))
		b.box(Vector3(0,.48,-.14),Vector3(.20,.15,.095),seat,Color("#514e4d"))
		for belt: float in [-.075,.075]:
			b.box(Vector3(belt,.24,-.099),Vector3(.036,.36,.016),seat,accent)
		for z: float in [-.90,.90]:
			var top := Vector3(s*.46,floor_y+.42,z-.1)
			var hub := Vector3(s*.86,floor_y-.01,z)
			var axis := (hub-top).normalized()
			var side := axis.cross(Vector3.BACK).normalized()
			var along := axis.cross(side)
			var last := top+side*.055
			for k in 25:
				var t := (k+1)/25.
				var point := top.lerp(hub,t*.78)+.055*(side*cos(t*TAU*5)+along*sin(t*TAU*5))
				rod(b,last,point,.013,accent)
				last=point


## Door shuts, folded rocker, tail valance and wing seams all sit on the sheet that carries the paint.
static func panel_joints(b: PaperKit.Builder, style: String, p: Dictionary, paint: Color) -> void:
	var width: float = p.W
	var top: float = p.ride+p.low
	var end: float = p.L*.5
	var opening: float = end-.8-p.wr-.075
	var seam := paint.darkened(.35).lerp(Color("#463d36"),.24)
	var four_doors := style in ["integrale","impreza","evo","estate","suv","rally2","rally1"]
	var bottom: float = p.ride+.085
	for s: float in [-1,1]:
		var x := s*(width*.5+.018)
		var sill := Vector3(x,bottom,opening)
		var tail := Vector3(x,bottom,-opening)
		var sill_offset := Vector3(s*.036,-.02,0)
		panel(b,sill,tail,tail+sill_offset,sill+sill_offset,Vector3.UP,paint.lightened(.05))
		panel(b,sill+sill_offset,tail+sill_offset,tail+sill_offset-Vector3.UP*.045,sill+sill_offset-Vector3.UP*.045,Vector3.RIGHT*s,paint.darkened(.15))
		var front_shut := Vector3(x,top-.072,minf(opening-.04,p.cab_f))
		var rear_shut := Vector3(x,top-.072,-opening+.06)
		for shut: Vector3 in [front_shut,rear_shut]:
			var foot := Vector3(x,bottom+.03,shut.z*.87)
			rod(b,shut,foot,.007,seam)
		if four_doors:
			var joint := front_shut.lerp(rear_shut,.53)
			rod(b,joint,Vector3(x,bottom+.03,joint.z-.045),.008,seam)
			b.box(rear_shut+Vector3(s*.014,-.016,.11),Vector3(.025,.031,.13),Transform3D(),seam)
		# The bonnet shut lines turn along the deck towards the lamps.
		var aft: float = maxf(p.cab_f,end-p.bon)+.025
		rod(b,Vector3(s*width*.273,top+.006,aft),Vector3(s*width*.273,top-.033,end-.255),.006,seam)
		var rear := Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,-end-.028))
		b.box(Vector3(s*width*.34,bottom+.019,.015),Vector3(width*.11,.028,.02),rear,Color("#b34c38"))


## A chunkier rear end for the chase camera, which sees the back of the car far more than any other view. Chosen per style by
## CarModel.REAR_VARIANT: "touring" is a full bumper bar with buffer ends; "wide" is a shallower valance for the low, wide-bodied cars.
## The bumper goes in the detachable rear-bumper mesh (it tears off in a crash like the others); the under-tray and badge are printed
## into the body.
static func rear_pack(b: PaperKit.Builder, bumper: PaperKit.Builder, variant: String, p: Dictionary, paint: Color, accent: Color, ink: Color, plate_y: float) -> void:
	var width: float = p.W
	var end: float = p.L * .5
	var y0: float = p.ride
	var I := Transform3D()
	var wide := variant == "wide"
	var depth := .085 if wide else .12
	var height := .13 if wide else .15
	var zc := -end - depth * .5
	bumper.box(Vector3(0, y0 + .105, zc), Vector3(width * (.97 if wide else .985), height, depth), I, ink)
	bumper.box(Vector3(0, y0 + .105 + height * .5 + .012, zc - .004), Vector3(width * (.975 if wide else .99), .024, depth + .008), I, accent.darkened(.08))
	if not wide:
		for s: float in [-1, 1]:
			bumper.box(Vector3(s * width * .475, y0 + .115, -end - .07), Vector3(.07, .17, .14), I, ink.lightened(.1))
	# Red reflector strips on the bumper ends, as on rally cars, and a dark tray under the bumper that grounds the rear.
	for s: float in [-1, 1]:
		bumper.box(Vector3(s * width * .33, y0 + .105, -end - depth - .004), Vector3(.22, .05, .012), I, Color("#c8402f"))
	b.box(Vector3(0, y0 + .03, -end - .05), Vector3(width * .8, .04, .2), I, ink)
	# A pale badge above the plate.
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -end - .026))
	b.box(Vector3(0, plate_y + .115, .012), Vector3(.11, .038, .018), back, Color("#d8d4cc"))
	b.box(Vector3(0, plate_y + .115, .022), Vector3(.075, .016, .01), back, accent)
