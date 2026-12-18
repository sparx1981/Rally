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

    def tube(p, a, b, r0, r1, col, n=7, sy=1.0, e=(1.0, 1.0)):
        """Tapered n-sided tube between two points with flat end caps (a limb segment)."""
        a = Vector((a[0], a[1] * sy, a[2])); b = Vector((b[0], b[1] * sy, b[2]))
        d = (b - a)
        if d.length < 1e-6:
            return
        d.normalize()
        ref = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
        u = d.cross(ref).normalized(); v = d.cross(u).normalized()
        c = lin(col)
        ring = lambda cen, r, j: tuple(cen + (u * math.cos(math.tau * j / n) * e[0] + v * math.sin(math.tau * j / n) * e[1]) * r)
        for j in range(n):
            am = math.tau * (j + 0.5) / n
            nrm = tuple(u * math.cos(am) + v * math.sin(am))
            p._face([ring(a, r0, j), ring(a, r0, j + 1), ring(b, r1, j + 1), ring(b, r1, j)], c, nrm)
        p._face([ring(a, r0, j) for j in range(n)], c, tuple(-d))
        p._face([ring(b, r1, j) for j in range(n)], c, tuple(d))

    def hand(mirror):
        sy = -1.0 if mirror else 1.0
        p = Prop("cockpit_hand_%s" % ("b" if mirror else "a"))

        def tb(a, b, r0, r1, col, n=8, e=(1.0, 1.0)):
            tube(p, a, b, r0, r1, col, n, sy, e)

        # A broad palm tapering into a cuff, with a separate padded panel on the back.
        tb((-0.048, 0, -0.081), (-0.041, 0, -0.042), 0.023, 0.033, GLOVE, 10, (0.70, 1.32))
        tb((-0.041, 0, -0.042), (-0.002, 0, -0.026), 0.033, 0.025, GLOVE, 10, (0.60, 1.62))
        tb((-0.037, 0, -0.049), (-0.006, 0, -0.044), 0.025, 0.023, "#946b46", 8, (0.28, 1.30))
        tb((-0.048, 0, -0.080), (-0.048, 0, -0.071), 0.024, 0.026, "#443329", 10, (0.80, 1.10))
        # Stagger the knuckles and taper each finger around the wheel rim.
        for i in range(4):
            y = -0.032 + 0.021 * i
            length = (0.84, 1.0, 1.06, 0.96)[i]
            pts = [(-0.010, y, -0.029), (0.024 * length, y, -0.027),
                   (0.037 * length, y, -0.002), (0.028 * length, y, 0.022),
                   (0.004, y - 0.003, 0.027 * length)]
            rs = [0.012, 0.0116, 0.0105, 0.0095, 0.0075]
            for k in range(4):
                tb(pts[k], pts[k + 1], rs[k], rs[k + 1], GLOVE2 if k == 0 else GLOVE)
        # thumb: base muscle then two joints laid along the front of the rim
        tb((-0.030, 0.045, -0.014), (-0.014, 0.060, 0.008), 0.016, 0.0125, GLOVE2)
        tb((-0.014, 0.060, 0.008), (0.002, 0.066, 0.028), 0.0125, 0.0105, GLOVE)
        tb((0.002, 0.066, 0.028), (0.020, 0.062, 0.038), 0.0105, 0.0090, GLOVE2)
        return p
    B["cockpit_hand_a"] = lambda: hand(False)
    B["cockpit_hand_b"] = lambda: hand(True)

    def sleeve(name, r0, r1, cuff):
        p = Prop(name)
        # The ends overlap at the elbow. Folds break up the silhouette under cabin lighting.
        rings = [(-0.06, r0 * 0.86), (0.04, r0), (0.26, r0 * 1.03),
                 (0.57, (r0 + r1) * 0.52), (0.75, r1 * 1.09), (0.89, r1), (1.04, r1 * 0.91)]
        for (z0, a), (z1, b) in zip(rings, rings[1:]):
            prism_z(p, a, b, z0, z1, 10, SLEEVE)
        if cuff:
            prism_z(p, r1 * 1.13, r1 * 1.06, 0.83, 1.0, 10, "#343238")
            prism_z(p, r1 * 1.10, r1 * 1.10, 0.89, 0.92, 10, "#c5bca9")
        return p
    B["sleeve_upper"] = lambda: sleeve("sleeve_upper", 0.054, 0.046, False)
    B["sleeve_fore"] = lambda: sleeve("sleeve_fore", 0.046, 0.033, True)

    def lever():
        p = Prop("gear_lever")
        p.frustum((0, 0, 0), 0.074, 0.058, 0.022, 8, "#504e4b")
        p.frustum((0, 0.022, 0), 0.061, 0.044, 0.023, 8, "#26262a")
        p.frustum((0, 0.045, 0), 0.047, 0.026, 0.025, 8, "#333237")
        p.frustum((0, 0.05, 0), 0.012, 0.012, 0.16, 6, "#8f9296")        # stick
        p.frustum((0, 0.19, 0), 0.012, 0.028, 0.020, 10, "#252529")
        p.frustum((0, 0.21, 0), 0.028, 0.023, 0.027, 10, "#343438")
        p.frustum((0, 0.237, 0), 0.023, 0.017, 0.009, 10, "#424147", top="#a39c8a")
        return p
    B["gear_lever"] = lever

    def handbrake():
        p = Prop("cockpit_handbrake")
        p.box((0, 0.017, 0), (0.060, 0.034, 0.15), "#303033")
        p.box((0, 0.043, -0.013), (0.044, 0.032, 0.059), "#514e49")
        p.beam((0, 0.044, -0.013), (0, 0.225, -0.097), 0.021, "#777572")
        tube(p, (0, 0.213, -0.091), (0, 0.292, -0.128), 0.017, 0.016, "#453736")
        tube(p, (0, 0.280, -0.122), (0, 0.290, -0.127), 0.017, 0.017, "#a95540")
        return p

    B["cockpit_handbrake"] = handbrake

    # ---------------------------------------------------------------- figures (face +z, feet on y=0, ~1.75 m)
    # Markers the game recolours per person: shirt #ff00ff, trousers #00ffff, hat #ffff00, skin #ff8000.
    SHIRT, PANTS, HAT, SKIN = "#ff00ff", "#00ffff", "#ffff00", "#ff8000"
    SHOE = "#33302e"
    HIVIS = "#ff7a1a"
    V = lambda *a: Vector(a)

    def limb(p, pts, r0, r1, col, n=7):
        """Chain of tubes through pts, radius easing r0 -> r1."""
        for k in range(len(pts) - 1):
            t0, t1 = k / (len(pts) - 1), (k + 1) / (len(pts) - 1)
            tube(p, pts[k], pts[k + 1], r0 + (r1 - r0) * t0, r0 + (r1 - r0) * t1, col, n)

    def person(name, arm_l, arm_r, hat="cap", shirt=SHIRT, pants=PANTS, skin=SKIN, vest=False, stance=0.0,
               prop=None, hair="#4b3a2e", helmet=None):
        """arm_* = (elbow, wrist) points for the person's left/right arm (x>0 = person's left)."""
        p = Prop(name)
        for sd in (-1, 1):
            hip = V(sd * 0.095, 0.92, 0)
            knee = V(sd * (0.10 + stance * 0.5), 0.50, 0.03)
            ankle = V(sd * (0.105 + stance), 0.07, 0.0)
            limb(p, [hip, knee, ankle], 0.082, 0.052, pants, 7)
            p.box((sd * (0.105 + stance), 0.035, 0.055), (0.115, 0.07, 0.25), SHOE)
        # pelvis, torso (waist -> chest, wider than deep), shoulders
        tube(p, V(0, 0.88, 0), V(0, 1.02, 0), 0.165, 0.16, pants, 8, e=(0.68, 1.0))
        tube(p, V(0, 1.0, 0), V(0, 1.46, 0), 0.16, 0.2, shirt, 8, e=(0.66, 1.05))
        tube(p, V(0, 1.44, 0), V(0, 1.5, 0), 0.2, 0.1, shirt, 8, e=(0.66, 1.05))
        if vest:
            tube(p, V(0, 1.02, 0), V(0, 1.45, 0), 0.172, 0.208, HIVIS, 8, e=(0.7, 1.06))
            tube(p, V(0, 1.2, 0), V(0, 1.24, 0), 0.176, 0.178, "#e9e6dc", 8, e=(0.7, 1.06))
        tube(p, V(0, 1.5, 0), V(0, 1.58, 0), 0.052, 0.05, skin, 7)    # neck
        # head: rounded block with a nose, hair and a hat or helmet
        tube(p, V(0, 1.585, 0), V(0, 1.78, 0), 0.098, 0.1, skin, 8, e=(1.1, 0.95))
        p.box((0, 1.665, 0.112), (0.034, 0.05, 0.04), skin)
        for ex in (-0.04, 0.04):
            p.box((ex, 1.7, 0.1), (0.022, 0.022, 0.02), "#2b2523")
        p.box((0, 1.78, -0.01), (0.2, 0.03, 0.2), hair)
        if hat == "cap":
            tube(p, V(0, 1.76, -0.005), V(0, 1.84, -0.005), 0.112, 0.1, HAT, 8, e=(1.08, 0.96))
            p.box((0, 1.77, 0.125), (0.19, 0.022, 0.1), HAT)
        elif hat == "wide":
            tube(p, V(0, 1.775, 0), V(0, 1.83, 0), 0.11, 0.08, HAT, 8)
            tube(p, V(0, 1.765, 0), V(0, 1.775, 0), 0.2, 0.2, HAT, 10)
        elif hat == "hardhat":
            tube(p, V(0, 1.76, 0), V(0, 1.85, 0), 0.12, 0.1, "#f2f0e6", 8, e=(1.1, 0.98))
            p.box((0, 1.765, 0.12), (0.2, 0.022, 0.09), "#f2f0e6")
        elif hat == "bobble":
            tube(p, V(0, 1.77, 0), V(0, 1.85, 0), 0.108, 0.098, HAT, 8, e=(1.05, 0.98))
            p.box((0, 1.88, 0), (0.06, 0.06, 0.06), HAT)
        if helmet:
            tube(p, V(0, 1.6, 0), V(0, 1.86, 0), 0.138, 0.13, helmet, 10, e=(1.1, 0.98))
            tube(p, V(0, 1.84, 0), V(0, 1.9, 0), 0.13, 0.07, helmet, 10, e=(1.1, 0.98))
            p.box((0, 1.715, 0.128), (0.2, 0.065, 0.05), "#1d2733")
        # arms
        for sd, arm in ((1, arm_l), (-1, arm_r)):
            el, wr = arm
            sh = V(sd * 0.215, 1.42, 0)
            el = V(el[0] * sd, el[1], el[2]); wr = V(wr[0] * sd, wr[1], wr[2])
            limb(p, [sh, el], 0.058, 0.05, shirt, 7)
            limb(p, [el, wr], 0.05, 0.04, shirt, 7)
            hd = wr + (wr - el).normalized() * 0.075
            tube(p, wr, hd, 0.04, 0.034, skin, 6)
            p.box(tuple(hd + (hd - wr).normalized() * 0.01), (0.07, 0.08, 0.05), skin)
        if prop:
            prop(p)
        return p

    DOWN = ((0.255, 1.15, 0.0), (0.26, 0.9, 0.03))
    DOWN2 = ((0.25, 1.15, 0.02), (0.22, 0.92, 0.1))
    WAVE = ((0.33, 1.58, 0.02), (0.36, 1.86, 0.04))
    CHEER = ((0.31, 1.64, 0.02), (0.30, 1.9, 0.04))
    FOLD = ((0.27, 1.14, 0.08), (0.08, 1.2, 0.2))
    CAM_L = ((0.25, 1.2, 0.2), (0.09, 1.55, 0.26))
    CAM_R = ((-0.25, 1.2, 0.2), (-0.09, 1.55, 0.26))

    def camera(p):
        p.box((0, 1.575, 0.3), (0.2, 0.12, 0.1), "#383639")
        p.box((0, 1.575, 0.375), (0.09, 0.09, 0.07), "#687477")

    def pole_flag(col, pole_x=0.4, up=2.15):
        def f(p):
            p.box((pole_x, up * 0.5 + 0.12, 0.12), (0.024, up, 0.024), "#8a6a48")
            tri = [(pole_x, up + 0.08, 0.12), (pole_x + 0.5, up - 0.08, 0.12), (pole_x, up - 0.2, 0.12)]
            p._face(tri, lin(col), (0, 0, 1))
            p._face(list(reversed(tri)), lin(col), (0, 0, -1))
        return f

    B["person_stand"] = lambda: person("person_stand", DOWN, DOWN2, "cap")
    B["person_wave"] = lambda: person("person_wave", WAVE, DOWN, "bobble", stance=0.03)
    B["person_cheer"] = lambda: person("person_cheer", CHEER, CHEER, "wide", stance=0.05)
    B["person_photo"] = lambda: person("person_photo", CAM_L, CAM_R, "cap", prop=camera)
    B["person_flag"] = lambda: person("person_flag", ((0.4, 1.4, 0.08), (0.4, 1.3, 0.12)), DOWN, "cap",
                                     prop=pole_flag("#c8553d"))
    B["person_arms_folded"] = lambda: person("person_arms_folded", FOLD, ((-0.27, 1.14, 0.08), (-0.08, 1.2, 0.2)), "wide")

    def kid():
        return person("person_kid", WAVE, DOWN, "bobble", stance=0.02)
    B["person_kid"] = kid

    # marshals: hi-vis vest and hard hat; start (flag up), finish (chequered), warning (stationary), radio
    def green_flag(p):
        p.box((0.36, 2.0, 0.22), (0.02, 0.62, 0.02), "#8a6a48")
        p._face([(0.36, 2.28, 0.22), (0.9, 2.14, 0.22), (0.9, 1.9, 0.22), (0.36, 1.99, 0.22)], lin("#72935a"), (0, 0, 1))
        p._face([(0.36, 1.99, 0.22), (0.9, 1.9, 0.22), (0.9, 2.14, 0.22), (0.36, 2.28, 0.22)], lin("#72935a"), (0, 0, -1))

    def chequered(p):
        p.box((0.28, 1.72, 0.34), (0.02, 0.5, 0.02), "#8a6a48")
        for i in range(4):
            for j in range(3):
                c = "#1c1c20" if (i + j) % 2 == 0 else "#f2f0e6"
                p.box((0.28 + 0.06 + i * 0.075, 1.9 - j * 0.075, 0.34), (0.075, 0.075, 0.012), c)

    def radio(p):
        p.box((0.2, 1.1, 0.12), (0.07, 0.16, 0.05), "#26262a")

    B["marshal_start"] = lambda: person("marshal_start", ((0.35, 1.7, 0.1), (0.36, 1.95, 0.2)), DOWN, "hardhat", shirt="#f2f0e6",
                                       pants="#3a4650", vest=True, prop=green_flag)
    B["marshal_finish"] = lambda: person("marshal_finish", ((0.3, 1.3, 0.2), (0.28, 1.5, 0.34)), DOWN, "hardhat", shirt="#f2f0e6",
                                        pants="#3a4650", vest=True, prop=chequered)
    B["marshal_stand"] = lambda: person("marshal_stand", DOWN, ((0.2, 1.2, 0.12), (0.12, 1.3, 0.2)), "hardhat", shirt="#f2f0e6",
                                       pants="#3a4650", vest=True, prop=radio)
    B["mechanic"] = lambda: person("mechanic", DOWN2, FOLD if False else DOWN, "cap", shirt=SHIRT, pants=SHIRT)
    B["mechanic_kneel"] = lambda: person("mechanic_kneel", ((0.26, 1.1, 0.12), (0.18, 0.9, 0.3)), ((-0.26, 1.1, 0.12), (-0.18, 0.9, 0.3)),
                                        "cap", shirt=SHIRT, pants=SHIRT, stance=0.0)

    def driver_bust(name, helmet):
        p = Prop(name)
        tube(p, V(0, 0.0, 0), V(0, 0.1, 0), 0.19, 0.19, SHIRT, 8, e=(0.75, 1.0))     # shoulders block
        tube(p, V(0, 0.08, 0), V(0, 0.34, 0), 0.19, 0.2, SHIRT, 8, e=(0.7, 1.05))
        tube(p, V(0, 0.34, 0), V(0, 0.42, 0), 0.06, 0.055, "#2a2a2e", 8)
        tube(p, V(0, 0.4, 0), V(0, 0.66, 0), 0.138, 0.13, helmet, 10, e=(1.1, 0.98))
        tube(p, V(0, 0.64, 0), V(0, 0.71, 0), 0.13, 0.07, helmet, 10, e=(1.1, 0.98))
        p.box((0, 0.515, 0.128), (0.2, 0.07, 0.05), "#1d2733")
        p.box((0, 0.46, 0.13), (0.12, 0.05, 0.04), "#2a2a2e")
        return p
    B["driver_bust"] = lambda: driver_bust("driver_bust", HAT)

    return B
