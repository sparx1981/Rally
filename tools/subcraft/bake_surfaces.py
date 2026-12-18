"""Bake the shared tunnel lining, cockpit laminate, fine tarmac and gravel tiles."""
import argparse
import os
from pathlib import Path
import subprocess
import time

import numpy as np
from PIL import Image

from bake_fleet_finish import baked_image, hidden_window


def swatches(slot, size):
    u, v = np.meshgrid(np.linspace(0, 1, size), np.linspace(0, 1, size))
    tau = 2 * np.pi
    if slot == 0:
        # Formed lining board with shallow recessed joints and ties.
        seam = np.exp(-np.square(np.sin(np.pi * u) / .019))
        seam += np.exp(-np.square(np.sin(np.pi * v * 2) / .035))
        ties = np.exp(-(np.square(np.sin(np.pi * (u - .18) * 2))
                        + np.square(np.sin(np.pi * (v - .25) * 2))) * 160)
        return .11 - seam * .035 - ties * .032 + .002 * np.sin(tau * u * 19) * np.cos(tau * v * 27)
    if slot == 1:
        # Fine pressed weave with alternating fibre direction at each crossing.
        warp = np.sin(tau * u * 22)
        weft = np.sin(tau * v * 22)
        return .05 + .0025 * (warp * weft + .45 * np.cos(tau * u * 44))
    if slot == 3:
        # Small rounded chips with flatter, widely spaced pockets between stones.
        rng = np.random.default_rng(3157)
        height = np.full_like(u, .065)
        for y in range(13):
            for x in range(15):
                cx = (x + rng.uniform(.05, .95)) / 15
                cy = (y + rng.uniform(.05, .95)) / 13
                dx = (u - cx + .5) % 1 - .5
                dy = (v - cy + .5) % 1 - .5
                a = rng.uniform(0, tau)
                major = (dx * np.cos(a) + dy * np.sin(a)) / rng.uniform(.021, .042)
                minor = (dy * np.cos(a) - dx * np.sin(a)) / rng.uniform(.014, .028)
                chip = np.sqrt(np.maximum(0, 1 - major**2 - minor**2))
                height = np.maximum(height, .065 + rng.uniform(.006, .019) * chip)
        return height
    # Fine, irregular aggregate. Integer frequencies make the tile wrap.
    rng = np.random.default_rng(7372)
    height = np.zeros_like(u)
    for k in range(20):
        x, y = rng.integers(8, 34, 2)
        height += np.sin(tau * (x*u + y*v) + rng.uniform(0, tau))
    return .05 + np.tanh(height * .17) * .008


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("subcraft", type=Path)
    parser.add_argument("scratch", type=Path)
    opts = parser.parse_args()
    root = opts.scratch.resolve()
    root.mkdir(parents=True, exist_ok=False)
    obj = root / "swatches.obj"
    with obj.open("w") as stream:
        vertex_base = 1
        for slot, size in enumerate((81, 65, 97, 113)):
            u, v = np.meshgrid(np.linspace(0, 1, size), np.linspace(0, 1, size))
            h = swatches(slot, size)
            np.savetxt(stream, np.stack([u + slot * 3, h, -v], -1).reshape(-1, 3), fmt="v %.7f %.7f %.7f")
            coords = np.stack([(u + slot % 2) * .5, 1 - (v + slot // 2) * .5], -1)
            np.savetxt(stream, coords.reshape(-1, 2), fmt="vt %.7f %.7f")
            a = np.arange(size * size).reshape(size, size)[:-1, :-1].ravel() + vertex_base
            faces = np.stack([a, a+1, a+size+1, a+size], -1)
            np.savetxt(stream, np.repeat(faces, 2, axis=1), fmt="f %d/%d %d/%d %d/%d %d/%d")
            vertex_base += size * size
    proc = subprocess.Popen(
        [str(opts.subcraft.resolve()), str(obj), "--bake-low", "--bake-size", "1024",
         "--disable-version-checking", "--autosave-interval", "1"],
        env=dict(os.environ, SUBCRAFT_DATA=str(root)),
        creationflags=subprocess.CREATE_NO_WINDOW, startupinfo=hidden_window())
    try:
        for _ in range(150):
            time.sleep(2)
            atlas = baked_image(root)
            if atlas is not None:
                break
            if proc.poll() is not None:
                raise RuntimeError("SubCraft exited before saving the surface bakes")
        else:
            raise RuntimeError("SubCraft surface bake timed out")
    finally:
        proc.terminate()
        proc.wait()
    atlas.save(root / "source_maps.png")
    target = Path(__file__).resolve().parents[2] / "assets" / "textures"
    for slot, name in enumerate(("tunnel_lining", "cockpit_laminate", "fine_tarmac", "fine_gravel")):
        x, y = slot % 2 * 512, slot // 2 * 512
        tile = np.asarray(atlas.crop((x, y, x+512, y+512)).resize((512,512), Image.Resampling.LANCZOS), dtype=np.float32) / 255
        ao, curvature, height = tile.transpose(2, 0, 1)
        low, high = np.percentile(height, (0.1, 99.9))
        if high - low < .007:
            raise ValueError(f"No height variation in {name}")
        height = np.clip((height - low) / (high - low), 0, 1)
        dx = (np.roll(height,-1,1) - np.roll(height,1,1)) * .5
        dy = (np.roll(height,-1,0) - np.roll(height,1,0)) * .5
        normal_strength = (.30, .30, .19, .26)[slot]
        cavity = .5 + (ao-.97) * .26 + (curvature-.5) * .10 + (height-.5) * (.16 if slot == 2 else .32)
        rgba = np.stack([.5-dx*normal_strength, .5-dy*normal_strength, cavity, height], -1)
        Image.fromarray(np.rint(rgba.clip(0,1)*255).astype(np.uint8)).save(target / f"subcraft_{name}.png")
        print(f"Baked {name}, height range {low:.3f} to {high:.3f}", flush=True)


if __name__ == "__main__":
    main()
