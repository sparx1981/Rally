"""Sidewall lettering ring for the tyres: 'Polymorphic Studio' printed along an arc, as a transparent 512x512 texture.

    python3 tools/blender/make_tyre_text.py        (needs Pillow; any bold sans font)
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont

TEXT = "POLYMORPHIC STUDIO"
FONT = "/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf"
S = 1024
out = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "textures", "tyre_text.png")
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
font = ImageFont.truetype(FONT, 78)
radius = S * 0.5 * 0.74          # the lettering sits on the sidewall, at 74% of the tyre radius
span = math.radians(150)
widths = [font.getlength(ch) + 7 for ch in TEXT]
total = sum(widths)
ang = math.pi / 2 + span / 2   # start on the upper left, run clockwise over the top
for ch, w in zip(TEXT, widths):
    a = ang - (w / 2) / total * span
    layer = Image.new("RGBA", (140, 140), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.text((70, 70), ch, font=font, fill=(236, 232, 222, 235), anchor="mm")
    rot = layer.rotate(math.degrees(a) - 90, resample=Image.BICUBIC)
    x = S / 2 + math.cos(a) * radius
    y = S / 2 - math.sin(a) * radius
    img.alpha_composite(rot, (int(x - 70), int(y - 70)))
    ang -= w / total * span
img.resize((512, 512), Image.LANCZOS).save(out)
print("wrote", os.path.abspath(out))
