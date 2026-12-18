class_name PaperBox
extends StyleBox
## A button / card / note face cut from paper: a hand-cut edge, a soft layered shadow and, optionally, a peeled
## corner, crumple creases and a coloured backing. Options are those of PaperCraft.paper_ops.

var o := {}
var ring := false   # focus ring: just a wobbly outline, no paper


static func make(fill: Color, edge: Color, opts := {}) -> PaperBox:
	var b := PaperBox.new()
	b.o = {"fill": fill, "edge": edge}
	b.o.merge(opts, true)
	var m: Vector4 = opts.get("margins", Vector4(22, 8, 22, 10))
	b.set_content_margin(SIDE_LEFT, m.x)
	b.set_content_margin(SIDE_TOP, m.y)
	b.set_content_margin(SIDE_RIGHT, m.z)
	b.set_content_margin(SIDE_BOTTOM, m.w)
	return b


func _draw(ci: RID, rect: Rect2) -> void:
	var opts := o.duplicate()
	if not opts.has("seed"):
		opts["seed"] = int(rect.size.x * 7.0 + rect.size.y * 13.0) % 9973
	var ops: Array
	if ring:
		var pts := PaperCraft.paper_outline(Rect2(Vector2.ZERO, rect.size).grow(2.0), int(opts["seed"]) + 3, float(opts.get("radius", 10.0)) + 2.0, 1.2, 12.0, 0.0)
		ops = [{"k": "line", "pts": pts + PackedVector2Array([pts[0]]), "col": opts["edge"], "w": float(opts.get("edge_w", 4.0))}]
	else:
		opts.erase("margins")
		ops = PaperCraft.ops_for(rect.size, opts)
	RenderingServer.canvas_item_add_set_transform(ci, Transform2D(0.0, rect.position))
	PaperCraft.draw_ops_rid(ci, ops)
	RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)
