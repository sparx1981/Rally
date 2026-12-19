class_name PropLib
extends RefCounted
## Blender-built scenery props (assets/props/<name>.glb, made by tools/blender/make_props.py).
## Optional: every caller keeps its procedural builder as the fallback, so a missing or unimportable glb
## simply leaves the original look in place.

const DIR := "res://assets/props/"
static var enabled := true
static var _cache := {}
static var _indexed := {}


## Keep the imported index buffer and Godot-generated LODs for distant plants.
## The flattened copy is still used for close-up paper effects and collisions.
static func indexed_plant(prop: String) -> Mesh:
	return _indexed.get(prop)


## The prop's mesh as one unindexed surface (vertex colour = paint, alpha 0 = lit lamp pane), or null.
static func mesh(prop: String) -> ArrayMesh:
	if not enabled:
		return null
	if _cache.has(prop):
		return _cache[prop]
	var out: ArrayMesh = null
	var path := DIR + prop + ".glb"
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			var src := _first_mesh(root)
			if src != null:
				if src.mesh.get_surface_count() == 1 and (prop.begins_with("tree_") or prop.begins_with("bush_")):
					_indexed[prop] = src.mesh
				out = _flat(src.mesh)
			root.free()
	_cache[prop] = out
	return out


## The prop's mesh with the magenta marker colour (#ff00ff) repainted, e.g. a sleeve in the car's suit colour.
static func tinted(prop: String, marker_to: Color) -> ArrayMesh:
	var src := mesh(prop)
	if src == null:
		return null
	var arr := src.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var repl := marker_to.srgb_to_linear()
	for i in cols.size():
		var c := cols[i]
		if c.r > 0.9 and c.g < 0.1 and c.b > 0.9:
			cols[i] = Color(repl.r, repl.g, repl.b, c.a)
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Like tinted() for several marker colours at once: map = {marker Color (as authored): replacement Color}.
static func tint_map(prop: String, map: Dictionary) -> ArrayMesh:
	var src := mesh(prop)
	if src == null:
		return null
	var arr := src.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var keys: Array = []
	for k: Color in map:
		keys.append([k.srgb_to_linear(), (map[k] as Color).srgb_to_linear()])
	for i in cols.size():
		var c := cols[i]
		for kv in keys:
			var m: Color = kv[0]
			if absf(c.r - m.r) < 0.04 and absf(c.g - m.g) < 0.04 and absf(c.b - m.b) < 0.04:
				var r: Color = kv[1]
				cols[i] = Color(r.r, r.g, r.b, c.a)
				break
	arr[Mesh.ARRAY_COLOR] = cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Add the prop under `parent` at `xf` (in parent space). Returns the node, or null when unavailable.
static func place(parent: Node3D, prop: String, xf: Transform3D, mat: Material) -> MeshInstance3D:
	var m := mesh(prop)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.transform = xf
	parent.add_child(mi)
	return mi


static func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


static func _flat(source: Mesh) -> ArrayMesh:
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var c := PackedColorArray()
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s)
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var pc: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pv.size()))
		for i in idx:
			v.append(pv[i])
			nrm.append(pn[i])
			c.append(pc[i] if not pc.is_empty() else Color.WHITE)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	if v.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
