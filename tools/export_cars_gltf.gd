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
	CarModel.lod_enabled = false   # the Blender step makes its own LOD meshes; runtime LODs would become stray nodes
	CarModel.use_glb = false   # always export the generator's own model, never an earlier bake from assets/cars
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
		_name_nodes(m)
		add_child(root)
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, "%s/%s.glb" % [out, car["id"]])
			_write_meta(m, car, idx + 1, "%s/%s.json" % [out, car["id"]])
		print("EXPORT ", car["id"], " -> ", "ok" if err == OK else "error %d" % err)
		root.queue_free()
	get_tree().quit()


## Give every exported node a stable name so the Blender step (tools/blender/optimize_car.py) and the
## runtime loader (CarModel.build_from_glb) can find body, glazing, detachable parts and wheels.
func _name_nodes(m: Dictionary) -> void:
	var body: Node3D = m["body"]
	body.name = "Body"
	var shell := body.get_child(0) as MeshInstance3D
	shell.name = "Shell"
	if m.get("glazing") != null:
		(m["glazing"] as Node).name = "Glazing"
	for key in m["detach"]:
		(m["detach"][key] as Node).name = "Det_" + String(key)
	var i := 0
	for steer: Node3D in m["wheels"]:
		steer.name = "Steer_%d" % i
		steer.get_child(0).name = "Spin_%d" % i
		steer.get_child(0).get_child(0).name = "Wheel_%d" % i
		i += 1


## Everything CarModel.build returns that is not a mesh or a node transform, as JSON next to the .glb.
func _write_meta(m: Dictionary, car: Dictionary, number: int, path: String) -> void:
	var beams: Array = []
	for p: Vector3 in m["beam_mounts"]:
		beams.append([p.x, p.y, p.z])
	var lenses: Array = []
	for r: Rect2 in m["rear_lenses"]:
		lenses.append([r.position.x, r.position.y, r.size.x, r.size.y])
	var meta := {
		"id": car["id"], "number": number, "style": m["style"], "paint": car.get("paint", "sweep"),
		"body": car["body"].to_html(false), "accent": car["accent"].to_html(false), "stripe": car["stripe"].to_html(false),
		"gold_wheels": car.get("gold_wheels", false), "length": m["length"], "width": m["width"], "wheel_r": m["wheel_r"],
		"head": [m["head"].x, m["head"].y, m["head"].z], "lamp": [m["lamp"].x, m["lamp"].y, m["lamp"].z],
		"exhaust": [m["exhaust"].x, m["exhaust"].y, m["exhaust"].z], "beam_mounts": beams, "rear_lenses": lenses,
		"flaps": m["flaps"].size(), "detach": m["detach"].keys().map(func(k): return String(k)),
		"wheel_flip": m["wheels"].map(func(w): return w.get_child(0).get_child(0).rotation.y != 0.0),
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))
