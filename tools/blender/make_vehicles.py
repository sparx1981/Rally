"""Parked vehicles for make_props.py: tractors, a tractor with a tipping trailer, a vintage lorry and vans.

Authored in Godot terms (y up, metres, front of the vehicle at -z, origin on the ground at the vehicle's middle). No real
brands or badges: shapes and colours only.
"""
import math
from mathutils import Matrix

GLASS = "#9fc3d0"
DARK_GLASS = "#2a3438"
TYRE = "#26262a"


def register(Prop, lin):
    B = {}

    # ---------------------------------------------------------------- helpers
    def wheel(p, x, y, z, r, w, hub, lugs=0, rim=None, side=1):
        """Wheel with its axis along x. side tells which way the outer face looks (+1 = +x)."""
        n = 14
        c = lin(TYRE)
        for j in range(n):
            a0, a1 = math.tau * j / n, math.tau * (j + 1) / n
            am = (a0 + a1) / 2
            P = lambda a, xo: (x + xo, y + math.cos(a) * r, z + math.sin(a) * r)
            p._face([P(a0, -w / 2), P(a1, -w / 2), P(a1, w / 2), P(a0, w / 2)], c, (0, math.cos(am), math.sin(am)))
        for sgn in (-1, 1):
            xo = sgn * w / 2
            ring = lin(TYRE)
            p._face([(x + xo, y + math.cos(math.tau * j / n) * r * 0.97, z + math.sin(math.tau * j / n) * r * 0.97) for j in range(n)], ring, (sgn, 0, 0))
        # hub disc and rim on the outer face
        xo = side * (w / 2 + 0.012)
        p._face([(x + xo, y + math.cos(math.tau * j / n) * r * 0.62, z + math.sin(math.tau * j / n) * r * 0.62) for j in range(n)], lin(rim or hub), (side, 0, 0))
        xo = side * (w / 2 + 0.024)
        p._face([(x + xo, y + math.cos(math.tau * j / n) * r * 0.28, z + math.sin(math.tau * j / n) * r * 0.28) for j in range(n)], lin(hub), (side, 0, 0))
        for k in range(lugs):
            a = math.tau * k / lugs
            m = Matrix.Rotation(-a, 3, "X")
            p.box((x, y + math.cos(a) * (r + 0.05), z + math.sin(a) * (r + 0.05)), (w * 0.96, 0.12, 0.2), TYRE, xf=m)

    def glass_box(p, c, s, col=GLASS):
        p.box(c, s, col)

    def pillars(p, x0, x1, z0, z1, y0, y1, col, t=0.1):
        for x in (x0, x1):
            for z in (z0, z1):
                p.box((x, (y0 + y1) / 2, z), (t, y1 - y0, t), col)

    # ---------------------------------------------------------------- tractors
    def tractor_vintage(cw):
        body, trim = [("#d8a22a", "#3a3a3e"), ("#4f8a3a", "#3a3a3e")][cw]
        p = Prop("tractor_vintage_%d" % cw)
        # rear axle housing and body
        p.box((0, 1.15, 0.7), (1.0, 0.9, 1.5), body)
        p.box((0, 1.45, -0.9), (0.85, 0.95, 2.0), body)                 # engine
        p.box((0, 2.0, -0.9), (0.7, 0.1, 1.9), trim)                    # hood top
        p.box((0, 1.5, -1.92), (0.8, 0.8, 0.06), "#2a2a2e")             # grille
        for k in range(5):
            p.box((0, 1.2 + k * 0.15, -1.96), (0.7, 0.03, 0.03), "#c9c4b2")
        p.box((0, 1.05, -0.4), (0.6, 0.55, 1.6), body)                  # belly/frame
        for x in (-0.22, 0.22):                                         # tall exhaust stacks
            p.frustum((x, 1.9, -1.45), 0.07, 0.07, 0.75, 8, trim)
        # steering column + wheel
        p.box((0, 1.95, 0.0), (0.06, 0.6, 0.06), trim)
        p.rot((0, 2.3, 0.0), (0.5, 0.04, 0.5), trim, "X", 0.5)
        # seat on a spring post
        p.box((0, 1.65, 1.2), (0.05, 0.45, 0.05), trim)
        p.box((0, 1.95, 1.25), (0.55, 0.1, 0.5), "#3a3a3e")
        p.box((0, 2.2, 1.45), (0.5, 0.35, 0.08), "#3a3a3e")
        # rear fenders
        for sx in (-1, 1):
            p.box((sx * 0.9, 1.95, 0.9), (0.5, 0.07, 1.3), body)
            wheel(p, sx * 1.05, 0.9, 0.9, 0.9, 0.42, body, lugs=14, rim="#8f8a7a", side=sx)
            wheel(p, sx * 0.5, 0.45, -1.75, 0.45, 0.2, body, side=sx)
        p.box((0, 0.4, -1.75), (1.0, 0.1, 0.1), trim)
        return p
    B["tractor_vintage_0"] = lambda: tractor_vintage(0)
    B["tractor_vintage_1"] = lambda: tractor_vintage(1)

    def tractor_modern_parts(p, bodycol, trimcol, z_off=0.0):
        z0 = z_off
        # chassis + bonnet
        p.box((0, 1.0, z0 - 0.8), (1.1, 0.45, 3.8), trimcol)
        p.box((0, 1.5, z0 - 1.3), (1.35, 0.9, 2.3), bodycol)
        p.rot((0, 2.0, z0 - 1.3), (1.25, 0.08, 2.3), bodycol, "X", 0.0)
        p.box((0, 1.4, z0 - 2.5), (1.2, 0.7, 0.14), "#34343a")          # grille
        for k in range(6):
            p.box((0, 1.15 + k * 0.1, z0 - 2.58), (1.1, 0.03, 0.03), "#9a9a9a")
        for sx in (-0.5, 0.5):
            p.box((sx, 1.7, z0 - 2.55), (0.22, 0.14, 0.05), "#f4ecc8")  # lights
        p.box((0, 0.7, z0 - 2.75), (1.5, 0.5, 0.35), "#5a5d62")         # front weight
        # cab
        cz = z0 + 0.35
        p.box((0, 2.05, cz), (1.7, 0.2, 1.9), trimcol)                  # floor
        pillars(p, -0.85, 0.85, cz - 0.9, cz + 0.9, 2.1, 3.75, trimcol, 0.1)
        for sx in (-0.87, 0.87):
            p.box((sx, 2.95, cz), (0.04, 1.2, 1.7), GLASS)
        p.box((0, 2.95, cz - 0.92), (1.7, 1.2, 0.04), GLASS)
        p.box((0, 2.95, cz + 0.92), (1.7, 1.2, 0.04), GLASS)
        p.box((0, 3.82, cz), (2.0, 0.12, 2.2), bodycol)                 # roof
        p.box((0, 2.55, cz + 0.5), (0.5, 0.5, 0.5), "#2e2e32")          # seat
        p.box((0.0, 2.9, cz + 0.8), (0.5, 0.7, 0.1), "#2e2e32")
        # exhaust and mirrors
        p.frustum((0.95, 1.6, z0 - 0.5), 0.07, 0.07, 2.0, 8, "#2a2a2e")
        for sx in (-1, 1):
            p.box((sx * 1.15, 3.1, cz - 0.9), (0.04, 0.4, 0.25), "#2a2a2e")
        # steps
        p.box((-0.95, 1.4, z0 + 0.1), (0.3, 0.06, 0.5), trimcol)
        # rear mudguards + wheels
        for sx in (-1, 1):
            p.box((sx * 1.35, 2.25, z0 + 0.65), (0.65, 0.09, 1.9), bodycol)
            wheel(p, sx * 1.35, 1.1, z0 + 0.65, 1.1, 0.55, bodycol, lugs=16, rim="#a8a8a8", side=sx)
            wheel(p, sx * 1.15, 0.72, z0 - 1.85, 0.72, 0.38, bodycol, lugs=12, rim="#a8a8a8", side=sx)
        p.box((0, 0.72, z0 - 1.85), (2.2, 0.12, 0.12), trimcol)
        p.box((0, 0.9, z0 + 0.65), (2.6, 0.2, 0.3), trimcol)

    def tractor_modern(cw):
        body = ["#b8322e", "#4f9a3a"][cw]
        p = Prop("tractor_modern_%d" % cw)
        tractor_modern_parts(p, body, "#4a4d52", 0.0)
        return p
    B["tractor_modern_0"] = lambda: tractor_modern(0)
    B["tractor_modern_1"] = lambda: tractor_modern(1)

    def trailer_rig(cw):
        body = ["#4f9a3a", "#c9732e"][cw]
        chassis = "#a8372e"
        p = Prop("trailer_rig_%d" % cw)
        tractor_modern_parts(p, body, "#34383c", -3.4)
        # drawbar
        p.box((0, 0.95, -0.8), (0.3, 0.2, 2.4), chassis)
        # trailer tub
        zc = 2.6
        p.box((0, 0.95, zc), (2.0, 0.25, 5.4), chassis)
        p.box((0, 2.2, zc), (2.5, 2.3, 5.2), body)
        for k in range(9):
            for sx in (-1, 1):
                p.box((sx * 1.27, 2.3, zc - 2.4 + k * 0.6), (0.06, 2.0, 0.12), "#2f6a28" if cw == 0 else "#a45a22")
        p.box((0, 3.4, zc - 2.62), (2.5, 0.2, 0.08), chassis)
        p.box((0, 3.4, zc + 2.62), (2.5, 0.2, 0.08), chassis)
        for z in (zc + 1.1, zc + 2.0, zc + 2.9):
            for sx in (-1, 1):
                wheel(p, sx * 1.2, 0.65, z - 0.4, 0.65, 0.38, "#c8c8c8", side=sx)
        # hydraulic ram
        p.box((0, 2.2, zc - 2.75), (0.2, 1.6, 0.2), "#5a5d62")
        return p
    B["trailer_rig_0"] = lambda: trailer_rig(0)
    B["trailer_rig_1"] = lambda: trailer_rig(1)

    # ---------------------------------------------------------------- vintage lorry
    def lorry(cw):
        body, wing = [("#b8352c", "#7a2420"), ("#2f5a8a", "#1f3a5a")][cw]
        p = Prop("lorry_%d" % cw)
        p.box((0, 0.8, 0), (1.5, 0.25, 6.4), "#26262a")                  # chassis
        # cab
        p.box((0, 1.95, -1.7), (2.0, 1.7, 1.5), body)
        p.box((0, 2.9, -1.75), (1.9, 0.12, 1.3), body)                   # roof
        p.box((0, 2.35, -2.46), (1.7, 0.9, 0.04), GLASS)                 # windscreen
        for sx in (-1.01, 1.01):
            p.box((sx, 2.4, -1.75), (0.04, 0.8, 1.0), GLASS)
        # bonnet and grille
        p.box((0, 1.65, -2.75), (1.5, 1.2, 1.1), body)
        p.box((0, 1.5, -3.32), (1.1, 1.0, 0.1), "#c9c4b2")
        for k in range(7):
            p.box((-0.45 + k * 0.15, 1.5, -3.38), (0.05, 0.95, 0.04), "#4a4a4a")
        for sx in (-0.75, 0.75):
            p.frustum((sx, 1.95, -3.33), 0.0, 0.0, 0.0, 3, "#f4ecc8") if False else None
            p.box((sx, 1.9, -3.32), (0.3, 0.3, 0.14), "#f4e8b8")
        for sx in (-1, 1):
            p.box((sx * 1.0, 1.1, -2.85), (0.42, 0.18, 1.6), wing)       # wings
            p.box((sx * 0.9, 0.95, -1.7), (0.4, 0.06, 1.3), "#26262a")
        p.box((0, 0.85, -3.5), (2.1, 0.14, 0.18), "#c9c4b2")             # bumper
        # wooden flat bed with stakes
        bed = "#c9a56a"
        p.box((0, 1.15, 1.45), (2.2, 0.15, 3.9), "#8a6a40")
        for sx in (-1, 1):
            for k in range(7):
                p.box((sx * 1.1, 1.8, -0.35 + k * 0.62), (0.07, 1.2, 0.09), "#6a4a2a")
            for j in range(3):
                p.box((sx * 1.1, 1.4 + j * 0.34, 1.45), (0.04, 0.26, 3.8), bed)
        for j in range(3):
            p.box((0, 1.4 + j * 0.34, -0.45), (2.15, 0.26, 0.04), bed)
        # wheels (single front, dual rear) with orange hubs
        hub = "#e8873a"
        for sx in (-1, 1):
            wheel(p, sx * 0.95, 0.62, -2.55, 0.62, 0.3, hub, rim="#d8d4c4", side=sx)
            wheel(p, sx * 0.95, 0.62, 1.7, 0.62, 0.3, hub, rim="#d8d4c4", side=sx)
            wheel(p, sx * 0.62, 0.62, 1.7, 0.62, 0.3, hub, rim="#d8d4c4", side=sx)
        return p
    B["lorry_0"] = lambda: lorry(0)
    B["lorry_1"] = lambda: lorry(1)

    # ---------------------------------------------------------------- vans
    def extrude_zy(p, prof, hw, col, glass_edges=(), glass=GLASS, dark_edges=(), dark="#1a1a1d"):
        """Prism along x from a side profile of (z, y) points; edge indices can be painted as glass or dark trim."""
        n = len(prof)
        area = sum(prof[i][0] * prof[(i + 1) % n][1] - prof[(i + 1) % n][0] * prof[i][1] for i in range(n))
        sgn = 1.0 if area > 0 else -1.0
        for sx in (-1, 1):
            p._face([(sx * hw, y, z) for z, y in (prof if sx > 0 else prof[::-1])], lin(col), (sx, 0, 0))
        for i in range(n):
            (z0, y0), (z1, y1) = prof[i], prof[(i + 1) % n]
            nz, ny = (y1 - y0) * sgn, -(z1 - z0) * sgn
            c = lin(glass if i in glass_edges else (dark if i in dark_edges else col))
            p._face([(-hw, y0, z0), (hw, y0, z0), (hw, y1, z1), (-hw, y1, z1)], c, (0, ny, nz))

    def side_poly(p, pts, hw, col, off=0.012, alpha=1.0):
        """Flat polygon (z, y points) laid on both sides of the body. alpha 0.42 marks weathering the shader tints per stage."""
        for sx in (-1, 1):
            p._face([(sx * (hw + off), y, z) for z, y in (pts if sx > 0 else pts[::-1])], lin(col, alpha), (sx, 0, 0))

    def side_disc(p, z, y, r, hw, col, off=0.012, n=14, ry=None, alpha=1.0):
        side_poly(p, [(z + math.cos(math.tau * j / n) * r, y + math.sin(math.tau * j / n) * (ry or r)) for j in range(n)], hw, col, off, alpha)

    def front_disc(p, x, y, z, r, col, n=10, sgn=-1):
        p._face([(x + math.cos(math.tau * j / n) * r, y + math.sin(math.tau * j / n) * r, z) for j in range(n)][::(-sgn)], lin(col), (0, 0, sgn))

    def glass_quad(p, pts3, col, normal):
        p._face(pts3, lin(col), normal)

    def van_wheels(p, hw, zf, zr, r, w, rim, hub="#8a8a8a", arch=1.3, lugs=0):
        for sx in (-1, 1):
            wheel(p, sx * (hw - 0.02), r, zf, r, w, hub, rim=rim, side=sx)
            wheel(p, sx * (hw - 0.02), r, zr, r, w, hub, rim=rim, side=sx)
        for zc in (zf, zr):   # a ring of rust round each wheel arch, under the black arch
            side_disc(p, zc, r, r * arch * 1.07, hw, "#6e4430", 0.0125, alpha=0.42)
        side_disc(p, zf, r, r * arch, hw, "#141416", 0.014)
        side_disc(p, zr, r, r * arch, hw, "#141416", 0.014)


    def van_wear(p, hw, z0, z1, seed, amount=1.0):
        """Rust creeping along the sill and door bottoms, with drips and a streaked roof edge (alpha 0.42: tinted per stage)."""
        import random as _r
        rg = _r.Random(seed)
        rusts = ("#8f5434", "#a2643e", "#76452c")
        z = z0 + 0.1
        while z < z1 - 0.2:
            ln = rg.uniform(0.25, 0.9)
            side_poly(p, [(z, 0.40), (z + ln, 0.40), (z + ln * 0.9, 0.40 + rg.uniform(0.05, 0.16) * amount), (z + ln * 0.2, 0.40 + rg.uniform(0.04, 0.12) * amount)], hw, rg.choice(rusts), 0.0135, 0.42)
            for _ in range(rg.randint(0, 2)):   # drips running up from the sill into the paint
                dz = z + rg.uniform(0.0, ln)
                side_poly(p, [(dz, 0.5), (dz + 0.05, 0.5), (dz + 0.035, 0.5 + rg.uniform(0.1, 0.34) * amount), (dz + 0.015, 0.5 + rg.uniform(0.08, 0.3) * amount)], hw, rg.choice(rusts), 0.0135, 0.42)
            z += ln + rg.uniform(0.35, 1.0)
        for k in range(3):   # roof gutter streaks running down the sides
            zz = rg.uniform(z0 + 0.4, z1 - 0.4)
            side_poly(p, [(zz, 2.66), (zz + 0.06, 2.66), (zz + 0.05, 2.66 - rg.uniform(0.2, 0.5)), (zz + 0.01, 2.66 - rg.uniform(0.2, 0.45))], hw, "#6a4a32", 0.0135, 0.42)

    def mirror(p, sx, y, z, arm="#26262a", size=(0.1, 0.34, 0.22)):
        p.box((sx * 1.06, y, z), (0.2, 0.05, 0.05), arm)
        p.box((sx * 1.17, y - 0.05, z), size, "#26262a")
        p.box((sx * 1.17, y - 0.05, z - size[2] * 0.52), (size[0] * 0.8, size[1] * 0.85, 0.02), "#8fa8b0")

    # ---------------------------------------------------------------- yellow high-roof van
    def van_yellow(cw):
        body = ["#e8b82a", "#e6e4dc"][cw]
        p = Prop("van_yellow_%d" % cw)
        hw = 0.95
        prof = [(-2.5, 0.40), (-2.5, 1.15), (-2.44, 1.26), (-2.05, 1.34), (-1.98, 1.40), (-1.5, 2.28), (-1.4, 2.68), (-1.2, 2.76),
                (2.3, 2.76), (2.5, 2.68), (2.5, 0.40)]
        extrude_zy(p, prof, hw, body, glass_edges=(4,))
        # dark A-pillar frame around the windscreen
        p.box((0.0, 1.86, -1.74), (1.78, 0.05, 0.06), "#1a1a1d")
        # side windows and door shut lines
        side_poly(p, [(-1.45, 1.55), (-0.45, 1.55), (-0.45, 2.3), (-1.32, 2.3)], hw, GLASS, 0.014)
        side_poly(p, [(-1.45, 1.52), (-0.42, 1.52), (-0.42, 1.55), (-1.45, 1.55)], hw, "#1a1a1d", 0.015)
        for z in (-0.42, 1.15):
            side_poly(p, [(z - 0.02, 0.5), (z + 0.02, 0.5), (z + 0.02, 2.55), (z - 0.02, 2.55)], hw, "#2a2a2e", 0.014)
        for sx in (-1, 1):
            p.box((sx * 0.98, 1.4, -0.22), (0.05, 0.05, 0.22), "#26262a")                 # door handle
            p.box((sx * 0.98, 1.0, 0.0), (0.02, 0.03, 4.0), "#c99a1e" if cw == 0 else "#bdb9ac")   # body crease
        # nose: grille panel, round headlights, indicators, bumper, plate
        p.box((0, 0.88, -2.52), (1.1, 0.3, 0.04), "#1a1a1d")
        for k in range(4):
            p.box((0, 0.78 + k * 0.08, -2.545), (1.0, 0.02, 0.02), "#6a6a6e")
        for sx in (-0.72, 0.72):
            front_disc(p, sx, 0.95, -2.53, 0.18, "#f4ecc8", 10)
            p.frustum((sx, 0.95 - 0.2, -2.52), 0.0, 0.0, 0.0, 3, "#000000") if False else None
            p.box((sx, 0.95, -2.515), (0.42, 0.42, 0.03), "#1a1a1d")
            p.box((sx * 1.0 + sx * 0.0, 0.62, -2.54), (0.26, 0.1, 0.03), "#e88a1a")
        p.box((0, 0.55, -2.58), (2.0, 0.24, 0.16), "#26262a")
        p.box((0, 0.58, -2.67), (0.5, 0.14, 0.02), "#e8e4d4")
        p.box((0, 0.55, 2.56), (2.0, 0.24, 0.16), "#26262a")
        # rear lights
        for sx in (-0.85, 0.85):
            p.box((sx, 1.05, 2.52), (0.16, 0.5, 0.03), "#c8302a")
        p.box((0, 1.75, 2.52), (0.03, 1.6, 0.03), "#2a2a2e")       # rear door seam
        # roof: vent and rain gutter
        p.box((0, 2.8, 0.3), (0.55, 0.06, 0.55), "#2a2a2e")
        for sx in (-0.95, 0.95):
            p.box((sx, 2.7, 0.55), (0.04, 0.05, 3.6), "#a8a49a")
        mirror(p, -1, 1.95, -1.55)
        mirror(p, 1, 1.95, -1.55)
        van_wheels(p, hw, -1.6, 1.55, 0.42, 0.26, "#c8c8c8")
        van_wear(p, hw, -2.3, 2.3, 21 + cw)
        p.box((0, 0.32, 0.0), (1.7, 0.18, 4.4), "#141416")
        return p
    B["van_yellow_0"] = lambda: van_yellow(0)
    B["van_yellow_1"] = lambda: van_yellow(1)

    # ---------------------------------------------------------------- modern white panel van
    def van_white(cw):
        body, band = [("#e6e8ec", "#34383c"), ("#456287", "#2c3440")][cw]
        p = Prop("van_white_%d" % cw)
        hw = 0.98
        prof = [(-3.0, 0.42), (-3.0, 1.0), (-2.9, 1.18), (-2.2, 1.34), (-1.55, 1.42), (-0.7, 2.5), (-0.45, 2.78), (-0.2, 2.86),
                (2.75, 2.86), (3.0, 2.78), (3.0, 0.42)]
        extrude_zy(p, prof, hw, body, glass_edges=(4,))
        # lower plastic band, black bumpers, arches
        side_poly(p, [(-2.95, 0.48), (2.95, 0.48), (2.95, 0.9), (-2.95, 0.9)], hw, band, 0.012)
        p.box((0, 0.58, -3.02), (1.96, 0.38, 0.14), band)
        p.box((0, 0.58, 3.02), (1.96, 0.34, 0.14), band)
        # wraparound windscreen frame, big side windows
        p.box((0, 2.0, -1.0), (1.84, 0.05, 0.05), "#1a1a1d")
        side_poly(p, [(-1.42, 1.6), (-0.45, 1.6), (-0.45, 2.42), (-0.82, 2.42)], hw, GLASS, 0.014)
        side_poly(p, [(-0.78, 1.6), (-0.42, 1.6), (-0.42, 2.42), (-0.82, 2.42)], hw, "#1a1a1d", 0.0145) if False else None
        for z in (-0.3, 1.6):
            side_poly(p, [(z - 0.02, 0.55), (z + 0.02, 0.55), (z + 0.02, 2.7), (z - 0.02, 2.7)], hw, "#8a8e94", 0.014)
        side_poly(p, [(-0.3, 1.42), (1.6, 1.42), (1.6, 1.45), (-0.3, 1.45)], hw, "#8a8e94", 0.015)
        for sx in (-1, 1):
            p.box((sx * 1.0, 1.5, -0.1), (0.05, 0.06, 0.28), "#26262a")
            p.box((sx * 1.0, 0.95, 0.0), (0.02, 0.03, 5.6), "#c8cace" if cw == 0 else "#37507a")
        # front: wide grille with a plain bar, angular lights, fog lamps, plate
        p.box((0, 1.0, -3.02), (1.2, 0.42, 0.04), "#2a2a2e")
        p.box((0, 1.0, -3.045), (1.2, 0.05, 0.02), "#9a9a9a")
        for k in range(3):
            p.box((0, 0.88 + k * 0.1, -3.045), (1.1, 0.02, 0.02), "#5a5a5e")
        for sx in (-0.78, 0.78):
            p.box((sx, 1.1, -2.98), (0.4, 0.2, 0.08), "#e8e8dc")
            p.box((sx, 1.1, -3.03), (0.36, 0.08, 0.02), "#c8d4d8")
            p.box((sx * 0.92, 0.62, -3.1), (0.18, 0.12, 0.04), "#f4ecc8")
        p.box((0, 0.58, -3.1), (0.5, 0.14, 0.02), "#e8e4d4")
        # rear lights and doors seam, roof vents
        for sx in (-0.88, 0.88):
            p.box((sx, 1.2, 3.02), (0.12, 0.8, 0.03), "#c8302a")
        p.box((0, 1.8, 3.01), (0.03, 1.9, 0.03), "#8a8e94")
        for z in (-0.5, 0.6):
            p.box((0, 2.9, z), (0.5, 0.05, 0.35), "#8a8e94") if z < 0 else None
        mirror(p, -1, 2.0, -1.45, size=(0.14, 0.4, 0.26))
        mirror(p, 1, 2.0, -1.45, size=(0.14, 0.4, 0.26))
        van_wheels(p, hw, -1.9, 1.95, 0.4, 0.27, "#c8c8c8")
        van_wear(p, hw, -2.8, 2.8, 31 + cw, 0.7)
        p.box((0, 0.33, 0.0), (1.7, 0.18, 5.4), "#141416")
        return p
    B["van_white_0"] = lambda: van_white(0)
    B["van_white_1"] = lambda: van_white(1)

    # ---------------------------------------------------------------- rusty old van
    def van_rusty(cw):
        base, patch = [("#8a5a3a", "#5f8a86"), ("#7a5236", "#8a8f90")][cw]
        p = Prop("van_rusty_%d" % cw)
        hw = 0.98
        prof = [(-2.4, 0.40), (-2.4, 1.2), (-2.3, 1.45), (-2.05, 1.5), (-1.8, 2.35), (-1.7, 2.62), (-1.4, 2.74), (-0.9, 2.78),
                (1.6, 2.78), (2.1, 2.7), (2.4, 2.55), (2.4, 0.40)]
        extrude_zy(p, prof, hw, base, glass_edges=(), dark_edges=())
        # broken windscreen: dark panes, split by a centre post, with frame
        p.rot((0, 2.0, -1.93), (1.8, 0.84, 0.03), DARK_GLASS, "X", -0.78) if False else None
        wz0, wy0, wz1, wy1 = -2.04, 1.52, -1.77, 2.36
        for sx0, sx1 in ((-0.9, -0.04), (0.04, 0.9)):
            glass_quad(p, [(sx0, wy0, wz0 - 0.01), (sx1, wy0, wz0 - 0.01), (sx1, wy1, wz1 - 0.01), (sx0, wy1, wz1 - 0.01)], DARK_GLASS, (0, 0.3, -1.0))
        glass_quad(p, [(0.5, wy0 + 0.4, wz0 - 0.012), (0.9, wy0 + 0.4, wz0 - 0.012), (0.9, wy0 + 0.8, wz1 - 0.35), (0.7, wy0 + 0.2, wz0 - 0.012)], "#7a8a8a", (0, 0.3, -1.0))
        # side windows (one cracked) and sliding door seams
        side_poly(p, [(-1.6, 1.55), (-0.7, 1.55), (-0.7, 2.3), (-1.5, 2.3)], hw, DARK_GLASS, 0.014)
        side_poly(p, [(-1.0, 1.55), (-0.7, 1.55), (-0.7, 2.0)], hw, "#6a7a7a", 0.0145)
        for z in (-0.6, 1.1):
            side_poly(p, [(z - 0.02, 0.5), (z + 0.02, 0.5), (z + 0.02, 2.55), (z - 0.02, 2.55)], hw, "#2a1a10", 0.014)
        # rust: patches of faded paint, dark rust and drips on both sides
        for sx in (-1, 1):
            pz = 0.2 if sx > 0 else -0.1
            side_poly(p, [(0.1 + pz, 1.7), (1.6 + pz, 1.75), (1.55 + pz, 2.55), (0.2 + pz, 2.5)], hw, patch, 0.016) if False else None
        side_poly(p, [(0.1, 1.55), (1.7, 1.6), (1.65, 2.5), (0.15, 2.45)], hw, patch, 0.016)
        side_poly(p, [(-0.5, 0.95), (0.6, 1.0), (0.5, 1.55), (-0.45, 1.5)], hw, patch, 0.016)
        side_poly(p, [(1.3, 0.52), (2.35, 0.52), (2.3, 1.0), (1.35, 1.1)], hw, "#5a3a22", 0.017)
        side_poly(p, [(-1.9, 0.6), (-1.0, 0.55), (-1.1, 0.95), (-1.85, 1.0)], hw, "#6a4228", 0.017)
        for z in (0.3, 0.9, 1.5, 2.0, -0.3):
            side_poly(p, [(z, 0.5), (z + 0.06, 0.5), (z + 0.05, 1.1 + (z % 0.4)), (z + 0.02, 1.1 + (z % 0.4))], hw, "#4a2a16", 0.018)
        # roof: peeling paint and rust
        p.box((0.0, 2.79, 0.6), (1.4, 0.03, 2.0), patch)
        p.box((-0.5, 2.8, 1.5), (0.7, 0.03, 0.9), "#6a4228")
        p.box((0.45, 2.8, -0.3), (0.6, 0.03, 0.8), "#5a3a22")
        # nose: big chrome-barred grille, round headlights (one dim), tube bumper, bonnet crease
        p.box((0, 0.95, -2.43), (1.3, 0.62, 0.05), "#2a2a2e")
        for k in range(5):
            p.box((0, 0.7 + k * 0.12, -2.46), (1.25, 0.04, 0.03), "#9a968a")
        for sx in (-0.72, 0.72):
            front_disc(p, sx, 1.0, -2.44, 0.22, "#d8d0b0" if sx < 0 else "#7a7a6a", 10)
            p.box((sx, 1.0, -2.425), (0.5, 0.5, 0.03), "#6a6a60")
        p.box((0, 0.46, -2.55), (2.1, 0.12, 0.12), "#9a968a")        # tube bumper
        for sx in (-0.85, 0.85):
            p.box((sx, 0.56, -2.5), (0.07, 0.3, 0.07), "#6a6a60")
        p.box((0, 0.5, 2.46), (2.0, 0.14, 0.1), "#6a6a60")
        # rear: doors seam, one tail light gone
        p.box((0, 1.6, 2.42), (0.03, 1.9, 0.03), "#2a1a10")
        p.box((0.8, 1.2, 2.43), (0.12, 0.4, 0.03), "#8a2a22")
        van_wheels(p, hw, -1.5, 1.55, 0.4, 0.24, "#5a4a3a", hub="#4a3a2a", arch=1.25)
        p.box((0, 0.32, 0.0), (1.7, 0.18, 4.4), "#141416")
        return p
    B["van_rusty_0"] = lambda: van_rusty(0)
    B["van_rusty_1"] = lambda: van_rusty(1)

    return B
