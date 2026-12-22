"""Draw the CNS icons: a record seen from above, with thin grooves, a shine, the
green label with "CNS" and the hole in the middle.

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

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ICONS_DIR = ROOT / "web" / "icons"
ANDROID_RES = ROOT / "mobile" / "android" / "app" / "src" / "main" / "res"
FONT = ROOT / "mobile" / "assets" / "fonts" / "BricolageGrotesque-800.ttf"
GREEN = (20, 150, 75, 255)  # #14964B
BACKGROUND = (13, 14, 12, 255)  # #0D0E0C
DISC = (38, 41, 37, 255)  # lighter than the background, or the record disappears
GROOVE = (84, 89, 82, 255)
RIM = (150, 156, 147, 255)
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)
MASTER = 1536  # every icon is drawn at this side, then reduced: smooth edges
SUPERSAMPLE = 4

# The record, on a 240 grid
RADIUS = 103
LABEL = RADIUS * 0.40
GROOVES = [RADIUS * (0.90 - 0.079 * i) for i in range(6)]

# Density folder -> scale (classic icon 48 px, adaptive layers 108 px at mdpi)
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def draw_record(size: int, scale: float = 1.0, background=BACKGROUND, themed: bool = False) -> Image.Image:
    """The record on a square of ``background`` (CLEAR for the Android layers).

    ``scale`` is the side of the visible icon compared to the image: 72/108 in the adaptive layers.
    ``themed`` draws it in white only, for Android to colour: solid label with "CNS" cut out.
    """
    unit = MASTER / 240 * scale
    img = themed_record(unit) if themed else full_record(unit, background)
    return img.resize((size, size), Image.LANCZOS)


def full_record(unit: float, background) -> Image.Image:
    img = Image.new("RGBA", (MASTER, MASTER), background)
    draw = ImageDraw.Draw(img)
    disc(draw, RADIUS * unit, DISC)
    ring(draw, RADIUS * unit, RIM, 2.3 * unit)
    for radius in GROOVES:
        ring(draw, radius * unit, GROOVE, 1.35 * unit)
    img.paste(WHITE, (0, 0), shine(unit, 150))
    disc(draw, LABEL * 1.06 * unit, DISC)
    disc(draw, LABEL * unit, GREEN)
    write(draw, unit, WHITE)
    disc(draw, LABEL * 0.15 * unit, BACKGROUND)
    return img


def themed_record(unit: float) -> Image.Image:
    """Only the opacity changes: grooves, letters and hole are see-through."""
    alpha = Image.new("L", (MASTER, MASTER), 0)
    draw = ImageDraw.Draw(alpha)
    disc(draw, RADIUS * unit, 90)
    alpha = ImageChops.add(alpha, shine(unit, 90))
    draw = ImageDraw.Draw(alpha)
    ring(draw, RADIUS * unit, 200, 3 * unit)
    for radius in GROOVES:
        ring(draw, radius * unit, 25, 1.8 * unit)
    disc(draw, LABEL * 1.1 * unit, 0)
    disc(draw, LABEL * unit, 255)
    write(draw, unit, 0)
    disc(draw, LABEL * 0.15 * unit, 0)
    img = Image.new("RGBA", (MASTER, MASTER), WHITE)
    img.putalpha(alpha)
    return img


def box(radius: float, side: float = MASTER) -> list[float]:
    return [side / 2 - radius, side / 2 - radius, side / 2 + radius, side / 2 + radius]


def disc(draw: ImageDraw.ImageDraw, radius: float, fill) -> None:
    draw.ellipse(box(radius), fill=fill)


def ring(draw: ImageDraw.ImageDraw, radius: float, colour, width: float) -> None:
    draw.ellipse(box(radius), outline=colour, width=max(1, round(width)))


def shine(unit: float, strength: int) -> Image.Image:
    """The light on the vinyl: two opposite wedges, fading at the sides, as a mask."""
    mask = Image.new("L", (MASTER, MASTER), 0)
    draw = ImageDraw.Draw(mask)
    steps = 24
    for step in range(steps):
        half = steps - step  # degrees on each side, narrower and brighter at every step
        value = round(strength * ((step + 1) / steps) ** 1.6)
        for angle in (-52, 128):
            draw.pieslice(box(RADIUS * 0.95 * unit), angle - half, angle + half, fill=value)
    return mask.filter(ImageFilter.GaussianBlur(unit))


def write(draw: ImageDraw.ImageDraw, unit: float, fill) -> None:
    """"CNS" in the upper half of the label, above the hole."""
    font = ImageFont.truetype(str(FONT), round(LABEL * 0.56 * unit))
    draw.text((MASTER / 2, MASTER / 2 - LABEL * 0.48 * unit), "CNS", font=font, fill=fill, anchor="mm")


def small_record(size: int) -> Image.Image:
    """The icon of the notifications: white on transparent, without letters (they would not be readable)."""
    img = Image.new("RGBA", (MASTER, MASTER), CLEAR)
    draw = ImageDraw.Draw(img)
    disc(draw, 0.46 * MASTER, WHITE)
    for radius in (0.37, 0.26):  # the shine: two pairs of arcs, thick enough for 24 dp
        for angle in (-52, 128):
            draw.arc(box(radius * MASTER), angle - 32, angle + 32, fill=CLEAR, width=round(0.05 * MASTER))
    disc(draw, 0.10 * MASTER, CLEAR)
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
        # Only the 72 in the middle of 108 are shown, and the circle of 66 always: the record is 62 wide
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
