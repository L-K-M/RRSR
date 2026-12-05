#!/usr/bin/env python3
"""Build the app icons from the generated art in art/raw/icon/ (prompts in prompts.json there).

  assets/icon/icon.png            1024 px, transparent around the badge: project, window and macOS icon
  assets/icon/icon.ico            16-256 px: Windows
  assets/icon/android_192.png     legacy Android launcher icon
  assets/icon/android_fg_432.png  adaptive icon foreground (car inside the 66 % safe circle)
  assets/icon/android_bg_432.png  adaptive icon background
  assets/icon/android_mono_432.png  themed (monochrome) icon, Android 13+

Everything is reduced to a coarse pixel grid and a small palette, then scaled up with nearest neighbour, so the
icons keep the crisp pixel look of the game's sprites.

Usage: tools/.venv/bin/python tools/make_icons.py
"""
import pathlib

import numpy as np
from PIL import Image, ImageDraw

from process_art import box_down, reduce_colours, trim

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW = ROOT / "art" / "raw" / "icon"
OUT = ROOT / "assets" / "icon"
NAVY_THRESH = 40


def pixelate(img: Image.Image, grid: int, size: int, colours: int) -> Image.Image:
    """Box-filter down to grid x grid, reduce colours, nearest-neighbour up to size x size."""
    small = reduce_colours(box_down(img, (grid, grid)), colours)
    return small.resize((size, size), Image.Resampling.NEAREST)


def cut_out_border(img: Image.Image) -> Image.Image:
    """Make the flat navy surround (connected to the image edge) transparent, keeping the rounded badge."""
    rgb = img.convert("RGB")
    probe = rgb.copy()
    magic = (255, 0, 255)
    w, h = probe.size
    for xy in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1), (w // 2, 0), (0, h // 2), (w - 1, h // 2), (w // 2, h - 1)]:
        if probe.getpixel(xy) != magic:
            ImageDraw.floodfill(probe, xy, magic, thresh=NAVY_THRESH)
    outside = np.all(np.array(probe) == magic, axis=2)
    out = np.array(img.convert("RGBA"))
    out[:, :, 3] = np.where(outside, 0, 255)
    return Image.fromarray(out, "RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)

    # Full icon: badge with the car, transparent corners. 128 big pixels across reads as chunky pixel art.
    full = cut_out_border(Image.open(RAW / "icon_full.png"))
    full_px = pixelate(full, 128, 1024, 64)
    full_px.save(OUT / "icon.png")
    small = box_down(full, (256, 256))
    small.save(OUT / "icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    box_down(full_px, (192, 192)).save(OUT / "android_192.png")

    # Adaptive foreground: launchers show a circle (or squircle) of about 66 % of the layer; keep the car's far
    # corners within a radius of 0.34 of the layer.
    fg = trim(Image.open(RAW / "icon_fg.png"))
    half_diag = (fg.width ** 2 + fg.height ** 2) ** 0.5 / 2.0
    k = 0.34 * 1024 / half_diag
    fg = fg.resize((round(fg.width * k), round(fg.height * k)), Image.Resampling.LANCZOS)
    layer = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    layer.alpha_composite(fg, ((1024 - fg.width) // 2, (1024 - fg.height) // 2))
    fg_px = pixelate(layer, 144, 432, 40)
    fg_px.save(OUT / "android_fg_432.png")

    bg = Image.open(RAW / "icon_bg.png").convert("RGBA")
    pixelate(bg, 144, 432, 32).save(OUT / "android_bg_432.png")

    mono = np.array(fg_px)
    mono[:, :, :3] = 255
    Image.fromarray(mono, "RGBA").save(OUT / "android_mono_432.png")

    for p in sorted(OUT.glob("*")):
        if p.suffix in (".png", ".ico"):
            print(p.relative_to(ROOT), Image.open(p).size)


if __name__ == "__main__":
    main()
