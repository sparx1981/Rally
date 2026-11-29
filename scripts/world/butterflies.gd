class_name Butterflies
extends Node3D
## A few paper butterflies fluttering at the roadside. Each is two wing cards that flap about the body line, drifting on
## a lazy path; they are recycled ahead of the player once passed. A handful of nodes, no particles.

var _target: Node3D
var _flies: Array = []
var _t := 0.0


func setup(parent: Node, target: Node3D, count := 7) -> void:
	_target = target
	parent.add_child(self)
	var cols := [Color("#f2c14e"), Color("#e8744a"), Color("#f4efe0"), Color("#7bb5d6"), Color("#d96b8a")]
	for i in count:
		var b := Node3D.new()
		add_child(b)
		var col: Color = cols[i % cols.size()]
		var wings: Array = []
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			b.add_child(pivot)
			var mi := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.17, 0.12)
			var m := StandardMaterial3D.new()
			m.albedo_color = col
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			qm.material = m
			mi.mesh = qm
			mi.rotation_degrees = Vector3(-90, 0, 0)
			mi.position = Vector3(side * 0.085, 0, 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(mi)
			wings.append([pivot, side])
		_flies.append({"node": b, "wings": wings, "ph": randf() * 6.28, "home": Vector3.ZERO, "spd": randf_range(0.5, 1.1)})
		_respawn(_flies[-1], true)


func _respawn(f: Dictionary, first := false) -> void:
	var fwd := Vector3(sin(_target.rotation.y), 0.0, cos(_target.rotation.y))
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var ahead := randf_range(-4.0, 30.0) if first else randf_range(18.0, 34.0)
	var side := (randf_range(4.5, 9.0)) * (1.0 if randf() > 0.5 else -1.0)
	f["home"] = _target.global_position + fwd * ahead + right * side + Vector3(0, randf_range(0.7, 1.7), 0)


func _process(delta: float) -> void:
	_t += delta
	var fwd := Vector3(sin(_target.rotation.y), 0.0, cos(_target.rotation.y))
	for f: Dictionary in _flies:
		var b: Node3D = f.node
		var ph: float = f.ph
		var home: Vector3 = f.home
		if (home - _target.global_position).dot(fwd) < -14.0:
			_respawn(f)
			home = f.home
		var p := home + Vector3(sin(_t * 0.7 * float(f.spd) + ph) * 1.2, sin(_t * 1.3 + ph) * 0.25, cos(_t * 0.55 * float(f.spd) + ph) * 1.2)
		var dir := p - b.global_position
		b.global_position = p
		if dir.length() > 0.001:
			b.rotation.y = atan2(dir.x, dir.z)
		var flap := sin(_t * 17.0 + ph) * 1.05
		for w: Array in f.wings:
			(w[0] as Node3D).rotation.z = flap * float(w[1]) + float(w[1]) * 0.25
