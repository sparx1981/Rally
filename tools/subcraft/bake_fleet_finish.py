"""Bake fleet AO, curvature and height in SubCraft. Usage: script SubCraft.exe scratch_dir."""
import argparse
import json
import os
import struct
import subprocess
import time
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image
from bake_car_palettes import array, load_glb


def export_batch(cars, filename):
    count = 0
    with filename.open("w") as out:
        for slot, car in enumerate(cars):
            doc, binary = load_glb(car)
            for node in doc["nodes"]:
                name = node.get("name", "")
                if name != "Shell" and not name.startswith("Det_") and name != "Wheel_0" and not name.startswith("Flap_"):
                    continue
                if "mesh" not in node:
                    continue
                for prim in doc["meshes"][node["mesh"]]["primitives"]:
                    attrs = prim["attributes"]
                    if "TEXCOORD_0" not in attrs:
                        continue
                    pos = array(doc, binary, attrs["POSITION"])
                    offset = np.array(node.get("translation", [0, 0, 0]))
                    pos += offset + [slot * 7, 0, 0]
                    uv = array(doc, binary, attrs["TEXCOORD_0"])
                    uv[:, 0] = (slot % 2 + uv[:, 0]) / 2
                    uv[:, 1] = 1 - (slot // 2 + uv[:, 1]) / 2
                    faces = array(doc, binary, prim["indices"]).astype(np.int64).reshape(-1, 3) + count + 1
                    np.savetxt(out, pos, fmt="v %.6f %.6f %.6f")
                    np.savetxt(out, uv, fmt="vt %.7f %.7f")
                    np.savetxt(out, np.repeat(faces, 2, axis=1), fmt="f %d/%d %d/%d %d/%d")
                    count += len(pos)


def channel(project, entry, component):
    data = project.read(entry)
    w, h, channels = struct.unpack_from("<IIB", data, 8)
    fill = struct.unpack_from("<4f", data, 17)
    pixels = np.full((h, w), fill[component], dtype=np.float32)
    offset = 37
    for _ in range(struct.unpack_from("<I", data, 33)[0]):
        index = struct.unpack_from("<I", data, offset)[0]
        tile = np.frombuffer(data, dtype="<f2", count=4096 * channels, offset=offset+4)
        y, x = divmod(index, w // 64)
        pixels[y*64:y*64+64, x*64:x*64+64] = tile.reshape(64, 64, channels)[:, :, component]
        offset += 4 + 8192 * channels
    return np.rint(pixels.clip(0, 1) * 255).astype("uint8")


def baked_image(state):
    for save in sorted(state.glob("recovery/*/*.subcraft"), reverse=True):
        try:
            with zipfile.ZipFile(save) as project:
                layers = json.loads(project.read("document.json"))["texture_sets"][0]["mesh_maps"]
                maps = {m["kind"]: m["raster"] for m in layers}
                if {"ambient_occlusion", "curvature", "position"} <= maps.keys():
                    return Image.fromarray(np.stack([channel(project, maps[k], c) for k, c in
                        [("ambient_occlusion", 0), ("curvature", 0), ("position", 1)]], axis=2))
        except (zipfile.BadZipFile, FileNotFoundError):
            continue


def main():
    args = argparse.ArgumentParser()
    args.add_argument("subcraft", type=Path)
    args.add_argument("scratch", type=Path)
    opts = args.parse_args()
    opts.scratch.mkdir(parents=True, exist_ok=True)
    folder = Path(__file__).resolve().parents[2] / "assets/cars"
    cars = sorted((json.loads(p.read_text())["detail_cell"], p.with_suffix(".glb")) for p in folder.glob("*.json") if p.with_suffix(".glb").exists())
    atlas = Image.new("RGB", (4096, 4096), (255, 128, 128))
    for index in range(0, len(cars), 4):
        batch = cars[index:index+4]
        obj = opts.scratch / f"batch-{index}.obj"
        state = opts.scratch / f"state-{index}"
        image = baked_image(state)
        if image is None:
            export_batch([p for _, p in batch], obj)
            proc = subprocess.Popen([str(opts.subcraft.resolve()), str(obj.resolve()), "--bake-low", "--bake-size", "1024",
                "--disable-version-checking", "--autosave-interval", "1"], env=dict(os.environ, SUBCRAFT_DATA=str(state.resolve())),
                creationflags=subprocess.CREATE_NO_WINDOW, startupinfo=hidden_window())
            try:
                for _ in range(150):
                    time.sleep(2)
                    image = baked_image(state)
                    if image is not None:
                        break
                    if proc.poll() is not None:
                        raise RuntimeError(f"SubCraft exited during {obj}")
            finally:
                proc.terminate()
                proc.wait()
        if image is None or image.size != (1024, 1024):
            raise RuntimeError(f"Incomplete bake for {obj}")
        for slot, (cell, path) in enumerate(batch):
            x, y = 512*(slot%2), 512*(slot//2)
            tile = image.crop((x, y, x+512, y+512))
            if tile.getextrema()[1][1] - tile.getextrema()[1][0] < 10:
                raise RuntimeError(f"Empty curvature for {path}")
            atlas.paste(tile, (512*(cell%8), 512*(cell//8)))
        print("Baked", [p.stem for _, p in batch], flush=True)
    atlas.save(folder / "fleet_finish.png")


def hidden_window():
    flags = subprocess.STARTUPINFO()
    flags.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    flags.wShowWindow = 0
    return flags


if __name__ == "__main__":
    main()
