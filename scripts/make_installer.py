"""Gestaltet das Fenster des DMG: Hintergrund und Anordnung (Aufruf: make_installer.py).

Schreibt Config/Installer/background.tiff und layout.DS_Store. release.sh legt beide nur
noch ins DMG, das Signieren kommt also ohne fremde Pakete aus.
Nötig sind Pillow und dmgbuild.
"""
import pathlib
import plistlib
import subprocess
import tempfile

import dmgbuild
from ds_store import DSStore
from mac_alias import Alias
from PIL import Image, ImageChops, ImageDraw, ImageFilter

NAME = "Better Trackpad"
WIDTH, HEIGHT = 640, 400
ICON = 128
CELL = (190, 216)
APP, FOLDER = (175, 172), (465, 172)
target = pathlib.Path(__file__).resolve().parent.parent / "Config/Installer"

K = 4  # Größer zeichnen und verkleinern, das glättet die Kanten.


def mask(size, box, radius, width=0):
    image = Image.new("L", size, 0)
    ImageDraw.Draw(image).rounded_rectangle(
        box, radius, fill=None if width else 255, outline=255, width=width)
    return image


def vertical(size, top, bottom):
    ramp = Image.linear_gradient("L").resize(size)
    return Image.composite(Image.new("RGB", size, bottom), Image.new("RGB", size, top), ramp)


def draw():
    size = (WIDTH * K, HEIGHT * K)
    picture = vertical(size, (47, 50, 62), (24, 25, 34))
    # Ein Hauch der Farben aus der App.
    for color, center in (((255, 122, 51), (0, 0)), ((64, 224, 209), (WIDTH, 0)), ((115, 102, 255), (WIDTH / 2, HEIGHT))):
        glow = Image.new("L", (WIDTH, HEIGHT), 0)
        x, y = center
        ImageDraw.Draw(glow).ellipse((x - 190, y - 150, x + 190, y + 150), fill=46)
        picture.paste(Image.new("RGB", size, color), (0, 0), glow.filter(ImageFilter.GaussianBlur(70)).resize(size))

    # Die leeren Zellen des Rasters.
    cells = Image.new("L", size, 0)
    pen = ImageDraw.Draw(cells)
    for column in range(-1, 9):
        for row in range(-1, 6):
            x, y = 15 + column * 76, 16 + row * 74
            pen.rounded_rectangle([v * K for v in (x, y, x + 68, y + 66)], 14 * K, outline=20, width=K)
    picture.paste(Image.new("RGB", size, "white"), (0, 0), cells)

    # Zwei Felder. Unten sind sie hell, denn der Finder schreibt schwarz darauf.
    for (x, y), top, bottom in ((APP, (166, 88, 50), (236, 158, 114)), (FOLDER, (44, 112, 106), (126, 208, 198))):
        box = [v * K for v in (x - CELL[0] / 2, y - 92, x + CELL[0] / 2, y - 92 + CELL[1])]
        shadow = mask(size, box, 30 * K).filter(ImageFilter.GaussianBlur(14 * K)).point(lambda v: v * 0.55)
        picture.paste(Image.new("RGB", size, (0, 0, 0)), (0, 5 * K), shadow)
        field = Image.new("RGB", size)
        field.paste(vertical((int(box[2] - box[0]), int(box[3] - box[1])), top, bottom), (int(box[0]), int(box[1])))
        picture.paste(field, (0, 0), mask(size, box, 30 * K))
        rim = ImageChops.multiply(
            mask(size, box, 30 * K, int(1.5 * K)), Image.linear_gradient("L").resize(size).point(lambda v: 190 - v // 2))
        picture.paste(Image.new("RGB", size, "white"), (0, 0), rim)

    # Der Weg dorthin: Punkte und eine Spitze.
    arrow = Image.new("L", size, 0)
    pen = ImageDraw.Draw(arrow)
    middle, y = (APP[0] + FOLDER[0]) / 2, APP[1]
    for index in range(4):
        x = middle - 30 + index * 13
        pen.ellipse([v * K for v in (x - 3, y - 3, x + 3, y + 3)], fill=110 + index * 40)
    tip = [(middle + 18, y - 13), (middle + 32, y), (middle + 18, y + 13)]
    pen.line([(x * K, y * K) for x, y in tip], fill=245, width=6 * K, joint="curve")
    for x, y in tip:
        pen.ellipse([v * K for v in (x - 3, y - 3, x + 3, y + 3)], fill=245)
    picture.paste(Image.new("RGB", size, "white"), (0, 0), arrow)
    return picture


target.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as folder:
    folder = pathlib.Path(folder)
    picture = draw()
    for scale, name in ((1, "background.png"), (2, "background@2x.png")):
        picture.resize((WIDTH * scale, HEIGHT * scale), Image.LANCZOS).save(folder / name, dpi=(72 * scale, 72 * scale))
    background = target / "background.tiff"
    subprocess.run(
        ["tiffutil", "-cathidpicheck", folder / "background.png", folder / "background@2x.png", "-out", background],
        check=True, capture_output=True)

    # dmgbuild kennt das Format des Finders. Übernommen wird nur seine .DS_Store.
    app = folder / f"{NAME}.app"
    (app / "Contents").mkdir(parents=True)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundlePackageType": "APPL"}))
    image = folder / "layout.dmg"
    dmgbuild.build_dmg(str(image), NAME, settings={
        "files": [str(app)], "symlinks": {"Applications": "/Applications"},
        "background": str(background), "window_rect": ((300, 300), (WIDTH, HEIGHT)),
        "icon_locations": {app.name: APP, "Applications": FOLDER},
        "icon_size": ICON, "text_size": 13, "default_view": "icon-view",
        "hide_extensions": [app.name],
    })
    volume = folder / "volume"
    subprocess.run(["hdiutil", "attach", "-quiet", "-nobrowse", "-readonly", "-mountpoint", volume, image], check=True)
    try:
        (target / "layout.DS_Store").write_bytes((volume / ".DS_Store").read_bytes())
    finally:
        subprocess.run(["hdiutil", "detach", "-quiet", volume], check=True)

# War gerade schon ein DMG der App offen, steht hier „Better Trackpad 1“.
with DSStore.open(str(target / "layout.DS_Store"), "r+") as store:
    view = store["."]["icvp"]
    alias = Alias.from_bytes(view["backgroundImageAlias"])
    alias.volume.posix_path = f"/Volumes/{NAME}"
    alias.volume.disk_image_alias = None
    view["backgroundImageAlias"] = alias.to_bytes()
    store["."]["icvp"] = view
