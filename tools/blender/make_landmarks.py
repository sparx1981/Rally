"""Circuit landmarks for make_props.py: the Turbine Hall power station (assets/props/turbine_hall.glb).

Modelled on a London power-station silhouette (reference photos only for proportions, nothing copied): a long brick hall
with tall arched slot windows between buttress piers, cream stone bands and a heavy cornice, a glazed lantern along the
ridge, stepped end towers and a fluted cream chimney rising from each end tower (the two-chimney version).

Origin: ground level at the centre of the hall, hall length along x, depth along z. Authored at W x D x H below; the game
scales it to the circuit's hall rectangle. Colour is vertex colour; the game draws it with the SubCraft sooty-brick tile
projected in world space, so the brick colours here are the base tone the tile modulates. Alpha 0 = a pane that glows at night.
"""
import math, random

W, D, H = 150.0, 22.0, 13.0
CHIMNEY_BASE = H + 8.0   # top of the chimney's stone plinth
CHIMNEY_TOP = CHIMNEY_BASE + 30.0 + 2.6   # top of the crown; the game puts the warning lamp just above


def register(Prop, lin):
    B = {}
    # Brick is painted a neutral mid tone (linear 0.51, 0.30, 0.19): the SubCraft old-red-brick tile (bake_worn.py HALL_BRICK_BASE) turns it
    # into red and orange bricks with cream mortar, so these only set the light/dark variation between wall parts.
    BRICK, BRICK_D, BRICK_L = "#bd947a", "#a07e68", "#cfa88e"
    STONE, STONE_D = "#f2ead6", "#d6cdb6"
    GLASS, GLASS_D, WARM = "#4d6f80", "#2e4552", "#ffd488"
    ROOF, STEEL = "#7f8b8d", "#3b3f40"
    rnd = random.Random(7)

    def mix(a, b, t):
        A = [int(a.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
        C = [int(b.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
        return "#%02x%02x%02x" % tuple(int(A[i] + (C[i] - A[i]) * t) for i in range(3))

    def arch_pts(cx, y0, w, h, seg=7):
        """Outline of an arched opening (xy, counter-clockwise): square sill, straight jambs, semicircular head."""
        r = w / 2
        pts = [(cx - r, y0), (cx + r, y0), (cx + r, y0 + h - r)]
        for k in range(1, seg):
            a = math.pi * k / seg
            pts.append((cx + r * math.cos(a), y0 + h - r + r * math.sin(a)))
        pts += [(cx - r, y0 + h - r)]
        return pts

    def face(p, pts, z, s, col, glow=False):
        """A flat polygon on the plane z, facing outwards (s = +1 / -1)."""
        a = 0.0 if glow else 1.0
        pp = [(x, y, z) for x, y in pts]
        p._face(pp if s > 0 else list(reversed(pp)), lin(col, a), (0, 0, s))

    def slab(p, pts, z0, z1, s, col, side):
        """Extrude an outline outwards from the wall plane z0 to z1 (z1 further out in direction s)."""
        face(p, pts, z1, s, col)
        n = len(pts)
        for i in range(n):
            (ax, ay), (bx, by) = pts[i], pts[(i + 1) % n]
            nx, ny = by - ay, -(bx - ax)
            ln = math.hypot(nx, ny) or 1
            p._face([(ax, ay, z0), (bx, by, z0), (bx, by, z1), (ax, ay, z1)], lin(side), (nx / ln, ny / ln, 0))

    def arched_window(p, cx, y0, w, h, zf, s, lit):
        """Stone surround, dark reveal, glass, mullions and a transom: on the wall plane zf facing s."""
        frame = arch_pts(cx, y0 - 0.25, w + 1.0, h + 0.55)
        slab(p, frame, zf, zf + s * 0.16, s, STONE, STONE_D)
        reveal = arch_pts(cx, y0, w + 0.18, h + 0.04)
        slab(p, reveal, zf + s * 0.16, zf + s * 0.2, s, GLASS_D, GLASS_D)
        glass = arch_pts(cx, y0 + 0.08, w - 0.12, h - 0.1)
        face(p, glass, zf + s * 0.24, s, mix(GLASS, WARM, 0.78) if lit else GLASS, glow=lit)
        # mullions and the transom that carries the arched head
        col = STONE_D
        p.box((cx, y0 + (h - w / 2) / 2 + 0.05, zf + s * 0.3), (0.16, h - w / 2, 0.14), col)
        p.box((cx - w * 0.25, y0 + (h - w / 2) / 2 + 0.05, zf + s * 0.3), (0.1, h - w / 2, 0.12), col)
        p.box((cx + w * 0.25, y0 + (h - w / 2) / 2 + 0.05, zf + s * 0.3), (0.1, h - w / 2, 0.12), col)
        p.box((cx, y0 + h - w / 2, zf + s * 0.3), (w, 0.14, 0.14), col)
        p.box((cx, y0 + (h - w / 2) * 0.45, zf + s * 0.3), (w, 0.1, 0.12), col)

    def square_window(p, cx, cy, w, h, zf, s, lit):
        p.box((cx, cy, zf + s * 0.07), (w + 0.5, h + 0.5, 0.14), STONE)
        p.box((cx, cy, zf + s * 0.14), (w, h, 0.06), mix(GLASS, WARM, 0.78) if lit else GLASS, glow=lit)
        p.box((cx, cy, zf + s * 0.2), (0.08, h, 0.06), STONE_D)
        p.box((cx, cy, zf + s * 0.2), (w, 0.08, 0.06), STONE_D)

    def fluted_shaft(p, cx, cz, y0, rise, w0, w1, n_seg):
        """A square tapering chimney of cream stone with vertical fluting on every face and dark bands."""
        seg = rise / n_seg
        for k in range(n_seg):
            t0, t1 = k / n_seg, (k + 1) / n_seg
            wm = (w0 + (w1 - w0) * (t0 + t1) / 2)
            yc = y0 + seg * (k + 0.5)
            p.box((cx, yc, cz), (wm, seg + 0.02, wm), STONE)
            # four faces, five flutes each: raised ribs with the core showing darker between
            for sx, sz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                for f in range(-2, 3):
                    off = f * wm * 0.17
                    ox = cx + sx * (wm / 2 + 0.06) + (off if sz else 0.0)
                    oz = cz + sz * (wm / 2 + 0.06) + (off if sx else 0.0)
                    size = (0.18, seg, wm * 0.09) if sx else (wm * 0.09, seg, 0.18)
                    p.box((ox, yc, oz), size, STONE_D if f % 2 else STONE)
            if k % 3 == 2 and k < n_seg - 1:
                p.box((cx, y0 + seg * (k + 1), cz), (wm + 0.7, 0.55, wm + 0.7), STEEL)
        wt = w1
        top = y0 + rise
        # stepped crown, like a capital
        p.box((cx, top + 0.3, cz), (wt + 1.2, 0.6, wt + 1.2), STONE)
        p.box((cx, top + 0.9, cz), (wt + 2.0, 0.6, wt + 2.0), STONE_D)
        p.box((cx, top + 1.5, cz), (wt + 1.0, 0.6, wt + 1.0), STEEL)
        p.box((cx, top + 2.1, cz), (wt - 0.8, 0.5, wt - 0.8), "#26231f")

    def tower(p, x_end, sgn):
        """A stepped brick end tower, full depth, that the chimney stands on."""
        tw = 13.0
        cx = x_end - sgn * tw / 2
        p.box((cx, (H + 2.5) / 2, 0), (tw, H + 2.5, D + 0.4), BRICK_D)
        p.box((cx, H + 2.5 + 1.2, 0), (tw - 1.6, 2.4, D - 1.2), BRICK)
        p.box((cx, H + 2.5 + 2.4 + 0.4, 0), (tw - 2.4, 0.8, D - 2.0), STONE)
        p.box((cx, H + 3.2 + 1.0, 0), (tw - 3.2, 1.6, D - 3.0), BRICK_D)
        # stone corner quoins
        for qz in (-1, 1):
            for qx in (-1, 1):
                p.box((cx + qx * (tw / 2 - 0.35), (H + 2.5) / 2, qz * (D / 2 + 0.05)), (0.7, H + 2.5, 0.5), STONE)
        # chimney plinth
        p.box((cx, CHIMNEY_BASE - 1.8, 0), (9.4, 3.6, 9.4), STONE_D)
        p.box((cx, CHIMNEY_BASE - 0.35, 0), (10.2, 0.7, 10.2), STONE)
        fluted_shaft(p, cx, 0.0, CHIMNEY_BASE, 30.0, 7.4, 4.9, 10)
        # tall slot windows up the tower faces so it does not read as a blank block
        for sz in (-1, 1):
            for k, wx in enumerate((-3.2, 0.0, 3.2)):
                arched_window(p, cx + wx, 3.0, 1.9, 6.6, sz * (D / 2 + 0.2), sz, (k + (sgn > 0)) % 2 == 0)

    def turbine_hall():
        p = Prop("turbine_hall")
        z_f = D / 2
        # ---- plinth, main body, bands
        p.box((0, 0.9, 0), (W + 1.0, 1.8, D + 1.0), mix(BRICK_D, "#000000", 0.2))
        p.box((0, H / 2 - 1.5, 0), (W, H + 3.0, D), BRICK)
        # gentle tone changes along the wall so long runs do not look printed
        for k in range(26):
            x = rnd.uniform(-W / 2 + 4, W / 2 - 4)
            for sz in (-1, 1):
                p.box((x, rnd.uniform(2.5, H - 1.5), sz * (z_f + 0.02)), (rnd.uniform(2.5, 6.0), rnd.uniform(1.5, 3.5), 0.05),
                      rnd.choice((BRICK_L, BRICK_D)))
        # stone string courses
        for y, hh, ov in ((1.8, 0.5, 0.35), (H * 0.50, 0.45, 0.3)):
            p.box((0, y, 0), (W + 0.7, hh, D + 0.7 + ov), STONE)
        # cornice: stone, then a dark soffit shadow, then a parapet
        p.box((0, H + 0.2, 0), (W + 1.8, 0.9, D + 1.8), STONE)
        p.box((0, H - 0.4, 0), (W + 1.2, 0.4, D + 1.2), STONE_D)
        p.box((0, H + 1.0, 0), (W + 0.9, 0.7, D + 0.9), STONE)
        # ---- bays: buttress piers, tall arched windows below, square lights above
        bays = int(round(W / 7.5))
        bw = W / bays
        clear = W / 2 - 13.6   # the end towers own the wall beyond this
        for k in range(bays + 1):
            x = -W / 2 + k * bw
            if abs(x) > clear:
                continue
            for sz in (-1, 1):
                p.box((x, H / 2 + 0.4, sz * (z_f + 0.28)), (0.9, H - 0.4, 0.56), BRICK_L)
                p.box((x, H * 0.62, sz * (z_f + 0.5)), (1.2, 0.35, 0.3), STONE)
        for k in range(bays):
            x = -W / 2 + (k + 0.5) * bw
            if abs(x) > clear - 0.6:
                continue
            lit = (k * 7 + 3) % 5 < 2
            for sz in (-1, 1):
                lit_s = lit if sz > 0 else (not lit) or (k % 4 == 0)
                arched_window(p, x, 2.3, 3.0, 6.3, sz * z_f, sz, lit_s)
                square_window(p, x, H - 2.35, 1.9, 1.7, sz * z_f, sz, (k + (sz > 0)) % 3 == 0)
        # ---- roof: low pitch each side of a glazed lantern, with ribs every bay
        rise = 2.2
        hw = D / 2 + 0.6
        a = math.atan2(rise, hw)
        slope_len = math.hypot(hw, rise)
        for sx in (-1, 1):
            p.rot((0, H + 1.35 + rise / 2, sx * hw * 0.5 - 0.0), (W + 0.6, 0.18, slope_len), ROOF, "X", sx * a)
        p.box((0, H + 1.4 + rise + 1.1, 0), (W - 6.0, 2.2, 6.4), STEEL)
        p.box((0, H + 1.4 + rise + 1.15, 3.25), (W - 6.2, 1.5, 0.12), mix(GLASS, WARM, 0.5), glow=True)
        p.box((0, H + 1.4 + rise + 1.15, -3.25), (W - 6.2, 1.5, 0.12), mix(GLASS, WARM, 0.5), glow=True)
        p.box((0, H + 1.4 + rise + 2.3, 0), (W - 5.0, 0.3, 7.0), ROOF)
        for k in range(bays + 1):
            x = -W / 2 + 3.0 + k * (W - 6.0) / bays
            for sz in (-1, 1):
                p.box((x, H + 1.4 + rise + 1.15, sz * 3.28), (0.22, 1.55, 0.2), STEEL)
        # ---- the two end towers with a chimney each
        tower(p, W / 2, 1)
        tower(p, -W / 2, -1)
        # end-wall great windows (facing +-x) between the tower pair
        for sx in (-1, 1):
            for wz in (-5.2, 0.0, 5.2):
                x0 = sx * (W / 2 + 0.2)
                pts = arch_pts(wz, 2.0, 3.6, 8.0)
                frame = arch_pts(wz, 1.75, 4.6, 8.55)
                def face_x(pts_, off, col, glow=False):
                    a_ = 0.0 if glow else 1.0
                    pp = [(x0 + sx * off, y, z) for z, y in pts_]
                    p._face(pp if sx < 0 else list(reversed(pp)), lin(col, a_), (sx, 0, 0))
                face_x(frame, 0.12, STONE)
                face_x(arch_pts(wz, 2.0, 3.7, 8.05), 0.2, GLASS_D)
                face_x(arch_pts(wz, 2.06, 3.5, 7.9), 0.24, mix(GLASS, WARM, 0.78) if wz == 0.0 else GLASS, glow=(wz == 0.0))
        # ---- plant on the roof: ventilator stacks and a service tank
        for k in range(8):
            x = -W / 2 + 24 + k * 14.5
            zz = rnd.choice((-1, 1)) * 6.5
            roof_y = H + 1.35 + rise * (1.0 - abs(zz) / hw) + 0.09   # roof surface under the block, so it sits on the slope
            p.box((x, roof_y + 0.8 - 0.1, zz), (1.6, 1.6, 1.6), STEEL)
        return p

    B["turbine_hall"] = turbine_hall
    return B
