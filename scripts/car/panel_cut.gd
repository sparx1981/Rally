extends MeshInstance3D
## Separate the dented skin along panel seams while retaining both UV channels.
var bounds: AABB
var pivot: Vector3
var axis: Vector3
var outward := Vector3.UP
var limit := 0.
var clock := 0.
var angle := 0.
var slots := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV2]


func configure(style: String, zone: String, p: Dictionary) -> bool:
	if style not in ["classic","escort","impreza","evo"]:
		return false
	var end: float = p.L*.5
	var top: float = p.ride+p.low
	var w: float = p.W*.5
	var opening: float = end-.875-p.wr
	if zone in ["left","right"]:
		var side := 1. if zone=="right" else -1.
		var front := minf(opening-.055,p.cab_f)
		var rear := maxf(-opening+.048,(p.cab_f+p.cab_r)*.5-.326)
		outward = Vector3.RIGHT*side
		pivot = Vector3(side*w,top,front)
		axis = -side*Vector3.UP
		limit = 7.
		bounds = AABB(Vector3(w-.19 if side>0 else -w-.09,p.ride+.113,rear),
			Vector3(.28,p.low-.143,front-rear))
	elif zone == "front" and style == "classic":
		var start := maxf(p.cab_f,end-p.bon)+.035
		pivot = Vector3(0,top,start)
		axis = Vector3.LEFT
		limit = 5.
		bounds = AABB(Vector3(-w*.54,top-.23,start),Vector3(w*1.08,.31,end-.262-start))
	elif zone == "rear" and style in ["classic","escort"]:
		var start := minf(p.cab_r,-end+p.deck)-.04
		pivot = Vector3(0,top,start)
		axis = Vector3.RIGHT
		limit = 6.
		bounds = AABB(Vector3(-w*.56,top-.26,-end+.13),Vector3(w*1.12,.33,start+end-.13))
	else:
		return false
	angle = limit*.7
	rattle(0.,0.,0.)
	return true


func rattle(dt: float, speed: float, shock: float) -> void:
	clock = fmod(clock+dt,TAU*100.)
	var force := clampf(speed*.035+shock*.22,0.,1.)
	var target := limit*(.72+force*(.15*sin(clock*17.)+.10*sin(clock*29.)))
	angle = lerpf(angle,target,1.-exp(-dt*22.))
	var turn := Basis(axis,deg_to_rad(angle))
	transform = Transform3D(turn,pivot-turn*pivot)
	if mirror:
		mirror.transform = transform


func _emit(dst: Array, poly: Array, recess := false) -> void:
	for i in range(1,poly.size()-1):
		for point in [poly[0],poly[i],poly[i+1]]:
			for k in slots.size():
				var value = point[k]
				if recess:
					match k:
						0: value -= outward*.012
						2: value = Color(.016,.012,.011)
						3: value = Vector2.RIGHT
				dst[slots[k]].append(value)


func _slice(poly: Array, dim: int, edge: float, direction: float, fixed: Array) -> Array:
	var inside := []
	var outside := []
	var a: Array = poly.back()
	var da: float = (a[0][dim]-edge)*direction
	for b in poly:
		var db: float = (b[0][dim]-edge)*direction
		if (da<0.) != (db<0.):
			var t := da/(da-db)
			var cut_point := []
			for k in slots.size():
				cut_point.append(a[k].lerp(b[k],t))
			inside.append(cut_point)
			outside.append(cut_point)
		if db>=0.:
			inside.append(b)
		else:
			outside.append(b)
		a = b
		da = db
	_emit(fixed,outside)
	return inside


func cut(source: Mesh) -> Mesh:
	var fixed := source.surface_get_arrays(0)
	# Godot regenerates tangents from the clipped UVs and normals.
	fixed[Mesh.ARRAY_TANGENT] = null
	if fixed[Mesh.ARRAY_TEX_UV] != null and not slots.has(Mesh.ARRAY_TEX_UV):
		slots.append(Mesh.ARRAY_TEX_UV)
	var moving := fixed.duplicate(true)
	for slot in slots:
		moving[slot].clear()
	var points: PackedVector3Array = fixed[Mesh.ARRAY_VERTEX]
	for i in range(0,points.size(),3):
		var lo := points[i].min(points[i+1]).min(points[i+2])
		var hi := points[i].max(points[i+1]).max(points[i+2])
		if lo.max(bounds.end) != bounds.end or hi.min(bounds.position) != bounds.position:
			continue
		var poly := []
		for j in range(i,i+3):
			var vertex := []
			for slot in slots:
				vertex.append(fixed[slot][j])
			poly.append(vertex)
		# Replace this triangle with the pieces on either side of the cut.
		fixed[Mesh.ARRAY_VERTEX][i+1] = points[i]
		fixed[Mesh.ARRAY_VERTEX][i+2] = points[i]
		for dim in 3:
			if poly.size() >= 3 and lo[dim]<bounds.position[dim]:
				poly = _slice(poly,dim,bounds.position[dim],1.,fixed)
			if poly.size() >= 3 and hi[dim]>bounds.end[dim]:
				poly = _slice(poly,dim,bounds.end[dim],-1.,fixed)
		_emit(moving,poly)
		_emit(fixed,poly,true)
	if moving[Mesh.ARRAY_VERTEX].is_empty():
		return source
	var lid := ArrayMesh.new()
	lid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,moving)
	mesh = lid
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,fixed)
	return result


# Split long edges once on first damage. Otherwise a dense printed number
# can sink through a door made from only two triangles.
static func refine(source: Array) -> Array:
	var channels := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV2]
	if source[Mesh.ARRAY_TEX_UV] != null:
		channels.append(Mesh.ARRAY_TEX_UV)
	var result := source.duplicate(true)
	result[Mesh.ARRAY_TANGENT] = null
	var v: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var stack: Array[Vector3i] = []
	for start in range(0,v.size(),3):
		var tri := Vector3i(start,start+1,start+2)
		var first := true
		stack.append(tri)
		while not stack.is_empty():
			tri = stack.pop_back()
			var a: Vector3 = source[0][tri.x]
			var b: Vector3 = source[0][tri.y]
			var c: Vector3 = source[0][tri.z]
			var ab := a.distance_squared_to(b)
			var bc := b.distance_squared_to(c)
			var ca := c.distance_squared_to(a)
			var longest := maxf(ab,maxf(bc,ca))
			if longest > .085:
				if longest == bc:
					tri = Vector3i(tri.y,tri.z,tri.x)
				elif longest == ca:
					tri = Vector3i(tri.z,tri.x,tri.y)
				var mid: int = source[0].size()
				for slot in channels:
					source[slot].append(source[slot][tri.x].lerp(source[slot][tri.y],.5))
				stack.append(Vector3i(tri.x,mid,tri.z))
				stack.append(Vector3i(mid,tri.y,tri.z))
			elif first:
				if tri.x != start or tri.y != start+1 or tri.z != start+2:
					for slot in channels:
						for k in 3:
							result[slot][start+k] = source[slot][tri[k]]
				first = false
			else:
				for slot in channels:
					for k in 3:
						result[slot].append(source[slot][tri[k]])
	return result
const Coach := preload("res://scripts/car/coachwork.gd")
var side_glass: MeshInstance3D
var mirror: MeshInstance3D
var rear_edge: Vector3
var rear_normal: Vector3


# Retain the fixed A/B pillars. The door carries its own folded upper rail,
# rubber channel, side light and mirror. Leave the windscreen untouched.
func fit_window(style: String, p: Dictionary, paint: Color, model: Dictionary) -> void:
	if outward.x == 0.:
		return
	var top: float = p.ride+p.low
	var sill := top-.01
	var w: float = p.W*.42
	var roof: float = top+p.cab_h
	var upper: float = w*Coach.SECTIONS[style].x
	var front := Vector3(0,sill,p.cab_f)+outward*w
	var rear := Vector3(0,sill,p.cab_r)+outward*w
	var header := Vector3(0,roof,p.cab_f-p.rake)+outward*upper
	var rail := Vector3(0,roof,p.cab_r+p.back)+outward*upper
	var fraction := .5 if style!="classic" else inverse_lerp(rear.z,front.z,bounds.position.z)
	var lower := rear.lerp(front,fraction)
	var upper_rear := rail.lerp(header,fraction)
	rear_edge = lower
	rear_normal = (upper_rear-lower).cross(Vector3.LEFT).normalized()
	var trim := PaperKit.Builder.new()
	var pane := PaperKit.Builder.new()
	var lip := outward*.009
	Coach.window(trim,pane,[lower+lip,front+lip,header+lip,upper_rear+lip],outward,paint,Vector2(.036,.056))
	var left := Vector3(outward.x*(p.W*.5+.006),top-.035,bounds.position.z)
	var right := Vector3(left.x,left.y,pivot.z)
	Coach.panel(trim,left,right,front+lip,lower+lip,Vector3.UP,paint)
	Coach.panel(trim,left,lower+lip,lower-outward*.035,left-outward*.04,Vector3.FORWARD,Color("#211f20"))
	var seal := Color("#211f20")
	for pair in [[lower,upper_rear],[upper_rear,header],[header,front]]:
		Coach.panel(trim,pair[0]+lip,pair[1]+lip,pair[1]-lip,pair[0]-lip,Vector3.UP,seal)
	var frame := MeshInstance3D.new()
	frame.mesh = trim.mesh(true)
	frame.material_override = material_override
	add_child(frame)
	side_glass = MeshInstance3D.new()
	side_glass.mesh = pane.mesh()
	side_glass.material_override = model.glazing.material_override
	side_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(side_glass)
	mirror = model.detach.get("mr" if outward.x>0 else "ml")
	if mirror:
		mirror.transform = transform


func remove_fixed_pane(source: Mesh) -> Mesh:
	var data := source.surface_get_arrays(0)
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var fixed := PaperKit.Builder.new()
	for i in range(0,v.size(),3):
		var center := (v[i]+v[i+1]+v[i+2])/3.
		if center.dot(outward)>.32 and absf(n[i].x)>.65:
			# Keep the rear quarter glass on the fixed body.
			var poly := PackedVector3Array()
			var a := v[i+2]
			for j in range(i,i+3):
				var b := v[j]
				var da := (a-rear_edge).dot(rear_normal)
				var db := (b-rear_edge).dot(rear_normal)
				if (da<0.) != (db<0.):
					poly.append(a.lerp(b,da/(da-db)))
				if db<0.:
					poly.append(b)
				a = b
			for k in range(1,poly.size()-1):
				fixed.tri3(poly[0],poly[k],poly[k+1],n[i],Color.WHITE,Color.WHITE,Color.WHITE)
		else:
			for j in range(i,i+3):
				fixed.v.append(v[j])
				fixed.n.append(n[j])
				fixed.c.append(data[Mesh.ARRAY_COLOR][j])
	return fixed.mesh()

