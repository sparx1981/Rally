class_name TrackAssist
extends Node3D
## Track Assist: a pair of posts and a strip across the road at the entry of the next few corners, coloured by how the
## car's speed fits the corner: green easily made, yellow about right, red too fast.

const REACH := 190.0
const COLOURS := [Color("#3fc25a"), Color("#f4c52e"), Color("#ec3b2c")]
const SETS := 3

var assist: DriverAssist
var _sets: Array = []


func setup(a: DriverAssist) -> void:
	assist = a
	for k in SETS:
		var root := Node3D.new()
		add_child(root)
		root.visible = false
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = COLOURS[0]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var strip_mat := mat.duplicate() as StandardMaterial3D
		strip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var posts: Array = []
		for side in 2:
			var post := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.32, 2.0, 0.32)
			post.mesh = box
			post.material_override = mat
			post.position = Vector3(0, 1.0, 0)
			post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(post)
			var cap := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.38
			sph.height = 0.76
			cap.mesh = sph
			cap.material_override = mat
			cap.position = Vector3(0, 2.25, 0)
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(cap)
			posts.append([post, cap])
		var strip := MeshInstance3D.new()
		var quad := PlaneMesh.new()
		quad.size = Vector2(1.0, 1.0)
		strip.mesh = quad
		strip.material_override = strip_mat
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(strip)
		_sets.append({"root": root, "posts": posts, "strip": strip, "mat": mat, "strip_mat": strip_mat, "tint": Color(COLOURS[0])})


func update(s: float, speed: float, dt: float) -> void:
	if assist == null or not assist.ready():
		return
	var tr := assist.track
	var found: Array = []
	for c: Dictionary in tr.corners:
		var ahead := float(c["s0"]) - 10.0 - s
		if tr.circuit:
			ahead = fposmod(ahead + 6.0, tr.length) - 6.0   # (-6 .. length-6): a corner just passed counts as behind, not a lap ahead
		if ahead > -6.0 and ahead < REACH:
			found.append([ahead, c])
	found.sort_custom(func(a, b): return a[0] < b[0])
	for k in SETS:
		var ms: Dictionary = _sets[k]
		var root: Node3D = ms["root"]
		if k >= found.size():
			root.visible = false
			continue
		var ahead: float = found[k][0]
		var corner: Dictionary = found[k][1]
		var at := float(corner["s0"]) - 10.0
		var i := tr.index_at(at)
		var p := tr.pts[i]
		var n := tr.nrm[i]
		var half := tr.road_half_width(at)
		root.visible = true
		root.position = Vector3(p.x, tr.road_h_i(i) + Stage.ROAD_Y, p.y)
		var state := assist.corner_state(corner, speed, maxf(ahead, 0.0))
		var want: Color = COLOURS[state]
		var tint: Color = ms["tint"]
		tint = tint.lerp(want, clampf(dt * 8.0, 0.0, 1.0))
		ms["tint"] = tint
		(ms["mat"] as StandardMaterial3D).albedo_color = tint
		(ms["strip_mat"] as StandardMaterial3D).albedo_color = Color(tint, 0.42)
		# Posts stand on the road edges, the strip lies across the road between them.
		var lateral := Vector3(n.x, 0, n.y)
		var posts: Array = ms["posts"]
		for side in 2:
			var off := lateral * (half + 0.5) * (-1.0 if side == 0 else 1.0)
			for node: MeshInstance3D in posts[side]:
				node.position = Vector3(off.x, node.position.y, off.z)
		var strip: MeshInstance3D = ms["strip"]
		strip.position = Vector3(0, 0.07, 0)
		strip.scale = Vector3(half * 2.0, 1.0, 2.4)
		strip.rotation = Vector3(0, atan2(-n.y, n.x), 0)
