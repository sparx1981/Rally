"""Baked tileable surface textures (papercraft print mixed with real structure).

    python3 tools/blender/make_textures.py [out_dir]        (needs `pip install bpy numpy`; Blender saves the PNGs)
    blender -b -P tools/blender/make_textures.py -- [out_dir]

Writes two 512x512 RGBA atlases of *detail* values centred on 0.5 (the shaders multiply the base colour by 1 + (v - 0.5) * k):
    surf_road.png    R gravel   G tarmac aggregate   B mud and cracks   A broad wash
    surf_ground.png  R dirt     G sand grain/ripple  B rock             A bark
Every layer is periodic (FFT noise, wrapped Voronoi), so it tiles without seams.
"""
import os, sys
import numpy as np

N = 512
RNG = np.random.default_rng(20241209)


def fnoise(beta, size=N, seed=None):
    """Periodic 1/f^beta noise, normalised to mean 0, std 1."""
    r = np.random.default_rng(seed) if seed is not None else RNG
    w = r.standard_normal((size, size))
    f = np.fft.fftfreq(size)
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    sp = np.fft.fft2(w) / (k ** (beta / 2.0))
    sp[0, 0] = 0.0
    out = np.real(np.fft.ifft2(sp))
    return (out - out.mean()) / (out.std() + 1e-9)


def band(lo, hi, size=N, seed=None):
    """Periodic noise with energy between two spatial frequencies (cycles per tile)."""
    r = np.random.default_rng(seed) if seed is not None else RNG
    w = r.standard_normal((size, size))
    f = np.fft.fftfreq(size) * size
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    m = np.exp(-((np.log(k + 1e-6) - np.log(np.sqrt(lo * hi))) ** 2) / (2 * (0.5 * np.log(hi / lo)) ** 2))
    out = np.real(np.fft.ifft2(np.fft.fft2(w) * m))
    return (out - out.mean()) / (out.std() + 1e-9)


def voronoi(cells, jitter=0.9, seed=None, size=N):
    """Wrapped Voronoi: returns (F1 distance, F2 distance, cell id random 0..1, local dx, dy) per pixel; distances in cell units."""
    r = np.random.default_rng(seed) if seed is not None else RNG
    pts = (np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1) + 0.5 + (r.random((cells, cells, 2)) - 0.5) * jitter) / cells
    ids = r.random((cells, cells))
    ys, xs = np.mgrid[0:size, 0:size] / size
    gx = (xs * cells).astype(int)
    gy = (ys * cells).astype(int)
    d1 = np.full((size, size), 9.0)
    d2 = np.full((size, size), 9.0)
    cid = np.zeros((size, size))
    ddx = np.zeros((size, size))
    ddy = np.zeros((size, size))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx = (gx + ox) % cells
            cy = (gy + oy) % cells
            px = pts[cy, cx, 0] + (np.floor(xs * cells + 0) + ox - gx + gx) * 0  # keep shape
            # point position unwrapped relative to the pixel's own cell
            px = (pts[cy, cx, 0] * cells + (gx + ox) - cx) / cells
            py = (pts[cy, cx, 1] * cells + (gy + oy) - cy) / cells
            dx = (px - xs) * cells
            dy = (py - ys) * cells
            d = np.sqrt(dx * dx + dy * dy)
            closer = d < d1
            d2 = np.where(closer, d1, np.minimum(d2, d))
            cid = np.where(closer, ids[cy, cx], cid)
            ddx = np.where(closer, dx, ddx)
            ddy = np.where(closer, dy, ddy)
            d1 = np.where(closer, d, d1)
    return d1, d2, cid, ddx, ddy


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ink(v, levels=5, mix=0.45):
    """Papercraft print: blend a smooth value with a stepped (few-ink) version of it."""
    q = np.floor(np.clip(v, 0, 0.999) * levels) / (levels - 1)
    soft = smooth(0.0, 1.0, (v * levels) % 1.0)
    stepped = (np.floor(np.clip(v, 0, 0.999) * levels) + soft * 0.35) / levels
    return (1 - mix) * v + mix * stepped


def norm(v, sd=0.16):
    v = (v - np.median(v)) / (v.std() + 1e-9)
    return np.clip(0.5 + v * sd, 0.02, 0.98)


def gravel():
    d1, d2, cid, dx, dy = voronoi(34, 0.85, 11)
    dome = smooth(0.0, 0.75, d2 - d1 + 0.0)                      # soft rounded pebble, deep joint round it
    light = np.clip(0.5 - (dx * 0.5 + dy * 0.7) * 0.9, -0.5, 0.5)  # lit from the upper left
    pebble = 0.28 + 0.5 * cid
    v = pebble * (0.55 + 0.45 * dome) + 0.22 * light * dome
    v = v * (1.0 - 0.28 * (1.0 - smooth(0.0, 0.14, d2 - d1)))      # soft joint between stones
    v += 0.06 * band(60, 130, seed=3)                               # grit on the stones
    fine = voronoi(90, 0.95, 12)
    v += 0.05 * (fine[2] - 0.5)
    v += 0.10 * band(2, 6, seed=4)
    return norm(ink(v), 0.2)


def tarmac():
    v = 0.6 * band(90, 190, seed=21) + 0.35 * band(30, 70, seed=22)
    spk = RNG.random((N, N))
    v += 1.4 * (spk > 0.985) - 1.0 * (spk < 0.012)
    v += 0.35 * band(2, 7, seed=23)
    return norm(ink(v * 0.2 + 0.5, 5, 0.3), 0.14)


def mud():
    v = 0.8 * band(2, 7, seed=31) + 0.5 * band(8, 22, seed=32) + 0.15 * band(40, 100, seed=33)
    d1, d2, cid, _, _ = voronoi(11, 0.9, 34)
    dry = smooth(0.1, 0.6, band(1, 3, seed=35))
    crack = (1.0 - smooth(0.0, 0.07, d2 - d1)) * dry
    out = v * 0.22 + 0.5 - crack * 0.55 + (cid - 0.5) * 0.08 * dry
    sm = 0.5 + 0.1 * band(14, 40, seed=36)
    out = np.where(dry > 0.5, out, out * 0.7 + sm * 0.3)
    return norm(ink(out, 4, 0.5), 0.18)


def wash():
    v = band(1, 4, seed=41) * 0.6 + band(4, 12, seed=42) * 0.3
    return norm(ink(v * 0.2 + 0.5, 4, 0.55), 0.13)


def dirt():
    d1, d2, cid, dx, dy = voronoi(18, 0.95, 51)
    clump = smooth(0.0, 0.7, d2 - d1)
    v = 0.5 + 0.17 * (cid - 0.5) + 0.12 * clump
    v += 0.14 * band(3, 9, seed=52) + 0.1 * band(12, 34, seed=53)
    p1, p2, pid, px, py = voronoi(46, 1.0, 54)
    stone = (pid > 0.8) * (1.0 - smooth(0.12, 0.34, p1))
    v += stone * (0.28 - 0.25 * np.clip(px * 0.6 + py * 0.6, -1, 1))
    streak = band(1, 3, seed=55) * 0.05
    v += streak + 0.04 * band(70, 160, seed=56)
    return norm(ink(v, 5, 0.4), 0.17)


def sand():
    warp = band(2, 5, seed=61) * 0.025
    ys, xs = np.mgrid[0:N, 0:N] / N
    rip = np.sin((xs * 0.8 + ys * 0.6 + warp) * 2 * np.pi * 9) * 0.5 + np.sin((xs * 0.8 + ys * 0.6 + warp * 1.7) * 2 * np.pi * 23) * 0.18
    v = 0.5 + 0.09 * rip + 0.1 * band(3, 8, seed=62)
    spk = RNG.random((N, N))
    v += 0.16 * (spk > 0.975) - 0.15 * (spk < 0.02) + 0.05 * band(90, 200, seed=63)
    return norm(ink(v, 6, 0.3), 0.13)


def rock():
    d1, d2, cid, dx, dy = voronoi(7, 0.8, 71)
    v = 0.5 + 0.2 * (cid - 0.5) - 0.5 * (1 - smooth(0.0, 0.1, d2 - d1))
    ys, xs = np.mgrid[0:N, 0:N] / N
    strata = np.sin((ys + 0.03 * band(2, 6, seed=72)) * 2 * np.pi * 14)
    v += 0.08 * strata + 0.12 * band(6, 20, seed=73) + 0.06 * band(40, 100, seed=74)
    return norm(ink(v, 5, 0.45), 0.18)


def bark():
    ys, xs = np.mgrid[0:N, 0:N] / N
    warp = band(2, 6, seed=81) * 0.02
    fur = np.sin((xs + warp) * 2 * np.pi * 22) * 0.5 + np.sin((xs + warp * 2) * 2 * np.pi * 9 + 1.3) * 0.5
    v = 0.5 + 0.18 * fur * (0.7 + 0.3 * band(2, 6, seed=82)) + 0.1 * band(4, 14, seed=83)
    return norm(ink(v, 5, 0.4), 0.17)


def save_png(path, arr):
    import bpy
    h, w, _ = arr.shape
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.colorspace_settings.name = "Non-Color"   # store the values as they are, no sRGB conversion (set before the pixels)
    rgba = np.clip(arr, 0, 1).astype(np.float32)[::-1]   # image origin is bottom-left
    img.pixels.foreach_set(np.ascontiguousarray(rgba).ravel())
    img.update()
    img.file_format = "PNG"
    img.filepath_raw = path
    img.save()
    bpy.data.images.remove(img)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = argv[0] if argv and not argv[0].startswith("--") else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    road = np.stack([gravel(), tarmac(), mud(), wash()], -1)
    ground = np.stack([dirt(), sand(), rock(), bark()], -1)
    save_png(os.path.join(out, "surf_road.png"), road)
    save_png(os.path.join(out, "surf_ground.png"), ground)
    sheets = os.environ.get("SHEETS")   # optional: a folder for grey contact sheets of every layer
    if sheets:
        os.makedirs(sheets, exist_ok=True)
        for name, arr in (("road", road), ("ground", ground)):
            sheet = np.concatenate([np.repeat(arr[..., i:i + 1], 3, -1) for i in range(4)], 1)
            save_png(os.path.join(sheets, "sheet_%s.png" % name), np.concatenate([sheet, np.ones((N, 4 * N, 1))], -1))
    print("wrote", out)


if __name__ == "__main__":
    main()
