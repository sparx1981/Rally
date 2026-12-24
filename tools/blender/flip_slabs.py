"""Turn over the panels that were baked with their bare card side up (numpy only).

    python3 tools/blender/flip_slabs.py [--check]

PaperKit's slab() prints one face and leaves the other as raw card. The wing planes of most cars were built with the printed face
down, so from the chase camera a black or red wing looked beige. For every such pair of faces this swaps the printed colour and its
livery role. Where the two faces have different materials it swaps their places instead, so that the material moves as well. The
baked wear and shading stay where they were, and nothing else in the glb changes. A second run finds nothing to do.
"""
import glob, json, os, struct, sys
from multiprocessing import Pool
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
KRAFT = np.array([0.91, 0.827, 0.675])
SIZES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 0) ** (1 / 2.4) - 0.055)


class Glb:
    def __init__(self, path):
        self.path = path
        self.raw = bytearray(open(path, "rb").read())
        size = struct.unpack_from("<I", self.raw, 12)[0]
        self.json_size = size
        self.doc = json.loads(self.raw[20:20 + size])
        self.start = 20 + size + 8

    def view(self, index):
        """A writable window straight onto the file's own bytes."""
        a = self.doc["accessors"][index]
        v = self.doc["bufferViews"][a["bufferView"]]
        kind, n = SIZES[a["componentType"]], WIDTH[a["type"]]
        if v.get("byteStride", kind().nbytes * n) != kind().nbytes * n:
            raise SystemExit("%s: interleaved data is not supported" % self.path)
        out = np.frombuffer(self.raw, kind, a["count"] * n, self.start + v.get("byteOffset", 0) + a.get("byteOffset", 0))
        return out.reshape(-1, n)

    def save(self):
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        body = bytes(self.raw[20 + self.json_size:])
        with open(self.path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 20 + len(text) + len(body)))
            f.write(struct.pack("<II", len(text), 0x4E4F534A) + text + body)


def faces(glb, mesh):
    """Flat faces of a mesh as (primitive, vertex numbers, triangle numbers, normal, colour): triangles that share corners."""
    found = []
    for number, prim in enumerate(mesh["primitives"]):
        at = prim["attributes"]
        if "COLOR_0" not in at or "indices" not in prim:
            continue
        colour = glb.view(at["COLOR_0"])
        scale = 1.0 if colour.dtype == np.float32 else float(np.iinfo(colour.dtype).max)
        normal = glb.view(at["NORMAL"])
        tris = glb.view(prim["indices"]).reshape(-1, 3)
        parent = list(range(len(colour)))

        def root(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        for t in tris:
            parent[root(t[1])] = root(t[0])
            parent[root(t[2])] = root(t[0])
        place = glb.view(at["POSITION"])
        seen = {}
        for i in np.unique(tris):   # the unwrap split some faces along their diagonal: join them again by where they are
            key = place[i].tobytes() + normal[i].tobytes() + colour[i, :3].tobytes()
            parent[root(i)] = root(seen.setdefault(key, i))
        groups = {}
        for k, t in enumerate(tris):
            groups.setdefault(root(t[0]), []).append(k)
        for ks in groups.values():
            verts = np.unique(tris[ks])
            q = place[tris[ks]].astype(float)   # the shape decides what is flat: a few corners carry smoothed normals
            n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
            if np.linalg.norm(n, axis=1).min() < 1e-9:
                continue
            n /= np.linalg.norm(n, axis=1)[:, None]
            corners = len(np.unique(place[verts], axis=0))
            if corners in (3, 4) and np.ptp(n, axis=0).max() < 0.02:   # 3: the other half was hidden and has been taken out
                found.append((number, verts, ks, n[0], colour[verts[0], :3] / scale))
    return found


def pairs(glb, mesh):
    all_faces = faces(glb, mesh)
    prims = mesh["primitives"]
    place = lambda f: glb.view(prims[f[0]]["attributes"]["POSITION"])[f[1]].astype(float)
    ups = [f for f in all_faces if f[3][1] > 0.75]
    for down in (f for f in all_faces if f[3][1] < -0.75):
        here = place(down)
        card = to_srgb(down[4]) * 0.55 + KRAFT * 0.45
        for up in ups:
            if np.abs(to_srgb(up[4]) - card).max() > 0.02 or np.abs(up[3] + down[3]).max() > 0.02:
                continue
            if np.abs(up[4] - down[4]).max() < 0.004 or len(np.unique(place(up), axis=0)) != 4:
                continue   # the same on both sides: nothing to turn over
            gap = np.linalg.norm(here[:, None] - place(up)[None], axis=2)
            match = gap.argmin(axis=1)
            thick = gap.min(axis=1)
            if len(set(match)) >= 3 and thick.max() < 0.08 and np.ptp(thick) < 0.002:
                yield down, up, match
                break


def turn_over(glb, mesh, down, up, match):
    prims = mesh["primitives"]
    a, b = prims[down[0]], prims[up[0]]
    va, vb = down[1], up[1][match]
    if down[0] == up[0]:
        colour = glb.view(a["attributes"]["COLOR_0"])
        paint, card = colour[va[0], :3].copy(), colour[vb[0], :3].copy()
        colour[up[1], :3], colour[va, :3] = paint, card
        if "TEXCOORD_1" in a["attributes"]:
            role = glb.view(a["attributes"]["TEXCOORD_1"])
            paint, card = role[va[0]].copy(), role[vb[0]].copy()
            role[up[1]], role[va] = paint, card
        return
    if len(va) != 4 or len(up[1]) != 4:
        raise SystemExit("%s: half a panel in another material" % glb.path)
    shade_a, shade_b = glb.view(a["attributes"]["COLOR_0"]), glb.view(b["attributes"]["COLOR_0"])
    keep = shade_a[va, 3].copy()
    shade_a[va, 3] = shade_b[vb, 3]
    shade_b[vb, 3] = keep
    for name in ("POSITION", "NORMAL", "TEXCOORD_0"):
        if name in a["attributes"] and name in b["attributes"]:
            x, y = glb.view(a["attributes"][name]), glb.view(b["attributes"][name])
            keep = x[va].copy()
            x[va] = y[vb]
            y[vb] = keep
    for prim, face in ((a, down), (b, up)):
        tris = glb.view(prim["indices"]).reshape(-1, 3)
        for k in face[2]:
            tris[k] = tris[k][::-1].copy()
        spec = glb.doc["accessors"][prim["attributes"]["POSITION"]]
        where = glb.view(prim["attributes"]["POSITION"])
        spec["min"], spec["max"] = where.min(axis=0).astype(float).tolist(), where.max(axis=0).astype(float).tolist()


def one_car(path):
    glb = Glb(path)
    names = {n["mesh"]: n["name"] for n in glb.doc["nodes"] if "mesh" in n}
    done = []
    for number, mesh in enumerate(glb.doc["meshes"]):
        for down, up, match in list(pairs(glb, mesh)):
            done.append(names.get(number, "?"))
            if "--check" not in sys.argv:
                turn_over(glb, mesh, down, up, match)
    if done and "--check" not in sys.argv:
        glb.save()
    return os.path.basename(path), done


def main():
    check = "--check" in sys.argv
    total = 0
    with Pool() as pool:
        for name, done in pool.imap(one_car, sorted(glob.glob(os.path.join(ROOT, "assets", "cars", "*.glb")))):
            total += len(done)
            if done:
                print(name, done)
    print("%d panels %s" % (total, "are card side up" if check else "turned over"))
    return total


if __name__ == "__main__":
    sys.exit(1 if main() and "--check" in sys.argv else 0)
