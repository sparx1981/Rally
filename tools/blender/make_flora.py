"""Plants, hedges and extra buildings for make_props.py (imported by it; run make_props.py to build them).

Plants follow the game's papercraft look: crossed cut-out cards with a little thickness. Everything is authored in
Godot terms (y up, metres, origin on the ground) and converted by Prop._face.
"""
import math, random
from mathutils import Vector
from make_nature import bark_trunk


def register(Prop, lin):
    B = {}

    # ---------------------------------------------------------------- card helpers
    def rot_y(v, a):
        c, s = math.cos(a), math.sin(a)
        return (v[0] * c + v[2] * s, v[1], -v[0] * s + v[2] * c)

    def card(p, pts, thick, col, yaw=0.0, off=(0, 0, 0)):
        """A flat cut-out (polygon pts in the card's own xy plane) with thickness, turned by yaw about y."""
        n = len(pts)
        cx = sum(q[0] for q in pts) / n
        cy = sum(q[1] for q in pts) / n
        h = thick / 2

        def T(x, y, z):
            r = rot_y((x, y, z), yaw)
            return (r[0] + off[0], r[1] + off[1], r[2] + off[2])

        def N(x, y, z):
            return rot_y((x, y, z), yaw)
        c = lin(col)
        p._face([T(q[0], q[1], h) for q in pts], c, N(0, 0, 1))
        p._face([T(q[0], q[1], -h) for q in pts], c, N(0, 0, -1))
        for i in range(n):
            a, b = pts[i], pts[(i + 1) % n]
            ex, ey = b[0] - a[0], b[1] - a[1]
            nx, ny = ey, -ex
            if (((a[0] + b[0]) / 2 - cx) * nx + ((a[1] + b[1]) / 2 - cy) * ny) < 0:
                nx, ny = -nx, -ny
            p._face([T(a[0], a[1], h), T(b[0], b[1], h), T(b[0], b[1], -h), T(a[0], a[1], -h)], c, N(nx, ny, 0))

    def blob(cx, cy, rx, ry, n=14, jit=0.1, seed=1):
        r = random.Random(seed)
        out = []
        for i in range(n):
            a = math.tau * i / n
            k = 1.0 + r.uniform(-jit, jit)
            out.append((cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k))
        return out

    def rect(cx, y0, w, h):
        return [(cx - w / 2, y0), (cx + w / 2, y0), (cx + w / 2, y0 + h), (cx - w / 2, y0 + h)]

    def crossed(p, pts, thick, col, yaws=(0.3, 0.3 + math.pi / 2), off=(0, 0, 0)):
        for y in yaws:
            card(p, pts, thick, col, y, off)

    def leaf(x0, y0, length, width, ang, droop=0.0, n=6):
        """A tapered leaf/blade from (x0,y0) along angle ang, optionally curving down."""
        pts_l, pts_r = [], []
        for i in range(n + 1):
            t = i / n
            a = ang - droop * t * t
            px = x0 + math.cos(a) * length * t
            py = y0 + math.sin(a) * length * t - droop * t * t * length * 0.3
            w = width * math.sin(math.pi * min(0.9, t * 0.9 + 0.1)) * (1 - t * 0.5)
            nx, ny = -math.sin(a), math.cos(a)
            pts_l.append((px + nx * w, py + ny * w))
            pts_r.append((px - nx * w, py - ny * w))
        return pts_l + pts_r[::-1]

    # ---------------------------------------------------------------- trees
    def oak():
        p = Prop("tree_oak")
        bark_trunk(p, lin, 0, 0, 3.0, 0.34, 0.22, "#7a553a", 101, lean=(-0.05, 0.0))
        bark_trunk(p, lin, -0.12, 0, 1.5, 0.12, 0.07, "#7a553a", 102, y0=1.7, lean=(-0.45, 0.1), n=6, rings=3, flare=0.0)
        for yaw in (0.3, 0.3 + math.pi / 2):
            card(p, blob(0, 3.6, 2.5, 1.7, 18, 0.1, 3), 0.15, "#3d6a33", yaw)
            card(p, blob(-0.5, 3.9, 1.5, 1.0, 14, 0.12, 4), 0.03, "#5c8c42", yaw, (0, 0, 0.1))
            card(p, blob(0.8, 4.3, 0.8, 0.5, 10, 0.12, 5), 0.03, "#7aa653", yaw, (0, 0, 0.13))
        return p
    B["tree_oak"] = oak

    def willow():
        p = Prop("tree_willow")
        rnd = random.Random(7)
        bark_trunk(p, lin, 0, 0, 3.2, 0.32, 0.2, "#6a5642", 103, lean=(0.06, 0.0))
        for yaw in (0.3, 0.3 + math.pi / 2):
            card(p, blob(0, 3.5, 2.1, 1.2, 16, 0.1, 6), 0.12, "#7ea35a", yaw)
            for i in range(9):
                x = -1.9 + i * 0.475
                ln = 2.2 - abs(x) * 0.45 + rnd.uniform(-0.2, 0.2)
                card(p, [(x - 0.11, 3.4 - abs(x) * 0.15), (x + 0.11, 3.4 - abs(x) * 0.15), (x + 0.04, 3.4 - ln), (x - 0.04, 3.4 - ln)],
                     0.05, "#96b86c" if i % 2 else "#86aa5e", yaw, (0, 0, 0.1 if i % 2 else -0.1))
        return p
    B["tree_willow"] = willow

    def poplar():
        p = Prop("tree_poplar")
        bark_trunk(p, lin, 0, 0, 2.4, 0.2, 0.14, "#8a7c68", 104)
        for yaw in (0.2, 0.2 + math.pi / 2):
            card(p, blob(0, 5.0, 1.05, 3.6, 16, 0.07, 11), 0.12, "#4a7637", yaw)
            card(p, blob(-0.15, 5.4, 0.6, 2.4, 12, 0.08, 12), 0.03, "#6f9c48", yaw, (0, 0, 0.08))
        return p
    B["tree_poplar"] = poplar

    def cypress():
        p = Prop("tree_cypress")
        flame = [(0, 6.6), (0.35, 5.5), (0.75, 4.0), (0.95, 2.4), (0.8, 0.9), (0.4, 0.4), (-0.4, 0.4), (-0.8, 0.9), (-0.95, 2.4), (-0.75, 4.0), (-0.35, 5.5)]
        bark_trunk(p, lin, 0, 0, 1.0, 0.16, 0.12, "#6a5240", 105, rings=3)
        for yaw in (0.4, 0.4 + math.pi / 2):
            card(p, flame, 0.12, "#2c4a30", yaw)
            card(p, [(0, 5.8), (0.3, 4.4), (0.4, 2.8), (0.1, 1.4), (-0.25, 2.8), (-0.3, 4.4)], 0.03, "#3f6640", yaw, (0, 0, 0.08))
        return p
    B["tree_cypress"] = cypress

    def olive():
        p = Prop("tree_olive")
        bark_trunk(p, lin, 0, 0, 1.6, 0.3, 0.2, "#7c6a54", 106, lean=(0.1, 0.0), flare=0.5)
        bark_trunk(p, lin, 0.0, 0, 1.2, 0.14, 0.08, "#7c6a54", 107, y0=1.4, lean=(0.5, 0.0), n=6, rings=3, flare=0.0)
        bark_trunk(p, lin, 0.0, 0, 1.2, 0.14, 0.08, "#7c6a54", 108, y0=1.4, lean=(-0.55, 0.1), n=6, rings=3, flare=0.0)
        for yaw in (0.3, 0.3 + math.pi / 2):
            card(p, blob(0, 2.9, 1.9, 1.0, 16, 0.14, 21), 0.13, "#7b8f62", yaw)
            card(p, blob(-0.9, 2.5, 0.9, 0.55, 10, 0.15, 22), 0.05, "#92a676", yaw, (0, 0, 0.1))
            card(p, blob(0.9, 3.2, 0.8, 0.5, 10, 0.15, 23), 0.05, "#6b7f54", yaw, (0, 0, -0.1))
        return p
    B["tree_olive"] = olive

    # The game shows vertex colours without a display lift, so a printed colour lands darker than its swatch. The palm
    # inks are picked light on purpose: on screen they read as mid and spring greens instead of near black.
    PALM_TOP = ("#a4bd82", "#92b079", "#bccd92")
    PALM_UNDER = "#7f9a6c"
    PALM_DRY = ("#cfb991", "#bfa47c")

    def frond(p, base, yaw, length, rise, drop, width, top, under, n=6, fold=0.34, snip=0.0):
        """One folded paper frond: a creased strip that arches out from the crown, its two edges snipped into leaflets.

        rise and drop shape the arch (metres per metre of length); fold is how far the edges hang below the crease.
        Two sheets, the lighter print outside and the darker one beneath, so it holds up from every camera."""
        dx, dz = math.cos(yaw), math.sin(yaw)

        def rib(t):
            t = min(t, 1.0)
            r = length * (t - 0.16 * drop * t * t * t)
            return Vector((base[0] + dx * r, base[1] + length * (rise * t - drop * t * t), base[2] + dz * r))

        def edge(t, side):
            w = width * math.sin(math.pi * (0.16 + 0.80 * min(t, 1.0))) ** 0.8
            q = rib(t)
            return Vector((q.x - dz * side * w, q.y - fold * w, q.z + dx * side * w))
        for side in (-1, 1):
            for k in range(n):
                t0, t1 = k / n, (k + 1) / n
                sweep = 0.75 / n
                # the last leaflet closes to the point of the frond
                q = [rib(t0), rib(t1), edge(t0 + sweep + 0.55 / n, side), edge(t0 + sweep * 0.62, side)]
                if k == n - 1:
                    q = [rib(t0), rib(1.0) + Vector((dx, -0.7 * drop, dz)) * (0.10 * length), edge(t0 + sweep * 0.62, side)]
                elif snip and (k * 7 + side * 3) % 5 == 0:
                    q[2] = q[2].lerp(rib(t1), snip)
                nrm = (q[1] - q[0]).cross(q[-1] - q[0])
                if nrm.y < 0:
                    nrm = -nrm
                nrm.normalize()
                p._face([tuple(v) for v in q], lin(top), tuple(nrm))
                p._face([tuple(v - nrm * 0.02) for v in q], lin(under), tuple(-nrm))

    def palm_trunk(p, h, r0, r1, bend, yaw, segs, n=7):
        """A trunk of stacked paper collars: each one flares a little over the next, on a gentle curve."""
        dx, dz = math.cos(yaw), math.sin(yaw)

        def at(t):
            return bend * t * t * dx, h * t, bend * t * t * dz
        for k in range(segs):
            (x0, y0, z0), (x1, y1, z1) = at(k / segs), at((k + 1) / segs)
            r = r0 + (r1 - r0) * k / segs
            lo, hi = r * (1.45 if k == 0 else 0.86), r * 1.10
            col = lin("#c4ad90" if k % 2 else "#ae9678")
            tuck = 0.10 if k else 0.0   # each collar starts inside the one below, so no daylight shows between them
            for j in range(n):
                a0, a1 = math.tau * (j + 0.5 * (k % 2)) / n, math.tau * (j + 1 + 0.5 * (k % 2)) / n
                am = (a0 + a1) / 2
                p._face([(x0 + math.cos(a0) * lo, y0 - tuck, z0 + math.sin(a0) * lo), (x0 + math.cos(a1) * lo, y0 - tuck, z0 + math.sin(a1) * lo),
                         (x1 + math.cos(a1) * hi, y1, z1 + math.sin(a1) * hi), (x1 + math.cos(a0) * hi, y1, z1 + math.sin(a0) * hi)],
                        col, (math.cos(am), 0.0, math.sin(am)))
        return at(1.0)

    def coconut(p, c, r):
        """Six points, eight facets."""
        ring = [(c[0] + r, c[1], c[2]), (c[0], c[1], c[2] + r), (c[0] - r, c[1], c[2]), (c[0], c[1], c[2] - r)]
        for i in range(4):
            a, b = ring[i], ring[(i + 1) % 4]
            out = ((a[0] + b[0]) / 2 - c[0], 0, (a[2] + b[2]) / 2 - c[2])
            p._face([a, b, (c[0], c[1] + r, c[2])], lin("#b08f6c"), (out[0], r * 0.5, out[2]))
            p._face([a, b, (c[0], c[1] - r, c[2])], lin("#8a6c50"), (out[0], -r * 0.5, out[2]))

    def palm(name, seed, h, bend, crown, length):
        """crown = (lower ring, upper ring) frond counts."""
        r = random.Random(seed)
        p = Prop(name)
        lean = r.uniform(0, math.tau)
        x, y, z = palm_trunk(p, h, 0.30, 0.19, bend, lean, 9 if h > 6 else 7)
        top = (x, y + 0.05, z)
        low, high = crown
        for i in range(low):   # the wide drooping ring
            frond(p, top, math.tau * (i + r.uniform(-0.16, 0.16)) / low, length * r.uniform(0.92, 1.08), 0.42 + r.uniform(-0.06, 0.08),
                  0.98 + r.uniform(-0.08, 0.12), 0.66, PALM_TOP[i % 2], PALM_UNDER, 7, snip=0.45)
        for i in range(high):   # the younger, lighter fronds that still stand up
            frond(p, (x, y + 0.14, z), math.tau * (i + 0.5 + r.uniform(-0.15, 0.15)) / high, length * r.uniform(0.70, 0.82), 1.02 + r.uniform(-0.08, 0.10),
                  1.02, 0.48, PALM_TOP[2 if i % 2 else 0], PALM_UNDER, 5)
        for i in range(3):   # last year's fronds, dry and folded down against the trunk
            frond(p, (x, y - 0.10, z), lean + 0.7 + i * 2.2, length * 0.62, -0.15, 1.30, 0.34, PALM_DRY[i % 2], "#a08a6a", 4, fold=0.5)
        for i in range(4):
            a = lean + 0.3 + i * 1.55
            coconut(p, (x + math.cos(a) * 0.32, y - 0.20 - 0.08 * (i % 2), z + math.sin(a) * 0.32), 0.19)
        return p
    B["tree_palm"] = lambda: palm("tree_palm", 109, 6.5, 0.55, (8, 5), 3.0)
    B["tree_palm_1"] = lambda: palm("tree_palm_1", 118, 5.0, 1.35, (7, 4), 2.8)

    # ---------------------------------------------------------------- shrubs and flowers
    def gorse():
        p = Prop("bush_gorse")
        rnd = random.Random(41)
        for yaw in (0.0, math.pi / 2, math.pi / 4):
            card(p, blob(0, 0.55, 1.1, 0.65, 14, 0.18, 41), 0.1, "#4a6a30", yaw)
        for i in range(24):
            a = rnd.uniform(0, math.tau)
            r = rnd.uniform(0.2, 0.9)
            p.box((math.cos(a) * r, 0.55 + rnd.uniform(0.0, 0.5), math.sin(a) * r * 0.5), (0.1, 0.1, 0.1), "#f0c83a")
        return p
    B["bush_gorse"] = gorse

    def lavender():
        p = Prop("flowers_lavender")
        rnd = random.Random(42)
        for i in range(9):
            x = -0.5 + (i % 3) * 0.5 + rnd.uniform(-0.1, 0.1)
            z = -0.4 + (i // 3) * 0.4
            p.box((x, 0.15, z), (0.18, 0.3, 0.18), "#6b8a5a")
            for j in range(5):
                h = 0.35 + rnd.uniform(0, 0.4)
                a = rnd.uniform(0, math.tau)
                px, pz = x + math.cos(a) * 0.1, z + math.sin(a) * 0.1
                p.box((px, h / 2 + 0.2, pz), (0.035, h, 0.035), "#7f9a66")
                p.box((px, h + 0.28, pz), (0.09, 0.28, 0.09), "#8a63c9" if j % 2 else "#7a52b8")
        return p
    B["flowers_lavender"] = lavender

    def sunflowers():
        p = Prop("flowers_sunflower")
        rnd = random.Random(43)
        for i in range(7):
            x = rnd.uniform(-0.6, 0.6)
            z = rnd.uniform(-0.5, 0.5)
            h = 1.3 + rnd.uniform(0, 0.7)
            p.box((x, h / 2, z), (0.06, h, 0.06), "#5f8a3c")
            ang = rnd.uniform(0, math.tau)
            card(p, blob(0, 0, 0.3, 0.3, 14, 0.04, i), 0.05, "#f2c22a", ang, (x, h, z))
            card(p, blob(0, 0, 0.14, 0.14, 8, 0.04, i), 0.07, "#5a3a20", ang, (x + 0.0, h, z))
            card(p, leaf(0, 0, 0.5, 0.15, 0.4), 0.02, "#4f7a34", ang, (x, h * 0.45, z))
        return p
    B["flowers_sunflower"] = sunflowers

    def reeds():
        p = Prop("bulrush_reeds")
        rnd = random.Random(44)
        for i in range(14):
            x = rnd.uniform(-0.55, 0.55)
            z = rnd.uniform(-0.45, 0.45)
            h = 1.4 + rnd.uniform(0, 0.9)
            ang = rnd.uniform(0, math.tau)
            card(p, [(-0.05, 0), (0.05, 0), (0.02, h), (-0.02, h)], 0.03, "#7a9a4e" if i % 2 else "#6a8a42", ang, (x, 0, z))
            if i % 3 == 0:
                card(p, rect(0, h - 0.45, 0.11, 0.38), 0.11, "#6b4a2a", ang, (x, 0, z))
        return p
    B["bulrush_reeds"] = reeds

    def bracken():
        p = Prop("fern_bracken")
        for k in range(9):
            a = math.tau * k / 9
            for q, col in ((1.0, "#58803a"), (0.7, "#6f9a48")):
                card(p, leaf(0, 0.05, 1.5 * q, 0.34, 1.15, droop=0.9), 0.025, col, a, (0, 0.0, 0))
        return p
    B["fern_bracken"] = bracken

    # ---------------------------------------------------------------- desert and rock
    def saguaro():
        p = Prop("cactus_saguaro")
        g1, g2 = "#4d7a45", "#3f6a3a"
        for yaw in (0.0, math.pi / 2):
            card(p, [(-0.32, 0), (0.32, 0), (0.3, 3.6), (0.0, 3.95), (-0.3, 3.6)], 0.5, g1, yaw)
        for yaw in (0.0,):
            p.box((-0.75, 1.6, 0), (0.55, 0.3, 0.3), g1)
            p.box((-0.95, 2.4, 0), (0.3, 1.5, 0.3), g2)
            p.box((0.75, 2.1, 0), (0.55, 0.3, 0.3), g1)
            p.box((0.95, 2.9, 0), (0.3, 1.3, 0.3), g2)
        for k in range(16):
            p.box((0.05 * (k % 3), 0.3 + k * 0.22, 0.31 * (1 if k % 2 else -1)), (0.03, 0.12, 0.03), "#e9e2c4")
        return p
    B["cactus_saguaro"] = saguaro

    def barrel():
        p = Prop("cactus_barrel")
        for k in range(10):
            a = math.tau * k / 10
            p.frustum((math.cos(a) * 0.0, 0, 0), 0.0, 0.0, 0.1, 3, "#4d7a45") if False else None
        p.frustum((0, 0, 0), 0.55, 0.62, 0.55, 10, "#4f8046", top="#6a9a58")
        p.frustum((0, 0.55, 0), 0.62, 0.35, 0.3, 10, "#5a8a4e", top="#78a862")
        for k in range(10):
            a = math.tau * k / 10
            p.box((math.cos(a) * 0.62, 0.35, math.sin(a) * 0.62), (0.04, 0.5, 0.04), "#d9d0a8")
        p.box((0, 0.88, 0), (0.18, 0.1, 0.18), "#e8c23a")
        return p
    B["cactus_barrel"] = barrel

    def agave():
        p = Prop("cactus_agave")
        for k in range(12):
            a = math.tau * k / 12
            ang = 0.5 + 0.35 * (k % 3)
            card(p, leaf(0.0, 0.2, 1.15 + 0.2 * (k % 2), 0.2, ang, droop=0.6), 0.04, "#6f9a8a" if k % 2 else "#5c8878", a, (0, 0, 0))
        card(p, [(-0.05, 0.2), (0.05, 0.2), (0.03, 2.6), (-0.03, 2.6)], 0.06, "#8a7a4a", 0.0)
        card(p, blob(0, 2.65, 0.25, 0.4, 8, 0.08, 51), 0.06, "#c9a84a", 0.0)
        return p
    B["cactus_agave"] = agave

    def pear():
        p = Prop("cactus_pear")
        r = random.Random(52)
        pads = [((0, 0.5), 0.0, 0.62), ((-0.45, 1.05), 0.5, 0.5), ((0.4, 1.1), -0.4, 0.5), ((0.1, 1.6), 0.1, 0.42)]
        for (x, y), a, s in pads:
            for yaw in (0.2, 0.2 + math.pi / 2):
                card(p, blob(0, 0, s * 0.8, s, 10, 0.05, int(x * 10 + 60)), 0.1, "#5f9a5a" if y < 1 else "#6fae68", yaw, (x * math.cos(yaw), y, -x * math.sin(yaw)))
        for (x, y), a, s in pads[1:]:
            p.box((x, y + 0.5, 0.05), (0.14, 0.14, 0.14), "#d5446a")
        return p
    B["cactus_pear"] = pear

    def scrub():
        p = Prop("tuft_scrub")
        rnd = random.Random(53)
        for i in range(30):
            a = rnd.uniform(0, math.tau)
            h = rnd.uniform(0.3, 0.8)
            tilt = rnd.uniform(-0.5, 0.5)
            card(p, [(-0.03, 0), (0.03, 0), (0.01 + tilt * 0.2, h)], 0.03, rnd.choice(["#a89a5a", "#8f8a4e", "#b8a868"]), a, (rnd.uniform(-0.3, 0.3), 0, rnd.uniform(-0.3, 0.3)))
        return p
    B["tuft_scrub"] = scrub

    def boulders(name, cols):
        def f():
            p = Prop(name)
            specs = [((0, 0, 0), 1.1, 0.8), ((1.0, 0, 0.3), 0.7, 0.5), ((-0.8, 0, -0.5), 0.6, 0.7), ((0.2, 0.55, -0.1), 0.55, 0.45)]
            for i, ((x, y, z), rx, ry) in enumerate(specs):
                for yaw in (0.1 * i, 0.1 * i + math.pi / 2):
                    card(p, blob(0, ry * 0.7, rx * 0.9, ry, 7, 0.16, 70 + i), 0.5 * rx, cols[i % len(cols)], yaw, (x, y - 0.1, z))
            return p
        return f
    B["rock_boulders_grey"] = boulders("rock_boulders_grey", ["#8d8a82", "#7c7a74", "#9b988f"])
    B["rock_boulders_red"] = boulders("rock_boulders_red", ["#b5694a", "#a05a3e", "#c47a58"])

    # ---------------------------------------------------------------- hedge (3 m segment, runs along x)
    def hedge():
        p = Prop("hedge_seg")
        rnd = random.Random(61)
        # Repeatable end sections hide the joins. The canopy is much fuller than the woody base.
        section = [(0.08, -0.18), (0.48, -0.36), (0.91, -0.43), (1.25, -0.28),
                   (1.37, 0.0), (1.25, 0.28), (0.91, 0.43), (0.48, 0.36), (0.08, 0.18)]
        rings = []
        for i in range(9):
            crown = 1.0 if i in (0, 8) else rnd.uniform(0.84, 1.13)
            width = 1.0 if i in (0, 8) else rnd.uniform(0.83, 1.09)
            rings.append([(-1.5 + i * 0.375, y * crown, z * width) for y, z in section])
        palette = ["#344a25", "#405832", "#4c6735", "#587641", "#607f44"]
        bands = [0, 1, 2, 3, 3, 2, 1, 0, 0]
        for a, b in zip(rings, rings[1:]):
            for i, band in enumerate(bands):
                j = (i + 1) % len(section)
                normal = (0, (section[i][0] + section[j][0]) * 0.5 - 0.65,
                          section[i][1] + section[j][1])
                p._face([a[i], b[i], b[j]], lin(palette[band]), normal)
                p._face([a[i], b[j], a[j]], lin(palette[band + rnd.randrange(2)]), normal)
        p._face(rings[0], lin(palette[0]), (-1, 0, 0))
        p._face(rings[-1], lin(palette[0]), (1, 0, 0))
        for side in (-1, 1):
            for i in range(11):
                x = -1.36 + i * 0.265 + rnd.uniform(-0.065, 0.065)
                y = rnd.uniform(0.53, 1.20)
                p.beam((x, 0.04, side * 0.10), (x + 0.12, 0.48, side * 0.28), 0.034, "#584c36")
                card(p, blob(0, 0, rnd.uniform(0.15, 0.24), rnd.uniform(0.18, 0.30), 9, 0.21, rnd.randrange(1000)),
                     0.034, rnd.choice(palette[1:]), rnd.uniform(-0.45, 0.45), (x, y, side * rnd.uniform(0.34, 0.46)))
        for i in range(10):
            x = -1.32 + i * 0.29
            card(p, blob(0, 0, 0.19, rnd.uniform(0.11, 0.23), 8, 0.20, 70 + i),
                 0.04, rnd.choice(palette[2:]), rnd.uniform(-1.3, 1.3), (x, rnd.uniform(1.17, 1.40), rnd.uniform(-0.21, 0.21)))
        return p
    B["hedge_seg"] = hedge

    # ---------------------------------------------------------------- buildings (two colourways each)
    def inn(cw):
        wall, roof, trim = [("#efe3c4", "#7a3f32", "#3a2a22"), ("#d9c9a2", "#46505a", "#2c3a3a")][cw]
        p = Prop("inn_%d" % cw)
        p.box((0, 0.15, 0), (8.6, 0.3, 6.2), "#a8a396")
        p.gable(8.0, 5.6, 4.4, 2.1, wall, roof, 0.45, y0=0.3)
        for x in (-2.8, 0.0, 2.8):
            p.win(x, 3.9, -2.8, 0.9, 1.1, "#cfe3ea", trim)
        for x in (-2.8, 2.8):
            p.win(x, 1.6, -2.8, 0.9, 1.1, "#e8c870", trim)
        p.door(0, -2.8, 2.1, 1.2, "#5a3a2a", y0=0.3)
        for sx in (-1, 1):
            for z in (-1.4, 1.4):
                for yy in (1.6, 3.9):
                    p.win(z, yy, sx * 4.0, 0.8, 1.0, "#cfe3ea", trim, side=sx, axis="x")
        p.box((0, 2.6, -2.9), (8.0, 0.18, 0.12), trim)
        for k in range(8):
            p.box((-3.5 + k, 3.4, -2.82), (0.12, 2.2, 0.06), trim)
        p.box((3.6, 7.2, 0.4), (0.8, 2.6, 0.8), "#8d4a3a")
        # hanging sign
        p.box((-3.6, 3.0, -3.6), (0.14, 3.4, 0.14), trim)
        p.box((-3.6, 4.6, -3.2), (0.1, 0.1, 0.9), trim)
        p.box((-3.6, 4.0, -3.15), (0.1, 1.0, 0.8), "#e8c25a")
        # benches
        p.box((1.8, 0.45, -3.6), (1.8, 0.1, 0.5), "#8a6a40")
        p.box((1.2, 0.2, -3.6), (0.1, 0.4, 0.4), "#6a4a2a"); p.box((2.4, 0.2, -3.6), (0.1, 0.4, 0.4), "#6a4a2a")
        return p
    for _c in (0, 1):
        B["inn_%d" % _c] = (lambda c: (lambda: inn(c)))(_c)

    def watchtower(cw):
        stone, cap = [("#9a958a", "#6a4a36"), ("#b8b0a0", "#4a4e56")][cw]
        p = Prop("watchtower_%d" % cw)
        p.frustum((0, 0, 0), 2.1, 1.7, 8.0, 4, stone, phase=math.pi / 4)
        for y in (2.5, 5.0):
            for sx in (-1, 1):
                p.box((sx * 1.45 * (1.0 - y * 0.012), y, 0), (0.06, 0.9, 0.22), "#2f2f33")
                p.box((0, y, sx * 1.45 * (1.0 - y * 0.012)), (0.22, 0.9, 0.06), "#2f2f33")
        p.box((0, 8.1, 0), (3.6, 0.35, 3.6), stone)
        for i in range(5):
            for s in (-1, 1):
                p.box((-1.5 + i * 0.75, 8.6, s * 1.65), (0.5, 0.7, 0.4), stone)
                if 0 < i < 4:
                    p.box((s * 1.65, 8.6, -1.5 + i * 0.75), (0.4, 0.7, 0.5), stone)
        p.frustum((0, 8.4, 0), 1.5, 0.0, 2.2, 4, cap, phase=math.pi / 4)
        p.box((0, 0.9, -1.75), (1.0, 1.8, 0.2), "#5a3a2a")
        return p
    for _c in (0, 1):
        B["watchtower_%d" % _c] = (lambda c: (lambda: watchtower(c)))(_c)

    def stone_barn(cw):
        wall, roof = [("#a39e92", "#5a5f68"), ("#b9ad92", "#7a4a3a")][cw]
        p = Prop("stone_barn_%d" % cw)
        p.gable(5.6, 9.0, 3.4, 1.8, wall, roof, 0.4)
        p.box((0, 1.5, -4.55), (2.6, 3.0, 0.15), "#5a3a2a")
        p.box((0, 1.5, -4.64), (0.1, 3.0, 0.05), "#3a2a20")
        for sx in (-2.0, 2.0):
            p.box((sx, 2.4, -4.5), (0.12, 0.8, 0.08), "#2f2f33")
        for z in (-2.0, 0.5, 3.0):
            for sx in (-1, 1):
                p.box((sx * 2.82, 2.6, z), (0.06, 0.2, 0.5), "#2f2f33")
        return p
    for _c in (0, 1):
        B["stone_barn_%d" % _c] = (lambda c: (lambda: stone_barn(c)))(_c)

    def dutch_barn(cw):
        roof, post = [("#7a4a38", "#6a4a2e"), ("#58626a", "#7a5a38")][cw]
        p = Prop("dutch_barn_%d" % cw)
        for x in (-3.0, 3.0):
            for z in (-3.2, 0.0, 3.2):
                p.box((x, 2.2, z), (0.3, 4.4, 0.3), post)
        for z in (-3.2, 0.0, 3.2):
            p.box((0, 4.5, z), (6.6, 0.2, 0.25), post)
        p.rot((-1.75, 5.35, 0), (3.9, 0.12, 7.4), roof, "Z", 0.38)
        p.rot((1.75, 5.35, 0), (3.9, 0.12, 7.4), roof, "Z", -0.38)
        for k in range(3):
            p.box((0, 0.5 + k * 0.9, 0.4 + (k % 2) * 0.3), (4.8 - k * 0.8, 0.85, 4.8), "#d6b55a")
        p.box((0, 0.1, 0), (6.8, 0.2, 7.6), "#7a6a4a")
        return p
    for _c in (0, 1):
        B["dutch_barn_%d" % _c] = (lambda c: (lambda: dutch_barn(c)))(_c)

    def water_tower(cw):
        tank, leg = [("#b8b2a2", "#6a6a6e"), ("#9bb0b8", "#4a4a50")][cw]
        p = Prop("water_tower_%d" % cw)
        for sx in (-1, 1):
            for sz in (-1, 1):
                p.beam((sx * 2.0, 0, sz * 2.0), (sx * 1.5, 7.0, sz * 1.5), 0.28, leg)
        for y, f in ((2.6, 1.82), (5.0, 1.64)):
            for s in (-1, 1):
                p.box((0, y, s * f), (2 * f, 0.16, 0.16), leg)
                p.box((s * f, y, 0), (0.16, 0.16, 2 * f), leg)
        p.beam((-1.9, 0.3, -1.9), (1.6, 4.9, -1.6), 0.12, leg)
        p.beam((1.9, 0.3, -1.9), (-1.6, 4.9, -1.6), 0.12, leg)
        p.frustum((0, 7.0, 0), 2.1, 2.1, 3.0, 12, tank, top=tank)
        p.frustum((0, 10.0, 0), 2.2, 0.0, 1.5, 12, "#5a5f68")
        p.box((2.15, 5.5, 0), (0.1, 5.4, 0.5), "#3a3a3e")
        return p
    for _c in (0, 1):
        B["water_tower_%d" % _c] = (lambda c: (lambda: water_tower(c)))(_c)

    def lighthouse(cw):
        a, b = [("#f2eee4", "#c8403a"), ("#f2eee4", "#2f4f7a")][cw]
        p = Prop("lighthouse_%d" % cw)
        p.frustum((0, 0, 0), 3.0, 2.8, 1.0, 12, "#8f8c82")
        y = 1.0
        for i in range(6):
            r0 = 2.6 - i * 0.2
            r1 = r0 - 0.2
            p.frustum((0, y, 0), r0, r1, 2.0, 12, a if i % 2 == 0 else b)
            y += 2.0
        p.frustum((0, y, 0), 1.9, 1.9, 0.25, 12, "#3a3a3e")
        p.box((0, y + 0.3, 0), (3.6, 0.15, 3.6), "#3a3a3e")
        p.frustum((0, y + 0.25, 0), 1.2, 1.2, 1.6, 10, "#f6e2a0")
        p.frustum((0, y + 1.85, 0), 1.45, 0.0, 1.1, 10, "#3a3a3e")
        p.box((0, y + 3.0, 0), (0.12, 0.8, 0.12), "#2a2a2e")
        p.box((0, 0.9, -2.5), (1.0, 1.8, 0.2), "#5a3a2a")
        return p
    for _c in (0, 1):
        B["lighthouse_%d" % _c] = (lambda c: (lambda: lighthouse(c)))(_c)

    def market_stall(cw):
        c1, c2 = [("#c8403a", "#f2ece0"), ("#3a6aa0", "#f2ece0")][cw]
        p = Prop("market_stall_%d" % cw)
        for sx in (-1, 1):
            p.box((sx * 1.2, 1.1, -0.7), (0.1, 2.2, 0.1), "#6a4a2a")
            p.box((sx * 1.2, 0.9, 0.7), (0.1, 1.8, 0.1), "#6a4a2a")
        p.box((0, 0.85, 0), (2.5, 0.1, 1.4), "#8a6a40")
        p.box((0, 0.4, 0), (2.4, 0.7, 1.2), "#7a5a38")
        for k in range(6):
            x = -1.05 + k * 0.42
            p.rot((x, 2.15, 0), (0.42, 0.06, 1.9), c1 if k % 2 == 0 else c2, "X", 0.32)
        for k, col in enumerate(["#e84a3a", "#f2c22a", "#6aa84a", "#e8873a"]):
            p.box((-0.9 + k * 0.6, 1.0, 0.0), (0.4, 0.2, 0.4), col)
        p.box((1.9, 0.3, -0.3), (0.5, 0.5, 0.5), "#b8905a"); p.box((1.9, 0.8, -0.3), (0.5, 0.5, 0.5), "#c8a06a")
        return p
    for _c in (0, 1):
        B["market_stall_%d" % _c] = (lambda c: (lambda: market_stall(c)))(_c)

    def granary(cw):
        wall, roof = [("#a67c52", "#5a4a3a"), ("#8a8f98", "#7a4a3a")][cw]
        p = Prop("granary_%d" % cw)
        for sx in (-1.6, 1.6):
            for sz in (-1.3, 1.3):
                p.frustum((sx, 0, sz), 0.35, 0.3, 0.8, 6, "#8f8c82")
                p.box((sx, 0.85, sz), (0.8, 0.12, 0.8), "#8f8c82")
        p.box((0, 1.0, 0), (4.0, 0.2, 3.2), "#5a4636")
        p.gable(3.8, 3.0, 2.2, 1.3, wall, roof, 0.35, y0=1.1)
        p.door(0, -1.5, 1.4, 0.9, "#4a3426", y0=1.1)
        for k in range(5):
            p.box((-1.5 + k * 0.75, 2.2, -1.53), (0.05, 1.4, 0.04), "#6a4a2e")
        for k in range(4):
            p.box((0, 0.3 + k * 0.22, -1.95 - k * 0.2), (1.0, 0.08, 0.5), "#7a5a3a")
        return p
    for _c in (0, 1):
        B["granary_%d" % _c] = (lambda c: (lambda: granary(c)))(_c)

    return B
