"""Take the flat deck out of the closed cars (numpy only), so that you can see down into the cabin from outside.

    python3 tools/blender/open_cabin.py [--check]

The baked cars had the body's top panel and a dark slab running through the cabin at window height, with the seats, wheel and pedals
standing on it. This removes those props and cuts the opening that scripts/car/cabin.gd fills with a real tub when the car is loaded.
The roll cage, the window frames and the wipers stay. A second run finds nothing to do.
"""
import glob, json, os, re, struct, sys
from multiprocessing import Pool
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from flip_slabs import Glb, ROOT, to_srgb  # noqa: E402

CAGE, WIPER = np.array([0.678, 0.663, 0.616]), np.array([0.180, 0.165, 0.157])


def styles():
    text = open(os.path.join(ROOT, "scripts", "car", "car_model.gd"), encoding="utf-8").read()
    block = text[text.index("const STYLES := {"):]
    return {m[1]: json.loads(m[2]) for m in re.finditer(r'^\t"(\w+)": (\{.*\}),$', block[:block.index("\n}")], re.M)}


def plan(p):
    """The same sums as plan() in scripts/car/cabin.gd."""
    half, sill, axle, arch = p["W"] / 2, p["ride"] + p["low"], p["L"] / 2 - 0.8, p["wr"] + 0.075
    back = p["cab_r"] + 0.03
    low_arch = p["wr"] + arch + 0.03 < sill - 0.03
    return {"wide": half * 0.80, "slim": half * (0.80 if low_arch else 0.545), "sill": sill, "back": back,
            "front": min(p["cab_f"] - 0.02, axle - arch - 0.01), "mid": max(back, arch - axle + 0.01)}


def pieces(place):
    """Number the connected pieces of a triangle list by where the corners are."""
    parent, seen = [], {}

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    first = []
    for tri in np.round(place, 4):
        ids = []
        for corner in tri:
            key = corner.tobytes()
            if key not in seen:
                seen[key] = len(parent)
                parent.append(len(parent))
            ids.append(seen[key])
        for i in ids[1:]:
            parent[root(i)] = root(ids[0])
        first.append(ids[0])
    return np.array([root(i) for i in first])


def split(poly, axis, at, sign):
    """Cut a polygon (rows of attributes, position first) by a plane: the part beyond it, and the rest."""
    out, rest = [], []
    d = (poly[:, axis] - at) * sign
    for i in range(len(poly)):
        k = (i + 1) % len(poly)
        (out if d[i] > 0 else rest).append(poly[i])
        if (d[i] > 0) != (d[k] > 0) and abs(d[i] - d[k]) > 1e-9:
            cross = poly[i] + (poly[k] - poly[i]) * (d[i] / (d[i] - d[k]))
            out.append(cross)
            rest.append(cross)
    return np.array(out), np.array(rest)


def one_car(job):
    path, p = job
    glb = Glb(path)
    at = plan(p)
    shell = next(n["mesh"] for n in glb.doc["nodes"] if n.get("name") == "Shell")
    prims = glb.doc["meshes"][shell]["primitives"]
    data = []
    for prim in prims:
        names = list(prim["attributes"])
        columns = []
        for name in sorted(names, key=lambda n: n != "POSITION"):
            v = glb.view(prim["attributes"][name])
            top = 1.0 if v.dtype == np.float32 else float(np.iinfo(v.dtype).max)
            columns.append((name, v.shape[1], v.dtype, top, v.astype(float) / top))
        rows = np.concatenate([c[4] for c in columns], axis=1)
        data.append((prim, columns, rows[glb.view(prim["indices"])[:, 0].astype(int)].reshape(-1, 3, rows.shape[1])))
    place = np.concatenate([d[2][:, :, :3] for d in data])
    shade = []
    for _, columns, tris in data:
        k = sum(c[1] for c in columns[:[c[0] for c in columns].index("COLOR_0")])
        shade.append(to_srgb(tris[:, 0, k:k + 3]))
    shade = np.concatenate(shade)
    group = pieces(place)
    roof = at["sill"] + p["cab"]
    drop = np.zeros(len(place), bool)
    props = 0
    for g in np.unique(group):
        mine = group == g
        lo, hi = place[mine].reshape(-1, 3).min(0), place[mine].reshape(-1, 3).max(0)
        colour = shade[mine].mean(0)
        inside = (lo[1] > at["sill"] - 0.10 and hi[1] < roof + 0.02 and lo[2] > p["cab_r"] - 0.02 and hi[2] < p["cab_f"] + 0.02
                  and max(-lo[0], hi[0]) < p["W"] * 0.42 - 0.005)
        cage = np.abs(colour - CAGE).max() < 0.03 and np.linalg.norm(hi - lo) > 0.6
        wiper = np.abs(colour - WIPER).max() < 0.02 and hi[2] > p["cab_f"] - 0.10
        if inside and not cage and not wiper:
            drop |= mine
            props += 1
    start, cut = 0, 0.0
    fresh = []
    for prim, columns, tris in data:
        gone = drop[start:start + len(tris)]
        start += len(tris)
        kept = []
        for tri, out in zip(tris, gone):
            if out:
                continue
            q = tri[:, :3]
            n = np.cross(q[1] - q[0], q[2] - q[0])
            size = np.linalg.norm(n)
            # Nearly level, and not leaning forwards or back: that would be the foot of a raked windscreen.
            top = (size > 1e-9 and abs(n[1]) / size > 0.8 and abs(n[2]) / size < 0.2
                   and q[:, 1].min() > at["sill"] - 0.10 and q[:, 1].max() < at["sill"] + 0.25)
            shapes, lost = [tri], 0.0
            for wide, z0, z1 in ((at["wide"], at["mid"], at["front"]), (at["slim"], at["back"], at["mid"])) if top else ():
                left = []
                for shape in shapes:
                    for axis, where, sign in ((0, wide, 1), (0, -wide, -1), (2, z1, 1), (2, z0, -1)):
                        if len(shape) < 3:
                            break
                        beyond, shape = split(shape, axis, where, sign)
                        if len(beyond) >= 3:
                            left.append(beyond)
                    if len(shape) >= 3:
                        a = shape[:, :3]
                        lost += np.linalg.norm(np.cross(a[1:-1] - a[0], a[2:] - a[0]).sum(0)) / 2
                shapes = left
            cut += lost
            for shape in shapes if lost > 1e-6 else [tri]:
                kept += [np.array([shape[0], shape[i], shape[i + 1]]) for i in range(1, len(shape) - 1)]
        fresh.append(np.array(kept))
    if props == 0 and cut < 0.02:
        return os.path.basename(path), 0, 0.0
    if "--check" not in sys.argv:
        rebuild(glb, data, fresh)
    return os.path.basename(path), props, cut


def rebuild(glb, data, fresh):
    """Write the new triangles for the shell and pack the file again without the old ones."""
    doc = glb.doc
    accessors = [None] * len(doc["accessors"])
    for i, a in enumerate(doc["accessors"]):
        accessors[i] = glb.view(i).copy()
    for (prim, columns, _), tris in zip(data, fresh):
        rows = tris.reshape(-1, tris.shape[2])
        _, first, back = np.unique(np.round(rows, 6), axis=0, return_index=True, return_inverse=True)
        rows, k = rows[first], 0
        for name, width, kind, top, _ in columns:
            part = rows[:, k:k + width] * top
            k += width
            index = prim["attributes"][name]
            accessors[index] = part.astype(np.float32) if kind == np.float32 else np.clip(np.rint(part), 0, top).astype(kind)
            doc["accessors"][index]["count"] = len(rows)
            if name == "POSITION":
                doc["accessors"][index]["min"] = accessors[index].min(0).astype(float).tolist()
                doc["accessors"][index]["max"] = accessors[index].max(0).astype(float).tolist()
        spec = doc["accessors"][prim["indices"]]
        accessors[prim["indices"]] = back.reshape(-1, 1).astype(np.uint16 if len(rows) < 65535 else np.uint32)
        spec["componentType"], spec["count"] = 5123 if len(rows) < 65535 else 5125, len(back)
    body, views = b"", []
    for i, a in enumerate(doc["accessors"]):
        target = doc["bufferViews"][a["bufferView"]].get("target")
        raw = accessors[i].tobytes()
        a["bufferView"] = len(views)
        a.pop("byteOffset", None)
        views.append({"buffer": 0, "byteOffset": len(body), "byteLength": len(raw)} | ({"target": target} if target else {}))
        body += raw + b"\0" * (-len(raw) % 4)
    doc["bufferViews"] = views
    doc["buffers"] = [{"byteLength": len(body)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(glb.path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(body)))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(body), 0x004E4942) + body)


def main():
    table, jobs = styles(), []
    for path in sorted(glob.glob(os.path.join(ROOT, "assets", "cars", "*.glb"))):
        style = json.load(open(path[:-4] + ".json"))["style"]
        if style in table and style != "buggy":
            jobs.append((path, table[style]))
    total = 0
    with Pool() as pool:
        for name, props, cut in pool.imap(one_car, jobs):
            total += props > 0 or cut > 0
            print("%-18s %3d props, %.2f m2 of deck" % (name, props, cut))
    print("%d of %d cars %s" % (total, len(jobs), "still have a deck" if "--check" in sys.argv else "opened"))
    return total


if __name__ == "__main__":
    sys.exit(1 if main() and "--check" in sys.argv else 0)
