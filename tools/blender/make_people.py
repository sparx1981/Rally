"""People parts for make_props.py (imported by it): cockpit hands, sleeves and gear lever, then figures.

Authored in Godot terms (y up, metres). Colour markers recoloured by the game: sleeve #ff00ff -> the car's suit colour.
"""
import math, random
from mathutils import Vector, Matrix


def register(Prop, lin):
    B = {}
    GLOVE = "#6b4a30"
    GLOVE2 = "#7d593a"
    SLEEVE = "#ff00ff"

    def prism_z(p, r0, r1, z0, z1, n, col):
        """n-sided tapered prism along z (open ends)."""
        c = lin(col)
        for j in range(n):
            a0, a1 = math.tau * j / n, math.tau * (j + 1) / n
            am = (a0 + a1) / 2
            P = lambda a, r, z: (math.cos(a) * r, math.sin(a) * r, z)
            p._face([P(a0, r0, z0), P(a1, r0, z0), P(a1, r1, z1), P(a0, r1, z1)], c, (math.cos(am), math.sin(am), 0))

    def tube(p, a, b, r0, r1, col, n=7, sy=1.0):
        """Tapered n-sided tube between two points with flat end caps (a limb segment)."""
        a = Vector((a[0], a[1] * sy, a[2])); b = Vector((b[0], b[1] * sy, b[2]))
        d = (b - a)
        if d.length < 1e-6:
            return
        d.normalize()
        ref = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
        u = d.cross(ref).normalized(); v = d.cross(u).normalized()
        c = lin(col)
        ring = lambda cen, r, j: tuple(cen + (u * math.cos(math.tau * j / n) + v * math.sin(math.tau * j / n)) * r)
        for j in range(n):
            am = math.tau * (j + 0.5) / n
            nrm = tuple(u * math.cos(am) + v * math.sin(am))
            p._face([ring(a, r0, j), ring(a, r0, j + 1), ring(b, r1, j + 1), ring(b, r1, j)], c, nrm)
        p._face([ring(a, r0, j) for j in range(n)], c, tuple(-d))
        p._face([ring(b, r1, j) for j in range(n)], c, tuple(d))

    def hand(mirror):
        sy = -1.0 if mirror else 1.0
        p = Prop("cockpit_hand_%s" % ("b" if mirror else "a"))

        def tb(a, b, r0, r1, col, n=7):
            tube(p, a, b, r0, r1, col, n, sy)
        # palm: a stack of rounded bars across the hand, fatter at the heel
        for k, (x, z, r) in enumerate([(-0.044, -0.020, 0.021), (-0.026, -0.026, 0.020), (-0.004, -0.030, 0.018)]):
            tb((x, -0.040, z), (x, 0.046, z), r, r * 0.95, GLOVE2 if k % 2 else GLOVE, 8)
        # four fingers, each three bent phalanges wrapping behind, outside and across the front of the rim
        for i in range(4):
            y = -0.033 + 0.022 * i
            L = 1.0 + (0.08 if i in (1, 2) else (-0.1 if i == 3 else 0.0))
            pts = [(-0.004, y, -0.031), (0.027, y, -0.028), (0.040, y, -0.002), (0.030, y, 0.025), (0.006 * L, y, 0.036 * L)]
            rs = [0.0112, 0.0105, 0.0098, 0.0092, 0.0085]
            for k in range(4):
                tb(pts[k], pts[k + 1], rs[k], rs[k + 1], GLOVE if k % 2 == 0 else GLOVE2)
        # thumb: base muscle then two joints laid along the front of the rim
        tb((-0.030, 0.045, -0.014), (-0.014, 0.060, 0.008), 0.016, 0.0125, GLOVE2)
        tb((-0.014, 0.060, 0.008), (0.002, 0.066, 0.028), 0.0125, 0.0105, GLOVE)
        tb((0.002, 0.066, 0.028), (0.020, 0.062, 0.038), 0.0105, 0.0090, GLOVE2)
        # wrist and the cuff of the sleeve
        tb((-0.046, -0.004, -0.034), (-0.050, -0.012, -0.070), 0.030, 0.027, GLOVE2, 8)
        
        return p
    B["cockpit_hand_a"] = lambda: hand(False)
    B["cockpit_hand_b"] = lambda: hand(True)

    def sleeve(name, r0, r1, cuff):
        p = Prop(name)
        prism_z(p, r0, r1, 0.0, 1.0, 10, SLEEVE)
        if cuff:
            prism_z(p, (r0 + (r1 - r0) * 0.86) * 1.08, r1 * 1.08, 0.86, 1.0, 10, "#e4e0d2")
        return p
    B["sleeve_upper"] = lambda: sleeve("sleeve_upper", 0.054, 0.046, False)
    B["sleeve_fore"] = lambda: sleeve("sleeve_fore", 0.046, 0.033, True)

    def lever():
        p = Prop("gear_lever")
        p.frustum((0, 0, 0), 0.07, 0.05, 0.05, 8, "#26262a")             # boot
        p.frustum((0, 0.05, 0), 0.012, 0.012, 0.16, 6, "#8f9296")        # stick
        p.frustum((0, 0.2, 0), 0.026, 0.02, 0.05, 8, "#1c1c20", top="#2a2a2e")   # knob
        return p
    B["gear_lever"] = lever

    return B
