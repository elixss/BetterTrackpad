"""Zeichnet das App-Symbol als AppIcon.iconset (Aufruf: make_icon.py ZIELORDNER)."""
import pathlib
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 1024
target = pathlib.Path(sys.argv[1])
target.mkdir(parents=True, exist_ok=True)


def rounded(box, radius):
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius, fill=255)
    return mask


icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))
body = rounded((100, 100, 924, 924), 186)
gradient = Image.linear_gradient("L").resize((S, S))
fill = Image.composite(
    Image.new("RGB", (S, S), (18, 20, 34)), Image.new("RGB", (S, S), (52, 58, 92)), gradient
).convert("RGBA")
icon.paste(fill, (0, 0), body)

strips = [
    ((220, 292, 804, 372), (255, 122, 51)),
    ((220, 392, 300, 732), (255, 209, 51)),
    ((724, 392, 804, 732), (64, 224, 209)),
    ((320, 652, 704, 732), (77, 217, 102)),
]
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
draw = ImageDraw.Draw(glow)
for box, color in strips:
    draw.rounded_rectangle(box, 30, fill=color + (255,))
soft = glow.filter(ImageFilter.GaussianBlur(26))
soft.putalpha(ImageChops.multiply(soft.getchannel("A"), body))
icon = Image.alpha_composite(icon, soft)
icon = Image.alpha_composite(icon, glow)

for size in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        suffix = "@2x" if scale == 2 else ""
        icon.resize((size * scale,) * 2, Image.LANCZOS).save(
            target / f"icon_{size}x{size}{suffix}.png")
