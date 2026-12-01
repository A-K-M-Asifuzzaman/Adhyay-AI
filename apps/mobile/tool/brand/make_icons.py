"""Generate Adhyay's app icon, platform icon sets and Play Store feature graphic.

    python3 apps/mobile/tool/brand/make_icons.py

Jamdani tokens (docs/design/JAMDANI.md): indigo hero ground, marigold glyph, a woven
diamond field. The glyph is the Bangla vowel "অ" (first letter of অধ্যায়, "chapter"), set in
Anek Bangla 800 from the bundled OFL font. Requires Pillow with libraqm for Bangla shaping.
"""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

APP = Path(__file__).parents[2]
ROOT = APP.parents[1]
FONT = APP / "assets/fonts/AnekBangla.ttf"
LATIN = APP / "assets/fonts/Inter.ttf"
OUT = ROOT / "docs/design/store"
HERO, INK, MARIGOLD, COTTON = "#1E1758", "#16113A", "#FFB81C", "#F6F1E6"


def font(path, size, weight):
    f = ImageFont.truetype(str(path), size, layout_engine=ImageFont.Layout.RAQM)
    try:
        axes = f.get_variation_axes()
    except OSError:
        return f
    names = [a["name"] if isinstance(a["name"], str) else a["name"].decode() for a in axes]
    f.set_variation_by_axes(
        [weight if n.lower() == "weight" else a["default"] for n, a in zip(names, axes)]
    )
    return f


def diamond(d, cx, cy, r, fill=None, outline=None, width=1):
    d.polygon(
        [(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)],
        fill=fill,
        outline=outline,
        width=width,
    )


def woven_field(d, w, h, step, r, colour, fade_from):
    """Diamond lattice fading in from the lower trailing corner (the HeroPanel motif)."""
    for y in range(-step, h + step, step):
        for i, x in enumerate(range(-step, w + step, step)):
            ox = x + (step // 2 if (y // step) % 2 else 0)
            t = min(1.0, max(0.0, ((ox / w) + (y / h)) - fade_from))
            if t > 0:
                diamond(d, ox, y, max(1, int(r * t)), outline=colour, width=max(1, r // 6))


def icon(size=1024) -> Image.Image:
    img = Image.new("RGB", (size, size), HERO)
    d = ImageDraw.Draw(img)
    woven_field(d, size, size, size // 8, size // 22, "#3A2F86", 0.9)
    # Woven band under the glyph, like the band under every page title.
    band_y = int(size * 0.80)
    for i in range(9):
        diamond(
            d,
            int(size * (0.18 + i * 0.08)),
            band_y,
            size // 40,
            fill=MARIGOLD if i % 2 == 0 else None,
            outline=MARIGOLD,
            width=size // 200 + 1,
        )
    f = font(FONT, int(size * 0.62), 800)
    box = d.textbbox((0, 0), "অ", font=f)
    gw, gh = box[2] - box[0], box[3] - box[1]
    x, y = (size - gw) / 2 - box[0], size * 0.42 - gh / 2 - box[1]
    shadow = size // 64
    d.text((x + shadow, y + shadow), "অ", font=f, fill=INK)
    d.text((x, y), "অ", font=f, fill=MARIGOLD)
    return img


def feature_graphic() -> Image.Image:
    w, h = 1024, 500
    img = Image.new("RGB", (w, h), HERO)
    d = ImageDraw.Draw(img)
    woven_field(d, w, h, 56, 22, "#3A2F86", 0.75)
    mark = icon(300)
    mask = Image.new("L", (300, 300), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 299, 299), radius=56, fill=255)
    d.rounded_rectangle((72, 108, 372, 408), radius=56, fill=INK)  # hard ink shadow
    img.paste(mark, (64, 100), mask)
    title = font(LATIN, 78, 800)
    d.text((410, 120), "Adhyay", font=title, fill=COTTON)
    bn = font(FONT, 46, 700)
    d.text((412, 214), "অধ্যায়", font=bn, fill=MARIGOLD)
    body = font(LATIN, 28, 500)
    d.text((412, 296), "Read your textbook. Ask with citations.", font=body, fill=COTTON)
    d.text((412, 338), "Classes 6–10 · Bangla and English", font=body, fill="#C9C2F0")
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    master = icon(1024)
    master.save(OUT / "icon-1024.png")
    master.resize((512, 512), Image.LANCZOS).save(OUT / "icon-512.png")
    feature_graphic().save(OUT / "feature-graphic-1024x500.png")
    res = APP / "android/app/src/main/res"
    for density, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        master.resize((px, px), Image.LANCZOS).save(res / f"mipmap-{density}/ic_launcher.png")
    iconset = APP / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for image in json.loads((iconset / "Contents.json").read_text())["images"]:
        points = float(image["size"].split("x")[0])
        px = round(points * int(image["scale"][0]))
        # App Store icons must be opaque RGB without alpha.
        master.resize((px, px), Image.LANCZOS).save(iconset / image["filename"])
    print("icons and store graphics written")


if __name__ == "__main__":
    main()
