extends Node
## Renders dust, smoke, tyre smoke and water spray puffs over a ground plane.
##   OUT=/tmp/fx xvfb-run godot --rendering-driver opengl3 --path . res://tools/fx_check.tscn
func _ready() -> void:
	var out := OS.get_environment("OUT") if OS.get_environment("OUT") != "" else "/tmp/fx"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(1400, 700)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#9fb8c8")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#f4eee4")
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	vp.add_child(key)
	Puffs.set_light(key.global_transform.basis.z, Color(1, 1, 1))
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 30)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#a99a78")
	pm.material = gm
	ground.mesh = pm
	vp.add_child(ground)
	var leak := Color(0.63, 0.38, 0.17)
	var kinds := [["dust", Color("#c9b48a")], ["smoke", Color(0.92, 0.92, 0.94)], ["exhaust", Color(0.55, 0.53, 0.52)], ["spray", Color("#c8d9dd")], ["splash", Color("#dde7ec")]]
	var x := -10.0
	for k in kinds:
		var p := Puffs.make(k[0], k[1], leak)
		p.position = Vector3(x, 0.4, 0)
		p.direction = Vector3(0, 0.8, -0.6)
		if k[0] == "splash":
			p.emitting = true
			p.one_shot = false
		else:
			p.emitting = true
		vp.add_child(p)
		x += 5.0
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.4, 9)
	cam.rotation = Vector3(deg_to_rad(-10), 0, 0)
	cam.fov = 45
	vp.add_child(cam)
	await get_tree().create_timer(2.2).timeout
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "/fx.png")
	get_tree().quit()
