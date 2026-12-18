extends Node


func _ready() -> void:
	var failures := 0
	var checked := 0
	for definition: Dictionary in Catalog.stages():
		if definition.id not in ["funnel", "timberline"] and not definition.get("rx", {}).get("stadium", false):
			continue
		var stage := Stage.new()
		add_child(stage)
		stage.build(definition)
		var track := stage.track
		var station: float = track.stacked_crossing.lower
		var p := track.point_at(station - 21.0)
		var q := track.point_at(station + 11.0)
		var origin := Vector3(p.x, track.road_h(station - 21.0) + 2.6, p.y)
		var target := Vector3(q.x, track.road_h(station + 11.0) + 1.5, q.y)
		var direction := (target - origin).normalized()
		var hits: Array = []
		for instance: MeshInstance3D in stage.find_children("*", "MeshInstance3D", true, false):
			if instance.mesh == null:
				continue
			var vertices := instance.mesh.get_faces()
			var inverse := instance.global_transform.affine_inverse()
			var start := inverse * origin
			var ray := inverse.basis * direction
			var box := instance.get_aabb().grow(0.01)
			if box.intersects_segment(start, inverse * target) == null:
				continue
			for i in range(0, vertices.size(), 3):
				var hit = Geometry3D.ray_intersects_triangle(start, ray, vertices[i], vertices[i + 1], vertices[i + 2])
				if hit != null:
					var distance := origin.distance_to(instance.global_transform * hit)
					if distance < origin.distance_to(target):
						var material := instance.material_override as ShaderMaterial
						hits.append([distance, str(instance.get_path()), material.shader.resource_path if material and material.shader else "", instance.global_transform * hit])
		hits.sort_custom(func(a, b): return a[0] < b[0])
		print(definition.id, " underpass hits ", hits.slice(0, 8))
		checked += 1
		if not hits.is_empty():
			failures += 1
		stage.free()
	get_tree().quit(1 if failures > 0 or checked != 4 else 0)
