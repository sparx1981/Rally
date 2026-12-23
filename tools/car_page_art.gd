extends Node3D
## Pictures for the car choice page. Needs a display (xvfb-run) because it renders.
##   OUT=/tmp/art godot --path . --rendering-driver opengl3 --resolution 3642x1080 res://tools/car_page_art.tscn
##       writes park.png and stand.png, the service park without and with the turntable; tools/car_page_art.py joins them
##       into ui/car_park.jpg.
##   THUMBS=1 godot --path . --rendering-driver opengl3 res://tools/car_page_art.tscn
##       photographs every car into ui/car_thumbs. Run this again after changing how a car looks.

const STAGE := 40                      # the canyon: the same desert as the title picture
const SPOT := Vector3(-0.2, 0.0, 12.0)  # where the car stands in the parc fermé lot, just in front of the service tents
const DISC := 3.15                      # turntable radius, as in car_page_art.py
const LIFT := 0.42


func _ready() -> void:
	if OS.get_environment("THUMBS") != "":
		await _thumbs()
	else:
		await _park(OS.get_environment("OUT"))
	get_tree().quit()


func _thumbs() -> void:
	DirAccess.make_dir_recursive_absolute("res://ui/car_thumbs")
	var preview := CarPreview.new()
	preview.still = true
	add_child(preview)
	preview.size = Vector2(500, 400)
	var cars := Catalog.cars()
	for i in cars.size():
		preview.show_car(Catalog.livery(cars[i], 0), i + 1)
		for k in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := preview.shot()
		img = img.get_region(img.get_used_rect())
		img.resize(220, int(220.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
		img.save_png("res://ui/car_thumbs/%s.png" % cars[i]["id"])


func _park(out: String) -> void:
	Settings.apply_preset("ultra")
	Settings.data["popups"] = false
	var st := Stage.new()
	add_child(st)
	st.build(Catalog.stages()[STAGE], 0)
	var lot := st.roadside.parc_root.global_transform
	var set_root := Node3D.new()
	add_child(set_root)
	set_root.global_transform = lot * Transform3D(Basis(), SPOT)
	var mat := st.car_material()
	# Rally cars at the tents: which car, livery, where (metres right of and beyond the turntable), heading.
	for p: Array in [["lynx", 0, -5.6, 4.6, 2.5], ["quadra", 2, 1.2, 7.4, 3.7], ["stiletto", 0, 6.4, 4.4, 2.2], ["drover", 1, -10.4, 7.6, 2.9], ["nimbus", 0, 10.8, 7.6, 3.5]]:
		for i in Catalog.cars().size():
			if Catalog.cars()[i]["id"] == p[0]:
				var root: Node3D = CarModel.build(Catalog.livery(Catalog.cars()[i], p[1]), i + 1, mat)["root"]
				set_root.add_child(root)
				root.position = Vector3(-float(p[2]), Stage.ROAD_Y + 0.02, p[3])
				root.rotation.y = p[4]
	_clutter(set_root, st.paper_mat)
	var stand := _turntable(st.paper_mat)
	set_root.add_child(stand)
	# The same view of the car as CarPreview has, so the car sits squarely on the picture.
	var cam := Camera3D.new()
	cam.fov = rad_to_deg(2.0 * atan(360.0 / (409.5 / tan(deg_to_rad(14.0)))))
	cam.far = 600.0
	set_root.add_child(cam)
	cam.position = Vector3(0, 6.2 + LIFT, -9.8)
	cam.look_at(set_root.global_transform * Vector3(0, 0.6 + LIFT, 0))
	cam.current = true
	st.update(0.016, cam.global_position, 200.0, st.track.length - StageRoadside.PARC_BACK, cam)
	for shown: bool in [false, true]:
		stand.visible = shown
		for k in 5:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, "stand" if shown else "park"])


## Tyre stacks, toolboxes and cones, as a service park has.
func _clutter(root: Node3D, mat: Material) -> void:
	var b := PaperKit.Builder.new(77)
	for t: Array in [[-3.4, 6.2, 4], [-2.5, 6.6, 3], [4.0, 6.9, 4], [4.8, 6.5, 2], [-8.6, 4.4, 3], [8.8, 4.2, 4]]:
		for k in int(t[2]):
			for part in 4:   # round enough once blurred: the same box turned four ways
					b.box(Vector3.ZERO, Vector3(0.74, 0.25, 0.32), Transform3D(Basis(Vector3.UP, part * PI / 4.0), Vector3(-float(t[0]), 0.16 + k * 0.29, t[1])), Color("#2f2926"))
	for t: Array in [[-0.9, 5.7, "#c8453a"], [3.1, 4.9, "#3f6fa8"], [-7.6, 6.2, "#e8b04a"], [8.0, 6.0, "#c8453a"]]:
		b.box(Vector3(-float(t[0]), 0.42, t[1]), Vector3(1.0, 0.7, 0.55), Transform3D(), Color(str(t[2])))
		b.box(Vector3(-float(t[0]), 0.8, t[1]), Vector3(1.06, 0.07, 0.6), Transform3D(), Color("#f1e6cf"))
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = mat
	root.add_child(mi)


## A round of corrugated card with a red and white kerb round its rim and tyre marks across the top.
func _turntable(mat: Material) -> Node3D:
	var b := PaperKit.Builder.new(5)
	var card := Color("#f0dcb4")
	var n := 72
	for i in n:
		var a := TAU * i / n
		var c := TAU * (i + 1) / n
		var da := Vector3(cos(a), 0, sin(a))
		var dc := Vector3(cos(c), 0, sin(c))
		var top := Vector3.UP * LIFT
		var kerb := Color("#d23a30") if (i / 3) % 2 == 0 else Color("#f6efe2")
		b.quad(top, da * (DISC - 0.34) + top, dc * (DISC - 0.34) + top, top, Vector3.UP, PaperKit.lin(card))
		b.quad(da * (DISC - 0.34) + top, da * DISC + top, dc * DISC + top, dc * (DISC - 0.34) + top, Vector3.UP, PaperKit.lin(kerb))
		b.quad(da * DISC + top, da * DISC, dc * DISC, dc * DISC + top, (da + dc).normalized(), PaperKit.lin(Color("#a97747").darkened(0.22 * float(i % 2))))
	for side: float in [-0.78, 0.78]:
		for k in 9:
			var z := -2.6 + k * 0.6
			b.quad(Vector3(side - 0.13, LIFT + 0.006, z), Vector3(side + 0.13, LIFT + 0.006, z), Vector3(side + 0.13, LIFT + 0.006, z + 0.42), Vector3(side - 0.13, LIFT + 0.006, z + 0.42),
				Vector3.UP, PaperKit.lin(card.darkened(0.12)))
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = mat
	mi.rotation.y = 0.72
	return mi
