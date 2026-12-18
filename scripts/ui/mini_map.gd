class_name MiniMap
extends Control
## Circuit mini map: the track outline with a dot for each car (yours is the large ringed one).

var _line := PackedVector2Array()
var _origin := Vector2.ZERO
var _scale := 1.0
var _cars: Array = []   # [Vector2 world xz, Color, is_player]
var _start := Vector2.ZERO
var _world := PackedVector2Array()   # the outline in world units, for the close view
var _world_start := Vector2.ZERO
var close := false                   # close view: zoomed in on the player's local stretch, not the whole circuit
var _focus := Vector2.ZERO
const PANEL := 180.0
const CLOSE_SCALE := 0.7             # pixels per metre in the close view (about 250 m across)


func setup(track: Track) -> void:
	var box := track.bounds()
	var pad := 10.0
	var panel := Vector2(180, 180)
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
	_world.clear()
	for i in range(0, track.pts.size(), step):
		_world.append(track.pts[i])
	if _world.size() > 1:
		_world.append(_world[0])
	_world_start = track.pts[track.index_at(0.0)]
	clip_contents = true


func _to_map(p: Vector2) -> Vector2:
	if close:
		return (p - _focus) * CLOSE_SCALE + Vector2(PANEL, PANEL) * 0.5
	return p * _scale + _origin


func set_cars(cars: Array) -> void:
	_cars = cars
	if close:
		for m: Array in cars:
			if m[2]:
				_focus = m[0]
	queue_redraw()


func _draw() -> void:
	var line := _line
	var start := _start
	if close:
		line = PackedVector2Array()
		for w in _world:
			line.append(_to_map(w))
		start = _to_map(_world_start)
	if line.size() > 1:
		draw_polyline(line, Color(0.14, 0.09, 0.05, 0.85), 8.0, true)
		draw_polyline(line, Color("#f6efe0"), 4.0, true)
		draw_circle(start, 4.0, PaperTheme.EDGE)
	for m: Array in _cars:
		var at := _to_map(m[0])
		var rad := 6.5 if m[2] else 4.0
		draw_circle(at, rad + 2.0, PaperTheme.EDGE)
		draw_circle(at, rad, m[1] if not m[2] else Color("#ffffff"))
		if m[2]:
			draw_circle(at, rad * 0.5, m[1])
