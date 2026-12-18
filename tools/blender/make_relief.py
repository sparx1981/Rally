"""Baked relief maps for the road and ground: normal + cavity + height, one tileable PNG per surface.

    python3 tools/blender/make_relief.py [out_dir]        (needs `pip install bpy numpy`; Blender saves the PNGs)

Each texture is 512x512 and matches the matching layer of make_textures.py (same cell counts and seeds, so the lit bumps sit exactly
under the printed stones, clods and cracks):
    R,G  tangent-space normal x,y (0.5 = flat)      B  cavity (0.5 = neutral, darker in joints and cracks)      A  height (0.5 mid)
The shaders add the normal to the surface normal, multiply the colour by the cavity and, up close on High, shift the lookup by the
height for a little parallax. Heights are built here as real displacement fields (pebble domes, pitted aggregate, cracked mud, loose
soil, wind ripples) and the normals come from their gradients, which is what a Blender displace-and-bake gives for a flat plane.
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_textures as T

N = T.N
band, voronoi, smooth = T.band, T.voronoi, T.smooth


def blur(a, sigma):
    f = np.fft.fftfreq(N)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def gravel_h():
    d1, d2, cid, dx, dy = voronoi(34, 0.85, 11)
    dome = smooth(0.0, 0.75, d2 - d1)
    pebble = 0.35 + 0.65 * cid
    h = (dome ** 0.8) * pebble
    h -= 0.5 * (1.0 - smooth(0.0, 0.12, d2 - d1))            # deep joints round each stone
    h += 0.04 * band(60, 130, seed=3) + 0.05 * band(2, 6, seed=4)
    fine = voronoi(90, 0.95, 12)
    h += 0.05 * (fine[2] - 0.5)
    return h


def tarmac_h():
    d1, d2, cid, dx, dy = voronoi(120, 0.95, 91)
    chip = smooth(0.0, 0.55, d2 - d1) * (0.45 + 0.55 * cid)
    h = 0.55 * chip + 0.20 * band(90, 190, seed=21) + 0.14 * band(30, 70, seed=22)
    spk = T.RNG.random((N, N))
    h -= 0.35 * (spk < 0.010)                               # pin-holes
    h += 0.10 * band(2, 7, seed=23)
    return h


def mud_h():
    v = 0.5 * band(2, 7, seed=31) + 0.28 * band(8, 22, seed=32) + 0.08 * band(40, 100, seed=33)
    d1, d2, cid, _, _ = voronoi(11, 0.9, 34)
    dry = smooth(0.1, 0.6, band(1, 3, seed=35))
    crack = (1.0 - smooth(0.0, 0.07, d2 - d1)) * dry
    c1, c2, cc, _, _ = voronoi(26, 0.95, 37)
    clod = smooth(0.0, 0.5, c2 - c1) * (0.4 + 0.6 * cc)
    # At road scale the top surface is churned clods with rounded troughs. Hairline cracks
    # remain in the drier islands, while the larger shapes survive mipmapping in chase view.
    lobes = smooth(-0.8, 1.0, band(5, 13, seed=38))
    return v * 0.52 + 0.47 * clod + 0.31 * lobes - 0.60 * blur(crack, 1.2) + 0.12 * dry * (cid - 0.5)


def dirt_h():
    d1, d2, cid, dx, dy = voronoi(18, 0.95, 51)
    clump = smooth(0.0, 0.7, d2 - d1)
    h = 0.3 * (cid - 0.5) + 0.35 * clump
    h += 0.18 * band(3, 9, seed=52) + 0.10 * band(12, 34, seed=53)
    p1, p2, pid, px, py = voronoi(46, 1.0, 54)
    stone = (pid > 0.8) * smooth(0.0, 0.34, 0.34 - p1)
    h += 0.5 * stone
    h += 0.04 * band(70, 160, seed=56)
    return h


def sand_h():
    warp = band(2, 5, seed=61) * 0.025
    ys, xs = np.mgrid[0:N, 0:N] / N
    rip = np.sin((xs * 0.8 + ys * 0.6 + warp) * 2 * np.pi * 9) * 0.5 + np.sin((xs * 0.8 + ys * 0.6 + warp * 1.7) * 2 * np.pi * 23) * 0.18
    spk = T.RNG.random((N, N))
    return 0.5 * rip + 0.12 * band(3, 8, seed=62) + 0.12 * (spk > 0.975) + 0.05 * band(90, 200, seed=63)


def pack(h, strength, cav_sigma, cav_gain):
    h = (h - h.mean()) / (h.std() + 1e-9)
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny = nx / ln, ny / ln
    cav = np.clip(0.5 + cav_gain * (h - blur(h, cav_sigma)), 0.0, 1.0)
    height = np.clip(0.5 + 0.18 * h, 0.0, 1.0)
    return np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, cav, height], -1)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    out = argv[0] if argv and not argv[0].startswith("--") else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures")
    out = os.path.abspath(out)
    os.makedirs(out, exist_ok=True)
    selected = next((arg[7:].split(",") for arg in argv if arg.startswith("--only=")), [])
    layers = {
        "relief_gravel": (gravel_h, 3.2, 5.0, 0.22),
        "relief_tarmac": (tarmac_h, 2.4, 2.5, 0.20),
        "relief_mud": (mud_h, 3.7, 7.0, 0.25),
        "relief_dirt": (dirt_h, 2.6, 7.0, 0.18),
        "relief_sand": (sand_h, 2.2, 6.0, 0.15),
    }
    for name, (height, *params) in layers.items():
        data = pack(height(), *params)
        if not selected or name in selected:
            T.save_png(os.path.join(out, name + ".png"), data)
            print("wrote", name, "to", out)


if __name__ == "__main__":
    main()
