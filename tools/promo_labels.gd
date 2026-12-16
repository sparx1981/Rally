extends Node
## Renders the trailer's on-screen labels as transparent PNGs using the game's own cardboard title plates (PaperTheme.plate).
##   godot --path . --rendering-driver opengl3 --resolution 1600x500 tools/promo_labels.tscn -- --out=/path/to/dir "--labels=A RALLY GAME MADE OF PAPER|EVERY STAGE UNFOLDS"
## One PNG per label, named label_01.png, label_02.png ... in the order given (separate labels with |).


func _arg(prefix: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _ready() -> void:
	var out := _arg("--out=", "/tmp")
	var size := int(_arg("--size=", "84"))
	var labels := _arg("--labels=", "PAPER RALLY").split("|", false)
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 500)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var n := 0
	for text in labels:
		n += 1
		var plate := PaperTheme.plate(text, size)
		plate.position = Vector2(40, 40)
		vp.add_child(plate)
		await get_tree().process_frame
		await get_tree().process_frame
		var r := Rect2(plate.position, plate.size).grow(36.0)   # room for the tape and the paper's drop shadow
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var crop := img.get_region(Rect2i(r.position, r.size))
		crop.save_png("%s/label_%02d.png" % [out, n])
		print("LABEL %02d %s %dx%d" % [n, text, crop.get_width(), crop.get_height()])
		plate.queue_free()
		await get_tree().process_frame
	get_tree().quit()
