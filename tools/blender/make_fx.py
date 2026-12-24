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
    """Splash crown strip (u around the ring, v up), printed like cut paper: a pale blue sheet with a ragged lip of
    fingers, a white cut rim, a foot of foam, and loose snips flung off the tips."""
    W, H = 512, 128
    ys, xs = np.mgrid[0:H, 0:W]
    u = (xs + 0.5) / W
    v = 1.0 - (ys + 0.5) / H          # image row 0 = top of the sheet
    rng = np.random.default_rng(31)

    def periodic(n, seed):
        ph = np.random.default_rng(seed).random(6) * 6.28
        return sum(np.sin(u * 6.2832 * (k + 1) * n + ph[k]) / (k + 1) for k in range(6))

    def sheet(lip, count, low, high):
        top = lip + 0.05 * periodic(2, count)
        for _ in range(count):
            c, wide, tall = rng.random(), rng.uniform(0.012, 0.026), rng.uniform(low, high)
            d = np.minimum(np.abs(u - c), 1.0 - np.abs(u - c))
            top = np.maximum(top, (lip + tall) * np.clip(1.15 - (d / wide) ** 1.4, 0, 1))
        return top
    back, front = sheet(0.54, 21, 0.14, 0.40), sheet(0.30, 17, 0.08, 0.26)
    rgb = np.stack([np.full_like(u, 0.66), np.full_like(u, 0.84), np.full_like(u, 0.88)], -1)
    slips = smooth(0.80, 0.86, np.sin(u * 6.2832 * 30 + 1.5 * periodic(3, 9)))
    rgb = rgb + slips[..., None] * 0.13
    rgb = np.where((v < front)[..., None], np.array([0.80, 0.92, 0.93]), rgb)
    rim = np.maximum((v > back - 0.055) & (v < back), (v > front - 0.045) & (v < front))
    rgb = np.where((rim | (v < 0.10 + 0.03 * periodic(5, 4)))[..., None], np.array([0.97, 0.99, 0.98]), rgb)
    a = smooth(-0.012, 0.012, back - v) * np.where(rim, 1.0, 0.82)
    for _ in range(40):                      # snips of paper flung off the tips
        cx, cy, r = rng.random(), rng.uniform(0.55, 0.96), rng.uniform(0.014, 0.034)
        du = np.minimum(np.abs(u - cx), 1.0 - np.abs(u - cx)) * (W / H) * 0.5
        d = du + np.abs(v - cy)
        snip = 1.0 - smooth(r * 0.75, r, d)
        rgb = np.where((snip > a)[..., None], np.array([0.97, 0.99, 0.98]), rgb)
        a = np.maximum(a, snip)
    return np.concatenate([np.clip(rgb, 0, 1), np.clip(a, 0, 1)[..., None]], -1)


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


def fnoise_n(beta, seed, W, H):
    r = np.random.default_rng(seed)
    w = r.standard_normal((H, W))
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.fftfreq(W)[None, :]
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    sp = np.fft.fft2(w) / (k ** (beta / 2.0))
    sp[0, 0] = 0.0
    o = np.real(np.fft.ifft2(sp))
    return (o - o.mean()) / (o.std() + 1e-9)


def bank():
    """Fog bank sprite (512x256): dense low, feathered at the top, bottom and sides; rolling wisps inside. A = density, R = shade."""
    W, H = 512, 256
    ys, xs = np.mgrid[0:H, 0:W]
    u = (xs + 0.5) / W
    v = 1.0 - (ys + 0.5) / H           # 0 at the ground edge, 1 at the top
    n1 = fnoise_n(3.2, 5, W, H) * 0.5
    n2 = fnoise_n(2.0, 6, W, H) * 0.5
    n3 = fnoise_n(1.2, 7, W, H) * 0.5
    top = 0.55 + 0.18 * n1 + 0.06 * n2
    prof = smooth(0.0, 0.14, v) * (1.0 - smooth(top - 0.35, top + 0.05, v))
    side = smooth(0.0, 0.22, u) * (1.0 - smooth(0.78, 1.0, u))
    dens = np.clip(0.62 + 0.3 * n1 + 0.2 * n2 + 0.08 * n3, 0, 1)
    a = np.clip(prof * side * dens * 1.25, 0, 1)
    shade = np.clip(0.78 + 0.28 * v + 0.1 * n2, 0.5, 1.0)
    return np.stack([shade, shade, shade, a], -1)


def mist_patch():
    """Top-down mist patch (256, periodic noise so it can scroll): A = a soft ragged blob that is zero at the border, R = wisp noise
    the shader scrolls inside it, so the patch stays put while the mist moves."""
    W = H = 256
    ys, xs = np.mgrid[0:H, 0:W]
    x = (xs + 0.5) / W * 2 - 1
    y = (ys + 0.5) / H * 2 - 1
    r = np.sqrt(x * x + y * y)
    n1 = fnoise_n(3.2, 31, W, H) * 0.5
    n2 = fnoise_n(2.2, 32, W, H) * 0.5
    edge = r + 0.22 * n1 + 0.1 * n2
    a = (1.0 - smooth(0.18, 0.92, edge)) * (1.0 - smooth(0.80, 0.99, r))
    a = np.clip(a, 0, 1) ** 1.4
    wisp = np.clip(0.5 + 0.34 * fnoise_n(2.6, 33, W, H) + 0.18 * fnoise_n(1.6, 34, W, H), 0, 1)
    return np.stack([wisp, wisp, wisp, a], -1)


def shaft():
    """Sun shaft strip (128x512): bright at the top, thinning to nothing at the foot, with parallel streaks. A = intensity."""
    W, H = 128, 512
    ys, xs = np.mgrid[0:H, 0:W]
    u = (xs + 0.5) / W * 2 - 1
    v = 1.0 - (ys + 0.5) / H           # 1 at the top
    width = 0.35 + 0.5 * (1.0 - v)     # widens towards the ground
    core = np.clip(1.0 - np.abs(u) / width, 0, 1) ** 1.6
    streak = np.clip(0.6 + 0.4 * np.sin(u * 17.0 + fnoise_n(2.0, 9, W, H) * 1.3), 0, 1)
    a = core * streak * smooth(0.0, 0.25, v) * (0.35 + 0.65 * v) * (1.0 - smooth(0.9, 1.0, v) * 0.0)
    a *= smooth(0.0, 0.12, np.minimum(xs / W, 1 - xs / W))
    return np.stack([np.ones_like(a), np.ones_like(a), np.ones_like(a), np.clip(a, 0, 1)], -1)


def clouds():
    """Tileable cloud-shadow map (512): soft blobs with ragged edges. R = cloud density."""
    n = fnoise_n(3.4, 21, 512, 512) * 0.55 + fnoise_n(2.2, 22, 512, 512) * 0.3 + fnoise_n(1.4, 23, 512, 512) * 0.15
    d = smooth(-0.7, 1.3, n)
    return np.stack([d, d, d, np.ones_like(d)], -1)


def pool():
    """Light pool (256): a soft glow on the ground with a faint ring where the cone meets it. A = intensity."""
    ys, xs = np.mgrid[0:256, 0:256]
    x = (xs + 0.5) / 256 * 2 - 1
    y = (ys + 0.5) / 256 * 2 - 1
    r = np.sqrt(x * x + y * y)
    a = (1.0 - smooth(0.0, 1.0, r)) ** 1.5 * 0.85 + 0.12 * np.exp(-((r - 0.62) / 0.12) ** 2)
    a *= 1.0 - smooth(0.88, 1.0, r)
    return np.stack([np.ones_like(a), np.ones_like(a), np.ones_like(a), np.clip(a, 0, 1)], -1)


def cone():
    """Headlight pool (256x512): the beam spreading away from the car along +v (up the image = ahead). A = intensity."""
    W, H = 256, 512
    ys, xs = np.mgrid[0:H, 0:W]
    x = (xs + 0.5) / W * 2 - 1
    ahead = 1.0 - (ys + 0.5) / H       # 0 at the car, 1 far ahead
    half = 0.4 + 0.6 * ahead
    lateral = np.clip(1.0 - np.abs(x) / half, 0, 1) ** 1.4
    a = lateral * smooth(0.0, 0.08, ahead) * (1.0 - smooth(0.35, 1.0, ahead)) * 0.95
    return np.stack([np.ones_like(a), np.ones_like(a), np.ones_like(a), np.clip(a, 0, 1)], -1)


def roaddecals():
    """Road wear atlas (512, tiles about 28 m of road): R = cracks, G = patch repairs (1 = fill, 0.5 = sealed edge), B = oil stain, A = scuffed rubber
    where tyres have polished the surface. Sampled sparsely by shaders/road.gdshader on tarmac."""
    from PIL import Image, ImageDraw, ImageFilter
    S = 512
    rng = np.random.default_rng(404)
    cr = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(cr)
    def crack(x, y, ang, length, w, depth=0):
        pts = [(x, y)]
        for _ in range(int(length / 5)):
            ang += rng.normal(0, 0.28)
            x += np.cos(ang) * 5
            y += np.sin(ang) * 5
            pts.append((x, y))
            if depth < 2 and rng.random() < 0.07:
                crack(x, y, ang + rng.choice([-1, 1]) * rng.uniform(0.6, 1.2), length * 0.4, max(w - 1, 1), depth + 1)
        d.line(pts, fill=255, width=w, joint="curve")
    for cx, cy, a, L in ((90, 110, 0.5, 190), (380, 70, 2.2, 150), (260, 300, 1.2, 230), (70, 420, -0.4, 140), (430, 400, 2.9, 170)):
        crack(cx, cy, a, L, 1)
    cr = cr.filter(ImageFilter.GaussianBlur(0.7))
    pa = np.zeros((S, S), np.float32)
    for x0, y0, w, h in ((40, 190, 90, 40), (330, 160, 64, 110), (190, 430, 110, 46)):
        pa[y0:y0 + h, x0:x0 + w] = 0.5
        pa[y0 + 3:y0 + h - 3, x0 + 3:x0 + w - 3] = 1.0
        ys, xs = np.mgrid[y0:y0 + h, x0:x0 + w]
        edge = (rng.random((h, w)) * 0.35)
        pa[y0:y0 + h, x0:x0 + w] *= 1.0 - edge * 0.2
    pa = np.asarray(Image.fromarray((pa * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))).astype(np.float32) / 255
    oil = np.zeros((S, S), np.float32)
    ys, xs = np.mgrid[0:S, 0:S]
    for cx, cy, r in ((150, 330, 34), (400, 250, 26), (330, 470, 20), (60, 40, 22)):
        for k in range(5):
            ox, oy = cx + rng.normal(0, r * 0.35), cy + rng.normal(0, r * 0.35)
            rr = r * rng.uniform(0.4, 0.8)
            oil = np.maximum(oil, np.clip(1.0 - np.sqrt((xs - ox) ** 2 + (ys - oy) ** 2) / rr, 0, 1))
    oil = smooth(0.0, 0.5, oil)
    scuff = fnoise_n(2.6, 31, S, S)
    scuff = smooth(-0.2, 1.1, scuff)
    return np.stack([np.asarray(cr).astype(np.float32) / 255, pa, oil, scuff], -1)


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
    for nm, fn in (("fx_bank", bank), ("fx_mist", mist_patch), ("fx_shaft", shaft), ("fx_clouds", clouds), ("fx_pool", pool), ("fx_cone", cone), ("fx_roaddecals", roaddecals)):
        save_png(os.path.join(out, nm + ".png"), fn())
    print("wrote", out)


if __name__ == "__main__":
    main()
