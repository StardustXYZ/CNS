"""Draw the CNS icons: a record seen from above, with the green label and "CNS" (T22).

Writes the icons of the web app into web/icons/ and those of the Android app into
mobile/android/app/src/main/res/: the classic icon (old Android versions), the two layers of
the adaptive icon (Android shapes it as a circle, squircle…), the single-colour version for
themed icons (Android 13+) and the small white icon of the notifications. The PNG files are
committed, so this runs only when the icon changes. Needs Pillow: pip install -e ".[icone]"

Usage:
    python tools/crea_icone.py
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ICONS_DIR = ROOT / "web" / "icons"
ANDROID_RES = ROOT / "mobile" / "android" / "app" / "src" / "main" / "res"
FONT = ROOT / "mobile" / "assets" / "fonts" / "BricolageGrotesque-800.ttf"
GREEN = (14, 122, 60, 255)  # #0E7A3C
BACKGROUND = (13, 14, 12, 255)  # #0D0E0C
DISC = (5, 6, 5, 255)
GROOVE = (27, 30, 25, 255)
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)
SUPERSAMPLE = 4  # drawn bigger, then reduced: smooth edges

# Density folder -> scale (classic icon 48 px, adaptive layers 108 px at mdpi)
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def draw_record(size: int, scale: float = 1.0, background=BACKGROUND, themed: bool = False) -> Image.Image:
    """The record on a square of ``background`` (CLEAR for the Android layers).

    ``scale`` is the side of the visible icon compared to the image: 72/108 in the adaptive layers.
    ``themed`` draws it in white only, for Android to colour: solid label with "CNS" cut out.
    """
    big = size * SUPERSAMPLE
    img = Image.new("RGBA", (big, big), background)
    draw = ImageDraw.Draw(img)
    unit = big / 240 * scale  # the drawing is designed on a 240 grid
    centre = big / 2

    def disc(radius: float, fill) -> None:
        r = radius * unit
        draw.ellipse([centre - r, centre - r, centre + r, centre + r], fill=fill)

    light, dark = ((255, 255, 255, 110), (255, 255, 255, 50)) if themed else (GROOVE, DISC)
    for radius, fill in ((93.5, light), (82.5, dark), (71.5, light), (59.5, dark)):
        disc(radius, fill)
    disc(41, WHITE if themed else GREEN)
    if not themed:
        write(draw, centre, 24 * unit, WHITE)
        return img.resize((size, size), Image.LANCZOS)
    hole = Image.new("L", (big, big), 255)
    write(ImageDraw.Draw(hole), centre, 24 * unit, 0)
    img.putalpha(ImageChops.multiply(img.getchannel("A"), hole))
    return img.resize((size, size), Image.LANCZOS)


def write(draw: ImageDraw.ImageDraw, centre: float, size: float, fill) -> None:
    font = ImageFont.truetype(str(FONT), round(size))
    draw.text((centre, centre), "CNS", font=font, fill=fill, anchor="mm")


def small_record(size: int) -> Image.Image:
    """The icon of the notifications: white on transparent, without letters (they would not be readable)."""
    big = size * SUPERSAMPLE * 4
    img = Image.new("RGBA", (big, big), CLEAR)
    draw = ImageDraw.Draw(img)
    for radius, fill in ((0.46, WHITE), (0.37, CLEAR), (0.30, WHITE), (0.07, CLEAR)):
        r = radius * big
        draw.ellipse([big / 2 - r, big / 2 - r, big / 2 + r, big / 2 + r], fill=fill)
    return img.resize((size, size), Image.LANCZOS)


def classic(size: int) -> Image.Image:
    """The full icon of old Android versions: rounded square with the record."""
    big = size * SUPERSAMPLE
    mask = Image.new("L", (big, big), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, big - 1, big - 1], radius=big * 0.22, fill=255)
    icon = Image.new("RGBA", (size, size), CLEAR)
    icon.paste(draw_record(size), (0, 0), mask.resize((size, size), Image.LANCZOS))
    return icon


def web_icons() -> None:
    ICONS_DIR.mkdir(parents=True, exist_ok=True)
    for size in (192, 512):
        draw_record(size).save(ICONS_DIR / f"icon-{size}.png", optimize=True)
    # Android crops "maskable" icons to a circle or a rounded shape: smaller drawing, same background
    draw_record(512, scale=0.88).save(ICONS_DIR / "icon-maskable-512.png", optimize=True)
    print(f"Icone del web salvate in {ICONS_DIR}")


def android_icons() -> None:
    for name, density in DENSITIES.items():
        folder = ANDROID_RES / f"mipmap-{name}"
        folder.mkdir(parents=True, exist_ok=True)
        classic(round(48 * density)).save(folder / "ic_launcher.png", optimize=True)
        layer = round(108 * density)
        Image.new("RGBA", (layer, layer), BACKGROUND).save(folder / "ic_launcher_background.png", optimize=True)
        # Only the 72 in the middle of 108 are shown, and the circle of 66 always: the record is 56 wide
        draw_record(layer, 72 / 108, background=CLEAR).save(folder / "ic_launcher_foreground.png", optimize=True)
        draw_record(layer, 72 / 108, background=CLEAR, themed=True).save(
            folder / "ic_launcher_monochrome.png", optimize=True)
        # Notifications: 24 dp, white on transparent (Android colours it), almost edge to edge
        small = ANDROID_RES / f"drawable-{name}"
        small.mkdir(parents=True, exist_ok=True)
        small_record(round(24 * density)).save(
            small / "ic_notifica.png", optimize=True)

    adaptive = ANDROID_RES / "mipmap-anydpi-v26"
    adaptive.mkdir(parents=True, exist_ok=True)
    (adaptive / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    print(f"Icone di Android salvate in {ANDROID_RES}")


def main() -> None:
    web_icons()
    if ANDROID_RES.is_dir():
        android_icons()


if __name__ == "__main__":
    main()
