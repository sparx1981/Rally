class_name MiniMap
extends Control
## Circuit mini map: the track outline with a dot for each car (yours is the large ringed one).

var _line := PackedVector2Array()
var _origin := Vector2.ZERO
var _scale := 1.0
var _cars: Array = []   # [Vector2 world xz, Color, is_player]
var _start := Vector2.ZERO


func setup(track: Track) -> void:
	var box := track.bounds()
	var pad := 14.0
	var panel := Vector2(212, 212)
	var inner := panel - Vector2(pad, pad) * 2.0
	_scale = minf(inner.x / maxf(box.size.x, 1.0), inner.y / maxf(box.size.y, 1.0))
	_origin = Vector2(pad, pad) + (inner - box.size * _scale) * 0.5 - box.position * _scale
	_line.clear()
	var step := maxi(1, track.pts.size() / 220)
	for i in range(0, track.pts.size(), step):
		_line.append(_to_map(track.pts[i]))
	if _line.size() > 1:
		_line.append(_line[0])
	_start = _to_map(track.pts[track.index_at(0.0)])


func _to_map(p: Vector2) -> Vector2:
	return p * _scale + _origin


func set_cars(cars: Array) -> void:
	_cars = cars
	queue_redraw()


func _draw() -> void:
	draw_style_box(PaperTheme.box(Color(PaperTheme.CREAM, 0.82), PaperTheme.EDGE, 2, 10, 4), Rect2(Vector2.ZERO, size))
	if _line.size() > 1:
		draw_polyline(_line, Color(PaperTheme.EDGE, 0.9), 7.0, true)
		draw_polyline(_line, Color("#f6efe0"), 3.5, true)
		draw_circle(_start, 4.0, PaperTheme.EDGE)
	for m: Array in _cars:
		var at := _to_map(m[0])
		var rad := 6.5 if m[2] else 4.0
		draw_circle(at, rad + 2.0, PaperTheme.EDGE)
		draw_circle(at, rad, m[1] if not m[2] else Color("#ffffff"))
		if m[2]:
			draw_circle(at, rad * 0.5, m[1])
