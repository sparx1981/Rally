"""Bake driver-facing colour and roughness in wheel-local millimetres.
Run with Python 3, NumPy and Pillow. Dimensions follow blender/sandhopper.py.
"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/textures"
SIZE = 768


def bake(name):
    buggy = name == "Steering"
    wood = name.startswith("Wood")
    classic = wood or name == "Bakelite"
    flat = name == "Flat"
    span = 448 if buggy else 384
    # The driver faces +Z. Positive local X is on the left of the screen.
    y, x = (SIZE / 2 - .5 - np.indices((SIZE, SIZE))) * (span / SIZE)
    radius = np.hypot(x, y)
    angle = np.arctan2(x, y)
    rng = np.random.default_rng(42)
    grain = rng.standard_normal(x.shape)
    rgba = np.empty((*x.shape, 4))

    def paint(mask, color, rough, tone=1.0):
        rgba[mask, :3] = (np.asarray(color) * np.asarray(tone)[..., None]
                          if np.isscalar(tone) else np.asarray(color) * tone[mask, None])
        rgba[mask, 3] = 255 * rough

    # Satin spokes, recessed drillings and the machined edges of the boss.
    brush = 1 + .045 * grain + .055 * np.sin(y * 5) + .12 * np.cos(angle * 2 + 1)
    paint(radius >= 0, [164, 173, 175] if classic or buggy else [64, 73, 82], .36, brush)
    rings = (65, 41, 32, 52) if buggy else (44, 32, 21, 37)
    boss, bezel, cap, bolt = rings
    accent = [82, 202, 194] if name == "Concept" else [236, 166, 36]
    paint(radius < boss, [37, 40, 45], .46, brush)
    paint(abs(radius - boss + 2) < .85, [122, 128, 130], .28)
    paint(radius < bezel, [205, 76, 29] if buggy else [113, 111, 103], .31, brush)
    paint(radius < bezel - 2, [48, 43, 39] if classic else [44, 49, 55], .55, brush)
    paint(radius < cap, [21, 23, 27], .61, 1 + grain * .09)
    paint(abs(radius - cap + 2) < .7, accent, .36)
    # Folded paper plane, two faces separated by a strip of enamel.
    u = (y + 10) / 22
    wing = (u >= 0) & (u <= 1) & (abs(x) < 11*(1-u)) & (abs(x) > .8*(1-u))
    wing &= y > -4 - abs(x)*.55
    paint(wing & (x >= 0), accent, .4)
    paint(wing & (x < 0), [238, 224, 184], .4)
    for i in range(6):
        a = i * np.pi / 3
        d = np.hypot(x - bolt*np.cos(a), y - bolt*np.sin(a))
        paint(d < bolt*.145, [15, 16, 20], .56)
        paint(d < bolt*.108, [195, 199, 195], .24, brush)
        paint(d < bolt*.052, [33, 35, 39], .57)
    angles = {"Wood": [0, np.pi], "Utility": [.58, np.pi-.58, -.76, np.pi+.76],
              "Flat": [.25, np.pi-.25], "Concept": [.34, np.pi-.34, -np.pi/2],
              "Steering": [-.16, np.pi+.16, -np.pi/2]}
    for a in angles.get(name, [.11, np.pi-.11, -np.pi/2]):
        for k in range(3):
            dist, size = (83+33*k, 11-k) if buggy else (64+24*k, 7)
            d = np.hypot(x - dist*np.cos(a), y - dist*np.sin(a))
            paint(d < size+1, [144, 150, 151], .29, brush)
            paint(d < size, [17, 19, 23], .64)
    if flat or name == "Concept":
        d = np.hypot(abs(x)-96, y-27)
        paint((abs(abs(x)-95)<22) & (abs(y-26)<15), [26, 28, 33], .55)
        paint(d < 8, accent if not flat else [218, 49, 34], .35, 1 + (y-27)*.025)

    # Undo the dropped radius on the flat-bottom wheel before laying the seam.
    ring = 200 if buggy else 160
    if flat:
        t = angle
        for _ in range(6):
            center_y = y - 44.8 * np.maximum(0, -np.cos(t))**3
            t = np.arctan2(x, center_y)
        radius, angle = np.hypot(x, center_y), t
    r = radius - ring
    rim = r > (-14 if classic else -23)
    if wood:
        ripple = r + .65*np.sin(13*angle+r*.17) + .32*np.cos(angle*27)
        veins = .12*np.sin(3*ripple) + .07*np.cos(1.7*ripple) + .045*grain
        paint(rim, [145, 76, 32] if name == "Wood" else [115, 54, 25], .27,
              1 + veins + .22*np.exp(-((r-4)/2)**2))
    elif classic:
        paint(rim, [40, 34, 32], .22, 1 + .48*np.exp(-((r-3)/2)**2) + grain*.035)
    else:
        s = angle * ring
        leather = 1 + .16*grain + .17*np.cos(r*.15) + .10*np.sin(3*angle)
        paint(rim, [43, 44, 49], .73, leather)
        # Staggered perforations with a pressed lip on the thumb panels.
        holes = np.hypot((s + 3*np.round(r/6)) % 6 - 3, (r+3) % 6 - 3)
        panel = (abs(r-2) < 10) & (abs(angle) > .48) & (abs(angle) < 2.45)
        paint(panel & (holes < 1.65), [75, 76, 81], .64)
        paint(panel & (holes < 1.15), [16, 17, 20], .85)
        for join in (.48, 2.45):
            paint(rim & (abs(abs(angle)-join)*ring < 1.25), [18, 18, 21], .8)
        seam = r + 9
        paint(abs(seam)<2.6, [19, 19, 23], .82)
        thread = [89, 186, 179] if name == "Concept" else [193, 139, 86]
        stitch = abs(seam - (abs((s+5)%10-5)-2.5)*.72)
        paint(stitch < .87, thread, .68, 1 + .12*grain)
        paint(rim & (abs(s)<12), [19, 20, 24], .75)
        paint(rim & (abs(s)<9), accent, .48, 1 + .055*grain)
        paint(rim & (abs(abs(s)-7)<.6), [255, 227, 163], .46)
    rgba[r > 27] = [40, 41, 46, 180]
    Image.fromarray(np.clip(rgba, 0, 255).astype('uint8')).save(OUT / f"wheel_{name}.png")


if __name__ == "__main__":
    for wheel in ("Rally", "Wood", "WoodSmall", "Bakelite", "Flat", "Concept", "Utility", "Steering"):
        bake(wheel)
