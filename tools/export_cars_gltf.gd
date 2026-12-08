extends Node
## Exports cars as .glb files (glTF binary) for rendering outside the game, for example with vork for loading-screen art.
##   godot --headless --path . res://tools/export_cars_gltf.tscn -- --cars=24,4,10 --out=/tmp/cars
## --cars takes car indices (see Catalog.cars()), --out is the folder to write into. Paint colours come through as
## vertex colours; materials are simple (the game's paper shader is not exported).


func _ready() -> void:
	var cars_arg := "24,4,10,23"
	var out := "/tmp/paper-rally-cars"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cars="):
			cars_arg = a.substr(7)
		elif a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var body_mat := StandardMaterial3D.new()
	body_mat.vertex_color_use_as_albedo = true
	body_mat.roughness = 0.9
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.12, 0.2, 0.28, 0.55)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.1
	var catalog := Catalog.cars()
	for tok in cars_arg.split(","):
		var idx := int(tok)
		if idx < 0 or idx >= catalog.size():
			continue
		var car: Dictionary = catalog[idx]
		var m := CarModel.build(car, idx + 1, body_mat)
		var root: Node3D = m["root"]
		root.name = String(car["id"])
		var glazing = m.get("glazing")
		if glazing != null:
			(glazing as MeshInstance3D).material_override = glass_mat
		add_child(root)
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, "%s/%s.glb" % [out, car["id"]])
		print("EXPORT ", car["id"], " -> ", "ok" if err == OK else "error %d" % err)
		root.queue_free()
	get_tree().quit()
