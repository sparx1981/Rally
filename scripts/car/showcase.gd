class_name Showcase
extends RefCounted
## Extra detail for a car that is being looked at rather than raced: real lenses over its lamps and paper-cut reflections in its windows.
## Put on for photo mode and the car choice page and taken off again, so a race never pays for it.

const WHERE := "res://assets/cars/lenses.json"
const CLEAR := Color(0.98, 0.98, 0.95)
const RED := Color(0.86, 0.10, 0.06)
const AMBER := Color(1.0, 0.72, 0.22)
const YELLOW_POD := ["groupb_rwd", "berlinette", "celica", "integrale", "patrol"]     # rally cars of the time ran yellow driving lamps
const EDGE := 0.022          # how far the side of a lens reaches back to the body

static var _table := {}
static var _windows: ShaderMaterial


## Dresses `model` (as made by CarModel.build) and returns what was added; `undress` takes it off. `moved` says how far the body has
## been pushed in at a spot, for a car with dents: lamps that have been hit go without.
static func dress(model: Dictionary, id: String, lit: float, moved := Callable()) -> MeshInstance3D:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(WHERE))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lens: Array in _table.get(id, []):
		var at := Vector3(lens[0], lens[1], lens[2])
		var push: Vector3 = moved.call(at) if moved.is_valid() else Vector3.ZERO
		if push.length() < 0.03 and _in_place(model, lens[9]):
			var facing := Vector3(lens[6], lens[7], lens[8])
			var across := Vector3.UP.cross(facing).normalized()
			_lens(st, Transform3D(Basis(across, facing.cross(across), facing), at + push), Vector2(lens[3], lens[4]), int(lens[5]), String(model["style"]))
	var glass := MeshInstance3D.new()
	glass.mesh = st.commit()
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lamp_glass.gdshader")
	mat.set_shader_parameter("lit", lit)
	glass.material_override = mat
	glass.name = "ShowcaseGlass"
	(model["body"] as Node3D).add_child(glass)
	var panes := model["glazing"] as MeshInstance3D
	if panes:
		if _windows == null:
			_windows = ShaderMaterial.new()
			_windows.shader = preload("res://shaders/showcase_glass.gdshader")
		panes.set_meta("plain", panes.material_override)
		panes.material_override = _windows
	var sky := CarModel._glass_material()
	for colour: String in ["horizon", "zenith"]:
		var now: Variant = sky.get_shader_parameter(colour)
		if now != null:
			mat.set_shader_parameter(colour, now)
			if _windows:
				_windows.set_shader_parameter(colour, now)
	return glass


## Whether a loose part (a bumper, say) still sits where it was made. The body itself, "", always does.
static func _in_place(model: Dictionary, part: String) -> bool:
	if part == "":
		return true
	var node := (model["detach"] as Dictionary).get(part) as Node3D
	return node != null and node.is_visible_in_tree() and node.transform.is_equal_approx(Transform3D.IDENTITY)


static func undress(model: Dictionary, glass: MeshInstance3D) -> void:
	glass.queue_free()
	var panes := model["glazing"] as MeshInstance3D
	if panes and panes.has_meta("plain"):
		panes.material_override = panes.get_meta("plain")
		panes.remove_meta("plain")


## A shallow dome and the cut edge round it. The sorts of lamp are those of tools/blender/find_lamps.py.
static func _lens(st: SurfaceTool, at: Transform3D, half: Vector2, sort: int, style: String) -> void:
	var tint := CLEAR if at.basis.z.z > 0.0 else RED
	if sort == 4 and style in YELLOW_POD:
		tint = AMBER
	tint.a = sort * 0.1
	var circle := sort in [0, 4, 5]
	var bulge := minf(half.x, half.y) * (0.24 if circle else 0.13)
	var rim: Array[Vector2] = _outline(half, circle)
	var steps := 4
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		for ring in steps:
			var lo := ring / float(steps)
			var hi := (ring + 1) / float(steps)
			var spots := [a * lo, a * hi, b * hi, a * lo, b * hi, b * lo]
			for uv: Vector2 in spots:
				var far := minf(uv.length_squared(), 1.0) if circle else maxf(uv.x * uv.x, uv.y * uv.y)
				var point := Vector3(uv.x * half.x, uv.y * half.y, bulge * (1.0 - far))
				_corner(st, at, point, uv, half, tint)
		# The shader knows the edge from the dome by the width it gives, below nothing.
		var front := [Vector3(a.x * half.x, a.y * half.y, 0), Vector3(b.x * half.x, b.y * half.y, 0)]
		var back := Vector3(0, 0, -EDGE)
		for point: Vector3 in [front[0], front[0] + back, front[1] + back, front[0], front[1] + back, front[1]]:
			_corner(st, at, point, Vector2.ONE, Vector2(-half.x, half.y), tint)


static func _corner(st: SurfaceTool, at: Transform3D, point: Vector3, uv: Vector2, half: Vector2, tint: Color) -> void:
	st.set_color(tint)
	st.set_normal(at.basis.z)
	st.set_tangent(Plane(at.basis.x, 1.0))
	st.set_uv(uv)
	st.set_uv2(half)
	st.add_vertex(at * point)


## Going round clockwise as seen from in front, from -1 to 1 both ways. Card is cut with scissors: corners are clipped, not rounded.
static func _outline(half: Vector2, circle: bool) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if circle:
		for k in 28:
			points.append(Vector2.from_angle(-TAU * k / 28.0))
		return points
	var cut := Vector2.ONE * minf(half.x, half.y) * 0.24 / half
	for corner: Array in [[Vector2(-1, 1), Vector2(0, -1), Vector2(1, 0)], [Vector2(1, 1), Vector2(-1, 0), Vector2(0, -1)],
			[Vector2(1, -1), Vector2(0, 1), Vector2(-1, 0)], [Vector2(-1, -1), Vector2(1, 0), Vector2(0, 1)]]:
		points.append((corner[0] as Vector2) + (corner[1] as Vector2) * cut)
		points.append((corner[0] as Vector2) + (corner[2] as Vector2) * cut)
	return points
