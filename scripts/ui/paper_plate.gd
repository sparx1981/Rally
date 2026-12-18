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
	PaperCraft.draw_ops(self, PaperCraft.ops_for(r.size, {"fill": PaperCraft.KRAFT, "edge": PaperCraft.KRAFT_DARK, "edge_w": 2.0, "seed": seed_v + 11, "radius": 3.0, "amp": 3.0, "step": 18.0, "shadow": 1.4, "light": 1.0, "crumple": true}))
	var sheet_rect := r.grow(-9.0)
	draw_set_transform_matrix(Transform2D(-0.012, r.get_center()) * Transform2D(0.0, -sheet_rect.size * 0.5))
	PaperCraft.draw_ops(self, PaperCraft.ops_for(sheet_rect.size, {"fill": PaperCraft.SHEET, "edge": PaperCraft.SHEET_EDGE, "seed": seed_v, "radius": 2.0, "amp": 2.2, "step": 15.0, "shadow": 0.9, "light": 0.5, "fold": 20.0}))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if taped:
		PaperCraft.tape(self, Vector2(18, 10), -0.5)
		PaperCraft.tape(self, Vector2(size.x - 20, size.y - 8), -0.45)
