extends RefCounted
## One ordered shell update. Never touch live nodes or renderer resources on the worker.
const PanelCut := preload("res://scripts/car/panel_cut.gd")
signal ready
var task := -1
var worker_us := 0
var arrays: Array
var fixed: Array
var seams: Array = []
var nose: PaperKit.Builder
var scuttle := INF
var _pristine_shell: PackedVector3Array
var _wheel_base: PackedVector3Array
var wheel_r: float
var half_len: float
var detail: int
var center: Vector3
var outward: Vector3
var radius: float
var crush: float
var pipe := false
var flap := false
var tip_x: float
var tip_y: float
var flap_x: float
var flap_z: float
var moved := false
const PIPE_SHIFT := Vector3(-.046,-.082,.019)


func start() -> void:
	task = WorkerThreadPool.add_task(_run,false,"Car deformation")


func _finish(_keep_alive: RefCounted) -> void:
	# Reap even if the originating car was freed during a race restart.
	WorkerThreadPool.wait_for_task_completion(task)
	ready.emit()


func _run() -> void:
	var began := Time.get_ticks_usec()
	_build()
	worker_us = Time.get_ticks_usec()-began
	_finish.call_deferred(self)


func _build() -> void:
	if _pristine_shell.is_empty():
		# Keep the stock triangles on Low. Ultra retains the original fold resolution.
		if detail>0:
			arrays = PanelCut.refine(arrays,[0.,.49,.21,.085][detail])
		_pristine_shell = arrays[Mesh.ARRAY_VERTEX]
	var before: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertices := before.duplicate()
	var r2 := radius*radius
	for i in vertices.size():
		var original := _pristine_shell[i]
		if original.distance_squared_to(center)<r2:
			vertices[i] = _crush_point(original, vertices[i], center, outward, radius, crush)
	if pipe or flap:
		_bend_hardware(vertices)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(0, vertices.size(), 3):
		if vertices[i] == before[i] and vertices[i + 1] == before[i + 1] and vertices[i + 2] == before[i + 2]:
			continue
		var normal := (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).normalized()
		if normal.length_squared() > 0.5:
			if normal.dot(normals[i]) < 0.0:
				normal = -normal
			normals[i] = normal
			normals[i + 1] = normal
			normals[i + 2] = normal
			for v in range(i,i+3):
				var shift := _pristine_shell[v].distance_to(vertices[v])
				if shift > 0.035 and normals[v].dot(outward)>0.35:
					var value := colors[v]
					var wear := smoothstep(0.035,0.18,shift)*0.30
					colors[v] = value.lerp(Color(0.28,0.24,0.20,value.a),wear)
	for v in vertices.size():
		if colors[v].a < 0.01:
			var lo: Vector3 = _pristine_shell[v] - center
			lo.y *= 1.55
			if lo.length() < radius * 0.62:
				# Broken lens facets alternate between the dark socket and exposed foil.
				var facet := absf(sin(float(v/3)*13.57))
				colors[v] = Color(.045,.039,.035).lerp(Color(.57,.52,.44),pow(facet,8.)*.72)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = normals
	if scuttle!=INF:
		nose = CarModel.nose_builder(arrays,scuttle)
	fixed = arrays
	for seam in seams:
		fixed = seam.split_surface(fixed)


func _bend_hardware(points: PackedVector3Array) -> void:
	for i in points.size():
		var v := _pristine_shell[i]
		if pipe and absf(v.x-tip_x)<.076 and v.z < -half_len and absf(v.y-tip_y)<.068:
			points[i] += PIPE_SHIFT*smoothstep(0.,.135,-v.z-half_len)
			moved = true
		if flap and absf(v.z-flap_z)<.033 and absf(v.x-flap_x)<.15 and v.y<.26:
			var bend := 1.-smoothstep(.02,.225,v.y)
			points[i] += Vector3(.045*signf(flap_x),.03,-.095)*bend


func _crush_point(original: Vector3, current: Vector3, center: Vector3, outward: Vector3, radius: float, crush: float) -> Vector3:
	var offset := original - center
	offset.y *= 1.55
	if offset.length_squared() >= radius * radius:
		return current
	var falloff := 1.0 - smoothstep(0.0, radius, offset.length())
	# Evaluate folds in the original panel coordinates. Shared vertices, decals,
	# lamp mounts and trim must track the same crease on successive impacts.
	var across := offset.z if outward.x != 0. else offset.x
	var along := across*signf(outward.x+outward.z)
	var depth := -offset.dot(outward)
	var seam := absf(along+.42*offset.y+.23*depth)
	var crease := 1.-smoothstep(.015,.19,seam)
	var shoulder := 1.-smoothstep(0.,.16,absf(seam-.25))
	var lift := .2+.72*shoulder-.22*crease
	var delta := Vector3.UP*lift-outward*(.83+.94*crease-.33*shoulder)
	# Fold the return over the wheel outwards. Keep the rolling envelope open,
	# including on a second strike to the adjoining corner.
	var wheel: Vector3 = _wheel_base[0 if original.z>=0. else 2]
	var radial := Vector2(original.z-wheel.z,original.y-wheel.y)
	var distance := radial.length()
	var near_wheel := smoothstep(absf(wheel.x)-.24,absf(wheel.x),absf(original.x))
	var arch := near_wheel*(1.-smoothstep(wheel_r+.11,wheel_r+.30,distance))
	if arch>0.:
		var lip := Vector3(signf(original.x),0,0)
		var flare := .25+.62*shoulder-.34*crease
		delta = delta.lerp(lip*flare+Vector3.UP*(.18+.58*shoulder),arch)
	# Keep the lamp cluster moving as a unit across the narrow front/rear fascia.
	var fascia := smoothstep(half_len-.38,half_len-.13,absf(original.z))
	delta = delta.lerp(-outward+Vector3.UP*.14,fascia)
	var displacement := (current-original+delta*crush*falloff).limit_length(.145-.045*fascia)
	if near_wheel>0. and distance>0. and distance<wheel_r+.20:
		var moved := radial+Vector2(displacement.z,displacement.y)
		var clearance := minf(distance,wheel_r+.046)
		if moved.length_squared()<clearance*clearance:
			var correction := moved.normalized()*clearance-moved
			displacement += Vector3(0.,correction.y,correction.x)*near_wheel
	return original+displacement
