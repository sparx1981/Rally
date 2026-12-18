class_name PaperButton
extends Button
## A paper button. Cream by default; `primary` makes it red with a folded corner (the main action on a screen);
## `chevrons` draws a "<" and ">" at the ends for the cycling choice controls.

var primary := false:
	set(v):
		primary = v
		_restyle()
var chevrons := false:
	set(v):
		chevrons = v
		if _deco:
			_deco.queue_redraw()
var active := false:
	set(v):
		active = v
		_restyle()

var _deco: Control
var _styled := false


class Deco extends Control:
	var btn: PaperButton

	func _draw() -> void:
		if btn == null:
			return
		var w := size.x
		var h := size.y
		if btn.chevrons:
			var c := PaperCraft.INK
			var cy := h * 0.5
			var s := minf(9.0, h * 0.2)
			draw_polyline(PackedVector2Array([Vector2(26 + s, cy - s), Vector2(26, cy), Vector2(26 + s, cy + s)]), c, 3.0, true)
			draw_polyline(PackedVector2Array([Vector2(w - 26 - s, cy - s), Vector2(w - 26, cy), Vector2(w - 26 - s, cy + s)]), c, 3.0, true)


func _init() -> void:
	focus_mode = Control.FOCUS_ALL


func _ready() -> void:
	text = text.to_upper()
	_deco = Deco.new()
	_deco.btn = self
	_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_deco)
	_restyle()


func _restyle() -> void:
	if not (primary or active) and not _styled:
		if _deco:
			_deco.queue_redraw()
		return   # plain buttons keep the theme (and any style the caller set)
	_styled = primary or active
	if primary:
		var po := {"fold": 20.0, "flap": Color("#f08a74"), "radius": 9.0, "edge_w": 2.0, "amp": 0.9, "step": 9.0, "light": 0.8}
		add_theme_stylebox_override("normal", PaperBox.make(PaperCraft.RED, PaperCraft.RED_DARK, po))
		add_theme_stylebox_override("hover", PaperBox.make(PaperCraft.RED.lightened(0.12), PaperCraft.RED_DARK, po))
		var pd := po.duplicate()
		pd["shadow"] = 0.2
		add_theme_stylebox_override("pressed", PaperBox.make(PaperCraft.RED.darkened(0.1), PaperCraft.RED_DARK, pd))
		add_theme_stylebox_override("hover_pressed", PaperBox.make(PaperCraft.RED.darkened(0.1), PaperCraft.RED_DARK, pd))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(c, Color("#fff6e8"))
	elif active:
		var ao := {"radius": 9.0, "edge_w": 3.0, "amp": 0.9, "step": 9.0, "fold": 14.0}
		add_theme_stylebox_override("normal", PaperBox.make(PaperCraft.SHEET, PaperCraft.RED, ao))
		add_theme_stylebox_override("hover", PaperBox.make(PaperCraft.SHEET, PaperCraft.RED, ao))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(c, PaperCraft.RED_DARK)
	else:
		for s in ["normal", "hover", "pressed", "hover_pressed"]:
			remove_theme_stylebox_override(s)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			remove_theme_color_override(c)
	if _deco:
		_deco.queue_redraw()
