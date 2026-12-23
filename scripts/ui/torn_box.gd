class_name TornBox
extends StyleBox
## A piece of torn paper, red card or cardboard in the manner of the title picture: cut corners, a ragged pale
## edge, blotchy grain and, if it stands proud, the corrugated edge of the card it is glued to.
## Options: cut (corner size), card (corrugated edge), fold (turned-up corner), crease, kerb (red and white strip
## along the top), tilt (radians), down (pressed in), ring (only an outline), margins (Vector4).

const GRAIN := preload("res://ui/grain.png")
const FACE := {"paper": Color("#f3ead8"), "red": Color("#cf3b30"), "board": Color("#c08d59"), "dark": Color("#4a3b2c")}
const EDGE := {"paper": Color("#fffaf0"), "red": Color("#e8675a"), "board": Color("#d6a873"), "dark": Color("#6b5846")}
const FLUTE := Color("#6d4726")
const KERB := Color("#d23a30")
const DEPTH := 9.0

static var show_ring := false    # only while keys or a controller are in use
static var _shade: StyleBoxFlat
static var _cache := {}

var kind := "paper"
var o := {}


static func make(what: String, opts := {}) -> TornBox:
	var b := TornBox.new()
	b.kind = what
	b.o = opts
	var m: Vector4 = opts.get("margins", Vector4(20, 6, 20, 8))
	if opts.get("down", false):
		m += Vector4(0, 5, 0, -5)
	b.set_content_margin(SIDE_LEFT, m.x)
	b.set_content_margin(SIDE_TOP, m.y)
	b.set_content_margin(SIDE_RIGHT, m.z)
	b.set_content_margin(SIDE_BOTTOM, m.w)
	return b


static func _outline(size: Vector2, amp: float, step: float, cut: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(size.x * 7.0 + size.y * 13.0)
	cut = minf(cut, size.y * 0.3)
	var corners := [Vector2(cut, 0), Vector2(size.x - cut, 0), Vector2(size.x, cut), Vector2(size.x, size.y - cut), Vector2(size.x - cut, size.y), Vector2(cut, size.y), Vector2(0, size.y - cut), Vector2(0, cut)]
	var pts := PackedVector2Array()
	for i in corners.size():
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % corners.size()]
		var n := maxi(2, roundi(a.distance_to(b) / step))
		var side := (b - a).normalized().orthogonal()
		for k in n:
			pts.append(a.lerp(b, float(k) / n) + side * (0.0 if k == 0 else rng.randf_range(-amp, amp)))
	return pts


func _draw(ci: RID, rect: Rect2) -> void:
	var size := rect.size
	if size.x < 12.0 or size.y < 12.0 or (o.get("ring", false) and not show_ring):
		return
	var rs := RenderingServer
	var cut: float = o.get("cut", 9.0)
	var board := kind == "board"
	var key := "%d,%d,%s,%s" % [size.x, size.y, cut, board]
	if not _cache.has(key):
		if _cache.size() > 200:
			_cache.clear()
		_cache[key] = _outline(size, 1.2 if board else 1.9, 26.0 if board else 13.0, cut)
	var pts: PackedVector2Array = _cache[key]
	var loop := pts + PackedVector2Array([pts[0]])
	var tilt: float = o.get("tilt", 0.0)
	var place := Transform2D(tilt, rect.get_center()) * Transform2D(0.0, -size * 0.5)
	if o.get("down", false):
		place = place * Transform2D(0.0, Vector2(0, 5))
	rs.canvas_item_add_set_transform(ci, place)
	if o.get("ring", false):
		rs.canvas_item_add_polyline(ci, loop, PackedColorArray([Color("#2c231f")]), 4.0, true)
		rs.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)
		return
	rs.canvas_item_set_default_texture_repeat(ci, rs.CANVAS_ITEM_TEXTURE_REPEAT_ENABLED)
	if _shade == null:
		_shade = StyleBoxFlat.new()
		_shade.bg_color = Color("#8a5f38")
		_shade.set_corner_radius_all(10)
		_shade.shadow_color = Color(0.23, 0.125, 0.04, 0.34)
		_shade.shadow_size = 13
		_shade.shadow_offset = Vector2(0, 8)
	_shade.draw(ci, Rect2(Vector2(4, 4), size - Vector2(8, 8)))
	if board or o.get("card", false):
		_corrugated(ci, pts, size, minf(cut, size.y * 0.3), DEPTH - (5.0 if o.get("down", false) else 0.0))
	rs.canvas_item_add_polygon(ci, pts, PackedColorArray([FACE[kind].lightened(o.get("light", 0.0))]))
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append((p + rect.position) / 300.0)
	rs.canvas_item_add_polygon(ci, pts, PackedColorArray([Color(1, 1, 1, 0.55 if kind == "paper" else 0.8)]), uvs, GRAIN.get_rid())
	if board:
		for y in range(16, int(size.y) - 8, 11):
			rs.canvas_item_add_line(ci, Vector2(8, y), Vector2(size.x - 8, y), Color(0.55, 0.37, 0.2, 0.13), 3.0)
	if o.get("crease", false):
		for line: Array in [[0.0, Color(0.48, 0.35, 0.22, 0.22)], [2.0, Color(1, 1, 1, 0.6)]]:
			rs.canvas_item_add_line(ci, Vector2(size.x * 0.52 + line[0], 3), Vector2(size.x * 0.49 + line[0], size.y - 3), line[1], 1.5, true)
	rs.canvas_item_add_polyline(ci, loop, PackedColorArray([EDGE[kind]]), 2.5, true)
	if o.get("fold", false):
		var under: Color = o.get("under", FACE["paper"])
		var e := size + Vector2(3, 3)
		rs.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(e.x, e.y), Vector2(e.x - 26, e.y), Vector2(e.x, e.y - 26)]), PackedColorArray([under]))
		rs.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(e.x - 26, e.y), Vector2(e.x, e.y - 26), Vector2(e.x - 23, e.y - 23)]), PackedColorArray([Color("#f39a8d") if kind == "red" else Color("#d9c7a6")]))
	if o.get("kerb", false):
		kerb(ci, Rect2(9, -6, size.x - 18, 9), 24.0)
	rs.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)


## The cut edge of corrugated card showing below a piece.
static func _corrugated(ci: RID, pts: PackedVector2Array, size: Vector2, cut: float, depth: float) -> void:
	var rs := RenderingServer
	var low := PackedVector2Array()
	for p in pts:
		low.append(p + Vector2(0, depth))
	rs.canvas_item_add_polygon(ci, low, PackedColorArray([Color("#a97747")]))
	var wave := PackedVector2Array()
	var x := cut
	while x <= size.x - cut:
		wave.append(Vector2(x, size.y + (depth - 1.0 if wave.size() % 2 == 0 else 1.5)))
		x += 4.5
	if wave.size() > 1:
		rs.canvas_item_add_polyline(ci, wave, PackedColorArray([FLUTE]), 1.6, true)
	rs.canvas_item_add_polyline(ci, low + PackedVector2Array([low[0]]), PackedColorArray([FLUTE]), 1.2, true)


## A strip of red and white kerb.
static func kerb(ci: RID, r: Rect2, block := 34.0) -> void:
	var rs := RenderingServer
	rs.canvas_item_add_rect(ci, Rect2(r.position + Vector2(0, 2), r.size), Color(0, 0, 0, 0.18))
	rs.canvas_item_add_rect(ci, r, Color("#f5efe4"))
	var x := r.position.x
	var lean := r.size.y * 0.25
	while x < r.end.x:
		var a := maxf(x - lean, r.position.x)
		var end := minf(x + block, r.end.x)
		rs.canvas_item_add_polygon(ci, PackedVector2Array([Vector2(x, r.position.y), Vector2(end, r.position.y), Vector2(maxf(end - lean, a), r.end.y), Vector2(a, r.end.y)]), PackedColorArray([KERB]))
		x += block * 2.0


class Strip:
	extends Control
	var block := 34.0

	func _init(height := 13.0) -> void:
		custom_minimum_size.y = height
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		TornBox.kerb(get_canvas_item(), Rect2(Vector2.ZERO, size), block)
