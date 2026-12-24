class_name CarModel
extends RefCounted
## Builds small folded-paper rally cars in many era styles: a folded body box, a cabin with printed
## windows, box arches, wings, light pods, sponsor patches, a door roundel, mud flaps and octagonal
## card wheels. The dune buggy is a tube frame and the trophy truck has an open bed.

const Concepts := preload("res://scripts/car/concept_coachwork.gd")
const Liveries := preload("res://scripts/car/concept_liveries.gd")
const Coachwork := preload("res://scripts/car/coachwork.gd")
const Trim := preload("res://scripts/car/car_trim.gd")
const PaceNotes := preload("res://scripts/car/pace_notes.gd")
const Cabin := preload("res://scripts/car/cabin.gd")


## Shape table. Profiles are side views (z forward, y up) built from: L length, W width, low body
## height, nose (height at the front tip), bon (bonnet length), tail (height at the rear tip), deck
## (boot length), cab (cabin height), cab_f / cab_r (cabin base front / rear z), rake (windscreen
## lean), back (rear window lean; big = fastback), ride height, wr wheel radius. Detail flags: wing
## (none, small, boot, roof, big, huge, ducktail), arches (box flares), lamps (round, quad, rect,
## popup), scoop (bonnet scoop), louvres, pod (lamp pod), bumpers (chrome), roof2 (contrast roof).
const STYLES := {
	"classic": {"L": 3.9, "W": 1.7, "low": 0.55, "nose": 0.32, "bon": 1.2, "tail": 0.38, "deck": 0.7, "cab": 0.54, "cab_f": 0.35, "cab_r": -1.18, "rake": 0.48, "back": 0.51, "ride": 0.3, "wr": 0.36, "wing": "none", "arches": false, "lamps": "round", "bumpers": true},
	"mini": {"L": 3.1, "W": 1.6, "low": 0.58, "nose": 0.49, "bon": 0.67, "tail": 0.55, "deck": 0.14, "cab": 0.71, "cab_f": 0.66, "cab_r": -1.27, "rake": 0.14, "back": 0.10, "ride": 0.26, "wr": 0.3, "wing": "none", "arches": true, "lamps": "round", "pod": true, "bumpers": true, "roof2": true},
	"escort": {"L": 4.0, "W": 1.72, "low": 0.62, "nose": 0.52, "bon": 1.15, "tail": 0.56, "deck": 0.8, "cab": 0.62, "cab_f": 0.55, "cab_r": -1.12, "rake": 0.32, "back": 0.3, "ride": 0.32, "wr": 0.36, "wing": "none", "arches": true, "lamps": "round", "pod": true, "bumpers": true},
	"stratos": {"L": 3.7, "W": 1.9, "low": 0.47, "nose": 0.22, "bon": 1.34, "tail": 0.54, "deck": 0.76, "cab": 0.48, "cab_f": 0.72, "cab_r": -1.19, "rake": 0.6, "back": 0.38, "ride": 0.28, "wr": 0.4, "wing": "roof", "arches": true, "lamps": "popup"},
	"groupb_rwd": {"L": 4.0, "W": 2.0, "low": 0.52, "nose": 0.28, "bon": 1.3, "tail": 0.48, "deck": 0.9, "cab": 0.44, "cab_f": 0.68, "cab_r": -1.17, "rake": 0.56, "back": 0.38, "ride": 0.3, "wr": 0.4, "wing": "big", "arches": true, "lamps": "rect", "louvres": true},
	"quattro": {"L": 4.15, "W": 1.98, "low": 0.62, "nose": 0.5, "bon": 1.2, "tail": 0.58, "deck": 0.6, "cab": 0.6, "cab_f": 0.55, "cab_r": -1.32, "rake": 0.34, "back": 0.25, "ride": 0.33, "wr": 0.41, "wing": "huge", "arches": true, "lamps": "rect", "pod": true},
	"t16": {"L": 3.7, "W": 1.95, "low": 0.62, "nose": 0.48, "bon": 0.95, "tail": 0.56, "deck": 0.2, "cab": 0.62, "cab_f": 0.68, "cab_r": -1.47, "rake": 0.45, "back": 0.2, "ride": 0.33, "wr": 0.41, "wing": "roof", "arches": true, "lamps": "rect", "pod": true, "louvres": true},
	"groups": {"L": 4.0, "W": 2.0, "low": 0.46, "nose": 0.22, "bon": 1.3, "tail": 0.5, "deck": 0.9, "cab": 0.46, "cab_f": 0.76, "cab_r": -1.22, "rake": 0.66, "back": 0.61, "ride": 0.28, "wr": 0.4, "wing": "big", "arches": true, "lamps": "rect", "louvres": true},
	"gt4": {"L": 4.2, "W": 1.9, "low": 0.56, "nose": 0.36, "bon": 1.25, "tail": 0.5, "deck": 0.35, "cab": 0.48, "cab_f": 0.61, "cab_r": -1.55, "rake": 0.57, "back": 0.8, "ride": 0.31, "wr": 0.4, "wing": "boot", "arches": false, "lamps": "quad", "pod": true},
	"integrale": {"L": 3.9, "W": 1.95, "low": 0.62, "nose": 0.5, "bon": 1.0, "tail": 0.56, "deck": 0.15, "cab": 0.66, "cab_f": 0.65, "cab_r": -1.65, "rake": 0.32, "back": 0.12, "ride": 0.34, "wr": 0.41, "wing": "roof", "arches": true, "lamps": "quad", "pod": true, "louvres": true},
	"impreza": {"L": 4.35, "W": 1.9, "low": 0.62, "nose": 0.48, "bon": 1.2, "tail": 0.48, "deck": 0.92, "cab": 0.61, "cab_f": 0.64, "cab_r": -1.25, "rake": 0.45, "back": 0.52, "ride": 0.34, "wr": 0.41, "wing": "boot_high", "arches": true, "lamps": "rect", "scoop": true, "pod": true},
	"evo": {"L": 4.35, "W": 1.9, "low": 0.62, "nose": 0.46, "bon": 1.15, "tail": 0.67, "deck": 0.48, "cab": 0.66, "cab_f": 0.5, "cab_r": -1.4, "rake": 0.45, "back": 0.26, "ride": 0.33, "wr": 0.41, "wing": "big", "arches": true, "lamps": "rect", "scoop": true},
	"wrc": {"L": 4.15, "W": 1.98, "low": 0.61, "nose": 0.44, "bon": 1.07, "tail": 0.56, "deck": 0.29, "cab": 0.56, "cab_f": 0.67, "cab_r": -1.70, "rake": 0.65, "back": 0.72, "ride": 0.33, "wr": 0.41, "wing": "roof_big", "arches": true, "lamps": "rect", "scoop": true},
	"rally2": {"L": 3.88, "W": 1.9, "low": 0.6, "nose": 0.44, "bon": 1.0, "tail": 0.56, "deck": 0.15, "cab": 0.69, "cab_f": 0.69, "cab_r": -1.58, "rake": 0.55, "back": 0.11, "ride": 0.32, "wr": 0.4, "wing": "roof", "arches": true, "lamps": "rect"},
	"rally1": {"L": 4.24, "W": 2.0, "low": 0.6, "nose": 0.4, "bon": 1.05, "tail": 0.6, "deck": 0.15, "cab": 0.50, "cab_f": 0.76, "cab_r": -1.64, "rake": 0.68, "back": 0.25, "ride": 0.32, "wr": 0.42, "wing": "twin_roof", "arches": true, "lamps": "rect", "louvres": true},
	"estate": {"L": 4.4, "W": 1.85, "low": 0.62, "nose": 0.48, "bon": 1.05, "tail": 0.58, "deck": 0.12, "cab": 0.68, "cab_f": 0.5, "cab_r": -2.02, "rake": 0.45, "back": 0.06, "ride": 0.32, "wr": 0.38, "wing": "none", "arches": false, "lamps": "rect", "pod": true},
	"suv": {"L": 4.1, "W": 2.0, "low": 0.78, "nose": 0.7, "bon": 0.95, "tail": 0.76, "deck": 0.1, "cab": 0.81, "cab_f": 0.6, "cab_r": -1.91, "rake": 0.3, "back": 0.04, "ride": 0.46, "wr": 0.46, "wing": "none", "arches": true, "lamps": "round", "pod": true, "bumpers": true},
	"truck": {"L": 4.6, "W": 2.15, "low": 0.72, "nose": 0.62, "bon": 1.05, "tail": 0.7, "deck": 1.9, "cab": 0.76, "cab_f": 1.21, "cab_r": -0.35, "rake": 0.4, "back": 0.04, "ride": 0.6, "wr": 0.55, "wing": "none", "arches": true, "lamps": "rect", "pod": true, "bumpers": true},
	# Added from the reference audit (see docs/car-audit.md): silhouettes the first nineteen did not cover.
	"beetle": {"L": 3.75, "W": 1.66, "low": 0.6, "nose": 0.46, "bon": 0.72, "tail": 0.5, "deck": 0.62, "cab": 0.62, "cab_f": 0.2, "cab_r": -0.85, "rake": 0.55, "back": 0.78, "ride": 0.3, "wr": 0.34, "wing": "ducktail", "arches": true, "lamps": "round", "bumpers": true},
	"e36": {"L": 4.2, "W": 1.8, "low": 0.6, "nose": 0.5, "bon": 1.15, "tail": 0.6, "deck": 0.75, "cab": 0.52, "cab_f": 0.5, "cab_r": -1.0, "rake": 0.5, "back": 0.45, "ride": 0.32, "wr": 0.37, "wing": "boot", "arches": false, "lamps": "quad", "bumpers": false},
	"capri": {"L": 4.3, "W": 1.82, "low": 0.55, "nose": 0.4, "bon": 1.55, "tail": 0.5, "deck": 0.55, "cab": 0.46, "cab_f": 0.3, "cab_r": -1.0, "rake": 0.58, "back": 0.7, "ride": 0.3, "wr": 0.38, "wing": "ducktail", "arches": true, "lamps": "rect"},
	"cossie": {"L": 4.4, "W": 1.8, "low": 0.6, "nose": 0.42, "bon": 1.1, "tail": 0.6, "deck": 0.55, "cab": 0.55, "cab_f": 0.55, "cab_r": -1.35, "rake": 0.48, "back": 0.5, "ride": 0.33, "wr": 0.38, "wing": "big", "arches": true, "lamps": "rect", "pod": true},
	"pikes": {"L": 4.5, "W": 2.1, "low": 0.5, "nose": 0.28, "bon": 1.45, "tail": 0.55, "deck": 0.6, "cab": 0.44, "cab_f": 0.45, "cab_r": -1.2, "rake": 0.6, "back": 0.5, "ride": 0.26, "wr": 0.4, "wing": "huge", "arches": true, "lamps": "quad", "scoop": true, "louvres": true},
	"berlinette": {"L": 3.8, "W": 1.7, "low": 0.55, "nose": 0.38, "bon": 0.85, "tail": 0.45, "deck": 0.9, "cab": 0.45, "cab_f": 0.35, "cab_r": -1.0, "rake": 0.6, "back": 0.82, "ride": 0.3, "wr": 0.36, "wing": "none", "arches": true, "lamps": "round", "pod": true},
	"gtv6": {"L": 4.2, "W": 1.76, "low": 0.55, "nose": 0.42, "bon": 1.1, "tail": 0.56, "deck": 0.3, "cab": 0.5, "cab_f": 0.45, "cab_r": -1.3, "rake": 0.5, "back": 0.62, "ride": 0.31, "wr": 0.37, "wing": "small", "arches": true, "lamps": "rect", "pod": true},
	"m1": {"L": 4.35, "W": 1.95, "low": 0.45, "nose": 0.2, "bon": 1.5, "tail": 0.5, "deck": 0.7, "cab": 0.42, "cab_f": 0.4, "cab_r": -1.1, "rake": 0.75, "back": 0.4, "ride": 0.27, "wr": 0.4, "wing": "ducktail", "arches": true, "lamps": "popup", "louvres": true},
	"r5": {"L": 3.6, "W": 1.9, "low": 0.62, "nose": 0.5, "bon": 0.75, "tail": 0.6, "deck": 0.12, "cab": 0.62, "cab_f": 0.45, "cab_r": -1.2, "rake": 0.4, "back": 0.1, "ride": 0.33, "wr": 0.4, "wing": "roof", "arches": true, "lamps": "rect", "pod": true, "louvres": true},
	"sixr4": {"L": 3.4, "W": 1.9, "low": 0.64, "nose": 0.5, "bon": 0.65, "tail": 0.62, "deck": 0.1, "cab": 0.64, "cab_f": 0.4, "cab_r": -1.1, "rake": 0.3, "back": 0.08, "ride": 0.33, "wr": 0.4, "wing": "big", "arches": true, "lamps": "round", "pod": true, "louvres": true},
	"celica": {"L": 4.3, "W": 1.85, "low": 0.55, "nose": 0.4, "bon": 1.2, "tail": 0.55, "deck": 0.35, "cab": 0.5, "cab_f": 0.5, "cab_r": -1.3, "rake": 0.6, "back": 0.6, "ride": 0.32, "wr": 0.39, "wing": "big", "arches": true, "lamps": "rect", "scoop": true},
	"patrol": {"L": 4.5, "W": 1.95, "low": 0.8, "nose": 0.72, "bon": 0.9, "tail": 0.78, "deck": 0.1, "cab": 0.7, "cab_f": 0.55, "cab_r": -2.1, "rake": 0.25, "back": 0.03, "ride": 0.48, "wr": 0.47, "wing": "none", "arches": true, "lamps": "round", "pod": true, "bumpers": true},
	"buggy": {"L": 3.4, "W": 1.8, "low": 0.25, "nose": 0.2, "bon": 0.5, "tail": 0.25, "deck": 0.3, "cab": 0.9, "cab_f": 0.6, "cab_r": -0.9, "rake": 0.3, "back": 0.1, "ride": 0.45, "wr": 0.48, "wing": "none", "arches": false, "lamps": "round", "pod": true},
}

## Styles that get Coachwork.rear_pack (a rear bumper, under-tray and badge) for the chase camera. The cars with a chrome bumper already
## (classic, mini, escort, suv, truck, beetle, patrol) and the buggy keep their own.
const REAR_VARIANT := {
	"e36": "touring", "gt4": "touring", "impreza": "touring", "evo": "touring", "integrale": "touring", "rally2": "touring", "wrc": "touring",
	"rally1": "touring", "estate": "touring", "celica": "touring", "capri": "touring", "cossie": "touring", "gtv6": "touring",
	"berlinette": "touring", "r5": "touring", "sixr4": "touring",
	"stratos": "wide", "groupb_rwd": "wide", "quattro": "wide", "t16": "wide", "groups": "wide", "pikes": "wide", "m1": "wide",
}

# Instrument pack position (metres from the driver), auxiliary dial count, face colour and trim.
const DASHBOARDS := {
	"classic": [-0.10, 2, "#ede1be", "#744f34"], "mini": [-0.31, 1, "#f0ead4", "#526454"],
	"escort": [-0.055, 3, "#e6dbc0", "#51504a"], "stratos": [-0.08, 2, "#e4c879", "#383d40"],
	"groupb_rwd": [-0.02, 3, "#eebc69", "#494039"], "quattro": [-0.12, 3, "#d8cfaf", "#674c40"],
	"t16": [0.01, 2, "#dedad1", "#494a58"], "groups": [-0.03, 1, "#acc9ae", "#353d48"],
	"gt4": [-0.04, 2, "#d3e1d9", "#4d5359"], "integrale": [-0.11, 3, "#ecbc8a", "#4e4945"],
	"impreza": [0.02, 2, "#ebe8d6", "#39495c"], "evo": [-0.07, 3, "#d6dae2", "#554649"],
	"wrc": [-0.10, 1, "#c4dfcb", "#414a50"], "rally2": [-0.04, 1, "#d1deae", "#383c42"],
	"rally1": [0.0, 0, "#b9dddf", "#323d43"], "estate": [-0.14, 2, "#e2d6ac", "#695442"],
	"suv": [-0.08, 3, "#d6d8c2", "#536055"], "truck": [-0.15, 3, "#eee0c2", "#505661"],
	"buggy": [0.0, 0, "#f2d088", "#594b3e"],
	"beetle": [-0.2, 1, "#e8dfc6", "#3f5a52"], "e36": [-0.05, 2, "#d9dde0", "#2f3438"],
	"capri": [-0.06, 2, "#e4d8b8", "#4a4036"], "cossie": [-0.04, 2, "#d9dee4", "#34393f"],
	"pikes": [-0.02, 2, "#e8c9c0", "#3a2f30"], "berlinette": [-0.1, 2, "#e0dcc4", "#2c4568"],
	"gtv6": [-0.05, 2, "#d9dcd2", "#3b4048"], "m1": [-0.05, 2, "#e8cf80", "#38342c"],
	"r5": [-0.04, 3, "#e6d9c0", "#3a2d2d"], "sixr4": [-0.05, 3, "#e6dcc4", "#3a3030"],
	"celica": [-0.03, 2, "#d8e2dc", "#3c4a40"], "patrol": [-0.12, 3, "#d8d6c0", "#4a4a44"]

}


# Speedometer offset, tachometer offset, vertical stagger and shoulder cut of the binnacle.
# Measured relative to each car's instrument mounting point; negative X is towards the co-driver.
const PACK_LAYOUT := {
	"classic": Vector4(-.125,.095,.012,.085), "mini": Vector4(-.032,.205,-.008,.110),
	"escort": Vector4(.105,-.11,.004,.045), "stratos": Vector4(-.115,.092,-.018,.115),
	"groupb_rwd": Vector4(.115,-.085,-.015,.065), "quattro": Vector4(.125,-.09,.006,.032),
	"t16": Vector4(-.098,.107,-.014,.075), "groups": Vector4(.13,-.055,-.018,.11),
	"gt4": Vector4(-.10,.105,-.025,.095), "integrale": Vector4(.12,-.092,.012,.04),
	"impreza": Vector4(.115,-.085,-.025,.078), "evo": Vector4(-.115,.09,.012,.048),
	"wrc": Vector4(.10,-.11,-.012,.055), "rally2": Vector4(-.11,.097,-.01,.06),
	"rally1": Vector4(.112,-.10,.007,.034), "estate": Vector4(-.108,.106,.004,.05),
	"suv": Vector4(.115,-.106,.012,.028), "truck": Vector4(-.106,.106,-.012,.022),
	"buggy": Vector4(0,0,0,.04), "beetle": Vector4(-.075,.135,-.016,.12),
	"e36": Vector4(.122,-.09,-.013,.067), "capri": Vector4(-.104,.118,.01,.08),
	"cossie": Vector4(.095,-.115,.006,.05), "pikes": Vector4(-.125,.082,-.018,.038),
	"berlinette": Vector4(.125,-.082,-.025,.104), "gtv6": Vector4(-.132,.092,.008,.07),
	"m1": Vector4(.115,-.086,-.009,.089), "r5": Vector4(.102,-.105,.014,.036),
	"sixr4": Vector4(-.121,.099,-.012,.043), "celica": Vector4(.09,-.125,-.018,.082),
	"patrol": Vector4(-.124,.096,.012,.027)
}

## Front grille shape per style (default "slats"), plus roof racks and bull bars on utility bodies.
const GRILLES := {
	"classic": "oval", "capri": "oval", "cossie": "oval", "escort": "slim", "groupb_rwd": "slim",
	"quattro": "shield", "integrale": "shield", "t16": "shield", "celica": "shield", "groups": "shield",
	"e36": "kidney", "m1": "kidney", "gtv6": "kidney", "berlinette": "slim", "pikes": "oval",
	"gt4": "mesh", "impreza": "mesh", "evo": "mesh", "wrc": "mesh", "rally2": "mesh", "rally1": "mesh", "r5": "mesh", "sixr4": "mesh",
	"suv": "bars", "patrol": "bars", "truck": "bars", "estate": "slats", "beetle": "none", "stratos": "none",
}
const RACKS := {"patrol": "full", "suv": "full", "estate": "rails", "beetle": "light"}
const BULLS := {"patrol": "hoop", "suv": "hoop", "truck": "hoop"}

## The driver's eye, fore-aft: just behind the windscreen base, but never behind the cabin's own rear end. Short, raked
## cabins (scarab, gazelle, verbena, mirage) used to put the eye outside the car, looking at the back of the seat.
const SEAT_BACK_CLEARANCE := 0.5


static func _seat_z(P: Dictionary) -> float:
	return maxf(float(P["cab_f"]) - float(P["rake"]) - 0.45, float(P["cab_r"]) + SEAT_BACK_CLEARANCE)


## Optimised, Blender-processed cars (tools/blender/optimize_cars.py).
## Palette-ready assets share their geometry and baked texture coordinates across all liveries and race numbers.
const GLB_DIR := "res://assets/cars/"
static var use_glb := true
## Beyond this many metres the baked cars swap to their decimated Shell_LOD1 / Wheel_LOD1_n meshes.
const LOD_DISTANCE := 40.0
static var lod_enabled := true   # build distance meshes for generator cars too (tools/lab can switch it off to compare)
const MATERIAL_CLASS := {"Paint": 0.1, "Trim": 0.2, "Metal": 0.3, "Lamp": 0.4, "Rubber": 0.5}


static func _baked_matches(car: Dictionary, number: int, meta: Dictionary) -> bool:
	return number == int(meta["number"]) and String(car.get("paint", "sweep")) == String(meta["paint"]) \
		and Color(car["body"]).to_html(false) == meta["body"] and Color(car["accent"]).to_html(false) == meta["accent"] \
		and Color(car["stripe"]).to_html(false) == meta["stripe"] and bool(car.get("gold_wheels", false)) == bool(meta["gold_wheels"])


## A simplified copy of a coachwork mesh for distance rendering, for ANY livery. Mesh simplifiers collapse the paper cards' edges and smear the
## paint between stripes, so this drops detail instead: triangles smaller than LOD_MIN_AREA (card edge strips, ribs, bolts, wipers, glyph
## strokes) go, everything else stays exactly as it was, so the paint, stripes, silhouette and wheel arches are untouched. Lit lamp
## lenses (vertex alpha 0) always stay. Null if the mesh is empty or nothing would be removed.
const LOD_MIN_AREA := 0.003
const LOD_WHEEL_MIN_AREA := 0.0006   # wheels are all small facets: a far lower bar, or the spokes and tread vanish

static func _lod_mesh(source: ArrayMesh, min_area := LOD_MIN_AREA) -> ArrayMesh:
	if source == null or source.get_surface_count() == 0:
		return null
	if source.surface_get_array_len(0) < 600:
		return null
	# Keep the paint atlas and material classification on surviving triangles.
	var lite := Pieces.area_lod(source, min_area)
	return null if lite == source else lite as ArrayMesh


static func _match_bounds(full: MeshInstance3D, lite: MeshInstance3D) -> void:
	full.custom_aabb = full.mesh.get_aabb().merge(lite.mesh.get_aabb())
	lite.custom_aabb = full.custom_aabb


static func _lod_node(source: ArrayMesh, mat: Material) -> MeshInstance3D:
	var lm := _lod_mesh(source)
	return null if lm == null else _far_node(lm, mat)


static func _far_node(mesh: ArrayMesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.visibility_range_begin = LOD_DISTANCE
	return n


## Rolled wheel openings follow the axle and tyre radius of each bodyshell.
static func _arch_finish(shell: PaperKit.Builder, car: Dictionary, style: String) -> void:
	if Concepts.handles(style):
		return
	var p := shape(style)
	var paint := Color(car.body)
	var radius: float = p.wr + 0.075
	for side: float in [-1.0, 1.0]:
		if style == "buggy":
			continue
		var flare := 0.054 if p.arches else 0.021
		for end: float in [-1.0, 1.0]:
			var axle: float = end * (p.L * 0.5 - 0.8)
			var previous := PackedVector3Array()
			for j in 25:
				var angle := PI * j / 24.0
				var radial := Vector3(0, sin(angle), cos(angle))
				var origin := Vector3(side * p.W * 0.5, p.wr, axle)
				var lip := origin + radial * radius
				lip.y = maxf(lip.y, p.ride + 0.05)
				var outward := Vector3.RIGHT * side
				var row := PackedVector3Array([lip + radial * 0.047,
					lip + radial * 0.029 + outward * flare,
					lip + outward * (flare + 0.005), lip - outward * 0.025])
				if j > 0:
					for band in 3:
						var normal := (row[band] - previous[band]).cross(row[band + 1] - row[band]).normalized()
						if normal.dot(outward if band < 2 else -radial) < 0:
							normal = -normal
						shell.quad(previous[band], row[band], row[band + 1], previous[band + 1],
							normal, PaperKit.lin(paint if band < 2 else Color("#393638")))
				previous = row


## Body-mounted service hardware and sill folds follow the dimensions of each homologation shape.
static func _panel_hardware(b: PaperKit.Builder, car: Dictionary, meta: Dictionary) -> void:
	if Concepts.handles(str(car.get("style", ""))):
		return
	var style := str(meta.style)
	var p := shape(style)
	var steel := Color("#a6a8a3")
	var graphite := Color("#35383a")
	var base: float = p.ride
	var top: float = base + p.low
	var half: float = p.W * 0.5
	for sign_x: float in [-1.0, 1.0]:
		if style == "buggy":
			for port in 3:
				var outlet := Vector3(sign_x * 0.395, base + 0.44, -0.97 - port * 0.15)
				var bend := outlet + Vector3(sign_x * 0.12, -0.09, -0.04)
				Coachwork.rod(b, outlet, bend, 0.032, steel)
				Coachwork.rod(b, bend, Vector3(sign_x * 0.46, base + 0.27, -1.48), 0.032, steel.darkened(0.18))
			continue
		var span: float = p.L * 0.5 - 0.8 - p.wr - 0.08
		var last := PackedVector3Array()
		for z: float in [-span, -span * 0.77, span * 0.76, span]:
			var tuck := 0.018 if absf(z) >= span * 0.99 else 0.052
			var row := PackedVector3Array([Vector3(sign_x * half, base + 0.14, z),
				Vector3(sign_x * (half + tuck), base + 0.078, z),
				Vector3(sign_x * (half + tuck * 0.8), base + 0.041, z),
				Vector3(sign_x * (half - 0.022), base + 0.035, z)])
			if not last.is_empty():
				for k in 3:
					Coachwork.panel(b, last[k], row[k], row[k+1], last[k+1], Vector3(sign_x, 0, 0),
						Color(car.body).darkened(0.12) if k == 0 else graphite)
			last = row
		# Recessed bonnet latch and its folding steel handle on the sloping bonnet panel.
		var z_front: float = p.L * 0.5 - 0.25
		var run: float = p.bon - 0.25
		var z := z_front - run * 0.24
		var point := Vector3(sign_x * half * 0.52, top - 0.04 * 0.76 + 0.004, z)
		var mount := Transform3D(Basis(Vector3.RIGHT, atan2(0.04, run)), point)
		var face := mount * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		b.card(PaperKit.rrect(0.056, 0.098, 0.016, 0, -0.049), face, graphite, {"thick": 0.005, "edge": 0.003})
		Coachwork.rod(b, mount * Vector3(0, 0.009, -0.032), mount * Vector3(0, 0.014, 0.024), 0.007, steel)
		# Rear lens optics sit behind the cover lip. Alternating ribs catch overhead light.
		for lens: Array in meta.rear_lenses:
			if signf(float(lens[0])) != sign_x:
				continue
			for rib in 5:
				var x := float(lens[0]) + (rib - 2) * float(lens[2]) * 0.14
				b.box(Vector3(-x, lens[1], -p.L * 0.5 - 0.034), Vector3(0.005, float(lens[3]) * 0.52, 0.006),
					Transform3D.IDENTITY, Color("#a74437"))


static func _rear_finish(tail: PaperKit.Builder, bumper: PaperKit.Builder, car: Dictionary, meta: Dictionary) -> void:
	if Concepts.handles(str(car.get("style", ""))):
		return
	var style := String(meta["style"])
	if style == "buggy":
		return
	var p := shape(style)
	var width: float = p.W
	var ride: float = p.ride
	var rear: float = -p.L * 0.5
	var face := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, rear - 0.012))
	var rubber := Color("#282427")
	var trim := Color("#4d4848")
	for lens: Array in meta["rear_lenses"]:
		var w := float(lens[2])
		var h := float(lens[3])
		var housing := face.translated_local(Vector3(lens[0], lens[1], 0))
		var bezel := PaperKit.rrect(w + 0.038, h + 0.028, minf(w, h) * 0.22, 0, -(h + 0.028) * 0.5)
		# A stepped gasket behind the existing lens leaves the brake and reversing inserts unobstructed.
		tail.card(bezel, housing.translated_local(Vector3(0, 0, -0.01)), rubber,
			{"thick": 0.025, "edge": 0.006, "lip": 0.0})
		tail.box(Vector3(0, -h * 0.45, 0.014), Vector3(w * 0.77, 0.014, 0.02), housing, Color("#7e3027"))
		tail.box(Vector3(0, h * 0.43, 0.017), Vector3(w * 0.67, 0.008, 0.012), housing, Color("#ef8b77"))
	var boot_y: float = ride + p.tail - 0.025
	var boot_w := width * (0.88 if style in ["wrc", "impreza"] else 0.59)
	tail.box(Vector3(0, boot_y, 0.000), Vector3(boot_w, 0.013, 0.012), face, Color("#423b38"))
	tail.box(Vector3(0, boot_y + 0.009, 0.000), Vector3(boot_w * 0.985, 0.006, 0.011), face, Color(car["body"]).lightened(0.12))
	for side: float in [-1.0, 1.0]:
		var corner := Vector3(side * (boot_w * 0.5 - 0.004), boot_y, -0.003)
		Coachwork.rod(tail, face * corner, face * (corner + Vector3(side * 0.027, -0.057, 0)), 0.006, rubber)
	if REAR_VARIANT.has(style):
		var wide: bool = REAR_VARIANT[style] == "wide"
		var depth := 0.085 if wide else 0.12
		var base := Vector3(0, ride + (0.052 if wide else 0.042), rear - depth)
		bumper.box(base, Vector3(width * 0.90, 0.029, 0.035), Transform3D.IDENTITY, rubber, trim)
		for side: float in [-1.0, 1.0]:
			var return_at := base + Vector3(side * width * 0.405, -0.009, 0.022)
			bumper.box(return_at, Vector3(width * 0.086, 0.042, depth * 0.76), Transform3D.IDENTITY, trim)
	elif p.get("bumpers", false) and style != "classic":
		bumper.box(Vector3(0, ride + 0.073, rear - 0.133), Vector3(width * 0.85, 0.021, 0.015),
			Transform3D.IDENTITY, rubber)


## The Blender wheels carry the brake caliper as a red box baked into the wheel mesh. Pull its triangles out so it can stay still while the
## wheel turns. Returns [the wheel without the caliper, the caliper alone (null when there is none)].
static func _split_caliper(source: Mesh) -> Array:
	var wheel := ArrayMesh.new()
	var cal := ArrayMesh.new()
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s)
		var mat := source.surface_get_material(s)
		var pc = a[Mesh.ARRAY_COLOR]
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pv.size()))
		var keep := PackedInt32Array()
		var take := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var red := pc != null
			if red:
				for j in 3:
					var c: Color = pc[idx[t + j]]
					if not (c.r >= 0.5 and c.g <= 0.3 and c.b <= 0.2 and c.r - c.g >= 0.35):
						red = false
			var dst := take if red else keep
			dst.append(idx[t]); dst.append(idx[t + 1]); dst.append(idx[t + 2])
		var ak := a.duplicate()
		ak[Mesh.ARRAY_INDEX] = keep
		wheel.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ak)
		wheel.surface_set_material(wheel.get_surface_count() - 1, mat)
		if take.size() > 0 and take.size() <= 36:   # one small box, not a whole painted part
			var at := a.duplicate()
			at[Mesh.ARRAY_INDEX] = take
			cal.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, at)
			cal.surface_set_material(cal.get_surface_count() - 1, mat)
		elif take.size() > 0:
			return [source, null]
	if cal.get_surface_count() == 0:
		return [source, null]
	return [wheel, cal]


## The game edits body meshes in place (dents, torn parts), so it needs ONE surface of plain, unindexed triangles
## with the vertex/normal/colour layout the generator produces. This flattens a glb mesh to exactly that.
## detail_cell >= 0 keeps the glb's TEXCOORD_0 and tags the vertices (UV2.x = 2 + cell) so paper.gdshader looks up that cell of the
## shared detail atlas (assets/cars/detail_atlas.png: wear, mud, dust and scratch masks baked in SubCraft, tools/subcraft).
## A concept car's `design` is cut into its paint. `least` leaves out smaller triangles, as _lod_mesh does; that has to happen before the
## paint is cut, or the slivers along every edge would go missing.
static func _flat_mesh(source: Mesh, coachwork: bool, detail_cell := -1, palette := PackedColorArray(),
		extras: Array[ArrayMesh] = [], design: Array[Liveries.Cut] = [], body := Color.WHITE, least := 0.0) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var klass := PackedFloat32Array()
	var shade := PackedFloat32Array()
	var has_uv := detail_cell >= 0
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s)
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var pc: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var order := idx if not idx.is_empty() else PackedInt32Array(range(pv.size()))
		if least > 0.0:
			order = _large_only(pv, pc, order, least)
		var pu: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var roles: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2] if a[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
		if pu.size() != pv.size():
			has_uv = false
		# The glb's named PBR material becomes a class number in UV2.y; paper.gdshader turns it into the look (gloss, metal, matte).
		var source_mat := source.surface_get_material(s)
		var k: float = MATERIAL_CLASS.get(source_mat.resource_name if source_mat != null else "", 0.0)
		for i in order:
			var tint := pc[i] if not pc.is_empty() else Color.WHITE
			var role := roundi(roles[i].x) if i < roles.size() else 0
			if role > 0 and role <= palette.size():
				var delta := palette[role - 1] * clampf(roles[i].y, 0.0, 1.0)
				tint = Color(clampf(tint.r + delta.r, 0.0, 1.0), clampf(tint.g + delta.g, 0.0, 1.0),
					clampf(tint.b + delta.b, 0.0, 1.0), tint.a)
			klass.append(0.1 if role > 0 and role <= palette.size() else k)
			if not design.is_empty():
				shade.append(clampf(roles[i].y, 0.0, 1.0) if role == 1 else -1.0)
			v.append(pv[i])
			n.append(pn[i])
			c.append(tint)
			if has_uv:
				uv.append(pu[i])
	if not design.is_empty():
		var painted := Liveries.paint(design, body, v, n, c, shade, uv if has_uv else PackedVector2Array(), klass, 2.0 * least)
		v = painted[0]
		n = painted[1]
		c = painted[2]
		uv = painted[3]
		klass = painted[4]
	var baked_vertices := v.size()
	for extra: ArrayMesh in extras:
		if extra != null and least > 0.0:
			extra = Pieces.area_lod(extra, least) as ArrayMesh
		if extra == null or extra.get_surface_count() == 0:
			continue
		var part := extra.surface_get_arrays(0)
		v.append_array(part[Mesh.ARRAY_VERTEX])
		n.append_array(part[Mesh.ARRAY_NORMAL])
		c.append_array(part[Mesh.ARRAY_COLOR])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	if coachwork:
		var mask := PackedVector2Array()
		mask.resize(v.size())
		var flag := 2.0 + float(detail_cell) if has_uv and uv.size() == baked_vertices else 1.0
		for i in baked_vertices:
			mask[i] = Vector2(flag, klass[i])
		arr[Mesh.ARRAY_TEX_UV2] = mask
		if flag > 1.5:
			uv.resize(v.size())
			arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	if v.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _large_only(points: PackedVector3Array, colours: PackedColorArray, order: PackedInt32Array, least: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in range(0, order.size(), 3):
		var a := points[order[t]]
		var twice := (points[order[t + 1]] - a).cross(points[order[t + 2]] - a).length()
		if twice >= 2.0 * least or (not colours.is_empty() and colours[order[t]].a < 0.5):   # lit lenses always stay
			out.append_array(order.slice(t, t + 3))
	return out


## The close-up finish for one car (see car_trim.gd); lettering that belongs on the bumper goes into `bumper`, so it tears off with it.
static func _fine_finish(bumper: PaperKit.Builder, car: Dictionary, number: int, meta: Dictionary) -> ArrayMesh:
	var style := str(meta.style)
	var fine := PaperKit.Builder.new(36)
	if Concepts.handles(style) or style == "buggy":
		Trim.open_rear(fine, car, number)
		return fine.mesh()
	var profile := shape(style)
	var fold := _body_taper(style)
	Trim.body(fine, car, profile, meta, fold.y)
	_fold_overhang(fine, float(profile.L), fold)
	Trim.bumper_name(bumper, car, profile, str(REAR_VARIANT.get(style, "")))
	return fine.mesh()


## Same dictionary as the procedural build(), assembled from <id>.glb + <id>.json. Empty when not usable.
static func build_from_glb(car: Dictionary, number: int, mat: Material, keep_detail := false) -> Dictionary:
	var id := String(car.get("id", ""))
	var glb := GLB_DIR + id + ".glb"
	var meta_path := GLB_DIR + id + ".json"
	if id == "" or not ResourceLoader.exists(glb) or not FileAccess.file_exists(meta_path):
		return {}
	var meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (meta is Dictionary):
		return {}
	var separated: bool = meta.get("separate_livery", false)
	if not separated and not _baked_matches(car, number, meta):
		return {}
	var scene := load(glb) as PackedScene
	if scene == null:
		return {}
	var src := scene.instantiate()
	var shell_src := src.find_child("Shell", true, false) as MeshInstance3D
	if shell_src == null:
		src.free()
		return {}
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var mi := MeshInstance3D.new()
	var cell := int(meta.get("detail_cell", -1))
	var palette := PackedColorArray()
	var tail := PaperKit.Builder.new(34)
	var bumper := PaperKit.Builder.new(35)
	var extras: Array[ArrayMesh] = []
	if separated:
		for key in ["body", "accent", "stripe"]:
			palette.append(PaperKit.lin(Color(car[key])) - PaperKit.lin(Color(str(meta[key]))))
		extras.append(livery_mesh(car, number))
		_arch_finish(tail, car, str(meta.style))
		_panel_hardware(tail, car, meta)
		_rear_finish(tail, bumper, car, meta)
		extras.append(tail.mesh())
		var style := str(meta.style)
		if STYLES.has(style) and style != "buggy":
			extras.append(Cabin.build(car, shape(style), style, seat_place(style, _driver_head(meta))))
		# The player's own car always gets the fine finish; rivals only on Ultra.
		if keep_detail or Settings.fx_level() >= 3:
			extras.append(_fine_finish(bumper, car, number, meta))
	var design: Array[Liveries.Cut] = []
	if separated and Liveries.has(str(meta.style)):
		design = Liveries.shapes(car)
	var paint := Color(car["body"])
	mi.mesh = _flat_mesh(shell_src.mesh, true, cell, palette, extras, design, paint)
	mi.material_override = mat
	body.add_child(mi)
	var shell_lod_src := src.find_child("Shell_LOD1", true, false) as MeshInstance3D
	var shell_lod: MeshInstance3D
	if lod_enabled and not keep_detail and separated:
		shell_lod = _lod_node(mi.mesh, mat) if design.is_empty() else _far_node(
			_flat_mesh(shell_src.mesh, true, cell, palette, extras, design, paint, LOD_MIN_AREA), mat)
		if shell_lod != null:
			mi.visibility_range_end = LOD_DISTANCE
	elif lod_enabled and not keep_detail and shell_lod_src != null:
		mi.visibility_range_end = LOD_DISTANCE
		shell_lod = MeshInstance3D.new()
		shell_lod.mesh = _flat_mesh(shell_lod_src.mesh, true, cell, palette)
		shell_lod.material_override = mat
		shell_lod.visibility_range_begin = LOD_DISTANCE
	if shell_lod != null:
		_match_bounds(mi, shell_lod)
	var panes: MeshInstance3D
	var glass_src := src.find_child("Glazing", true, false) as MeshInstance3D
	if glass_src != null:
		panes = MeshInstance3D.new()
		panes.mesh = _flat_mesh(glass_src.mesh, false)
		panes.material_override = mat if number == 0 and mat is StandardMaterial3D else _glass_material()
		panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(panes)
	var detach := {}
	for key in meta["detach"]:
		var part := src.find_child("Det_" + String(key), true, false) as MeshInstance3D
		if part == null:
			continue
		var dn := MeshInstance3D.new()
		var bumper_extras: Array[ArrayMesh] = []
		if separated and key == "br":
			bumper_extras.append(bumper.mesh())
		dn.mesh = _flat_mesh(part.mesh, true, cell, palette, bumper_extras, design, paint)
		dn.material_override = mat
		body.add_child(dn)
		detach[String(key)] = dn
	var flaps: Array = []
	for i in int(meta.get("flaps", 0)):
		var flap_src := src.find_child("Flap_%d" % i, true, false) as MeshInstance3D
		if flap_src == null:
			continue
		var fmi := MeshInstance3D.new()
		fmi.name = "Flap_%d" % i
		fmi.mesh = _flat_mesh(flap_src.mesh, true, cell, palette)
		fmi.material_override = mat
		fmi.position = flap_src.position
		body.add_child(fmi)
		flaps.append(fmi)
	if shell_lod != null:
		body.add_child(shell_lod)   # after the full mesh and the detachable parts: the game reads body.get_child(0) as the shell
	var wheel_split := _split_caliper((src.find_child("Wheel_0", true, false) as MeshInstance3D).mesh)
	var wheel_mesh := _flat_mesh(wheel_split[0], true, cell)
	var caliper_mesh: ArrayMesh = _flat_mesh(wheel_split[1], true, cell) if wheel_split[1] != null else null
	var wheel_lod_src := src.find_child("Wheel_LOD1_0", true, false) as MeshInstance3D
	var wheel_lod_mesh: ArrayMesh = _flat_mesh(wheel_lod_src.mesh, true, cell) if wheel_lod_src != null else null
	var open_wheels := has_open_wheels(String(car["style"]))
	var wheels: Array = []
	for i in 4:
		var steer := Node3D.new()
		steer.position = (src.find_child("Steer_%d" % i, true, false) as Node3D).position
		var spin := Node3D.new()
		steer.add_child(spin)
		var wmi := MeshInstance3D.new()
		wmi.mesh = wheel_mesh
		wmi.material_override = mat
		if meta["wheel_flip"][i]:
			wmi.rotation.y = PI
		spin.add_child(wmi)
		if caliper_mesh != null:   # fixed to the hub carrier: it does not turn with the wheel
			var gmi := MeshInstance3D.new()
			gmi.mesh = caliper_mesh
			gmi.material_override = mat
			gmi.rotation = wmi.rotation
			steer.add_child(gmi)
		if _has_tyre_text(car):
			var wb := wheel_mesh.get_aabb()
			_tyre_logo(spin, signf(steer.position.x), maxf(absf(wb.position.x), absf(wb.end.x)), float(meta["wheel_r"]))
		if lod_enabled and not keep_detail and wheel_lod_mesh != null:
			wmi.visibility_range_end = LOD_DISTANCE
			var wlod := MeshInstance3D.new()
			wlod.mesh = wheel_lod_mesh
			wlod.material_override = mat
			wlod.rotation = wmi.rotation
			wlod.visibility_range_begin = LOD_DISTANCE
			_match_bounds(wmi, wlod)
			spin.add_child(wlod)
		if open_wheels:
			var bound := wheel_mesh.get_aabb()
			_add_inner_wheel(steer, spin, bound.size.x * .5, bound.size.y * .5, mat, car["style"] == "buggy")
		root.add_child(steer)
		wheels.append(steer)
	if car["id"] == "sandhopper":
		var kit := preload("res://scripts/car/hopper_exterior.gd").new()
		body.add_child(kit)
		kit.setup(wheels, meta["wheel_flip"], mat, PaperKit.lin(Color(car["body"])),
				LOD_DISTANCE if lod_enabled and not keep_detail else 0.0)
	else:
		var fittings := preload("res://scripts/car/fleet_exterior.gd").new()
		body.add_child(fittings)
		fittings.configure(meta, shape(str(meta.style)), wheel_mesh, _body_taper(str(meta.style)).y)
		fittings.setup(wheels, meta["wheel_flip"], mat, PaperKit.lin(Color(car["body"])),
				LOD_DISTANCE if lod_enabled and not keep_detail else 0.0)
	src.free()
	var beams := PackedVector3Array()
	for p in meta["beam_mounts"]:
		beams.append(Vector3(p[0], p[1], p[2]))
	var rear_lenses: Array[Rect2] = []
	for r in meta["rear_lenses"]:
		rear_lenses.append(Rect2(r[0], r[1], r[2], r[3]))
	var l: Array = meta["lamp"]
	var e: Array = meta["exhaust"].duplicate()
	if meta.style in ["sandrail","scorpion"]:
		e = [-.36,.68,-1.92]
	elif str(meta.style).begins_with("concept_"):
		var smoke: Vector3 = Concepts.Bodies.LAYOUT[meta.style].exhaust
		e = [smoke.x,smoke.y,smoke.z]
	elif meta.style != "buggy":
		e[0] *= 1.0 - _body_taper(str(meta.style)).y
		e[1] -= .015
		e[2] -= .08
	return {"root": root, "body": body, "wheels": wheels, "length": float(meta["length"]), "width": float(meta["width"]), "wheel_r": float(meta["wheel_r"]),
		"head": _driver_head(meta), "lamp": Vector3(l[0], l[1], l[2]), "exhaust": Vector3(e[0], e[1], e[2]), "style": String(meta["style"]),
		"beam_mounts": beams, "rear_lenses": rear_lenses, "detach": detach, "glazing": panes, "flaps": flaps, "fans": Concepts.fan_rotors(body, String(car["style"]), mat)}


static func _driver_head(meta: Dictionary) -> Vector3:
	var h: Array = meta["head"]
	return Vector3(h[0], h[1], maxf(float(h[2]), float(shape(String(meta["style"]))["cab_r"]) + SEAT_BACK_CLEARANCE))


## Style table with the derived values other code uses (cab_h, cab_l, cab_z).
static func shape(style: String) -> Dictionary:
	var P: Dictionary = Concepts.profile(style) if Concepts.handles(style) else STYLES.get(style, STYLES["evo"]).duplicate()
	P["cab_h"] = P["cab"]
	P["cab_l"] = float(P["cab_f"]) - float(P["cab_r"])
	P["cab_z"] = (float(P["cab_f"]) + float(P["cab_r"])) * 0.5
	return P


## Returns {"root", "body", "wheels" [fl, fr, rl, rr], "length", "width", "wheel_r", "head" (driver eye),
## "lamp" (headlight position, local)}
static func build(car: Dictionary, number: int, mat: Material, keep_detail := false) -> Dictionary:
	var model := _assemble(car, number, mat, keep_detail)
	if has_open_wheels(car.style) and use_glb:
		var links := Suspension.new()
		links.setup(model, car, mat)
		model.suspension = links
	return model


# Two instanced meshes per car. The wheel nodes and body are siblings, so
# transforming the knuckles into body space includes pitch, heave and roll.
class Suspension extends Node3D:
	var arms := MultiMesh.new()
	var shocks := MultiMesh.new()
	var mounts: Array[Vector3] = []
	var tops: Array[Vector3] = []
	var ends: Array[Vector3] = []

	func batch(mm: MultiMesh, mesh: Mesh, count: int, mat: Material) -> void:
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = count
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = mm
		instance.material_override = mat
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)

	func setup(model: Dictionary, car: Dictionary, mat: Material) -> void:
		model.body.add_child(self)
		var hopper: bool = car.style == "buggy"
		var dune: bool = hopper or car.style in ["scorpion", "sandrail"]
		var b := PaperKit.Builder.new()
		Coachwork.rod(b,Vector3.ZERO,Vector3.BACK,.038 if dune else .025,Concepts.METAL)
		batch(arms,b.mesh(),28,mat)
		b = PaperKit.Builder.new()
		Concepts.spring(b,Vector3.ZERO,Vector3.UP*.6,car.stripe if hopper else car.accent)
		batch(shocks,b.mesh(),4,mat)
		for wheel: Node3D in model.wheels:
			var p := wheel.position
			var side := signf(p.x)
			for level: float in [-.12,.12]:
				for fore: float in [-.27,.27]:
					mounts.append(Vector3(side*.39,p.y+level+.08,p.z+fore) if dune else Concepts.Bodies.arm_mount(side,p,level > 0.,fore))
					ends.append(Vector3(-side*.12,level,0))
			mounts.append(Vector3(side*.24,p.y-.05,p.z+.13))
			ends.append(Vector3(-side*.1,-.06,.1))
			if hopper and p.z < 0:
				tops.append(Vector3(side*.33,1.06,-.86))
			else:
				tops.append(Vector3(side*.46,p.y+.43,p.z-.13) if dune else Vector3(side*.36,p.y+.07,p.z-.13))
			var top: Vector3 = tops.back()
			# Tie the upper eye into the chassis rail.
			var rail := Vector3(side*(.30 if dune else .22),p.y+(.10 if dune else .02),top.z)
			arms.set_instance_transform(20+tops.size()-1,link(rail,top))
		pose(model.body.transform, model.wheels)

	func link(start: Vector3, end: Vector3) -> Transform3D:
		var span := end-start
		var axis := Basis.looking_at(-span,Vector3.UP)
		axis.z = span
		return Transform3D(axis,start)

	func pose(body: Transform3D, wheels: Array) -> void:
		var local := body.inverse()
		for i in 4:
			var hub: Transform3D = local * wheels[i].transform
			for j in range(i*5,i*5+5):
				arms.set_instance_transform(j,link(mounts[j],hub * ends[j]))
			# Brace across the two lower arms carries the bottom spring eye.
			var knuckle := hub * ends[i*5]
			var a := mounts[i*5].lerp(knuckle,.8)
			var b := mounts[i*5+1].lerp(knuckle,.8)
			arms.set_instance_transform(24+i,Transform3D(Basis.IDENTITY.scaled(Vector3(1,1,b.z-a.z)),a))
			var foot := a.lerp(b,.5)
			var shaft := foot - tops[i]
			var frame := Basis(Quaternion(Vector3.UP,shaft.normalized()))
			frame.y = shaft / .6
			shocks.set_instance_transform(i,Transform3D(frame,tops[i]))


static func _assemble(car: Dictionary, number: int, mat: Material, keep_detail: bool) -> Dictionary:
	if use_glb:
		var baked := build_from_glb(car, number, mat, keep_detail)
		if not baked.is_empty():
			return baked
	var style: String = car.get("style", "evo")
	var P := shape(style)
	var body_c: Color = car["body"]
	var acc: Color = car["accent"]
	var stripe: Color = car["stripe"]
	var L: float = P["L"]
	var W: float = P["W"]
	var low: float = P["low"]
	var ride: float = P["ride"]
	var wr: float = P["wr"]
	var cab_h: float = P["cab"]
	var cab_f: float = P["cab_f"]
	var cab_r: float = P["cab_r"]
	var b := PaperKit.Builder.new(number * 13 + 1)
	# Parts that can be torn off in a crash are separate meshes: front and rear bumper, left and right mirror.
	var det := {"bf": PaperKit.Builder.new(61), "br": PaperKit.Builder.new(62), "ml": PaperKit.Builder.new(63), "mr": PaperKit.Builder.new(64)}
	var flaps: Array = []   # wing flaps: {"pos": hinge, "builder": mesh builder}, each becomes a pivoting MeshInstance3D
	var I := Transform3D()
	var y0 := ride
	var ink := Color("#2e2a28")
	var glass := Color("#5a6f80")
	var top_y := y0 + low
	var nose_y := y0 + float(P["nose"])
	var tail_y := y0 + float(P["tail"])
	var glazing := PaperKit.Builder.new()
	var beams := PackedVector3Array()
	var rear_lenses: Array[Rect2] = []
	if Concepts.handles(style):
		Concepts.build(b, glazing, det, P, car)
		for side: float in [-1,1]:
			beams.append(Vector3(side*W*.30, ride+.16, L*.5+.04))
		if Concepts.Bodies.LAYOUT.has(style):
			beams = Concepts.Bodies.beams(style)
	elif style == "buggy":
		for side: float in [-1,1]:
			beams.append(Vector3(side*W*0.22,y0+0.42,L*0.48+0.065))
		_buggy(b, P, body_c, acc, stripe)
	else:
		# Body: a folded side profile with a sloped nose and tail.
		var bon_end := L * 0.5 - float(P["bon"])
		# Wheel arches cut into the profile, so the wheels sit in real openings and never pass
		# through the bodywork (with room for steering and suspension travel).
		var wzf := L * 0.5 - 0.8
		var arch_r := wr + 0.075
		var deck := PackedVector2Array([Vector2(L*0.5,nose_y),Vector2(L*0.5-0.25,top_y-0.04),
			Vector2(bon_end,top_y),Vector2(-L*0.5+float(P.deck),top_y),Vector2(-L*0.5+0.12,tail_y+0.04),Vector2(-L*0.5,tail_y)])
		Coachwork.shell(b,style,P,deck,body_c,Cabin.plan(P,style))
		if style == "truck":
			_truck_bed(b, P, body_c, acc)
		# Cabin: raked windscreen and rear window printed as glass strips.
		var cw := W * 0.84
		var cab := _cabin_outline(P, top_y)
		var cab_col := body_c
		if P.get("roof2", false):
			cab_col = PaperKit.CREAM if body_c.v < 0.8 else Color("#2b2b2b")
		Coachwork.cabin(b,glazing,style,cab,cw,cab_col)
		_windscreen_wipers(b, cab, cw*0.92, ink)
		for xs in [1.0, -1.0]:
			var dz := (cab_r + cab_f) * 0.5
			# A recessed door pull, mirror stalk and a rear-facing mirror insert.
			b.box(Vector3(xs * (W * 0.5 + 0.018), top_y - 0.08, dz - 0.22), Vector3(0.027, 0.035, 0.16), I, ink)
			var mb: PaperKit.Builder = det["mr"] if xs > 0.0 else det["ml"]
			mb.box(Vector3(xs * (cw * 0.5 + 0.056), top_y + 0.10, cab_f - 0.12), Vector3(0.14, 0.035, 0.046), I, ink)
			mb.box(Vector3(xs * (cw * 0.5 + 0.12), top_y + 0.12, cab_f - 0.160), Vector3(0.11, 0.057, 0.013), I, glass.lightened(0.3))
			mb.box(Vector3(xs * (cw * 0.5 + 0.12), top_y + 0.12, cab_f - 0.12), Vector3(0.14, 0.09, 0.07), I, body_c)
		# Exhaust tailpipe poking out under the rear bumper.
		var tailpipe := Vector3(-W * 0.29, y0 + 0.05, -L * 0.5 - 0.03)
		b.box(tailpipe, Vector3(0.11, 0.09, 0.22), I, Color("#8d8b84"))
		b.box(tailpipe + Vector3(0, 0, -0.105), Vector3(0.075, 0.055, 0.03), I, ink)
		# Orange tow loops at both ends (the rally recovery strap) and a short roof aerial.
		for tow_z: float in [1.0, -1.0]:
			b.box(Vector3(W * 0.12, y0 + 0.06, tow_z * (L * 0.5 + 0.04)), Vector3(0.05, 0.035, 0.12), I, Color("#e2763a"))
			b.box(Vector3(W * 0.12, y0 + 0.08, tow_z * (L * 0.5 + 0.10)), Vector3(0.05, 0.075, 0.025), I, Color("#e2763a"))
		var aerial_z := (cab_r + cab_f) * 0.5
		b.box(Vector3(-W * 0.30, top_y + cab_h + 0.015, aerial_z), Vector3(0.05, 0.03, 0.05), I, ink)
		b.box(Vector3(-W * 0.30, top_y + cab_h + 0.15, aerial_z), Vector3(0.012, 0.26, 0.012), I, ink)
		var front := Transform3D(Basis(), Vector3(0, 0, L * 0.5 + 0.012))
		var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -L * 0.5 - 0.012))
		var lamp_y := y0 + (float(P["nose"]) - 0.05) * 0.72
		var lamps: String = {"groups": "blade", "wrc": "split", "rally1": "blade", "rally2": "taper", "evo": "taper"}.get(style, P["lamps"])
		for xs in [1.0, -1.0]:
			var emitter_x := W * (0.32 if lamps in ["blade","taper"] else 0.30)
			if lamps not in ["quad", "split", "popup"]:
				beams.append(Vector3(xs*emitter_x,lamp_y,front.origin.z+0.038))
			match lamps:
				"blade", "taper":
					var lamp_x: float = xs * W * 0.32
					var height := 0.065 if lamps == "blade" else 0.14
					var lens := PackedVector2Array([Vector2(lamp_x-xs*0.22,lamp_y-height*0.34),Vector2(lamp_x+xs*0.19,lamp_y-height*0.62),
						Vector2(lamp_x+xs*0.23,lamp_y+height*0.70),Vector2(lamp_x-xs*0.16,lamp_y+height*0.26)])
					# A black bezel behind the lens, two projector cups inside it and a thin daytime strip under it.
					b.card(PaperKit.scaled(lens, 1.22, Vector2(lamp_x, lamp_y)), front.translated_local(Vector3(0, 0, -0.010)), ink, {"thick": 0.03, "edge": 0.0, "lip": 0.0})
					b.card(lens,front,Color("#fff4d4"),{"thick":0.025,"edge":0.025,"glow":true})
					for cup in 2:
						var cup_at := Vector2(lamp_x + xs * (-0.07 + cup * 0.15), lamp_y + height * 0.05)
						var cup_r := clampf(height * 0.30, 0.018, 0.04)
						b.card(PaperKit.circle(cup_r * 1.35, cup_at.x, cup_at.y, 10), front.translated_local(Vector3(0, 0, 0.012)), ink, {"thick": 0.012, "edge": 0.0, "lip": 0.0})
						b.card(PaperKit.circle(cup_r, cup_at.x, cup_at.y, 10), front.translated_local(Vector3(0, 0, 0.022)), Color("#fffbea"), {"thick": 0.01, "edge": 0.0, "lip": 0.0, "glow": true})
				"split":
					for segment in 2:
						beams.append(Vector3(xs*(W*0.25+segment*0.18),lamp_y+0.02,front.origin.z+0.038))
						b.card(PaperKit.rrect(0.16,0.105,0.028,xs*(W*0.25+segment*0.18),lamp_y-0.032),front,Color("#fff3cc"),{"thick":0.025,"glow":true})
				"round":
					var mount := front
					if style != "mini":
						# A chrome bezel ring around the reflector bowl.
						b.card(PaperKit.circle(0.148, xs * W * 0.3, lamp_y, 14), front.translated_local(Vector3(0, 0, -0.004)), Color("#c9c4b8"), {"thick": 0.03, "edge": 0.012, "lip": 0.006})
					if style == "mini":
						b.card(PaperKit.circle(0.148, xs * W * 0.3, lamp_y, 12), front, Color("#c6c0b5"),
							{"thick": 0.034, "edge": 0.017, "lip": 0.008})
						mount = front.translated_local(Vector3.BACK * 0.020)
					Coachwork.reflector(b,mount.origin+Vector3(xs*W*.3,lamp_y,0),.12,.12)
				"quad":
					for k in 2:
						beams.append(Vector3(xs*(W*0.2+k*0.2),lamp_y,front.origin.z+0.038))
						Coachwork.reflector(b,front.origin+Vector3(xs*(W*.2+k*.2),lamp_y,0),.085,.085)
				"popup":
					var pod_x: float = xs * W * 0.30
					var pod_y := nose_y + 0.25
					var pod_z := L * 0.5 - 0.07
					var shell := PackedVector2Array([Vector2(-0.34, -0.07), Vector2(-0.29, 0.015),
						Vector2(-0.10, 0.13), Vector2(0.0, 0.11), Vector2(0.0, -0.19)])
					b.prism(shell, pod_x - 0.16, pod_x + 0.16, Transform3D(Basis(), Vector3(0, pod_y, pod_z)), body_c)
					var lens_face := Transform3D(Basis(), Vector3(pod_x, pod_y - 0.02, pod_z + 0.014))
					b.card(PaperKit.rrect(0.28, 0.23, 0.052), lens_face, ink, {"thick": 0.024})
					b.card(PaperKit.circle(0.103, 0, 0, 12), lens_face.translated_local(Vector3.BACK * 0.015),
						Color("#fff1c9"), {"thick": 0.012, "edge": 0.014, "glow": true})
					beams.append(lens_face.origin + Vector3.BACK * 0.035)
				_:
					var housing := front.translated_local(Vector3(xs*W*.30,lamp_y,0))
					b.card(PaperKit.rrect(W*.25,.159,.027,0,-.071),housing,ink,{"thick":.034})
					for cell in 2:
						Coachwork.reflector(b,housing.origin+Vector3((cell-.5)*W*.104,0,.016),W*.049,.057)

			# An amber indicator in its own black seat at the outer corner, and a lit daytime strip under the main lamp.
			b.card(PaperKit.rrect(0.125, 0.058, 0.016, xs * W * 0.45, lamp_y - 0.115), front.translated_local(Vector3(0, 0, -0.006)), ink, {"thick": 0.028, "edge": 0.0, "lip": 0.0})
			b.card(PaperKit.rrect(0.105, 0.040, 0.012, xs * W * 0.45, lamp_y - 0.115), front.translated_local(Vector3(0, 0, 0.010)), Color("#e8a53a"), {"thick": 0.014, "edge": 0.006, "lip": 0.0})
			if lamps in ["blade", "taper", "split"] or lamps not in ["round", "quad", "popup"]:
				b.box(Vector3(xs * emitter_x, lamp_y - 0.085, front.origin.z + 0.012), Vector3(W * 0.15, 0.012, 0.014), I, Color("#fff6dc"), Color(-1, 0, 0), true)

			var lens_size := Vector2(W*0.18,0.12)
			if style == "evo":
				lens_size = Vector2(0.21,0.24)
			elif style == "impreza":
				lens_size = Vector2(0.41,0.105)
			var lamp_height := y0+float(P.tail)*0.73
			if style == "mini":
				lens_size = Vector2(0.11, 0.19)
				lamp_height -= 0.035
			elif style == "stratos":
				lens_size = Vector2(0.23, 0.21)
				lamp_height += 0.035
			elif style == "rally2":
				lens_size = Vector2(0.15,0.26)
				lamp_height += 0.10
			elif style == "wrc":
				lens_size = Vector2(0.46,0.085)
			var lens := Rect2(Vector2(xs*W*0.33,lamp_height), lens_size)
			b.card(PaperKit.rrect(lens.size.x, lens.size.y, 0.07 if style == "stratos" else 0.032,
				lens.position.x, lens.position.y - lens.size.y * 0.5), back, Color("#c84738"),
				{"thick": 0.02, "edge": 0.018, "lip": 0.0, "glow": true})
			var lens_face := back.translated_local(Vector3(lens.position.x,lens.position.y,.014))
			var size := lens.size
			b.box(Vector3(xs*size.x*.32,0,0),Vector3(size.x*.21,size.y*.8,.009),lens_face,Color("#d88b45"))
			for rib in 4:
				b.box(Vector3((rib-1.5)*size.x*.17,0,.006),Vector3(.006,size.y*.74,.007),lens_face,Color("#a04435"))
			# Black bezel behind the lens, a white reversing lamp on the inner end, a lit LED row along the brake segment
			# and a small round fog lamp on the bumper below.
			b.card(PaperKit.rrect(size.x * 1.14, size.y * 1.25, 0.04, lens.position.x, lens.position.y - size.y * 0.625), back.translated_local(Vector3(0, 0, -0.012)), ink, {"thick": 0.03, "edge": 0.0, "lip": 0.0})
			b.box(Vector3(-xs * size.x * 0.34, 0, 0.012), Vector3(size.x * 0.17, size.y * 0.58, 0.01), lens_face, Color("#f4f1e4"), Color(-1, 0, 0), true)
			for led in 3:
				b.box(Vector3(xs * size.x * (0.06 - led * 0.07), size.y * 0.30, 0.013), Vector3(0.016, 0.016, 0.008), lens_face, Color("#ff8a70"), Color(-1, 0, 0), true)
			b.card(PaperKit.circle(0.035, xs * W * 0.17, y0 + 0.17, 8), back.translated_local(Vector3(0, 0, 0.003)), Color("#d23a2c"), {"thick": 0.014, "edge": 0.006, "lip": 0.0, "glow": true})
			rear_lenses.append(lens)

		var grille := Transform3D(Basis(), Vector3(0, y0 + float(P["nose"]) * 0.38, L * 0.5 + 0.022))
		if style=="classic":
			var oval := grille.scaled_local(Vector3(2.9,.88,1))
			_grille(b,"oval",oval,W,ink)
		elif style == "mini":
			b.card(PaperKit.rrect(W * 0.61, 0.20, 0.072, 0, -0.105), grille, Color("#c6c0b5"), {"thick": 0.026})
			b.card(PaperKit.rrect(W * 0.54, 0.15, 0.056, 0, -0.08), grille.translated_local(Vector3.BACK * 0.017),
				ink, {"thick": 0.009, "edge": 0.0, "lip": 0.0})
			for slat in 5:
				b.box(Vector3(0, -0.065 + slat * 0.029, 0.025), Vector3(W * (0.43 + 0.025 * mini(slat, 4 - slat)), 0.008, 0.012),
					grille, Color("#c0bbb0"))
		else:
			_grille(b, String(GRILLES.get(style, "slats")), grille, W, ink)
		for sx: float in [-0.18, 0.18]:
			b.card(PaperKit.circle(0.024, W * sx, 0, 6), grille, Color("#a8a298"), {"thick": 0.025, "edge": 0.0, "lip": 0.0})
		if style == "rally1":
			for side: float in [-1, 1]:
				var cheek := Transform3D(Basis(),Vector3(side*W*0.40,y0+0.08,L*0.5+0.054))
				b.box(Vector3.ZERO,Vector3(0.27,0.14,0.13),cheek,ink)
				b.box(Vector3(0,0.012,0.072),Vector3(0.21,0.015,0.018),cheek,acc)
				for vane in 2:
					b.box(Vector3(side*(0.26+0.22*vane),y0+0.03,-L*0.5),Vector3(0.034,0.16,0.33),I,ink)
		elif style == "wrc":
			for side: float in [-1, 1]:
				b.prism(PackedVector2Array([Vector2(-0.43,top_y-0.04),Vector2(-0.26,top_y+0.09),Vector2(0.23,top_y+0.09),Vector2(0.42,top_y-0.04)]),
					side*W*0.50-0.085,side*W*0.50+0.085,Transform3D(Basis(),Vector3(0,0,-L*0.5+0.8)),body_c)
		# A pressed tail panel and cream rally plate sit between the rear lamps.
		var plate_y := y0 + float(P["tail"]) * 0.60
		if style == "wrc":
			b.box(Vector3(0,plate_y+0.13,0.025),Vector3(W*0.69,0.045,0.04),back,ink)
		elif style == "rally2":
			for side: float in [-1,1]:
				b.box(Vector3(side*W*0.22,plate_y,0.014),Vector3(0.045,0.30,0.035),back,body_c.darkened(0.25))
		var plate := Transform3D(back.basis, Vector3(0, plate_y, back.origin.z))
		b.box(Vector3.ZERO, Vector3(W * 0.28, 0.145, 0.028), plate, ink)
		b.box(Vector3(0, 0, 0.019), Vector3(W * 0.24, 0.106, 0.012), plate, PaperKit.CREAM)
		for pin: float in [-1.0, 1.0]:
			b.box(Vector3(pin * W * 0.096, 0.025, 0.028), Vector3(0.025, 0.018, 0.008), plate, ink)
		if REAR_VARIANT.has(style):
			Coachwork.rear_pack(b, det["br"], String(REAR_VARIANT[style]), P, body_c, acc, ink, plate_y)
		if style not in ["mini","classic","groups"]:
			for k in 3:
				b.box(Vector3(0, y0 + float(P["nose"]) * 0.42 + 0.025 + k * 0.035, front.origin.z + 0.018), Vector3(W * 0.25, 0.012, 0.012), I, ink.lightened(0.32))
		if style=="classic":
			for end: float in [-1,1]:
				var bumper_mesh: PaperKit.Builder = det["bf" if end>0 else "br"]
				for side: float in [-1,1]:
					var mount := Vector3(side*W*.25,y0+.054,end*(L*.5+.038))
					Coachwork.rod(bumper_mesh,mount,mount+Vector3.BACK*end*.095,.024,ink)
					var middle := mount+Vector3.BACK*end*.097
					Coachwork.rod(bumper_mesh,middle-Vector3.RIGHT*side*.15,middle+Vector3.RIGHT*side*.16,.032,Color("#d5d0bd"))
		elif P.get("bumpers", false):
			var bumper := Vector3(W * 0.96, 0.055 if style == "mini" else 0.12, 0.12)
			det["bf"].box(Vector3(0, y0 + 0.08, L * 0.5 + 0.07), bumper, I, Color("#d8d4cc"))
			det["br"].box(Vector3(0, y0 + 0.08, -L * 0.5 - 0.07), bumper, I, Color("#d8d4cc"))
		else:
			b.slab(Vector3(-W * 0.5, y0 + 0.04, L * 0.5 + 0.16), Vector3(W * 0.5, y0 + 0.04, L * 0.5 + 0.16), Vector3(W * 0.5, y0 + 0.04, L * 0.5 - 0.1), Vector3(-W * 0.5, y0 + 0.04, L * 0.5 - 0.1), 0.04, ink)
		if BULLS.has(style):
			_bull_bar(b, W, y0, L, float(P["nose"]))
		if RACKS.has(style):
			_roof_rack(b, String(RACKS[style]), P, top_y + cab_h, cw)
		# Bonnet details: a centre stripe, a scoop, louvres.
		var bon_mid := (L * 0.5 + bon_end) * 0.5
		var lay := Basis(Vector3.RIGHT, -PI * 0.5)
		if P.get("scoop", false):
			b.slab(Vector3(-0.28, top_y + 0.02, bon_mid + 0.25), Vector3(0.28, top_y + 0.02, bon_mid + 0.25), Vector3(0.24, top_y + 0.13, bon_mid - 0.2), Vector3(-0.24, top_y + 0.13, bon_mid - 0.2), 0.05, body_c.darkened(0.08))
			b.card(PaperKit.rrect(0.4, 0.08, 0.03, 0, 0), Transform3D(Basis(), Vector3(0, top_y + 0.03, bon_mid + 0.26)), ink, {"thick": 0.01, "edge": 0.0, "lip": 0.0})
		if P.get("louvres", false):
			for k in 4:
				b.card(PaperKit.rect(W * 0.34, 0.035, 0, 0), Transform3D(lay, Vector3(0, top_y + 0.018, bon_mid + 0.25 - k * 0.12)), ink, {"thick": 0.006, "edge": 0.0, "lip": 0.0, "sides": false})
		var roof_front := cab_f - float(P["rake"])
		var roof_rear := cab_r + float(P["back"])
		var roof_print := (roof_front - roof_rear) * 0.84
		if style == "stratos":
			# Stand-off louvres over the rear screen and the short engine deck.
			for slat in 5:
				var t := (slat + 1.0) / 6.0
				var slat_z := lerpf(cab_r, roof_rear, t) - 0.105
				var slat_y := top_y + cab_h * t + 0.018
				b.box(Vector3(0, slat_y, slat_z), Vector3(cw * lerpf(0.74, 0.64, t), 0.034, 0.21),
					I, ink.lightened(t * 0.15))
			b.card(PaperKit.rrect(cw * 0.65, 0.12, 0.03, 0, y0 + 0.105), back, ink, {"thick": 0.027})
		var boxed := style in ["quattro","groupb_rwd","t16","groups"]
		for flank: float in [-1,1]:
			for axle: float in [-wzf,wzf]:
				Coachwork.wing(b,style,P,flank,axle,body_c)
		var hardware_y := tail_y-0.055
		if style in ["classic","mini","escort","estate","suv"]:
			for sx: float in [-1,1]:
				b.box(Vector3(sx*W*0.22,hardware_y,0.023),Vector3(0.13,0.074,0.040),back,Color("#aaa499"))
				b.box(Vector3(sx*W*0.22,hardware_y,0.047),Vector3(0.15,0.023,0.019),back,ink)
		elif boxed or style == "stratos":
			for sx: float in [-1,1]:
				b.box(Vector3(sx*W*0.24,hardware_y-0.035,0.035),Vector3(0.055,0.15,0.03),back,ink)
				b.box(Vector3(sx*W*0.24,hardware_y,0.054),Vector3(0.071,0.035,0.014),back,PaperKit.CREAM)
		else:
			b.box(Vector3(0,hardware_y,0.019),Vector3(W*0.19,0.07,0.025),back,ink)
			b.box(Vector3(0,hardware_y+0.021,0.036),Vector3(W*0.16,0.026,0.021),back,body_c)
		# Riveted roof intake on the newer competition shells, open toward the nose.
		if style in ["rally1", "rally2", "wrc", "impreza", "evo"]:
			var vent_z := roof_front - roof_print * 0.28
			var vent_y := top_y + cab_h + 0.065
			b.prism(PackedVector2Array([Vector2(-0.17, -0.045), Vector2(0.15, -0.045), Vector2(0.15, 0.055), Vector2(-0.09, 0.035)]),
				-0.19, 0.19, Transform3D(Basis(), Vector3(0, vent_y, vent_z)), body_c)
			b.box(Vector3(0, vent_y, vent_z + 0.152), Vector3(0.31, 0.058, 0.008), I, ink)
		var exhaust := Transform3D(Basis(Vector3.UP, PI), Vector3(-W * 0.29, y0 + 0.015, -L * 0.5 - 0.07))
		b.card(PaperKit.circle(0.077, 0, 0, 10), exhaust, Color("#8e8980"), {"thick": 0.20, "lip": 0.0})
		b.card(PaperKit.circle(0.052, 0, 0, 10), exhaust.translated_local(Vector3(0, 0, 0.102)), ink, {"thick": 0.004, "edge": 0.0, "lip": 0.0})
		# Wings and spoilers.
		_wing(b, P, L, W, top_y, cab_h, cab_r, acc, ink, flaps)
		# Rally lamp pod.
		if P.get("pod", false):
			var pod_z := L * 0.5 - 0.42
			var pod_y := nose_y + 0.16
			if style == "truck":
				pod_z = cab_f - float(P["rake"]) - 0.1
				pod_y = top_y + cab_h + 0.12
			b.box(Vector3(0,pod_y-.071,pod_z),Vector3(W*.63,.035,.060),I,ink)
			for foot: float in [-.21,.21]:
				b.box(Vector3(foot*W,pod_y-.095,pod_z),Vector3(.04,.065,.07),I,ink)
			for k in 4:
				var lx := -W * 0.25 + k * W * 0.167
				beams.append(Vector3(lx,pod_y+0.02,pod_z+0.11))
				var housing := Transform3D(Basis.IDENTITY,Vector3(lx,pod_y+.02,pod_z+.037))
				b.card(PaperKit.circle(.115,0,0,18),housing,body_c.darkened(.26),{"thick":.108,"edge":.018,"lip":.006,"back":body_c.darkened(.30)})
				Coachwork.reflector(b,Vector3(lx,pod_y+.02,pod_z+.095),.111,.111)
		# Bonnet retaining pins follow the sloped leading panel on each side.
		var nose_run := L * 0.5 - float(P["bon"])
		var pin_z := lerpf(nose_run, L * 0.5 - 0.25, 0.72)
		for flank: float in [-1.0, 1.0]:
			var pin := Transform3D(lay, Vector3(flank * W * 0.33, top_y - 0.04 * 0.72 + 0.009, pin_z))
			b.card(PaperKit.circle(0.050, 0, 0, 8), pin, Color("#99988f"), {"thick": 0.012, "lip": 0.0})
			b.box(Vector3(0.009, 0, 0.012), Vector3(0.067, 0.012, 0.010), pin, ink)
			var flap_z := -L * 0.5 + 0.12
			b.box(Vector3(flank * W * 0.38, tail_y - 0.10, flap_z - 0.145), Vector3(0.082, 0.035, 0.018), I, Color("#da9143"))
		Coachwork.nose_details(b,style,P,body_c,acc)
		Coachwork.panel_joints(b,style,P,body_c)
		# Mud flaps.
		for xs in [1.0, -1.0]:
			for zs in [1.0, -1.0]:
				var fz = zs * (L * 0.5 - 0.8) - wr - 0.12
				b.card(PaperKit.rrect(0.26, (ride + 0.08) * 0.55, 0.04, 0, 0), Transform3D(Basis(), Vector3(xs * (W * 0.5 - 0.2), 0.13, fz)), ink if zs > 0 else acc, {"thick": 0.03, "edge": 0.02, "lip": 0.0})

	if not Concepts.handles(style):
		Coachwork.equipment(b,style,P,body_c,acc)
	# Fold the front and rear overhangs inward beyond the tyres. The design table
	# sets the narrowing on each side; paint, lamp lenses and trim follow the same fold.
	var taper := _body_taper(style)
	_fold_overhang(b, L, taper)
	var print_mesh := livery_mesh(car, number)
	if print_mesh.get_surface_count() > 0:
		b.add_mesh(print_mesh, Transform3D())

	for i in beams.size():
		var t := clampf((absf(beams[i].z)-L*0.5+0.42)/0.42,0.0,1.0)
		beams[i].x *= 1.0-taper.x*smoothstep(0,1,t)
	for i in rear_lenses.size():
		rear_lenses[i].position.x *= 1.0-taper.y
		rear_lenses[i].size.x *= 1.0-taper.y
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh(true)
	mi.material_override = mat
	body.add_child(mi)
	var panes: MeshInstance3D
	if not glazing.v.is_empty():
		panes = MeshInstance3D.new()
		panes.mesh = glazing.mesh()
		panes.material_override = mat if number == 0 and mat is StandardMaterial3D else _glass_material()
		panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(panes)
	var detach := {}
	for key in det.keys():
		var dmesh: ArrayMesh = (det[key] as PaperKit.Builder).mesh(true)
		if dmesh.get_surface_count() == 0:
			continue
		var dn := MeshInstance3D.new()
		dn.mesh = dmesh
		dn.material_override = mat
		body.add_child(dn)
		detach[key] = dn
	if lod_enabled and not keep_detail:
		var body_lod := _lod_node(mi.mesh as ArrayMesh, mat)
		if body_lod != null:
			mi.visibility_range_end = LOD_DISTANCE
			_match_bounds(mi, body_lod)
			body.add_child(body_lod)   # after the full mesh and detachables: the game reads body.get_child(0) as the shell
	var flap_nodes: Array = []
	for f in flaps:
		var fmi := MeshInstance3D.new()
		fmi.name = "Flap_%d" % flap_nodes.size()
		fmi.mesh = (f["builder"] as PaperKit.Builder).mesh(true)
		fmi.material_override = mat
		fmi.position = f["pos"]
		body.add_child(fmi)
		flap_nodes.append(fmi)
	var gold: bool = car.get("gold_wheels", false)
	var wheel_mesh := _wheel_mesh(Color("#d9b24a") if gold else acc, wr, float(P.get("ww", 0.42 if style in ["buggy", "truck", "suv"] else 0.3)), style)
	var wheel_lod_mesh: ArrayMesh = _lod_mesh(wheel_mesh, LOD_WHEEL_MIN_AREA) if lod_enabled and not keep_detail else null
	var open_wheels := has_open_wheels(String(car["style"]))
	var wheels: Array = []
	var wx := W * 0.5 - 0.1 + (0.2 if style == "buggy" else float(P.get("axle_extra", 0.0)))
	var wz := L * 0.5 - 0.8
	for p in [Vector3(wx, wr, wz), Vector3(-wx, wr, wz), Vector3(wx, wr, -wz), Vector3(-wx, wr, -wz)]:
		var steer := Node3D.new()
		steer.position = p
		var spin := Node3D.new()
		steer.add_child(spin)
		var wmi := MeshInstance3D.new()
		wmi.mesh = wheel_mesh
		wmi.material_override = mat
		if p.x < 0.0:
			wmi.rotation.y = PI
		spin.add_child(wmi)
		var cmi := MeshInstance3D.new()
		cmi.mesh = _caliper_mesh(wr, float(P.get("ww", 0.42 if style in ["buggy", "truck", "suv"] else 0.3)))
		cmi.material_override = mat
		cmi.rotation.y = wmi.rotation.y
		steer.add_child(cmi)
		if _has_tyre_text(car):
			_tyre_logo(spin, signf(p.x), (float(P.get("ww", 0.42 if style in ["buggy", "truck", "suv"] else 0.3))) * 0.51, wr)
		if wheel_lod_mesh != null:
			wmi.visibility_range_end = LOD_DISTANCE
			var wlod := MeshInstance3D.new()
			wlod.mesh = wheel_lod_mesh
			wlod.material_override = mat
			wlod.rotation = wmi.rotation
			wlod.visibility_range_begin = LOD_DISTANCE
			_match_bounds(wmi, wlod)
			spin.add_child(wlod)
		if open_wheels:
			var bound := wheel_mesh.get_aabb()
			_add_inner_wheel(steer, spin, bound.size.x * .5, bound.size.y * .5, mat, car["style"] == "buggy")
		root.add_child(steer)
		wheels.append(steer)
	# Driver's eyes: left seat, just behind the windscreen base, below the roof line.
	var head := Vector3(0.36, top_y + cab_h * 0.55, _seat_z(P))
	if style in ["buggy", "scorpion", "sandrail"]:
		head = Vector3(0.0, y0 + 1.0, 0.0)
	return {"root": root, "body": body, "wheels": wheels, "length": L, "width": W, "wheel_r": wr, "head": head,
		"lamp": Vector3(0, y0 + float(P["nose"]) * 0.7, L * 0.5 + 0.1), "exhaust": Vector3(-W * 0.29, y0 + 0.03, -L * 0.5 - 0.12), "style": style, "beam_mounts": beams, "rear_lenses": rear_lenses, "detach": detach, "glazing": panes, "flaps": flap_nodes, "fans": Concepts.fan_rotors(body, style, mat)}


static var _glass: ShaderMaterial

static func _glass_material() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = preload("res://shaders/vehicle_glass.gdshader")
	return _glass


static func _grille(b: PaperKit.Builder, kind: String, g: Transform3D, W: float, ink: Color) -> void:
	var chrome := Color("#c9c4b9")
	var dim := Color("#78746d")
	match kind:
		"oval":
			b.card(PaperKit.circle(0.13, 0, 0, 14), g, chrome, {"thick": 0.024})
			b.card(PaperKit.circle(0.10, 0, 0, 14), g.translated_local(Vector3.BACK * 0.014), ink, {"thick": 0.008, "edge": 0.0, "lip": 0.0})
			for k in 5:
				b.box(Vector3(0, (k - 2) * 0.034, 0.024), Vector3(0.17, 0.008, 0.008), g, dim)
		"kidney":
			for sx: float in [-1.0, 1.0]:
				var kc := g.translated_local(Vector3(sx * 0.075, 0, 0))
				b.card(PaperKit.rrect(0.12, 0.17, 0.05, 0, 0), kc, chrome, {"thick": 0.024})
				b.card(PaperKit.rrect(0.095, 0.145, 0.04, 0, 0), kc.translated_local(Vector3.BACK * 0.014), ink, {"thick": 0.008, "edge": 0.0, "lip": 0.0})
				for k in 3:
					b.box(Vector3((k - 1) * 0.03, 0, 0.022), Vector3(0.007, 0.13, 0.007), kc, dim)
		"shield":
			var shield := PackedVector2Array([Vector2(-0.19, 0.07), Vector2(0.19, 0.07), Vector2(0.15, -0.09), Vector2(-0.15, -0.09)])
			b.card(shield, g, chrome, {"thick": 0.024})
			var inner := PackedVector2Array([Vector2(-0.165, 0.055), Vector2(0.165, 0.055), Vector2(0.13, -0.075), Vector2(-0.13, -0.075)])
			b.card(inner, g.translated_local(Vector3.BACK * 0.014), ink, {"thick": 0.008, "edge": 0.0, "lip": 0.0})
			for k in 4:
				b.box(Vector3(0, 0.035 - k * 0.032, 0.022), Vector3(0.27 - k * 0.02, 0.008, 0.008), g, dim)
		"mesh":
			b.card(PaperKit.rrect(W * 0.46, 0.15, 0.03, 0, -0.02), g, ink, {"thick": 0.02})
			for k in 4:
				b.box(Vector3(0, -0.07 + k * 0.034, 0.016), Vector3(W * 0.42, 0.006, 0.006), g, dim)
			for k in 7:
				b.box(Vector3((k - 3) * W * 0.062, -0.02, 0.016), Vector3(0.006, 0.12, 0.006), g, dim)
		"bars":
			b.card(PaperKit.rrect(W * 0.46, 0.20, 0.025, 0, 0), g, chrome, {"thick": 0.03})
			b.card(PaperKit.rrect(W * 0.42, 0.16, 0.02, 0, 0), g.translated_local(Vector3.BACK * 0.018), ink, {"thick": 0.008, "edge": 0.0, "lip": 0.0})
			for k in 5:
				b.box(Vector3(0, (k - 2) * 0.034, 0.026), Vector3(W * 0.42, 0.012, 0.01), g, chrome)
		"slim":
			b.box(Vector3.ZERO, Vector3(W * 0.40, 0.06, 0.02), g, ink)
			b.box(Vector3(0, 0, 0.014), Vector3(W * 0.38, 0.012, 0.008), g, chrome)
		"none":
			b.box(Vector3(0, -0.05, 0), Vector3(W * 0.16, 0.035, 0.016), g, ink)
		_:
			b.box(Vector3.ZERO, Vector3(W * 0.30, 0.105, 0.022), g, ink)
			for slat in 3:
				b.box(Vector3(0, (slat - 1) * 0.030, 0.015), Vector3(W * 0.28, 0.009, 0.009), g, dim)


static func _bull_bar(b: PaperKit.Builder, W: float, y0: float, L: float, nose: float) -> void:
	var tube := Color("#2a2a2c")
	var I := Transform3D()
	var z := L * 0.5 + 0.20
	var top := y0 + nose + 0.20
	var low := y0 + 0.10
	var hw := W * 0.30
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(sx * hw, (low + top) * 0.5, z), Vector3(0.05, top - low, 0.05), I, tube)
		b.box(Vector3(sx * hw, top, z - 0.075), Vector3(0.05, 0.05, 0.16), I, tube)
		b.box(Vector3(sx * hw, low, z - 0.06), Vector3(0.05, 0.05, 0.14), I, tube)
	b.box(Vector3(0, top, z), Vector3(hw * 2.0 + 0.05, 0.05, 0.05), I, tube)
	b.box(Vector3(0, low, z), Vector3(hw * 2.0 + 0.05, 0.05, 0.05), I, tube)
	b.box(Vector3(0, (top + low) * 0.5, z), Vector3(0.04, top - low, 0.04), I, tube)
	b.box(Vector3(0, y0 + 0.04, z - 0.04), Vector3(W * 0.62, 0.05, 0.10), I, Color("#8c877d"))


static func _roof_rack(b: PaperKit.Builder, kind: String, P: Dictionary, roof_y: float, cw: float) -> void:
	var tube := Color("#2a2a2c")
	var I := Transform3D()
	var z1: float = float(P["cab_f"]) - float(P["rake"]) - 0.12
	var z0: float = float(P["cab_r"]) + float(P["back"]) + 0.12
	var hw := cw * (0.40 if kind != "light" else 0.34)
	var h := 0.075 if kind == "full" else 0.05
	var zc := (z0 + z1) * 0.5
	var zl := z1 - z0
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(sx * hw, roof_y + h, zc), Vector3(0.035, 0.035, zl), I, tube)
		for pz: float in [z0 + 0.05, zc, z1 - 0.05]:
			b.box(Vector3(sx * hw, roof_y + h * 0.5, pz), Vector3(0.03, h, 0.03), I, tube)
	var bars := 4 if kind == "full" else 3
	for k in bars:
		var bz := lerpf(z0 + 0.05, z1 - 0.05, float(k) / float(bars - 1))
		b.box(Vector3(0, roof_y + h, bz), Vector3(hw * 2.0, 0.03, 0.03), I, tube)
	if kind == "full":
		for k in 5:
			b.box(Vector3((k - 2) * hw * 0.4, roof_y + h, zc), Vector3(0.02, 0.02, zl), I, tube)
		var lay := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, roof_y + h + 0.03, z0 + zl * 0.28))
		b.card(PaperKit.circle(0.30, 0, 0, 14), lay, Color("#262424"), {"thick": 0.20, "lip": 0.0})
		b.card(PaperKit.circle(0.17, 0, 0, 12), lay.translated_local(Vector3(0, 0, 0.102)), Color("#9a948a"), {"thick": 0.004, "edge": 0.0, "lip": 0.0})
		b.box(Vector3(0, roof_y + h + 0.08, z1 - 0.28), Vector3(hw * 1.2, 0.15, 0.28), I, Color("#7a6c52"))


static func _cabin_outline(profile: Dictionary, sill: float) -> PackedVector2Array:
	var front: float = profile["cab_f"]
	var rear: float = profile["cab_r"]
	var roof := sill + float(profile["cab_h"])
	return PackedVector2Array([
		Vector2(rear, sill - 0.01), Vector2(front, sill - 0.01),
		Vector2(front - float(profile["rake"]), roof),
		Vector2(rear + float(profile["back"]), roof)
	])


static func _side_window(cabin: PackedVector2Array) -> PackedVector2Array:
	var center := Vector2((cabin[0].x + cabin[1].x) * 0.5, (cabin[0].y + cabin[2].y + 0.01) * 0.5)
	var outline := PackedVector2Array()
	for corner in cabin:
		outline.append(center + (corner - center) * Vector2(0.86, 0.70) + Vector2(0, 0.02))
	return outline


static func _windscreen_wipers(b: PaperKit.Builder, cabin: PackedVector2Array, width: float, color: Color) -> void:
	var up := Vector3(0, cabin[2].y - cabin[1].y, cabin[2].x - cabin[1].x)
	var axis := up.normalized()
	var frame := Transform3D(Basis(Vector3.RIGHT, axis, Vector3.RIGHT.cross(axis)), Vector3(0, cabin[1].y, cabin[1].x))
	for side: float in [-0.24, 0.24]:
		var blade := frame * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(width * side, up.length() * 0.13, 0.014))
		b.box(Vector3.ZERO, Vector3(width * 0.39, 0.024, 0.018), blade, color)


static func _body_taper(style: String) -> Vector2:
	return {
		"classic":Vector2(0.22,0.18), "stratos":Vector2(0.36,0.21), "groups":Vector2(0.31,0.10),
		"groupb_rwd":Vector2(0.23,0.08), "gt4":Vector2(0.24,0.15), "impreza":Vector2(0.18,0.10),
		"evo":Vector2(0.07,0.04), "rally1":Vector2(0.23,0.06), "rally2":Vector2(0.16,0.18),
		"wrc":Vector2(0.14,0.11), "mini":Vector2(0.15,0.11)
	}.get(style,Vector2.ZERO)


static func _fold_overhang(b: PaperKit.Builder, L: float, taper: Vector2) -> void:
	if taper != Vector2.ZERO:
		for i in b.v.size():
			var point: Vector3 = b.v[i]
			var tip := taper.x if point.z > 0 else taper.y
			var t := clampf((absf(point.z) - L*0.5 + 0.42) / 0.42, 0.0, 1.0)
			if t == 0:
				continue
			var width_scale := 1.0 - smoothstep(0.0, 1.0, t) * tip
			var slope := signf(point.z) * tip * 6.0 * t * (1.0-t) / 0.42
			var n: Vector3 = b.n[i]
			n.x /= width_scale
			n.z += n.x * point.x * slope
			b.n[i] = n.normalized()
			point.x *= width_scale
			b.v[i] = point


## Printed graphics share the same coordinates on procedural and baked exteriors.
static func livery_mesh(car: Dictionary, number: int) -> ArrayMesh:
	var style := str(car["style"])
	var b := PaperKit.Builder.new(21)
	var p := shape(style)
	var ink := Color("#2e2a28")
	if Concepts.handles(style):
		return Concepts.prints(car, number)
	if style == "buggy":
		var roof := Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -PI * 0.5),
			Vector3(0, float(p.ride) + 1.296, -0.24))
		_roof_number(b, roof, number, 0.36, ink)
		return b.mesh()
	var L: float = p.L
	var W: float = p.W
	var low: float = p.low
	var y0: float = p.ride
	var top_y := y0 + low
	var cab_h: float = p.cab_h
	var cab_r: float = p.cab_r
	var cab_f: float = p.cab_f
	var wzf := L * 0.5 - 0.8
	var arch_r: float = p.wr + 0.075
	var bon_end: float = L * 0.5 - p.bon
	var cw := W * 0.84
	var acc: Color = car["accent"]
	var stripe: Color = car["stripe"]
	var paint := str(car.get("paint", "sweep"))
	var lay := Basis(Vector3.RIGHT, -PI * 0.5)
	for xs: float in [1.0, -1.0]:
		var body_side := Transform3D(Basis(Vector3.UP, xs * PI * 0.5), Vector3(xs * (W * 0.5 + 0.012), 0, 0))
		# Livery stripe, door line, roundel with the number, sponsor patches.
		var span := wzf - arch_r
		var rise := low * 0.30 if paint == "sweep" else 0.0
		var flank := PackedVector2Array([Vector2(-span * xs, y0 + low * 0.28), Vector2(span * xs, y0 + low * 0.28 + rise),
			Vector2(span * xs, y0 + low * 0.48 + rise), Vector2(-span * xs, y0 + low * 0.43)])
		b.card(flank, body_side, stripe, {"thick": 0.008, "edge": 0.0, "lip": 0.0})
		if paint == "sweep":
			var upper := PackedVector2Array([flank[3], flank[2], flank[2] + Vector2(0, low * 0.05), flank[3] + Vector2(0, low * 0.05)])
			b.card(upper, body_side.translated_local(Vector3(0, 0, 0.006)), acc, {"thick": 0.005, "edge": 0.0, "lip": 0.0})
		# Keep the whole roundel on the door between the wheel arches.
		var dz := clampf((cab_r + cab_f) * .5, -span+.075+low*.25, minf(cab_f,span-.055)-low*.25-.025)

		b.card(PaperKit.circle(low * 0.25, -dz * xs, y0 + low * 0.62, 14), body_side * Transform3D(Basis(), Vector3(0, 0, 0.02)), PaperKit.CREAM, {"thick": 0.012, "edge": 0.02, "lip": 0.0})
		var roundel := body_side.translated_local(Vector3(-dz * xs, y0 + low * 0.62, 0.038))
		_print_number(b, number, roundel, low * 0.24, ink)
		var decal := body_side.translated_local(Vector3(span*.68*xs,y0+.098,.012))
		b.card(PaperKit.rect(.21,.045),decal,PaperKit.CREAM,{"thick":.004,"edge":0.,"lip":0.})
		b.box(Vector3(-.025,.022,.005),Vector3(.11,.012,.006),decal,acc)
	var plate_y: float = y0 + p.tail * 0.60
	var plate := Transform3D(Basis(Vector3.UP, PI), Vector3(0, plate_y, -L * 0.5 - 0.012))
	Trim.plate(b, plate, W * 0.246, car, number)
	# Lay the print against the folded bonnet, including the short Mini bonnet.
	var rear_z := maxf(bon_end, cab_f)
	var tip_z := L * 0.5 - 0.25
	var rear_y := lerpf(top_y, top_y - 0.04, (rear_z - bon_end) / (tip_z - bon_end)) + 0.006
	_bonnet_print(b, paint, acc, W, rear_z, tip_z, rear_y, top_y - 0.034)
	var roof_front: float = cab_f - p.rake
	var roof_rear: float = cab_r + p.back
	var roof_print := (roof_front - roof_rear) * 0.84
	if roof_print < 0.30:
		# Short-roof sports cars carry their overhead number on the bonnet.
		var bonnet_mid := (rear_z + tip_z) * 0.5
		var bonnet_y := (rear_y + top_y - 0.034) * 0.5 + 0.012
		var bonnet_face := Transform3D(Basis(Vector3.UP, PI) * lay,
			Vector3(-minf(0.27, W * 0.15), bonnet_y, bonnet_mid))
		_roof_number(b, bonnet_face, number, 0.27, ink)
		_fold_overhang(b, L, _body_taper(style))
		return b.mesh()
	var roof_center := Vector3(0, top_y + cab_h + Coachwork.ROOF_CROWN + 0.002, (roof_rear + roof_front) * 0.5)
	var roof_face := Transform3D(Basis(Vector3.UP, PI) * lay, roof_center)
	if paint == "twins":
		for x: float in [-0.125, 0.125]:
			b.card(PaperKit.rect(cw * 0.085, roof_print, cw * x, -roof_print * 0.5), roof_face,
				acc, {"thick": 0.0, "edge": 0.0, "lip": 0.0, "sides": false})
	else:
		b.card(PaperKit.rect(cw * 0.27, roof_print, 0, -roof_print * 0.5), roof_face,
			acc, {"thick": 0.0, "edge": 0.0, "lip": 0.0, "sides": false})
	_roof_number(b, roof_face.translated_local(Vector3(0, -roof_print * 0.12, 0)), number, minf(0.36, roof_print * 0.57), ink)
	_fold_overhang(b, L, _body_taper(style))
	return b.mesh()


static func _roof_number(b: PaperKit.Builder, face: Transform3D, number: int, height: float, ink: Color) -> void:
	b.card(PaperKit.rrect(0.52, height * 1.36, 0.038, 0, -height * 0.68),
		face.translated_local(Vector3(0, 0, 0.003)), PaperKit.CREAM,
		{"thick": 0.0, "edge": 0.0, "lip": 0.0, "sides": false})
	_print_number(b, number, face.translated_local(Vector3(0, 0, 0.008)), height, ink)


static func _bonnet_print(b: PaperKit.Builder, paint: String, acc: Color, width: float, rear_z: float, tip_z: float, rear_y: float, tip_y: float) -> void:
	var bands := [Vector2(-0.42, 0.42)] if paint == "safari" else [Vector2(-0.10, 0.10)]
	if paint == "twins":
		bands = [Vector2(0.13, 0.20), Vector2(0.225, 0.265)]
	for band: Vector2 in bands:
		b.quad(Vector3(width * band.x, rear_y, rear_z), Vector3(width * band.y, rear_y, rear_z),
			Vector3(width * band.y, tip_y, tip_z), Vector3(width * band.x, tip_y, tip_z), Vector3.UP, PaperKit.lin(acc))


## Cut-stencil numerals printed directly into the body mesh.
static func _print_number(b: PaperKit.Builder, number: int, face: Transform3D, height: float, ink: Color) -> void:
	var digits := str(absi(number))
	var masks := [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
	# Clockwise from the top, with the crossbar last.
	var centres := [Vector2(0, 0.45), Vector2(0.23, 0.23), Vector2(0.23, -0.23), Vector2(0, -0.45), Vector2(-0.23, -0.23), Vector2(-0.23, 0.23), Vector2.ZERO]
	for i in digits.length():
		var mask: int = masks[int(digits[i])]
		for k in centres.size():
			if (mask & (1 << k)) == 0:
				continue
			var h := Vector2(0.21, 0.055) if k in [0, 3, 6] else Vector2(0.055, 0.19)
			var c: Vector2 = centres[k] + Vector2((i - (digits.length() - 1) * 0.5) * 0.75, 0)
			var quad := PackedVector3Array()
			for sign_xy: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var pt := (c + sign_xy * h) * height
				quad.append(face * Vector3(pt.x, pt.y, 0))
			b.quad(quad[0], quad[1], quad[2], quad[3], face.basis.z, PaperKit.lin(ink))


## A wing plane in two parts: a fixed main plane and a separate rear flap behind a real slot, joined by hinge brackets. Each flap becomes
## its own mesh pivoting at the hinge line (see the "flaps" entry of build()'s result); Car tips it up under braking.
## a, bb = rear left and right, d, e = front right and left. slab() prints the face that its corners run round anticlockwise as seen
## from outside, so they are handed on mirrored: this way round the paint faces up and the bare card down.
static func _split_slab(b: PaperKit.Builder, flaps: Array, a: Vector3, bb: Vector3, d: Vector3, e: Vector3, thick: float, col: Color) -> void:
	var m1l := e.lerp(a, 0.60)
	var m1r := d.lerp(bb, 0.60)
	var m2l := e.lerp(a, 0.67)
	var m2r := d.lerp(bb, 0.67)
	b.slab(m1r, m1l, e, d, thick, col)
	var hinge := (m2l + m2r) * 0.5
	var fb := PaperKit.Builder.new(70 + flaps.size())
	fb.slab(bb - hinge, a - hinge, m2l - hinge, m2r - hinge, thick * 0.8, col.lightened(0.07))
	flaps.append({"pos": hinge, "builder": fb})
	var gap_mid_l := (m1l + m2l) * 0.5
	var gap_mid_r := (m1r + m2r) * 0.5
	for t: float in [0.06, 0.5, 0.94]:
		b.box(gap_mid_l.lerp(gap_mid_r, t), Vector3(0.035, thick + 0.03, 0.075), Transform3D(), Color("#2e2a28"))


static func _wing(b: PaperKit.Builder, P: Dictionary, L: float, W: float, top_y: float, cab_h: float, cab_r: float, acc: Color, ink: Color, flaps: Array) -> void:
	var wing: String = P["wing"]
	var y0: float = P["ride"]
	var tail_top := y0 + float(P["tail"])
	match wing:
		"none":
			return
		"twin_roof":
			var rz := cab_r + float(P["back"])
			var ry := top_y + cab_h
			for flank: float in [-1, 1]:
				b.prism(PackedVector2Array([Vector2(-0.65,-0.12),Vector2(-0.68,0.19),Vector2(-0.48,0.22),Vector2(0.10,0.02),Vector2(0.08,-0.09)]),
					flank*W*0.42-0.025,flank*W*0.42+0.025,Transform3D(Basis(),Vector3(0,ry,rz)),ink)
			for layer in 2:
				var wy := ry - 0.055 + layer * 0.185
				var aft := rz - 0.47 - layer * 0.16
				_split_slab(b,flaps,Vector3(-W*0.45,wy,aft),Vector3(W*0.45,wy,aft),Vector3(W*0.43,wy+0.045,aft+0.29),Vector3(-W*0.43,wy+0.045,aft+0.29),0.035,acc if layer else ink)
			return
		"roof_big":
			var rz := cab_r + float(P["back"])
			var ry := top_y + cab_h
			for side: float in [-1.0, 1.0]:
				b.prism(PackedVector2Array([Vector2(-0.53, -0.14), Vector2(-0.60, 0.16),
					Vector2(-0.20, 0.18), Vector2(-0.10, -0.03)]),
					side * W * 0.35 - 0.024, side * W * 0.35 + 0.024, Transform3D(Basis(), Vector3(0, ry, rz)), ink)
			_split_slab(b, flaps, Vector3(-W * 0.46, ry + 0.15, rz - 0.63), Vector3(W * 0.46, ry + 0.15, rz - 0.63),
				Vector3(W * 0.42, ry + 0.21, rz - 0.20), Vector3(-W * 0.42, ry + 0.21, rz - 0.20), 0.05, acc)
			return
		"roof":
			# Spoiler off the back of the roof (hatchbacks).
			var rz := cab_r + float(P["back"])
			var ry := top_y + cab_h
			_split_slab(b, flaps, Vector3(-W * 0.4, ry - 0.08, rz - 0.45), Vector3(W * 0.4, ry - 0.08, rz - 0.45),
				Vector3(W * 0.4, ry, rz + 0.05), Vector3(-W * 0.4, ry, rz + 0.05), 0.05, acc)
			return
		"boot":
			var bz := -L * 0.5 + 0.25
			_split_slab(b, flaps, Vector3(-W * 0.42, tail_top + 0.12, bz - 0.15), Vector3(W * 0.42, tail_top + 0.12, bz - 0.15), Vector3(W * 0.42, tail_top + 0.16, bz + 0.2), Vector3(-W * 0.42, tail_top + 0.16, bz + 0.2), 0.05, acc)
			return
	var wy: float = top_y + {"small": 0.25, "big": 0.42, "huge": 0.58, "boot_high": 0.42}.get(wing, 0.4)
	var wz := -L * 0.5 + 0.28
	var span: float = W * (0.9 if wing == "small" else 1.02)
	for xs in [-0.45, 0.45]:
		var pb := Vector3(xs * span, y0 + float(P["tail"]) - 0.05, wz)
		b.box(Vector3(pb.x, (pb.y + wy) * 0.5, wz), Vector3(0.07, wy - pb.y, 0.18), Transform3D(), ink)
	var chord: float = {"small": 0.38, "big": 0.5, "huge": 0.66, "boot_high": 0.45}.get(wing, 0.45)
	_split_slab(b, flaps, Vector3(-span * 0.5, wy, wz - chord * 0.5), Vector3(span * 0.5, wy, wz - chord * 0.5), Vector3(span * 0.5, wy + 0.08, wz + chord * 0.5), Vector3(-span * 0.5, wy + 0.08, wz + chord * 0.5), 0.05, acc)
	if wing == "huge" or wing == "big":
		for xs in [-0.5, 0.5]:
			b.card(PaperKit.rrect(chord * 1.15, 0.34, 0.05, 0, wy - 0.12), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(xs * span, 0, wz)), acc.darkened(0.2), {"thick": 0.03, "edge": 0.02, "lip": 0.0})


## Dune buggy: floor pan, tube roll cage, seat, rear engine, nose panel, spare wheel and a whip flag.
static func _buggy(b: PaperKit.Builder, P: Dictionary, body_c: Color, acc: Color, stripe: Color) -> void:
	var L: float = P["L"]
	var W: float = P["W"]
	var y0: float = P["ride"]
	var ink := Color("#2e2a28")
	var I := Transform3D()
	b.box(Vector3(0, y0 + 0.08, 0), Vector3(W * 0.53, 0.10, L * 0.77), I, ink)
	var tube := func(a: Vector3, end: Vector3) -> void:
		Coachwork.rod(b,a,end,.043,body_c)
	var top := y0 + 1.25
	for xs in [-1.0, 1.0]:
		var x = xs * W * 0.33
		tube.call(Vector3(x, y0 + 0.15, 0.55), Vector3(x * 0.85, top, 0.15))
		tube.call(Vector3(x * 0.85, top, 0.15), Vector3(x * 0.85, top, -0.55))
		tube.call(Vector3(x * 0.85, top, -0.55), Vector3(x, y0 + 0.15, -0.9))
		tube.call(Vector3(x, y0 + 0.15, 0.55), Vector3(x, y0 + 0.15, L * 0.45))
	tube.call(Vector3(-W * 0.28, top, 0.15), Vector3(W * 0.28, top, 0.15))
	tube.call(Vector3(-W * 0.28, top, -0.55), Vector3(W * 0.28, top, -0.55))
	# Nose panel, seat, engine, roof panel.
	var nose := Vector3(0,y0+.20,L*.48)
	var scuttle := Vector3(0,y0+.49,.60)
	for side: float in [-1,1]:
		var edge := Vector3.RIGHT*side
		var tip := nose+edge*W*.15
		var rail := scuttle+edge*W*.29
		Coachwork.panel(b,nose,scuttle,rail,tip,Vector3.UP,body_c)
		Coachwork.panel(b,tip,rail,rail+edge*.088-Vector3.UP*.115,tip+edge*.06-Vector3.UP*.085,edge+Vector3.UP,body_c.darkened(.17))
		tube.call(tip-Vector3.UP*.075,rail-Vector3.UP*.13)
		var mount := Vector3(side*W*.22,y0+.42,L*.48+.04)
		Coachwork.rod(b,tip-Vector3.UP*.075,mount,.025,ink)
		Coachwork.reflector(b,mount,.098,.098)
	Coachwork.buggy_frame(b,P,body_c,stripe)
	b.box(Vector3(0, y0 + 0.4, -1.15), Vector3(0.8, 0.5, 0.7), I, Color("#8a8a8a"), Color("#6a6a6a"))
	b.slab(Vector3(-W * 0.3, top + 0.04, 0.2), Vector3(W * 0.3, top + 0.04, 0.2), Vector3(W * 0.3, top + 0.04, -0.6), Vector3(-W * 0.3, top + 0.04, -0.6), 0.04, stripe)
	var spare := Transform3D(Basis(Vector3.UP, PI), Vector3(0, y0 + 0.72, -1.49))
	_spare_wheel(b, spare, float(P["wr"]) * 0.88, acc)
	# Webbing over the open seat and cooling fins on the exposed engine.
	for k in 4:
		b.box(Vector3(0, y0 + 0.66, -0.94 - k * 0.14), Vector3(0.68, 0.05, 0.05), I, ink)
	# Braced rear shock towers on the exposed frame.
	for flank: float in [-1.0, 1.0]:
		b.box(Vector3(flank * 0.34, y0 + 0.60, -0.86), Vector3(0.14, 0.10, 0.15), I, acc)
	# Whip flag.
	b.box(Vector3(W * 0.3, top + 0.32, -0.6), Vector3(0.016, 0.64, 0.016), I, ink)
	b.card(PackedVector2Array([Vector2(0, 0), Vector2(0.27, 0.08), Vector2(0, 0.15)]), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(W * 0.3, top + 0.49, -0.6)), Color("#e8b04a"), {"thick": 0.01, "edge": 0.0, "lip": 0.0})


## Trophy truck: an open bed with sides behind the cab and a spare wheel.
static func _truck_bed(b: PaperKit.Builder, P: Dictionary, body_c: Color, acc: Color) -> void:
	var L: float = P["L"]
	var W: float = P["W"]
	var top_y: float = float(P["ride"]) + float(P["low"])
	var cab_z: float = P["cab_z"]
	var cab_l: float = P["cab_l"]
	var bed_front := cab_z - cab_l * 0.5
	var bed_len := bed_front + L * 0.5
	for xs in [1.0, -1.0]:
		b.box(Vector3(xs * W * 0.45, top_y + 0.2, bed_front - bed_len * 0.5), Vector3(0.1, 0.4, bed_len), Transform3D(), body_c.darkened(0.08))
	b.box(Vector3(0, top_y + 0.2, -L * 0.5 + 0.05), Vector3(W * 0.9, 0.4, 0.1), Transform3D(), body_c.darkened(0.08))
	# Seat the spare on the bed with its straps facing up.
	var spare := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, top_y + 0.12, bed_front - bed_len * 0.5))
	_spare_wheel(b, spare, float(P["wr"]), acc)


static func _spare_wheel(b: PaperKit.Builder, mount: Transform3D, radius: float, hub: Color) -> void:
	b.card(PaperKit.circle(radius, 0, 0, 12), mount, Color("#302b28"), {"thick": 0.24, "edge": 0.04, "lip": 0.02})
	b.card(PaperKit.circle(radius * 0.51, 0, 0, 10), mount.translated_local(Vector3(0, 0, 0.13)), hub, {"thick": 0.015, "edge": 0.02, "lip": 0.02})
	for tilt: float in [-0.56, 0.56]:
		var strap := mount * Transform3D(Basis(Vector3.BACK, tilt), Vector3(0, 0, 0.145))
		b.box(Vector3.ZERO, Vector3(0.05, radius * 1.94, 0.016), strap, PaperKit.KRAFT)


static func has_open_wheels(style: String) -> bool:
	return style == "buggy" or Concepts.handles(style)


## The cabin sees the inboard barrel, brake rotor and hub. The caliper follows
## suspension and steering while the rotor and rim spin with the tyre.
static func _add_inner_wheel(steer: Node3D, spin: Node3D, half_width: float, radius: float, mat: Material, shallow_hub: bool) -> void:
	var inward := -signf(steer.position.x)
	var face := Transform3D(Basis(Vector3.UP, inward * PI * .5), Vector3(inward * half_width * (.96 if shallow_hub else .88), 0, 0))
	var b := PaperKit.Builder.new()
	var lip := PaperKit.lin(Color("#a4aaae"))
	var barrel := PaperKit.lin(Color("#464c51"))
	for segment in 24:
		var u := Vector2.from_angle(TAU * segment / 24.0) * radius
		var v := Vector2.from_angle(TAU * (segment + 1) / 24.0) * radius
		b.quad(face * Vector3(u.x * .65, u.y * .65, 0), face * Vector3(v.x * .65, v.y * .65, 0),
			face * Vector3(v.x * .57, v.y * .57, 0), face * Vector3(u.x * .57, u.y * .57, 0), Vector3.RIGHT * inward, lip)
		b.quad(face * Vector3(u.x * .57, u.y * .57, 0), face * Vector3(v.x * .57, v.y * .57, 0),
			face * Vector3(v.x * .57, v.y * .57, -.09), face * Vector3(u.x * .57, u.y * .57, -.09), face.basis * Vector3(-u.x-v.x, -u.y-v.y, 0).normalized(), barrel)
	# The Sandhopper's wide open barrel needs a shallow backing hub. It
	# closes the sightline through the tyre around the real brake disc.
	var disc := face.translated_local(Vector3.FORWARD * (.012 if shallow_hub else .030))
	if shallow_hub:
		b.card(PaperKit.circle(radius * .60, 0, 0, 26), face.translated_local(Vector3.FORWARD * .051),
			Color("#616970"), {"thick": .019, "edge": .004, "lip": 0.0})
	b.card(PaperKit.circle(radius * (.515 if shallow_hub else .49), 0, 0, 24),
		disc, Color("#adb4b6") if shallow_hub else Color("#93999c"), {"thick": .016, "lip": 0.0})
	b.card(PaperKit.circle(radius * .22, 0, 0, 12), disc.translated_local(Vector3.BACK * .014), Color("#3e454c"), {"thick": .017, "lip": 0.0})
	for lug in 5:
		var at := Vector2.from_angle(TAU * lug / 5.0) * radius * .15
		b.card(PaperKit.circle(radius * .027, at.x, at.y, 6), disc.translated_local(Vector3.BACK * .026), Color("#c4c0b4"), {"thick": .009, "lip": 0.0})
	var hub := MeshInstance3D.new()
	hub.mesh = b.mesh()
	hub.material_override = mat
	spin.add_child(hub)
	var clamp_builder := PaperKit.Builder.new()
	clamp_builder.box(Vector3(radius * .38, radius * .16, .018), Vector3(radius * .19, radius * .25, .055), disc, Color("#a54233"))
	var caliper := MeshInstance3D.new()
	caliper.mesh = clamp_builder.mesh()
	caliper.material_override = mat
	steer.add_child(caliper)


## The cars print "Polymorphic Studio" in cream lettering around their tyre sidewalls (Blender-baked ring texture).
static func _has_tyre_text(car: Dictionary) -> bool:
	return not str(car.get("id", "")).is_empty()


static var _tyre_text_mat: StandardMaterial3D


static func _tyre_logo(spin: Node3D, outward: float, half_width: float, r: float) -> void:
	if _tyre_text_mat == null:
		_tyre_text_mat = StandardMaterial3D.new()
		_tyre_text_mat.albedo_texture = preload("res://assets/textures/tyre_text.png")
		_tyre_text_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_tyre_text_mat.alpha_scissor_threshold = 0.45
		_tyre_text_mat.roughness = 1.0
		_tyre_text_mat.metallic_specular = 0.0
		_tyre_text_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var q := QuadMesh.new()
	q.size = Vector2(r * 2.0, r * 2.0)
	var logo := MeshInstance3D.new()
	logo.mesh = q
	logo.material_override = _tyre_text_mat
	logo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	logo.rotation.y = PI * 0.5 * outward
	logo.position = Vector3(outward * (half_width + 0.004), 0.0, 0.0)
	spin.add_child(logo)


## Tread pattern for the stage's surface: tarmac, gravel or snow (set by Stage before the cars are built).
static var tyre_kind := "tarmac"


## The brake caliper is fixed to the hub carrier, so it must not turn with the wheel: it is its own mesh, a child of the steering node.
static func _caliper_mesh(r: float, width: float) -> ArrayMesh:
	var cb := PaperKit.Builder.new(5)
	var cface := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO).translated_local(Vector3.BACK * (width * 0.5 + 0.008))
	cb.card(PaperKit.rrect(r * 0.2, r * 0.46, 0.02, r * 0.4, r * 0.12), cface.translated_local(Vector3.FORWARD * 0.045), Color("#c8553d"), {"thick": 0.03, "edge": 0.0, "lip": 0.0})
	return cb.mesh()


static func _wheel_mesh(hub: Color, r: float, width: float, style: String) -> ArrayMesh:
	var b := PaperKit.Builder.new(5)
	# Fold a rounded shoulder into each sidewall. The centre tread and the
	# two shoulder facets shade separately as the wheel turns.
	var side := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	var tyre := Color("#302d2b")
	var offroad := style in ["buggy","truck","suv","patrol","scorpion","sandrail"]
	var segments := 26 if offroad else 32
	var tyre_mesh: ArrayMesh = PropLib.mesh("tyre_" + ("gravel" if style in ["scorpion", "sandrail"] else tyre_kind))
	if tyre_mesh != null:
		# Blender-built tyre (tread, shoulders, sidewall lettering) for this stage's surface.
		b.add_mesh(tyre_mesh, Transform3D(Basis.from_scale(Vector3(width, r, r)), Vector3.ZERO))
	else:
		for i in segments:
			var start := TAU * i / float(segments)
			var end := TAU * (i + 1) / float(segments)
			var u := Vector3(0, sin(start), cos(start))
			var v := Vector3(0, sin(end), cos(end))
			var radial := (u + v).normalized()
			var shoulder := Vector3.RIGHT * width * 0.32
			b.quad(u*r - shoulder, v*r - shoulder, v*r + shoulder, u*r + shoulder, radial, PaperKit.lin(tyre.lightened(0.04)))
			for sign_x: float in [-1.0, 1.0]:
				var face := Vector3.RIGHT * sign_x * width * 0.5
				b.quad(u*r*0.88+face,v*r*0.88+face,v*r*0.62+face,u*r*0.62+face,Vector3.RIGHT*sign_x,PaperKit.lin(tyre))
				b.quad(u*r*0.62+face,v*r*0.62+face,v*r*0.62,u*r*0.62,-radial,PaperKit.lin(tyre.lightened(0.13)))
				b.quad(u*r + shoulder*sign_x, v*r + shoulder*sign_x, v*r*0.88 + face, u*r*0.88 + face,
					(radial + Vector3.RIGHT * sign_x).normalized(), PaperKit.lin(tyre))
			# Stagger the two rows of tread blocks so the grooves cross the centreline.
			for sx: float in [-1,1]:
				var lug_angle := start+sx*.018
				var tangent := Vector3(0,cos(lug_angle),-sin(lug_angle))
				var dir := Vector3(0,sin(lug_angle),cos(lug_angle))
				var tread := Transform3D(Basis(Vector3.RIGHT,tangent,dir)*Basis(Vector3.BACK,sx*.34),dir*(r+.002)+Vector3.RIGHT*sx*width*.24)
				b.box(Vector3.ZERO,Vector3(width*.45,r*(.14 if offroad else .068),.023 if offroad else .009),tread,tyre.lightened(.13 if offroad else .07))
	var steel := style in ["classic","mini","escort","estate","suv","truck"]
	var open := style in ["stratos","groups","gt4","evo","rally1","wrc","buggy"]
	var face := side.translated_local(Vector3.BACK*(width*0.5+0.008))
	var rim_color := Color("#b0aba3") if steel else hub.lerp(Color("#a3a3a0"),0.3)
	var depth := 0.032 if steel else 0.016
	var backplate := face.translated_local(Vector3.FORWARD*0.061 if open else Vector3.BACK*0.003)
	# Behind the wheel face: a brake disc with a coloured caliper, seen through the openings in the wheel.
	var disc_face := face.translated_local(Vector3.FORWARD * 0.075)
	b.card(PaperKit.circle(r * 0.52, 0, 0, 18), disc_face, Color("#8d9298"), {"thick": 0.012, "lip": 0.0})
	b.card(PaperKit.circle(r * 0.40, 0, 0, 16), disc_face.translated_local(Vector3.BACK * 0.014), Color("#5a5d62"), {"thick": 0.006, "edge": 0.0, "lip": 0.0})
	if style=="classic":
		for k in 20:
			var dir := Vector2.from_angle(TAU*k/20.)
			for offset: float in [-.29,.29]:
				var outer := dir.rotated(offset)*r*.57
				Coachwork.rod(b,face*Vector3(dir.x*r*.13,dir.y*r*.13,.028),face*Vector3(outer.x,outer.y,.009),.006,rim_color)
	elif open:
		b.card(PaperKit.circle(r*0.43,0,0,16),backplate,Color("#716f69"),{"thick":0.014,"lip":0.0})
	else:
		# Steel and plain wheels: an outer ring and five broad spokes, with open gaps between them.
		for k in 16:
			var u0 := Vector2.from_angle(k*TAU/16)
			var v0 := Vector2.from_angle((k+1)*TAU/16)
			b.quad(face*Vector3(u0.x*r*0.64,u0.y*r*0.64,0.004), face*Vector3(v0.x*r*0.64,v0.y*r*0.64,0.004),
				face*Vector3(v0.x*r*0.46,v0.y*r*0.46,0.004), face*Vector3(u0.x*r*0.46,u0.y*r*0.46,0.004), Vector3.RIGHT, PaperKit.lin(rim_color.darkened(0.18)))
		for k in 5:
			var dir5 := Vector2.from_angle(k*TAU/5 + 0.3)
			var tan5 := dir5.orthogonal()
			var sp5 := PackedVector2Array([dir5*r*0.1 - tan5*r*0.07, dir5*r*0.52 - tan5*r*0.055, dir5*r*0.52 + tan5*r*0.055, dir5*r*0.1 + tan5*r*0.07])
			b.card(sp5, face.translated_local(Vector3.BACK*0.006), rim_color.darkened(0.1), {"thick": 0.012, "edge": 0.0, "lip": 0.0})
	for k in 16:
		var u := Vector2.from_angle(k*TAU/16)
		var v := Vector2.from_angle((k+1)*TAU/16)
		var a := face*Vector3(u.x*r*0.64,u.y*r*0.64,depth)
		var c := face*Vector3(v.x*r*0.64,v.y*r*0.64,depth)
		var d := face*Vector3(v.x*r*0.54,v.y*r*0.54,0.009)
		var e := face*Vector3(u.x*r*0.54,u.y*r*0.54,0.009)
		b.quad(a,c,d,e,Vector3.RIGHT,PaperKit.lin(rim_color.lightened(0.15)))
	if open:
		for k in 6:
			var dir := Vector2.from_angle(k*TAU/6)
			var tip := dir*r*0.55
			var tangent := dir.orthogonal()*r
			var spoke := PackedVector2Array([dir*r*0.14-tangent*0.08,tip-tangent*0.04,tip+tangent*0.08,dir*r*0.14+tangent*0.08])
			b.card(spoke,face.translated_local(Vector3.BACK*0.014),rim_color,{"thick":0.014,"edge":0.0,"lip":0.0})
	b.card(PaperKit.circle(r*0.22,0,0,10),face.translated_local(Vector3.BACK*0.020),rim_color.lightened(0.12),{"thick":0.014,"lip":0.0})
	for k in 5:
		var lug := Vector2.from_angle(k*TAU/5)*r*0.15
		b.card(PaperKit.circle(r*0.034,lug.x,lug.y,6),face.translated_local(Vector3.BACK*0.033),tyre,{"thick":0.009,"lip":0.0})
	if style in ["scorpion", "sandrail"]:
		var bead_face := Transform3D(Basis(Vector3.UP,PI*.5),Vector3(width*.52,0,0))
		b.card(PaperKit.circle(r*.62,0,0,48),bead_face,hub,{"thick":.018,"edge":.008,"lip":0.})
		for j in 20:
			var a := TAU*j/20.
			b.card(PaperKit.circle(.016,cos(a)*r*.57,sin(a)*r*.57,8),bead_face.translated_local(Vector3(0,0,.015)),Color("#babec1"),{"thick":.012,"edge":0.,"lip":0.})
		for j in 28:
			for side_x: float in [-1,1]:
				var a := TAU*(j+side_x*.20)/28.
				var xf := Transform3D(Basis(Vector3.RIGHT,a),Vector3(side_x*width*.24,cos(a)*r,sin(a)*r))
				b.box(Vector3.ZERO,Vector3(width*.47,.065,.11),xf,Color("#252729"))
	return b.mesh(true)


# One shared, opaque mesh per body style. Local origin is the helmet centre.
static var _occupants := {}


## The centre of the driver's helmet as seen from outside. The seat and the wheel are built around it (see cabin.gd).
static func seat_place(style: String, eye: Vector3) -> Vector3:
	if style.begins_with("concept_"):
		return Vector3(.12, eye.y - .045, eye.z)
	if style in ["buggy", "sandrail", "scorpion"]:
		return eye + Vector3(.22 if style == "buggy" else 0., -.125, -.16)
	match style:
		"berlinette":   # the pointed apex cabin is low: seat the driver lower so the helmet stays under the glass
			return Vector3(.31, eye.y - .1, eye.z + .08)
		"beetle":   # the Scarab's low cabin: driver and seat sit lower so they stay inside the glass from outside
			return Vector3(.31, eye.y - .09, eye.z)
	# Fastbacks slope down right behind the helmet: move the crew forward, then lower, until it is under the rear glass.
	var p := shape(style)
	var behind: float = eye.z - .10 - float(p.cab_r)
	var glass: float = float(p.ride) + float(p.low) + float(p.cab) * clampf(behind / float(p.back), 0., 1.)
	var over := maxf(0., eye.y + .17 - glass)
	return Vector3(.31, eye.y - clampf(over - .06, 0., .09), eye.z + minf(over, .08))


static func exterior_cabin(style: String, eye: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "ExteriorCabin"
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = LOD_DISTANCE
	node.visibility_range_end_margin = 3.0
	var prototype := style.begins_with("concept_")
	var buggy := style in ["buggy", "sandrail", "scorpion"]
	node.position = seat_place(style, eye)
	if not _occupants.has(style):
		_occupants[style] = _driver_mesh(node.position, buggy, prototype)
	node.mesh = _occupants[style]
	return node


static func _driver_mesh(origin: Vector3, buggy: bool, prototype: bool) -> ArrayMesh:
	var b := PaperKit.Builder.new(58)
	var charcoal := Color("#242832")
	var suit := Color("#394450")
	var shell := Color("#e3dccc")
	var belt := Color("#bf472c")
	var visor := Color("#14242f")
	var identity := Transform3D.IDENTITY
	# Folded helmet shell, smoked visor and crown.
	var rings := [Vector3(.108,-.147,.124), Vector3(.144,-.068,.165),
		Vector3(.149,.037,.166), Vector3(.123,.111,.137), Vector3(.065,.141,.071)]
	var cap := Vector3(0,.152,0)
	for i in 10:
		var r := Vector3(sin((i-.5)*TAU/10.),0,cos((i-.5)*TAU/10.))
		var t := Vector3(sin((i+.5)*TAU/10.),0,cos((i+.5)*TAU/10.))
		for j in 4:
			var low: Vector3 = rings[j]
			var high: Vector3 = rings[j+1]
			var tint := visor if j == 1 and r.z+t.z > 0.1 else shell
			if j == 1 and r.z+t.z < -.1:
				tint = Color("#994328")
			Coachwork.panel(b, r*low+Vector3.UP*low.y, t*low+Vector3.UP*low.y,
				t*high+Vector3.UP*high.y, r*high+Vector3.UP*high.y, r+t, tint)
		var top: Vector3 = rings[4]
		var c := PaperKit.lin(shell)
		b.tri3(r*top+Vector3.UP*top.y,t*top+Vector3.UP*top.y,cap,Vector3.UP,c,c,c)
	# Closed cars have their seat, dash and wheel in the body (cabin.gd); the open ones get a bucket and fascia here.
	var closed := not buggy and not prototype
	if not closed:
		b.box(Vector3(0,-.315,-.177),Vector3(.445,.54,.08),identity,charcoal)
		b.box(Vector3(0,-.055,-.19),Vector3(.255,.22,.085),identity,charcoal)
	b.box(Vector3(0,-.359,0),Vector3(.385,.455,.248),identity,suit)
	var hub := Vector3(0,-.213,.32) if prototype else Vector3(0,-.30,.405)
	if prototype:
		b.box(Vector3(-origin.x,.596-origin.y,.445),Vector3(.73,.116,.18),identity,charcoal)
	elif buggy:
		b.box(Vector3(-origin.x,-.368,.575),Vector3(.68,.155,.155),identity,charcoal)
	if not closed:
		b.box(hub,Vector3(.285,.047,.049),identity,charcoal)
	for side: float in [-1.,1.]:
		b.box(Vector3(side*.102,-.32,.13),Vector3(.058,.364,.016),identity,belt)
		var shoulder := Vector3(side*.182,-.187,.037)
		var elbow := Vector3(side*.238,-.29 if prototype else -.401,.18)
		var hand := hub + Vector3(side*.143,.024,0)
		Coachwork.rod(b,shoulder,elbow,.068,suit)
		Coachwork.rod(b,elbow,hand,.055,suit)
		b.box(hand,Vector3(.083,.098,.086),identity,Color("#706e66"))
		if buggy:
			Coachwork.rod(b,Vector3(side*.11,-.56,0),Vector3(side*.115,-.51,.43),.096,charcoal)
		elif closed:
			Coachwork.rod(b,Vector3(side*.10,-.52,.02),Vector3(side*.115,-.47,.40),.080,suit)
	if closed:
		return b.mesh()
	for i in 10:
		var a := Vector2.from_angle(i*TAU/10.)
		var d := Vector2.from_angle((i+1)*TAU/10.)
		var u := Vector3(a.x,a.y,-.24*a.y)
		var v := Vector3(d.x,d.y,-.24*d.y)
		Coachwork.panel(b,hub+u*.135,hub+v*.135,hub+v*.16,hub+u*.16,Vector3.BACK,charcoal)
	return b.mesh()


## Retain the real bodywork forward of the windscreen, including paint, vents and dents.
static func cockpit_nose(shell: Mesh, scuttle: float) -> ArrayMesh:
	return nose_builder(shell.surface_get_arrays(0),scuttle).mesh(true)


static func nose_builder(source: Array, scuttle: float) -> PaperKit.Builder:
	var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = source[Mesh.ARRAY_COLOR]
	var result := PaperKit.Builder.new()
	for first in range(0, vertices.size(), 3):
		var front_count := int(vertices[first].z >= scuttle) + int(vertices[first + 1].z >= scuttle) + int(vertices[first + 2].z >= scuttle)
		if front_count == 0:
			continue
		if front_count == 3:
			for point in range(first, first + 3):
				result.v.append(vertices[point])
				result.n.append(normals[point])
				result.c.append(colors[point])
			continue
		var cut_vertices := PackedVector3Array()
		var cut_normals := PackedVector3Array()
		var cut_colors := PackedColorArray()
		for corner in 3:
			var a := first + corner
			var next := first + (corner + 1) % 3
			var inside := vertices[a].z >= scuttle
			if inside:
				cut_vertices.append(vertices[a])
				cut_normals.append(normals[a])
				cut_colors.append(colors[a])
			if inside != (vertices[next].z >= scuttle):
				var fraction := inverse_lerp(vertices[a].z, vertices[next].z, scuttle)
				cut_vertices.append(vertices[a].lerp(vertices[next], fraction))
				cut_normals.append(normals[a].lerp(normals[next], fraction).normalized())
				cut_colors.append(colors[a].lerp(colors[next], fraction))
		for corner in range(1, cut_vertices.size() - 1):
			for point: int in [0, corner, corner + 1]:
				result.v.append(cut_vertices[point])
				result.n.append(cut_normals[point])
				result.c.append(cut_colors[point])
	return result


# The front face is the contact plane. The cap slides along its local Z axis.
const BUTTON_TRAVEL := 0.006
# Furthest vertex of the straight right index finger in the palm-down pose,
# measured on the skinned cockpit_arms glove relative to the wrist.
const INDEX_TIP := Vector3(0.040802, -0.013915, 0.163952)


static func _light_button(root: Node3D, mat: Material, face: Vector3) -> MeshInstance3D:
	var b := PaperKit.Builder.new(61)
	var frame := Transform3D.IDENTITY
	b.box(Vector3(0, 0, .008), Vector3(.025, .021, .012), frame, Color("#243139"))
	b.box(Vector3(0, 0, .001), Vector3(.022, .018, .002), frame, Color("#267b93"))
	var cap := MeshInstance3D.new()
	cap.name = "HeadlightButton"
	cap.mesh = b.mesh()
	cap.material_override = mat
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap.position = face
	root.add_child(cap)
	return cap


# Build the extra seam coordinates once, before skinning. No mesh reads or
# vertex uploads are needed when a driver moves or changes car.
static var _tailored_mesh: ArrayMesh


static func _tailor(source: Mesh, skeleton: Skeleton3D) -> ArrayMesh:
	var frames: Array[Transform3D] = []
	for suffix: String in ["_l", "_r"]:
		var wrist := skeleton.get_bone_global_rest(skeleton.find_bone("hand" + suffix)).origin
		var elbow := skeleton.get_bone_global_rest(skeleton.find_bone("lowerarm" + suffix)).origin
		var index := skeleton.get_bone_global_rest(skeleton.find_bone("index_01" + suffix)).origin
		var pinky := skeleton.get_bone_global_rest(skeleton.find_bone("pinky_01" + suffix)).origin
		var axis := ((index + pinky) * 0.5 - wrist).normalized()
		var across := (index - pinky).slide(axis).normalized()
		var palm := axis.cross(across) * (1.0 if suffix == "_l" else -1.0)
		frames.append(Transform3D(Basis(axis, across, -palm), wrist).affine_inverse())
		axis = (elbow - wrist).normalized()
		across = across.slide(axis).normalized()
		frames.append(Transform3D(Basis(axis, across, axis.cross(across)), wrist).affine_inverse())
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var coords := PackedVector2Array()
		var tags := PackedColorArray()
		coords.resize(vertices.size())
		tags.resize(vertices.size())
		for i in vertices.size():
			var right := vertices[i].x < 0.0
			var local := frames[surface + (2 if right else 0)] * vertices[i]
			coords[i] = Vector2(local.x, local.y)
			tags[i] = Color(float(right), clampf(0.5 + local.z * 42.0, 0.0, 1.0), 0.0)
		arrays[Mesh.ARRAY_TEX_UV2] = coords
		arrays[Mesh.ARRAY_COLOR] = tags
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func _dress_driver(arms: Node3D, skeleton: Skeleton3D) -> ShaderMaterial:
	var skin := arms.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var original := skin.mesh
	if _tailored_mesh == null:
		_tailored_mesh = _tailor(original, skeleton)
	skin.mesh = _tailored_mesh
	var cloth: ShaderMaterial
	for i in original.get_surface_count():
		var src := original.surface_get_material(i) as StandardMaterial3D
		var detail := ShaderMaterial.new()
		detail.shader = preload("res://shaders/racewear.gdshader")
		detail.set_shader_parameter("fabric", src.albedo_texture)
		detail.set_shader_parameter("weave", src.normal_texture)
		detail.set_shader_parameter("sleeve", i == 1)
		skin.set_surface_override_material(i, detail)
		if i == 1:
			cloth = detail
	return cloth


static func _build_rig(root: Node3D, head: Vector3, rim_r: float, thickness: float, mat: Material) -> Dictionary:
	var arms := (load("res://assets/props/cockpit_arms.glb") as PackedScene).instantiate() as Node3D
	root.add_child(arms)
	var skeleton := arms.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var cloth := _dress_driver(arms, skeleton)
	var sides: Array[Dictionary] = []
	for suffix in ["_l", "_r"]:
		var side := 1.0 if suffix == "_l" else -1.0
		var upper := skeleton.find_bone("upperarm" + suffix)
		var fore := skeleton.find_bone("lowerarm" + suffix)
		var hand := skeleton.find_bone("hand" + suffix)
		var rest := skeleton.get_bone_global_rest(hand)
		var index := skeleton.get_bone_global_rest(skeleton.find_bone("index_01" + suffix)).origin
		var middle := skeleton.get_bone_global_rest(skeleton.find_bone("middle_01" + suffix)).origin
		var pinky := skeleton.get_bone_global_rest(skeleton.find_bone("pinky_01" + suffix)).origin
		var forward := ((index + middle + pinky) / 3.0 - rest.origin).normalized()
		var palm := forward.cross(index - pinky).normalized() * side
		var fingers: Array[Dictionary] = []
		for finger in ["index", "middle", "ring", "pinky", "thumb"]:
			for joint in [1, 2, 3]:
				var bone := skeleton.find_bone("%s_0%d%s" % [finger, joint, suffix])
				var pose := skeleton.get_bone_global_rest(bone).basis
				# The thumb opposes the fingers. Its tip turns back toward the index
				# finger rather than extending across the wheel opening.
				var target := palm
				if finger == "thumb" and joint > 1:
					target = forward if joint == 2 else (index - rest.origin).normalized()
				var axis := pose.inverse() * pose.y.normalized().cross(target).normalized()
				var angle := [0.62, 0.98, 0.58][joint - 1] as float
				fingers.append({"bone": bone, "index": finger == "index", "axis": axis, "angle": angle * (0.55 if finger == "thumb" else 1.0),
					"rest": skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()})
		sides.append({"side": side, "upper": upper, "fore": fore, "hand": hand, "fingers": fingers,
			"hand_frame": _palm_frame(forward, palm).inverse() * rest.basis,
			"shoulder": Vector3(head.x + side * 0.19, head.y - 0.31, head.z - 0.12)})
	var lever_pos := Vector3(head.x - 0.34, head.y - 0.62, head.z + 0.3)
	var lm := MeshInstance3D.new()
	lm.mesh = PropLib.mesh("gear_lever")
	lm.material_override = mat
	lm.position = lever_pos
	if lm.mesh != null:
		root.add_child(lm)
	var brake := MeshInstance3D.new()
	brake.mesh = PropLib.mesh("cockpit_handbrake")
	brake.material_override = mat
	brake.position = lever_pos + Vector3(-0.09, 0, -0.09)
	root.add_child(brake)
	return {"cloth": cloth, "bend": Vector2.INF, "skeleton": skeleton, "sides": sides, "thickness": thickness, "radius": rim_r, "lever_pos": lever_pos}


static func _palm_frame(forward: Vector3, inward: Vector3) -> Basis:
	var across := forward.cross(inward).normalized()
	return Basis(across, forward, across.cross(forward))


static func cockpit_eye(head: Vector3, wheel_p: Vector3, style := "") -> Transform3D:
	var eye := head + Vector3(0.0, 0.018, -0.205)
	if style.begins_with("concept_"):
		# Pull the eye back and toward the centre of the canopy so the inner
		# tyre faces clear the pillars and dashboard in both directions.
		eye += Vector3(-head.x * .48, .055, -.025)
	elif style == "buggy":
		# See into the Sandhopper’s front rims over the steering wheel.
		eye += Vector3(0.0, .085, -.09)
	# Lift the sightline over the binnacle. Open cars already sit higher.
	var open := style.begins_with("concept_") or style == "buggy"
	eye += Vector3(0, 0.025 if open else 0.05, 0.015)
	var wheel_pitch := atan2(eye.y - wheel_p.y, wheel_p.z - eye.z)
	var pitch := clampf(wheel_pitch - deg_to_rad(30.0), 0.095, 0.18)
	return Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -pitch), eye)


static func _pose_arm_segment(skeleton: Skeleton3D, bone: int, child: int, start: Vector3, end: Vector3) -> void:
	var rest := skeleton.get_bone_global_rest(bone)
	var link := end - start
	var rest_length := rest.origin.distance_to(skeleton.get_bone_global_rest(child).origin)
	var aim := Basis(Quaternion(rest.basis.y.normalized(), link.normalized())) * rest.basis
	aim.y *= link.length() / rest_length
	skeleton.set_bone_global_pose_override(bone, Transform3D(aim, start), 1.0, true)


## Pose the hands on the wheel (or on the gear lever for lever_k > 0) and bend both arms to meet them.
static func update_rig(rig: Dictionary, wheel: Node3D, lever_k: float, flick_k := 0.0, flick_at := Vector3.ZERO, pointing := false) -> void:
	if rig.is_empty():
		return
	var skeleton: Skeleton3D = rig.skeleton
	var radius: float = rig.radius
	var thickness: float = rig.thickness
	# A slim wooden rim needs a tighter grip than a padded competition rim.
	var grip := inverse_lerp(0.020, 0.009, thickness)
	var bend := Vector2.ZERO
	for arm: Dictionary in rig.sides:
		var side: float = arm.side
		var radial := Vector3(side * cos(0.24), sin(0.24), 0.0)
		var palm := wheel.transform * Transform3D(_palm_frame(Vector3.BACK, -radial),
			radial * (radius + 0.030 - 0.007 * grip) + Vector3.FORWARD * 0.069)
		var shift := lever_k if side < 0.0 else 0.0
		if shift > 0.0:
			var knob: Vector3 = rig.lever_pos + Vector3.UP * 0.224
			var reach := Transform3D(_palm_frame(Vector3.BACK, Vector3.DOWN), knob + Vector3(0, 0.034, -0.063))
			palm = palm.interpolate_with(reach, shift)
		elif flick_k > 0.0 and side < 0.0:
			# The right hand lets go of the shifter and flicks a switch on the centre console.
			var press := Transform3D(_palm_frame(Vector3.BACK, Vector3.DOWN), flick_at + Vector3(0, 0.03, -0.15))
			if pointing:
				press.origin = flick_at - INDEX_TIP
				# Pull the glove clear of the rim before extending the index.
				# Finish perpendicular to the button, independent of wheel lock.
				var approach := press.translated(Vector3.FORWARD * 0.065)
				palm = palm.interpolate_with(approach, smoothstep(0.0, 0.8, flick_k))
				palm.origin += Vector3.FORWARD * (0.054 * sin(PI * minf(flick_k / 0.8, 1.0)))
				palm.origin = palm.origin.lerp(press.origin, smoothstep(0.8, 1.0, flick_k))
			else:
				palm = palm.interpolate_with(press, flick_k)
		var shoulder: Vector3 = arm.shoulder
		var link := palm.origin - shoulder
		var forward := link.normalized()
		# Let the elbow follow a raised hand instead of folding the wrist sharply at lock.
		var lift := smoothstep(0.0, radius, palm.origin.y - wheel.position.y)
		var hint := Vector3(side * (0.7 + 0.35 * lift), -1.0 + 0.4 * lift, -0.15)
		var plane := (hint - forward * hint.dot(forward)).normalized()
		var elbow := shoulder + link * 0.48 + plane * sqrt(maxf(0.25 * 0.25 - link.length_squared() * 0.24, 0.022 * 0.022))
		_pose_arm_segment(skeleton, arm.upper, arm.fore, shoulder, elbow)
		_pose_arm_segment(skeleton, arm.fore, arm.hand, elbow, palm.origin)
		bend[0 if side > 0.0 else 1] = 0.74 * (1.0 - smoothstep(0.30, 0.60, link.length())) + 0.26 * lift
		palm.basis *= arm.hand_frame
		skeleton.set_bone_global_pose_override(arm.hand, palm, 1.0, true)
		var release := maxf(shift, flick_k if side < 0.0 else 0.0)
		var curl := lerpf(1.07 + 0.13 * grip, 1.0, release) - 0.48 * sin(PI * release)
		if release == 0.0 and arm.get("gripping", false):
			continue
		arm["gripping"] = release == 0.0
		for finger: Dictionary in arm.fingers:
			var flex := curl
			if pointing and side < 0.0 and finger.index:
				flex *= 1.0 - smoothstep(0.20, 0.78, flick_k)
			skeleton.set_bone_pose_rotation(finger.bone, finger.rest * Quaternion(finger.axis, finger.angle * flex))
	if bend != rig.bend:
		rig.bend = bend
		(rig.cloth as ShaderMaterial).set_shader_parameter("bend", bend)


# One additive batch across the dashboard. Each source has a short reflection
# on the shelf and a softer one on the vertical lip facing the driver.
static func _dash_pools(root: Node3D, halo: StandardMaterial3D, spots: Array, warnings: MultiMesh,
		rev: MultiMesh, shelf: Vector3, half_width: float, has_leds: bool) -> MultiMesh:
	var ink := halo.duplicate() as StandardMaterial3D
	ink.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	ink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = ink
	var pools := MultiMesh.new()
	pools.transform_format = MultiMesh.TRANSFORM_3D
	pools.use_colors = true
	pools.mesh = quad
	var count := spots.size() + (warnings.instance_count + rev.instance_count if has_leds else 0)
	pools.instance_count = count * 2
	for i in count:
		var x: float
		var width := 0.085
		var slot := i - spots.size()
		if slot < 0:
			x = spots[i][0].x
			width = float(spots[i][1]) * 0.81
		elif slot < warnings.instance_count:
			x = warnings.get_instance_transform(slot).origin.x
		else:
			x = rev.get_instance_transform(slot - warnings.instance_count).origin.x
		width = minf(width, 2.0 * maxf(half_width - absf(x), 0.001))
		var depth := 0.19 if slot < 0 else 0.11
		var top := Vector3(x, shelf.y + 0.001, shelf.z + depth * 0.5)
		var face := Vector3(x, shelf.y - 0.054, shelf.z - 0.001)
		pools.set_instance_transform(i * 2, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(width, depth, 1)), top))
		pools.set_instance_transform(i * 2 + 1, Transform3D(Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(width, 0.108, 1)), face))
		pools.set_instance_color(i * 2, Color.TRANSPARENT)
		pools.set_instance_color(i * 2 + 1, Color.TRANSPARENT)
	var node := MultiMeshInstance3D.new()
	node.name = "InstrumentSpill"
	node.multimesh = pools
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return pools


static func _pool_color(pools: MultiMesh, index: int, tint: Color, strength: float) -> void:
	if pools == null or index * 2 >= pools.instance_count:
		return
	tint.a = strength
	pools.set_instance_color(index * 2, tint)
	tint.a *= 0.62
	pools.set_instance_color(index * 2 + 1, tint)


# Only submit changes. The six warning states are bits in a single integer.
static func update_instruments(ck: Dictionary, darkness: float, lit: int, blink: bool, flags: int) -> void:
	var pools: MultiMesh = ck.pools
	var dials: int = ck.dial_n
	var changed: bool = darkness != ck.darkness
	if changed:
		ck.darkness = darkness
		if pools != null:
			pools.visible_instance_count = -1 if darkness > 0.0 else 0
		for i in dials:
			var c: Color = ck.glow_cols[i]
			ck.dial_glow.set_instance_color(i, c * (0.55 * darkness))
			_pool_color(pools, i, c, 0.28 * darkness)
		ck.map_glow.albedo_color = Color(1.0, 0.82, 0.5, 1.0) * (0.45 * darkness)
	var bar := lit if blink else 0
	if bar != ck.bar or changed:
		ck.bar = bar
		ck.shift_leds.visible_instance_count = bar
		ck.shift_halos.visible_instance_count = bar
		for i in 5:
			_pool_color(pools, dials + 6 + i, ck.shift_leds.get_instance_color(i), 0.23 * darkness if i < bar else 0.0)
	if flags != ck.flags or changed:
		for i in 6:
			if not changed and ((flags ^ int(ck.flags)) & (1 << i)) == 0:
				continue
			var on := (flags & (1 << i)) != 0
			var c: Color = ck.warn_cols[i]
			ck.warn_leds.set_instance_color(i, c * (1.0 if on else 0.10))
			ck.warn_halos.set_instance_color(i, Color(c.r, c.g, c.b, 0.9) * (0.65 if on else 0.0))
			_pool_color(pools, dials + i, c, 0.36 * darkness if on else 0.0)
		ck.flags = flags


## In-car view: dashboard, A-pillars, roof edge, steering wheel and a rev dial whose needle moves.
## Returns {"root", "wheel" (rotates with steering), "needle" (rotates with rpm)} and the other moving or lit parts.
static func build_cockpit(car: Dictionary, model: Dictionary, mat: Material) -> Dictionary:
	var style: String = car.get("style", "saloon")
	var P := shape(style)
	var head: Vector3 = model["head"]
	var W: float = 1.42 if style.begins_with("concept_") else P["W"]
	var top_y: float = float(P["ride"]) + float(P["low"])
	var cab_h: float = P["cab_h"]
	var cab_z: float = P["cab_z"]
	var cab_l: float = P["cab_l"]
	var body_c: Color = car["body"]
	var dark := Color("#3a3430")
	var b := PaperKit.Builder.new(21)
	var I := Transform3D()
	var hopper: bool = car.get("id", "") == "sandhopper"
	var kit := preload("res://scripts/car/sandhopper_kit.gd").new()
	var era: String = Interior.spec(style)[0]
	var open_buggy := style in ["scorpion","sandrail"]
	var concept := style.begins_with("concept_")
	var dash_z := minf(head.z + 0.55, float(P["cab_f"]) - 0.20)
	var trip_display: Label3D
	var pace_at := Transform3D.IDENTITY   # the co-driver's notes; open cars carry none
	var flick_pivot: Node3D
	# Fourth console control, on the driver side of the centre toggle.
	var light_at := Vector3(.053, top_y + .045, dash_z - .222)
	if style in ["buggy", "scorpion", "sandrail"]:
		# Open cars have no console strip. Mount the button on a short stalk.
		light_at = head + Vector3(-.32, -.23, .37)
		b.box(light_at + Vector3(0, 0, .075), Vector3(.033, .03, .13), I, dark)
	var dash_shade := Color("#3a3430")
	var dash: Array = [0.0, 0, "#13232b", "#262c32"] if style.begins_with("concept_") else DASHBOARDS.get(style, DASHBOARDS["evo"])
	var cluster_x := head.x + float(dash[0])
	var face_color := Color(dash[2])
	var panel := Color(dash[3])
	var digital := style.begins_with("concept_") or style in ["groups", "wrc", "rally1", "rally2"]
	var gear_readout: Label3D
	var speed_readout: Label3D
	# Low roof prototypes need a smaller instrument pack to clear the sightline at 58°.
	var dial_scale := clampf((cab_h - 0.42) * 1.8 + 0.66, 0.66, 1.0)
	if style == "groups":
		dial_scale *= 0.86
	var dial_y := top_y + 0.15 - (1.0 - dial_scale) * 0.14 + maxf(cab_h-.56,0.)*.24
	if not concept:
		dial_y = maxf(dial_y, top_y + .092 + .083 * dial_scale)
	var layout: Vector4 = PACK_LAYOUT.get(style, PACK_LAYOUT.evo)
	var speed_at := Vector3(cluster_x + layout.x*dial_scale, dial_y + layout.z*dial_scale, dash_z - .035)
	var tach_at := Vector3(cluster_x + layout.y*dial_scale, dial_y, dash_z - .035)
	var digital_screen := Vector3.INF   # the small digital gear screen, when the car has one (it glows onto the fascia at night)
	var separate_cups := style in ["classic","mini","stratos","capri","beetle","berlinette","gtv6"]
	var speed_pivot: Node3D
	var speed_mesh: MeshInstance3D
	var side_panes: Array[PackedVector3Array] = []
	var gb := PaperKit.Builder.new(24)   # glass panes (drawn with a tinted see-through material)
	if style not in ["buggy", "scorpion", "sandrail"]:
		# A closed cabin shell that follows the car's own cabin profile: the only openings are glass.
		var cab_r: float = P["cab_r"]
		var cab_f: float = P["cab_f"]
		var cw: float = W * 0.84
		var hx: float = cw * 0.5 - 0.015
		var roof_y: float = top_y + cab_h
		var floor_y: float = top_y - 0.5
		var trim := Color(body_c).darkened(0.35)
		var lining := Color("#8f877c")
		var Lt := func(c: Color) -> Color: return PaperKit.lin(c, 1.0)
		var outline := _cabin_outline(P, top_y)
		const MIN_HEADLINER := 0.48
		if outline[2].x - outline[3].x < MIN_HEADLINER:
			var center := clampf((outline[2].x + outline[3].x) * 0.5, cab_r + 0.35, cab_f - 0.35)
			outline[2].x = center + MIN_HEADLINER * 0.5
			outline[3].x = center - MIN_HEADLINER * 0.5
		var rake := cab_f - outline[2].x
		var back := outline[3].x - cab_r
		var cc := Vector2((cab_r + cab_f) * 0.5, top_y + cab_h * 0.5)
		var inset := _side_window(outline)
		if style.begins_with("concept_"):
			for corner in inset.size():
				inset[corner] = inset[corner].lerp(outline[corner], .62)
		for xs in [-1.0, 1.0]:
			var x: float = xs * hx
			var inward := Vector3(-xs, 0, 0)
			# Window frame: a ring of panels between the cabin outline and the window opening.
			for i in 4:
				var j := (i + 1) % 4
				var o0: Vector2 = outline[i]
				var o1: Vector2 = outline[j]
				var i0: Vector2 = inset[i]
				var i1: Vector2 = inset[j]
				b.quad(Vector3(x, o0.y, o0.x), Vector3(x, o1.y, o1.x), Vector3(x, i1.y, i1.x), Vector3(x, i0.y, i0.x), inward, Lt.call(trim))
			# Side glass.
			var g0: Vector2 = inset[0]
			var g1: Vector2 = inset[1]
			var g2: Vector2 = inset[2]
			var g3: Vector2 = inset[3]
			var pane := PackedVector3Array([Vector3(x, g0.y, g0.x), Vector3(x, g1.y, g1.x),
				Vector3(x, g2.y, g2.x), Vector3(x, g3.y, g3.x)])
			side_panes.append(pane)
			gb.quad(pane[0], pane[1], pane[2], pane[3], inward, Color.WHITE)
			# B-pillar on longer cabins.
			if cab_f - cab_r > 1.55:
				b.box(Vector3(x * 0.99, top_y + cab_h * 0.5, cc.x - 0.05), Vector3(0.05, cab_h, 0.12), I, trim)
			# Door panel below the window line, down to the floor.
			var dz0 := cab_r - 0.1
			var dz1 := cab_f + 0.35
			var dx: float = xs * (W * 0.47)
			b.quad(Vector3(dx, floor_y, dz0), Vector3(dx, floor_y, dz1), Vector3(dx, top_y + 0.02, dz1), Vector3(dx, top_y + 0.02, dz0), inward, Lt.call(trim.darkened(0.15)))
			# Sill between door top and window frame.
			b.quad(Vector3(dx, top_y + 0.02, dz0), Vector3(dx, top_y + 0.02, dz1), Vector3(x, top_y, dz1), Vector3(x, top_y, dz0), Vector3(-xs, 1, 0).normalized(), Lt.call(trim))
		# Headliner.
		var r0: Vector2 = outline[3]
		var r1: Vector2 = outline[2]
		b.quad(Vector3(-hx, roof_y, r0.x), Vector3(hx, roof_y, r0.x), Vector3(hx, roof_y, r1.x), Vector3(-hx, roof_y, r1.x), Vector3.DOWN, Lt.call(lining))
		# Windscreen and rear window glass.
		var screen_base := outline[1]
		var screen_top := outline[2]
		gb.quad(Vector3(-hx, screen_base.y, screen_base.x), Vector3(hx, screen_base.y, screen_base.x), Vector3(hx, screen_top.y, screen_top.x), Vector3(-hx, screen_top.y, screen_top.x), Vector3(0, -rake, -cab_h).normalized(), Color.WHITE)
		_windscreen_wipers(b, outline, cw, Color("#2b2725"))
		gb.quad(Vector3(-hx, top_y + 0.12, cab_r + back * 0.12), Vector3(hx, top_y + 0.12, cab_r + back * 0.12), Vector3(hx, roof_y, cab_r + back), Vector3(-hx, roof_y, cab_r + back), Vector3(0, -back, cab_h).normalized(), Color.WHITE)
		# Rear bulkhead below the rear window, floor, and the footwell under the dash.
		b.quad(Vector3(-W * 0.47, floor_y, cab_r - 0.1), Vector3(W * 0.47, floor_y, cab_r - 0.1), Vector3(W * 0.47, top_y + 0.12, cab_r - 0.1), Vector3(-W * 0.47, top_y + 0.12, cab_r - 0.1), Vector3.BACK, Lt.call(trim.darkened(0.2)))
		b.quad(Vector3(-hx, top_y + 0.12, cab_r - 0.1), Vector3(hx, top_y + 0.12, cab_r - 0.1), Vector3(hx, top_y + 0.12, cab_r + back * 0.12), Vector3(-hx, top_y + 0.12, cab_r + back * 0.12), Vector3.UP, Lt.call(dark))
		b.quad(Vector3(-W * 0.47, floor_y, cab_r - 0.1), Vector3(W * 0.47, floor_y, cab_r - 0.1), Vector3(W * 0.47, floor_y, cab_f + 0.35), Vector3(-W * 0.47, floor_y, cab_f + 0.35), Vector3.UP, Lt.call(Color("#3a3430")))
		b.quad(Vector3(-W * 0.47, floor_y, cab_f + 0.35), Vector3(W * 0.47, floor_y, cab_f + 0.35), Vector3(W * 0.47, top_y + 0.02, cab_f + 0.35), Vector3(-W * 0.47, top_y + 0.02, cab_f + 0.35), Vector3.FORWARD, Lt.call(dark))
		# Dashboard and scuttle sit behind the original bodywork.
		b.box(Vector3(0, top_y - 0.05, cab_f - 0.12), Vector3(W * 0.83, 0.18, 0.24), I, Color("#4e4640"), Color("#6a6058"))
		b.box(Vector3(0, top_y + 0.03, dash_z + 0.05), Vector3(W * 0.86, 0.12, 0.36), I, panel, panel.lightened(0.10))
		# Recessed demister slots across the scuttle, with raised folded lips.
		for section in 3:
			var slot_x := W * 0.23 * (section - 1)
			for row in 2:
				b.box(Vector3(slot_x, top_y + 0.047, cab_f - 0.14 + row * 0.028), Vector3(W * 0.16, 0.008, 0.013), I, dark)
		# Rear-view mirror, seats, centre console and a roll cage.
		var mirror := Vector3(0, roof_y - 0.065, r1.x - 0.092)
		b.box(mirror + Vector3.UP * 0.035, Vector3(0.022, 0.075, 0.026), I, dark)
		b.box(mirror, Vector3(0.21, 0.056, 0.03), I, dark)
		b.box(mirror + Vector3.FORWARD * 0.018, Vector3(0.19, 0.042, 0.007), I, Color("#8498a1"))
		for vside: float in [-0.36, 0.36]:
			var vent := Vector3(W * vside, top_y + 0.035, dash_z - 0.136)
			b.box(vent, Vector3(0.115, 0.065, 0.018), I, dark.darkened(0.4))
			for slat in 3:
				b.box(vent + Vector3(0, (slat - 1) * 0.017, -0.011), Vector3(0.10, 0.006, 0.008), I, Color("#81796c"))
		var trim_part: String = {"vintage":"Oak","groupb":"Brushed","modern":"Carbon","utility":"Vinyl"}[era]
		kit.mount(trim_part, Vector3(0, top_y + .028, dash_z - .138), Basis.from_scale(Vector3(W*.81,1,1)))
		kit.mount("Console", Vector3(0, top_y + .036, dash_z - .164))
		var seat_cut := 0.17 if style == "beetle" else 0.0   # the Scarab's low canopy: shorter seat backs and headrests stay under the glass
		for sx in [head.x, -head.x]:
			b.box(Vector3(sx, top_y - 0.1 - seat_cut * 0.5, head.z - 0.3), Vector3(0.5, 0.75 - seat_cut, 0.12), I, Color("#2e2a28"))
			for side_x: float in [-0.215, 0.215]:
				b.box(Vector3(sx + side_x, top_y - 0.11 - seat_cut * 0.5, head.z - 0.20), Vector3(0.085, 0.51 - seat_cut, 0.19), I, dark.darkened(0.25))
			b.box(Vector3(sx, top_y + 0.25 - seat_cut, head.z - 0.3), Vector3(0.30, 0.18, 0.14), I, dark)
			b.box(Vector3(sx, floor_y + 0.2, head.z + 0.05), Vector3(0.5, 0.12, 0.6), I, Color("#2e2a28"))
		b.box(Vector3(0, floor_y + 0.2, head.z + 0.25), Vector3(0.22, 0.3, 0.8), I, Color("#3a3430"))
		var cage := body_c if style in ["truck","suv","patrol"] else Color("#b8b2a8")
		var cage_x := hx - 0.065
		var cage_y := roof_y - 0.023
		var front_joint := r1.x - 0.033
		var rear_joint := clampf(head.z - 0.45, r0.x + 0.055, front_joint - 0.15)
		for xs in [-1.0, 1.0]:
			var a2 := Vector3(xs * cage_x, top_y + 0.01, cab_f - 0.085)
			var c2 := Vector3(xs * cage_x, cage_y, front_joint)
			var rear := Vector3(xs * cage_x, cage_y, rear_joint)
			Coachwork.rod(b, a2, c2, 0.022, cage)
			var axis := c2 - a2
			var sleeve := Basis(Quaternion(Vector3.UP, axis.normalized())) * Basis.from_scale(Vector3(1,axis.length()*.49,1))
			kit.mount("Sleeve", a2.lerp(c2,.68), sleeve)
			Coachwork.rod(b, c2, rear, 0.022, cage)
			Coachwork.rod(b, Vector3(rear.x, top_y + 0.015, rear.z), rear, 0.022, cage)
			b.box(c2, Vector3(0.069, 0.045, 0.082), I, cage.darkened(0.13))
			# The pillar's shadow sweeps down and to the left across the dash top (sun from the upper right).
			var sweep := Vector3(0.75, 0.0, -0.66).normalized()
			var sweep_len := 0.07 if xs > 0.0 else 0.2
			var sweep_xf := Transform3D(Basis(Vector3.UP, atan2(sweep.x, sweep.z)), Vector3(a2.x, top_y + 0.0925, a2.z) + sweep * sweep_len * 0.5)
			b.box(Vector3.ZERO, Vector3(0.04, 0.002, sweep_len), sweep_xf, Color("#1d232b").lerp(Color(dash_shade), 0.55))
		Coachwork.rod(b, Vector3(-cage_x, cage_y, front_joint), Vector3(cage_x, cage_y, front_joint), 0.021, cage)
		Coachwork.rod(b, Vector3(-cage_x, cage_y, rear_joint), Vector3(cage_x, cage_y, rear_joint), 0.022, cage)
		# --- rally-car detail ---------------------------------------------------------------
		var ink := Color("#2a2624")
		var dx: float = cluster_x
		var cx: float = -head.x
		# Instrument binnacle over the driver's dials, with a speedo and three small gauges.
		var tilt := (Basis(Vector3.RIGHT, -0.5) * Basis(Vector3.UP, PI)).scaled(Vector3.ONE * dial_scale)
		var speed_face := Transform3D(tilt, speed_at)
		if digital:
			var lcd := speed_at + Vector3.FORWARD*.017
			b.box(lcd, Vector3(0.19, 0.10, 0.022) * dial_scale, I, dark)
			b.box(lcd + Vector3.FORWARD * 0.013, Vector3(0.17, 0.082, 0.008) * dial_scale, I, face_color)
			speed_readout = Label3D.new()
			speed_readout.position = lcd + Vector3.FORWARD * 0.021
			speed_readout.rotation.y = PI
			speed_readout.font_size = 54
			speed_readout.pixel_size = 0.0012 * dial_scale
			speed_readout.modulate = Color("#1e3329")
			speed_readout.outline_size = 0
		else:
			# Brass bezel ring around the dial, and a painted glint across the glass.
			b.card(PaperKit.circle(0.097, 0, 0, 18), speed_face.translated_local(Vector3(0, 0, -0.006)), Color("#b8924a"), {"thick": 0.012, "edge": 0.012, "lip": 0.0})
			b.card(PaperKit.circle(0.089, 0, 0, 18), speed_face.translated_local(Vector3(0, 0, -0.002)), Color("#6a4f28"), {"thick": 0.006, "edge": 0.0, "lip": 0.0})
			b.card(PaperKit.circle(0.082, 0, 0, 16), speed_face, face_color, {"thick": 0.01, "edge": 0.012, "lip": 0.0})
			var glint := PackedVector2Array([Vector2(-0.055, 0.030), Vector2(-0.030, 0.056), Vector2(-0.012, 0.050), Vector2(-0.046, 0.016)])
			b.card(glint, speed_face.translated_local(Vector3(0, 0, 0.013)), face_color.lightened(0.55), {"thick": 0.003, "edge": 0.0, "lip": 0.0})
			speed_pivot = Node3D.new()
			speed_pivot.transform = speed_face.translated_local(Vector3(0, 0, 0.010))
			var speed_hand := PaperKit.Builder.new(26)
			speed_hand.box(Vector3(0, 0.020, 0), Vector3(0.007, 0.054, 0.004), I, ink)
			speed_mesh = MeshInstance3D.new()
			speed_mesh.mesh = speed_hand.mesh()
			speed_mesh.material_override = mat
			speed_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			speed_pivot.add_child(speed_mesh)
			for k in 7:
				var angle := lerpf(2.2, -1.8, k / 6.0)
				var tick := speed_face * Transform3D(Basis(Vector3.BACK, angle), Vector3.ZERO)
				b.box(Vector3(0, 0.060, 0.007), Vector3(0.006, 0.013, 0.003), tick, ink)
		for k in int(dash[1]):
			var gauge := Transform3D(tilt, Vector3(dx - (0.21 + k * 0.065) * dial_scale, dial_y - 0.02 * dial_scale, dash_z - 0.03))
			b.card(PaperKit.circle(0.037, 0, 0, 12), gauge.translated_local(Vector3(0, 0, -0.004)), Color("#b8924a"), {"thick": 0.008, "edge": 0.008, "lip": 0.0})
			b.card(PaperKit.circle(0.03, 0, 0, 10), gauge, Color("#e8dcc0"), {"thick": 0.008, "edge": 0.008, "lip": 0.0})
			var pointer := gauge * Transform3D(Basis(Vector3.BACK, -0.65 + k * 0.58), Vector3.ZERO)
			b.box(Vector3(0, 0.009, 0.006), Vector3(0.005, 0.024, 0.003), pointer, ink)
		# Gauge pod standing on the dash behind the dials.
		var bezel := Color("#88847b")
		if separate_cups:
			for at: Vector3 in [speed_at,tach_at]:
				var cup := Transform3D(tilt,at+Vector3.BACK*.024)
				b.card(PaperKit.circle(.104,0,0,28),cup,panel,{"thick":.041,"edge":.014,"lip":.006})
		else:
			var cut := layout.w
			var profile := PackedVector2Array([Vector2(-.23,-.094),Vector2(.38,-.094),
				Vector2(.38,.03),Vector2(.38-cut,.101),Vector2(-.23+cut,.101),Vector2(-.23,.035)])
			var hood := Transform3D(tilt,Vector3(dx,dial_y,dash_z+.037))
			b.card(profile,hood,panel.darkened(.28),{"thick":.048,"edge":.015,"lip":.008})
			for corner: float in [-.18,.325]:
				b.card(PaperKit.circle(.008,corner,-.055,8),hood.translated_local(Vector3.BACK*.027),bezel,{"thick":.004})

		if digital:
			var screen := Vector3(dx - 0.255 * dial_scale, dial_y + 0.040 * dial_scale, dash_z - 0.062)
			digital_screen = screen
			b.box(screen, Vector3(0.080, 0.055, 0.014) * dial_scale, I, dark if style == "groups" else face_color)
			gear_readout = Label3D.new()
			gear_readout.position = screen + Vector3.FORWARD * 0.011
			gear_readout.rotation.y = PI
			gear_readout.font_size = 54
			gear_readout.pixel_size = 0.0008 * dial_scale
			gear_readout.modulate = Color("#ffc464") if style == "groups" else Color("#223329")
			gear_readout.outline_size = 0
		elif style in ["classic", "mini", "estate", "escort"]:
			# A rolled trim strip and glovebox latch on the passenger side.
			b.box(Vector3(-W * 0.23, top_y + 0.02, dash_z - 0.14), Vector3(W * 0.38, 0.016, 0.016), I, face_color)
			b.box(Vector3(-W * 0.23, top_y - 0.012, dash_z - 0.15), Vector3(0.085, 0.027, 0.018), I, dark)
		# Co-driver: tripmaster with a lit display, intercom box and the pace notes beside them.
		pace_at = PaceNotes.place(style, P, minf(cx * 0.72, dx - (0.42 if separate_cups else 0.58)), top_y + 0.09, dash_z)
		var trip_x := maxf(pace_at.origin.x - 0.26, -W * 0.36)
		b.box(Vector3(trip_x, top_y + 0.1, dash_z - 0.02), Vector3(0.24, 0.1, 0.08), I, Color("#26282c"))
		b.box(Vector3(trip_x, top_y + 0.11, dash_z - 0.065), Vector3(0.18, 0.045, 0.01), I, PaperKit.CREAM if separate_cups else Color("#b8e0a0"), Color(-1, 0, 0), not separate_cups)
		b.box(Vector3(trip_x - 0.15, top_y + 0.08, dash_z - 0.01), Vector3(0.08, 0.06, 0.06), I, Color("#3a3c40"))
		trip_display = Label3D.new()
		trip_display.position = Vector3(trip_x, top_y + 0.11, dash_z - 0.073)
		trip_display.rotation.y = PI
		trip_display.font_size = 44
		trip_display.pixel_size = 0.00065
		trip_display.modulate = Color("#223329")
		trip_display.outline_size = 0
		# Recessed radio speaker and four mounting screws on the co-driver fascia.
		var grille := Vector3(cx, top_y - 0.038, dash_z - 0.15)
		b.box(grille, Vector3(0.22, 0.083, 0.012), I, dark)
		for k in 7:
			b.box(grille + Vector3((k - 3) * 0.021, 0, -0.009), Vector3(0.009, 0.054, 0.007), I, Color("#80776d"))
		for xsign: float in [-1.0, 1.0]:
			for ysign: float in [-1.0, 1.0]:
				b.box(grille + Vector3(xsign * 0.096, ysign * 0.03, -0.009), Vector3(0.009, 0.009, 0.005), I, PaperKit.CREAM)
		PaceNotes.stand(b, pace_at, style, car)
		if style in ["truck","patrol","suv"]:
			var cable := Vector3(trip_x-.15,top_y+.055,dash_z-.065)
			for turn in 20:
				var t := float(turn)/20.
				var u := float(turn+1)/20.
				var v0 := Vector3(.013*cos(t*TAU*4),-.11*t,.013*sin(t*TAU*4))
				var v1 := Vector3(.013*cos(u*TAU*4),-.11*u,.013*sin(u*TAU*4))
				Coachwork.rod(b,cable+v0,cable+v1,.003,dark)
		elif separate_cups:
			var drum := Vector3(trip_x,top_y+.11,dash_z-.079)
			for digit in 4:
				b.box(drum+Vector3((digit-1.5)*.041,0,0),Vector3(.002,.042,.002),I,ink)
		# Switch panel on the centre console: a row of coloured toggles and a big red kill switch.
		b.box(Vector3(0, top_y - 0.08, dash_z - 0.14), Vector3(0.3, 0.14, 0.02), I, Color("#3a3430"))
		for k in 6:
			var tx := -0.11 + k * 0.044
			var toggle_col: Color = [Color("#d8d4cc"), Color("#e8b04a"), Color("#3f6fa8")][k % 3]
			# Contact shading: a slate drop shadow down and to the left of the lever, and a dark nut ringing its base.
			b.box(Vector3(tx + 0.007, top_y - 0.067, dash_z - 0.1503), Vector3(0.018, 0.03, 0.004), I, Color("#232a33"))
			b.box(Vector3(tx, top_y - 0.074, dash_z - 0.1516), Vector3(0.024, 0.013, 0.006), I, Color("#2a2f36"))
			if k == 0:
				# This lever is its own node so the co-driver's hand can flick it.
				var flick_b := PaperKit.Builder.new(24)
				flick_b.box(Vector3(0, 0.015, 0), Vector3(0.016, 0.03, 0.02), I, Color("#e8b04a"))
				var flick_mesh := MeshInstance3D.new()
				flick_mesh.mesh = flick_b.mesh()
				flick_mesh.material_override = mat
				flick_pivot = Node3D.new()
				flick_pivot.position = Vector3(tx - 0.04, top_y - 0.04, dash_z - 0.155)
				flick_pivot.add_child(flick_mesh)
			else:
				b.box(Vector3(tx, top_y - 0.06, dash_z - 0.155), Vector3(0.016, 0.03, 0.02), I, toggle_col)
		b.box(Vector3(0.0, top_y - 0.12, dash_z - 0.156), Vector3(0.05, 0.05, 0.02), I, Color("#c8553d"))
		# Racing harnesses on both seat backs.
		for sx in [dx, cx]:
			for k in [-1.0, 1.0]:
				kit.mount("Belt", Vector3(sx + k*.1, top_y + .05, head.z - .221))
			b.box(Vector3(sx, top_y - 0.2, head.z - 0.232), Vector3(0.24, 0.05, 0.012), I, Color("#c8553d"))
		# Door cards: a pull strap and a map pocket each side.
		for xs in [-1.0, 1.0]:
			var dxp: float = xs * (hx - 0.04)
			b.box(Vector3(dxp, top_y - 0.05, head.z + 0.15), Vector3(0.02, 0.04, 0.22), I, Color("#c8553d"))
			b.box(Vector3(dxp, floor_y + 0.32, head.z + 0.3), Vector3(0.03, 0.16, 0.4), I, Color("#3a3430"))
		# Fire extinguisher strapped to the floor between the seats.
		b.box(Vector3(0, floor_y + 0.12, head.z - 0.15), Vector3(0.09, 0.09, 0.36), I, Color("#c8553d"))
		b.box(Vector3(0, floor_y + 0.12, head.z + 0.05), Vector3(0.05, 0.05, 0.06), I, ink)
		# Per-car character: seat covers and shells, door cards and fascia details by era (see Interior).
		Interior.apply(b, style, car, {"head": head, "top_y": top_y, "floor_y": floor_y, "hx": hx, "W": W, "dash_z": dash_z})
	elif open_buggy:
		kit.mount("Buggy", head + Vector3(0,-.32,.73))
	# Rev dial on the dash.
	var dial_pos := tach_at
	if style in ["buggy", "scorpion", "sandrail"]:
		dial_pos = Vector3(head.x, head.y - 0.20, head.z + .59)
	if not hopper and not concept:
		var bezel := "Chrome" if era == "vintage" else "Bezel"
		var angle := Basis(Vector3.RIGHT,-.5).scaled(Vector3.ONE*dial_scale)
		kit.mount(bezel, dial_pos + Vector3.FORWARD*.005, angle)
		if not digital and not open_buggy:
			kit.mount(bezel, speed_at + Vector3.FORWARD*.009, angle.scaled(Vector3.ONE*.94))
	var dial_face := Transform3D((Basis(Vector3.RIGHT, -0.5) * Basis(Vector3.UP, PI)).scaled(Vector3.ONE * dial_scale), dial_pos)
	if not hopper and not concept:
		# Contact shadow under each gauge bezel, thrown down and to the left (sun upper right): cool slate cardstock, not black.
		var shade := Color("#1d232b")
		var shade_at: Array[Vector3] = [dial_pos]
		if not digital and not open_buggy:
			shade_at.append(speed_at)
		for at: Vector3 in shade_at:
			var shade_xf := Transform3D((Basis(Vector3.RIGHT, -0.5) * Basis(Vector3.UP, PI)).scaled(Vector3.ONE * dial_scale), at)
			shade_xf = shade_xf.translated_local(Vector3(-0.016, -0.014, -0.012))
			b.card(PaperKit.circle(0.1, 0, 0, 20), shade_xf, shade, {"thick": 0.004, "edge": 0.0, "lip": 0.0})
	if not style.begins_with("concept_"):
		b.card(PaperKit.circle(0.09, 0, 0, 16), dial_face, face_color, {"thick": 0.01, "edge": 0.012, "lip": 0.0})
		for k in 33:
			var angle := lerpf(2.2,-1.8,k/32.0)
			var tick := dial_face * Transform3D(Basis(Vector3.BACK,angle),Vector3.ZERO)
			b.box(Vector3(0,.075,.007),Vector3(.002,.006,.003),tick,dark)
		for k in 9:
			var angle := lerpf(2.2, -1.8, k / 8.0)
			var mark := Vector3(-sin(angle)*.050,cos(angle)*.050,.009)
			_print_number(b,k,dial_face.translated_local(mark),.014,dark)
			var tick := dial_face * Transform3D(Basis(Vector3.BACK, angle), Vector3.ZERO)
			b.box(Vector3(0, 0.065, 0.007), Vector3(0.008, 0.018, 0.003), tick, Color("#c8553d") if k >= 7 else dark)
	var root := Node3D.new()
	var light_button := _light_button(root, mat, light_at)
	if gear_readout:
		root.add_child(gear_readout)
		root.add_child(speed_readout)
	# Light lenses sit on a dark backing strip. All lit lenses share a single draw call.
	# Rev lights: a small row on top of the co-driver's tripmaster (the odometer box), never a bar floating over the dials.
	# Classic cars (vintage cockpit, wood or bakelite wheel) have none at all, nor do cars without a tripmaster.
	var spec: Array = Interior.spec(style)
	var lights_on: bool = hopper or concept or (trip_display != null and str(spec[0]) != "vintage" and str(spec[2]) not in ["wood", "wood_small", "bakelite"])
	var lamp_scale := dial_scale if (hopper or concept) else 0.55
	var strip := Vector3(0, 1.368, .531) if hopper else (Vector3(trip_display.position.x, top_y + 0.158, dash_z - 0.058) if trip_display != null else dial_pos)
	var leds := MultiMesh.new()
	leds.transform_format = MultiMesh.TRANSFORM_3D
	leds.use_colors = true
	var lens := BoxMesh.new()
	lens.size = Vector3(0.025, 0.016, 0.010) * lamp_scale
	var luminous := StandardMaterial3D.new()
	luminous.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	luminous.vertex_color_use_as_albedo = true
	lens.material = luminous
	leds.mesh = lens
	leds.instance_count = 5
	if hopper and not concept:
		b.box(strip + Vector3.BACK * 0.008, Vector3(0.19, 0.025, 0.014) * dial_scale, I, dark)
	for i in 5:
		var at := strip + Vector3((2 - i) * 0.035 * lamp_scale, 0, -0.005)
		leds.set_instance_transform(i, Transform3D(Basis(), at))
		leds.set_instance_color(i, [Color("#61cc68"), Color("#83dc70"), Color("#ffc24d"), Color("#ff9944"), Color("#ff5141")][i])
	leds.visible_instance_count = 0
	# Light bleeding past each lens: a soft additive halo behind every lit lamp (brighter lamp, bigger glow).
	var glow_tex := GradientTexture2D.new()
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 48
	glow_tex.height = 48
	var glow_grad := Gradient.new()
	glow_grad.set_color(0, Color(1, 1, 1, 1))
	glow_grad.set_color(1, Color(1, 1, 1, 0))
	glow_tex.gradient = glow_grad
	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.albedo_texture = glow_tex
	halo_mat.vertex_color_use_as_albedo = true
	halo_mat.disable_fog = true
	halo_mat.no_depth_test = false
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(0.075, 0.075) * lamp_scale
	halo_quad.material = halo_mat
	var shift_halos := MultiMesh.new()
	shift_halos.transform_format = MultiMesh.TRANSFORM_3D
	shift_halos.use_colors = true
	shift_halos.mesh = halo_quad
	shift_halos.instance_count = 5
	for i in 5:
		shift_halos.set_instance_transform(i, Transform3D(Basis(), strip + Vector3((2 - i) * 0.035 * lamp_scale, 0, -0.012)))
		shift_halos.set_instance_color(i, (leds.get_instance_color(i) as Color) * 0.8)
	shift_halos.visible_instance_count = 0
	if not concept:
		var shift_halo_node := MultiMeshInstance3D.new()
		shift_halo_node.multimesh = shift_halos
		shift_halo_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shift_halo_node.visible = lights_on
		root.add_child(shift_halo_node)
	# Warning lamps under the dials: oil, battery, handbrake, check, high beam, indicator. They sit dim until they are lit.
	var warn_base := Vector3(0, 1.091, .659) if hopper else strip + Vector3(0.0, 0.0, 0.03)
	var warn_cols := [Color("#ff3b30"), Color("#ff3b30"), Color("#ff3b30"), Color("#ffb020"), Color("#3f8cff"), Color("#4fd45e")]
	var warns := MultiMesh.new()
	warns.transform_format = MultiMesh.TRANSFORM_3D
	warns.use_colors = true
	var wlens := BoxMesh.new()
	wlens.size = Vector3(0.022, 0.015, 0.008) * lamp_scale
	wlens.material = luminous
	warns.mesh = wlens
	warns.instance_count = 6
	var warn_halos := MultiMesh.new()
	warn_halos.transform_format = MultiMesh.TRANSFORM_3D
	warn_halos.use_colors = true
	warn_halos.mesh = halo_quad
	warn_halos.instance_count = 6
	for i in 6:
		var wat := warn_base + Vector3((-0.115 - 0.030 * (i - 3) if i >= 3 else 0.115 + 0.030 * (2 - i)) * lamp_scale, 0, -0.004)
		if hopper:
			wat.x = (i - 2.5) * .029
		warns.set_instance_transform(i, Transform3D(Basis(), wat))
		warns.set_instance_color(i, (warn_cols[i] as Color) * 0.10)
		warn_halos.set_instance_transform(i, Transform3D(Basis(), wat + Vector3(0, 0, -0.008)))
		warn_halos.set_instance_color(i, Color(0, 0, 0, 0))
	# Instrument lighting: every lit element (big dials, small dials, trip computer, digital screens) throws a soft glow of its own
	# colour onto the fascia around it, coming up as the light fades. Each spot: [centre, size, colour].
	var amber := Color(1.0, 0.72, 0.38)
	var spots: Array = []
	if not concept:
		spots.append([speed_at + Vector3.FORWARD * 0.03, 0.42 * dial_scale, amber])
		spots.append([dial_pos + Vector3.FORWARD * 0.03, 0.42 * dial_scale, amber])
	for k in int(dash[1]):
		spots.append([Vector3(cluster_x - (0.21 + k * 0.065) * dial_scale, dial_y - 0.02 * dial_scale, dash_z - 0.055), 0.26 * dial_scale, amber])
	if trip_display != null and not separate_cups:
		spots.append([trip_display.position + Vector3.FORWARD * 0.012, 0.32, Color(0.80, 1.0, 0.55)])
	if speed_readout != null and not concept:
		spots.append([speed_readout.position + Vector3.FORWARD * 0.008, 0.30 * dial_scale, Color(0.80, 1.0, 0.60)])
	if digital_screen.is_finite():
		spots.append([digital_screen + Vector3.FORWARD * 0.02, 0.24 * dial_scale, Color(0.80, 1.0, 0.60) if style != "groups" else amber])
	if concept:
		spots.append([Vector3(head.x, dial_y - .001, dash_z - .09), 0.62, Color(0.55, 0.85, 1.0)])
	var pools: MultiMesh
	# The open buggies have no horizontal dash under the lamps.
	if not hopper and not open_buggy:
		pools = _dash_pools(root, halo_mat, spots, warns, leds, Vector3(0, top_y + 0.09, dash_z - 0.13), W * 0.43, lights_on and not concept)
	var dial_glow := MultiMesh.new()
	dial_glow.transform_format = MultiMesh.TRANSFORM_3D
	dial_glow.use_colors = true
	var dial_quad := QuadMesh.new()
	dial_quad.size = Vector2.ONE
	var spot_mat := halo_mat.duplicate() as StandardMaterial3D
	spot_mat.billboard_keep_scale = true   # each glow keeps its own size (a billboard drops the instance scale otherwise)
	dial_quad.material = spot_mat
	dial_glow.mesh = dial_quad
	var dial_n := spots.size()
	dial_glow.instance_count = dial_n
	var glow_cols: Array[Color] = []
	for i in dial_n:
		var spot: Array = spots[i]
		dial_glow.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(spot[1])), spot[0]))
		dial_glow.set_instance_color(i, Color(0, 0, 0, 0))
		glow_cols.append(spot[2])
	var dial_glow_node := MultiMeshInstance3D.new()
	dial_glow_node.multimesh = dial_glow
	dial_glow_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dial_glow_node)
	# Co-driver's map light: a small warm pool over the pace notes.
	var map_glow := MeshInstance3D.new()
	var map_quad := QuadMesh.new()
	map_quad.size = Vector2(0.55, 0.55)
	var map_mat := halo_mat.duplicate() as StandardMaterial3D
	map_mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	map_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	map_mat.albedo_color = Color(1.0, 0.82, 0.5, 1.0) * 0.0
	map_mat.vertex_color_use_as_albedo = false
	map_quad.material = map_mat
	map_glow.mesh = map_quad
	map_glow.rotation = Vector3(-PI * 0.5, 0, 0)
	map_glow.position = Vector3(-head.x + 0.05, top_y + 0.125, dash_z + 0.16)
	map_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(map_glow)
	if not concept:
		var warn_node := MultiMeshInstance3D.new()
		warn_node.multimesh = warns
		warn_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warn_node.visible = lights_on
		root.add_child(warn_node)
		var warn_halo_node := MultiMeshInstance3D.new()
		warn_halo_node.multimesh = warn_halos
		warn_halo_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warn_halo_node.visible = lights_on
		root.add_child(warn_halo_node)
	if not concept:
		var bar := MultiMeshInstance3D.new()
		bar.multimesh = leds
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.visible = lights_on
		root.add_child(bar)
	var mi := MeshInstance3D.new()
	mi.mesh = b.mesh()
	mi.material_override = mat
	root.add_child(mi)   # the dash casts and receives sun shadow like every other cockpit part
	var nose: MeshInstance3D
	var nose_clip := float(P["cab_f"]) + 0.004
	if style not in ["buggy", "scorpion", "sandrail"]:
		var shell := (model["body"] as Node3D).get_child(0) as MeshInstance3D
		nose = MeshInstance3D.new()
		nose.mesh = cockpit_nose(shell.mesh, nose_clip)
		nose.material_override = shell.material_override
		nose.layers = shell.layers
		root.add_child(nose)
		if style == "groups":
			# The tall front wheel arches need their inward-facing liner when seen from behind at seat level.
			var fenders := PaperKit.Builder.new()
			for side: float in [-1.0, 1.0]:
				Coachwork.wing(null, style, P, side, float(P.L) * 0.5 - 0.8, body_c, fenders)
			_fold_overhang(fenders, float(P.L), _body_taper(style))
			var liner := MeshInstance3D.new()
			liner.mesh = fenders.mesh(true)
			liner.material_override = shell.material_override
			liner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(liner)
	# Soft cabin fill so the dash, dials and switches read instead of sitting in black shadow.
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, head.y + 0.1, head.z + 0.15)
	fill.omni_range = 1.4
	fill.omni_attenuation = 1.2
	fill.light_energy = 1.8
	fill.light_color = Color("#ffe8c8")
	fill.shadow_enabled = false
	root.add_child(fill)
	if gb.v.size() > 0:
		var gm := StandardMaterial3D.new()
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.albedo_color = Color(0.62, 0.74, 0.82, 0.16)
		gm.roughness = 1.0
		gm.metallic_specular = 0.0
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var gmi := MeshInstance3D.new()
		gmi.mesh = gb.mesh()
		gmi.material_override = gm
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(gmi)
	# Steering wheel (its own node so it turns).
	var wheel := Node3D.new()
	var look := Interior.wheel_look(style, dark, panel)
	var rim_r: float = look["r"]
	var thickness: float = look["thick"]
	const WHEEL_TILT := 0.235
	var fascia_z := dash_z - 0.17
	# The rim moves toward the fascia at the top. Leave room for a gloved grip there at full lock.
	var wheel_z := fascia_z - rim_r * sin(WHEEL_TILT) - thickness - 0.063
	var wheel_drop := 0.375 if style in ["suv", "truck", "patrol"] else 0.31
	wheel.position = Vector3(head.x, head.y - wheel_drop, wheel_z)
	wheel.rotation.x = WHEEL_TILT
	var column := PaperKit.Builder.new(20)
	var column_end := Vector3(head.x, minf(wheel.position.y - 0.045, top_y - 0.085), dash_z + 0.015)
	Coachwork.rod(column, wheel.position, column_end, 0.027, dark.darkened(0.26))
	var column_mi := MeshInstance3D.new()
	column_mi.mesh = column.mesh()
	column_mi.material_override = mat
	root.add_child(column_mi)
	root.add_child(wheel)
	if flick_pivot != null:
		root.add_child(flick_pivot)
	# Contact shadow of the rim and hub thrown onto the dash behind the wheel (down and left). The rim is a circle, so the
	# shadow ring never needs to turn with the steering.
	var wheel_shade := StandardMaterial3D.new()
	wheel_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wheel_shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wheel_shade.albedo_color = Color(0.09, 0.12, 0.17, 0.34)
	wheel_shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rim_shade := TorusMesh.new()
	rim_shade.inner_radius = rim_r - thickness * 1.3
	rim_shade.outer_radius = rim_r + thickness * 1.3
	rim_shade.rings = 24
	rim_shade.ring_segments = 6
	var hub_shade := CylinderMesh.new()
	hub_shade.top_radius = 0.05
	hub_shade.bottom_radius = 0.05
	hub_shade.height = 0.003
	for shade_mesh: Mesh in [rim_shade, hub_shade]:
		var shade_mi := MeshInstance3D.new()
		shade_mi.mesh = shade_mesh
		shade_mi.material_override = wheel_shade
		shade_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade_mi.position = wheel.position + Vector3(0.028, -0.034, 0.04)
		shade_mi.rotation.x = WHEEL_TILT + PI * 0.5
		if shade_mesh == rim_shade:
			shade_mi.scale = Vector3(1.0, 0.05, 1.0)
		root.add_child(shade_mi)
	root.add_child(kit)
	if not hopper:
		var wheel_types := {"wood":"Wood","wood_small":"WoodSmall","bakelite":"Bakelite","big":"Utility","flat":"Flat","momo":"Rally"}
		kit.wheel_name = "Concept" if concept else wheel_types[Interior.spec(style)[2]]
		kit.steering.scale = Vector3.ONE * (rim_r/.16)
		if concept:
			kit.mount("Screen", Vector3(head.x, dial_y - .021, dash_z - .06))
	kit.setup(wheel, mat)
	var rig := _build_rig(root, head, rim_r, thickness, mat)
	var needle := Node3D.new()
	needle.position = dial_pos + Vector3(0, 0, -0.012)
	needle.rotation.x = -0.5
	needle.scale = Vector3.ONE * dial_scale
	var nb := PaperKit.Builder.new(23)
	nb.card(PaperKit.rect(0.012, 0.08, 0, 0), Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), Color("#c8553d"), {"thick": 0.004, "edge": 0.0, "lip": 0.0})
	var nmi := MeshInstance3D.new()
	nmi.mesh = nb.mesh()
	nmi.material_override = mat
	var npiv := Node3D.new()
	npiv.add_child(nmi)
	needle.add_child(npiv)
	root.add_child(needle)
	needle.visible = not style.begins_with("concept_")
	if trip_display:
		root.add_child(trip_display)
	if speed_pivot:
		root.add_child(speed_pivot)
	var displays: Array[ShaderMaterial] = []
	var rpm_readout: Label3D
	if style.begins_with("concept_"):
		var at := Vector3(head.x, dial_y - .021, dash_z - .06)
		var dashboard := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(.51,.195,.023)
		dashboard.mesh = plate
		dashboard.position = at
		var screen_mat := StandardMaterial3D.new()
		screen_mat.albedo_color = Color("#08161e")
		screen_mat.roughness = .3
		dashboard.material_override = screen_mat
		root.add_child(dashboard)
		var theme_id: int = {"concept_apex":0, "concept_halo":1, "concept_aurelia":2, "concept_relay":3, "concept_wedge":4}[style]
		var ink: Color = [Color("#74ffe1"), Color("#edfaff"), Color.WHITE, Color("#202d10"), Color("#ffbd45")][theme_id]
		for is_rim in [false, true]:
			var lcd_panel := MeshInstance3D.new()
			var lcd_quad := QuadMesh.new()
			lcd_quad.size = Vector2(.112,.022) if is_rim else Vector2(.485,.136)
			lcd_panel.mesh = lcd_quad
			lcd_panel.rotation.y = PI
			lcd_panel.position = Vector3(0, rim_r * .92, -.045) if is_rim else at + Vector3(0,.020,-.016)
			var display := ShaderMaterial.new()
			display.shader = preload("res://shaders/concept_display.gdshader")
			display.set_shader_parameter("layout_id", theme_id)
			display.set_shader_parameter("wheel_strip", is_rim)
			lcd_panel.material_override = display
			displays.append(display)
			(wheel if is_rim else root).add_child(lcd_panel)
		speed_readout.position = at + Vector3(.096,.010,-.021)
		speed_readout.pixel_size = .00119
		speed_readout.modulate = ink
		speed_readout.visible = theme_id != 3
		gear_readout.position = at + Vector3(-.144,.010,-.021)
		gear_readout.pixel_size = .00135
		gear_readout.modulate = Color("#ff8754") if theme_id == 0 else ink
		rpm_readout = Label3D.new()
		rpm_readout.rotation.y = PI
		rpm_readout.position = at + Vector3(.0,.058,-.022)
		rpm_readout.font_size = 32
		rpm_readout.pixel_size = .00068
		rpm_readout.modulate = ink
		rpm_readout.outline_size = 0
		root.add_child(rpm_readout)
	var screen := {}
	if style not in ["buggy", "scorpion", "sandrail"]:
		var sb: Vector2 = _cabin_outline(P, top_y)[1]
		var st: Vector2 = _cabin_outline(P, top_y)[2]
		var hxs: float = (W * 0.84) * 0.5 - 0.015
		screen = {"sides": side_panes, "canopy": concept, "o": Vector3(-hxs, sb.y, sb.x), "ex": Vector3(2.0 * hxs, 0, 0), "ey": Vector3(0, st.y - sb.y, st.x - sb.x), "head": head}
	return {"last_gear": -1, "last_speed": -1, "pools": pools, "bar": -1, "flags": -1, "darkness": -1.0, "displays": displays, "rpm_readout": rpm_readout, "screen": screen, "root": root, "nose": nose, "nose_clip": nose_clip, "wheel": wheel, "rig": rig, "needle": npiv, "speed_hand": speed_mesh, "trip_display": trip_display, "pace_at": pace_at, "dial_glow": dial_glow, "dial_n": dial_n, "glow_cols": glow_cols, "map_glow": map_mat, "shift_leds": leds, "shift_halos": shift_halos, "warn_leds": warns, "flick": flick_pivot, "flick_at": Vector3(-0.15, top_y + 0.02, dash_z - 0.155), "light_at": light_at, "light_button": light_button, "warn_halos": warn_halos, "warn_cols": warn_cols, "gear_readout": gear_readout, "speed_readout": speed_readout}
