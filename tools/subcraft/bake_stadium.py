"""Bake Blender grandstand and crowd meshes with SubCraft and pack the finish into GLB.

Run make_props.py into a scratch source directory first. Pass SubCraft.exe, the
source directory and an unused scratch directory. The game reads the resulting
paint and occlusion through its existing prop shader.
"""
import argparse
import os
from pathlib import Path
import subprocess
import time

import numpy as np

from bake_car_palettes import append, array, load_glb, save_glb
from bake_fleet_finish import baked_image, hidden_window


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("subcraft", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("scratch", type=Path)
    options = parser.parse_args()
    scratch = options.scratch.resolve()
    scratch.mkdir(parents=True, exist_ok=False)
    names = ("grandstand", "stadium_row_0", "stadium_row_1", "stadium_row_2")
    assets = [load_glb(options.source / f"{name}.glb") for name in names]
    samples = []
    count = 0
    obj = scratch / "stadium.obj"
    with obj.open("w") as out:
        for slot, (doc, binary) in enumerate(assets):
            for mesh in doc["meshes"]:
                for part in mesh["primitives"]:
                    attrs = part["attributes"]
                    pos = array(doc, binary, attrs["POSITION"])
                    uv = array(doc, binary, attrs["TEXCOORD_0"])
                    uv = (uv + [slot % 2, slot // 2]) * .5
                    indices = array(doc, binary, part["indices"]).astype(np.int64).reshape(-1, 3)
                    np.savetxt(out, pos + [slot * 20, 0, 0], fmt="v %.6f %.6f %.6f")
                    np.savetxt(out, uv * [1, -1] + [0, 1], fmt="vt %.7f %.7f")
                    faces = np.repeat(indices + count + 1, 2, axis=1)
                    np.savetxt(out, faces, fmt="f %d/%d %d/%d %d/%d")
                    count += len(pos)
                    samples.append((slot, attrs, uv, indices))
    command = [str(options.subcraft.resolve()), str(obj), "--bake-low",
               "--bake-size", "2048", "--disable-version-checking", "--autosave-interval", "1"]
    process = subprocess.Popen(command, env=dict(os.environ, SUBCRAFT_DATA=str(scratch)),
                               creationflags=subprocess.CREATE_NO_WINDOW, startupinfo=hidden_window())
    try:
        for _ in range(180):
            time.sleep(2)
            image = baked_image(scratch)
            if image is not None:
                break
            if process.poll() is not None:
                raise RuntimeError("SubCraft exited before saving the baked maps")
        else:
            raise RuntimeError("SubCraft stadium bake timed out")
    finally:
        process.terminate()
        process.wait()
    image.save(scratch / "stadium-subcraft.png")
    maps = np.asarray(image)[:, :, :2].astype(np.float32) / 255
    height, width = maps.shape[:2]
    for slot, attrs, uv, indices in samples:
        doc, binary = assets[slot]
        color_id = attrs["COLOR_0"]
        original = array(doc, binary, color_id)
        colors = original.astype(np.float32)
        if doc["accessors"][color_id].get("normalized"):
            colors /= np.iinfo(original.dtype).max
        # Sample inside each UV island to keep texture padding off the corners.
        corners = uv[indices]
        inside = corners * .88 + corners.mean(axis=1, keepdims=True) * .12
        x = np.clip((inside[..., 0] * width).astype(int), 0, width - 1)
        y = np.clip((inside[..., 1] * height).astype(int), 0, height - 1)
        ao, curvature = maps[y, x].reshape(-1, 2).T
        accum = np.zeros((len(colors), 2), dtype=np.float32)
        hits = np.zeros(len(colors), dtype=np.float32)
        np.add.at(accum, indices.ravel(), np.stack([ao, curvature], axis=1))
        np.add.at(hits, indices.ravel(), 1)
        ao, curvature = (accum / np.maximum(hits[:, None], 1)).T
        colors[:, :3] *= (.91 + curvature * .12 + ao * .04)[:, None]
        colors[:, 3] = np.minimum(colors[:, 3], .66 + ao * .34)
        attrs["COLOR_0"] = append(doc, binary, np.clip(colors, 0, 1), "VEC4")
    target = Path(__file__).resolve().parents[2] / "assets" / "props"
    for name, (doc, binary) in zip(names, assets, strict=True):
        save_glb(target / f"{name}.glb", doc, binary)
        print(f"Baked {name} with SubCraft AO and curvature")


if __name__ == "__main__":
    main()
