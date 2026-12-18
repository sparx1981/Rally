"""Tiny GLB reader (numpy only) used by the car pipeline for stats and colour checks."""
import json, struct
import numpy as np

_CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load(path):
    d = open(path, "rb").read()
    jl = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", d[off:off + 4])[0]
    binb = d[off + 8:off + 8 + bl]
    return j, binb


def accessor(j, binb, i):
    a = j["accessors"][i]
    bv = j["bufferViews"][a["bufferView"]]
    n = _N[a["type"]]
    dt = np.dtype(_CT[a["componentType"]])
    stride = bv.get("byteStride", n * dt.itemsize)
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    raw = np.frombuffer(binb, dtype=np.uint8, count=stride * a["count"], offset=start) if stride != n * dt.itemsize else None
    if raw is None:
        arr = np.frombuffer(binb, dtype=dt, count=a["count"] * n, offset=start).reshape(a["count"], n)
    else:
        arr = np.stack([np.frombuffer(raw[k * stride:k * stride + n * dt.itemsize].tobytes(), dtype=dt) for k in range(a["count"])])
    if a.get("normalized"):
        arr = arr.astype(np.float32) / np.iinfo(dt).max
    return arr


def stats(path):
    """Return (triangles, vertices, unique_mesh_count) counting every node instance of a mesh."""
    j, binb = load(path)
    tri_per_mesh, vert_per_mesh = [], []
    for m in j["meshes"]:
        t = v = 0
        for p in m["primitives"]:
            cnt = j["accessors"][p["indices"]]["count"] if "indices" in p else j["accessors"][p["attributes"]["POSITION"]]["count"]
            t += cnt // 3
            v += j["accessors"][p["attributes"]["POSITION"]]["count"]
        tri_per_mesh.append(t)
        vert_per_mesh.append(v)
    inst = [0] * len(j["meshes"])
    for n in j["nodes"]:
        if "mesh" in n and "LOD" not in n.get("name", ""):   # distance meshes are extra, not part of the car's own count
            inst[n["mesh"]] += 1
    return sum(t * c for t, c in zip(tri_per_mesh, inst)), sum(v * c for v, c in zip(vert_per_mesh, inst)), len(j["meshes"])
