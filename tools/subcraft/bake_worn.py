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


def fractal(seed, beta=2.2, lo=1, hi=None):
    """Tileable fractal noise 0..1 (filtered white noise, 1/f^beta), optionally stretched along y (anisotropy via hi)."""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((SIZE, SIZE)))
    fy = np.fft.fftfreq(SIZE)[:, None] * SIZE
    fx = np.fft.fftfreq(SIZE)[None, :] * SIZE
    r = np.sqrt(fx ** 2 + (fy * (hi or 1.0)) ** 2)
    r[0, 0] = 1
    f *= r ** (-beta / 2.0) * (r >= lo)
    n = np.real(np.fft.ifft2(f))
    return (n - n.min()) / (n.max() - n.min())


def rank(n):
    """Uniform 0..1 by rank, so thresholds map straight to area fractions."""
    o = np.argsort(n.ravel())
    r = np.empty(n.size, dtype=np.float32)
    r[o] = np.linspace(0, 1, n.size)
    return r.reshape(n.shape)


def rusty_concrete(m):
    """Heavily rusted, flaking steel (references: orange scale blooms over dark brown, pale paint showing through, pitting,
    vertical run-off). Returned as a tone ratio against the grey the columns are painted in (#a9a49a)."""
    rust, conc, steel = m["Rust"], m["Concrete"], m["Stained Steel"]
    base = np.array([0.664, 0.643, 0.604])                      # the part's own colour (what tone multiplies)
    A = rank(fractal(11, 3.6, 1) + 0.07 * fractal(2, 1.6, 4))     # big flake regions with ragged edges
    B = rank(fractal(23, 3.2, 2) + 0.06 * fractal(8, 1.6, 4))
    C = rank(fractal(37, 2.6, 2, 0.3))                          # stretched: vertical run-off
    pits = rank(fractal(5, 0.4, 26))                             # fine speckle
    rg = rust["color"].mean(2)
    grain = np.clip(0.75 + 0.5 * (rg - rg.mean()) / (rg.std() * 4 + 1e-3), 0.55, 1.3)
    # Regions: bright orange bloom where A is high, dark scale elsewhere; a crisp, ragged boundary with a bright rim.
    bloom = smooth(A + 0.1 * (B - 0.5), 0.5, 0.515)
    rim = np.exp(-(((A + 0.1 * (B - 0.5)) - 0.505) / 0.014) ** 2)
    paint = smooth(B + 0.15 * (A - 0.5), 0.9, 0.912)             # pale paint / bare metal showing through the blooms
    paint_rim = np.exp(-(((B + 0.15 * (A - 0.5)) - 0.906) / 0.012) ** 2)
    runs = smooth(wrap_blur(C, 41, 3), 0.62, 0.8)
    orange = np.array([0.74, 0.38, 0.12])
    gold = np.array([0.86, 0.55, 0.2])
    brown = np.array([0.33, 0.19, 0.135])
    dark = np.array([0.2, 0.12, 0.09])
    pale = np.array([0.62, 0.68, 0.7])
    mott = rank(fractal(61, 1.4, 6))[..., None]                                   # mottled scale: pinkish grey-brown to near black
    col = brown * (0.55 + 0.95 * mott) * (0.8 + 0.4 * B[..., None] ** 2) + np.array([0.12, 0.08, 0.07]) * smooth(mott, 0.7, 1.0)
    col = col * (1 - 0.4 * smooth(pits, 0.95, 0.985)[..., None])                    # dark pits in the scale
    col = col * (1 - 0.35 * runs[..., None]) + orange * 0.45 * runs[..., None] * (1 - bloom[..., None])
    col = col * (1 - bloom[..., None]) + (orange * (0.7 + 0.5 * grain[..., None]) * (0.8 + 0.4 * mott)) * bloom[..., None]
    col = col + (gold - col) * (0.55 * rim)[..., None]
    pitO = smooth(rank(fractal(9, 0.4, 20)), 0.93, 0.97)
    col = col * (1 - 0.45 * (pitO * bloom)[..., None])                              # rust pits in the orange
    col = col * (1 - paint[..., None]) + pale * (0.85 + 0.3 * grain[..., None]) * paint[..., None]
    col = col + (orange - col) * (0.6 * paint_rim)[..., None]
    col *= (0.7 + 0.4 * grain[..., None])                                         # bring in SubCraft's rust grain
    soot = smooth(wrap_blur(steel["height"], 15, 5), 0.25, 0.9)[..., None]
    col *= 1 - 0.25 * soot
    tone = col / base
    height = 0.5 + (rust["height"] - 0.5) * 0.5 + (0.5 - bloom) * 0.12 + (paint - 0.5) * 0.0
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
