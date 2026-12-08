"""Build the trackside scenery props in Blender and export them as glb (assets/props/<name>.glb).

    python3 tools/blender/make_props.py [out_dir] [--only=floodlight,control_tower]     (needs `pip install bpy`)
    blender -b -P tools/blender/make_props.py -- [out_dir]

Authoring convention: coordinates are written in Godot terms (x right, y up, -z = the prop's front, metres) and
converted on the way in. Colour is vertex colour (sRGB hex here, stored linear); alpha 0 marks a lit lamp pane, the
same convention as PaperKit. Props use the flat paper shader at runtime, so geometry carries the look.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def lin(hexcol, a=1.0):
    h = hexcol.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return (c[0], c[1], c[2], a)


class Prop:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.layer = self.bm.loops.layers.float_color.new("Col")

    @staticmethod
    def g2b(v):  # godot -> blender
        return Vector((v[0], -v[2], v[1]))

    def _face(self, pts, col, normal=None):
        """normal (godot space) fixes the winding; the box helper corner order is already right."""
        if normal is not None:
            a, b, c = (Vector(q) for q in pts[:3])
            if (b - a).cross(c - b).dot(Vector(normal)) < 0:
                pts = list(reversed(pts))
        vs = [self.bm.verts.new(self.g2b(p)) for p in pts]
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return
        for l in f.loops:
            l[self.layer] = col

    def quad(self, a, b, c, d, col):
        self._face([a, b, c, d], col)

    def box(self, centre, size, col, xf=None, glow=False, top=None):
        """Axis-aligned box (godot coords); xf = optional Matrix applied in godot space (rotation about centre origin)."""
        cs = lin(col, 0.0 if glow else 1.0)
        ct = cs if top is None else lin(top)
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        cx, cy, cz = centre

        def P(x, y, z):
            v = Vector((x * hx, y * hy, z * hz))
            if xf is not None:
                v = xf @ v
            return (cx + v.x, cy + v.y, cz + v.z)
        faces = [
            ([(-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)], ct),
            ([(-1, -1, -1), (-1, -1, 1), (1, -1, 1), (1, -1, -1)], cs),
            ([(1, -1, -1), (1, -1, 1), (1, 1, 1), (1, 1, -1)], cs),
            ([(-1, -1, -1), (-1, 1, -1), (-1, 1, 1), (-1, -1, 1)], cs),
            ([(-1, -1, 1), (-1, 1, 1), (1, 1, 1), (1, -1, 1)], cs),
            ([(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1)], cs),
        ]
        for pts, c in faces:
            self._face([P(*p) for p in pts], c)

    def beam(self, a, z, w, col):
        a, z = Vector(a), Vector(z)
        d = z - a
        L = d.length
        if L < 1e-6:
            return
        d.normalize()
        up = Vector((0, 0, 1)) if abs(d.y) > 0.98 else Vector((0, 1, 0))
        # basis with local -z along d (godot looking_at): z axis = -d
        zax = -d
        xax = up.cross(zax).normalized()
        yax = zax.cross(xax).normalized()
        m = Matrix(((xax.x, yax.x, zax.x), (xax.y, yax.y, zax.y), (xax.z, yax.z, zax.z)))
        self.box(tuple((a + z) * 0.5), (w, w, L), col, xf=m)

    def prism_y(self, centre, r_bot, r_top, h, n, col, top=None):
        """Upright n-sided frustum (tyre walls, drums)."""
        cx, cy, cz = centre
        cs = lin(col)
        for j in range(n):
            a0, a1 = j * math.tau / n, (j + 1) * math.tau / n
            p = lambda r, a, y: (cx + math.cos(a) * r, cy + y, cz + math.sin(a) * r)
            self._face([p(r_bot, a0, 0), p(r_bot, a1, 0), p(r_top, a1, h), p(r_top, a0, h)], cs)
            self._face([p(r_top, a0, h), p(r_top, a1, h), (cx, cy + h, cz)], lin(top or col))

    def export(self, out_dir):
        me = bpy.data.meshes.new(self.name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        me.color_attributes.active_color = me.color_attributes[0]
        me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        mat = bpy.data.materials.new("Paper")
        mat.use_nodes = True
        mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
        me.materials.append(mat)
        for p in me.polygons:
            p.use_smooth = False
        path = os.path.join(out_dir, self.name + ".glb")
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", export_vertex_color="ACTIVE", export_tangents=False,
            export_normals=True, export_texcoords=False, export_cameras=False, export_lights=False,
            export_yup=True, export_image_format="NONE", export_materials="EXPORT", use_selection=True)
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        print("%-22s %5d tris  %7d bytes" % (self.name, tris, os.path.getsize(path)))
        bpy.data.objects.remove(ob)


STEEL = "#787e80"


def floodlight():
    p = Prop("floodlight")
    for lx in (-0.5, 0.5):
        for lz in (-0.5, 0.5):
            p.box((lx, 8.0, lz), (0.12, 16.0, 0.12), "#8a8f96")
    for h in range(4):
        p.box((0, 3.0 + h * 4.0, 0), (1.3, 0.08, 1.3), "#8a8f96")
    for bay in range(4):
        y = bay * 4.0
        for s in (-0.5, 0.5):
            p.beam((s, y, -0.5), (s, y + 4.0, 0.5), 0.065, STEEL)
            p.beam((s, y, 0.5), (s, y + 4.0, -0.5), 0.045, STEEL)
        for z in (-0.5, 0.5):  # side bracing in the other plane
            p.beam((-0.5, y, z), (0.5, y + 4.0, z), 0.045, STEEL)
    for rail in (-0.22, 0.22):
        p.box((rail, 7.8, 0.63), (0.055, 15.6, 0.055), STEEL)
    for rung in range(33):
        p.box((0, 0.35 + rung * 0.46, 0.63), (0.46, 0.05, 0.055), STEEL)
    # walkway and guard rail
    p.box((0, 15.12, 0), (2.72, 0.15, 1.84), STEEL)
    for s in (-1, 1):
        p.box((s * 1.29, 15.6, 0), (0.065, 0.94, 0.065), STEEL)
        p.box((s * 1.29, 16.06, 0), (0.065, 0.065, 1.8), STEEL)
    # footing
    p.box((0, 0.2, 0), (1.5, 0.4, 1.5), "#9a968c")
    # lamp bank: housing, three rows of lenses with visors, small lit lenses
    p.box((0, 16.5, 0), (3.4, 1.5, 0.5), "#3d4046")
    p.box((0, 17.32, -0.05), (3.5, 0.12, 0.7), "#2e3136")
    for row in range(3):
        for h in range(7):
            x = -1.5 + h * 0.5
            y = 16.0 + row * 0.5
            p.box((x, y, -0.29), (0.38, 0.36, 0.08), "#fff2c4", glow=True)
            p.box((x, y + 0.2, -0.33), (0.42, 0.04, 0.16), "#2a2c30")   # visor
    for x in (-1.5, 1.5):
        p.box((x, 15.8, 0.0), (0.12, 1.0, 0.12), "#5a5e64")  # yoke
    p.box((0, 17.6, 0.0), (0.05, 0.5, 0.05), "#8a8f96")  # lightning rod
    return p


def tyre_stack(name, paint):
    p = Prop(name)
    rubber = "#353331"
    n = 12
    for layer in range(3):
        base = 0.01 + layer * 0.325
        for j in range(n):
            a, b = j * math.tau / n, (j + 1) * math.tau / n
            u = (math.cos(a), math.sin(a))
            v = (math.cos(b), math.sin(b))
            out = ((u[0] + v[0]) / 2, 0, (u[1] + v[1]) / 2)
            outl = math.hypot(out[0], out[2])
            out = (out[0] / outl, 0, out[2] / outl)
            inn = (-out[0], 0, -out[2])
            pt = lambda r, uv, y: (uv[0] * r, base + y, uv[1] * r)
            col_mid = paint if layer == 1 else rubber
            p._face([pt(.41, u, 0), pt(.41, v, 0), pt(.46, v, .035), pt(.46, u, .035)], lin(rubber), out)
            p._face([pt(.46, u, .035), pt(.46, v, .035), pt(.46, v, .27), pt(.46, u, .27)], lin(col_mid), out)
            p._face([pt(.46, u, .27), pt(.46, v, .27), pt(.40, v, .31), pt(.40, u, .31)], lin("#454340"), (out[0], 1, out[2]))
            p._face([pt(.22, v, .31), pt(.22, u, .31), pt(.22, u, 0.0), pt(.22, v, 0.0)], lin("#1c1b1a"), inn)
            p._face([pt(.40, u, .31), pt(.40, v, .31), pt(.22, v, .31), pt(.22, u, .31)], lin(rubber), (0, 1, 0))
    belt = "#b87942"
    for e in (-1, 1):
        p.box((0, .49, e * .461), (.064, .96, .012), belt)
        p.box((0, .49, e * .47), (.081, .071, .018), "#969286")
    p.box((0, .977, 0), (.064, .012, .93), belt)
    return p


def control_tower():
    p = Prop("control_tower")
    wall = "#d4d0c6"
    trim = "#924f3d"
    steel = "#747675"
    p.box((0, 4.0, 0), (7.0, 8.0, 6.0), wall)
    for fl in range(3):
        y = 1.8 + fl * 2.5
        p.box((0, y, -3.02), (6.2, 1.3, 0.06), "#4f7487")
        for k in range(5):
            p.box((-3.08 + 1.54 * k, y, -3.08), (.076, 1.38, .09), trim)       # mullions
        p.box((0, y - 0.69, -3.1), (6.5, .095, .22), steel)                    # sill
        p.box((0, y + 0.75, -3.1), (6.6, .07, .20), steel)                     # head
        # side windows
        for sx in (-3.52, 3.52):
            p.box((sx, y, 0), (0.06, 1.1, 3.6), "#4f7487")
    for k in range(12):
        p.box((-3.27 + k * .59, 3.9, 3.04), (.055, 7.8, .09), "#bcb7aa")         # rear cladding battens
    p.box((0, 0.25, 0), (7.4, 0.5, 6.4), "#a8a396")                              # plinth
    # stair run and landing
    p.box((3.54, 3.34, 1.91), (.09, 1.92, 1.02), trim)
    for k in range(13):
        p.box((4.02, .10 + k * .19, -2.85 + k * .37), (1.04, .13, .40), steel)
    p.box((4.03, 2.38, 2.11), (1.12, .16, 1.28), steel)
    for k in (0, 4, 8, 12):
        p.box((4.52, .61 + k * .19, -2.85 + k * .37), (.06, 1.05, .06), trim)
    p.beam((4.52, 1.14, -2.85), (4.52, 3.42, 1.59), .065, trim)
    p.box((4.52, 3.42, 2.09), (.065, .065, 1.06), trim)
    # balcony on the track-side face (new)
    p.box((0, 5.75, -3.55), (7.4, 0.14, 1.1), steel)
    for k in range(13):
        p.box((-3.6 + k * 0.6, 6.2, -4.05), (.05, .9, .05), trim)
    p.box((0, 6.65, -4.05), (7.3, .06, .06), trim)
    # roof: slab, parapet, plant box, mast, wind sock, dish
    p.box((0, 8.3, 0), (7.8, 0.5, 6.8), "#8a4a3a")
    p.box((0, 8.65, 0), (7.9, 0.2, 6.9), "#6e3a2e")
    p.box((-2.2, 9.1, 1.2), (1.6, 1.0, 1.4), "#8d9094")          # plant room
    p.box((2.8, 10.4, 2.0), (0.12, 4.0, 0.12), "#6a6e74")
    p.box((2.8, 12.2, 1.0), (0.05, 0.5, 2.0), "#e8903a")
    p.box((0.2, 9.4, 1.9), (0.9, 0.08, 0.9), "#c8ccd0", xf=Matrix.Rotation(0.5, 3, "X"))  # dish
    p.box((-3.3, 9.0, 0), (0.1, 0.5, 6.7), "#6e3a2e")
    return p


def grandstand():
    p = Prop("grandstand")
    W = 14.0
    tiers = 6
    conc = "#b6b9bd"
    cols = ["#c8553d", "#3f6fa8", "#e8b04a", "#2f8a8a"]
    skin = ["#e0b08c", "#c98f6a", "#8a5a3c", "#f0cdaa"]
    shirt = ["#d94a3a", "#2f6fb0", "#f0c43c", "#3a9a5a", "#e8e8e8", "#7a3a8a"]
    # raked concrete terrace with riser faces
    for t in range(tiers):
        y = 0.45 + t * 0.55
        z = t * 0.95
        p.box((0, y - 0.2, z + 0.1), (W, y + 0.4, 0.95), conc)
        p.box((0, y + 0.22, z), (W, 0.06, 0.95), "#a2a5a9")
        for s in range(14):
            sx = -6.5 + s
            if (t + s) % 7 == 3:
                continue
            c = cols[(t + s) % 4]
            p.box((sx, y + 0.46, z + 0.18), (0.62, 0.08, 0.5), c)         # seat
            p.box((sx, y + 0.78, z + 0.42), (0.62, 0.55, 0.07), c)        # back
            if (t * 5 + s * 3) % 4 != 0:  # spectator
                k = (t * 7 + s * 3)
                p.box((sx, y + 0.96, z + 0.2), (0.34, 0.5, 0.26), shirt[k % 6])
                p.box((sx, y + 1.36, z + 0.2), (0.22, 0.24, 0.22), skin[k % 4])
    # stepped aisles: a pale strip on every tier plus a handrail along the slope
    for aisle in (-3.5, 3.5):
        for t in range(tiers):
            p.box((aisle, 0.45 + t * 0.55 + 0.25, t * 0.95 + 0.1), (0.9, 0.06, 0.95), "#d6d4cc")
        p.beam((aisle + 0.5, 1.0, -0.3), (aisle + 0.5, 4.3, 5.4), 0.06, "#6a6e74")
    # side wall + front fascia with sponsor boards
    for sx in (-W / 2 - 0.1, W / 2 + 0.1):
        p.box((sx, 1.6, 2.6), (0.2, 3.2, 5.8), "#9a9da1")
    p.box((0, 0.5, -0.6), (W, 1.0, 0.2), "#3f5f8a")
    for k in range(7):
        p.box((-6.0 + k * 2.0, 0.55, -0.72), (1.7, 0.6, 0.04), ["#e8b04a", "#e9e6dc", "#c8553d"][k % 3])
    p.box((0, 1.15, -0.7), (W, 0.1, 0.35), "#d8d8d4")
    # roof on posts with trusses
    top = 5.2
    for sx in (-W / 2, -W / 4, 0, W / 4, W / 2):
        p.box((sx, top / 2 + 1.4, 6.0), (0.22, top + 2.8, 0.22), "#6a6e74")
        p.beam((sx, top + 2.5, 6.2), (sx, top + 3.4, -0.4), 0.1, "#6a6e74")
    p.box((0, top + 3.3, 2.9), (W + 1.0, 0.1, 7.6), "#c8c4b8", xf=Matrix.Rotation(0.12, 3, "X"))
    p.box((0, top + 3.0, 2.9), (W + 0.6, 0.08, 7.2), "#8a4a3a", xf=Matrix.Rotation(0.12, 3, "X"))
    p.box((0, top + 3.55, -0.7), (W + 1.0, 0.45, 0.12), "#c8553d")
    # bunting flags along the roof front
    for k in range(15):
        p.box((-7.0 + k * 1.0, top + 3.1, -0.75), (0.3, 0.3, 0.02), ["#e8b04a", "#3f6fa8", "#c8553d"][k % 3])
    return p


BUILDERS = {
    "floodlight": floodlight,
    "control_tower": control_tower,
    "grandstand": grandstand,
    "tyre_stack_red": lambda: tyre_stack("tyre_stack_red", "#c93a30"),
    "tyre_stack_white": lambda: tyre_stack("tyre_stack_white", "#eee8dc"),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = os.path.join(ROOT, "assets", "props")
    only = None
    for a in argv:
        if a.startswith("--only="):
            only = a[7:].split(",")
        elif not a.startswith("--"):
            out = a
    os.makedirs(out, exist_ok=True)
    for name, fn in BUILDERS.items():
        if only and name not in only:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        fn().export(out)


main()
