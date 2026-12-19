#!/usr/bin/env python3
"""Android adaptive launcher icon from the happy mascot face
(marketing/app_store/icon/app_icon_happy_1024.png), like make_icons.sh for iOS.

Android masks a 108 dp layer to a circle, squircle or rounded square of about
72 dp, so the full-bleed App Store artwork would lose its ears. The artwork is
therefore shrunk onto a larger canvas whose edges continue its own background
gradient (sampled from the artwork's outer columns), feathered so no seam shows.

Usage: python3 tool/app_icon/make_android_icons.py   (needs Pillow)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "marketing/app_store/icon/app_icon_happy_1024.png"
RES = ROOT / "android/app/src/main/res"
SCALE = 1.45  # canvas / artwork: keeps the ear tips inside the mask
FEATHER = 48  # px of the 1024 artwork blended into the canvas
DENSITIES = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}


def background_layer() -> Image.Image:
    art = Image.open(SRC).convert("RGB")
    w, h = art.size
    size = round(w * SCALE)
    off = (size - w) // 2
    # Gradient: each canvas row takes the average of the artwork's outer
    # columns at the matching row (clamped above and below the artwork).
    canvas = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(canvas)
    for y in range(size):
        sy = min(h - 1, max(0, y - off))
        l, r = art.getpixel((2, sy)), art.getpixel((w - 3, sy))
        draw.line([(0, y), (size, y)], fill=tuple((a + b) // 2 for a, b in zip(l, r)))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rectangle([FEATHER, FEATHER, w - FEATHER, h - FEATHER], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(FEATHER / 2))
    canvas.paste(art, (off, off), mask)
    return canvas


def main() -> None:
    layer = background_layer()
    for density, px in DENSITIES.items():
        d = RES / f"mipmap-{density}"
        d.mkdir(parents=True, exist_ok=True)
        (d / "ic_launcher.png").unlink(missing_ok=True)  # Flutter's default icon
        layer.resize((px, px), Image.LANCZOS).save(d / "ic_launcher_background.png", optimize=True)
        print(f"mipmap-{density}/ic_launcher_background.png {px}px")
    anydpi = RES / "mipmap-anydpi"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<!-- Made by tool/app_icon/make_android_icons.py. The artwork is all background;\n"
        "     a monochrome layer for themed icons is still to do (ANDROID.md, phase 7). -->\n"
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
        '    <foreground android:drawable="@android:color/transparent" />\n'
        "</adaptive-icon>\n"
    )
    # Play Store listing icon (512 x 512, no transparency; Play rounds the corners).
    out = ROOT / "marketing/play_store"
    out.mkdir(parents=True, exist_ok=True)
    Image.open(SRC).convert("RGB").resize((512, 512), Image.LANCZOS).save(out / "icon_512.png", optimize=True)
    print("marketing/play_store/icon_512.png")


if __name__ == "__main__":
    main()
