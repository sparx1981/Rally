"""Faceted rocks and bark-ridged tree trunks for make_props.py (imported by it).

Everything is flat-shaded paper facets with colour strata baked into the vertex colours, so the existing paper shader
draws them with no texture. Authored in Godot terms (y up, metres, origin on the ground).
"""
import math, random
from mathutils import Vector


def mix(a, b, t):
    A = [int(a.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
    B = [int(b.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(A[i] + (B[i] - A[i]) * t))) for i in range(3))


def _tri_or_quad(p, pts, col, centre):
    a, b, c = (Vector(q) for q in pts[:3])
    n = (b - a).cross(c - b)
    if n.length < 1e-9:
        return
    n.normalize()
    mid = sum((Vector(q) for q in pts), Vector()) / len(pts)
    if n.dot(mid - Vector(centre)) < 0:
        n = -n
    p._face(list(pts), col, tuple(n))


def rock_blob(p, lin, c, rx, ry, rz, seed, base, strata=("#ffffff", 0.0), bands=6, jit=0.2, rings=5, segs=9, lean=0.0, dark="#3a2a22", light="#ffe9d0", flat_base=True):
    """A faceted boulder. c = base-centre (x, y0, z); strata bands alternate light and dark going up."""
    r = random.Random(seed)
    cx, cy, cz = c
    mid = (cx, cy + ry * 0.55, cz)
    rows = []
    for k in range(1, rings):
        phi = math.pi * k / rings
        ring = []
        for j in range(segs):
            th = math.tau * (j + r.uniform(-0.22, 0.22)) / segs
            kk = 1.0 + r.uniform(-jit, jit)
            x = math.sin(phi) * math.cos(th) * rx * kk
            z = math.sin(phi) * math.sin(th) * rz * kk
            y = math.cos(phi) * ry * (1.0 + r.uniform(-jit * 0.5, jit * 0.5))
            x += lean * y
            ring.append((cx + x, mid[1] + y if not flat_base else max(cy + 0.03, mid[1] + y * 1.0), cz + z))
        rows.append(ring)
    top = (cx + lean * ry, mid[1] + ry * 0.95, cz)
    bot = (cx, cy + 0.01, cz)

    def col_at(y, bias):
        t = (y - cy) / max(ry * 1.6, 0.01)
        band = int(t * bands)
        k = mix(base, dark, 0.15) if band % 2 else mix(base, light, 0.12)
        k = mix(k, light if bias > 0 else dark, abs(bias) * 0.8)
        return lin(k)
    for j in range(segs):
        j2 = (j + 1) % segs
        tri_c = [top, rows[0][j2], rows[0][j]]
        _tri_or_quad(p, tri_c, col_at(rows[0][j][1], r.uniform(-0.07, 0.07)), mid)
        for k in range(len(rows) - 1):
            q = [rows[k][j], rows[k][j2], rows[k + 1][j2], rows[k + 1][j]]
            yc = sum(v[1] for v in q) / 4
            _tri_or_quad(p, q, col_at(yc, r.uniform(-0.09, 0.09)), mid)
        tri_b = [rows[-1][j], rows[-1][j2], bot]
        _tri_or_quad(p, tri_b, col_at(rows[-1][j][1], r.uniform(-0.07, 0.0)), mid)


def bark_trunk(p, lin, x, z, h, r0, r1, col, seed, n=9, lean=(0.0, 0.0), flare=0.35, y0=0.0, rings=5):
    """A tapered faceted trunk: ridged bark (alternating light/dark facets, ragged joints), a root flare and a lean."""
    r = random.Random(seed)
    levels = []
    for k in range(rings + 1):
        t = k / rings
        rad = r0 + (r1 - r0) * t
        if k == 0:
            rad *= 1.0 + flare
        elif k == 1:
            rad *= 1.0 + flare * 0.35
        ring = []
        for j in range(n):
            th = math.tau * (j + r.uniform(-0.12, 0.12)) / n
            kk = 1.0 + r.uniform(-0.09, 0.09)
            ring.append((x + lean[0] * t * t * h + math.cos(th) * rad * kk, y0 + h * t, z + lean[1] * t * t * h + math.sin(th) * rad * kk))
        levels.append(ring)
    centre = (x + lean[0] * h * 0.5, y0 + h * 0.5, z + lean[1] * h * 0.5)
    for k in range(rings):
        for j in range(n):
            j2 = (j + 1) % n
            q = [levels[k][j], levels[k][j2], levels[k + 1][j2], levels[k + 1][j]]
            ridge = (j % 2) * 0.22 + r.uniform(-0.05, 0.05)
            tone = mix(col, "#1c120c", ridge + 0.04 * k) if (j + k) % 3 else mix(col, "#e8d6b8", 0.10)
            # a face's centre decides which way it looks: out from the trunk axis
            _tri_or_quad(p, q, lin(tone), centre if False else (centre[0], sum(v[1] for v in q) / 4, centre[2]))
    top = levels[-1]
    tc = (sum(v[0] for v in top) / n, top[0][1], sum(v[2] for v in top) / n)
    for j in range(n):
        j2 = (j + 1) % n
        _tri_or_quad(p, [top[j], top[j2], tc], lin(mix(col, "#2a1a10", 0.3)), (tc[0], tc[1] - 1.0, tc[2]))
        # root buttresses
    for j in range(0, n, 2):
        th = math.tau * j / n
        a = levels[0][j]
        b = (a[0] + math.cos(th) * r0 * 0.9, 0.02, a[2] + math.sin(th) * r0 * 0.9)
        c2 = levels[1][j]
        side = Vector((-math.sin(th), 0, math.cos(th))) * r0 * 0.18
        _tri_or_quad(p, [Vector(a) + side, Vector(a) - side, Vector(b)], lin(mix(col, "#1c120c", 0.25)), (a[0], a[1] + 0.5, a[2]))


def register(Prop, lin):
    B = {}

    def cluster(name, base, dark, light, seeds, scale=1.0):
        def f():
            p = Prop(name)
            r = random.Random(seeds)
            rock_blob(p, lin, (0, 0, 0), 1.15 * scale, 0.9 * scale, 1.0 * scale, seeds, base, bands=5, dark=dark, light=light, lean=0.05)
            for i in range(3 + (seeds % 2)):
                a = r.uniform(0, math.tau)
                d = r.uniform(1.0, 1.7) * scale
                s = r.uniform(0.35, 0.7) * scale
                rock_blob(p, lin, (math.cos(a) * d, 0, math.sin(a) * d), s * 1.1, s * 0.8, s, seeds * 7 + i, mix(base, dark, 0.1 * i), bands=4, dark=dark, light=light, rings=4, segs=7)
            return p
        return f
    for tag, base, dark, light in (("grey", "#aeaba2", "#6a675f", "#ece8dc"), ("red", "#c9795a", "#7a3a28", "#ffc9a0")):
        for v in range(3):
            nm = "rock_boulders_%s" % tag if v == 0 else "rock_boulders_%s_%d" % (tag, v)
            B[nm] = cluster(nm, base, dark, light, 11 + v * 13 + (5 if tag == "red" else 0))

    def outcrop(tag, base, dark, light, seed):
        nm = "rock_outcrop_%s" % tag

        def f():
            p = Prop(nm)
            r = random.Random(seed)
            # a stepped tower of tilted blocks, wide at the foot, with a few boulders spilled around it
            y = 0.0
            w = 2.5
            for i in range(4):
                h = r.uniform(1.4, 2.0)
                rock_blob(p, lin, (r.uniform(-0.25, 0.25), y, r.uniform(-0.25, 0.25)), w, h * 0.75, w * r.uniform(0.8, 1.0), seed * 3 + i, mix(base, light, 0.05 * i), bands=3 + i, dark=dark, light=light, lean=r.uniform(-0.1, 0.1), rings=4, segs=8, flat_base=(i == 0), jit=0.16)
                y += h * 0.78
                w *= 0.84
            for i in range(4):
                a = r.uniform(0, math.tau)
                d = r.uniform(2.0, 3.0)
                s = r.uniform(0.4, 0.8)
                rock_blob(p, lin, (math.cos(a) * d, 0, math.sin(a) * d), s, s * 0.7, s * 0.9, seed * 5 + i, base, bands=4, dark=dark, light=light, rings=4, segs=7)
            return p
        return nm, f
    for tag, base, dark, light, sd in (("grey", "#aeaba2", "#6a675f", "#ece8dc", 3), ("red", "#c9795a", "#7a3a28", "#ffc9a0", 4)):
        nm, fn = outcrop(tag, base, dark, light, sd)
        B[nm] = fn
    return B
