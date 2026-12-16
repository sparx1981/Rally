class_name Rallycross
extends RefCounted
## Twelve original rallycross circuits. Each is a closed polygon of waypoints with a fillet radius at
## every corner (a hairpin is two 90-degree corners), so the corner radii in the design brief are
## exact. The lap starts on the straight after vertex 0. Positions along the lap ("f") are fractions
## of its length, so a circuit keeps its character when its length is tuned.
##
## Fields per circuit
##   verts   [[x, y, radius], ...] metres; scaled uniformly (radii fixed) to reach `length`
##   widths  [[f, metres], ...]    road width, smoothly interpolated around the lap
##   elev    [[f, metres], ...]    road altitude (first and last equal)
##   surf    [[f0, f1, kind], ...] loose-surface sectors; everything else is tarmac
##   bank    [[f0, f1, slope], ...] cross-slope, + banks into the turn, - is adverse
##   joker   {f0, f1, side, surf, w, out, delta, pace}  alternative lane (pace = seconds the AI adds on it)
##   jumps   [{f, kind ("table"|"lip"|"gap"), h, len}]
##   splash  [{f}]  a shallow water crossing on the road
##   tunnel  [f0, f1]   bridge {f, w}   kerbs [[f0, f1]]
##   barrier [[f0, f1, kind]]  edge walls ("tyre", "jersey", "armco", "hay"); default `wall`

const SURFACES := {
	"tarmac": {"grip": 1.35, "drag": 0.0, "color": "#7b7872", "bump": 0.005, "name": "Tarmac"},
	"chalk": {"grip": 0.83, "drag": 0.135, "color": "#ece8dc", "bump": 0.025, "name": "Chalk gravel"},
	"granite": {"grip": 0.89, "drag": 0.16, "color": "#b8a29a", "bump": 0.045, "name": "Granite gravel"},
	"clay": {"grip": 1.0, "drag": 0.09, "color": "#b5573b", "bump": 0.03, "name": "Red bauxite clay"},
	"forest_dirt": {"grip": 0.93, "drag": 0.12, "color": "#7d6650", "bump": 0.075, "name": "Loose forest dirt"},
	"fine_gravel": {"grip": 0.9, "drag": 0.14, "color": "#d6c49c", "bump": 0.02, "name": "Fine gravel"},
	"sand": {"grip": 0.86, "drag": 0.15, "color": "#e2d09a", "bump": 0.02, "name": "Sand and gravel"},
	"coarse_gravel": {"grip": 0.9, "drag": 0.17, "color": "#b6a68c", "bump": 0.04, "name": "Coarse gravel"},
	"industrial": {"grip": 0.95, "drag": 0.12, "color": "#938878", "bump": 0.03, "name": "Dockyard dirt"},
	"mud": {"grip": 0.62, "drag": 0.15, "color": "#6b4f38", "bump": 0.05, "name": "Watered mud"},
	"ford": {"grip": 0.7, "drag": 0.6, "color": "#6f9db8", "bump": 0.005, "name": "Water ford"},
}

## Kit -> scenery weights, base palette (an existing location), barrier look.
const KITS := {
	"S": {"base": "meadow", "kinds": {"flag": 1}, "name": "Stadium"},
	"A": {"base": "meadow", "kinds": {"tree": 6, "bush": 3, "tuft": 4, "bale": 4, "flowers": 2, "rock": 1, "barn": 1}, "name": "Countryside"},
	"B": {"base": "pinewood", "kinds": {"pine": 8, "bush": 2, "logs": 3, "rock": 4, "tuft": 2, "cabin": 1}, "name": "Nordic"},
	"C": {"base": "canyon", "kinds": {"rock": 6, "mesa": 3, "cactus": 1, "tuft": 2, "bush": 2, "tent": 1}, "name": "Quarry"},
	"D": {"base": "harbour", "kinds": {"crates": 4, "lamp": 5, "house": 3, "rock": 1, "tuft": 1}, "name": "Urban"},
}


## The same circuit driven the other way round. The road is the same line walked backwards (RxBuilder reverses the traced
## points), so every position along the lap, written as a fraction f, becomes 1 - f and every range swaps its ends.
static func reversed(c: Dictionary) -> Dictionary:
	var r: Dictionary = c.duplicate(true)
	r["id"] = str(c["id"]) + "_rev"
	r["name"] = str(c["name"]) + " (Reverse)"
	r["reverse"] = true
	for key in ["widths", "elev"]:

		var keys: Array = []
		for k: Array in c[key]:
			keys.push_front([1.0 - float(k[0]), k[1]])
		r[key] = keys
	for key in ["surf", "bank", "barrier", "kerbs"]:
		if not c.has(key):
			continue
		var bands: Array = []
		for b: Array in c[key]:
			var nb: Array = b.duplicate()
			nb[0] = 1.0 - float(b[1])
			nb[1] = 1.0 - float(b[0])
			bands.push_front(nb)
		r[key] = bands
	for key in ["jumps", "splash"]:
		if not c.has(key):
			continue
		var items: Array = []
		for it: Dictionary in c[key]:
			var ni: Dictionary = it.duplicate()
			ni["f"] = 1.0 - float(it["f"])
			items.push_front(ni)
		r[key] = items
	if c.has("tunnels"):
		var spans: Array = []
		for span: Array in c.tunnels:
			spans.push_front([1.0 - float(span[1]), 1.0 - float(span[0])])
		r.tunnels = spans
	if c.has("truss_bridges"):
		var stations: Array = []
		for f: float in c.truss_bridges:
			stations.push_front(1.0 - f)
		r.truss_bridges = stations
	if c.has("bridge"):
		r["bridge"] = (c["bridge"] as Dictionary).duplicate()
		r["bridge"]["f"] = 1.0 - float(c["bridge"]["f"])
	if c.has("tunnel"):
		r["tunnel"] = [1.0 - float(c["tunnel"][1]), 1.0 - float(c["tunnel"][0])]
	if c.has("arch"):
		r["arch"] = 1.0 - float(c["arch"])
	if c.has("joker") and not (c["joker"] as Dictionary).is_empty():
		var jk: Dictionary = (c["joker"] as Dictionary).duplicate()
		jk["f0"] = 1.0 - float(c["joker"]["f1"])
		jk["f1"] = 1.0 - float(c["joker"]["f0"])
		if jk.has("div_in") or jk.has("div_out"):
			var din = jk.get("div_in")
			var dout = jk.get("div_out")
			if dout != null:
				jk["div_in"] = dout
			else:
				jk.erase("div_in")
			if din != null:
				jk["div_out"] = din
			else:
				jk.erase("div_out")
		r["joker"] = jk
	return r


static func circuits() -> Array:
	return [
		{"id": "chalk_valley", "name": "Chalk Valley Bowl", "kit": "A", "tchicane": 1, "racers": 6, "length": 1480.0, "weather": "dry_day",
			"desc": "A figure-eight on a chalk hillside: dive under the overpass, climb back over it.",
			"verts": [[150,150,55],[330,150,42],[150,-150,40],[-150,150,40],[-200,-200,15]],
			"widths": [[0, 16], [0.07, 16], [0.12, 13], [0.45, 12], [0.55, 14], [0.70, 12], [0.85, 14], [0.97, 16], [1, 16]],
			"elev": [[0, 28], [0.08, 14], [0.30, 9], [0.40, 6], [0.50, 8], [0.62, 12], [0.69, 13], [0.85, 22], [0.95, 27], [1, 28]],
			"surf": [[0.079, 0.30, "chalk"], [0.50, 0.72, "chalk"]],
			"bank": [],
			"joker": {"f0": 0.655, "f1": 0.815, "side": "outer", "surf": "chalk", "w": 10.0, "out": 4.0, "cap": 17.4, "delta": 5.0},
			"jumps": [], "barrier": [[0, 1, "tyre"]], "kerbs": [[0.97, 1.0]], "hay": [[0.50, 0.72]]},
		{"id": "timberline", "name": "Timberline Crest", "kit": "B", "tchicane": 1, "racers": 6, "length": 1160.0, "weather": "rain_mist",
			"desc": "A banked timber spiral climbs over the start straight, then a blind forest crest jump.",
			"verts": [[-80,0,25],[200,0,16],[200,160,30],[80,160,30],[80,60,30],[320,60,30],[320,-120,25],[-80,-120,25]],
			"widths": [[0, 16], [0.10, 16], [0.16, 12], [0.25, 18], [0.45, 18], [0.55, 12], [0.9, 12], [0.97, 16], [1, 16]],
			"elev": [[0, 0], [0.16, 2], [0.25, 14], [0.42, 22], [0.50, 24], [0.58, 20], [0.64, 10], [0.78, 4], [1, 0]],
			"surf": [[0.18, 0.64, "forest_dirt"]],
			"bank": [[0.25, 0.41, 0.14]],
			"joker": {"f0": 0.700, "f1": 0.925, "side": "inner", "surf": "forest_dirt", "w": 10.0, "out": 3.0, "cap": 17.3, "delta": 5.0},
			"jumps": [{"f": 0.60, "kind": "table", "h": 1.5, "len": 26.0}], "barrier": [[0, 1, "tyre"]], "kerbs": [[0.95, 1.0]]},
		{"id": "fjord", "name": "Fjord Switchback", "kit": "B", "racers": 5, "length": 1090.0, "weather": "dry_noon",
			"desc": "A steep launch climb, a blind summit and a plunging gravel corkscrew above the fjord.",
			"verts": [[-60,0,24],[150,0,15],[150,-50,15],[60,-50,22],[60,-90,22],[-80,-90,14],[-80,-140,14],[200,-140,28],[200,50,28],[-60,50,24]],
			"widths": [[0, 15], [0.10, 15], [0.18, 11], [0.60, 11], [0.75, 13], [0.95, 13], [1, 15]],
			"elev": [[0, 0], [0.07, 3], [0.15, 17], [0.22, 30], [0.50, 0], [0.70, 0], [0.88, 0], [0.96, 0], [1, 0]],
			"surf": [[0.20, 0.58, "granite"]],
			"bank": [[0.13, 0.19, 0.06], [0.37, 0.42, -0.03]],
			"joker": {"f0": 0.340, "f1": 0.440, "side": "outer", "surf": "granite", "w": 11.0, "out": 3.0, "chicane": false, "div_in": 1.0, "div_out": 1.0, "div_min": 3.0, "cap": 12.4, "delta": 5.0},
			"jumps": [], "barrier": [[0, 1, "tyre"]], "kerbs": []},
		{"id": "breton", "name": "Breton Dustbowl", "kit": "A", "tchicane": 1, "racers": 6, "length": 1120.0, "weather": "dry_golden",
			"desc": "Wide fine-gravel sweepers made for three-abreast powerslides.",
			"verts": [[260,0,35],[330,150,40],[160,230,40],[40,150,40],[-60,220,45],[-170,110,45],[-110,-10,40]],
			"widths": [[0, 15], [0.10, 16], [0.15, 18], [0.70, 18], [0.82, 14], [0.90, 12], [1, 15]],
			"elev": [[0, 3], [0.3, 0], [0.6, 4], [0.9, 6], [1, 3]],
			"surf": [[0.14, 0.82, "fine_gravel"]],
			"bank": [],
			"joker": {"f0": 0.376, "f1": 0.644, "side": "inner", "surf": "fine_gravel", "w": 10.0, "out": 3.0, "cap": 19.3, "delta": 5.0},
			"jumps": [{"f": 0.80, "kind": "table", "h": 1.5, "len": 24.0}], "splash": [{"f": 0.31}], "barrier": [[0, 1, "tyre"]], "kerbs": [[0.84, 0.96]]},
		{"id": "sierra", "name": "Sierra Alta Quarry", "kit": "C", "racers": 5, "length": 1510.0, "weather": "dry_noon",
			"desc": "A flat-out straight, a lip jump into a carved rock tunnel, a rutted final hairpin.",
			"verts": [[-130,0,28],[230,0,16],[230,-38,16],[60,-38,35],[60,-170,25],[-130,-170,13]],
			"widths": [[0, 15], [0.15, 15], [0.30, 12], [0.5, 13], [0.8, 11], [0.9, 13], [1, 15]],
			"elev": [[0, 10], [0.3, 10], [0.36, 12], [0.52, 26], [0.64, 34], [0.82, 14], [1, 10]],
			"surf": [[0.40, 0.82, "coarse_gravel"]],
			"bank": [],
			"joker": {"f0": 0.816, "f1": 0.970, "side": "inner", "surf": "coarse_gravel", "w": 10.0, "out": 4.0, "cap": 16.5, "delta": 5.0},
			"jumps": [{"f": 0.675, "kind": "lip", "h": 1.2, "len": 18.0}], "tunnel": [0.70, 0.79], "barrier": [[0, 1, "armco"]], "kerbs": [[0.97, 1.0]]},
		{"id": "bauxite", "name": "Bauxite Cauldron", "kit": "C", "racers": 6, "length": 1240.0, "weather": "dry_golden",
			"desc": "A sunken red quarry with a banked clay Karussell and a rim-hugging Joker shelf.",
			"verts": [[240,0,45],[300,120,28],[240,240,28],[120,260,28],[60,150,40],[-30,200,25],[-110,110,25],[-80,-20,40]],
			"widths": [[0, 15], [0.1, 17], [0.2, 19], [0.45, 19], [0.55, 13], [0.7, 12], [0.9, 14], [1, 15]],
			"elev": [[0, 30], [0.05, 29.5], [0.21, 12], [0.45, 6], [0.56, 9], [0.68, 17], [0.84, 25], [0.94, 29], [1, 30]],
			"surf": [[0.14, 0.62, "clay"]],
			"bank": [[0.28, 0.42, 0.12]],
			"joker": {"f0": 0.220, "f1": 0.415, "side": "outer", "surf": "clay", "w": 10.0, "out": 3.0, "chicane": false, "cap": 16.8, "delta": 5.0},
			"jumps": [], "barrier": [[0, 1, "tyre"]], "kerbs": [[0.97, 1.0]]},
		{"id": "funnel", "name": "Funnel Ring", "kit": "A", "racers": 5, "length": 990.0, "weather": "dry_noon",
			"desc": "A start funnel into a tight hairpin, then under and over the same low overpass.",
			"verts": [[-130,150,22],[130,150,14],[130,116,14],[-50,116,25],[-50,40,25],[125,40,16],[125,76,16],[55,76,16],[55,-40,18],[-130,-40,22]],
			"widths": [[0, 16], [0.10, 16], [0.17, 11], [0.5, 12], [0.7, 12], [0.95, 16], [1, 16]],
			"elev": [[0, 12], [0.15, 10], [0.4, 4], [0.48, 2], [0.55, 6], [0.63, 14], [0.8, 18], [1, 12]],
			"surf": [[0.20, 0.62, "sand"]],
			"bank": [[0.50, 0.58, 0.06]],
			"joker": {"f0": 0.750, "f1": 0.950, "side": "outer", "surf": "sand", "w": 10.0, "out": 3.0, "chicane": false, "cap": 16.6, "delta": 5.0},
			"jumps": [], "barrier": [[0, 0.69, "tyre"], [0.69, 0.80, "armco"], [0.80, 1, "tyre"]], "kerbs": [[0.93, 1.0]]},
		{"id": "ardennes", "name": "Ardennes Gorge", "kit": "A", "racers": 5, "length": 1110.0, "weather": "dry_golden",
			"desc": "A tabletop jump into the valley and a narrow red covered bridge.",
			"verts": [[160,0,60],[260,25,60],[330,0,60],[420,60,55],[360,200,38],[200,260,28],[60,220,20],[-60,140,35],[-90,40,35]],
			"widths": [[0, 15], [0.1, 15], [0.3, 14], [0.5, 12], [0.58, 10], [0.64, 10], [0.70, 13], [0.9, 15], [1, 15]],
			"elev": [[0, 26], [0.1, 24], [0.3, 20], [0.40, 10], [0.55, 2], [0.62, 2], [0.75, 12], [0.9, 22], [1, 26]],
			"surf": [[0.32, 0.74, "coarse_gravel"]],
			"bank": [],
			"joker": {"f0": 0.475, "f1": 0.745, "side": "outer", "surf": "ford", "w": 10.0, "out": 5.0, "cap": 18.8, "delta": 5.0},
			"jumps": [{"f": 0.36, "kind": "table", "h": 1.4, "len": 22.0}], "bridge": {"f": 0.605, "w": 10.0},
			"barrier": [[0, 1, "tyre"]], "kerbs": []},
		{"id": "baltic", "name": "Baltic Concrete", "kit": "B", "tchicane": 1, "racers": 5, "length": 1280.0, "weather": "rain_overcast",
			"desc": "Zero-runoff concrete corridors, a dipper, then a tabletop into a banked dirt bowl.",
			"verts": [[-60,60,36],[300,0,90],[400,110,60],[250,200,22],[210,150,22],[170,230,22],[40,260,36],[-60,170,45]],
			"widths": [[0, 16], [0.3, 15], [0.5, 12], [0.7, 12], [0.8, 18], [0.95, 18], [1, 16]],
			"elev": [[0, 8], [0.3, 10], [0.45, 20], [0.55, 14], [0.65, 2], [0.7, 6], [0.8, 4], [1, 8]],
			"surf": [[0.62, 1.0, "granite"]],
			"bank": [[0.80, 0.95, 0.12]],
			"joker": {"f0": 0.755, "f1": 0.965, "side": "inner", "surf": "granite", "w": 10.0, "out": 3.0, "cap": 16.0, "delta": 5.0},
			"jumps": [{"f": 0.72, "kind": "table", "h": 1.6, "len": 24.0}], "barrier": [[0, 1, "jersey"]], "kerbs": [[0.50, 0.68]]},
		{"id": "apex", "name": "Apex Ridge", "kit": "C", "tchicane": 1, "racers": 6, "length": 1050.0, "weather": "dry_noon",
			"desc": "A blind 18 percent climb, a 25 m banked Mega-Bowl and a 30 m gap jump.",
			"verts": [[-60,0,60],[250,0,90],[380,60,60],[400,200,48],[250,260,48],[130,170,26],[60,70,30]],
			"widths": [[0, 15], [0.2, 15], [0.3, 12], [0.48, 25], [0.76, 25], [0.85, 14], [1, 15]],
			"elev": [[0, 10], [0.15, 6], [0.25, 3], [0.45, 40], [0.55, 42], [0.78, 36], [0.88, 20], [1, 10]],
			"surf": [[0.55, 1.0, "coarse_gravel"]],
			"bank": [[0.48, 0.76, 0.15]],
			"joker": {"f0": 0.360, "f1": 0.520, "side": "inner", "surf": "coarse_gravel", "w": 10.0, "out": 2.0, "cap": 14.2, "delta": 5.0},
			"jumps": [{"f": 0.86, "kind": "gap", "h": 1.8, "len": 30.0}], "barrier": [[0, 1, "tyre"]], "kerbs": []},
		{"id": "harbor", "name": "Harbor Grid", "kit": "D", "tchicane": 1, "racers": 5, "length": 1360.0, "weather": "dry_noon",
			"desc": "A drag strip through a monument arch, shipping containers and a steel crossover ramp.",
			"verts": [[-60,0,22],[330,0,14],[330,-110,16],[90,-110,16],[90,-180,16],[190,-180,16],[190,-50,20],[-60,-50,22]],
			"widths": [[0, 16], [0.15, 16], [0.2, 12], [0.25, 12], [0.29, 14], [0.7, 14], [0.75, 18], [0.92, 18], [0.97, 16], [1, 16]],
			"elev": [[0, 2], [0.3, 0], [0.45, 0], [0.7, 2], [0.85, 0], [1, 2]],
			"surf": [[0.36, 0.96, "industrial"]],
			"bank": [[0.78, 0.90, 0.06]],
			"joker": {"f0": 0.762, "f1": 0.967, "side": "outer", "surf": "industrial", "w": 10.0, "out": 4.0, "chicane": false, "cap": 17.5, "delta": 5.0},
			"jumps": [], "arch": 0.2, "barrier": [[0, 1, "jersey"]], "kerbs": []},
		{"id": "granite", "name": "Granite Apex", "kit": "B", "racers": 5, "length": 1180.0, "weather": "dry_day",
			"desc": "Blasted granite cuts, a drainage-culvert hairpin and an over-under crossover.",
			"verts": [[-140,0,45],[260,0,40],[260,-70,22],[200,-120,20],[270,-170,18],[270,-250,16],[100,-250,20],[100,-310,20],[190,-310,20],[190,-190,20],[-140,-190,30]],
			"widths": [[0, 15], [0.15, 15], [0.22, 12], [0.4, 10], [0.55, 12], [0.8, 14], [0.95, 15], [1, 15]],
			"elev": [[0, 20], [0.15, 12], [0.22, 6], [0.45, 4], [0.6, 10], [0.8, 16], [1, 20]],
			"surf": [[0.20, 0.62, "granite"]],
			"bank": [],
			"joker": {"f0": 0.838, "f1": 0.962, "side": "inner", "surf": "granite", "w": 10.0, "out": 10.0, "cap": 13.2, "delta": 5.0},
			"jumps": [{"f": 0.80, "kind": "table", "h": 1.5, "len": 24.0}], "barrier": [[0, 1, "tyre"]], "kerbs": []},
		{"id": "champions_stadium", "name": "Race of Champions Stadium", "kit": "S", "stadium": true,
			"racers": 6, "laps": 3, "length": 1930.0, "weather": "dry_day",
			"desc": "A stadium duel through four tunnels. Cross the infield flyover and wind back through the underpass on the same lap.",
			"verts": [[-152,-85,16],[157,-85,24],[157,82,27],[-150,82,18],[-150,44,18],
				[-59,44,24],[-26,29,20],[10,34,14],[53,-4,14],[117,-4,15],[117,45,17],
				[60,45,15],[13,-5,15],[-39,-5,16],[-68,11,19],[-126,11,17],[-126,-25,17],
				[-79,-25,16],[-52,-39,16],[8,-39,17],[44,-22,17],[102,-22,15],[102,-54,15],
				[37,-54,15],[9,-64,18],[-51,-64,15],[-83,-53,15],[-152,-53,15]],
			"widths": [[0,13],[0.25,13],[0.42,12],[0.56,11],[0.70,11],[0.86,10.8],[1,13]],
			"elev": [[0,5],[0.06,5.5],[0.12,8],[0.18,11],[0.24,13.5],[0.30,10.5],[0.38,6.5],[0.44,3.5],[0.50,6],[0.56,9.5],[0.62,12.5],[0.66,11],[0.71,8],[0.76,5.5],[0.82,3.5],[0.88,6],[0.91,7],[0.96,6.2],[1,5]],
			"surf": [[0.428,0.558,"fine_gravel"],[0.713,0.822,"fine_gravel"]],
			"bank": [[0.137,0.176,0.10],[0.204,0.264,0.24],[0.383,0.425,0.12],[0.54,0.584,0.10],[0.823,0.86,0.09]],
			"tunnels": [[0.033,0.069],[0.281,0.32],[0.645,0.666],[0.9,0.924]],
			"truss_bridges": [0.196,0.437],
			"jumps": [{"f":0.108,"kind":"table","h":1.25,"len":28},{"f":0.36,"kind":"lip","h":1.3,"len":30},{"f":0.764,"kind":"lip","h":1.2,"len":28},{"f":0.945,"kind":"table","h":1.2,"len":28}],
			"barrier": [[0,1,"armco"]], "kerbs": [[0.146,0.167],[0.385,0.418],[0.546,0.574],[0.691,0.719],[0.83,0.855]]},
		{"id": "turbine_hall", "name": "Turbine Hall Stadium", "kit": "S", "stadium": true,
			"racers": 6, "laps": 4, "length": 1723.0, "weather": "dry_day",
			"desc": "A stadium duel beside an old turbine hall: bank round the east corners, an underpass beneath the south wing, a flyover where the loop round the tall chimney crosses itself, and a three-tier corkscrew in the north-west corner.",
			"verts": [[-59,-82.5,0],[141.6,-82.5,26],[141.6,82.5,28],[-141.6,82.5,24],[-141.6,44,20],[-47.2,44,18],[-5.9,33,14],[47.2,-8.8,14],[115.6,-8.8,16],
				[115.6,48.4,18],[61.4,48.4,16],[11.8,-8.8,14],[-35.4,-8.8,16],[-70.8,-8.8,16],[-104,-30,16],[-126,-35,0],[-150,-35,0],[-155.6,-35.7,0],
				[-160.9,-37.5,0],[-165.7,-40.4,0],[-169.8,-44.2,0],[-173,-48.7,0],[-175.2,-53.8,0],[-176.2,-59.2,0],[-176.2,-64.7,0],[-174.9,-70.1,0],
				[-172.6,-75.1,0],[-169.4,-79.4,0],[-165.3,-83,0],[-160.5,-85.6,0],[-155.4,-87.2,0],[-150,-87.7,0],[-144.7,-87.1,0],[-139.6,-85.3,0],
				[-135,-82.6,0],[-131.2,-79,0],[-128.1,-74.6,0],[-126.1,-69.8,0],[-125,-64.6,0],[-125.1,-59.4,0],[-126.3,-54.3,0],[-128.5,-49.6,0],
				[-131.6,-45.4,0],[-135.5,-42,0],[-140,-39.6,0],[-144.9,-38,0],[-150,-37.6,0],[-155.1,-38.2,0],[-159.9,-39.9,0],[-164.2,-42.5,0],[-167.9,-45.9,0],
				[-170.8,-50,0],[-172.7,-54.6,0],[-173.7,-59.5,0],[-173.6,-64.5,0],[-172.5,-69.3,0],[-170.4,-73.8,0],[-167.4,-77.7,0],[-163.7,-80.9,0],
				[-159.5,-83.3,0],[-154.8,-84.7,0],[-150,-85.1,0],[-145.2,-84.5,0],[-140.7,-82.9,0],[-136.6,-80.5,0],[-133.1,-77.2,0],[-130.4,-73.3,0],
				[-128.5,-69,0],[-127.6,-64.4,0],[-127.7,-59.7,0],[-128.8,-55.1,0],[-130.7,-50.9,0],[-133.5,-47.2,0],[-137,-44.2,0],[-141.1,-41.9,0],
				[-145.4,-40.6,0],[-150,-40.2,0],[-154.5,-40.8,0],[-158.8,-42.2,0],[-162.7,-44.6,0],[-165.9,-47.6,0],[-168.5,-51.3,0],[-170.2,-55.4,0],
				[-171.1,-59.8,0],[-171,-64.2,0],[-170,-68.5,0],[-168.1,-72.5,0],[-165.5,-75.9,0],[-162.2,-78.8,0],[-158.4,-80.9,0],[-154.3,-82.1,0],
				[-150,-82.5,0]],
			"props": [{"kind": "chimney", "p": [92, 22]}, {"kind": "hall", "p": [35, -50], "w": 150, "d": 22, "h": 13}],
			"corkscrew": {"c": [-150, -62], "R": 29},
			"widths": [[0,13],[0.11,13],[0.24,12],[0.36,11.5],[0.48,11],[0.62,11.2],[0.72,12],[0.96,12],[1,13]],
			"elev": [[0,20.6],[0.0402,15.9],[0.1132,7.5],[0.15,7.8],[0.1686,8],[0.2031,7],[0.2393,5],[0.2982,4.2],[0.3616,4],[0.4,5.5],[0.424,6.5],[0.45,9],[0.478,12],[0.51,10],[0.54,8],[0.57,6.5],[0.6,5],[0.62,3.8],[0.67,4.3],[0.7257,4.5],[0.7721,8.7],[0.8185,12.9],[0.8649,17.1],[0.9113,21.3],[0.9577,25.5],[1,20.6]],
			"surf": [[0.392,0.456,"fine_gravel"],[0.515,0.58,"fine_gravel"]],
			"bank": [[0.086,0.14,0.25],[0.176,0.23,0.14]],
			"tunnels": [[0.222,0.257]],
			"jumps": [{"f":0.0402,"kind":"table","h":2.5,"len":34},{"f":0.158,"kind":"lip","h":1.2,"len":28},{"f":0.2982,"kind":"table","h":1.2,"len":28}],
			"barrier": [[0,1,"armco"]], "kerbs": [[0.101,0.125],[0.189,0.215],[0.352,0.387],[0.525,0.539],[0.553,0.569]]},
	]


static func by_id(id: String) -> Dictionary:
	for c in circuits():
		if c.id == id:
			return c
	return {}
