class_name DepthCheck
extends RefCounted
## Developer check (Settings > Debug): renders a tiny scene with two walls at known distances and reads back what a shader
## sees through the depth texture. Tells us, on the real phone, whether depth-based effects (fog, ambient occlusion, depth
## of field) are possible in the Compatibility renderer before anything is built on them.

const NEAR_WALL := 10.0
const FAR_WALL := 40.0


## Returns {"ok": bool, "text": String}. `host` is any node in the tree (the check adds and removes its own viewport).
static func run(host: Node) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 72)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	host.add_child(vp)
	var cam := Camera3D.new()
	cam.current = true
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	vp.add_child(sun)
	for def: Array in [[-1.0, NEAR_WALL], [1.0, FAR_WALL]]:
		var wall := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(60, 60)
		wall.mesh = qm
		wall.position = Vector3(float(def[0]) * 30.0, 0.0, -float(def[1]))
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.6, 0.6, 0.6)
		wall.material_override = wm
		vp.add_child(wall)
	var quad := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	quad.mesh = q
	quad.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/depth_check.gdshader")
	quad.material_override = sm
	cam.add_child(quad)
	quad.position = Vector3(0, 0, -1)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return {"ok": false, "text": "FAIL: could not read the test picture back."}
	var dn := _decode(img.get_pixel(32, 36))
	var df := _decode(img.get_pixel(96, 36))
	var dsky := _decode(img.get_pixel(64, 2))
	# Readable = the two walls give clearly different, in-range numbers. Which way round they sit says which depth
	# convention the device uses (standard: far is nearer 1.0; reversed: near is nearer 1.0).
	var ok := absf(dn - df) > 0.0004 and dn > 0.0 and df > 0.0
	var conv := "reversed (near = bigger)" if dn > df else "standard (far = bigger)"
	var text := "%s: depth near wall %.5f, far wall %.5f (empty sky %.5f); %s. %s" % [
		"PASS" if ok else "FAIL", dn, df, dsky, conv,
		"Shaders can read scene depth on this device." if ok else "Depth is not readable on this device: build no depth-based effects."]
	return {"ok": ok, "text": text}


static func _decode(c: Color) -> float:
	return (floorf(c.r * 255.0 + 0.5) + c.g) / 255.0
