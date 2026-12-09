"""Rally tyres for make_props.py: unit tyres (radius 1, width 1, axis along x) with real tread, sidewall and bead.

    tyre_tarmac   slick-ish road tyre: circumferential grooves, fine sipe ticks, lettered sidewall
    tyre_gravel   chunky staggered lugs with shoulder blocks
    tyre_snow     dense chevron blocks with studs

The game scales them by (width, radius, radius) and fits its own rims inside.
"""
import math, random
from mathutils import Vector


def register(Prop, lin):
    B = {}
    RUBBER = "#302d2b"

    def mixc(a, t):
        h = a.lstrip("#")
        v = [int(h[i:i + 2], 16) for i in (0, 2, 4)]
        return "#%02x%02x%02x" % tuple(max(0, min(255, int(c + (255 - c) * t if t > 0 else c * (1 + t)))) for c in v)

    def P(rho, x, ang):
        return (x, rho * math.sin(ang), rho * math.cos(ang))

    def face(p, pts, col, axis_x):
        a, b, c = (Vector(q) for q in pts[:3])
        n = (b - a).cross(c - b)
        if n.length < 1e-10:
            return
        n.normalize()
        mid = sum((Vector(q) for q in pts), Vector()) / len(pts)
        out = mid - Vector((axis_x, 0, 0))
        if n.dot(out) < 0:
            n = -n
        p._face(list(pts), lin(col), tuple(n))

    def block(p, rho0, rho1, x0, x1, a0, a1, col, yaw0=0.0, yaw1=0.0):
        """A raised tread block between two angles (a1 may be skewed by yaw for chevrons)."""
        v = [P(rho0, x0, a0), P(rho0, x1, a0 + yaw1), P(rho0, x1, a1 + yaw1), P(rho0, x0, a1)]
        t = [P(rho1, x0, a0), P(rho1, x1, a0 + yaw1), P(rho1, x1, a1 + yaw1), P(rho1, x0, a1)]
        face(p, t, col, 0.0)
        for i in range(4):
            j = (i + 1) % 4
            face(p, [v[i], v[j], t[j], t[i]], mixc(col, -0.18), 0.0)

    def tyre(kind):
        p = Prop("tyre_" + kind)
        r = random.Random(7)
        N = 44
        depth = {"tarmac": 0.012, "gravel": 0.06, "snow": 0.05}[kind]
        base = 1.0 - depth
        # (rho, x) profile from the bead outwards; mirrored in x.
        prof = [(0.60, 0.44), (0.66, 0.48), (0.80, 0.51), (0.92, 0.50), (0.975, 0.43), (base, 0.34), (base, 0.0)]
        light = mixc(RUBBER, 0.06)
        for i in range(N):
            a0, a1 = math.tau * i / N, math.tau * (i + 1) / N
            for sx in (-1, 1):
                for k in range(len(prof) - 1):
                    (r0, x0), (r1, x1) = prof[k], prof[k + 1]
                    col = RUBBER if k < 4 else light
                    # sidewall lettering band and bead ring
                    if k == 1 and i % 4 == 0:
                        col = "#5e5a54"
                    if k == 0:
                        col = mixc(RUBBER, -0.3)
                    pts = [P(r0, sx * x0, a0), P(r0, sx * x0, a1), P(r1, sx * x1, a1), P(r1, sx * x1, a0)]
                    face(p, pts, col, 0.0)
        # tread
        tc = mixc(RUBBER, 0.14)
        da = math.tau / N
        if kind == "tarmac":
            # shallow circumferential grooves read as dark bands in the tread
            for gx in (-0.2, 0.0, 0.2):
                for i in range(N):
                    a0, a1 = da * i, da * (i + 1)
                    face(p, [P(1.0, gx - 0.025, a0), P(1.0, gx + 0.025, a0), P(1.0, gx + 0.025, a1), P(1.0, gx - 0.025, a1)], mixc(RUBBER, -0.55), 0.0)
            for i in range(N):
                for sx in (-1, 1):
                    block(p, 1.0 - depth * 0.5, 1.0, sx * 0.07, sx * 0.17, da * i + 0.01, da * (i + 1) - 0.01, tc)
        elif kind == "gravel":
            for i in range(N):
                a0 = da * i
                for sx in (-1, 1):
                    block(p, base, 1.0, sx * 0.03, sx * 0.2, a0 + 0.012, a0 + da * 0.82, tc, 0.0, -da * 0.35 * sx)
                    block(p, base, 0.995, sx * 0.23, sx * 0.4, a0 + da * 0.45, a0 + da * 0.95, tc, 0.0, da * 0.15)
        else:
            for i in range(N):
                a0 = da * i
                for sx in (-1, 1):
                    block(p, base, 1.0, sx * 0.02, sx * 0.17, a0 + 0.01, a0 + da * 0.6, tc, 0.0, -da * 0.5 * sx)
                    block(p, base, 1.0, sx * 0.2, sx * 0.37, a0 + da * 0.3, a0 + da * 0.85, tc, 0.0, da * 0.4 * sx)
                if i % 2 == 0:   # studs
                    c = P(1.0, 0.0, a0 + da * 0.5)
                    p.box((c[0], c[1] * 1.0, c[2]), (0.03, 0.03, 0.03), "#b8b4aa")
        return p
    for k in ("tarmac", "gravel", "snow"):
        B["tyre_" + k] = (lambda kk: (lambda: tyre(kk)))(k)
    return B
