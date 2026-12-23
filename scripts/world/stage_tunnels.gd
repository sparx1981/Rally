class_name StageTunnels
extends RefCounted
## Tunnels and the avalanche gallery: linings, portals and the lamps inside them. Stage lifts the roof off when the camera needs it.

var stage: Stage


func _init(for_stage: Stage) -> void:
	stage = for_stage


func _avalanche_gallery() -> void:
	var best := -INF
	var chosen := 0
	var side := 1.0
	for i in range(stage.track.index_at(stage.track.finish_s*0.12),stage.track.index_at(stage.track.finish_s*0.25),4):
		if not stage.track.bridge_at(stage.track.dist[i],24).is_empty() or absf(stage.track.heights[i]) > 0.05:
			continue
		var offset := stage.track.nrm[i]*12
		var slope := stage.track.terrain.height(stage.track.pts[i]+offset)-stage.track.terrain.height(stage.track.pts[i]-offset)
		var score := absf(slope)-100*stage.track.curv_abs[i]
		if score > best:
			best = score
			chosen = i
			side = signf(slope) if slope else 1.0
	if not chosen:
		return
	var b := PaperKit.Builder.new(chosen)
	var origin := stage.track.pts[chosen]
	var prev: Array[Vector3] = []
	for bay in 7:
		var i := chosen+(bay-3)*2
		var p := stage.track.pts[i]-origin
		var ends: Array[Vector3] = []
		for flank: float in [-1,1]:
			var offset := stage.track.nrm[i]*flank*side*(stage.track.width*0.5+1.7)
			var xy := stage.track.pts[i]+offset
			var top := Vector3(p.x+offset.x,stage.track.road_h_i(i)+5.6+flank*0.20,p.y+offset.y)
			var base := Vector3(top.x,minf(stage.track.terrain.height(xy)-0.45,top.y-1),top.z)
			stage._structural_member(b,base,top,0.55,0.55,StageBridges.STONE_DARK)
			stage.scenery.fixed_supports.append(Vector3(xy.x,xy.y,0.43))
			ends.append(top)
		if bay:
			b.slab(prev[0],prev[1],ends[1],ends[0],0.32,PaperKit.CREAM)
			b.slab(prev[1],ends[1],ends[1]-Vector3.UP*5.9,prev[1]-Vector3.UP*5.9,0.32,StageBridges.STONE_DARK)
			var mid := (prev[1]+ends[1])*0.5
			stage.scenery.fixed_supports.append(Vector3(origin.x+mid.x,origin.y+mid.z,1.88))
		prev = ends
	var mi := MeshInstance3D.new()
	mi.name = "AvalancheGallery"
	mi.mesh = b.mesh()
	mi.material_override = stage.paper_mat
	mi.position = Vector3(origin.x,0,origin.y)
	mi.visibility_range_end = 220
	stage.add_child(mi)


func _make_switchback_tunnel() -> void:
	for extent in stage.track.tunnels:
		_make_tunnel_span(extent)


## All authored and procedural tunnels share this lining, including reverse stages.
## Their road-conforming shell, roof cutaway and lighting stay in the stage builder.
var _tunnel_finish: ShaderMaterial


func _tunnel_lining_material() -> ShaderMaterial:
	if _tunnel_finish == null:
		_tunnel_finish = stage.paper_mat.duplicate() as ShaderMaterial
		_tunnel_finish.set_shader_parameter("craft_finish", preload("res://assets/textures/subcraft_tunnel_lining.png"))
	for uniform in stage.paper_mat.shader.get_shader_uniform_list():
		var name: String = uniform.name
		if not name.begins_with("craft_finish"):
			_tunnel_finish.set_shader_parameter(name, stage.paper_mat.get_shader_parameter(name))
	_tunnel_finish.set_shader_parameter("craft_finish_world", true)
	_tunnel_finish.set_shader_parameter("craft_finish_scale", .48)
	_tunnel_finish.set_shader_parameter("craft_finish_strength", .74 if Settings.fx_level() >= 1 else 0.0)
	return _tunnel_finish


func _make_tunnel_span(extent: Dictionary) -> void:
	var walls := PaperKit.Builder.new(int(extent.s0))
	var roof := PaperKit.Builder.new(int(extent.s0) + 31)
	var cap := PaperKit.Builder.new(int(extent.s0) + 61)
	var entry_ink := Color("#ad865e") if stage.def.loc_id == "canyon" else Color("#9a9da2")
	var wall_ink := entry_ink.darkened(0.24)
	var cap_ink: Color = stage.def.pal.ground2
	var mouth := stage.track.width * 0.5 + 0.9
	var past := PackedVector3Array()
	var first := stage.track.index_at(extent.s0)
	var last := stage.track.index_at(extent.s1)
	for i in range(first, last + 1):
		var p := stage.track.pts[i]
		var lateral := stage.track.nrm[i]
		var y := stage.track.road_h_i(i) + Stage.ROAD_Y
		var ring := PackedVector3Array()
		# A straight lower wall and angled shoulders leave 4.6 m over the lanes.
		for point: Vector2 in [Vector2(-mouth, -0.3), Vector2(-mouth, 3.4),
				Vector2(-mouth + 1.35, 4.6), Vector2(mouth - 1.35, 4.6), Vector2(mouth, 3.4), Vector2(mouth, -0.3)]:
			var xy := p + lateral * point.x
			ring.append(Vector3(xy.x, y + point.y, xy.y))
		if not past.is_empty():
			for j in range(5):
				var builder := walls if j in [0, 4] else roof
				builder.slab(past[j], past[j+1], ring[j+1], ring[j], 0.28, wall_ink.lightened((i % 4) * 0.016))
			for side: float in [-1, 1]:
				var back := p + lateral * side * (mouth + 5.2)
				var last_back := stage.track.pts[i-1] + stage.track.nrm[i-1] * side * (mouth + 5.2)
				var slope := Vector3(back.x, stage.track.terrain.height(back) + 0.06, back.y)
				var last_slope := Vector3(last_back.x, stage.track.terrain.height(last_back) + 0.06, last_back.y)
				var j := 1 if side < 0.0 else 4
				cap.slab(past[j] + Vector3.UP * 0.16, last_slope, slope, ring[j] + Vector3.UP * 0.16, 0.17, cap_ink)
		if i == first or i == last:
			for j in 5:
				stage._structural_member(walls, ring[j], ring[j+1], 0.56, 0.56, entry_ink.lightened(0.16))
			for side: float in [-1, 1]:
				var xy := p + lateral * side * (mouth + 0.48)
				var face := Transform3D(Basis(Vector3.UP, stage.track.heading_at(i)), Vector3(xy.x, y, xy.y))
				for band in 6:
					walls.box(Vector3(0, 0.30 + band * 0.22, 0), Vector3(0.27, 0.225, 0.74), face,
						PaperKit.CREAM if band % 2 else Color("#aa6245"))
		if (i - first) % 5 == 2:
			for side: float in [-1, 1]:
				var xy := p + lateral * side * (mouth - 0.20)
				var lamp := Vector3(xy.x, y + 2.9, xy.y)
				var lens := MeshInstance3D.new()
				var lens_mesh := BoxMesh.new()
				lens_mesh.size = Vector3(0.35,0.14,0.42)
				lens.mesh = lens_mesh
				var glow := StandardMaterial3D.new()
				glow.albedo_color = Color("#ffe6b6")
				glow.emission_enabled = true
				glow.emission = Color("#ffe0a0")
				glow.emission_energy_multiplier = 1.2
				lens.material_override = glow
				lens.position = lamp
				stage.add_child(lens)
			var light := OmniLight3D.new()
			light.name = "TunnelLamp"
			light.position = Vector3(p.x, y + 3.5, p.y)
			light.light_color = Color("#ffe4b6")
			light.light_energy = 0.85
			light.omni_range = 12.0
			light.omni_attenuation = 1.3
			Stage.configure_local_light(light)
			stage.add_child(light)
		if (i - first) % 12 == 6:
			for side: float in [-1, 1]:
				var xy := p + lateral * side * (mouth - 0.3)
				var centre := Vector3(xy.x, y + 1.85, xy.y)
				var toward := -lateral * side
				stage.barrier_parts._sponsor_board(walls, centre, toward, Pieces.SPONSORS[(i / 12) % Pieces.SPONSORS.size()], 1.6)
				_tunnel_sponsor_lamp(walls, centre, toward)
		past = ring
	var lining := MeshInstance3D.new()
	lining.name = "TunnelPortalsAndWalls"
	lining.mesh = walls.mesh()
	lining.material_override = _tunnel_lining_material()
	stage.add_child(lining)
	var cover := MeshInstance3D.new()
	cover.name = "TunnelRoof"
	cover.mesh = roof.mesh()
	cover.material_override = _tunnel_lining_material()
	stage.add_child(cover)
	var shoulders := MeshInstance3D.new()
	shoulders.mesh = cap.mesh()
	shoulders.material_override = stage.paper_mat
	cover.add_child(shoulders)
	stage._tunnel_roofs.append(cover)
	stage._tunnel_fades.append([stage._fade_entry(cover, 0.0, [_tunnel_lining_material()], true, true), stage._fade_entry(shoulders, 0.0, [stage.paper_mat], true, true)])


## A short, warm wall wash makes the sponsor print readable at night.
func _tunnel_sponsor_lamp(b: PaperKit.Builder, centre: Vector3, toward: Vector2) -> void:
	var normal := Vector3(toward.x, 0.0, toward.y).normalized()
	var origin := centre + normal * 0.73 + Vector3.UP * 1.22
	var fixture := Transform3D(Basis.looking_at(-normal, Vector3.UP), origin)
	b.box(Vector3.ZERO, Vector3(0.48, 0.12, 0.25), fixture, Color("#373b41"))
	b.box(Vector3.DOWN * 0.067, Vector3(0.40, 0.028, 0.18), fixture, Color("#ffe6bc"), Color(-1, 0, 0), true)
	var lamp := SpotLight3D.new()
	lamp.name = "TunnelSponsorLamp"
	lamp.transform = Transform3D(Basis.looking_at(origin.direction_to(centre), Vector3.UP), origin - Vector3.UP * 0.09)
	lamp.light_color = Color("#ffe7bd")
	lamp.light_energy = 0.72
	lamp.spot_range = 3.8
	lamp.spot_angle = 58.0
	lamp.spot_attenuation = 1.4
	lamp.shadow_enabled = false
	Stage.fade_far_light(lamp, 40.0, 12.0)
	stage.add_child(lamp)
