#!/usr/bin/env python3
"""Bake SubCraft wear / mud / dust / scratch masks for one baked car and wire them into its glb.

    python3 tools/subcraft/build_car_detail.py <car id> --cell <0..15> [--subcraft <path to subcraft-mcp>]

What it does (see tools/subcraft/README.md):
  1. Reads assets/cars/<id>.glb and unwraps the bodywork parts (Shell, Det_*, Flap_*) with xatlas. Vertices that the unwrap
     splits are duplicated, so COLOR_0 (the livery) and normals are carried across unchanged.
  2. Rewrites the glb with TEXCOORD_0 on those primitives only. Node names, pivots, materials and every other mesh are untouched,
     and unreferenced accessor data is dropped.
  3. Writes an OBJ of the unwrapped car, runs SubCraft headless (subcraft-mcp --script) to bake mesh maps and render four
     greyscale masks, and packs them into one RGBA cell of assets/cars/detail_atlas.png:
        R = edge wear      G = mud and splash      B = dust      A = scratches
  4. Adds "detail_cell" to assets/cars/<id>.json (read by CarModel).
Needs: pip install numpy pillow xatlas.  Godot imports the new atlas the next time the project is opened.
"""
import argparse, json, os, struct, subprocess, sys, tempfile
import numpy as np
import xatlas
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CARS = os.path.join(ROOT, "assets", "cars")
CELL = 512            # pixels per car inside the atlas
GRID = 4              # atlas is GRID x GRID cells
ATLAS = os.path.join(CARS, "detail_atlas.png")
TARGETS = ("Shell", "Det_", "Flap_")   # node names that get UVs (not Shell_LOD1, glass, wheels)

# One entry per atlas channel: SubCraft smart masks (all unioned) and a rear bias (1 = uniform, >1 stronger at the back).
CHANNELS = [
    ("R", ["Corner Wear"]),                    # Edge Wear / Edge Chips / Chipped Edges saturate to ~all white on card-built cars
    ("G", ["Bottom Mud", "Bottom Splash"]),
    ("B", ["Dust Occlusion"]),                 # dust settling into creases (Top Dust / Ground Dirt are ~all white)
    ("A", ["Scratch Wear"]),
]

COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_glb(path):
    d = open(path, "rb").read()
    jl = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + jl])
    bl = struct.unpack("<I", d[20 + jl:24 + jl])[0]
    return j, d[28 + jl:28 + jl + bl]


def accessor(j, b, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    dt = COMP[a["componentType"]]
    n = NCOMP[a["type"]]
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    arr = np.frombuffer(b, dtype=dt, count=a["count"] * n, offset=off)
    return arr.reshape(a["count"], n) if n > 1 else arr


def write_glb(path, j, b):
    # Drop unreferenced accessors and bufferViews, then re-emit the bin chunk.
    used = []
    for m in j["meshes"]:
        for p in m["primitives"]:
            for a in list(p["attributes"].values()) + ([p["indices"]] if "indices" in p else []):
                if a not in used:
                    used.append(a)
    amap = {a: k for k, a in enumerate(sorted(used))}
    accs = [j["accessors"][a] for a in sorted(used)]
    views = sorted({a["bufferView"] for a in accs})
    vmap = {v: k for k, v in enumerate(views)}
    out = bytearray()
    new_views = []
    for v in views:
        bv = dict(j["bufferViews"][v])
        data = b[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        while len(out) % 4:
            out.append(0)
        bv["byteOffset"] = len(out)
        out += data
        new_views.append(bv)
    for a in accs:
        a["bufferView"] = vmap[a["bufferView"]]
    for m in j["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: amap[v] for k, v in p["attributes"].items()}
            if "indices" in p:
                p["indices"] = amap[p["indices"]]
    while len(out) % 4:
        out.append(0)
    j["accessors"], j["bufferViews"] = accs, new_views
    j["buffers"] = [{"byteLength": len(out)}]
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(out), 0x004E4942) + bytes(out))


class Appender:
    """Appends new accessors to a glb (data goes into a growing bytearray that replaces the bin chunk)."""
    def __init__(self, j, b):
        self.j, self.b = j, bytearray(b)

    def add(self, arr, ctype, typ, target, normalized=False, minmax=False):
        while len(self.b) % 4:
            self.b.append(0)
        data = np.ascontiguousarray(arr).tobytes()
        self.j["bufferViews"].append({"buffer": 0, "byteOffset": len(self.b), "byteLength": len(data), "target": target})
        self.b += data
        acc = {"bufferView": len(self.j["bufferViews"]) - 1, "componentType": ctype, "count": int(arr.shape[0]), "type": typ}
        if normalized:
            acc["normalized"] = True
        if minmax:
            acc["min"] = arr.min(axis=0).astype(float).tolist()
            acc["max"] = arr.max(axis=0).astype(float).tolist()
        self.j["accessors"].append(acc)
        return len(self.j["accessors"]) - 1


def node_translation(j, mesh_node):
    t = np.zeros(3)
    n = j["nodes"][mesh_node]
    if "translation" in n:
        t += np.array(n["translation"])
    return t


def unwrap(j, b, resolution):
    """Returns (list of (mesh_index, prim_index, world positions, new arrays...)) after xatlas, plus the atlas."""
    atlas = xatlas.Atlas()
    entries = []
    for ni, n in enumerate(j["nodes"]):
        if "mesh" not in n or not n["name"].startswith(TARGETS) or n["name"].startswith("Shell_LOD"):
            continue
        off = node_translation(j, ni)
        for pi, p in enumerate(j["meshes"][n["mesh"]]["primitives"]):
            pos = accessor(j, b, p["attributes"]["POSITION"]).astype(np.float32)
            idx = accessor(j, b, p["indices"]).astype(np.uint32)
            atlas.add_mesh(pos + off.astype(np.float32), idx.reshape(-1, 3))
            entries.append({"mesh": n["mesh"], "prim": pi, "off": off, "name": n["name"]})
    co = xatlas.ChartOptions()
    po = xatlas.PackOptions()
    po.resolution = resolution
    po.padding = 3
    po.bilinear = True
    po.create_image = False
    atlas.generate(co, po)
    return atlas, entries


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("car")
    ap.add_argument("--cell", type=int, required=True)
    ap.add_argument("--subcraft", default=os.environ.get("SUBCRAFT_MCP", "subcraft-mcp"))
    ap.add_argument("--work", default=None, help="scratch folder for the OBJ and SubCraft exports")
    ap.add_argument("--bake-size", type=int, default=1024)
    ap.add_argument("--glb-only", action="store_true", help="skip SubCraft, only write UVs (use existing atlas cell)")
    ap.add_argument("--keep-uvs", action="store_true", help="reuse UVs already in the glb")
    a = ap.parse_args()
    glb = os.path.join(CARS, a.car + ".glb")
    j, b = read_glb(glb)
    work = a.work or tempfile.mkdtemp(prefix="car_detail_")
    os.makedirs(work, exist_ok=True)

    atlas, entries = unwrap(j, b, CELL)
    app = Appender(j, b)
    obj_v, obj_vt, obj_f = [], [], []
    base = 0
    for mi, e in enumerate(entries):
        vm, idx, uv = atlas[mi]
        prim = j["meshes"][e["mesh"]]["primitives"][e["prim"]]
        at = prim["attributes"]
        pos = accessor(j, b, at["POSITION"])[vm].astype(np.float32)
        nrm = accessor(j, b, at["NORMAL"])[vm].astype(np.float32)
        col_acc = j["accessors"][at["COLOR_0"]]
        col = accessor(j, b, at["COLOR_0"])[vm]
        uv = uv.astype(np.float32)
        at["POSITION"] = app.add(pos, 5126, "VEC3", 34962, minmax=True)
        at["NORMAL"] = app.add(nrm, 5126, "VEC3", 34962)
        at["COLOR_0"] = app.add(col, col_acc["componentType"], col_acc["type"], 34962, normalized=col_acc.get("normalized", False))
        at["TEXCOORD_0"] = app.add(uv, 5126, "VEC2", 34962)
        ictype, idt = (5123, np.uint16) if len(vm) < 65536 else (5125, np.uint32)
        prim["indices"] = app.add(idx.astype(idt).reshape(-1), ictype, "SCALAR", 34963)
        obj_v.append(pos + e["off"].astype(np.float32))
        obj_vt.append(np.stack([uv[:, 0], 1.0 - uv[:, 1]], 1))   # OBJ V runs upward, glTF V downward
        obj_f.append(idx.reshape(-1, 3) + base)
        base += len(vm)
    out_glb = glb
    write_glb(out_glb, j, bytes(app.b))
    print("glb rewritten:", out_glb, "UV islands packed into", atlas.width, "x", atlas.height)

    obj = os.path.join(work, a.car + "_unwrapped.obj")
    with open(obj, "w") as f:
        for v in np.concatenate(obj_v):
            f.write("v %.6f %.6f %.6f\n" % tuple(v))
        for t in np.concatenate(obj_vt):
            f.write("vt %.6f %.6f\n" % tuple(t))
        for tri in np.concatenate(obj_f):
            f.write("f %d/%d %d/%d %d/%d\n" % (tri[0] + 1, tri[0] + 1, tri[1] + 1, tri[1] + 1, tri[2] + 1, tri[2] + 1))

    if a.glb_only:
        return
    # SubCraft script: bake once, then isolate each channel's layers and export.
    lines = [
        'let obj = "%s";' % obj.replace("\\", "/"),
        'tool("project_new", #{ model_path: obj, discard_unsaved: true });',
        'tool("texture_set_update", #{ resolution: %d, all_texture_sets: true });' % a.bake_size,
        'tool("bake_mesh_maps", #{ size: %d });' % a.bake_size,
        'tool("layer_add", #{ type: "fill", name: "Black", fill: #{ base_color: "#000000", roughness: 1.0 } });',
    ]
    for ch, masks in CHANNELS:
        for m in masks:
            lines.append('{ let l = tool("layer_add", #{ type: "fill", name: "%s_%s", fill: #{ base_color: "#ffffff", roughness: 1.0 } });'
                         ' tool("apply_smart_mask", #{ layer: l.added.id, name: "%s" }); }' % (ch, m, m))
    allnames = [ch + "_" + m for ch, masks in CHANNELS for m in masks]
    for ch, masks in CHANNELS:
        for nm in allnames:
            lines.append('tool("layer_update", #{ layer: "%s", visible: %s });' % (nm, "true" if nm.startswith(ch + "_") else "false"))
        lines.append('tool("export_textures", #{ dir: "%s", format: "png" });' % (work + "/ch_" + ch))
    scr = os.path.join(work, "bake.rhai")
    open(scr, "w").write("\n".join(lines))
    r = subprocess.run([a.subcraft, "--script", scr], capture_output=True, text=True)
    print(r.stdout[-600:])
    if r.returncode != 0:
        sys.exit("SubCraft failed:\n" + r.stdout[-1500:] + r.stderr[-1500:])
    chans = []
    for ch, _ in CHANNELS:
        d = os.path.join(work, "ch_" + ch)
        f = [x for x in os.listdir(d) if x.endswith("BaseColor.png")][0]
        im = Image.open(os.path.join(d, f)).convert("L").resize((CELL, CELL), Image.LANCZOS)
        chans.append(im)
    cell = Image.merge("RGBA", chans)
    side = CELL * GRID
    at = Image.open(ATLAS).convert("RGBA") if os.path.exists(ATLAS) else Image.new("RGBA", (side, side), (0, 0, 0, 0))
    at.paste(cell, ((a.cell % GRID) * CELL, (a.cell // GRID) * CELL))
    at.save(ATLAS, optimize=True)
    cell.save(os.path.join(work, a.car + "_cell.png"))
    meta_path = os.path.join(CARS, a.car + ".json")
    meta = json.load(open(meta_path))
    meta["detail_cell"] = a.cell
    json.dump(meta, open(meta_path, "w"), separators=(",", ":"), sort_keys=True)
    print("atlas cell", a.cell, "written to", ATLAS)


if __name__ == "__main__":
    main()
