class_name TrackAssist
extends Node3D
## Track Assist: cut-paper chevrons laid along the racing line ahead, pointing the way and coloured by how the car's speed suits
## the road there: green easily made, yellow about right, red slow down more.

const SPACING := 7.0
const COUNT := 20
const COLOURS := [Color("#3fd07c"), Color("#ffd23f"), Color("#ff4a3a")]

var assist: DriverAssist
var car_width := 1.9
var _fill: MultiMeshInstance3D
var _edge: MultiMeshInstance3D
var _tints := {}   # station slot -> current colour, so a chevron eases between states instead of flicking


func setup(a: DriverAssist) -> void:
	assist = a
	var mesh := _chevron_mesh()
	_fill = _layer(mesh, 0.0)
	_edge = _layer(mesh, -1.0)


func _layer(mesh: Mesh, bias: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = COUNT
	mm.visible_instance_count = 0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2 + int(bias)
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


## A flat chevron pointing along -Z, one unit wide each side.
func _chevron_mesh() -> ArrayMesh:
	var p := PackedVector3Array([
		Vector3(0, 0, -1.0), Vector3(1.0, 0, 0.15), Vector3(1.0, 0, 0.75), Vector3(0, 0, -0.34),
		Vector3(-1.0, 0, 0.75), Vector3(-1.0, 0, 0.15)])
	var idx := PackedInt32Array([0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_INDEX] = idx
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	for k in p.size():
		nrm.append(Vector3.UP)
		col.append(Color.WHITE)
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func update(s: float, speed: float, dt: float) -> void:
	if assist == null or not assist.ready():
		return
	var tr := assist.track
	var first := int(floor(s / SPACING)) + 1
	var shown := 0
	var live := {}
	for k in COUNT:
		var slot := first + k
		var st := float(slot) * SPACING
		var d := st - s
		var at := st
		if tr.circuit:
			at = fposmod(st, tr.length)
		elif at > tr.finish_s:
			break
		var i := tr.index_at(at)
		var i0 := tr.index_at(at - 2.0)
		var i1 := tr.index_at(at + 2.0)
		var lat := assist.line_at(at)
		var lat0 := assist.line_at(at - 2.0)
		var lat1 := assist.line_at(at + 2.0)
		var p: Vector2 = tr.pts[i] + tr.nrm[i] * lat
		var q0: Vector2 = tr.pts[i0] + tr.nrm[i0] * lat0
		var q1: Vector2 = tr.pts[i1] + tr.nrm[i1] * lat1
		var dir := (q1 - q0).normalized()
		var rise := (tr.road_h_i(i1) - tr.road_h_i(i0)) / maxf(Track.STEP * 2.0, 0.1)
		var fwd := Vector3(dir.x, rise, dir.y).normalized()
		var zb := -fwd
		var xb := Vector3.UP.cross(zb).normalized()
		var yb := zb.cross(xb)
		var wide := car_width * 0.75 * 0.5   # each side: the whole arrow is three quarters of the car's width
		var long := maxf(wide * 1.5, 0.9)
		var y := tr.road_h_i(i) + tr.bank_at(at) * lat + Stage.ROAD_Y + 0.05 + d * 0.0012
		var near := smoothstep(2.0, 12.0, d)
		var far := 1.0 - smoothstep(COUNT * SPACING * 0.55, COUNT * SPACING, d)
		var fade := near * far
		var want: Color = COLOURS[assist.point_state(speed, at)]
		var tint: Color = _tints.get(slot, want)
		tint = tint.lerp(want, clampf(dt * 9.0, 0.0, 1.0))
		live[slot] = tint
		var body := Basis(xb * wide, yb, zb * long)
		var origin := Vector3(p.x, y, p.y)
		(_fill.multimesh as MultiMesh).set_instance_transform(shown, Transform3D(body, origin))
		(_fill.multimesh as MultiMesh).set_instance_color(shown, Color(tint, 0.9 * fade))
		var back := Basis(xb * wide * 1.22, yb, zb * long * 1.22)
		(_edge.multimesh as MultiMesh).set_instance_transform(shown, Transform3D(back, origin - Vector3(0, 0.012, 0)))
		(_edge.multimesh as MultiMesh).set_instance_color(shown, Color(0.12, 0.08, 0.05, 0.42 * fade))
		shown += 1
	_tints = live
	(_fill.multimesh as MultiMesh).visible_instance_count = shown
	(_edge.multimesh as MultiMesh).visible_instance_count = shown
