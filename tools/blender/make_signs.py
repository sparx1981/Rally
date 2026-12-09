"""Roadside signs for make_props.py: warning triangle, distance board, marker post and bend chevrons.

Front faces look towards +z (the game's printed labels sit at +z). Origin on the ground, centred on the post.
"""
import math


def register(Prop, lin):
    B = {}
    RED, CREAM, INK, STEEL = "#c8553d", "#efe6cf", "#2b2b2b", "#5a5a5a"

    def mix(a, b, t):
        A = [int(a.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
        C = [int(b.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
        return "#%02x%02x%02x" % tuple(int(A[i] + (C[i] - A[i]) * t) for i in range(3))

    def poly(p, pts, z0, z1, col, side_col=None):
        """Extrude a 2D polygon (xy, counter-clockwise) between z0 and z1."""
        side_col = side_col or mix(col, "#000000", 0.25)
        p._face([(x, y, z1) for x, y in pts], lin(col), (0, 0, 1))
        p._face([(x, y, z0) for x, y in pts], lin(side_col), (0, 0, -1))
        n = len(pts)
        for i in range(n):
            (ax, ay), (bx, by) = pts[i], pts[(i + 1) % n]
            nx, ny = by - ay, -(bx - ax)
            ln = math.hypot(nx, ny) or 1
            p._face([(ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1)], lin(side_col), (nx / ln, ny / ln, 0))

    def rrect(cx, cy, w, h, r=0.05, n=3):
        pts = []
        for (sx, sy, a0) in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
            ox, oy = cx + sx * (w / 2 - r), cy + sy * (h / 2 - r)
            for k in range(n + 1):
                a = math.radians(a0 + 90 * k / n)
                pts.append((ox + math.cos(a) * r, oy + math.sin(a) * r))
        return pts

    def rtri(cx, cy, size, r=0.06, n=3):
        """Rounded equilateral-ish triangle (point up) with its base centre at (cx, cy)."""
        h = size * 0.866
        corners = [(cx - size / 2, cy), (cx + size / 2, cy), (cx, cy + h)]
        pts = []
        for i, (x, y) in enumerate(corners):
            a_in = math.atan2(cy + h / 3 - y, cx - x)
            for k in range(n + 1):
                a = a_in + math.pi + math.radians(-60 + 120 * k / n) * 0 + 0
            # simple chamfer: two points nudged towards neighbours
            nx, ny = corners[(i + 1) % 3]
            px, py = corners[(i - 1) % 3]
            for (qx, qy) in ((px, py), (nx, ny)):
                dx, dy = qx - x, qy - y
                ln = math.hypot(dx, dy)
                pts.append((x + dx / ln * r, y + dy / ln * r))
        return pts

    def bolt(p, x, y, z):
        p.box((x, y, z), (0.05, 0.05, 0.03), "#bdb8ae")

    def post(p, h, w=0.14):
        p.frustum((0, 0, -0.09), w * 0.55, w * 0.5, h, 8, STEEL)
        p.frustum((0, h, -0.09), w * 0.6, w * 0.4, 0.05, 8, mix(STEEL, "#ffffff", 0.15))
        p.box((0, 0.04, -0.09), (w * 1.6, 0.08, w * 1.6), "#7a746a")

    def warn():
        p = Prop("sign_warn")
        post(p, 1.9)
        base = rtri(0, 1.45, 1.25, 0.07)
        poly(p, base, -0.03, 0.04, RED)                                     # red rim plate
        inner = rtri(0, 1.55, 0.92, 0.05)
        poly(p, inner, 0.04, 0.055, CREAM)
        p.box((0, 1.98, 0.07), (0.09, 0.34, 0.02), INK)                    # exclamation bar and dot
        p.box((0, 1.71, 0.07), (0.1, 0.1, 0.02), INK)
        poly(p, rrect(0, 1.16, 1.3, 0.42, 0.06), -0.02, 0.04, CREAM)       # word plate
        poly(p, rrect(0, 1.16, 1.22, 0.34, 0.05), 0.04, 0.047, mix(CREAM, "#c8b98f", 0.25))
        for x, y in ((-0.6, 1.32), (0.6, 1.32), (-0.6, 1.0), (0.6, 1.0)):
            bolt(p, x, y, 0.055)
        bolt(p, 0.0, 2.0, 0.0)
        return p
    B["sign_warn"] = warn

    def km():
        p = Prop("sign_km")
        post(p, 1.2)
        poly(p, rrect(0, 1.0, 1.1, 0.7, 0.07), -0.03, 0.04, "#f2f2ee")
        poly(p, rrect(0, 1.34, 0.98, 0.1, 0.02), 0.04, 0.05, "#3f6fa8")
        poly(p, rrect(0, 0.66, 0.98, 0.05, 0.02), 0.04, 0.05, "#3f6fa8")
        for x, y in ((-0.48, 1.32), (0.48, 1.32), (-0.48, 0.68), (0.48, 0.68)):
            bolt(p, x, y, 0.05)
        return p
    B["sign_km"] = km

    def marker():
        p = Prop("marker_post")
        h = 1.1
        p.frustum((0, 0, 0), 0.15, 0.12, h, 8, CREAM)
        p.frustum((0, h * 0.5, 0), 0.138, 0.128, 0.34, 8, RED)
        p.frustum((0, h, 0), 0.14, 0.05, 0.08, 8, mix(CREAM, "#9a9486", 0.35))
        for sz in (1, -1):
            p.box((0, h * 0.86, sz * 0.126), (0.1, 0.1, 0.03), "#e8b04a")
        p.box((0, 0.04, 0), (0.34, 0.08, 0.34), "#8a8478")
        return p
    B["marker_post"] = marker

    def chevron(direction):
        nm = "sign_chevron_%s" % ("r" if direction > 0 else "l")

        def f():
            p = Prop(nm)
            for x in (-0.9, 0.9):
                p.frustum((x, 0, -0.1), 0.09, 0.075, 1.2, 8, "#3a3430")
            poly(p, rrect(0, 1.45, 2.6, 0.9, 0.08), -0.04, 0.04, RED)
            poly(p, rrect(0, 1.45, 2.4, 0.74, 0.06), 0.04, 0.05, CREAM)
            for k, ox in enumerate((-0.7, 0.0, 0.7)):
                d = direction
                pts = [(ox - 0.22 * d, 1.45 + 0.3), (ox + 0.05 * d, 1.45), (ox - 0.22 * d, 1.45 - 0.3), (ox - 0.02 * d, 1.45 - 0.3), (ox + 0.25 * d, 1.45), (ox - 0.02 * d, 1.45 + 0.3)]
                if direction < 0:
                    pts = pts[::-1]
                poly(p, pts, 0.05, 0.06, "#2b2b2b")
            for x, y in ((-1.2, 1.78), (1.2, 1.78), (-1.2, 1.12), (1.2, 1.12)):
                bolt(p, x, y, 0.05)
            return p
        return nm, f
    for d in (1, -1):
        nm, fn = chevron(d)
        B[nm] = fn
    return B
