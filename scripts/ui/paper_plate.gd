class_name PaperPlate
extends PanelContainer
## A torn-paper title plate stuck to a scrap of cardboard with tape. Put a Label inside (see PaperTheme.plate).

var seed_v := 1
var taped := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var e := StyleBoxEmpty.new()
	e.content_margin_left = 30
	e.content_margin_right = 30
	e.content_margin_top = 12
	e.content_margin_bottom = 14
	add_theme_stylebox_override("panel", e)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var back := PaperCraft.torn(r.grow(7.0), seed_v + 11, 3.2, 20.0)
	var shadow := PackedVector2Array()
	for p in back:
		shadow.append(p + Vector2(4, 7))
	draw_colored_polygon(shadow, PaperCraft.SHADOW)
	draw_colored_polygon(back, PaperCraft.KRAFT)
	draw_polyline(back + PackedVector2Array([back[0]]), PaperCraft.KRAFT_DARK, 2.0, true)
	var sheet := PaperCraft.torn(r.grow(-2.0), seed_v, 2.4, 16.0)
	draw_colored_polygon(sheet, PaperCraft.SHEET)
	draw_polyline(sheet + PackedVector2Array([sheet[0]]), PaperCraft.SHEET_EDGE, 1.5, true)
	if taped:
		PaperCraft.tape(self, Vector2(18, 10), -0.5)
		PaperCraft.tape(self, Vector2(size.x - 20, size.y - 8), -0.45)
