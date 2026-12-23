"""Joins the two pictures from tools/car_page_art.gd into the one behind the car choice page:
    python3 tools/car_page_art.py <folder with park.png and stand.png>
    ui/car_park.jpg   1700 x 720 menu units at 1.5 pixels each: the service park out of focus, the turntable sharp
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

FROM = Path(sys.argv[1])
OUT = Path(__file__).resolve().parent.parent / "ui" / "car_park.jpg"
W, H = 3642, 1080
DISC, LIFT = 3.15, 0.42   # as in car_page_art.gd
FOCAL = 540 / math.tan(math.atan(360 / (409.5 / math.tan(math.radians(14)))))


def project(x, y, z):
    """Where a point lands in the picture. The middle of the turntable's top is 0, 0, 0; z runs toward the camera."""
    eye = (0.0, 6.2, 9.8)
    down = math.atan2(eye[1] - 0.6, eye[2])
    dy, dz = y - eye[1], eye[2] - z
    ahead = dz * math.cos(down) - dy * math.sin(down)
    up = dy * math.cos(down) + dz * math.sin(down)
    return W / 2 + FOCAL * x / ahead, H / 2 - FOCAL * up / ahead


def ring(y, r=DISC):
    return [project(r * math.cos(a / 90 * math.pi), y, r * math.sin(a / 90 * math.pi)) for a in range(180)]


def fade(top, bottom):
    """White at the top of the picture going to black: 1 above `top`, 0 below `bottom` (fractions of the height)."""
    strip = Image.new("L", (1, H))
    for y in range(H):
        strip.putpixel((0, y), int(255 * min(max((bottom - y / H) / (bottom - top), 0), 1)))
    return strip.resize((W, H))


park = Image.open(FROM / "park.png").convert("RGB")
stand = ImageEnhance.Color(Image.open(FROM / "stand.png").convert("RGB")).enhance(0.72)
near = park.filter(ImageFilter.GaussianBlur(5))
far = park.filter(ImageFilter.GaussianBlur(11))
back = Image.composite(far, near, fade(0.15, 0.6))
back = ImageEnhance.Color(back).enhance(0.8)
back = Image.blend(back, Image.new("RGB", (W, H), "#e9c48c"), 0.14)   # dusty air between the camera and the tents

shadow = Image.new("L", (W, H), 0)
ImageDraw.Draw(shadow).polygon(ring(-LIFT, DISC + 0.25), fill=165)
shadow = shadow.transform((W, H), Image.AFFINE, (1, 0, -26, 0, 1, -16)).filter(ImageFilter.GaussianBlur(20))
back = Image.composite(Image.new("RGB", (W, H), "#4a2410"), back, shadow)

shape = Image.new("L", (W, H), 0)
draw = ImageDraw.Draw(shape)
for level in range(9):
    draw.polygon(ring(-(LIFT - 0.09) * level / 8), fill=255)   # stops where the rim meets the gravel
picture = Image.composite(stand, back, shape.filter(ImageFilter.GaussianBlur(0.8)))
left = W // 2 - 729   # the car stands 486 units from the left edge
picture.crop((left, 0, left + 2550, H)).save(OUT, quality=88)
