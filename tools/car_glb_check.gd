extends Node
## Checks that every baked res://assets/cars/<id>.glb builds the same model structure as the generator.
##   godot --headless --path . res://tools/car_glb_check.tscn
func _ready() -> void:
	var bad := 0
	var catalog := Catalog.cars()
	for idx in catalog.size():
		var car: Dictionary = catalog[idx]
		CarModel.use_glb = false
		var a := CarModel.build(car, idx + 1, StandardMaterial3D.new())
		CarModel.use_glb = true
		var b := CarModel.build(car, idx + 1, StandardMaterial3D.new())
		var sa := (a["body"].get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
		var sb := (b["body"].get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)
		var va: PackedVector3Array = sa[Mesh.ARRAY_VERTEX]
		var vb: PackedVector3Array = sb[Mesh.ARRAY_VERTEX]
		var ok: bool = vb.size() % 3 == 0 and vb.size() > 0 and (sb[Mesh.ARRAY_COLOR] as PackedColorArray).size() == vb.size() \
			and (sb[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).size() == vb.size() \
			and a["detach"].keys() == b["detach"].keys() and a["wheels"].size() == b["wheels"].size() \
			and (a["glazing"] == null) == (b["glazing"] == null) and a["beam_mounts"] == b["beam_mounts"] \
			and a["rear_lenses"] == b["rear_lenses"] and a["flaps"].size() == b["flaps"].size() and a["head"].is_equal_approx(b["head"]) and a["length"] == b["length"]
		for i in a["wheels"].size():
			ok = ok and (a["wheels"][i] as Node3D).position.is_equal_approx((b["wheels"][i] as Node3D).position)
		var from_glb: bool = vb.size() != va.size()
		print("%-11s %s  body verts %6d -> %6d  %s" % [car["id"], "OK " if ok else "BAD", va.size(), vb.size(), "glb" if from_glb else "FALLBACK"])
		if not ok or not from_glb:
			bad += 1
		a["root"].free()
		b["root"].free()
	print("FAILED: %d" % bad)
	get_tree().quit(1 if bad > 0 else 0)
