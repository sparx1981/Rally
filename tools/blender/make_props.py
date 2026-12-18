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


def Color_mix(a, b, t):
    """Blend two hex colours (t = share of b); returns hex."""
    A = [int(a.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
    B = [int(b.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
    return "#%02x%02x%02x" % tuple(int(A[i] + (B[i] - A[i]) * t) for i in range(3))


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
        # alpha: 0 = lit pane, 0.42 = weathering (rust, moss, grime: the shader tints it per stage), 1 = plain (+ baked AO)
        cs = lin(col, 0.0 if glow else (0.42 if getattr(self, "wear_mode", False) else 1.0))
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
        normals = [(0, 1, 0), (0, -1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)]
        rot = xf.to_3x3() if xf is not None else None
        for (pts, c), n in zip(faces, normals):
            nv = Vector(n)
            if rot is not None:
                nv = rot @ nv
            self._face([P(*p) for p in pts], c, tuple(nv))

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


    def tri(self, a, b, c, col, normal):
        self._face([a, b, c], lin(col), normal)

    def rot(self, centre, size, col, axis, angle):
        self.box(centre, size, col, xf=Matrix.Rotation(angle, 3, axis))

    def frustum(self, centre, r_bot, r_top, h, n, col, top=None, phase=0.0):
        """n-sided upright frustum with proper normals; r_top = 0 makes a cone/pyramid."""
        cx, cy, cz = centre
        c1 = lin(col)
        c2 = lin(top or col)
        for j in range(n):
            a0, a1 = phase + j * math.tau / n, phase + (j + 1) * math.tau / n
            P = lambda r, a, y: (cx + math.cos(a) * r, cy + y, cz + math.sin(a) * r)
            am = (a0 + a1) / 2
            slope = (r_bot - r_top) / h if h else 0
            nrm = (math.cos(am), slope, math.sin(am))
            if r_top > 1e-6:
                self._face([P(r_bot, a0, 0), P(r_bot, a1, 0), P(r_top, a1, h), P(r_top, a0, h)], c1, nrm)
                self._face([P(r_top, a0, h), P(r_top, a1, h), (cx, cy + h, cz)], c2, (0, 1, 0))
            else:
                self._face([P(r_bot, a0, 0), P(r_bot, a1, 0), (cx, cy + h, cz)], c1, nrm)

    def gable(self, w, d, wall_h, rise, wall, roof, ov=0.3, cx=0.0, cz=0.0, y0=0.0, trim=None):
        """Box walls with a gable roof, ridge along z, gable ends at +-z."""
        self.wall = wall
        self.box((cx, y0 + wall_h / 2, cz), (w, wall_h, d), wall)
        self.wear_mode = True
        self.box((cx, y0 + 0.17, cz), (w + 0.03, 0.34, d + 0.03), Color_mix(wall, "#2a2218", 0.3))   # splashed grime at the foot of the wall
        self.wear_mode = False
        self.roof(w, d, wall_h, rise, wall, roof, ov, cx, cz, y0)

    def roof(self, w, d, wall_h, rise, wall, roof, ov=0.3, cx=0.0, cz=0.0, y0=0.0):
        hw = w / 2 + ov
        tan = rise / (w / 2)
        eave = y0 + wall_h + rise - tan * hw
        ridge = y0 + wall_h + rise
        L = math.hypot(hw, ridge - eave)
        a = math.atan2(ridge - eave, hw)
        import zlib
        mossy = zlib.crc32(self.name.encode()) % 3 != 0
        rr = __import__("random").Random(zlib.crc32(self.name.encode()))
        for sx in (1, -1):
            self.rot((cx + sx * hw / 2, (ridge + eave) / 2 + 0.05, cz), (L, 0.1, d + 2 * ov), roof, "Z", -a * sx)
            if mossy:   # moss and lichen patches creeping up the slope from the eaves
                R = Matrix.Rotation(-a * sx, 3, "Z")
                for _ in range(4):
                    u = rr.uniform(-L * 0.45, L * 0.1)
                    zz = rr.uniform(-d * 0.45, d * 0.45)
                    sz_ = (rr.uniform(0.5, 1.4), 0.02, rr.uniform(0.4, 1.0))
                    cpos = Vector((cx + sx * hw / 2, (ridge + eave) / 2 + 0.05, cz)) + R @ Vector((u, 0.06, zz))
                    self.wear_mode = True
                    self.box(tuple(cpos), sz_, Color_mix(roof, "#5d7d3a", 0.26), xf=R)
                    self.wear_mode = False
        for sz in (1, -1):
            z = cz + sz * d / 2
            self.tri((cx - w / 2, y0 + wall_h, z), (cx + w / 2, y0 + wall_h, z), (cx, ridge, z), wall, (0, 0, sz))
            if sz == 1:
                pass

    def win(self, x, y, face_z, w, h, col="#cfe3ea", frame="#f2ece0", side=-1, axis="z", shutters=None):
        """Recessed-looking window on a +-z face (axis z) or a +-x face (axis x).

        The wall is a solid box, so the reveal is faked: a deep projecting frame, a dark shadow strip under
        the lintel, glass sitting flush with the wall, glazing bars, a sill and (optionally) shutters.
        """
        def at(u, v, d, su, sv, sd, glow=False):
            """Box centred at lateral u, height v, outward depth d from the wall plane."""
            if axis == "z":
                self.box((x + u, y + v, face_z + side * d), (su, sv, sd), CUR[0], glow=glow)
            else:
                self.box((face_z + side * d, y + v, x + u), (sd, sv, su), CUR[0], glow=glow)
        CUR = [frame]
        import zlib
        self._wn = getattr(self, "_wn", 0) + 1
        lit = zlib.crc32(("%s%d" % (self.name, self._wn)).encode()) % 100 < 42   # a few panes glow at night (vertex alpha 0)
        dark = Color_mix(col, "#1d2a35", 0.55)
        t = 0.09
        # glass flush with the wall plus a dark reveal band just under the lintel
        CUR[0] = Color_mix(col, "#ffd27a", 0.75) if lit else col
        at(0, 0, 0.012, w, h, 0.03, glow=lit)
        CUR[0] = Color_mix(CUR[0], "#1d2a35", 0.35) if lit else dark
        at(0, h * 0.5 - h * 0.11, 0.03, w, h * 0.22, 0.02, glow=lit)
        # glazing bars
        CUR[0] = frame
        at(0, 0, 0.045, 0.045, h, 0.03)
        at(0, h * 0.08, 0.045, w, 0.04, 0.03)
        # projecting frame (the reveal)
        at(-(w / 2 + t / 2), 0, 0.07, t, h + 2 * t, 0.14)
        at((w / 2 + t / 2), 0, 0.07, t, h + 2 * t, 0.14)
        at(0, h / 2 + t / 2, 0.07, w + 2 * t, t, 0.14)
        at(0, -(h / 2 + t / 2), 0.09, w + 2 * t, t, 0.18)
        # lintel and sill
        at(0, h / 2 + t + 0.035, 0.09, w + 0.34, 0.07, 0.19)
        at(0, -(h / 2 + t + 0.03), 0.13, w + 0.3, 0.06, 0.27)
        wall = getattr(self, "wall", None)
        if wall:   # rain streaks running down from the sill
            CUR[0] = Color_mix(wall, "#2a2018", 0.2)
            base = -(h / 2 + t + 0.07)
            for k, (ox, ln) in enumerate(((-0.3, 0.9), (0.0, 0.55), (0.28, 1.1))):
                self.wear_mode = True
                at(ox * w, base - ln / 2, 0.008, 0.06 + 0.02 * (k % 2), ln, 0.008)
                self.wear_mode = False
        if shutters:
            CUR[0] = shutters
            for sx in (-1, 1):
                at(sx * (w / 2 + t + w * 0.22), 0, 0.05, w * 0.42, h + 2 * t, 0.05)
                CUR[0] = Color_mix(shutters, "#000000", 0.25)
                for k in range(3):
                    at(sx * (w / 2 + t + w * 0.22), -h * 0.3 + k * h * 0.3, 0.085, w * 0.36, 0.03, 0.02)
                CUR[0] = shutters

    def door(self, x, face_z, h, w, col, side=-1, y0=0.0):
        trim = "#e8e2d4"
        o = lambda d: face_z + side * d
        t = 0.12
        self.box((x, y0 + h / 2, o(0.02)), (w, h, 0.04), Color_mix(col, "#000000", 0.35))   # dark recess behind the leaf
        self.box((x - w / 2 - t / 2, y0 + h / 2, o(0.08)), (t, h + t, 0.16), trim)
        self.box((x + w / 2 + t / 2, y0 + h / 2, o(0.08)), (t, h + t, 0.16), trim)
        self.box((x, y0 + h + t / 2, o(0.1)), (w + 2 * t + 0.2, t, 0.2), trim)
        self.box((x, y0 + h / 2, o(0.05)), (w * 0.9, h * 0.97, 0.05), col)
        for k in range(2):   # raised panels
            self.box((x, y0 + h * (0.28 + 0.42 * k), o(0.09)), (w * 0.6, h * 0.3, 0.025), Color_mix(col, "#000000", 0.2))
        self.box((x + w * 0.32, y0 + h * 0.48, o(0.1)), (0.07, 0.07, 0.05), "#c9a24a")
        self.box((x, y0 - 0.06, o(0.22)), (w + 0.5, 0.12, 0.45), "#b9b2a4")   # step

    def prism_y(self, centre, r_bot, r_top, h, n, col, top=None):
        """Upright n-sided frustum (tyre walls, drums)."""
        cx, cy, cz = centre
        cs = lin(col)
        for j in range(n):
            a0, a1 = j * math.tau / n, (j + 1) * math.tau / n
            p = lambda r, a, y: (cx + math.cos(a) * r, cy + y, cz + math.sin(a) * r)
            self._face([p(r_bot, a0, 0), p(r_bot, a1, 0), p(r_top, a1, h), p(r_top, a0, h)], cs)
            self._face([p(r_top, a0, h), p(r_top, a1, h), (cx, cy + h, cz)], lin(top or col))

    NO_AO = ("cockpit_", "sleeve_", "gear_lever", "driver_bust")

    def bake_ao(self, rays=24):
        """Ambient occlusion into the vertex alpha: alpha = 1 - 0.45 * occlusion (alpha 0 = lit pane stays 0).

        Rays that hit other geometry, or the ground plane (z = 0), darken the corner: creases, eaves and wall bases.
        The paper shader reads it back as (1 - alpha) / 0.45 and darkens the albedo, so the baked colours stay clean for
        every marker-colour and key test the shader makes.
        """
        from mathutils.bvhtree import BVHTree
        if self.name.startswith(self.NO_AO) or len(self.bm.faces) == 0:
            return
        self.bm.normal_update()
        bvh = BVHTree.FromBMesh(self.bm)
        height = max(v.co.z for v in self.bm.verts) - min(v.co.z for v in self.bm.verts)
        maxd = 0.8 if height < 2.5 else (1.4 if height < 8 else 2.2)
        golden = math.pi * (3.0 - math.sqrt(5.0))
        dirs = []
        for i in range(rays):   # cosine-weighted hemisphere (z up), Fibonacci spiral
            u = (i + 0.5) / rays
            r = math.sqrt(u)
            dirs.append(Vector((r * math.cos(i * golden), r * math.sin(i * golden), math.sqrt(1.0 - u))))
        for f in self.bm.faces:
            n = f.normal.copy()
            if n.length < 1e-6:
                continue
            ref = Vector((1, 0, 0)) if abs(n.x) < 0.9 else Vector((0, 1, 0))
            t = n.cross(ref).normalized()
            b = n.cross(t)
            world = [(t * d.x + b * d.y + n * d.z) for d in dirs]
            for l in f.loops:
                col = l[self.layer]
                if col[3] < 0.5:
                    continue
                o = l.vert.co + n * 0.03
                occ = 0.0
                for d in world:
                    hit = bvh.ray_cast(o, d, maxd)
                    k = 0.0
                    if hit[0] is not None:
                        k = 1.0 - hit[3] / maxd
                    if d.z < -1e-4 and o.z > 0.0:
                        gd = o.z / -d.z
                        if gd < maxd:
                            k = max(k, 1.0 - gd / maxd)
                    occ += k
                occ = min(1.0, occ / rays * 1.6)
                l[self.layer] = (col[0], col[1], col[2], 1.0 - 0.45 * occ)

    def export(self, out_dir):
        self.bake_ao()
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
        textured = self.name == "grandstand" or self.name.startswith("stadium_row_")
        if textured:
            # Pack isolated panel islands for SubCraft's AO and curvature bake.
            bpy.context.view_layer.objects.active = ob
            ob.select_set(True)
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(island_margin=0.003)
            bpy.ops.object.mode_set(mode="OBJECT")
        path = os.path.join(out_dir, self.name + ".glb")
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", export_vertex_color="ACTIVE", export_tangents=False,
            export_normals=True, export_texcoords=textured, export_cameras=False, export_lights=False,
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


def stadium_seat(p, x, y, z, color):
    """Folded seat pan, tilted back and two steel brackets."""
    p.box((x, y + .38, z), (.49, .075, .42), color)
    p.rot((x, y + .66, z + .23), (.49, .49, .075), color, "X", .13)
    for side in (-1, 1):
        p.box((x + side * .16, y + .17, z + .10), (.045, .34, .17), "#59616a")


def seated_fan(p, x, y, z, outfit, pose):
    coat, trousers, skin, hair = outfit
    p.box((x, y + .66, z), (.34, .42, .25), coat, top=Color_mix(coat, "#e3dad0", .16))
    p.frustum((x, y + .84, z - .02), .089, .117, .13, 7, skin)
    p.frustum((x, y + .97, z - .02), .117, .093, .095, 7, skin)
    p.frustum((x, y + 1.049, z), .115, .083, .065, 7, hair)
    if pose == 1:
        p.box((x, y + 1.052, z - .116), (.18, .024, .155), hair)
    for side in (-1, 1):
        knee = (x + side * .09, y + .39, z - .31)
        foot = (x + side * .12, y + .08, z - .36)
        p.beam((x + side * .09, y + .46, z), knee, .12, trousers)
        p.beam(knee, foot, .092, trousers)
        p.box((foot[0], foot[1] - .023, foot[2] - .04), (.105, .075, .19), "#312c30")
        shoulder = (x + side * .171, y + .775, z)
        elbow = (x + side * .205, y + .59, z - .14)
        hand = (x + side * .13, y + .55, z - .285)
        if pose == 2 and side > 0:
            elbow = (x + .29, y + .91, z - .08)
            hand = (x + .30, y + 1.19, z - .12)
        elif pose == 3:
            hand = (x + side * .055, y + .80, z - .25)
        p.beam(shoulder, elbow, .09, coat)
        p.beam(elbow, hand, .072, coat)
        p.box(hand, (.073, .077, .065), skin)
    if pose == 3:
        p.box((x, y + .80, z - .28), (.105, .063, .044), "#292d31")


FAN_OUTFITS = (
    ("#b34531", "#343946", "#c7936f", "#65412e"),
    ("#b08c40", "#383741", "#9b664e", "#332523"),
    ("#32627b", "#66635a", "#e1b892", "#e8b86b"),
    ("#467969", "#3a4353", "#af7a52", "#2e3337"),
    ("#b8aca2", "#353f43", "#704631", "#332925"),
    ("#704c75", "#5a5047", "#dca784", "#533729"),
)


def stadium_row(variant):
    p = Prop(f"stadium_row_{variant}")
    for seat in range(5):
        x = (seat - 2) * 1.03
        color = ("#426982", "#7a4b47", "#87959e")[variant]
        stadium_seat(p, x, 0, 0, color)
        if seat == (variant * 2 + 1) % 5:
            continue
        outfit = FAN_OUTFITS[(seat * 5 + variant * 3) % len(FAN_OUTFITS)]
        seated_fan(p, x, 0, -.03, outfit, (seat + variant) % 4)
    return p


def grandstand():
    p = Prop("grandstand")
    width = 14.0
    frame = "#495966"
    concrete = "#a5a8a3"
    for tier in range(6):
        y = .48 + tier * .61
        z = tier * .95
        for side in (-1, 1):
            p.box((side * 3.72, y * .5, z), (6.56, y, .95), concrete, top="#bcbcb0")
            p.box((side * 3.72, y - .038, z - .485), (6.56, .075, .05), "#7d817f")
        for step in range(2):
            p.box((0, y - .31 + step * .31, z - .24 + step * .47), (.87, .10, .47), "#c7bdae")
            p.box((0, y - .251 + step * .31, z - .44 + step * .47), (.84, .018, .066), "#dca849")
        for seat in range(14):
            x = (seat - 6.5) * .94
            if abs(x) < .9:
                continue
            stadium_seat(p, x, y, z, ("#40647a", "#a0584a")[tier // 3])
            key = tier * 7 + seat
            if key % 5:
                seated_fan(p, x, y, z - .04, FAN_OUTFITS[key % len(FAN_OUTFITS)], key % 4)
        for x in (-6.89, -.47, .47, 6.89):
            p.box((x, y + .42, z - .33), (.052, .87, .052), frame)
    for x in (-6.89, -.47, .47, 6.89):
        p.beam((x, 1.31, -.40), (x, 4.41, 4.44), .055, frame)
    p.box((0, .31, -.58), (width, .62, .23), frame)
    for bay in range(7):
        p.box(((bay - 3) * 1.94, .32, -.71), (1.76, .44, .035),
              ("#ad4c38", "#d5b579", "#466779")[bay % 3])
    for x in (-6.8, -3.4, 0, 3.4, 6.8):
        p.box((x, 3.34, 5.82), (.19, 6.68, .21), frame)
        p.beam((x, 6.45, 5.86), (x, 6.94, -.86), .12, frame)
        p.beam((x, 5.24, 5.83), (x, 6.88, 2.55), .087, frame)
    for bay in range(14):
        x = (bay - 6.5) * 1.05
        p.rot((x, 6.78, 2.47), (1.045, .093, 7.0), "#a8b4b8", "X", .071)
        p.rot((x - .50, 6.85, 2.47), (.031, .055, 7.02), "#677882", "X", .071)
    p.box((0, 6.97, -.99), (14.72, .23, .12), "#974e3d")
    return p


def farmhouse(cw):
    wall, roof, door_c = [("#ece1c8", "#9a4f3a", "#4d7a8a"), ("#f4f1ea", "#4f5560", "#8a3a30")][cw]
    p = Prop("farmhouse_%d" % cw)
    p.box((0, 0.15, 0), (7.4, 0.3, 5.4), "#a8a396")
    p.gable(7.0, 5.0, 3.0, 1.9, wall, roof, 0.45, y0=0.3)
    p.gable(4.0, 4.4, 2.4, 1.4, wall, roof, 0.35, cx=3.6, cz=3.2, y0=0.3)   # rear wing
    for x in (-2.2, 2.2):
        p.win(x, 2.0, -2.5, 1.0, 1.2, shutters=door_c)
    p.win(0.0, 3.5, -2.5, 0.9, 0.8)
    p.door(0, -2.5, 2.1, 1.1, door_c, y0=0.3)
    for sx in (-1, 1):   # gable-end windows
        for z in (-1.0, 1.0):
            p.win(z, 2.0, sx * 3.5, 0.8, 1.1, side=sx, axis="x")
    # porch
    p.box((0, 0.35, -3.2), (2.8, 0.1, 1.5), "#b9b4a4")
    for x in (-1.2, 1.2):
        p.box((x, 1.6, -3.7), (0.12, 2.5, 0.12), "#e8e2d4")
    p.rot((0, 3.05, -3.3), (3.0, 0.1, 1.8), roof, "X", 0.12)
    # chimneys and dormer
    p.box((-2.4, 5.2, 0), (0.7, 4.0, 0.7), "#8d4a3a"); p.box((-2.4, 7.25, 0), (0.85, 0.12, 0.85), "#6a6a6a")
    p.gable(1.4, 1.4, 1.0, 0.6, wall, roof, 0.12, cx=0, cz=-1.3, y0=3.6)
    p.win(0, 4.1, -2.0, 0.6, 0.6)
    return p


def windmill(cw):
    wall, cap, blade = [("#efe9dc", "#6a4a36", "#e8e2d4"), ("#b56a4a", "#4a4e54", "#d8d2c4")][cw]
    p = Prop("windmill_%d" % cw)
    p.box((0, 0.3, 0), (4.6, 0.6, 4.6), "#8f8c82")
    p.frustum((0, 0.6, 0), 2.1, 1.35, 7.0, 8, wall, wall, phase=math.pi / 8)
    p.frustum((0, 7.6, 0), 1.55, 1.55, 0.25, 8, "#4a3a2e", phase=math.pi / 8)
    p.frustum((0, 7.85, 0), 1.5, 0.0, 1.9, 8, cap, phase=math.pi / 8)
    p.door(0, -1.95, 1.9, 1.0, "#5a3a2a", y0=0.6)
    for y in (3.0, 5.2):
        p.win(0, y, -1.62, 0.5, 0.7)
    p.box((0, 6.8, 0.9), (0.6, 0.6, 0.3), "#3a2a20")
    # gallery
    p.box((0, 3.4, 0), (3.6, 0.12, 3.6), "#5a4636")
    # hub and four sails at ~25 degrees
    hub_y, hub_z = 7.0, -1.45
    p.box((0, hub_y, hub_z - 0.25), (0.5, 0.5, 0.7), "#3a2a20")
    return p


SAIL_PIVOT = (0.0, 7.0, -2.05)   # where the sails turn, in windmill space (the game spins them)


def windmill_sails(cw):
    """The four sails on their own, centred on the hub, so the game can turn them."""
    wall, cap, blade = [("#efe9dc", "#6a4a36", "#e8e2d4"), ("#b56a4a", "#4a4e54", "#d8d2c4")][cw]
    p = Prop("windmill_sails_%d" % cw)
    for k in range(4):
        ang = k * math.pi / 2 + 0.45
        m = Matrix.Rotation(ang, 3, "Z")
        p.box((0, 0, 0), (0.22, 9.2, 0.16), "#5a4636", xf=m)
        c = m @ Vector((0.7, 2.9, 0))
        p.box((c.x, c.y, -0.04), (1.0, 3.8, 0.05), blade, xf=m)
    return p


def church(cw):
    wall, roof, spire = [("#b7b2a4", "#5a5f68", "#4a4e56"), ("#efe9dc", "#8a4a3a", "#5a5f68")][cw]
    p = Prop("church_%d" % cw)
    p.box((0, 0.2, 0.5), (5.6, 0.4, 11.2), "#9c978a")
    p.gable(5.0, 9.0, 4.0, 2.6, wall, roof, 0.4, cz=1.0, y0=0.4)
    for z in (-1.8, 0.8, 3.4):
        for sx in (-1, 1):
            p.win(z, 3.0, sx * 2.5, 0.8, 1.9, "#4a6a8a", "#e8e2d4", side=sx, axis="x")
            p.box((sx * 2.52, 4.0, z), (0.05, 0.3, 0.6), "#4a6a8a")   # arch head hint
            p.box((sx * 2.4, 2.2, z + 1.3), (0.4, 3.6, 0.35), wall)    # buttress
    # tower at the entrance end
    p.box((0, 4.5, -3.8), (3.2, 8.2, 3.2), wall)
    p.box((0, 8.7, -3.8), (3.5, 0.3, 3.5), "#8d8a80")
    p.box((0, 10.2, -3.8), (2.4, 3.0, 2.4), wall)
    for sx, sz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        p.box((sx * 1.22, 10.4, -3.8 + sz * 1.22), (0.05 + abs(sz) * 0.9, 1.4, 0.05 + abs(sx) * 0.9), "#2f2f33")  # louvres
    p.frustum((0, 11.7, -3.8), 1.8, 0.0, 4.6, 4, spire, phase=math.pi / 4)
    p.box((0, 16.7, -3.8), (0.08, 1.0, 0.08), "#c9a24a"); p.box((0, 16.9, -3.8), (0.5, 0.08, 0.08), "#c9a24a")
    p.door(0, -5.42, 2.6, 1.5, "#5a3a2a", y0=0.4)
    p.win(0, 6.0, -5.42, 0.8, 1.6, "#4a6a8a", "#e8e2d4")
    p.box((0, 9.5, -5.52), (1.2, 1.2, 0.08), "#f2ece0"); p.box((0, 9.5, -5.58), (0.08, 0.9, 0.04), "#2f2f33"); p.box((0, 9.5, -5.58), (0.7, 0.08, 0.04), "#2f2f33")
    # porch
    p.gable(2.4, 1.2, 2.6, 1.0, wall, roof, 0.15, cz=-5.5, y0=0.4)
    return p


def chalet(cw):
    base, wood, roof = [("#e8e0d0", "#8a5a38", "#5a4a3a"), ("#d9cdb6", "#a8703f", "#3f4a58")][cw]
    p = Prop("chalet_%d" % cw)
    p.box((0, 0.5, 0), (6.4, 1.0, 5.4), "#8f8a80")                       # stone base
    p.gable(6.0, 5.0, 3.0, 1.4, base, roof, 1.1, y0=1.0)
    p.box((0, 3.0, -2.55), (6.0, 0.18, 0.1), wood)
    for k in range(14):  # vertical boarding on the upper gable
        p.box((-2.8 + k * 0.43, 3.4, -2.53), (0.07, 2.0, 0.04), wood)
    p.box((0, 1.9, -2.52), (6.05, 1.9, 0.04), wood)
    # balcony with rail
    p.box((0, 2.95, -3.3), (6.0, 0.14, 1.6), wood)
    for k in range(13):
        p.box((-2.9 + k * 0.48, 3.5, -4.07), (0.07, 1.0, 0.07), wood)
    p.box((0, 4.02, -4.07), (6.0, 0.08, 0.1), wood)
    for sx in (-2.9, 2.9):
        p.box((sx, 2.0, -4.05), (0.16, 3.9, 0.16), wood)
    for x in (-2.0, 2.0):
        p.win(x, 1.9, -2.55, 0.9, 1.1, "#cfe3ea", "#4a3a2e", shutters="#7a8f5a")
    p.door(0, -2.55, 2.0, 1.0, "#5a3a2a", y0=1.0)
    p.box((2.4, 5.1, 0.8), (0.7, 2.8, 0.7), "#8d8a80")                      # chimney
    p.box((-3.3, 1.8, 0), (0.7, 1.6, 4.4), "#9a6a3a")                       # log pile on the side
    for k in range(5):
        p.box((-3.3, 1.25 + (k % 2) * 0.5, -1.9 + k * 0.9), (0.6, 0.45, 0.4), "#c8955a")
    return p


def cottage(cw):
    wall, roof, trim = [("#a49f90", "#5a5f68", "#e8e2d4"), ("#c9b48a", "#b8a46a", "#f2ece0")][cw]
    p = Prop("cottage_%d" % cw)
    p.gable(5.4, 3.8, 2.2, 1.6, wall, roof, 0.3)
    p.box((0, 0.06, 0), (5.6, 0.12, 4.0), "#8f8c82")
    p.door(-1.0, -1.9, 1.7, 0.9, "#4d6a5a")
    p.win(1.3, 1.3, -1.9, 0.8, 0.8, "#cfe3ea", trim)
    p.win(0, 1.3, 1.9, 0.8, 0.8, "#cfe3ea", trim, side=1)
    for z in (-0.7, 0.7):
        p.win(z, 1.3, 2.7, 0.7, 0.8, "#cfe3ea", trim, side=1, axis="x")
    p.win(0, 1.2, 2.7, 0.8, 0.8, "#cfe3ea", trim, side=1, axis="x") if False else None
    p.box((2.2, 3.35, 0.4), (0.9, 2.7, 0.9), "#8f8c82"); p.box((2.2, 4.75, 0.4), (1.05, 0.14, 1.05), "#6e6b62")
    for k in range(5):   # mossy ridge / slate courses
        p.box((0, 3.42 + 0.05, -1.4 + k * 0.7), (0.22, 0.14, 0.5), "#6a8a4a")
    p.box((-2.9, 0.5, -1.0), (0.1, 1.0, 1.4), "#8a6a40")                    # garden fence
    for k in range(4):
        p.box((-2.9, 0.5, -1.7 + k * 0.5), (0.08, 0.8, 0.08), "#c9b48a")
    return p


def adobe(cw):
    wall, trim = [("#d9b38a", "#4a8a8a"), ("#c9936a", "#3f6fa8")][cw]
    p = Prop("adobe_%d" % cw)
    p.wall = wall
    p.box((0, 1.4, 0), (6.4, 2.8, 5.0), wall)
    p.box((-1.2, 3.5, 0.3), (3.8, 2.4, 3.6), wall)                          # upper step
    p.box((0, 2.9, 0), (6.6, 0.18, 5.2), "#c4a074"); p.box((-1.2, 4.8, 0.3), (4.0, 0.18, 3.8), "#c4a074")
    for k in range(6):   # vigas
        p.box((-3.3, 2.5, -2.0 + k * 0.8), (0.2, 0.2, 0.34), "#6a4a30") if False else None
        p.box((-3.55, 2.55, -2.0 + k * 0.8), (0.7, 0.2, 0.2), "#6a4a30")
        p.box((-1.2 + (-1.9 + k * 0.76), 4.4, -1.65), (0.2, 0.2, 0.6), "#6a4a30")
    p.win(1.8, 1.6, -2.5, 0.8, 0.9, "#2a3a4a", trim)
    p.door(-0.9, -2.5, 2.0, 1.0, trim)
    p.win(-1.2, 3.7, -1.5, 0.7, 0.7, "#2a3a4a", trim)
    p.frustum((2.7, 0, 3.0), 0.9, 0.6, 1.1, 10, "#c9936a", "#c9936a")        # horno oven
    p.box((3.4, 3.9, -0.8), (0.12, 2.0, 0.5), "#6a4a30")                    # ladder
    for k in range(6):
        p.box((3.4, 3.0 + k * 0.3, -0.8), (0.4, 0.05, 0.05), "#6a4a30") if False else None
    for k in range(7):
        p.box((3.4, 2.95 + k * 0.32, -0.8), (0.25, 0.05, 0.5), "#6a4a30")
    p.box((0.9, 3.15, -2.0), (0.6, 0.4, 0.6), "#e8b04a")                    # chilli ristra strings
    return p


def silo(cw):
    wall, dome = [("#c9ccd0", "#8a8f96"), ("#b0553a", "#6a6e74")][cw]
    p = Prop("silo_%d" % cw)
    p.frustum((0, 0, 0), 1.7, 1.7, 8.5, 12, wall)
    for k in range(7):
        p.frustum((0, 0.8 + k * 1.15, 0), 1.76, 1.76, 0.1, 12, "#8a8f96")
    p.frustum((0, 8.5, 0), 1.75, 0.5, 1.4, 12, dome, dome)
    p.box((0, 10.0, 0), (0.2, 0.5, 0.2), "#6a6e74")
    p.box((1.95, 4.5, 0), (0.12, 9.0, 0.5), "#6a6e74")                      # ladder cage
    for k in range(24):
        p.box((1.95, 0.5 + k * 0.36, 0), (0.1, 0.05, 0.4), "#5a5e64")
    p.door(0, -1.66, 1.8, 1.0, "#4a4e54")
    p.box((3.4, 1.2, 1.0), (3.0, 2.4, 3.2), "#d9d4c6")                      # feed shed
    p.rot((3.4, 2.7, 1.0), (3.6, 0.1, 3.5), "#8a8f96", "Z", 0.15)
    return p


def terrace(cw):
    cols = [["#e8896a", "#6fa8c0", "#e8c25a", "#9cc08a"], ["#d9645a", "#f0e2c0", "#5a8aa8", "#e8a45a"]][cw]
    p = Prop("terrace_%d" % cw)
    w = 3.2
    for k, c in enumerate(cols):
        x = (k - 1.5) * w
        h = 4.2 + (k % 2) * 0.6
        p.box((x, h / 2, 0), (w - 0.04, h, 4.4), c)
        # stepped gable front
        p.tri((x - w / 2 + 0.02, h, -2.2), (x + w / 2 - 0.02, h, -2.2), (x, h + 1.3, -2.2), c, (0, 0, -1))
        p.tri((x - w / 2 + 0.02, h, 2.2), (x + w / 2 - 0.02, h, 2.2), (x, h + 1.3, 2.2), c, (0, 0, 1))
        a = math.atan2(1.3, w / 2)
        L = math.hypot(w / 2 + 0.1, 1.3)
        for sx in (1, -1):
            p.rot((x + sx * (w / 4 + 0.03), h + 0.68, 0), (L, 0.1, 4.8), "#4a4e56", "Z", -a * sx)
        p.door(x - 0.7, -2.2, 2.0, 0.9, "#3a4a5a")
        p.win(x + 0.7, 1.3, -2.2, 0.8, 1.0, "#cfe3ea", "#f2ece0")
        p.win(x, 3.1, -2.2, 0.9, 1.0, "#cfe3ea", "#f2ece0")
        p.box((x, 0.2, -2.35), (0.8, 0.12, 0.4), "#8f8c82")
        p.box((x + 0.9, h + 1.0, 0.8), (0.5, 1.8, 0.5), "#8d4a3a")           # chimney
    p.box((0, 0.1, -2.7), (13.4, 0.2, 1.0), "#a8a396")                       # quayside pavement
    p.box((-5.6, 1.0, -3.2), (0.14, 2.0, 0.14), "#3a3a3e"); p.box((-5.6, 2.0, -3.4), (0.8, 0.5, 0.06), "#f2ece0")  # inn sign
    return p


def truss_bay(variant):
    """One 5.5 m panel of a riveted red steel Pratt truss, local -z = direction of travel, origin at the panel's start
    on the road edge line. Bottom chord is a deep plate girder; the start post and diagonal alternate with variant."""
    p = Prop("truss_bay_%d" % variant)
    L, rise = 5.5, 3.4
    red, dark = "#a4412f", "#7c2f22"
    p.box((0, -0.42, -L / 2), (0.38, 0.85, L), red)                      # bottom chord / deck girder
    p.box((0, -0.42, -L / 2), (0.46, 0.08, L), dark)                     # flange cap
    p.box((0, rise, -L / 2), (0.16, 0.19, L), red)                       # top chord
    p.box((0, rise + 0.12, -L / 2), (0.30, 0.05, L), dark)
    p.box((0, rise / 2, 0), (0.15, rise, 0.16), red)                     # end post
    a, b = ((0, 0, 0), (0, rise, -L)) if variant == 0 else ((0, rise, 0), (0, 0, -L))
    p.beam(a, b, 0.14, red)
    p.beam((0.0, rise * 0.5, -L / 2 - 0.0), (0.0, rise * 0.5, -L / 2 - 0.001), 0.05, red) if False else None
    p.box((0, rise / 2, -L / 2), (0.12, rise, 0.12), red) if False else None
    # gusset plates with rivets at each joint
    for y in (0.0, rise):
        p.box((0, y, 0), (0.21, 0.32, 0.5), dark)
        for dz in (-0.16, 0.16):
            for dy in (-0.09, 0.09):
                p.box((0.115, y + dy, dz), (0.04, 0.05, 0.05), "#b8a48e")
                p.box((-0.115, y + dy, dz), (0.04, 0.05, 0.05), "#b8a48e")
    # rivet rows along the girder web
    for k in range(11):
        z = -0.25 - k * (L - 0.5) / 10
        for y in (-0.7, -0.14):
            p.box((0.2, y, z), (0.03, 0.05, 0.05), "#b8a48e")
    # stiffeners
    for k in range(1, 5):
        p.box((0.2, -0.42, -k * L / 5), (0.03, 0.8, 0.12), dark)
    # lateral sway brace stubs at the top (portal knee)
    p.beam((0.0, rise, 0.0), (0.0, rise - 0.8, 0.0), 0.0001, red) if False else None
    return p


# --- hay bales -----------------------------------------------------------------------------------------

import random


def _rbox_pt(p, H, r):
    """Point on the rounded box for a point p on the surface of the cube [-1,1]^3 (godot axes)."""
    q = Vector((p[0] * H[0], p[1] * H[1], p[2] * H[2]))
    c = Vector((max(-(H[0] - r), min(H[0] - r, q.x)), max(-(H[1] - r), min(H[1] - r, q.y)), max(-(H[2] - r), min(H[2] - r, q.z))))
    n = q - c
    if n.length < 1e-6:
        n = Vector(p)
    n.normalize()
    return c + n * r, n


def bale_into(pr, centre, yaw, variant, seed, H=(0.85, 0.45, 0.5), r=0.11, hairs=1300):
    rnd = random.Random(seed)
    cx, cy, cz = centre
    ca, sa = math.cos(yaw), math.sin(yaw)

    def W(v):
        return (cx + v.x * ca + v.z * sa, cy + v.y, cz - v.x * sa + v.z * ca)

    def Wn(n):
        return (n.x * ca + n.z * sa, n.y, -n.x * sa + n.z * ca)

    straw = Color_hex("#d9bd78")
    N = {0: 6, 1: 6, 2: 10}   # grid cells along each axis
    streak = {(a, g, j): rnd.uniform(-0.07, 0.07) for a in range(3) for g in (-1, 1) for j in range(12)}
    # six faces of the cube: (fixed axis, sign)
    for ax in range(3):
        for sg in (-1, 1):
            u, v = [a for a in range(3) if a != ax]
            nu, nv = N[u] * 2 // 2, N[v]
            for i in range(nu):
                for j in range(nv):
                    quad = []
                    for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        p = [0, 0, 0]
                        p[ax] = sg
                        p[u] = -1 + 2 * (i + di) / nu
                        p[v] = -1 + 2 * (j + dj) / nv
                        quad.append(_rbox_pt(p, H, r))
                    pts = [W(q[0]) for q in quad]
                    nrm = Wn(sum((q[1] for q in quad), Vector()).normalized())
                    # straw flakes: streaks along the bale's length with a random tint per cell
                    t = streak[(ax, sg, j)] + rnd.uniform(-0.025, 0.025)
                    col = [min(1, max(0, c + t)) for c in straw]
                    if ax == 0:
                        col = [c * 0.9 for c in col]  # cut ends read a touch darker and denser
                    pr._face(pts, lin(hex_of(col)), nrm)
    # ties
    def ring(xp, half_w, off, colhex):
        pts = []
        per = 24
        for k in range(per * 4):
            side, f = divmod(k, per)
            f = f / per
            a = [(xp, 1, -1 + 2 * f), (xp, 1 - 2 * f, 1), (xp, -1, 1 - 2 * f), (xp, -1 + 2 * f, -1)][side]
            pts.append(a)
        loops = []
        for dx in (-half_w, half_w):
            row = []
            for a in pts:
                pp, nn = _rbox_pt((a[0] + dx / H[0], a[1], a[2]), H, r)
                row.append((pp + nn * off, nn))
            loops.append(row)
        for k in range(len(pts)):
            k2 = (k + 1) % len(pts)
            qq = [loops[0][k], loops[0][k2], loops[1][k2], loops[1][k]]
            nrm = Wn((qq[0][1] + qq[1][1]).normalized())
            pr._face([W(q[0]) for q in qq], lin(colhex), nrm)

    if variant in (0, 2, 3):
        for xp in (-0.42, 0.42):
            ring(xp, 0.035, 0.012, "#d56a28" if variant != 3 else "#2e5aa8")
    else:
        for xp in (-0.55, -0.18, 0.18, 0.55):
            ring(xp, 0.007, 0.010, "#33363a")
    # hair-like straw: lots of thin blades lying outwards and drooping, thickest at the cut ends
    for _ in range(hairs):
        p = [rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)]
        ax = rnd.choices([0, 1, 2], weights=[1.6, 1.4, 1.2])[0]
        p[ax] = rnd.choice((-1, 1))
        base, n = _rbox_pt(p, H, r)
        d = (n * 0.55 + Vector((rnd.uniform(-1, 1), rnd.uniform(-0.5, 0.9), rnd.uniform(-1, 1))) * 0.8)
        d.normalize()
        L = rnd.uniform(0.07, 0.17) * (1.7 if rnd.random() < 0.1 else 1.0)
        t = d.cross(Vector((0, 1, 0)))
        if t.length < 0.1:
            t = d.cross(Vector((1, 0, 0)))
        t.normalize()
        w = rnd.uniform(0.006, 0.011)
        tip = base + d * L + Vector((0, -L * rnd.uniform(0.15, 0.45), 0))
        base = base - n * 0.015
        tone = rnd.uniform(-0.12, 0.10)
        c0 = [min(1, max(0, c * 1.05 + tone)) for c in straw]
        nf = d.cross(t)
        pr._face([W(base - t * w), W(base + t * w), W(tip)], lin(hex_of(c0)), Wn(nf))
        pr._face([W(base + t * w), W(base - t * w), W(tip)], lin(hex_of(c0)), Wn(-nf))


def Color_hex(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def hex_of(c):
    return "#%02x%02x%02x" % tuple(int(max(0, min(1, x)) * 255 + 0.5) for x in c)


def hay_bale(variant):
    pr = Prop("hay_bale_%d" % variant)
    if variant == 2:   # two stacked, upper one turned a little
        bale_into(pr, (0, 0.45, 0), 0.0, 0, 11)
        bale_into(pr, (0.12, 1.33, 0.02), 0.28, 0, 12)
    elif variant == 3:   # pyramid of three
        bale_into(pr, (0, 0.45, -0.52), 0.0, 3, 21)
        bale_into(pr, (0, 0.45, 0.52), 0.05, 3, 22)
        bale_into(pr, (0.1, 1.33, 0.0), 0.2, 3, 23)
    else:
        bale_into(pr, (0, 0.45, 0), 0.0, variant, 5 + variant)
    return pr


BUILDERS = {
    "floodlight": floodlight,
    "control_tower": control_tower,
    "grandstand": grandstand,
    "stadium_row_0": lambda: stadium_row(0),
    "stadium_row_1": lambda: stadium_row(1),
    "stadium_row_2": lambda: stadium_row(2),
    "tyre_stack_red": lambda: tyre_stack("tyre_stack_red", "#c93a30"),
    "tyre_stack_white": lambda: tyre_stack("tyre_stack_white", "#eee8dc"),
}
for _v in range(4):
    BUILDERS["hay_bale_%d" % _v] = (lambda v: (lambda: hay_bale(v)))(_v)
for _cw in (0, 1):
    BUILDERS["windmill_sails_%d" % _cw] = (lambda c: (lambda: windmill_sails(c)))(_cw)
BUILDERS["truss_bay_0"] = lambda: truss_bay(0)
BUILDERS["truss_bay_1"] = lambda: truss_bay(1)
for _fn in (farmhouse, windmill, church, chalet, cottage, adobe, silo, terrace):
    for _cw in (0, 1):
        BUILDERS["%s_%d" % (_fn.__name__, _cw)] = (lambda f, c: (lambda: f(c)))(_fn, _cw)


sys.path.insert(0, HERE)
import make_flora   # plants, hedge and extra buildings
BUILDERS.update(make_flora.register(Prop, lin))
import make_vehicles   # tractors, lorry and vans
BUILDERS.update(make_vehicles.register(Prop, lin))
import make_barriers   # jersey concrete, armco and wire fence sections
BUILDERS.update(make_barriers.register(Prop, lin))
import make_people   # cockpit hands and people
BUILDERS.update(make_people.register(Prop, lin))
import make_nature   # faceted rocks and bark trunks
BUILDERS.update(make_nature.register(Prop, lin))
import make_tyres   # tarmac, gravel and snow tyres
BUILDERS.update(make_tyres.register(Prop, lin))
import make_signs   # warning triangle, distance board, marker post and chevrons
BUILDERS.update(make_signs.register(Prop, lin))
import make_landmarks   # the Turbine Hall power station
BUILDERS.update(make_landmarks.register(Prop, lin))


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
