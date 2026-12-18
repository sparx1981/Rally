extends Node
## Preview only (not in the game): paper tumbleweed rolling across a sand road and a pop-up snowman on a snow road.
##   OUT=dir godot --rendering-driver opengl3 --path . res://tools/critter_preview.tscn
func _ready() -> void:
	_run()

func _weed() -> ArrayMesh:
	var b := PaperKit.Builder.new(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# a ball of crossed paper rings, kraft and straw tones
	for i in 7:
		var ring := PackedVector2Array()
		var segs := 16
		for k in segs:
			var a := TAU * k / segs
			ring.append(Vector2(cos(a), sin(a)) * 0.5)
		var hole := PackedVector2Array()
		var col := Color("#b88f5a").lerp(Color("#8a6a3e"), rng.randf())
		var basis := Basis(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf() * PI)
		# thin ring = outer disc minus nothing: use thin spokes instead of a solid disc
		for k in 8:
			var a := TAU * k / 8.0 + rng.randf_range(-0.2, 0.2)
			var dir := Vector2(cos(a), sin(a))
			var nrm := Vector2(-dir.y, dir.x) * 0.025
			var p := PackedVector2Array([dir * 0.0 - nrm, dir * 0.5 - nrm, dir * 0.5 + nrm, dir * 0.0 + nrm])
			b.card(p, Transform3D(basis, Vector3.ZERO), col, {"thick": 0.02, "edge": 0.01})
		# outer wiry hoop as segments
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			var p0 := Vector2(cos(a0), sin(a0)) * 0.5
			var p1 := Vector2(cos(a1), sin(a1)) * 0.5
			var t := (p1 - p0).normalized()
			var nr := Vector2(-t.y, t.x) * 0.022
			b.card(PackedVector2Array([p0 - nr, p1 - nr, p1 + nr, p0 + nr]), Transform3D(basis, Vector3.ZERO), col, {"thick": 0.02, "edge": 0.01})
	return b.mesh()

func _snowman() -> ArrayMesh:
	var b := PaperKit.Builder.new(4)
	var white := Color("#f2f4f6")
	var shade := Color("#d9e0e8")
	# three stacked discs, each a crossed pair of cards so it reads from any side
	var radii := [0.55, 0.40, 0.28]
	var ys := [0.55, 1.35, 1.95]
	for i in 3:
		b.cross(PaperKit.circle(radii[i], 0, 0, 18), Transform3D(Basis(), Vector3(0, ys[i], 0)), white if i != 1 else shade, {"thick": 0.05})
	# carrot nose, hat, scarf, coal eyes on the front-facing card (card faces +z)
	b.card(PackedVector2Array([Vector2(0, 0.03), Vector2(0.34, 0), Vector2(0, -0.03)]), Transform3D(Basis(), Vector3(0.0, 1.98, 0.04)), Color("#e8742a"), {"thick": 0.04})
	for sx in [-0.09, 0.09]:
		b.card(PaperKit.circle(0.035, 0, 0, 8), Transform3D(Basis(), Vector3(sx, 2.06, 0.04)), Color("#2a2a2e"), {"thick": 0.03})
	b.card(PackedVector2Array([Vector2(-0.30, 0), Vector2(0.30, 0), Vector2(0.30, 0.26), Vector2(-0.30, 0.26)]), Transform3D(Basis(), Vector3(0, 2.2, 0)), Color("#2f3b52"), {"thick": 0.05})
	b.card(PackedVector2Array([Vector2(-0.19, 0), Vector2(0.19, 0), Vector2(0.17, 0.4), Vector2(-0.17, 0.4)]), Transform3D(Basis(), Vector3(0, 2.4, 0)), Color("#2f3b52"), {"thick": 0.05})
	b.card(PackedVector2Array([Vector2(-0.34, 0), Vector2(0.34, 0), Vector2(0.34, 0.1), Vector2(-0.34, 0.1)]), Transform3D(Basis(), Vector3(0, 1.72, 0.03)), Color("#c8402e"), {"thick": 0.05})
	return b.mesh()

func _stage(out: String, name: String, ground: Color, road: Color, bg: Color, frames: Array) -> void:
	pass

func _run() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/critters"
	DirAccess.make_dir_recursive_absolute(out)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/paper.gdshader")
	mat.set_shader_parameter("fibre", Stage.fibre_tex())
	var sets := [
		{"name": "tumbleweed", "ground": Color("#d9b56e"), "road": Color("#b89a6a"), "bg": Color("#f0d9a8")},
		{"name": "snowman", "ground": Color("#eef2f5"), "road": Color("#c9d2da"), "bg": Color("#cfe0ee")},
	]
	for s: Dictionary in sets:
		for fi in 4:
			var vp := SubViewport.new()
			vp.size = Vector2i(900, 520)
			vp.own_world_3d = true
			vp.msaa_3d = Viewport.MSAA_4X
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			add_child(vp)
			var env := Environment.new()
			env.background_mode = Environment.BG_COLOR
			env.background_color = s["bg"]
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color("#f4eee4")
			env.ambient_light_energy = 0.5
			var we := WorldEnvironment.new()
			we.environment = env
			vp.add_child(we)
			var key := DirectionalLight3D.new()
			key.light_energy = 0.9
			key.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
			vp.add_child(key)
			for pair in [[Vector2(200, 200), s["ground"], -0.02], [Vector2(8, 200), s["road"], 0.0]]:
				var g := MeshInstance3D.new()
				var pm := PlaneMesh.new()
				pm.size = pair[0]
				g.mesh = pm
				var gm := StandardMaterial3D.new()
				gm.albedo_color = pair[1]
				g.material_override = gm
				g.position.y = pair[2]
				vp.add_child(g)
			var mi := MeshInstance3D.new()
			mi.material_override = mat
			vp.add_child(mi)
			var t := fi / 3.0
			if s["name"] == "tumbleweed":
				mi.mesh = Critters._build_weed()
				var x := lerpf(-3.4, 3.4, t)
				var hop := absf(sin(t * TAU * 1.5)) * 0.18
				mi.scale = Vector3.ONE * 0.9
				mi.position = Vector3(x, 0.45 + hop, 0)
				mi.rotation = Vector3(0, 0, -x / 0.45)   # rolls along the road
			else:
				mi.mesh = Critters._build_snowman()
				# pop-up: hinge from flat on the ground, springy overshoot
				var amt: float = [0.0, 0.45, 0.85, 1.0][fi]
				var ang: float = (1.0 - amt) * deg_to_rad(88.0)
				if fi == 2:
					ang = deg_to_rad(-9.0)   # overshoot past upright
				mi.position = Vector3(-0.2, 0, 0)
				mi.rotation = Vector3(-ang, 0, 0)
				mi.scale = Vector3.ONE * (0.55 + 0.45 * amt)
			var cam := Camera3D.new()
			cam.fov = 38
			vp.add_child(cam)
			cam.position = Vector3(0.0, 1.8, 7.0)
			cam.look_at(Vector3(0, 0.9, 0))
			cam.current = true
			for _f in 6:
				await get_tree().process_frame
			await get_tree().create_timer(0.2).timeout
			vp.get_texture().get_image().save_png("%s/%s_%d.png" % [out, s["name"], fi])
			print("RENDER ", s["name"], fi)
			vp.queue_free()
	get_tree().quit()
