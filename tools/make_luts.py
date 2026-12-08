#!/usr/bin/env python3
"""Generates the colour-look lookup tables (16x16x16 laid out as a 256x16 strip) used by shaders/post.gdshader.
Each look is a small lift / gain / contrast / saturation recipe, so they are easy to tune and to regenerate:
    python3 tools/make_luts.py
Strip layout: x = blue_slice * 16 + red, y = green (the same layout Unity and many engines use)."""
import numpy as np
from PIL import Image

N = 16


def look(lift, gain, contrast, sat, gamma=1.0):
    def f(rgb):
        c = rgb.copy()
        c = c * np.array(gain) + np.array(lift) * (1.0 - c)        # gain scales, lift raises the blacks
        c = np.clip(c, 0, 1) ** gamma
        c = 0.5 + (c - 0.5) * contrast
        l = (c * np.array([0.2126, 0.7152, 0.0722])).sum(axis=-1, keepdims=True)
        c = l + (c - l) * sat
        return np.clip(c, 0, 1)
    return f


LOOKS = {
    "neutral": look((0, 0, 0), (1, 1, 1), 1.0, 1.0),
    # Daylight: warm highlights, a hint of teal in the shadows, a gentle S-curve.
    "day": look((-0.006, 0.010, 0.026), (1.045, 1.0, 0.935), 1.07, 1.05),
    # Dawn and dusk: golden highlights, plum shadows.
    "golden": look((0.030, 0.004, 0.030), (1.07, 0.985, 0.86), 1.06, 1.08),
    # Night: deep blue shadows, cool highlights, a little less colour.
    "night": look((0.000, 0.016, 0.050), (0.90, 0.985, 1.10), 1.05, 0.88),
    # Rain: overcast and cool, desaturated, green-teal shadows.
    "rain": look((-0.004, 0.018, 0.026), (0.955, 1.0, 1.045), 1.06, 0.80),
    # Snow: clean and bright, faintly blue blacks.
    "snow": look((0.008, 0.014, 0.030), (0.975, 1.0, 1.03), 1.02, 0.94),
}

g = np.linspace(0, 1, N)
for name, fn in LOOKS.items():
    out = np.zeros((N, N * N, 3))
    for b in range(N):
        for gi in range(N):
            for r in range(N):
                out[gi, b * N + r] = fn(np.array([g[r], g[gi], g[b]]))
    Image.fromarray((out * 255 + 0.5).astype("uint8"), "RGB").save(f"assets/luts/{name}.png")
print("ok", list(LOOKS))
