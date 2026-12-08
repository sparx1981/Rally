"""People parts for make_props.py (imported by it): cockpit hands, sleeves and gear lever, then figures.

Authored in Godot terms (y up, metres). Colour markers recoloured by the game: sleeve #ff00ff -> the car's suit colour.
"""
import math, random
from mathutils import Vector, Matrix


def register(Prop, lin):
    B = {}
    GLOVE = "#2d2f36"
    GLOVE2 = "#3b3e48"
    SLEEVE = "#ff00ff"

    def prism_z(p, r0, r1, z0, z1, n, col):
        """n-sided tapered prism along z (open ends)."""
        c = lin(col)
        for j in range(n):
            a0, a1 = math.tau * j / n, math.tau * (j + 1) / n
            am = (a0 + a1) / 2
            P = lambda a, r, z: (math.cos(a) * r, math.sin(a) * r, z)
            p._face([P(a0, r0, z0), P(a1, r0, z0), P(a1, r1, z1), P(a0, r1, z1)], c, (math.cos(am), math.sin(am), 0))

    def hand(mirror):
        sy = -1.0 if mirror else 1.0
        p = Prop("cockpit_hand_%s" % ("b" if mirror else "a"))

        def bx(c, s, col):
            p.box((c[0], c[1] * sy, c[2]), s, col)
        # palm and the back of the hand, rounded off by a second block
        bx((-0.034, 0.0, -0.014), (0.05, 0.088, 0.042), GLOVE)
        bx((-0.052, 0.0, -0.02), (0.02, 0.078, 0.036), GLOVE2)
        # four fingers wrapping the rim: behind it, round the outside, then across the front
        for i in range(4):
            y = (-0.032 + 0.0213 * i)
            ln = 0.02 + (0.004 if i in (1, 2) else 0.0)
            bx((0.004, y, -0.023), (0.05, 0.019, 0.017), GLOVE if i % 2 else GLOVE2)
            bx((0.03, y, 0.0), (0.017, 0.019, 0.06), GLOVE)
            bx((0.012, y, 0.023), (0.042, 0.019, 0.017), GLOVE2)
            bx((-0.012, y, 0.0225), (ln, 0.017, 0.015), GLOVE)
        # thumb along the front of the rim
        bx((-0.012, 0.058, 0.014), (0.028, 0.038, 0.02), GLOVE2)
        bx((-0.002, 0.083, 0.022), (0.024, 0.026, 0.016), GLOVE)
        # cuff and the start of the sleeve at the wrist
        bx((-0.048, -0.012 + 0.0, -0.058), (0.062, 0.07, 0.036), "#e4e0d2")
        bx((-0.048, -0.012, -0.082), (0.066, 0.074, 0.016), SLEEVE)
        return p
    B["cockpit_hand_a"] = lambda: hand(False)
    B["cockpit_hand_b"] = lambda: hand(True)

    def sleeve(name, r0, r1, cuff):
        p = Prop(name)
        prism_z(p, r0, r1, 0.0, 1.0, 8, SLEEVE)
        if cuff:
            prism_z(p, r1 * 1.04, r1 * 1.04, 0.86, 1.0, 8, "#e4e0d2")
        return p
    B["sleeve_upper"] = lambda: sleeve("sleeve_upper", 0.052, 0.046, False)
    B["sleeve_fore"] = lambda: sleeve("sleeve_fore", 0.046, 0.036, True)

    def lever():
        p = Prop("gear_lever")
        p.frustum((0, 0, 0), 0.07, 0.05, 0.05, 8, "#26262a")             # boot
        p.frustum((0, 0.05, 0), 0.012, 0.012, 0.16, 6, "#8f9296")        # stick
        p.frustum((0, 0.2, 0), 0.026, 0.02, 0.05, 8, "#1c1c20", top="#2a2a2e")   # knob
        return p
    B["gear_lever"] = lever

    return B
