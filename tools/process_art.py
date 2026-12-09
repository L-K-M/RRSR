#!/usr/bin/env python3
"""Turn generated high-resolution art into game-sized pixel art.

Each entry in tools/art_manifest.json names a raw image and how to treat it:
  sprite  - trim to the opaque area, scale to `height` (or `width`), hard alpha, reduce colours
  tile    - centre square crop, scale to `size`, make seamless in both directions, reduce colours
  strip   - with `trim`, crop to the rows its drawing fills; scale to `width` x `height`, make seamless
            left-right, reduce colours
  sheet   - a grid of `grid` (columns, rows; default 4 x 3) separate things: each trimmed to what is drawn in its
            cell and scaled by the same factor, so that a cell's height becomes `cell`, then laid out again in a
            grid of equal cells, centred in them, and reduced to `colours` together. Cells listed in `skip` are
            left empty. A `pixel_overlay` replaces the top-left part of the processed sheet with
            hand-drawn pixels, including their transparency. With `clear_fringe`, the pixels that end up
            transparent are blanked before the colours are reduced (see clear_fringe).
A tile may `match` another tile: its colours are pulled by `share` (0 to 1) towards that tile's mean colour, so a
second ground of a world sits beside its first.

Usage: tools/.venv/bin/python tools/process_art.py [--sheet out.png] [names...]
"""
import argparse
import json
import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "tools" / "art_manifest.json"


def reduce_colours(img: Image.Image, colours: int) -> Image.Image:
    rgba = img.convert("RGBA")
    alpha = np.array(rgba)[:, :, 3]
    rgb = rgba.convert("RGB").quantize(colors=colours, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    out = np.array(rgb.convert("RGBA"))
    out[:, :, 3] = np.where(alpha >= 128, 255, 0)
    return Image.fromarray(out, "RGBA")


def seamless(img: Image.Image, axes: str = "xy") -> Image.Image:
    """Cross-fade with a half-shifted copy so the edges continue into each other."""
    a = np.array(img.convert("RGBA")).astype(np.float32)
    h, w = a.shape[:2]
    b = a.copy()
    if "x" in axes:
        b = np.roll(b, w // 2, axis=1)
    if "y" in axes:
        b = np.roll(b, h // 2, axis=0)
    wx = 1 - np.abs(np.linspace(-1, 1, w)) if "x" in axes else np.ones(w)
    wy = 1 - np.abs(np.linspace(-1, 1, h)) if "y" in axes else np.ones(h)
    wgt = np.clip(np.outer(wy, wx) * 2.2, 0, 1)[:, :, None]
    out = a * wgt + b * (1 - wgt)
    return Image.fromarray(out.clip(0, 255).astype(np.uint8), "RGBA")


def trim(img: Image.Image) -> Image.Image:
    rgba = img.convert("RGBA")
    a = np.array(rgba)[:, :, 3]
    ys, xs = np.where(a > 40)
    if len(xs) == 0:
        return rgba
    return rgba.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))


def box_down(img: Image.Image, size) -> Image.Image:
    # Premultiplied box filter so transparent pixels don't bleed dark fringes into the colours.
    a = np.array(img.convert("RGBA")).astype(np.float32) / 255.0
    a[:, :, :3] *= a[:, :, 3:4]
    pm = Image.fromarray((a * 255).astype(np.uint8), "RGBA").resize(size, Image.Resampling.BOX)
    b = np.array(pm).astype(np.float32) / 255.0
    al = b[:, :, 3:4]
    b[:, :, :3] = np.where(al > 0.001, b[:, :, :3] / np.maximum(al, 0.001), 0)
    return Image.fromarray((b.clip(0, 1) * 255).astype(np.uint8), "RGBA")


def trim_rows(img: Image.Image, src: str) -> Image.Image:
    """Crop a strip to the rows its drawing fills: those where at least 2% of the pixels are opaque. A thin drawing
    such as a fence would otherwise shrink to a line a pixel wide."""
    alpha = np.array(img)[:, :, 3]
    rows = np.where((alpha >= 128).mean(axis=1) > 0.02)[0]
    if rows.size == 0:
        raise ValueError(f"{src}: nothing is drawn on the strip to trim it to")
    return img.crop((0, int(rows.min()), img.width, int(rows.max()) + 1))


def load_manifest() -> dict:
    return json.loads(MANIFEST.read_text())


def match_mean(img: Image.Image, ref: Image.Image, share: float) -> Image.Image:
    """Scale each colour channel so the image's mean moves `share` of the way to `ref`'s (opaque pixels only)."""
    a = np.array(img.convert("RGBA")).astype(np.float32)
    r = np.array(ref.convert("RGBA")).astype(np.float32)
    own = a[a[:, :, 3] > 0][:, :3].mean(axis=0)
    want = r[r[:, :, 3] > 0][:, :3].mean(axis=0)
    gain = (want / np.maximum(own, 1.0)) ** share
    a[:, :, :3] *= gain
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")


def match_spread(img: Image.Image, ref: Image.Image, share: float) -> Image.Image:
    """Scale each pixel's difference from the image's mean colour so the spread of its brightness (standard
    deviation) moves `share` of the way to `ref`'s (opaque pixels only)."""
    a = np.array(img.convert("RGBA")).astype(np.float32)
    r = np.array(ref.convert("RGBA")).astype(np.float32)
    opaque = a[a[:, :, 3] > 0][:, :3]
    mean = opaque.mean(axis=0)
    own = opaque.mean(axis=1).std()
    want = r[r[:, :, 3] > 0][:, :3].mean(axis=1).std()
    gain = (want / max(own, 1e-3)) ** share
    a[:, :, :3] = mean + (a[:, :, :3] - mean) * gain
    return Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA")


def clear_fringe(img: Image.Image) -> Image.Image:
    """Blanks the colour of every pixel that reduce_colours will leave transparent. box_down rounds the faintest
    pixels of an edge to stray colours, pure magenta or pure blue; reduced together with the pixels that show, they
    can form a palette entry that a pixel which shows is then given."""
    a = np.array(img.convert("RGBA"))
    a[a[:, :, 3] < 128, :3] = 0
    return Image.fromarray(a, "RGBA")


def column_box(img: Image.Image, c: int, cols: int, rows: int) -> tuple[int, int, int, int] | None:
    """The box, within a cell, that holds what is drawn in every cell of column `c`; None if nothing is."""
    cw = img.width / cols
    ch = img.height / rows
    box = None
    for r in range(rows):
        a = np.array(img.crop((round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch))))[:, :, 3]
        ys, xs = np.where(a > 40)
        if len(xs) == 0:
            continue
        b = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    return box


def sheet(img: Image.Image, entry: dict) -> Image.Image:
    """Cuts a sheet into its things, scales them all by one factor and lays them out in equal cells. With "frames",
    each column holds the frames of one animation: all its cells are cut by the one box that holds every frame, so
    the frames keep their places relative to each other. "sizes" scales each column's things further, so kinds
    drawn alike can come out as big as each other really is."""
    cols, rows = entry.get("grid", [4, 3])
    cw = img.width / cols
    ch = img.height / rows
    boxes = [column_box(img, c, cols, rows) for c in range(cols)] if entry.get("frames", False) else None
    scale = entry["cell"] / ch
    out_w = int(np.ceil(cw * scale))
    out_h = entry["cell"]
    atlas = Image.new("RGBA", (out_w * cols, out_h * rows), (0, 0, 0, 0))
    skip = set(entry.get("skip", []))
    for r in range(rows):
        for c in range(cols):
            if r * cols + c in skip:
                continue
            cell = img.crop((round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch)))
            a = np.array(cell)[:, :, 3]
            if not (a > 40).any():
                continue
            thing = cell.crop(boxes[c]) if boxes else trim(cell)
            k = scale * entry.get("sizes", [1.0] * cols)[c]
            w = max(1, min(out_w, round(thing.width * k)))
            h = max(1, min(out_h, round(thing.height * k)))
            small = box_down(thing, (w, h))
            atlas.paste(small, (c * out_w + (out_w - w) // 2, r * out_h + (out_h - h) // 2))
    if entry.get("clear_fringe", False):
        atlas = clear_fringe(atlas)
    atlas = reduce_colours(atlas, entry.get("colours", 24))
    if "pixel_overlay" in entry:
        overlay = Image.open(ROOT / entry["pixel_overlay"]).convert("RGBA")
        if overlay.width > atlas.width or overlay.height > atlas.height:
            raise ValueError("pixel overlay exceeds the sheet")
        atlas.paste(overlay, (0, 0))
    return atlas


def process(entry: dict) -> Image.Image:
    src = Image.open(ROOT / entry["src"])
    kind = entry["kind"]
    colours = entry.get("colours", 16)
    if kind == "sprite":
        img = trim(src)
        if "height" in entry:
            h = entry["height"]
            w = max(1, round(img.width * h / img.height))
        else:
            w = entry["width"]
            h = max(1, round(img.height * w / img.width))
        return reduce_colours(box_down(img, (w, h)), colours)
    if kind == "tile":
        s = min(src.width, src.height)
        img = src.convert("RGBA").crop(((src.width - s) // 2, (src.height - s) // 2, (src.width + s) // 2, (src.height + s) // 2))
        img = box_down(img, (entry["size"], entry["size"]))
        if "match" in entry:
            ref = process(load_manifest()[entry["match"]["tile"]])
            img = match_mean(img, ref, entry["match"]["share"])
            if "spread" in entry["match"]:
                img = match_spread(img, ref, entry["match"]["spread"])
        return reduce_colours(seamless(img, "xy"), colours)
    if kind == "sheet":
        return sheet(src.convert("RGBA"), entry)
    if kind == "strip":
        img = src.convert("RGBA")
        if entry.get("trim", False):
            img = trim_rows(img, entry["src"])
        img = box_down(img, (entry["width"], entry["height"]))
        if entry.get("seam", True):
            img = seamless(img, "x")
        return reduce_colours(img, colours)
    raise ValueError(kind)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="*")
    ap.add_argument("--sheet", help="also write a contact sheet (4x, tiles shown 2x2) for review")
    args = ap.parse_args()
    manifest = json.loads(MANIFEST.read_text())
    done = []
    for name, entry in manifest.items():
        if args.names and name not in args.names:
            continue
        img = process(entry)
        out = ROOT / entry["out"]
        out.parent.mkdir(parents=True, exist_ok=True)
        img.save(out)
        done.append((name, entry, img))
        print(f"{name}: {img.width}x{img.height} -> {entry['out']}")
    if args.sheet and done:
        cells = []
        for name, entry, img in done:
            if entry["kind"] == "tile":
                t = Image.new("RGBA", (img.width * 2, img.height * 2))
                for dx in (0, 1):
                    for dy in (0, 1):
                        t.paste(img, (dx * img.width, dy * img.height))
                img = t
            elif entry["kind"] == "sheet":
                img = img.resize((img.width * 2, img.height * 2), Image.Resampling.NEAREST)
            elif entry["kind"] == "strip":
                t = Image.new("RGBA", (img.width * 3, img.height))
                for dx in range(3):
                    t.paste(img, (dx * img.width, 0))
                img = t
            cells.append(img.resize((img.width * 4, img.height * 4), Image.Resampling.NEAREST))
        cols = 4
        cw = max(c.width for c in cells) + 8
        ch = max(c.height for c in cells) + 8
        rows = (len(cells) + cols - 1) // cols
        sheet = Image.new("RGBA", (cw * cols, ch * rows), (40, 40, 48, 255))
        for i, c in enumerate(cells):
            sheet.alpha_composite(c, ((i % cols) * cw + 4, (i // cols) * ch + 4))
        sheet.save(args.sheet)
        print("sheet", args.sheet)


if __name__ == "__main__":
    main()
