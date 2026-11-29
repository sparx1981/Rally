extends SceneTree
## Shader lab: renders stand-alone test scenes for ideas under evaluation. Nothing here ships in the game.
## godot --rendering-driver opengl3 --resolution 1280x720 --path . -s tools/lab/lab.gd -- --test=glass --out=/tmp/x

var _out := "/tmp"
var _base := ""

func _initialize() -> void:
	var test := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test="): test = a.substr(7)
		elif a.begins_with("--out="): _out = a.substr(6)
		elif a.begins_with("--base="): _base = a.substr(7)
	_go.call_deferred(test)

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _save(name: String) -> void:
	await _frames(6)
	var img: Image = root.get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, name])
	print("LAB saved ", name)

func _go(test: String) -> void:
	if test in ["all", "glass"]: await _glass()
	if test in ["all", "snow"]: await _snow()
	if test == "surfaces": await _surfaces()
	if test == "lens": await _lens()
	if test == "rays": await _rays()
	if test == "sheen": await _sheen()
	if test == "r5": await _round5()
	if test == "r6": await _round6()
	if test == "r7": await _round7()
	if test == "r8": await _round8()
	if test == "r9": await _round9()
	if test == "wake": await _wake_trail()
	if test in ["all", "water"]: await _water()
	if test in ["all", "land"]: await _land()
	quit()

# ---------------------------------------------------------------- 1: windscreen
func _glass() -> void:
	var tex := ImageTexture.create_from_image(Image.load_from_file(_base))
	var variants := [
		["glass_rain_still", 0, -1.15, -1.15, 0.0, 1.0],
		["glass_rain_wipe", 0, -1.15, -0.05, 1.0, 1.0],
		["glass_dust_still", 1, -1.15, -1.15, 0.0, 1.0],
		["glass_dust_wipe", 1, -1.15, 0.25, 1.0, 1.0],
	]
	for v in variants:
		var layer := CanvasLayer.new()
		root.add_child(layer)
		var rect := ColorRect.new()
		rect.size = Vector2(1280, 720)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://tools/lab/lab_glass.gdshader")
		sm.set_shader_parameter("scene", tex)
		sm.set_shader_parameter("mode", v[1])
		sm.set_shader_parameter("wiper_from", v[2])
		sm.set_shader_parameter("wiper_to", v[3])
		sm.set_shader_parameter("show_blade", v[4])
		sm.set_shader_parameter("amount", v[5])
		rect.material = sm
		layer.add_child(rect)
		await _save(v[0])
		layer.queue_free()
		await _frames(2)

# ---------------------------------------------------------------- 4: snow
func _snow() -> void:
	for mode in [0, 1]:
		var scene := _stage_env(Color("#cfdcee"), Color("#e9eef7"), -16.0, 35.0)
		var pm := PlaneMesh.new()
		pm.size = Vector2(14, 60)
		pm.subdivide_width = 280
		pm.subdivide_depth = 600
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		var mat := ShaderMaterial.new()
		mat.shader = load("res://tools/lab/lab_snow.gdshader")
		mat.set_shader_parameter("mode", mode)
		mi.material_override = mat
		mi.position = Vector3(0, 0, 0)
		scene.add_child(mi)
		var cam := Camera3D.new()
		cam.fov = 52
		cam.position = Vector3(0.2, 1.25, -7.0)
		scene.add_child(cam)
		cam.look_at(Vector3(0.6, 0.0, 3.0))
		cam.current = true
		await _save("snow_%s" % ["flat", "pressed"][mode])
		scene.queue_free()
		await _frames(2)

func _stage_env(sky: Color, ambient: Color, sun_pitch: float, sun_yaw: float) -> Node3D:
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(sun_pitch, sun_yaw, 0)
	sun.light_energy = 1.25
	sun.light_color = Color("#fff2dc")
	scene.add_child(sun)
	return scene

# ---------------------------------------------------------------- 5: water
func _water_plane(scene: Node3D, rings: float, wake: float, time: float) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(90, 90)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://tools/lab/lab_water.gdshader")
	mat.set_shader_parameter("rings", rings)
	mat.set_shader_parameter("wake", wake)
	mat.set_shader_parameter("time", time)
	mat.set_shader_parameter("car", Vector2(0, 0))
	mi.material_override = mat
	scene.add_child(mi)

func _water() -> void:
	# rain rings on a pond
	var s1 := _stage_env(Color("#e9cfae"), Color("#c9d3e0"), -30.0, 20.0)
	_water_plane(s1, 1.0, 0.0, 0.8)
	var c1 := Camera3D.new()
	c1.fov = 55
	c1.position = Vector3(0, 2.2, 8)
	s1.add_child(c1)
	c1.look_at(Vector3(0, 0, -2))
	c1.current = true
	await _save("water_rings")
	s1.queue_free()
	await _frames(2)
	# splash crown + wake behind a car crossing a ford
	for t in [0.10, 0.28, 0.55]:
		var s2 := _stage_env(Color("#e9cfae"), Color("#c9d3e0"), -30.0, 20.0)
		_water_plane(s2, 0.0, 1.0, 0.0)
		var car := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.0, 0.9, 1.7)
		car.mesh = bm
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color("#efe3c8")
		car.material_override = cm
		car.position = Vector3(0, 0.62, 0)
		s2.add_child(car)
		var cab := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(1.9, 0.6, 1.4)
		cab.mesh = bm2
		cab.material_override = cm
		cab.position = Vector3(-0.2, 1.15, 0)
		s2.add_child(cab)
		var stripe := MeshInstance3D.new()
		var bm3 := BoxMesh.new()
		bm3.size = Vector3(4.02, 0.12, 1.72)
		stripe.mesh = bm3
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color("#c8553d")
		stripe.material_override = sm
		stripe.position = Vector3(0, 0.7, 0)
		s2.add_child(stripe)
		for wx in [1.35, -1.35]:
			for wz in [0.9, -0.9]:
				var wh := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.42
				cyl.bottom_radius = 0.42
				cyl.height = 0.35
				wh.mesh = cyl
				var wm := StandardMaterial3D.new()
				wm.albedo_color = Color("#2b2420")
				wh.material_override = wm
				wh.rotation_degrees = Vector3(90, 0, 0)
				wh.position = Vector3(wx, 0.36, wz)
				s2.add_child(wh)
		_crown(s2, Vector3(1.45, 0.0, 0.95), t, 1)
		_crown(s2, Vector3(1.45, 0.0, -0.95), t, 2)
		_crown(s2, Vector3(-1.4, 0.0, 0.95), t * 0.9, 3)
		_crown(s2, Vector3(-1.4, 0.0, -0.95), t * 0.9, 4)
		var c2 := Camera3D.new()
		c2.fov = 50
		c2.position = Vector3(-8.5, 3.0, 7.0)
		s2.add_child(c2)
		c2.look_at(Vector3(-3.5, 0.3, 0))
		c2.current = true
		await _save("water_wake_%d" % int(t * 100))
		s2.queue_free()
		await _frames(2)

func _crown(scene: Node3D, origin: Vector3, t: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.96, 0.99, 1.0, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	var n := 140
	mm.instance_count = n
	for i in n:
		var th := rng.randf() * TAU
		var v := rng.randf_range(3.4, 6.2)
		var el := deg_to_rad(rng.randf_range(48.0, 72.0))
		var vel := Vector3(cos(th) * cos(el) * v + 3.0, sin(el) * v, sin(th) * cos(el) * v)
		var p := origin + vel * t + Vector3(0, -4.9 * t * t, 0) - Vector3(3.0 * t, 0, 0) * 0.0
		p.y = maxf(p.y, 0.0)
		var sz := rng.randf_range(0.10, 0.22) * (1.0 - t * 0.4)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sz), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	scene.add_child(mmi)
	# translucent sheet: a flared ring that thins as it rises
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.55 + t * 1.6
	cyl.bottom_radius = 0.3 + t * 0.9
	cyl.height = 0.22 + t * 0.7
	cyl.radial_segments = 14
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.9, 0.96, 1.0, maxf(0.0, 0.62 - t * 0.7))
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cyl.material = cmat
	var sheet := MeshInstance3D.new()
	sheet.mesh = cyl
	sheet.position = origin + Vector3(0.5 * t, cyl.height * 0.5, 0)
	scene.add_child(sheet)

# ---------------------------------------------------------------- 6: landforms
func _land() -> void:
	var names := ["rolling", "dunes", "yardang", "strata"]
	for k in names.size():
		var scene := _stage_env(Color("#f1d3b0"), Color("#c9b8a0"), -38.0, 55.0)
		var mi := MeshInstance3D.new()
		mi.mesh = _heightfield(names[k])
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mi.material_override = mat
		scene.add_child(mi)
		var cam := Camera3D.new()
		cam.fov = 44
		cam.far = 2000
		cam.position = Vector3(-300, 170, 430)
		scene.add_child(cam)
		cam.look_at(Vector3(0, 10, 0))
		cam.current = true
		await _save("land_" + names[k])
		scene.queue_free()
		await _frames(2)

func _hfunc(kind: String, x: float, z: float, n: FastNoiseLite, n2: FastNoiseLite) -> float:
	match kind:
		"rolling":
			return n.get_noise_2d(x * 0.5, z * 0.5) * 30.0 + 12.0
		"dunes":
			var warp := n.get_noise_2d(x * 0.3, z * 0.3) * 3.4
			var ph := x * 0.0085 + warp + z * 0.0015
			var f := ph - floorf(ph)
			var prof := pow(f / 0.8, 1.5) if f < 0.8 else (1.0 - f) / 0.2
			var amp := 20.0 + n2.get_noise_2d(x * 0.25, z * 0.25) * 8.0
			return prof * amp
		"yardang":
			var s := n.get_noise_2d(x * 0.15, z * 1.15)
			var ridge := smoothstep(-0.05, 0.38, s)
			var floor_ripple := n2.get_noise_2d(x * 3.0, z * 3.0) * 0.45
			return ridge * (26.0 + n2.get_noise_2d(x * 0.3, z * 0.3) * 8.0) + floor_ripple
		_:
			var base := n.get_noise_2d(x * 0.22, z * 0.22) * 0.5 + 0.5
			var layers := 7.0
			var q := base * layers
			var fl := floorf(q)
			var step_h := (fl + smoothstep(0.78, 1.0, q - fl)) / layers
			var gully := absf(n2.get_noise_2d(x * 0.6, z * 0.6))
			return step_h * 55.0 - (1.0 - smoothstep(0.0, 0.10, gully)) * 9.0
	return 0.0

func _heightfield(kind: String) -> ArrayMesh:
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.012
	n.fractal_octaves = 2
	var n2 := FastNoiseLite.new()
	n2.seed = 5
	n2.frequency = 0.02
	n2.fractal_octaves = 2
	var res := 140
	var size := 760.0
	var step := size / float(res)
	var hs: Array = []
	for j in res + 1:
		for i in res + 1:
			hs.append(_hfunc(kind, (float(i) - res * 0.5) * step, (float(j) - res * 0.5) * step, n, n2))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var cols := [Color("#d9a566"), Color("#c4854e"), Color("#9a6140"), Color("#eac98a")]
	for j in res:
		for i in res:
			var idx := [j * (res + 1) + i, j * (res + 1) + i + 1, (j + 1) * (res + 1) + i + 1, (j + 1) * (res + 1) + i]
			var pts: Array = []
			for q in idx:
				var ii: int = q % (res + 1)
				var jj: int = q / (res + 1)
				pts.append(Vector3((float(ii) - res * 0.5) * step, hs[q], (float(jj) - res * 0.5) * step))
			for tri in [[0, 1, 2], [0, 2, 3]]:
				var a: Vector3 = pts[tri[0]]
				var b: Vector3 = pts[tri[1]]
				var c: Vector3 = pts[tri[2]]
				var nrm := (b - a).cross(c - a).normalized()
				var h := (a.y + b.y + c.y) / 3.0
				var col: Color = cols[0].lerp(cols[3], clampf(h / 28.0, 0.0, 1.0))
				col = col.lerp(cols[2], clampf((1.0 - absf(nrm.y)) * 1.6, 0.0, 0.7))
				col = col.lightened(0.03 * float((i * 7 + j * 13) % 3))
				for p in [a, b, c]:
					st.set_color(col)
					st.add_vertex(p)
	st.generate_normals()
	return st.commit()

func _surfaces() -> void:
	var defs := {
		"snow": {"col": Color("#f0f4ff"), "tc": Color("#cfe0ff"), "tm": 0.85, "depth": 0.11, "rim": 0.055, "edge": 0.10, "rw": 0.10, "rough": 0.92, "na": 0.012, "nf": 5.0, "sky": Color("#cfdcee")},
		"sand": {"col": Color("#e6c48f"), "tc": Color("#c9a06a"), "tm": 0.55, "depth": 0.07, "rim": 0.05, "edge": 0.24, "rw": 0.17, "rough": 0.95, "na": 0.02, "nf": 3.0, "sky": Color("#efd9b8")},
		"mud": {"col": Color("#5b3f2b"), "tc": Color("#241811"), "tm": 0.92, "depth": 0.16, "rim": 0.10, "edge": 0.05, "rw": 0.07, "rough": 0.12, "na": 0.035, "nf": 3.0, "sky": Color("#b9b4ad")},
		"gravel": {"col": Color("#9d9486"), "tc": Color("#82796c"), "tm": 0.6, "depth": 0.05, "rim": 0.045, "edge": 0.14, "rw": 0.10, "rough": 0.95, "na": 0.025, "nf": 16.0, "sky": Color("#d6d2c8")},
	}
	for k in defs.keys():
		var d: Dictionary = defs[k]
		var scene := _stage_env(d["sky"], (d["sky"] as Color).lerp(Color.WHITE, 0.3), -16.0, 35.0)
		var pm := PlaneMesh.new()
		pm.size = Vector2(14, 60)
		pm.subdivide_width = 280
		pm.subdivide_depth = 600
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		var mat := ShaderMaterial.new()
		mat.shader = load("res://tools/lab/lab_snow.gdshader")
		mat.set_shader_parameter("mode", 1)
		mat.set_shader_parameter("snow", d["col"])
		mat.set_shader_parameter("trough_col", d["tc"])
		mat.set_shader_parameter("trough_mix", d["tm"])
		mat.set_shader_parameter("depth", d["depth"])
		mat.set_shader_parameter("rim", d["rim"])
		mat.set_shader_parameter("edge", d["edge"])
		mat.set_shader_parameter("rim_w", d["rw"])
		mat.set_shader_parameter("rough_t", d["rough"])
		mat.set_shader_parameter("noise_amp", d["na"])
		mat.set_shader_parameter("noise_freq", d["nf"])
		mi.material_override = mat
		scene.add_child(mi)
		var cam := Camera3D.new()
		cam.fov = 52
		cam.position = Vector3(0.2, 1.25, -7.0)
		scene.add_child(cam)
		cam.look_at(Vector3(0.6, 0.0, 3.0))
		cam.current = true
		await _save("surf_" + k)
		scene.queue_free()
		await _frames(2)

func _lens() -> void:
	var tex := ImageTexture.create_from_image(Image.load_from_file(_base))
	for v in [["lens_a", 0.0, 0.55], ["lens_b", 3.0, 0.8], ["lens_c", 7.0, 1.0]]:
		var layer := CanvasLayer.new()
		root.add_child(layer)
		var rect := ColorRect.new()
		rect.size = Vector2(1280, 720)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://tools/lab/lab_lens.gdshader")
		sm.set_shader_parameter("scene", tex)
		sm.set_shader_parameter("phase", v[1])
		sm.set_shader_parameter("intensity", v[2])
		rect.material = sm
		layer.add_child(rect)
		await _save(v[0])
		layer.queue_free()
		await _frames(2)

# a wake that follows the path the boat actually took: each trail point sheds a ring that widens with age
func _wake_trail() -> void:
	var s2 := _stage_env(Color("#e9cfae"), Color("#c9d3e0"), -30.0, 20.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(90, 90)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://tools/lab/lab_trail.gdshader")
	var trail: PackedVector4Array = PackedVector4Array()
	# a car swinging through a right-hand bend at 14 m/s, sampled every 0.22 s for 6 s
	var pos := Vector2(0, 0)
	var heading := 0.0
	var pts: Array = []
	for i in 28:
		pts.append(Vector4(pos.x, pos.y, float(i) * 0.22, 0.0))
		heading += 0.045 + (0.02 if i < 10 else 0.0)
		pos -= Vector2(cos(heading), sin(heading)) * 14.0 * 0.22
	for p in pts:
		trail.append(p)
	while trail.size() < 32:
		trail.append(Vector4(0, 0, 99.0, 0))
	mat.set_shader_parameter("trail", trail)
	mi.material_override = mat
	s2.add_child(mi)
	var car := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.0, 0.9, 1.7)
	car.mesh = bm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color("#efe3c8")
	car.material_override = cm
	car.position = Vector3(0, 0.6, 0)
	s2.add_child(car)
	var cam := Camera3D.new()
	cam.fov = 55
	cam.position = Vector3(8, 14, 14)
	s2.add_child(cam)
	cam.look_at(Vector3(-8, 0, -4))
	cam.current = true
	await _save("wake_trail")

func _rays() -> void:
	var img := Image.load_from_file(_base)
	# the sun is the centroid of the brightest pixels
	var sx := 0.0
	var sy := 0.0
	var n := 0.0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 2.35:
				sx += float(x)
				sy += float(y)
				n += 1.0
	var sun := Vector2(sx / maxf(n, 1.0) / img.get_width(), sy / maxf(n, 1.0) / img.get_height()) if n > 0.0 else Vector2(0.5, 0.2)
	print("LAB sun uv ", sun, " n=", n)
	var tex := ImageTexture.create_from_image(img)
	for v in [["rays_off", 0.0], ["rays_on", 1.6]]:
		var layer := CanvasLayer.new()
		root.add_child(layer)
		var rect := ColorRect.new()
		rect.size = Vector2(1280, 720)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://tools/lab/lab_rays.gdshader")
		sm.set_shader_parameter("scene", tex)
		sm.set_shader_parameter("sun_uv", sun)
		sm.set_shader_parameter("strength", v[1])
		rect.material = sm
		layer.add_child(rect)
		await _save(v[0])
		layer.queue_free()
		await _frames(2)

func _sheen() -> void:
	var tex: Texture2D = load("res://ui/previews/canyon.png")
	for v in [["sheen_a", Vector2(0.18, 0.25)], ["sheen_b", Vector2(0.5, 0.45)], ["sheen_c", Vector2(0.85, 0.7)]]:
		var layer := CanvasLayer.new()
		root.add_child(layer)
		var rect := ColorRect.new()
		rect.position = Vector2(180, 40)
		rect.size = Vector2(920, 640)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://tools/lab/lab_sheen.gdshader")
		sm.set_shader_parameter("art", tex)
		sm.set_shader_parameter("light", v[1])
		rect.material = sm
		var bg := ColorRect.new()
		bg.size = Vector2(1280, 720)
		bg.color = Color("#3a2f28")
		layer.add_child(bg)
		layer.add_child(rect)
		await _save(v[0])
		layer.queue_free()
		await _frames(2)

func _round5() -> void:
	var a := ImageTexture.create_from_image(Image.load_from_file(_base))
	var b := ImageTexture.create_from_image(Image.load_from_file(_base.replace("loading", "other")))
	# --- burn transition
	for v in [["burn_a", 0.28], ["burn_b", 0.55], ["burn_c", 0.82]]:
		var layer := CanvasLayer.new()
		root.add_child(layer)
		var rect := ColorRect.new()
		rect.size = Vector2(1280, 720)
		var sm := ShaderMaterial.new()
		sm.shader = load("res://tools/lab/lab_burn.gdshader")
		sm.set_shader_parameter("a", a)
		sm.set_shader_parameter("b", b)
		sm.set_shader_parameter("progress", v[1])
		rect.material = sm
		layer.add_child(rect)
		await _save(v[0])
		layer.queue_free()
		await _frames(2)
	# --- liquid glass buttons over a game frame
	var layer2 := CanvasLayer.new()
	root.add_child(layer2)
	var bg := TextureRect.new()
	bg.texture = b
	bg.size = Vector2(1280, 720)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer2.add_child(bg)
	var specs := [["GAS", Vector2(940, 470), Vector2(260, 190), 0.0], ["BRAKE", Vector2(630, 540), Vector2(230, 130), 0.0], ["HAND", Vector2(830, 330), Vector2(200, 110), 1.0]]
	for sp in specs:
		var r := ColorRect.new()
		r.position = sp[1]
		r.size = sp[2]
		var m := ShaderMaterial.new()
		m.shader = load("res://tools/lab/lab_glass_btn.gdshader")
		m.set_shader_parameter("size", sp[2])
		m.set_shader_parameter("press", sp[3])
		r.material = m
		layer2.add_child(r)
		var l := Label.new()
		l.text = sp[0]
		l.position = sp[1]
		l.size = sp[2]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 34)
		l.add_theme_color_override("font_color", Color("#2b1d12"))
		layer2.add_child(l)
	await _save("glass_btn")
	layer2.queue_free()
	await _frames(2)
	# --- cloth banners and materials
	var scene := _stage_env(Color("#cfd9e8"), Color("#e8eef7"), -30.0, 40.0)
	var cols := [Color("#c8402e"), Color("#2f5d8a"), Color("#e8b04a")]
	for i in 3:
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.2, 1.2)
		pm.subdivide_width = 40
		pm.subdivide_depth = 20
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.rotation_degrees = Vector3(90, 0, 0)
		mi.position = Vector3(-2.4 + i * 2.5, 1.6, 0)
		var cm := ShaderMaterial.new()
		cm.shader = load("res://tools/lab/lab_cloth.gdshader")
		cm.set_shader_parameter("base", cols[i])
		cm.set_shader_parameter("wind", 0.4 + i * 0.5)
		cm.set_shader_parameter("tm", 1.3 + i)
		mi.material_override = cm
		scene.add_child(mi)
		var pole := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.03
		cyl.bottom_radius = 0.03
		cyl.height = 2.6
		pole.mesh = cyl
		pole.position = Vector3(-2.4 + i * 2.5 - 1.1, 1.3, 0)
		scene.add_child(pole)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.7, 6.5)
	cam.fov = 45
	scene.add_child(cam)
	cam.look_at(Vector3(0, 1.5, 0))
	cam.current = true
	await _save("cloth")
	scene.queue_free()
	await _frames(2)
	var s2 := _stage_env(Color("#cfd9e8"), Color("#e8eef7"), -30.0, 40.0)
	var envr: Environment = (s2.get_child(0) as WorldEnvironment).environment
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color("#8fb4e6")
	psm.sky_horizon_color = Color("#f4efe4")
	psm.ground_horizon_color = Color("#d9c9a8")
	sky.sky_material = psm
	envr.background_mode = Environment.BG_SKY
	envr.sky = sky
	envr.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.6, 0.3, 1.4)
	board.mesh = bm
	var wm := ShaderMaterial.new()
	wm.shader = load("res://tools/lab/lab_wood.gdshader")
	board.material_override = wm
	board.position = Vector3(0, 0.15, 0)
	s2.add_child(board)
	var bar := MeshInstance3D.new()
	var cb := CylinderMesh.new()
	cb.top_radius = 0.22
	cb.bottom_radius = 0.22
	cb.height = 3.0
	bar.mesh = cb
	bar.rotation_degrees = Vector3(0, 0, 90)
	bar.position = Vector3(0, 0.75, 0)
	var mm := ShaderMaterial.new()
	mm.shader = load("res://tools/lab/lab_metal.gdshader")
	bar.material_override = mm
	s2.add_child(bar)
	var cam2 := Camera3D.new()
	cam2.position = Vector3(0, 1.6, 4.2)
	cam2.fov = 42
	s2.add_child(cam2)
	cam2.look_at(Vector3(0, 0.45, 0))
	cam2.current = true
	await _save("materials")
	s2.queue_free()


func _round6() -> void:
	var b := ImageTexture.create_from_image(Image.load_from_file(_base.replace("loading", "other")))
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color("#cdb48c")
	bg.size = Vector2(1280, 720)
	layer.add_child(bg)
	var art := ImageTexture.create_from_image(Image.load_from_file(_base))
	for spec in [[Vector2(70, 90), -0.04, b], [Vector2(560, 140), 0.03, art], [Vector2(300, 400), 0.015, b]]:
		var shadow := ColorRect.new()
		shadow.size = Vector2(440, 290)
		shadow.position = spec[0] + Vector2(8, 12)
		shadow.rotation = spec[1]
		shadow.color = Color(0.2, 0.12, 0.05, 0.28)
		layer.add_child(shadow)
		var card := ColorRect.new()
		card.size = Vector2(440, 290)
		card.position = spec[0]
		card.rotation = spec[1]
		var m := ShaderMaterial.new()
		m.shader = load("res://tools/lab/lab_tear.gdshader")
		m.set_shader_parameter("art", spec[2])
		m.set_shader_parameter("size", Vector2(440, 290))
		card.material = m
		layer.add_child(card)
	await _save("tear")


func _round7() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#e8d9b8")
	e.ambient_light_color = Color(1, 0.95, 0.85)
	e.ambient_light_energy = 0.9
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18, 200, 0)
	world.add_child(sun)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600, 600)
	pm.subdivide_width = 4
	pm.subdivide_depth = 4
	sea.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("paper_tint", Color("#4f86a8"))
	m.set_shader_parameter("glint_dir", sun.global_basis.z)
	m.set_shader_parameter("glitter", 1.0)
	sea.material_override = m
	world.add_child(sea)
	var cam := Camera3D.new()
	cam.fov = 60
	world.add_child(cam)
	cam.position = Vector3(0, 6, 0)
	cam.look_at(Vector3(0, 2.0, -40))
	cam.current = true
	await _frames(6)
	await _save("sea_glitter_on")
	m.set_shader_parameter("glitter", 0.0)
	await _frames(4)
	await _save("sea_glitter_off")


func _round8() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color("#b89c72")
	bg.size = Vector2(1280, 720)
	layer.add_child(bg)
	var light := Vector2(640, 330)
	var cards := [Vector2(90, 90), Vector2(460, 90), Vector2(830, 90), Vector2(90, 380), Vector2(460, 380), Vector2(830, 380)]
	for c in cards:
		var r := ColorRect.new()
		r.position = c
		r.size = Vector2(350, 240)
		var m := ShaderMaterial.new()
		m.shader = load("res://tools/lab/lab_flash.gdshader")
		m.set_shader_parameter("size", Vector2(350, 240))
		m.set_shader_parameter("light_px", light - c)
		r.material = m
		layer.add_child(r)
		var l := Label.new()
		l.text = ["Meadow Run", "Sandstone Canyon", "Autumn Ridge", "Moorland Mire", "Pinewood Deluge", "Harbour Lanes"][cards.find(c)]
		l.position = c + Vector2(24, 24)
		l.add_theme_font_size_override("font_size", 28)
		l.add_theme_color_override("font_color", Color("#3a2a1c"))
		layer.add_child(l)
	await _save("flash")


func _round9() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#d9cdb0")
	e.ambient_light_color = Color(1, 0.95, 0.85)
	e.ambient_light_energy = 0.8
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(40, 40)
	ground.mesh = pl
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#b9a87c")
	ground.material_override = gm
	world.add_child(ground)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/paper.gdshader")
	var pal: Dictionary = Catalog.stages()[17]["pal"]
	for k in 6:
		var info: Dictionary = Pieces.make("moss", pal, 77 + k * 31)
		var mi := MeshInstance3D.new()
		mi.mesh = info["mesh"]
		mi.material_override = mat
		mi.position = Vector3(-4.0 + k * 1.6, 0, 0)
		world.add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.position = Vector3(0, 2.2, 5.5)
	cam.look_at(Vector3(0, 0.2, 0))
	cam.current = true
	await _frames(6)
	await _save("moss")
