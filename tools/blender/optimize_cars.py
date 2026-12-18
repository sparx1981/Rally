"""Clean, re-material and shrink the glTF cars exported by tools/export_cars_gltf.gd.

    blender -b -P tools/blender/optimize_cars.py -- <in_dir> <out_dir> [--cars=vortex,pip] [--wheel-ratio=0.65]
    python3 tools/blender/optimize_cars.py <in_dir> <out_dir>          (with `pip install bpy`)

What it does to every <id>.glb in <in_dir> (the <id>.json sidecar is copied across unchanged):
  * body / detachable parts: drop zero-area faces, merge the triangle soup into shared vertices (the exporter then
    writes an indexed mesh and only splits vertices where normals or colours really differ), strip UV2/tangents
    (the runtime loader rebuilds the paint mask);
  * wheels: the four exported copies become ONE shared mesh, lightly decimated;
  * materials: faces are sorted by their painted colour into named PBR materials (Paint, Trim, Metal, Lamp, Rubber,
    Glass). Vertex colour stays the albedo (base colour factor is white), so per-car paint still comes from the mesh;
  * node names and pivots (Body/Shell/Glazing/Det_*/Steer_n/Spin_n/Wheel_n) are kept exactly.
"""
import json, os, sys, shutil, colorsys
import bpy, bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_util  # noqa: E402

# name: (roughness, metallic, emission strength)
PBR = {
    "Paint": (0.42, 0.10, 0.0),    # satin painted card, a little clearcoat-ish sheen
    "Trim": (0.70, 0.00, 0.0),     # black plastic, bumpers, wipers, grille surround
    "Metal": (0.32, 0.90, 0.0),    # grey hardware: grille bars, hubs, exhaust, rack
    "Lamp": (0.20, 0.00, 1.5),     # lit lenses (vertex alpha 0 marks a glowing pane)
    "Rubber": (0.92, 0.00, 0.0),   # tyres
    "Glass": (0.05, 0.00, 0.0),
}


def classify(rgba, wheel):
    r, g, b, a = rgba
    if a < 0.5:
        return "Lamp"
    h, s, v = colorsys.rgb_to_hsv(max(r, 0), max(g, 0), max(b, 0))
    if v < 0.30 and s < 0.5:
        return "Rubber" if wheel else "Trim"
    # Warm greys (cream roll cages, pale trim) stay painted; only neutral or cool greys are bare metal. On wheels the
    # warm-grey rims are real alloy, so the test is looser there.
    if s < (0.14 if wheel else 0.08) and v < 0.80:
        return "Metal"
    return "Paint"


_mat_cache = {}


def material(name):
    if name in _mat_cache and _mat_cache[name].name in bpy.data.materials:
        return _mat_cache[name]
    rough, metal, emit = PBR[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)   # glTF multiplies COLOR_0 into this
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.93, 0.78, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    if name == "Glass":
        bsdf.inputs["Base Color"].default_value = (0.0134, 0.0331, 0.0637, 1)
        bsdf.inputs["Alpha"].default_value = 0.55
        m.surface_render_method = "BLENDED"
    _mat_cache[name] = m
    return m


def color_layer(bm):
    lay = bm.loops.layers.float_color.active or bm.loops.layers.color.active
    if lay is None:
        lay = next(iter(bm.loops.layers.float_color), None) or next(iter(bm.loops.layers.color), None)
    return lay


def clean_and_split(obj, wheel=False, glass=False):
    """Remove degenerate faces, weld, strip UVs, assign material slots by colour. Returns (tris before, after)."""
    me = obj.data
    before = sum(len(p.vertices) - 2 for p in me.polygons)
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_area() < 1e-9], context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if len(set(f.verts)) < 3], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    lay = color_layer(bm)
    vlay = None
    if lay is None:   # newer Blender builds can import COLOR_0 on the vertices instead of the face corners
        vlay = bm.verts.layers.float_color.active or bm.verts.layers.color.active
        if vlay is None:
            vlay = next(iter(bm.verts.layers.float_color), None) or next(iter(bm.verts.layers.color), None)
    names = ["Glass"] if glass else ["Paint", "Trim", "Metal", "Lamp", "Rubber"]
    picked = []
    for f in bm.faces:
        n = len(f.loops)
        if lay is not None:
            c = [sum(l[lay][i] for l in f.loops) / n for i in range(4)]
        else:
            c = [sum(l.vert[vlay][i] for l in f.loops) / n for i in range(4)]
        picked.append("Glass" if glass else classify(c, wheel))
    bm.to_mesh(me)
    bm.free()
    # only keep the materials some face uses, so every exported primitive is real
    keep = [n for n in names if n in picked]
    me.materials.clear()
    for n in keep:
        me.materials.append(material(n))
    me.polygons.foreach_set("material_index", [keep.index(n) for n in picked])
    log_counts = {n: picked.count(n) for n in keep}
    print("   ", obj.name, log_counts)
    me.update()
    return before, sum(len(p.vertices) - 2 for p in me.polygons)


def decimate(obj, ratio):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    mod = obj.modifiers.new("dec", "DECIMATE")
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def make_lod(obj, ratio, name, data=None):
    """A decimated sibling of `obj` (same parent and transform), for distance rendering. Returns the new object."""
    lod = obj.copy()
    lod.data = data if data is not None else obj.data.copy()
    lod.name = name
    bpy.context.scene.collection.objects.link(lod)
    lod.parent = obj.parent
    lod.matrix_parent_inverse = obj.matrix_parent_inverse.copy()
    if data is None:
        decimate(lod, ratio)
    return lod


def process(src, dst, wheel_ratio, lod_ratio=0.4):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mat_cache.clear()
    bpy.ops.import_scene.gltf(filepath=src)
    # Unnamed MeshInstance3D nodes are runtime extras the generator attaches (the tyre sidewall lettering quads): CarModel adds them
    # again when it loads a baked car, so they must not be baked in (and they carry no vertex colours for the steps below).
    for o in [o for o in bpy.context.scene.objects if o.name.startswith("_MeshInstance3D")]:
        bpy.data.objects.remove(o, do_unlink=True)
    objs = {o.name: o for o in bpy.context.scene.objects}
    log = {}
    # body + detachables
    for name, o in objs.items():
        if o.type != "MESH" or name.startswith("Wheel_"):
            continue
        log[name] = clean_and_split(o, glass=(name == "Glazing"))
    # wheels: one shared mesh
    wheels = sorted(n for n in objs if n.startswith("Wheel_"))
    if wheels:
        first = objs[wheels[0]]
        clean_and_split(first, wheel=True)
        if wheel_ratio < 1.0:
            decimate(first, wheel_ratio)
        log["Wheel(x4 shared)"] = (len(objs[wheels[0]].data.polygons), len(first.data.polygons))
        shared = first.data
        old = []
        for n in wheels[1:]:
            old.append(objs[n].data)
            objs[n].data = shared
        for m in old:
            bpy.data.meshes.remove(m)
    # Distance meshes: CarModel.build_from_glb shows these beyond LOD_DISTANCE and hides the full-detail ones.
    if lod_ratio < 1.0:
        shell = objs.get("Shell")
        if shell is not None:
            make_lod(shell, lod_ratio, "Shell_LOD1")
        if wheels:
            wlod = make_lod(objs[wheels[0]], 0.3, "Wheel_LOD1_0")
            for i, n in enumerate(wheels[1:], 1):
                make_lod(objs[n], 0.3, f"Wheel_LOD1_{i}", data=wlod.data)
    bpy.ops.export_scene.gltf(
        filepath=dst, export_format="GLB", export_vertex_color="ACTIVE", export_tangents=False, export_normals=True,
        export_texcoords=False, export_cameras=False, export_lights=False, export_apply=False, export_yup=True,
        export_image_format="NONE", export_materials="EXPORT", use_selection=False)
    return log


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    pos = [a for a in argv if not a.startswith("--")]
    opts = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
    in_dir, out_dir = pos[0], pos[1]
    os.makedirs(out_dir, exist_ok=True)
    ids = opts["cars"].split(",") if "cars" in opts else sorted(f[:-4] for f in os.listdir(in_dir) if f.endswith(".glb"))
    ratio = float(opts.get("wheel-ratio", 0.65))
    rows = []
    for cid in ids:
        src, dst = os.path.join(in_dir, cid + ".glb"), os.path.join(out_dir, cid + ".glb")
        process(src, dst, ratio, float(opts.get("lod-ratio", 0.4)))
        if os.path.exists(os.path.join(in_dir, cid + ".json")):
            shutil.copy(os.path.join(in_dir, cid + ".json"), os.path.join(out_dir, cid + ".json"))
        t0, v0, _ = glb_util.stats(src)
        t1, v1, _ = glb_util.stats(dst)
        rows.append({"id": cid, "tris_before": t0, "tris_after": t1, "verts_before": v0, "verts_after": v1,
                     "bytes_before": os.path.getsize(src), "bytes_after": os.path.getsize(dst)})
        print(f"{cid:12s} tris {t0:6d} -> {t1:6d}   verts {v0:6d} -> {v1:6d}   {os.path.getsize(src)/1e6:5.2f} MB -> {os.path.getsize(dst)/1e6:5.2f} MB", flush=True)
    json.dump(rows, open(os.path.join(out_dir, "_stats.json"), "w"), indent=1)


main()
