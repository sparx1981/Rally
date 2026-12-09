"""Trackside barriers for make_props.py: FIA jersey concrete, galvanised armco with posts and bolts, wire fence.

Each piece is one repeatable section laid along +x, centred on x = 0, standing on y = 0. The side facing the road is -z
(the game turns +z to point away from the road and stretches x to fit the gap). Colour marker #ff00ff = the paint stripe.
"""
import math, random


def register(Prop, lin):
    B = {}

    def extrude(p, profile, x0, x1, col, caps=True, cap_col=None):
        """Prism along x from a closed (z, y) profile; per-edge normals point out of the section."""
        n = len(profile)
        area = sum(profile[i][0] * profile[(i + 1) % n][1] - profile[(i + 1) % n][0] * profile[i][1] for i in range(n)) / 2
        sgn = 1.0 if area > 0 else -1.0
        c = lin(col)
        for i in range(n):
            a, b = profile[i], profile[(i + 1) % n]
            tz, ty = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(tz, ty) or 1.0
            nrm = (0, sgn * -tz / ln, sgn * ty / ln)
            # (z, y) -> godot (x, y, z)
            p._face([(x0, a[1], a[0]), (x1, a[1], a[0]), (x1, b[1], b[0]), (x0, b[1], b[0])], c, nrm)
        if caps:
            cc = lin(cap_col or col)
            p._face([(x0, q[1], q[0]) for q in profile], cc, (-1, 0, 0))
            p._face([(x1, q[1], q[0]) for q in profile], cc, (1, 0, 0))

    # ---------------------------------------------------------------- jersey barrier
    def jersey(name, L=3.0, stripe=True):
        p = Prop(name)
        concrete, dark = "#bfbab0", "#9d988d"
        prof = [(-0.30, 0.0), (0.30, 0.0), (0.30, 0.07), (0.22, 0.25), (0.13, 0.60), (0.10, 0.82), (-0.10, 0.82), (-0.13, 0.60), (-0.22, 0.25), (-0.30, 0.07)]
        extrude(p, prof, -L / 2, L / 2, concrete, True, dark)
        if stripe:
            # painted band across the upper slope, lifted a hair off the concrete so it prints cleanly
            band = [(-0.1335, 0.58), (0.1335, 0.58), (0.106, 0.76), (-0.106, 0.76)]
            e = 0.008
            band = [(z + (e if z > 0 else -e), y) for z, y in band]
            extrude(p, band, -L / 2 + 0.01, L / 2 - 0.01, "#ff00ff", False)
        # forklift pockets and the joint gap between sections
        for sz in (-1, 1):
            for x in (-L * 0.3, L * 0.3):
                p.box((x, 0.12, sz * 0.305), (0.34, 0.09, 0.02), "#6f6b63")
        p.box((-L / 2 + 0.012, 0.41, 0), (0.024, 0.82, 0.62), "#74706a")
        for sz in (-1, 1):      # road grime band along the foot, and moss in the shaded corners
            p.wear_mode = True
            p.box((0, 0.045, sz * 0.305), (L, 0.09, 0.012), "#6a665e")
            p.wear_mode = False
        rg = random.Random(9)
        for _ in range(4):
            sz = rg.choice((-1, 1))
            p.wear_mode = True
            p.box((rg.uniform(-L / 2 + 0.3, L / 2 - 0.3), 0.14, sz * 0.272), (rg.uniform(0.2, 0.5), 0.1, 0.012), "#7d8a5a")
            p.wear_mode = False
        rng = random.Random(5)
        for _ in range(7):      # chipped corners and tyre scuffs
            sz = rng.choice((-1, 1))
            p.box((rng.uniform(-L / 2 + 0.2, L / 2 - 0.2), rng.uniform(0.05, 0.35), sz * rng.uniform(0.26, 0.30)), (rng.uniform(0.08, 0.2), rng.uniform(0.04, 0.09), 0.025), "#7a766d")
        return p
    B["jersey_seg"] = lambda: jersey("jersey_seg", 3.0, True)

    # ---------------------------------------------------------------- armco
    def armco(name, L=4.0):
        p = Prop(name)
        zinc, post, bolt = "#b4bcc2", "#6d7174", "#4a4d52"
        zr = -0.10              # the rail stands this far on the road side of the post
        # W-beam: two rounded ridges, drawn as one closed profile with a little thickness
        front = [(zr - 0.0, 0.40), (zr - 0.035, 0.44), (zr - 0.035, 0.50), (zr, 0.545), (zr, 0.575), (zr - 0.035, 0.615), (zr - 0.035, 0.68), (zr, 0.72), (zr + 0.0, 0.74)]
        th = 0.012
        prof = front + [(z + th, y) for z, y in reversed(front)]
        extrude(p, prof, -L / 2, L / 2, zinc, True, "#8a9298")
        # post with its block-out spacer, plus a splice overlap at each end held by eight bolts
        p.box((0, 0.42, 0.0), (0.10, 0.84, 0.10), post)
        p.box((0, 0.56, -0.05), (0.12, 0.20, 0.10), "#5c6064")
        p.box((0, 0.84, 0.0), (0.12, 0.012, 0.12), "#85898e")
        for x in (-0.1, 0.1):
            for y in (0.52, 0.68):
                p.box((x, y, zr - 0.05), (0.03, 0.03, 0.02), bolt)
        rr = random.Random(int(L * 10))
        for _ in range(11):   # rust blooming from the bolts, the lower ridge and the top edge
            rust = rr.choice(("#8f5434", "#a2643e", "#76452c"))
            y = rr.choice((0.43, 0.47, 0.70, 0.73))
            p.wear_mode = True
            p.box((rr.uniform(-L / 2 + 0.25, L / 2 - 0.25), y, zr - 0.039), (rr.uniform(0.12, 0.5), rr.uniform(0.025, 0.07), 0.01), rust)
            p.wear_mode = False
        for x in (-0.1, 0.1):
            for y in (0.52, 0.68):
                p.wear_mode = True
                p.box((x, y - 0.03, zr - 0.04), (0.035, 0.09, 0.008), "#8f5434")   # a weep of rust under each bolt
                p.wear_mode = False
        p.box((0, 0.84, 0.0), (0.13, 0.014, 0.13), "#8f5434")
        for sx in (-1, 1):
            xs = sx * (L / 2 - 0.12)
            p.box((xs, 0.57, zr - 0.036), (0.30, 0.30, 0.012), "#aab2b8")     # splice plate
            for k in range(4):
                p.box((xs + (k - 1.5) * 0.065 * sx, 0.5 + (k % 2) * 0.14, zr - 0.05), (0.028, 0.028, 0.02), bolt)
        return p
    B["armco_seg"] = lambda: armco("armco_seg", 4.0)

    # ---------------------------------------------------------------- wire fence
    def wire(name, L=4.0):
        p = Prop(name)
        wood, steel = "#8a6a48", "#6b6f74"
        # a stout post at the middle, a lighter one at each end, and a brace every section
        p.box((0, 0.65, 0), (0.13, 1.3, 0.13), wood)
        p.box((0, 1.31, 0), (0.15, 0.03, 0.15), "#6e5238")
        for sx in (-1, 1):
            p.box((sx * (L / 2 - 0.04), 0.55, 0), (0.07, 1.1, 0.07), wood)
        p.beam((-L / 4, 0.1, 0.0), (0, 1.15, 0.0), 0.05, wood)
        # five strands with a sag between the posts, a barb knot every 15 cm
        for k, y in enumerate((0.3, 0.62, 0.94, 1.22)):
            pts = []
            for i in range(5):
                t = i / 4
                x = -L / 2 + t * L
                sag = 0.045 * (1 - (2 * ((t * 2) % 1) - 1) ** 2)   # sag in each half
                pts.append((x, y - sag, -0.045))
            for i in range(4):
                p.beam(pts[i], pts[i + 1], 0.012, steel)
            for i in range(1, 4, 2):
                p.box((pts[i][0], pts[i][1], -0.05), (0.03, 0.03, 0.02), "#4b4e52")
        p.box((-L * 0.25, 0.74, -0.05), (0.014, 1.0, 0.014), steel)    # a stay between the strands
        return p
    B["wire_fence_seg"] = lambda: wire("wire_fence_seg", 4.0)
    return B
