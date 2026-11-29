class_name LightningBolt
extends MeshInstance3D
## A forked lightning bolt for storm stages, cut from paper: an angular trunk with forks of forks, drawn as flat strips
## that face the camera in three layers (dark ink outline, warm gold, cream core), flickering for a fraction of a second. Idea from sparx1981/Skills
## (lightning-energy-skill-vfx).

var _mat: StandardMaterial3D
var _t := 0.0
var _life := 0.55


## A bolt from the clouds above `top` down to the ground at `ground`, seen from `cam_pos`.
static func strike(parent: Node, cam_pos: Vector3, top: Vector3, ground: Vector3, seed_v := 1) -> LightningBolt:
	var b := LightningBolt.new()
	parent.add_child(b)
	b._build(cam_pos, top, ground, seed_v)
	return b


func _build(cam_pos: Vector3, top: Vector3, ground: Vector3, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := (top - ground).length()
	_branch(st, rng, cam_pos, top, ground, 0.30 * span / 100.0 + 0.25, 0, span)
	var mesh := st.commit()
	mesh = mesh if mesh != null else ArrayMesh.new()
	self.mesh = mesh
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.disable_fog = true
	_mat.albedo_color = Color(1, 1, 1, 1)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _branch(st: SurfaceTool, rng: RandomNumberGenerator, cam: Vector3, a: Vector3, b: Vector3, width: float, depth: int, span: float) -> void:
	var pts: Array[Vector3] = [a]
	var steps := clampi(int((b - a).length() / 22.0), 3, 12)
	var dir := (b - a)
	var side := dir.cross((cam - a).normalized()).normalized()
	for i in range(1, steps):
		var f := float(i) / steps
		var j := (rng.randf() - 0.5) * (b - a).length() * 0.16 * (1.0 if depth == 0 else 1.3)
		pts.append(a.lerp(b, f) + side * j + Vector3(0, (rng.randf() - 0.5) * 2.0, 0))
	pts.append(b)
	for i in pts.size() - 1:
		_strip(st, cam, pts[i], pts[i + 1], width * (1.0 - 0.3 * float(i) / pts.size()))
		# Forks leave the trunk downwards and sideways; the trunk forks more than the forks do.
		if depth < 3 and rng.randf() < (0.5 if depth == 0 else 0.28):
			var out := (pts[i + 1] - pts[i]).normalized() * 0.6 + side * (rng.randf() - 0.5) * 1.8 + Vector3(0, -0.4, 0)
			var end := pts[i] + out.normalized() * span * rng.randf_range(0.18, 0.4) / float(depth + 1)
			_branch(st, rng, cam, pts[i], end, width * 0.5, depth + 1, span)


func _strip(st: SurfaceTool, cam: Vector3, p0: Vector3, p1: Vector3, w: float) -> void:
	var mid := (p0 + p1) * 0.5
	var axis := (p1 - p0).normalized()
	var side := axis.cross((cam - mid).normalized()).normalized()
	# A soft violet-blue glow with a thin white core.
	var layers := [[3.0, Color(0.50, 0.46, 1.0, 0.30)], [1.3, Color(0.70, 0.66, 1.0, 0.55)], [0.55, Color(1, 1, 1, 0.98)]]
	for li in layers.size():
		var ww := w * float((layers[li] as Array)[0])
		var col: Color = (layers[li] as Array)[1]
		var v := [p0 - side * ww, p0 + side * ww, p1 + side * ww, p1 - side * ww]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(v[idx])


func _process(delta: float) -> void:
	_t += delta
	var k := 1.0 - _t / _life
	if k <= 0.0:
		queue_free()
		return
	# Return strokes: a flicker of two or three pulses as it fades.
	var f := clampf(k * (0.7 + 0.3 * sin(_t * 70.0)) + (0.55 if int(_t * 18.0) % 5 == 2 else 0.0) * k, 0.0, 1.0)
	_mat.albedo_color = Color(1, 1, 1, f)
	_mat.render_priority = 5
