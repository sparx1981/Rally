class_name StageBanks
extends RefCounted
## Snow and sand banks along the road edge, including the grooves cars press into the snow.

var stage: Stage
const BANK_CHUNK := 36
var _snow_bank_start := 0
var _snow_banks: Array[MeshInstance3D] = []
var _snow_compaction: Dictionary[Vector2i, float] = {}
var _dirty_snow_banks: Dictionary[int, bool] = {}
## Snow banks sit over the terrain shoulder and keep a record of tyre impacts.
var _sand_banks := false


func _init(for_stage: Stage) -> void:
	stage = for_stage


func _make_edge_banks() -> void:
	if stage.track.rx:
		return
	var snowy: bool = str(stage.def.get("loc_id", "")) in ["alpine", "lakes", "taiga"] or stage.kind() == "snow"
	_sand_banks = not snowy and stage.def.loc_id in ["canyon","gorge"]
	if not snowy and not _sand_banks:
		return
	var i := stage.track.index_at(stage.track.start_s)
	var i_end := stage.track.index_at(stage.track.finish_s)
	_snow_bank_start = i
	while i < i_end:
		var j := mini(i + BANK_CHUNK, i_end)
		var mi := MeshInstance3D.new()
		mi.mesh = _snow_bank_mesh(i, j)
		mi.material_override = stage.paper_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 260.0
		stage.add_child(mi)
		_snow_banks.append(mi)
		i = j


func _bank_clear(s: float, side: int) -> bool:
	return stage.track.barriers_at(s, side).is_empty() and stage.track.bridge_at(s, 14.0).is_empty() and not stage.track.on_stacked_span(s) and stage.track.feature_at(s, "splash", 1.5).is_empty()


func _snow_bank_mesh(first: int, last: int) -> ArrayMesh:
	var col := Color(stage.def.pal.ground).lerp(Color("#e6b479"),.35) if _sand_banks else Color("#f3f4f8")
	var crushed := col.darkened(.24) if _sand_banks else Color("#cdd8e9")
	var b := PaperKit.Builder.new(first)
	for side: int in [-1, 1]:
		var row := _bank_row(first, side)
		for i in range(first, last):
			var j := i + 1
			var next := _bank_row(j, side)
			if _bank_clear(stage.track.dist[i], side) and _bank_clear(stage.track.dist[j], side):
				var amount := maxf(_snow_compaction.get(Vector2i(i, side), 0.0), _snow_compaction.get(Vector2i(j, side), 0.0))
				for k in row.size()-1:
					var normal := (next[k]-row[k]).cross(row[k+1]-row[k]).normalized()
					if normal.y < 0:
						normal = -normal
					var tint := col.lerp(crushed,amount).darkened(.08*absf(normal.y-1.))
					b.quad(row[k],next[k],next[k+1],row[k+1],normal,PaperKit.lin(tint))
			row = next
	return b.mesh()


func _bank_row(i: int, side: int) -> PackedVector3Array:
	var s := stage.track.dist[i]
	var hw := stage.track.road_half_width(s)
	var cut: float = _snow_compaction.get(Vector2i(i, side), 0.0)
	var crest := 0.42 * (0.5 + 0.9 * absf(sin(s * 0.11 + float(stage.def.seed))))
	var reach := stage.track.shoulder_width(s, side)
	var row := PackedVector3Array()
	# Fade out before the ford so the shoulder cannot dam the water.
	var ford := stage.track.feature_at(s, "splash", 8.)
	if not ford.is_empty():
		crest *= smoothstep(5.,11.,absf(s-float(ford.s)))
	if _sand_banks:
		crest *= .64 * smoothstep(-.7,.35,sin(s*.037+side))
	for k in 9:
		var u := k / 8.
		var offset := lerpf(.06,reach,u)
		var lat := side * (hw + offset)
		var xy := stage.track.pts[i] + stage.track.nrm[i] * lat
		var base := stage.track.surface_height(xy,s,lat) + lerpf(Stage.ROAD_Y,.012,u)
		var profile := sin(PI*u)
		# Displaced loose material builds a smaller rolled lip on the far side.
		var lift := profile*profile*crest*(1.-cut*.92) + cut*crest*.32*exp(-65.*pow(absf(u-.76),2.))
		row.append(Vector3(xy.x,base+lift-.012,xy.y))
	return row


func bank_surface(s: float, lat: float) -> String:
	if _snow_banks.is_empty() or s < stage.track.start_s or s > stage.track.finish_s:
		return ""
	var side := 1 if lat > 0. else -1
	var beyond := absf(lat) - stage.track.road_half_width(s)
	if beyond < .06 or beyond > stage.track.shoulder_width(s,side) or not _bank_clear(s,side):
		return ""
	if _sand_banks and sin(s*.037+side) <= -.7:
		return ""
	return "sand" if _sand_banks else "deep snow"


func compact_snow_bank(s: float, lat: float, speed: float) -> void:
	if _snow_banks.is_empty() or speed < 0.25:
		return
	var side := 1 if lat > 0.0 else -1
	var beyond := absf(lat) - stage.track.road_half_width(s)
	if beyond < 0.02 or beyond > stage.track.shoulder_width(s,side) or not _bank_clear(s, side):
		return
	var end := stage.track.index_at(stage.track.finish_s)
	var near := stage.track.index_at(s)
	var pressure := lerpf(0.55, 1.0, smoothstep(0.8, 9.0, speed))
	for i in range(maxi(near - 2, _snow_bank_start), mini(near + 3, end + 1)):
		var key := Vector2i(i, side)
		var amount := pressure * (1.0 - smoothstep(0.55, 3.2, absf(stage.track.dist[i] - s)))
		if amount <= float(_snow_compaction.get(key, 0.0)) + 0.035:
			continue
		_snow_compaction[key] = amount
		# Both chunks share their boundary row.
		for row: int in [maxi(i - 1, _snow_bank_start), i]:
			@warning_ignore("integer_division")
			var chunk := (row - _snow_bank_start) / BANK_CHUNK
			if chunk < _snow_banks.size():
				_dirty_snow_banks[chunk] = true


func refresh_snow_banks() -> void:
	for chunk: int in _dirty_snow_banks:
		var first := _snow_bank_start + chunk * BANK_CHUNK
		var last := mini(first + BANK_CHUNK, stage.track.index_at(stage.track.finish_s))
		_snow_banks[chunk].mesh = _snow_bank_mesh(first, last)
	_dirty_snow_banks.clear()
