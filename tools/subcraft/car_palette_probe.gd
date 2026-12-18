extends SceneTree
## Export the generator's colour response and printed triangles for the baked assets.


func _initialize() -> void:
	var out := OS.get_environment("CAR_PALETTE_OUT")
	if out.is_empty():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	CarModel.use_glb = false
	CarModel.lod_enabled = false
	var catalog := Catalog.cars()
	for index in catalog.size():
		var car: Dictionary = catalog[index]
		var file := FileAccess.open(out.path_join(str(car.id) + ".bin"), FileAccess.WRITE)
		var plots: Array[Dictionary] = []
		var shifts := PackedVector3Array()
		var keys := ["body", "accent", "stripe"]
		for role in range(-1, keys.size()):
			var palette := car.duplicate()
			if role >= 0:
				var from: Color = car[keys[role]]
				var to := Color.WHITE if from.v < 0.65 else Color.BLACK
				palette[keys[role]] = to
				var a := PaperKit.lin(from)
				var b := PaperKit.lin(to)
				shifts.append(Vector3(b.r - a.r, b.g - a.g, b.b - a.b))
			plots.append(CarModel.build(palette, index + 1, null))
		for shift in shifts:
			file.store_float(shift.x)
			file.store_float(shift.y)
			file.store_float(shift.z)
		var prints := CarModel.livery_mesh(car, index + 1)
		_write_arrays(file, prints)
		for model in plots:
			_write_arrays(file, model.body.get_child(0).mesh)
			for key in ["bf", "br", "ml", "mr"]:
				_write_arrays(file, model.detach[key].mesh if model.detach.has(key) else null)
			file.store_32(model.flaps.size())
			for flap: MeshInstance3D in model.flaps:
				_write_arrays(file, flap.mesh)
			model.root.free()
	quit()


func _write_arrays(file: FileAccess, mesh: ArrayMesh) -> void:
	if mesh == null or mesh.get_surface_count() == 0:
		file.store_32(0)
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var data := PackedFloat32Array()
	data.resize(vertices.size() * 6)
	for i in vertices.size():
		var at := i * 6
		var v := vertices[i]
		var c := colors[i]
		data[at] = v.x
		data[at + 1] = v.y
		data[at + 2] = v.z
		data[at + 3] = c.r
		data[at + 4] = c.g
		data[at + 5] = c.b
	file.store_32(vertices.size())
	file.store_buffer(data.to_byte_array())
