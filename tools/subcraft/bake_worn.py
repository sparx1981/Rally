#!/usr/bin/env python3
"""Bake the stadium's weathered finishes with SubCraft: rusty old concrete (the corkscrew) and sooty brick (hall, chimneys).

    python3 tools/subcraft/bake_worn.py [--subcraft /path/to/subcraft-mcp]

SubCraft (headless, `subcraft-mcp --script`) bakes its Rust, Concrete, Bricks and Stained Steel materials onto a flat UV plane.
Each tile is then reduced to the "tone" format the game's paper shader reads when `craft_finish_tone` is on:
    RGB = a colour ratio around 0.5 (0.5 = leave the part's own colour alone; the shader multiplies the part colour by
          1 + (rgb - 0.5) * 2 * strength, so hue and brightness patches such as rust streaks and mortar lines carry through)
    A   = height (0.5 = flat), a soft relief shading.
Writes assets/textures/subcraft_worn_rust.png and assets/textures/subcraft_brick_soot.png (512 px, tiling).
Needs: pip install numpy pillow
"""
import argparse, os, subprocess, sys, tempfile
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TARGET = os.path.join(ROOT, "assets", "textures")
MATERIALS = ["Rust", "Bricks", "Concrete", "Stained Steel"]
SIZE = 512


def plane(path, n=33):
    u, v = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n))
    with open(path, "w") as f:
        for a, b in zip(u.ravel(), v.ravel()):
            f.write("v %.5f 0 %.5f\n" % (a, -b))
        for a, b in zip(u.ravel(), v.ravel()):
            f.write("vt %.5f %.5f\n" % (a, 1 - b))
        idx = np.arange(n * n).reshape(n, n)
        for y in range(n - 1):
            for x in range(n - 1):
                a, b, c, d = idx[y, x] + 1, idx[y, x + 1] + 1, idx[y + 1, x + 1] + 1, idx[y + 1, x] + 1
                f.write("f %d/%d %d/%d %d/%d %d/%d\n" % (a, a, b, b, c, c, d, d))


def bake(sc, work):
    obj = os.path.join(work, "plane.obj")
    plane(obj)
    out = {}
    for m in MATERIALS:
        d = os.path.join(work, m.replace(" ", "_"))
        script = os.path.join(work, m.replace(" ", "_") + ".rhai")
        open(script, "w").write("\n".join([
            'tool("project_new", #{ model_path: "%s", discard_unsaved: true });' % obj.replace("\\", "/"),
            'tool("texture_set_update", #{ resolution: 1024, all_texture_sets: true });',
            'tool("apply_material", #{ name: "%s" });' % m,
            'tool("export_textures", #{ dir: "%s", format: "png" });' % d.replace("\\", "/"),
        ]))
        r = subprocess.run([sc, "--script", script], capture_output=True, text=True)
        if r.returncode != 0:
            sys.exit("SubCraft failed on %s:\n%s%s" % (m, r.stdout[-800:], r.stderr[-800:]))
        def load(kind, mode):
            im = Image.open(os.path.join(d, "plane_DefaultMaterial_%s.png" % kind)).convert(mode)
            return np.asarray(im.resize((SIZE, SIZE), Image.LANCZOS), dtype=np.float32) / 255.0
        out[m] = {"color": load("BaseColor", "RGB"), "height": load("Height", "L")}
    return out


def smooth(x, lo, hi):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def wrap_blur(a, ky, kx):
    """Separable box blur that wraps, so streaks and soot stay tileable."""
    out = a.copy()
    for axis, k in ((0, ky), (1, kx)):
        acc = np.zeros_like(out)
        for s in range(-(k // 2), k // 2 + 1):
            acc += np.roll(out, s, axis=axis)
        out = acc / (k + 1 - (k % 2 == 0))
    return out


def ratio(rgb):
    """A colour image as a ratio against its own mean colour."""
    return rgb / np.maximum(rgb.reshape(-1, 3).mean(0), 1e-3)


def pack(tone, height):
    t = np.clip(tone * 0.5, 0, 1)
    h = np.clip(height, 0, 1)
    return Image.fromarray((np.dstack([t, h]) * 255 + 0.5).astype(np.uint8), "RGBA")


def rusty_concrete(m):
    rust, conc, steel = m["Rust"], m["Concrete"], m["Stained Steel"]
    lum = rust["color"].mean(2)
    blot = smooth(wrap_blur(lum, 15, 15), np.percentile(lum, 32), np.percentile(lum, 72))     # where the iron has bloomed
    drip = wrap_blur(blot, 91, 5)                                                              # vertical run-off below each bloom
    mask = np.clip(0.8 * blot + 0.6 * drip, 0, 1) ** 1.4
    grain = ratio(conc["color"]) * (0.78 + 0.5 * conc["height"][..., None])
    rust_tone = np.array([0.98, 0.5, 0.27])                                                   # orange-brown against the grey
    pit = ratio(rust["color"])[..., 0:1] * 0.45 + 0.3                                         # bright and dark blooms
    tone = grain * (1 - mask[..., None]) + grain * rust_tone * pit * mask[..., None]
    soot = smooth(wrap_blur(steel["height"], 15, 5), 0.2, 0.9)[..., None]
    tone *= (1 - 0.4 * soot) * 0.8                                                             # grime in the streaks, and an old dull surface
    height = 0.5 + (conc["height"] - 0.5) * 0.5 + (rust["height"] - 0.5) * 0.5 * mask
    return pack(tone, height)


def sooty_brick(m):
    br, conc = m["Bricks"], m["Concrete"]
    tone = ratio(br["color"]) ** 1.9                                                         # stronger brick and mortar contrast
    tone /= tone.reshape(-1, 3).mean(0)                                                       # keep the part's overall colour
    cloud = smooth(wrap_blur(conc["height"], 21, 21), 0.25, 0.8)[..., None]
    streak = smooth(wrap_blur(conc["height"], 71, 3), 0.45, 0.8)[..., None]
    tone *= 1 - 0.34 * cloud - 0.22 * streak                                                   # smoke staining
    tone *= np.array([1.04, 0.97, 0.9])                                                        # a little warmer
    height = 0.5 + (br["height"] - 0.5) * 0.9
    return pack(tone, height)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--subcraft", default=os.environ.get("SUBCRAFT_MCP", "subcraft-mcp"))
    a = ap.parse_args()
    with tempfile.TemporaryDirectory() as work:
        m = bake(a.subcraft, work)
    rusty_concrete(m).save(os.path.join(TARGET, "subcraft_worn_rust.png"))
    sooty_brick(m).save(os.path.join(TARGET, "subcraft_brick_soot.png"))
    print("wrote subcraft_worn_rust.png and subcraft_brick_soot.png")


if __name__ == "__main__":
    main()
