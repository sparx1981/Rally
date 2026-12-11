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
var frame := 16.0
var sheet_color := PaperCraft.SHEET
var sheet_edge := PaperCraft.SHEET_EDGE
var grid := 0.0   # blueprint grid spacing in pixels; 0 = plain paper


func _init(pad := 26.0) -> void:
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


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var board := PaperCraft.rounded(PaperCraft.KRAFT, 16, PaperCraft.KRAFT_DARK, 3, 16)
	draw_style_box(board, r)
	draw_texture_rect(PaperCraft.kraft_tex(), r.grow(-5.0), true, Color(1, 1, 1, 0.5))
	PaperCraft.zigzag(self, Rect2(r.position + Vector2(12, 5), Vector2(r.size.x - 24, 0)), Color(PaperCraft.KRAFT_DARK, 0.45))
	PaperCraft.zigzag(self, Rect2(r.position + Vector2(12, r.size.y - 12), Vector2(r.size.x - 24, 0)), Color(PaperCraft.KRAFT_DARK, 0.45))
	var inner := r.grow(-frame)
	var sheet := PaperCraft.rounded(sheet_color, 5, sheet_edge, 2, 5)
	draw_style_box(sheet, inner)
	draw_texture_rect(PaperCraft.fibre_tex(), inner.grow(-2.0), true, Color(1, 1, 1, 0.55 if grid <= 0.0 else 0.12))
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
				PaperCraft.paperclip(self, Vector2(size.x * 0.5 - 15.0, inner.position.y - 20.0), 1.2)
		Deco.BINDER:
			PaperCraft.binder_clip(self, Vector2(size.x * 0.5, -14.0))
