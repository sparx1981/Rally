"""Shades the five concept bodies: how open each corner is to the sky, and how high it sits, for the wear and mud the car shader draws.

    python3 tools/blender/concept_shading.py <optimised cars> <out>       (needs `pip install bpy`; run after optimize_cars.py)

The rounded bodies have no flat panels worth unwrapping, so each car's square in the two shared atlases is a plain ramp instead of a
picture: across is height above the ground, down is openness. The mesh then only has to say where on the ramp each corner belongs,
which stays sharp at any distance. Writes the cars to <out> and the ramps into assets/cars/fleet_finish.png and detail_atlas.png.
"""
import json
import math
import shutil
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image

CARS = {"apex": 31, "halo": 32, "aurelia": 33, "relay": 34, "wedge": 35}
TALLEST = 1.55      # height at the right-hand end of the ramp, metres
REACH = 0.55        # how far away something can be and still shade a corner
ASSETS = Path(__file__).resolve().parents[2] / "assets/cars"


def directions(count):
    """Evenly spread over the upper half round +Z, denser near the pole as light is."""
    out = []
    for k in range(count):
        z = math.sqrt(1.0 - (k + 0.5) / count)
        a = k * math.pi * (3.0 - math.sqrt(5.0))
        out.append(Vector((math.cos(a) * math.sqrt(1.0 - z * z), math.sin(a) * math.sqrt(1.0 - z * z), z)))
    return out


RAYS = directions(40)


def soup(objects):
    points, faces = [], []
    for o in objects:
        base = len(points)
        points += [o.matrix_world @ v.co for v in o.data.vertices]
        faces += [[base + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(points, faces)


def openness(tree, at, normal):
    turn = Vector((0, 0, 1)).rotation_difference(normal)
    start = at + normal * 0.012
    hit = 0.0
    for ray in RAYS:
        distance = tree.ray_cast(start, turn @ ray, REACH)[3]
        if distance is not None:
            hit += 1.0 - 0.6 * distance / REACH
    return 1.0 - hit / len(RAYS)


def shade(path, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    solid = [o for o in meshes if o.name in ("Shell", "Det_bf", "Det_br", "Wheel_0", "Wheel_1", "Wheel_2", "Wheel_3")]
    tree = soup(solid)
    wheel_tree = soup([o for o in meshes if o.name == "Wheel_0"])
    done = set()
    for o in meshes:
        if o.name == "Glazing" or o.data.name in done:
            continue
        done.add(o.data.name)
        me = o.data
        wheel = o.name.startswith("Wheel")
        layer = me.uv_layers.new(name="UVMap")
        spin = o.matrix_world.to_3x3()
        known = {}
        centre = sum((v.co for v in me.vertices), Vector()) / len(me.vertices)
        rim = max((v.co - centre).length for v in me.vertices)
        for loop in me.loops:
            normal = (spin @ loop.normal).normalized() if loop.normal.length > 0.5 else Vector((0, 0, 1))
            key = (loop.vertex_index, round(normal.x, 2), round(normal.y, 2), round(normal.z, 2))
            if key not in known:
                spot = me.vertices[loop.vertex_index].co
                at = o.matrix_world @ spot
                open_ = openness(wheel_tree if wheel else tree, at, normal)
                # A wheel turns, so it is dirty by its distance from the hub and not by its height.
                height = 0.75 - 0.6 * (spot - centre).length / rim if wheel else at.z / TALLEST
                known[key] = (min(max(height, 0.0), 1.0), min(max(open_, 0.0), 1.0))
            layer.data[loop.index].uv = known[key]
    bpy.ops.export_scene.gltf(filepath=str(out / path.name), export_format="GLB", export_vertex_color="ACTIVE", export_tangents=False,
        export_normals=True, export_texcoords=True, export_cameras=False, export_lights=False, export_apply=False, export_yup=True,
        export_image_format="NONE", export_materials="EXPORT", use_selection=False)
    meta = json.loads(path.with_suffix(".json").read_text())
    meta["detail_cell"] = CARS[path.stem]
    (out / (path.stem + ".json")).write_text(json.dumps(meta, separators=(",", ":"), sort_keys=True))
    print(path.stem, "shaded")


def ramps():
    # glTF counts V from the top, Blender from the bottom: open corners are at the top row of the picture.
    height, shut = np.meshgrid(np.linspace(0, 1, 512), np.linspace(0, 1, 512))
    open_ = 1.0 - shut
    low = np.clip(1.0 - height * TALLEST / 0.62, 0, 1)
    finish = np.stack([np.clip(open_ * 1.15, 0, 1), np.full_like(open_, 0.5), np.clip(height * 1.5, 0, 1)], 2)
    detail = np.stack([np.zeros_like(open_), low ** 0.8 * (0.62 + 0.38 * shut), np.clip(shut * 0.9 + 0.08, 0, 1), np.zeros_like(open_)], 2)
    for name, mode, tile in (("fleet_finish.png", "RGB", finish), ("detail_atlas.png", "RGBA", detail)):
        sheet = Image.open(ASSETS / name).convert(mode)
        for cell in CARS.values():
            sheet.paste(Image.fromarray(np.uint8(tile * 255), mode), (512 * (cell % 8), 512 * (cell // 8)))
        sheet.save(ASSETS / name, optimize=True)


if __name__ == "__main__":
    source, target = Path(sys.argv[1]), Path(sys.argv[2])
    target.mkdir(parents=True, exist_ok=True)
    wanted = [c for c in sys.argv[3].split(",") if c] if len(sys.argv) > 3 else list(CARS)
    for car in wanted:
        shade(source / (car + ".glb"), target)
    if "--ramps" in sys.argv:
        ramps()
