class_name TopoMap
extends Control
## A topographic map of a stage: thin elevation contours (every 5th one heavier), the road line and the start. Built
## once from the stage's own height field. Idea from sparx1981/Skills (interactive-topography).

var _lines: Array = []       # [Vector2 a, Vector2 b, bool major]
var _road: PackedVector2Array
var _bounds := Rect2()
var _player := Vector2.INF
var zoomed := true          # a window around the car, or the whole stage
var window_m := 420.0       # half-height of the zoomed window in metres


func set_player(p: Vector2) -> void:
	_player = p
	queue_redraw()


## Contours of the ground beside the road only (within `reach` metres of it), so the map reads as a route, not noise.
func setup(track: Track, interval := 0.0, reach := 120.0) -> void:
	var terr: Terrain = track.terrain
	_bounds = track.bounds().grow(reach)
	_road = PackedVector2Array()
	for i in range(0, track.pts.size(), 2):
		_road.append(track.pts[i])
	var cell := 8.0
	var cells := {}                  # Vector2i -> true: grid cells near the road
	var rc := int(ceil(reach / cell))
	for p in _road:
		var c0 := Vector2i(floori(p.x / cell), floori(p.y / cell))
		for dj in range(-rc, rc + 1):
			for di in range(-rc, rc + 1):
				if float(di * di + dj * dj) * cell * cell <= reach * reach:
					cells[Vector2i(c0.x + di, c0.y + dj)] = true
	var hs := {}                     # Vector2i corner -> height
	var lo := INF
	var hi := -INF
	for c: Vector2i in cells:
		for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var k: Vector2i = c + o
			if not hs.has(k):
				var h := terr.height(Vector2(k.x * cell, k.y * cell))
				hs[k] = h
				lo = minf(lo, h)
				hi = maxf(hi, h)
	if interval <= 0.0:
		interval = clampf((hi - lo) / 16.0, 1.5, 10.0)
	var level := ceilf(lo / interval) * interval
	var idx := 0
	var corners := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	while level <= hi:
		var major := (idx % 5) == 0
		for c: Vector2i in cells:
			var vals := []
			for o: Vector2i in corners:
				vals.append(float(hs[c + o]))
			var pts: Array = []
			for e in 4:
				var v0: float = vals[e]
				var v1: float = vals[(e + 1) % 4]
				if (v0 - level) * (v1 - level) < 0.0:
					var t := (level - v0) / (v1 - v0)
					var a2 := Vector2((c + corners[e] as Vector2i).x, (c + corners[e] as Vector2i).y)
					var b2 := Vector2((c + corners[(e + 1) % 4] as Vector2i).x, (c + corners[(e + 1) % 4] as Vector2i).y)
					pts.append(a2.lerp(b2, t) * cell)
			if pts.size() == 2:
				_lines.append([pts[0], pts[1], major])
		level += interval
		idx += 1
	queue_redraw()


func _view() -> Rect2:
	if zoomed and _player != Vector2.INF:
		var half_y := window_m
		var half_x := half_y * size.x / maxf(size.y, 1.0)
		return Rect2(_player - Vector2(half_x, half_y), Vector2(half_x, half_y) * 2.0)
	return _bounds


func _to_screen(w: Vector2) -> Vector2:
	var v := _view()
	var k := minf(size.x / v.size.x, size.y / v.size.y)
	var off := (size - v.size * k) * 0.5
	return off + (w - v.position) * k


func _draw() -> void:
	clip_contents = true
	draw_rect(Rect2(Vector2.ZERO, size), Color("#efe3c8"))
	var v := _view().grow(40.0)
	var minor := PackedVector2Array()
	var major := PackedVector2Array()
	for l: Array in _lines:
		var a: Vector2 = l[0]
		if not v.has_point(a):
			continue
		var tgt := major if bool(l[2]) else minor
		tgt.append(_to_screen(a))
		tgt.append(_to_screen(l[1]))
	if minor.size() > 1:
		draw_multiline(minor, Color("#b98b5e"), 1.0, true)
	if major.size() > 1:
		draw_multiline(major, Color("#8a5a32"), 2.0, true)
	if _road.size() > 1:
		var pts := PackedVector2Array()
		for p in _road:
			pts.append(_to_screen(p))
		draw_polyline(pts, Color("#fbf5e6"), 11.0 if zoomed else 7.0, true)
		draw_polyline(pts, Color("#c8553d"), 6.0 if zoomed else 3.5, true)
		draw_circle(pts[0], 9.0, Color("#3a2214"))
		draw_circle(pts[0], 6.0, Color("#efe3c8"))
	if _player != Vector2.INF:
		var pp := _to_screen(_player)
		draw_circle(pp, 10.0, Color("#3a2214"))
		draw_circle(pp, 7.0, Color("#e8b04a"))
