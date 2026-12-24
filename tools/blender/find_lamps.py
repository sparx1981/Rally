"""Writes assets/cars/lenses.json: where every lamp of every baked car is, how big and of what sort. scripts/car/showcase.gd puts
detailed glass there for photo mode and the car choice page. Run again after baking a car whose lamps have moved.

    python tools/blender/find_lamps.py        (a Python with bpy and numpy)
"""
import json
from collections import defaultdict
from pathlib import Path

import bpy
import numpy as np

CARS = Path(__file__).resolve().parents[2] / "assets" / "cars"
ROUND, SQUARE, REAR, STRIP, POD, ROUND_REAR = range(6)      # as in shaders/lamp_glass.gdshader


def lit_parts(path):
    """Connected patches of lamp material: middle, size along their own directions, number of triangles, whether flat, where they face, and which loose
    part they sit on ("" for the body itself)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    for o in bpy.data.objects:
        if o.type != "MESH" or "LOD" in o.name or o.name.startswith("Wheel"):
            continue
        lamp = [i for i, m in enumerate(o.data.materials) if m.name.startswith("Lamp")]
        M = np.array(o.matrix_world)
        P = np.array([v.co for v in o.data.vertices]) @ M[:3, :3].T + M[:3, 3]
        P = np.c_[P[:, 0], P[:, 2], -P[:, 1]]          # back from Blender's axes to the game's
        faces = [p for p in o.data.polygons if p.material_index in lamp]
        root = {}

        def top(a):
            while root.setdefault(a, a) != a:
                a = root[a]
            return a

        keys = [[tuple(np.round(P[v], 3)) for v in p.vertices] for p in faces]
        for k in keys:
            for a in k[1:]:
                root[top(a)] = top(k[0])
        parts = defaultdict(list)
        for p, k in zip(faces, keys):
            parts[top(k[0])].append(P[list(p.vertices)])
        for tris in parts.values():
            v = np.concatenate(tris)
            turned = [np.cross(t[1] - t[0], t[2] - t[0]) for t in tris]
            area = [np.linalg.norm(t) for t in turned]
            face = 1.0 if v[:, 2].mean() > 0 else -1.0
            # It faces the way its biggest triangle does, of those that look ahead (or back, at the tail).
            n = max(((a, tuple(t / a)) for t, a in zip(turned, area) if a > 0 and t[2] * face > 0.3 * a), default=(0, (0, 0, face)))[1]
            n = np.array(n)
            x = np.cross([0, 1, 0], n)
            x /= np.linalg.norm(x)
            own = np.array([x, np.cross(n, x), n])
            w = v @ own.T
            yield own.T @ ((w.min(0) + w.max(0)) / 2), np.ptp(w, 0), len(tris), np.linalg.norm(sum(turned)) > 0.9 * sum(area), n, o.name[4:] if o.name.startswith("Det_") else ""


def lenses(path):
    found = []
    for at, size, tris, flat, n, part in lit_parts(path):
        front = n[2] > 0
        half, out, sort = size[:2] / 2, 0.004, None
        if flat and tris == 20:                         # the bulb in a pressed bowl (Coachwork.reflector): the glass goes on its lip
            half, out, sort = half / 0.24, 0.024, ROUND
        elif flat and tris == 16 and front:              # the same in a concept car (concept_bodies.gd, _bowl)
            half, out, sort = half / 0.30, 0.006, ROUND
        elif flat and tris in (6, 16):
            sort = ROUND_REAR
        elif flat and tris == 34 and front:              # a pop-up lamp sits low in its pod: glass for the whole pod
            half, sort = half * [1.2, 1.55], SQUARE
            at = at + [0, 0.045, 0]
        elif flat:
            sort = SQUARE if front else REAR
        elif min(half) > 0.0095 and max(half) > 0.03:    # a bar of light
            sort = STRIP if front or min(half) < 0.025 else REAR
            out += size[2] / 2
        if sort is not None:
            found.append([*(at + n * out), *half, sort, *n, part])
    found.sort(key=lambda r: -r[3] * r[4])
    kept = []
    for r in found:
        over = [k for k in kept if k[8] * r[8] > 0 and abs(k[0] - r[0]) < k[3] and abs(k[1] - r[1]) < k[4] and abs(k[2] - r[2]) < 0.05]
        if over:                                        # a bulb or insert under a bigger glass, which has to clear it
            front = 1 if r[8] > 0 else -1
            over[0][2] = max(over[0][2] * front, r[2] * front) * front
        else:
            kept.append(r)
    nose = max((r[2] for r in kept if r[8] > 0), default=0.0)
    for r in kept:
        if r[5] == ROUND and r[2] < nose - 0.2:
            r[5] = POD
        if r[5] == REAR:
            r[2] -= 0.022                               # clear of the ribs and trim across the plain lens
    return [[round(float(v), 4) for v in r[:9]] + r[9:] for r in kept]


table = {p.stem: lenses(p) for p in sorted(CARS.glob("*.glb"))}
(CARS / "lenses.json").write_text("{\n" + ",\n".join(f'"{k}": {json.dumps(v)}' for k, v in table.items()) + "\n}\n")
print({k: len(v) for k, v in table.items()})
