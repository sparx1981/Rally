class_name Interior
extends RefCounted
## Per-car cockpit character. Every car keeps its own dashboard (CarModel.DASHBOARDS); this adds what makes each era
## feel different from the driver's seat: seat covers and shells, door cards, fascia details and the steering wheel.
##
## Eras: "vintage" (chrome, wood, bakelite), "groupb" (stripped, riveted, toggle rows, pace-note kit),
## "modern" (carbon, display, shells with harness slots, flat-bottom wheel) and "utility" (vinyl bench, grab handle, diff-lock).
## Each style maps to [era, seat cover, wheel, extra] below; seat colours come from the car's own livery.

const SPEC := {
	"classic": ["vintage", "tartan", "wood", "radio"], "mini": ["vintage", "stripe", "wood_small", "toggles"],
	"beetle": ["vintage", "piped", "bakelite", "radio"], "capri": ["vintage", "check", "momo", "radio"],
	"escort": ["vintage", "check", "momo", "halda"], "estate": ["vintage", "bench", "wood", "radio"],
	"stratos": ["groupb", "bucket_stripe", "momo", "halda"], "groupb_rwd": ["groupb", "bucket_check", "momo", "toggles"],
	"quattro": ["groupb", "bucket_check", "momo", "halda"], "t16": ["groupb", "bucket_stripe", "momo", "toggles"],
	"m1": ["groupb", "piped", "momo", "halda"], "r5": ["groupb", "bucket_stripe", "momo", "toggles"],
	"sixr4": ["groupb", "bucket_check", "momo", "halda"], "celica": ["groupb", "bucket_stripe", "momo", "toggles"],
	"gtv6": ["groupb", "piped", "wood", "halda"], "berlinette": ["vintage", "tartan", "wood", "radio"],
	"pikes": ["groupb", "bucket_check", "momo", "toggles"], "e36": ["modern", "bucket_check", "flat", "display"],
	"gt4": ["modern", "bucket_stripe", "flat", "display"], "integrale": ["modern", "bucket_stripe", "flat", "switches"],
	"impreza": ["modern", "bucket_check", "flat", "switches"], "evo": ["modern", "bucket_stripe", "flat", "switches"],
	"cossie": ["modern", "bucket_check", "flat", "display"], "wrc": ["modern", "bucket_stripe", "flat", "display"],
	"rally2": ["modern", "bucket_stripe", "flat", "display"], "rally1": ["modern", "bucket_check", "flat", "display"],
	"groups": ["modern", "bucket_stripe", "flat", "display"],
	"truck": ["utility", "bench", "big", "grab"], "suv": ["utility", "bench", "big", "grab"],
	"patrol": ["utility", "bench", "big", "grab"], "buggy": ["utility", "bucket_stripe", "big", "grab"],
}


static func spec(style: String) -> Array:
	return SPEC.get(style, ["modern", "bucket_stripe", "momo", "switches"])


## Steering wheel look: radius, rim thickness and colour, spoke angles, flat bottom, drilled spokes, paddles, chrome ring.
static func wheel_look(style: String, dark: Color, panel: Color) -> Dictionary:
	var w: String = spec(style)[2]
	match w:
		"wood": return {"r": 0.18, "thick": 0.011, "rim": Color("#8a5a34"), "spokes": [-1.45, 1.45], "hub": Color("#b5afa0"), "ring": true}
		"wood_small": return {"r": 0.15, "thick": 0.011, "rim": Color("#6a4a30"), "spokes": [-1.5, 1.5, PI], "hub": Color("#b5afa0"), "ring": true}
		"bakelite": return {"r": 0.19, "thick": 0.009, "rim": Color("#2e2a26"), "spokes": [-1.1, 1.1, PI], "hub": Color("#c9c2b0"), "ring": true}
		"momo": return {"r": 0.16, "thick": 0.019, "rim": dark, "spokes": [-1.12, 1.12, PI], "hub": panel.lightened(0.15), "drilled": true}
		"flat": return {"r": 0.15, "thick": 0.02, "rim": Color("#1f2023"), "spokes": [-1.25, 1.25], "hub": Color("#2b2d31"), "flat": true, "paddles": true}
		"big": return {"r": 0.20, "thick": 0.02, "rim": Color("#2a2826"), "spokes": [-0.78, 0.78, -2.36, 2.36], "hub": Color("#3a3836")}
	return {"r": 0.17, "thick": 0.018, "rim": dark, "spokes": [-1.12, 1.12, PI], "hub": panel.lightened(0.15)}


## Adds seat covers, door cards and fascia details to `b`. `c` holds the cockpit's measurements.
static func apply(b: PaperKit.Builder, style: String, car: Dictionary, c: Dictionary) -> void:
	var sp := spec(style)
	var head: Vector3 = c["head"]
	var top_y: float = c["top_y"]
	var floor_y: float = c["floor_y"]
	var hx: float = c["hx"]
	var W: float = c["W"]
	var dash_z: float = c["dash_z"]
	var accent: Color = car["accent"]
	var body: Color = car["body"]
	var I := Transform3D()
	var cream := Color("#e8dfc8")
	var ink := Color("#1d1b1a")
	var base_cover: Color = Color("#4a3f38") if sp[0] == "vintage" else (ink if sp[0] != "utility" else Color("#3c3a38"))
	for sx: float in [head.x, -head.x]:
		_seat(b, str(sp[1]), sx, top_y, floor_y, head, accent, body, base_cover, cream, ink)
	_doors(b, str(sp[0]), hx, top_y, floor_y, head, accent, body, ink)
	_fascia(b, str(sp[0]), str(sp[3]), W, top_y, floor_y, dash_z, head, accent, body, ink, cream)


static func _seat(b: PaperKit.Builder, kind: String, sx: float, top_y: float, floor_y: float, head: Vector3, accent: Color, body: Color, base: Color, cream: Color, ink: Color) -> void:
	var I := Transform3D()
	var z := head.z - 0.226            # just proud of the seat-back front face
	var cy := top_y - 0.08
	var cush_y := floor_y + 0.268
	var panel := base
	match kind:
		"tartan":
			panel = Color("#7a6a52")
			b.box(Vector3(sx, cy, z), Vector3(0.40, 0.62, 0.008), I, panel)
			for k in 6:
				b.box(Vector3(sx - 0.165 + k * 0.066, cy, z + 0.004), Vector3(0.012, 0.62, 0.004), I, accent)
			for k in 7:
				b.box(Vector3(sx, cy - 0.27 + k * 0.09, z + 0.005), Vector3(0.40, 0.011, 0.004), I, cream.darkened(0.15))
			b.box(Vector3(sx, cush_y, head.z + 0.04), Vector3(0.40, 0.008, 0.5), I, panel)
		"stripe", "bucket_stripe":
			b.box(Vector3(sx, cy, z), Vector3(0.40, 0.62, 0.008), I, base.lightened(0.04))
			for k: float in [-0.085, 0.085]:
				b.box(Vector3(sx + k, cy, z + 0.005), Vector3(0.055, 0.62, 0.004), I, accent)
				b.box(Vector3(sx + k, cush_y + 0.004, head.z + 0.04), Vector3(0.055, 0.006, 0.5), I, accent)
		"check", "bucket_check":
			b.box(Vector3(sx, cy, z), Vector3(0.40, 0.62, 0.008), I, base.lightened(0.05))
			for row in 7:
				for col in 5:
					if (row + col) % 2 == 0:
						b.box(Vector3(sx - 0.14 + col * 0.07, cy - 0.255 + row * 0.085, z + 0.005), Vector3(0.062, 0.076, 0.004), I, accent.lerp(cream, 0.25))
			for col in 5:
				for row in 5:
					if (row + col) % 2 == 0:
						b.box(Vector3(sx - 0.14 + col * 0.07, cush_y + 0.004, head.z - 0.1 + row * 0.1), Vector3(0.062, 0.006, 0.09), I, accent.lerp(cream, 0.25))
		"piped", "bench":
			b.box(Vector3(sx, cy, z), Vector3(0.40, 0.62, 0.008), I, base.lightened(0.10))
			var pipe := cream.darkened(0.1)
			for xs: float in [-0.19, 0.19]:
				b.box(Vector3(sx + xs, cy, z + 0.005), Vector3(0.008, 0.62, 0.006), I, pipe)
			for ys: float in [-0.30, 0.30]:
				b.box(Vector3(sx, cy + ys, z + 0.005), Vector3(0.40, 0.008, 0.006), I, pipe)
			for k in 3:   # tufted buttons / stitched channels
				b.box(Vector3(sx - 0.1 + k * 0.1, cy, z + 0.005), Vector3(0.006, 0.54, 0.004), I, pipe)
			if kind == "bench":
				for k in 4:
					b.box(Vector3(sx, cush_y + 0.004, head.z - 0.05 + k * 0.12), Vector3(0.40, 0.006, 0.006), I, pipe)
	if kind.begins_with("bucket"):
		# Race shell: raised side bolsters, head wings, a cut-out for the harness and a belt-slot above each shoulder.
		var shell := ink.lerp(body, 0.18)
		for xs: float in [-0.255, 0.255]:
			b.box(Vector3(sx + xs, cy - 0.04, head.z - 0.14), Vector3(0.06, 0.52, 0.2), I, shell)
			b.box(Vector3(sx + xs * 0.97, cy + 0.27, head.z - 0.17), Vector3(0.05, 0.2, 0.14), I, shell)
		b.box(Vector3(sx, cush_y - 0.01, head.z + 0.3), Vector3(0.46, 0.05, 0.1), I, shell)      # front bolster
		for xs: float in [-0.1, 0.1]:
			b.box(Vector3(sx + xs, cy + 0.20, z + 0.004), Vector3(0.05, 0.012, 0.006), I, ink)     # shoulder-belt slots
		b.box(Vector3(sx, cy + 0.33, z + 0.002), Vector3(0.22, 0.12, 0.008), I, accent)             # headrest pad
	b.box(Vector3(sx, cy + 0.33, z + 0.008), Vector3(0.14, 0.012, 0.004), I, cream)


static func _doors(b: PaperKit.Builder, era: String, hx: float, top_y: float, floor_y: float, head: Vector3, accent: Color, body: Color, ink: Color) -> void:
	var I := Transform3D()
	var chrome := Color("#b9bdc1")
	for xs: float in [-1.0, 1.0]:
		var x := xs * (hx - 0.06)
		var inward := -xs
		match era:
			"vintage":
				b.box(Vector3(x, top_y - 0.16, head.z + 0.28), Vector3(0.05, 0.05, 0.34), I, Color("#4a3f38"))        # armrest
				b.box(Vector3(x + inward * 0.03, top_y - 0.06, head.z + 0.12), Vector3(0.05, 0.012, 0.012), I, chrome)  # winder
				b.box(Vector3(x + inward * 0.06, top_y - 0.06, head.z + 0.12), Vector3(0.016, 0.016, 0.016), I, ink)
				b.box(Vector3(x + inward * 0.02, top_y - 0.02, head.z + 0.4), Vector3(0.03, 0.02, 0.1), I, chrome)    # door handle
				b.box(Vector3(x, floor_y + 0.28, head.z + 0.3), Vector3(0.012, 0.012, 0.44), I, chrome)                 # trim strip
			"groupb":
				b.box(Vector3(x, floor_y + 0.27, head.z + 0.3), Vector3(0.01, 0.30, 0.48), I, Color("#8d9094"))       # bare alloy card
				for k in 3:
					b.box(Vector3(x + inward * 0.008, floor_y + 0.27, head.z + 0.14 + k * 0.15), Vector3(0.008, 0.08, 0.08), I, ink.darkened(0.2))  # lightening holes
				b.box(Vector3(x + inward * 0.01, top_y - 0.06, head.z + 0.14), Vector3(0.02, 0.012, 0.16), I, Color("#4a4d50"))  # strap
			"modern":
				b.box(Vector3(x, floor_y + 0.27, head.z + 0.3), Vector3(0.01, 0.30, 0.48), I, Color("#1c1d20"))       # carbon card
				for r in 4:
					for q in 5:
						if (r + q) % 2 == 0:
							b.box(Vector3(x + inward * 0.006, floor_y + 0.15 + r * 0.075, head.z + 0.1 + q * 0.09), Vector3(0.006, 0.07, 0.08), I, Color("#2a2c30"))
				b.box(Vector3(x + inward * 0.01, top_y - 0.06, head.z + 0.14), Vector3(0.02, 0.012, 0.16), I, accent)   # pull
			"utility":
				b.box(Vector3(x, floor_y + 0.25, head.z + 0.3), Vector3(0.012, 0.30, 0.5), I, Color("#55585c"))
				b.box(Vector3(x + inward * 0.02, floor_y + 0.16, head.z + 0.3), Vector3(0.03, 0.1, 0.34), I, Color("#2e2f31"))   # bottle bin
				b.box(Vector3(x + inward * 0.01, top_y - 0.05, head.z + 0.16), Vector3(0.02, 0.05, 0.2), I, Color("#7a7a6a"))   # grab strap


static func _fascia(b: PaperKit.Builder, era: String, extra: String, W: float, top_y: float, floor_y: float, dash_z: float, head: Vector3, accent: Color, body: Color, ink: Color, cream: Color) -> void:
	var I := Transform3D()
	var chrome := Color("#b9bdc1")
	var zf := dash_z - 0.158
	match era:
		"vintage":
			b.box(Vector3(-W * 0.2, top_y - 0.018, zf), Vector3(W * 0.34, 0.07, 0.008), I, Color("#8a5a34"))     # veneer strip
			for k: float in [-1.0, 1.0]:
				b.box(Vector3(-W * 0.2, top_y - 0.018 + k * 0.038, zf - 0.004), Vector3(W * 0.34, 0.006, 0.004), I, chrome)
		"groupb":
			b.box(Vector3(-W * 0.2, top_y - 0.02, zf), Vector3(W * 0.36, 0.08, 0.008), I, Color("#8d9094"))     # bare alloy fascia
			for k in 8:
				b.box(Vector3(-W * 0.2 - W * 0.15 + k * W * 0.043, top_y - 0.02, zf - 0.004), Vector3(0.007, 0.007, 0.004), I, Color("#e0e3e6"))   # rivets
		"modern":
			b.box(Vector3(-W * 0.2, top_y - 0.02, zf), Vector3(W * 0.36, 0.08, 0.008), I, Color("#1c1d20"))
			for k in 8:
				b.box(Vector3(-W * 0.2 - W * 0.15 + k * W * 0.043, top_y - 0.02, zf - 0.004), Vector3(W * 0.02, 0.07, 0.003), I, Color("#2b2d31"))   # weave
		"utility":
			b.box(Vector3(-W * 0.2, top_y - 0.02, zf), Vector3(W * 0.36, 0.08, 0.008), I, body.darkened(0.35))
	match extra:
		"radio":
			b.box(Vector3(-0.02, top_y - 0.06, zf - 0.01), Vector3(0.2, 0.075, 0.02), I, chrome)
			b.box(Vector3(-0.02, top_y - 0.06, zf - 0.022), Vector3(0.11, 0.032, 0.006), I, cream)
			for k: float in [-1.0, 1.0]:
				b.box(Vector3(-0.02 + k * 0.083, top_y - 0.06, zf - 0.024), Vector3(0.022, 0.022, 0.016), I, ink)
		"halda":
			# Halda-style twin tripmeter on a bracket over the co-driver's knees, with a stopwatch beside it.
			b.box(Vector3(-head.x * 0.7 - 0.12, top_y - 0.07, zf - 0.02), Vector3(0.18, 0.08, 0.05), I, Color("#2a2c30"))
			b.box(Vector3(-head.x * 0.7 - 0.12, top_y - 0.07, zf - 0.047), Vector3(0.15, 0.04, 0.006), I, cream)
			b.box(Vector3(-head.x * 0.7 + 0.04, top_y - 0.07, zf - 0.02), Vector3(0.07, 0.07, 0.04), I, Color("#d8d4cc"))
		"toggles":
			for k in 7:
				var tx := -W * 0.2 - 0.14 + k * 0.047
				b.box(Vector3(tx + 0.006, top_y - 0.103, zf - 0.0015), Vector3(0.016, 0.034, 0.004), I, Color("#232a33"))   # drop shadow, down and left
				b.box(Vector3(tx, top_y - 0.112, zf - 0.003), Vector3(0.022, 0.012, 0.006), I, Color("#2a2f36"))   # nut at the lever base
				b.box(Vector3(tx, top_y - 0.098, zf - 0.012), Vector3(0.014, 0.034, 0.02), I, [Color("#d8d4cc"), Color("#e8b04a"), Color("#c8553d")][k % 3])
		"switches":
			for k in 5:
				b.box(Vector3(-W * 0.2 - 0.1 + k * 0.05 + 0.006, top_y - 0.104, zf - 0.004), Vector3(0.042, 0.032, 0.006), I, Color("#232a33"))   # drop shadow under each rocker
				b.box(Vector3(-W * 0.2 - 0.1 + k * 0.05, top_y - 0.098, zf - 0.012), Vector3(0.04, 0.03, 0.012), I, ink.lerp(accent, 0.12))
				b.box(Vector3(-W * 0.2 - 0.1 + k * 0.05, top_y - 0.088, zf - 0.02), Vector3(0.036, 0.008, 0.006), I, accent if k % 2 == 0 else Color("#e0e3e6"))
		"display":
			b.box(Vector3(-0.02, top_y - 0.06, zf - 0.01), Vector3(0.15, 0.085, 0.016), I, ink)
			b.box(Vector3(-0.02, top_y - 0.056, zf - 0.02), Vector3(0.13, 0.062, 0.004), I, Color("#2a4a5a"))
			for k in 3:
				b.box(Vector3(-0.02, top_y - 0.056 - 0.02 + k * 0.02, zf - 0.024), Vector3(0.1 - k * 0.02, 0.004, 0.002), I, Color("#9fe0c0"))
		"grab":
			# Passenger grab handle and a CB radio on its hook.
			for k: float in [-1.0, 1.0]:
				b.box(Vector3(-W * 0.3 + k * 0.1, top_y + 0.04, zf - 0.03), Vector3(0.02, 0.07, 0.05), I, ink)
			b.box(Vector3(-W * 0.3, top_y + 0.075, zf - 0.055), Vector3(0.22, 0.026, 0.026), I, ink)
			b.box(Vector3(-0.02, top_y - 0.07, zf - 0.02), Vector3(0.16, 0.06, 0.04), I, Color("#3a3c40"))
			b.box(Vector3(-0.02 + 0.07, top_y - 0.085, zf - 0.045), Vector3(0.012, 0.09, 0.012), I, ink)
			b.box(Vector3(0.2, floor_y + 0.4, head.z + 0.25), Vector3(0.03, 0.24, 0.03), I, Color("#e8c05a"))   # diff-lock lever
