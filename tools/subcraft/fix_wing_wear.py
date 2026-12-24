#!/usr/bin/env python3
"""Keep the wear on spoilers to their edges (numpy and pillow only).

    python3 tools/subcraft/fix_wing_wear.py

SubCraft's Corner Wear mask takes a thin panel for one long edge, so the bake covered whole spoilers in bare primer, with hard
patches where the mask had gaps. For every flat face of a rear spoiler (planes, flaps and end plates) this fades the red channel of
assets/cars/detail_atlas.png out over the 4 cm next to the panel's outline, and leaves a trace of the dust and scratches: on a panel
this smooth, seen from right behind, their soft patches passed for clouds mirrored in the paint. The mud and the rest of each car
stay as they are. Run it after build_car_detail.py has baked a car. Faces that are right already are left alone, so running it twice is harmless.
"""
import glob, json, os, sys
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
from flip_slabs import Glb

ATLAS = os.path.join(ROOT, "assets", "cars", "detail_atlas.png")
CELL, GRID = 512, 8      # keep in step with build_car_detail.py
EDGE = 0.04              # metres of wear along the outline
TRACE = 0.15             # what is left of the dust and the scratches
THIN = 0.08              # the two sides of a panel are no further apart than this


def outline(points):
    """Corners of the convex hull of flat points, in order."""
    def turn(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    pts = sorted(set(map(tuple, np.round(points, 5).tolist())))
    half = []
    for run in (pts, pts[::-1]):
        chain = []
        for p in run:
            while len(chain) > 1 and turn(chain[-2], chain[-1], p) <= 0:
                chain.pop()
            chain.append(p)
        half += chain[:-1]
    return np.array(half)


def wing_faces(glb):
    """Flat faces of the spoiler as (triangles in metres, the same in detail UV, normal)."""
    for node in glb.doc["nodes"]:
        name = node.get("name", "")
        flap = name.startswith("Flap_")
        if "mesh" not in node or not (flap or name == "Shell"):
            continue
        place, uv = [], []
        for prim in glb.doc["meshes"][node["mesh"]]["primitives"]:
            at = prim["attributes"]
            if "TEXCOORD_0" in at:
                tris = glb.view(prim["indices"]).reshape(-1, 3)
                place.append(glb.view(at["POSITION"]).astype(float)[tris])
                uv.append(glb.view(at["TEXCOORD_0"]).astype(float)[tris])
        place, uv = np.concatenate(place), np.concatenate(uv)
        cross = np.cross(place[:, 1] - place[:, 0], place[:, 2] - place[:, 0])
        size = np.linalg.norm(cross, axis=1)
        fine = size > 1e-7
        place, uv, normal = place[fine], uv[fine], cross[fine] / size[fine, None]
        depth = (normal * place[:, 0]).sum(axis=1)
        middle = place.mean(axis=1)
        if flap:
            wanted = np.ones(len(place), bool)
        else:
            tail = place[:, :, 2].min() + 1.15     # the wing hangs over the last metre of the car
            wanted = (middle[:, 2] < tail) & (middle[:, 1] > 0.85) & ((abs(normal[:, 1]) > 0.75) | (abs(normal[:, 0]) > 0.95))
        done = np.zeros(len(place), bool)
        for k in np.nonzero(wanted)[0]:
            if done[k]:
                continue
            same = wanted & (normal @ normal[k] > 0.9995) & (abs(depth - depth[k]) < 0.002)
            # Parts that lie in one plane but do not touch are separate panels.
            corners = {tuple(p) for p in np.round(place[k], 4)}
            group = np.zeros(len(place), bool)
            group[k] = True
            grown = True
            while grown:
                grown = False
                for i in np.nonzero(same & ~group)[0]:
                    mine = {tuple(p) for p in np.round(place[i], 4)}
                    if mine & corners:
                        corners |= mine
                        group[i] = grown = True
            done |= group
            area = np.linalg.norm(np.cross(place[group][:, 1] - place[group][:, 0], place[group][:, 2] - place[group][:, 0]), axis=1).sum() / 2
            span = np.ptp(place[group].reshape(-1, 3), axis=0)
            if not flap:
                back = (normal @ normal[k] < -0.99) & (abs(depth + depth[k]) < THIN) & (abs(middle - place[group].reshape(-1, 3).mean(axis=0)).max(axis=1) < 0.5)
                plane = abs(normal[k, 0]) < 0.1 and span[0] > 1.4   # wider than the parcel shelf and roof rack, and no cage brace
                plate = abs(normal[k, 0]) > 0.95 and area > 0.04 and span[2] > 0.3   # not the struts
                if not back.any() or not (plane or plate):
                    continue
            yield place[group], uv[group], normal[k]


def fade(atlas, cell, place, uv, normal):
    side = np.cross(normal, [0.0, 0.0, 1.0] if abs(normal[2]) < 0.9 else [1.0, 0.0, 0.0])
    side /= np.linalg.norm(side)
    axes = np.stack([side, np.cross(normal, side)], axis=1)
    ring = outline(place.reshape(-1, 3) @ axes)
    if np.ptp(ring, axis=0).min() < 2 * EDGE:
        return 0   # the cut edge of a panel: worn all over is right
    ends = np.roll(ring, -1, axis=0)
    left, top = (cell % GRID) * CELL, (cell // GRID) * CELL
    texel = {}
    for tri, flat in zip(place @ axes, uv * CELL):
        base = np.stack([flat[1] - flat[0], flat[2] - flat[0]], axis=1)
        if abs(np.linalg.det(base)) < 1e-6:
            continue
        lo, hi = np.floor(flat.min(axis=0)).astype(int) - 1, np.ceil(flat.max(axis=0)).astype(int) + 1
        gx, gy = np.meshgrid(np.arange(max(lo[0], 0), min(hi[0], CELL)), np.arange(max(lo[1], 0), min(hi[1], CELL)))
        spots = np.stack([gx.ravel() + 0.5, gy.ravel() + 0.5], axis=1)
        w = (spots - flat[0]) @ np.linalg.inv(base).T
        inside = np.minimum(np.minimum(w[:, 0], w[:, 1]), 1.0 - w.sum(axis=1))
        reach = 1.0 / np.sqrt(abs(np.linalg.det(base)))   # about one texel beyond the outline, which filtering also reads
        for (x, y), (p, q), ok in zip(spots, w, inside > -reach):
            if ok:
                texel[int(x), int(y)] = tri[0] + p * (tri[1] - tri[0]) + q * (tri[2] - tri[0])
    if not texel:
        return 0
    values = np.array([atlas[top + y, left + x, 0] for x, y in texel], float)
    if values.mean() < 0.5 * 255:
        return 0
    where = np.array(list(texel.values()))
    along = ends - ring
    t = np.clip(((where[:, None] - ring) * along).sum(axis=2) / (along ** 2).sum(axis=1), 0, 1)
    gap = np.linalg.norm(where[:, None] - (ring + t[..., None] * along), axis=2).min(axis=1)
    keep = np.clip(1.0 - gap / EDGE, 0.0, 1.0)
    for (x, y), v, k in zip(texel, values, keep):
        spot = atlas[top + y, left + x]
        spot[0] = int(round(v * k))
        spot[2], spot[3] = int(round(spot[2] * TRACE)), int(round(spot[3] * TRACE))
    return len(texel)


def main():
    atlas = np.array(Image.open(ATLAS))
    for path in sorted(glob.glob(os.path.join(ROOT, "assets", "cars", "*.glb"))):
        meta = json.load(open(path[:-4] + ".json"))
        cell = meta.get("detail_cell", -1)
        if cell < 0 or not (meta.get("flaps") or meta["style"].startswith("concept_")):   # every other car with a spoiler has a flap
            continue
        glb = Glb(path)
        sizes = [fade(atlas, cell, *face) for face in wing_faces(glb)]
        if any(sizes):
            print("%-12s %d faces, %d texels" % (os.path.basename(path)[:-4], sum(s > 0 for s in sizes), sum(sizes)))
    Image.fromarray(atlas).save(ATLAS, optimize=True)


if __name__ == "__main__":
    main()
