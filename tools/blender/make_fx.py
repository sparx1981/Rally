"""Baked soft particle sprites for dust, smoke and water spray.

    python3 tools/blender/make_fx.py [out_dir]        (needs `pip install bpy numpy`; Blender saves the PNG)

Writes fx_puffs.png, a 4x2 atlas of 128px cells (row 0 = dust / smoke puffs, row 1 = water mist with droplets):
    R,G  view-space normal x,y of the puff as a lumpy dome (0.5 = flat), so shaders can light it like a volume
    B    density shade (1 = thick core, lower = thin), used to darken the heart of a puff slightly
    A    coverage
"""
import os, sys
import numpy as np

C = 128


def fnoise(beta, seed):
    r = np.random.default_rng(seed)
    w = r.standard_normal((C, C))
    f = np.fft.fftfreq(C)
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    sp = np.fft.fft2(w) / (k ** (beta / 2.0))
    sp[0, 0] = 0.0
    o = np.real(np.fft.ifft2(sp))
    return (o - o.mean()) / (o.std() + 1e-9)


def blur(a, sigma):
    f = np.fft.fftfreq(C)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cell(kind, seed):
    ys, xs = np.mgrid[0:C, 0:C]
    x = (xs + 0.5) / C * 2 - 1
    y = (ys + 0.5) / C * 2 - 1
    big = fnoise(3.0, seed) * 0.5
    mid = fnoise(2.2, seed + 100) * 0.5
    fine = fnoise(1.2, seed + 200) * 0.5
    if kind == "puff":
        r = np.sqrt(x * x + y * y)
        edge = r + 0.17 * big + 0.09 * mid
        a = 1.0 - smooth(0.30, 0.92, edge)
        a *= 0.78 + 0.22 * np.clip(0.5 + mid * 0.6, 0, 1)
        h = np.sqrt(np.clip(1.0 - np.minimum(edge, 1.0) ** 2, 0, 1)) * (0.8 + 0.2 * big)
    else:
        # mist: stretched upwards, thinner, eroded, with a handful of separate droplets
        r = np.sqrt((x * 1.15) ** 2 + (y * 0.85) ** 2)
        edge = r + 0.22 * big + 0.16 * mid + 0.07 * fine
        a = (1.0 - smooth(0.12, 0.85, edge)) * 0.62
        rng = np.random.default_rng(seed + 7)
        for _ in range(7):
            cx, cy = rng.uniform(-0.75, 0.75, 2)
            rad = rng.uniform(0.035, 0.07)
            d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
            a = np.maximum(a, (1.0 - smooth(rad * 0.55, rad, d)) * 0.9)
        h = np.sqrt(np.clip(1.0 - np.minimum(edge, 1.0) ** 2, 0, 1)) * (0.7 + 0.3 * mid)
    a = a * (1.0 - smooth(0.80, 0.98, np.maximum(np.abs(x), np.abs(y))))
    a = blur(a, 1.3 if kind == 'puff' else 0.8)
    h = blur(h, 3.0)
    gy, gx = np.gradient(h)
    nx = -gx * C * 0.5
    ny = -gy * C * 0.5
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny = nx / ln, -ny / ln   # image y runs down; view-space y runs up
    shade = np.clip(0.55 + 0.45 * h, 0, 1)
    return np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, shade, np.clip(a, 0, 1)], -1)


def tread():
    """Tyre tread print, tileable along v: chevron lugs between a centre rib and edge ribs. R = lug height."""
    ys, xs = np.mgrid[0:C, 0:C]
    u = (xs + 0.5) / C
    v = (ys + 0.5) / C
    c = np.abs(u - 0.5) * 2.0
    phase = (v * 2.0 + c * 0.42) % 1.0     # two lug rows per tile, swept back towards the edges
    lug = smooth(0.06, 0.16, phase) * (1.0 - smooth(0.52, 0.64, phase))
    lug *= smooth(0.06, 0.12, c) * (1.0 - smooth(0.80, 0.88, c))          # leave a centre groove and an edge gap
    rib = (1.0 - smooth(0.86, 0.92, c)) * smooth(0.82, 0.88, c)            # edge rib
    h = np.clip(lug + rib * 0.9, 0, 1)
    rng = np.random.default_rng(5)
    h = np.clip(h * (0.88 + 0.12 * rng.random((C, C))), 0, 1)
    h = blur(h, 0.7)
    return np.stack([h, h, h, np.ones_like(h)], -1)


def crown():
    """Splash crown strip (u around the ring, v up): a sheet of water with a ragged lip of fingers, streaks and flung droplets."""
    W, H = 256, 128
    ys, xs = np.mgrid[0:H, 0:W]
    u = (xs + 0.5) / W
    v = 1.0 - (ys + 0.5) / H          # image row 0 = top of the sheet
    rng = np.random.default_rng(31)
    def periodic(n, seed):
        r = np.random.default_rng(seed)
        ph = r.random(6) * 6.28
        return sum(np.sin(u * 6.2832 * (k + 1) * n / 3 + ph[k]) / (k + 1) for k in range(6))
    lip = 0.52 + 0.07 * periodic(1.0, 3)
    fingers = np.zeros_like(u)
    for _ in range(13):
        c = rng.random()
        wdt = rng.uniform(0.012, 0.026)
        hgt = rng.uniform(0.12, 0.34)
        d = np.minimum(np.abs(u - c), 1.0 - np.abs(u - c))
        fingers = np.maximum(fingers, hgt * np.exp(-(d / wdt) ** 2) * (1.0 - 0.3 * (d / wdt)))
    top = lip + fingers
    body = smooth(0.0, 0.05, top - v)
    streak = 0.55 + 0.45 * np.clip(0.5 + 0.5 * np.sin(u * 6.2832 * 38 + 3.0 * periodic(2.0, 9)), 0, 1)
    thin = 0.92 - 0.55 * smooth(0.0, 0.7, v / np.maximum(top, 0.1))   # thicker at the base, thinning towards the lip
    a = body * streak * thin * smooth(0.0, 0.06, v)
    for _ in range(46):                      # droplets flung off the tips
        cx = rng.random()
        cy = rng.uniform(0.35, 0.97)
        r = rng.uniform(0.008, 0.02)
        du = np.minimum(np.abs(u - cx), 1.0 - np.abs(u - cx)) * (W / H)
        d = np.sqrt(du ** 2 + (v - cy) ** 2)
        a = np.maximum(a, (1.0 - smooth(r * 0.6, r, d)) * 0.9)
    a = np.clip(a, 0, 1)
    shade = 0.78 + 0.22 * np.clip(v, 0, 1)
    return np.stack([shade, shade, np.ones_like(a), a], -1)


def foam():
    """Tileable foam / bubble texture for the water wake. R = foam density."""
    ys, xs = np.mgrid[0:C * 2, 0:C * 2]
    n = C * 2
    u = (xs + 0.5) / n
    v = (ys + 0.5) / n
    r = np.random.default_rng(77)
    pts = r.random((90, 2))
    dmin = np.full(u.shape, 9.0)
    for px, py in pts:
        dx = np.minimum(np.abs(u - px), 1.0 - np.abs(u - px))
        dy = np.minimum(np.abs(v - py), 1.0 - np.abs(v - py))
        dmin = np.minimum(dmin, np.sqrt(dx * dx + dy * dy))
    bub = 1.0 - smooth(0.0, 0.055, dmin)
    ring = smooth(0.03, 0.05, dmin) * (1.0 - smooth(0.05, 0.065, dmin))
    wr = np.random.default_rng(78).standard_normal((n, n))
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    sp = np.fft.fft2(wr) / k ** 1.4
    sp[0, 0] = 0
    nz = np.real(np.fft.ifft2(sp))
    nz = (nz - nz.mean()) / (nz.std() + 1e-9)
    d = np.clip(0.45 + 0.28 * nz + 0.35 * bub + 0.25 * ring, 0, 1)
    return np.stack([d, d, d, np.ones_like(d)], -1)


def save_png(path, arr):
    import bpy
    h, w, _ = arr.shape
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.colorspace_settings.name = "Non-Color"
    rgba = np.clip(arr, 0, 1).astype(np.float32)[::-1]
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
    rows = []
    for kind, base in (("puff", 11), ("mist", 51)):
        rows.append(np.concatenate([cell(kind, base + 13 * i) for i in range(4)], 1))
    save_png(os.path.join(out, "fx_puffs.png"), np.concatenate(rows, 0))
    save_png(os.path.join(out, "fx_tread.png"), tread())
    save_png(os.path.join(out, "fx_crown.png"), crown())
    save_png(os.path.join(out, "fx_foam.png"), foam())
    print("wrote", out)


if __name__ == "__main__":
    main()
