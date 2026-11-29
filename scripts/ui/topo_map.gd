class_name TopoMap
extends Control
## A topographic map of a stage: thin elevation contours (every 5th one heavier), the road line and the start. Built
## once from the stage's own height field. Idea from sparx1981/Skills (interactive-topography).

var _lines: Array = []       # [Vector2 a, Vector2 b, bool major]
var _road: PackedVector2Array
var _bounds := Rect2()
var _pulse := -1.0


func setup(track: Track, interval := 4.0) -> void:
	var terr: Terrain = track.terrain
	_bounds = track.bounds().grow(40.0)
	_road = PackedVector2Array(track.pts)
	var n := 120
	var cw := _bounds.size.x / float(n)
	var ch := _bounds.size.y / float(n)
	var hs: Array = []
	for j in n + 1:
		for i in n + 1:
			hs.append(terr.height(Vector2(_bounds.position.x + i * cw, _bounds.position.y + j * ch)))
	var lo := INF
	var hi := -INF
	for h in hs:
		lo = minf(lo, float(h))
		hi = maxf(hi, float(h))
	var level := ceilf(lo / interval) * interval
	var idx := 0
	while level <= hi:
		var major := (idx % 5) == 0
		for j in n:
			for i in n:
				var a: float = hs[j * (n + 1) + i]
				var b: float = hs[j * (n + 1) + i + 1]
				var c: float = hs[(j + 1) * (n + 1) + i + 1]
				var d: float = hs[(j + 1) * (n + 1) + i]
				var pts: Array = []
				var corners := [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]
				var vals := [a, b, c, d]
				for e in 4:
					var v0: float = vals[e]
					var v1: float = vals[(e + 1) % 4]
					if (v0 - level) * (v1 - level) < 0.0:
						var t := (level - v0) / (v1 - v0)
						pts.append((corners[e] as Vector2).lerp(corners[(e + 1) % 4], t))
				if pts.size() == 2:
					_lines.append([_to_world(pts[0], cw, ch), _to_world(pts[1], cw, ch), major])
		level += interval
		idx += 1
	queue_redraw()


func _to_world(g: Vector2, cw: float, ch: float) -> Vector2:
	return Vector2(_bounds.position.x + g.x * cw, _bounds.position.y + g.y * ch)


func _to_screen(w: Vector2) -> Vector2:
	var k := minf(size.x / _bounds.size.x, size.y / _bounds.size.y)
	var off := (size - _bounds.size * k) * 0.5
	return off + (w - _bounds.position) * k


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#efe3c8"))
	for l: Array in _lines:
		var major: bool = l[2]
		draw_line(_to_screen(l[0]), _to_screen(l[1]), Color("#8a5a32") if major else Color("#b98b5e"), 2.0 if major else 1.0, true)
	if _road.size() > 1:
		var pts := PackedVector2Array()
		for p in _road:
			pts.append(_to_screen(p))
		draw_polyline(pts, Color("#fbf5e6"), 9.0, true)
		draw_polyline(pts, Color("#c8553d"), 5.0, true)
		draw_circle(pts[0], 9.0, Color("#3a2214"))
		draw_circle(pts[0], 6.0, Color("#efe3c8"))
