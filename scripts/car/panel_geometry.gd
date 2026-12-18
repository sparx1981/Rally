extends RefCounted
## Snapshot of a panel seam. Only operates on private CPU buffers.
var bounds: AABB
var blade := false
var endplate_x := INF
var missing_tip := 0.
var pivot: Vector3
var axis: Vector3
var outward := Vector3.UP
var spoiler_bounds: AABB
var slots := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV2]

var moving: Array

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


func split_surface(source: Array) -> Array:
	var fixed := source.duplicate(true)
	# Godot regenerates tangents from the clipped UVs and normals.
	fixed[Mesh.ARRAY_TANGENT] = null
	if fixed[Mesh.ARRAY_TEX_UV] != null and not slots.has(Mesh.ARRAY_TEX_UV):
		slots.append(Mesh.ARRAY_TEX_UV)
	moving = fixed.duplicate(true)
	for slot in slots:
		moving[slot].clear()
	var points: PackedVector3Array = fixed[Mesh.ARRAY_VERTEX]
	for i in range(0,points.size(),3):
		var lo := points[i].min(points[i+1]).min(points[i+2])
		var hi := points[i].max(points[i+1]).max(points[i+2])
		# Later dents re-cut the shell. Never rebuild a released endplate.
		if missing_tip!=0. and lo.y>=bounds.position.y-.26 and lo.z>=bounds.position.z and hi.z<=bounds.end.z:
			if (missing_tip>0. and lo.x>=missing_tip) or (missing_tip<0. and hi.x<=missing_tip):
				fixed[Mesh.ARRAY_VERTEX][i+1] = points[i]
				fixed[Mesh.ARRAY_VERTEX][i+2] = points[i]
				continue
		# Low boot spoilers are mounted directly on the lid, unlike tall wings.
		var endplate := (lo.x >= endplate_x or hi.x <= -endplate_x) and lo.z >= bounds.position.z and hi.z <= bounds.end.z and lo.y >= bounds.position.y-.26
		if endplate or (spoiler_bounds.size.x > 0. and spoiler_bounds.has_point(lo) and spoiler_bounds.has_point(hi)):
			for slot in slots:
				for j in range(i,i+3):
					moving[slot].append(fixed[slot][j])
			fixed[Mesh.ARRAY_VERTEX][i+1] = points[i]
			fixed[Mesh.ARRAY_VERTEX][i+2] = points[i]
			continue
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
		if blade:
			continue
		# Fold the skin back into a charcoal liner, including the trailing edge.
		if poly.size() >= 3:
			var lining := []
			for vertex in poly:
				var back: Array = vertex.duplicate()
				if outward.x != 0.:
					back[0].x = pivot.x-outward.x*.122
				else:
					back[0] -= outward*.025
				back[1] = -back[1]
				back[2] = Color(.043,.035,.031)
				back[3] = Vector2.RIGHT
				lining.append(back)

			for j in poly.size():
				for dim in ([1,2] if outward.x != 0. else [0,2]):
					for edge in [bounds.position[dim],bounds.end[dim]]:
						if absf(poly[j][0][dim]-edge)<.0001 and absf(poly[j-1][0][dim]-edge)<.0001:
							_emit(moving,[lining[j],lining[j-1],poly[j-1],poly[j]])
			lining.reverse()
			_emit(moving,lining)
			if outward.x == 0.:
				for j in poly.size():
					for dim in [0,2]:
						for boundary in [bounds.position[dim],bounds.end[dim]]:
							if absf(poly[j][0][dim]-boundary)>.0001 or absf(poly[j-1][0][dim]-boundary)>.0001:
								continue
							var wall := []
							for idx in [j,j-1,j-1,j]:
								var v: Array = poly[idx].duplicate()
								if wall.size()>=2:
									v[0].y = bounds.position.y
								v[2] = Color(.055,.049,.048)
								v[3] = Vector2.RIGHT
								wall.append(v)
							if boundary == bounds.position.z and dim==2 and axis==Vector3.RIGHT:
								_torn_return(fixed,wall)
							_emit(fixed,wall)
							wall.reverse()
							_emit(fixed,wall)
			else:
				_emit(fixed,poly,true)
	if moving[Mesh.ARRAY_VERTEX].is_empty():
		return source
	return fixed


func _torn_return(dst: Array, wall: Array) -> void:
	var a: Vector3 = wall[0][0]
	var b: Vector3 = wall[1][0]
	if absf(b.x-a.x)<.008 or minf(a.y,b.y)<bounds.position.y+.055:
		return
	var count := maxi(1,ceili(absf(b.x-a.x)/.034))
	var previous := []
	for i in count+1:
		var t := float(i)/count
		var pos := a.lerp(b,t)
		var fibre := .5+.5*sin(pos.x*147.+sin(pos.x*82.))
		var pair := []
		for layer in 3:
			var v: Array = wall[0].duplicate()
			var lip := Vector3(0,.003,.003)
			if layer==0:
				lip.z = -.004-.018*fibre
			elif layer==2:
				lip.y = -.005-.017*fibre
			v[0] = pos+lip
			v[1] = Vector3.BACK if layer==2 else Vector3.UP
			v[2] = Color(.55,.37,.19).lerp(Color(.81,.67,.42),fibre)
			pair.append(v)
		if i>0:
			for j in 2:
				var strip := [previous[j],pair[j],pair[j+1],previous[j+1]]
				if b.x<a.x:
					strip.reverse()
				_emit(dst,strip)
		previous = pair
