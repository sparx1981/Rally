class_name StageDebris
extends RefCounted
## What hard hits leave behind: loose stones, broken fence panels, falling leaves or snow, and scuff marks on walls.

var stage: Stage


func _init(for_stage: Stage) -> void:
	stage = for_stage


# Reuse the bounded fieldstone simulation. Only the struck fence batch changes.
func _scatter(pos: Vector3, velocity: Vector3, tint: Color, radius: float, wood := false) -> void:
	var n := MeshInstance3D.new()
	if wood:
		var b := PaperKit.Builder.new()
		var length := randf_range(.22,.95)
		b.card(PackedVector2Array([Vector2(-length*.5,-radius),Vector2(length*.5,-radius),
			Vector2(length*.32,0),Vector2(length*.44,radius),Vector2(-length*.5,radius)]),
			Transform3D.IDENTITY,tint,{"thick":.045,"lip":0.,"edge":0.})
		n.mesh = b.mesh()
		n.material_override = stage.paper_mat
	else:
		var sphere := SphereMesh.new()
		sphere.radial_segments = 7
		sphere.rings = 3
		sphere.radius = radius
		sphere.height = radius*2.
		var finish := StandardMaterial3D.new()
		finish.albedo_color = tint
		finish.roughness = .87
		sphere.material = finish
		n.mesh = sphere
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = pos
	stage.add_child(n)
	_stones.append({"node":n,"vel":velocity,"axis":Vector3(1,randf(),randf()).normalized(),
		"spin":randf_range(4.,11.),"rest":false,"age":0.,"radius":radius,"gravity":9.81})
	_trim_debris()


func tree_impact(idx: int, at: Vector2, direction: Vector2) -> void:
	var drop := stage.scenery.struck_tree(idx,stage._winter > .5 or stage.wx.kind == "snow",direction)
	if drop.is_empty():
		return
	for j in (4 if Settings.fx_level() < 2 else 8):
		var d := Vector2.from_angle(j*2.4)*randf_range(.35,1.)
		var radius := randf_range(.11,.19) if drop.snow else randf_range(.065,.10)
		_scatter(Vector3(at.x+d.x,drop.height+randf_range(-.5,.5),at.y+d.y),
			Vector3(d.x,randf_range(-1.,.4),d.y),drop.color,radius)


func break_fence(bar: Dictionary, station: float, reach: float, velocity: Vector2) -> bool:
	var panels: Array = bar.panels
	var dirty := {}
	var start := maxi(0,floori((station-reach-bar.s0)*.5))
	var last := mini(panels.size()-1,floori((station+reach-bar.s0)*.5))
	for i in range(start,last+1):
		var part: Dictionary = panels[i]
		if part.broken:
			continue
		part.broken = true
		if part.sign != null:
			part.sign.hide()
		var node: MeshInstance3D = part.node
		if not dirty.has(node):
			dirty[node] = node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = dirty[node][Mesh.ARRAY_VERTEX]
		# Collapse only this panel's triangles, retaining offsets for subsequent hits.
		for j in range(part.first+1,part.end):
			verts[j] = verts[part.first]
		dirty[node][Mesh.ARRAY_VERTEX] = verts
	for node: MeshInstance3D in dirty:
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,dirty[node])
		node.mesh = replacement
	if dirty.is_empty():
		return false
	var at := stage.track.edge_point(station,bar.side*stage.track.barrier_wall(bar,station))
	var v := velocity.limit_length(20.)*.35
	for j in 7:
		var along := stage.track.tang[stage.track.index_at(station)]*randf_range(-reach,reach)
		_scatter(Vector3(at.x+along.x,stage.track.terrain.height(at)+randf_range(.3,.8),at.y+along.y),
			Vector3(v.x+randf_range(-2.,2.),randf_range(2.,5.),v.y+randf_range(-2.,2.)),
			Color("#985d36").lightened(randf()*.32),.045,true)
	return true


func _trim_debris() -> void:
	while _stones.size() > 24:
		var old: Dictionary = _stones.pop_front()
		(old.node as Node3D).queue_free()


## Fieldstones knocked off a stone wall by a car: they fly towards the road, tumble, settle and are tidied away after a while.
var _stones: Array = []
var _stone_meshes: Array = []


func knock_stones(at: Vector2, toward_road: Vector2, strength: float, ground_y: float) -> void:
	if _stone_meshes.is_empty():
		var tones := [Color("#a39b8c"), Color("#b7ae9c"), Color("#8f887b"), Color("#c3bba8"), Color("#9c9384")]
		for k in tones.size():
			var sb := PaperKit.Builder.new(900 + k)
			sb.box(Vector3.ZERO, Vector3(0.50 - 0.04 * k, 0.26, 0.30 + 0.03 * k), Transform3D(), tones[k])
			_stone_meshes.append(sb.mesh())
	var count := 1 + (1 if strength > 5.0 else 0) + (1 if strength > 9.0 else 0) + (1 if strength > 14.0 else 0)
	var side := Vector2(-toward_road.y, toward_road.x)
	for i in count:
		var n := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = _stone_meshes[randi() % _stone_meshes.size()]
		mi.material_override = stage.paper_mat
		n.add_child(mi)
		stage.add_child(n)
		var p := at + side * randf_range(-0.8, 0.8) + toward_road * 0.3
		n.position = Vector3(p.x, ground_y + 0.45 + i * 0.3, p.y)
		var spd := 2.6 + strength * 0.5 + randf_range(0.0, 1.5)
		var dir := (toward_road + side * randf_range(-0.5, 0.5)).normalized()
		_stones.append({"node": n, "vel": Vector3(dir.x * spd, randf_range(2.0, 4.0), dir.y * spd), "axis": Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized(),
			"spin": randf_range(3.0, 8.0), "rest": false, "age": 0.0})
	_trim_debris()
	Sfx.play("thud", -8.0, 1.2)


func _stones_step(dt: float) -> void:
	if _stones.is_empty():
		return
	for st: Dictionary in _stones:
		var n: Node3D = st.node
		st.age = float(st.age) + dt
		if st.rest:
			continue
		var v: Vector3 = st.vel
		v.y -= float(st.get("gravity",22.0)) * dt
		n.position += v * dt
		n.rotate(st.axis, float(st.spin) * dt)
		var gy := stage.track.terrain.height(Vector2(n.position.x, n.position.z)) + float(st.get("radius",.13))
		if n.position.y <= gy and v.y < 0.0:
			n.position.y = gy
			if Vector2(v.x, v.z).length() < 1.0 and absf(v.y) < 2.0:
				st.rest = true
				var e := n.rotation
				n.rotation = Vector3(snappedf(e.x, PI * 0.5), e.y, snappedf(e.z, PI * 0.5))
			else:
				v.y = -v.y * 0.3
				v.x *= 0.6
				v.z *= 0.6
				st.spin = float(st.spin) * 0.6
		st.vel = v
	# Old stones sink away so they never pile up.
	for i in range(_stones.size() - 1, -1, -1):
		var st: Dictionary = _stones[i]
		if float(st.age) > 25.0:
			(st.node as Node3D).position.y -= dt * 0.3
			if float(st.age) > 29.0:
				(st.node as Node3D).queue_free()
				_stones.remove_at(i)


## Scrapes left on walls by hard hits. A fixed ring of scuffs: the oldest is reused.
var _scuffs: Array = []
var _scuff_tex: Texture2D
const MAX_SCUFFS := 70


func add_scuff(at: Vector2, toward_road: Vector2, strength: float, paint: Color, ground_y: float, span := .8) -> void:
	if _scuff_tex == null:
		var img := Image.create(96,32,false,Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 408
		for row in 32:
			var stripe := rng.randf_range(.18,1.) if row not in [9,14,20] else 0.
			for x in 96:
				var distance := Vector2(x/48.-1.,row/16.-1.).length()
				var opacity := (1.-smoothstep(.5,1.,distance))*stripe*rng.randf_range(.6,1.)
				img.set_pixel(x,row,Color(1,1,1,opacity))
		img.generate_mipmaps()
		_scuff_tex = ImageTexture.create_from_image(img)
	var node: MeshInstance3D
	if _scuffs.size() < MAX_SCUFFS:
		node = MeshInstance3D.new()
		node.mesh = QuadMesh.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(node)
		_scuffs.append(node)
	else:
		node = _scuffs.pop_front()
		_scuffs.append(node)
	var len_m := clampf(span + strength * 0.09, 0.8, 2.4)
	(node.mesh as QuadMesh).size = Vector2(len_m, clampf(0.08 + strength * 0.025, 0.10, 0.38))
	var m := node.material_override as StandardMaterial3D
	if m == null:
		m = StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _scuff_tex
	m.albedo_color = Color("#1c1612").lerp(paint, clampf(.23 + strength*.045,.23,.68))
	m.albedo_color.a = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	node.material_override = m
	node.visible = true
	# Lay it on the wall face: facing the road, along the wall, about the height of a bumper.
	var n3 := Vector3(toward_road.x, 0.0, toward_road.y).normalized()
	var along := Vector3(-n3.z, 0.0, n3.x)
	node.global_transform = Transform3D(Basis(along, Vector3.UP, n3), Vector3(at.x, ground_y + 0.40, at.y) + n3 * 0.02)
