class_name PaperSheet
extends PanelContainer
## A sheet of cream paper on a cardboard board: the clipboard / folder behind settings, results, loading and
## tutorial pages. Children sit on the paper.

enum Deco { NONE, TAPE, CLIP, BINDER }

var deco := Deco.TAPE:
	set(v):
		deco = v
		set_pad(_pad)
var _pad := 26.0
var crease := false
var stack := true
var fold := 30.0
var frame := 16.0
var sheet_color := PaperCraft.SHEET
var sheet_edge := PaperCraft.SHEET_EDGE
var grid := 0.0   # blueprint grid spacing in pixels; 0 = plain paper


func _init(pad := 26.0) -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_pad(pad)


func set_pad(pad: float) -> void:
	_pad = pad
	var e := StyleBoxEmpty.new()
	e.content_margin_left = frame + pad
	e.content_margin_right = frame + pad
	e.content_margin_top = frame + pad * 0.8 + (24.0 if deco == Deco.CLIP else 0.0)
	e.content_margin_bottom = frame + pad * 0.8
	add_theme_stylebox_override("panel", e)


func _draw_piece(rect: Rect2, angle: float, o: Dictionary) -> void:
	draw_set_transform_matrix(Transform2D(angle, rect.get_center()) * Transform2D(0.0, -rect.size * 0.5))
	PaperCraft.draw_ops(self, PaperCraft.ops_for(rect.size, o))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# the cardboard board, with a soft shadow and a ragged cut edge
	_draw_piece(r, 0.0, {"fill": PaperCraft.KRAFT, "edge": PaperCraft.KRAFT_DARK, "edge_w": 3.0, "seed": 5, "radius": 12.0, "amp": 2.2, "step": 22.0, "shadow": 1.5, "light": 1.0, "crumple": true})
	draw_texture_rect(PaperCraft.kraft_tex(), r.grow(-7.0), true, Color(1, 1, 1, 0.35))
	PaperCraft.zigzag(self, Rect2(r.position + Vector2(14, 6), Vector2(r.size.x - 28, 0)), Color(PaperCraft.KRAFT_DARK, 0.4))
	PaperCraft.zigzag(self, Rect2(r.position + Vector2(14, r.size.y - 12), Vector2(r.size.x - 28, 0)), Color(PaperCraft.KRAFT_DARK, 0.4))
	var inner := r.grow(-frame)
	# a couple of loose sheets underneath, slightly out of square
	if stack and inner.size.x > 260.0:
		_draw_piece(inner.grow(-2.0), 0.011, {"fill": sheet_color.darkened(0.06), "edge": sheet_edge, "seed": 21, "radius": 3.0, "amp": 1.8, "step": 14.0, "shadow": 0.5, "light": 0.4, "fold": fold})
		_draw_piece(inner.grow(-1.0), -0.008, {"fill": sheet_color.darkened(0.03), "edge": sheet_edge, "seed": 33, "radius": 3.0, "amp": 1.8, "step": 14.0, "shadow": 0.5, "light": 0.4, "fold": fold})
	_draw_piece(inner, 0.0, {"fill": sheet_color, "edge": sheet_edge, "edge_w": 1.6, "seed": 9, "radius": 3.0, "amp": 1.5, "step": 13.0, "shadow": 0.7, "light": 0.5, "crumple": true, "fold": fold, "flap": sheet_color.darkened(0.08)})
	var fibre := PaperCraft.fibre_tex()
	var tex_pts := PaperCraft.paper_outline(inner.grow(-4.0), 9, 3.0, 0.0, 40.0, fold)
	var uvs := PackedVector2Array()
	for tp in tex_pts:
		uvs.append(tp / Vector2(fibre.get_size()))
	draw_colored_polygon(tex_pts, Color(1, 1, 1, 0.32 if grid <= 0.0 else 0.08), uvs, fibre)
	if grid > 0.0:
		var gc := Color(1, 1, 1, 0.16)
		var gx := inner.position.x + grid
		while gx < inner.end.x:
			draw_line(Vector2(gx, inner.position.y + 2), Vector2(gx, inner.end.y - 2), gc, 1.0)
			gx += grid
		var gy := inner.position.y + grid
		while gy < inner.end.y:
			draw_line(Vector2(inner.position.x + 2, gy), Vector2(inner.end.x - 2, gy), gc, 1.0)
			gy += grid
	if crease and inner.size.x > 200.0:
		var cx := inner.position.x + inner.size.x * 0.5
		var y0 := inner.position.y + 3.0
		var y1 := inner.end.y - 3.0
		var dark := Color(0.35, 0.22, 0.1, 0.10)
		var none := Color(0.35, 0.22, 0.1, 0.0)
		draw_polygon(PackedVector2Array([Vector2(cx - 16, y0), Vector2(cx, y0), Vector2(cx, y1), Vector2(cx - 16, y1)]), PackedColorArray([none, dark, dark, none]))
		draw_polygon(PackedVector2Array([Vector2(cx, y0), Vector2(cx + 14, y0), Vector2(cx + 14, y1), Vector2(cx, y1)]), PackedColorArray([Color(1, 1, 1, 0.35), none, none, Color(1, 1, 1, 0.35)]))
		draw_line(Vector2(cx, y0), Vector2(cx, y1), Color(0.35, 0.22, 0.1, 0.18), 1.0)
	match deco:
		Deco.TAPE, Deco.CLIP:
			PaperCraft.tape(self, Vector2(34, 30), -0.7)
			PaperCraft.tape(self, Vector2(size.x - 36, 30), 0.7)
			if deco == Deco.CLIP:
				PaperCraft.paperclip(self, Vector2(size.x * 0.5 - 12.0, inner.position.y - 26.0), 0.92)
		Deco.BINDER:
			PaperCraft.binder_clip(self, Vector2(size.x * 0.5, -14.0))
