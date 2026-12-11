#!/usr/bin/env python3
"""Pack the raw Blender frames into Godot-ready sprite atlases.

Reads art/bake/out/raw (frames.json plus NAME__INDEX.png) and writes:
  assets/sprites/atlas_N.png      packed pages, at most 2048 x 2048
  assets/sprites/manifest.json    every frame's page, rectangle, pivot and scale
  assets/icons/items/ITEM.png     item icons for the interface

Shadows come out of the bake as black pixels with partial alpha. They are recoloured to
the palette's ink, their faint ambient haze is cut, and they fade out near the frame edge
so no shadow ends in a hard line.

Frames are baked at 128 pixels per tile width and exported smaller to save video memory.
The game draws a tile 64 units wide, so a sprite's node scale is 0.5 / export scale.
"""

import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "art", "bake", "out", "raw")
OUT = os.path.join(ROOT, "assets", "sprites")
ICONS = os.path.join(ROOT, "assets", "icons", "items")
PAGE = 2048
PAD = 3
INK = (0x18, 0x2B, 0x2B)
SHADOW_MAX = 0.6
EDGE_FADE = 16
SCALE = 0.75
# Large pieces seen mostly from a distance.
SMALL_SCALE = 0.625
SMALL = ("bridge_", "platform")

# Sprites that are drawn next to each other share pages, which keeps draw batches long.
GROUPS = [
    ("spruce", "broadleaf", "bush", "tuft", "flowers", "sapling", "stump", "boulder", "rock"),
    ("w_", "cart_", "carry_"),
    ("pile_", "campfire", "lamp", "well", "stakes", "track", "buffer_stop"),
    ("loco", "wagon", "platform", "station"),
    ("forestry_", "sawmill_", "workshop_", "warehouse_"),
    ("quarry_", "stoneyard_", "framing_", "site_"),
    ("cottage_", "hall", "bridge_"),
]


def group_of(name):
    for index, prefixes in enumerate(GROUPS):
        if any(name.startswith(prefix) for prefix in prefixes):
            return index
    return len(GROUPS)


def clean(path):
    image = np.array(Image.open(path).convert("RGBA")).astype(np.float32)
    rgb = image[..., :3]
    alpha = image[..., 3]
    shadow = (rgb.max(axis=-1) <= 2.0) & (alpha > 0)
    height, width = alpha.shape
    ys, xs = np.mgrid[0:height, 0:width]
    edge = np.minimum(np.minimum(xs, width - 1 - xs), np.minimum(ys, height - 1 - ys)).astype(np.float32)
    fade = np.clip(edge / EDGE_FADE, 0.0, 1.0)
    strength = np.clip((alpha - 18.0) / (190.0 - 18.0), 0.0, 1.0)
    strength = strength * strength * (3.0 - 2.0 * strength)
    alpha = np.where(shadow, 255.0 * SHADOW_MAX * strength * fade, alpha)
    for channel in range(3):
        rgb[..., channel] = np.where(shadow, INK[channel], rgb[..., channel])
    out = np.dstack([rgb, alpha]).round().clip(0, 255).astype(np.uint8)
    return out


def resize(pixels, scale):
    if scale == 1.0:
        return pixels
    height, width = pixels.shape[:2]
    size = (max(1, round(width * scale)), max(1, round(height * scale)))
    # Scale premultiplied so transparent pixels do not darken the edges.
    data = pixels.astype(np.float32) / 255.0
    data[..., :3] *= data[..., 3:4]
    channels = [np.array(Image.fromarray(data[..., c]).resize(size, Image.LANCZOS)) for c in range(4)]
    data = np.clip(np.dstack(channels), 0.0, 1.0)
    rgb = np.where(data[..., 3:4] > 1e-4, data[..., :3] / np.maximum(data[..., 3:4], 1e-4), 0.0)
    return (np.dstack([np.clip(rgb, 0, 1), data[..., 3]]) * 255.0).round().astype(np.uint8)


def crop(pixels):
    alpha = pixels[..., 3]
    ys, xs = np.nonzero(alpha > 3)
    if len(xs) == 0:
        return pixels[:1, :1], 0, 0
    x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    return pixels[y0:y1, x0:x1], int(x0), int(y0)


def bleed(pixels):
    """Copy colour into fully transparent neighbours so filtering never pulls in black."""
    rgb = pixels[..., :3].astype(np.float32)
    known = pixels[..., 3] > 0
    for _ in range(PAD):
        total = np.zeros_like(rgb)
        count = np.zeros(known.shape, np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            shifted = np.roll(np.roll(known, dy, 0), dx, 1)
            total += np.roll(np.roll(rgb * known[..., None], dy, 0), dx, 1)
            count += shifted
        grow = (~known) & (count > 0)
        rgb[grow] = total[grow] / count[grow][:, None]
        known = known | grow
    pixels = pixels.copy()
    pixels[..., :3] = rgb.round().clip(0, 255).astype(np.uint8)
    return pixels


class Skyline:
    """Bottom-left skyline packing across as many pages as it takes."""

    def __init__(self):
        self.pages = []
        self.lines = []
        self.add_page()

    def add_page(self):
        self.pages.append(np.zeros((PAGE, PAGE, 4), np.uint8))
        # Each segment is [x, y, width]: the free space above y from x to x + width.
        self.lines.append([[0, 0, PAGE]])

    def _fit(self, line, start, width):
        x = line[start][0]
        if x + width > PAGE:
            return None
        top = 0
        remaining = width
        index = start
        while remaining > 0:
            if index >= len(line):
                return None
            top = max(top, line[index][1])
            remaining -= line[index][2]
            index += 1
        return top

    def _insert(self, page, x, y, width, height):
        line = self.lines[page]
        new = [x, y + height, width]
        out = []
        for segment in line:
            seg_x, seg_y, seg_w = segment
            end = seg_x + seg_w
            if end <= x or seg_x >= x + width:
                out.append(segment)
                continue
            if seg_x < x:
                out.append([seg_x, seg_y, x - seg_x])
            if end > x + width:
                out.append([x + width, seg_y, end - x - width])
        out.append(new)
        out.sort()
        merged = []
        for segment in out:
            if merged and merged[-1][1] == segment[1] and merged[-1][0] + merged[-1][2] == segment[0]:
                merged[-1][2] += segment[2]
            else:
                merged.append(segment)
        self.lines[page] = merged

    def place(self, width, height):
        width += PAD
        height += PAD
        for page in range(len(self.pages)):
            line = self.lines[page]
            best = None
            for start in range(len(line)):
                top = self._fit(line, start, width)
                if top is None or top + height > PAGE:
                    continue
                key = (top + height, line[start][0])
                if best is None or key < best[0]:
                    best = (key, line[start][0], top)
            if best is not None:
                _, x, y = best
                self._insert(page, x, y, width, height)
                return page, x + PAD, y + PAD
        self.add_page()
        return self.place(width - PAD, height - PAD)


def add_diagonal_cargo(meta, manifest):
    """Pack the four intermediate headings on their own compact page."""
    rows = []
    for name in sorted(meta):
        if not name.startswith("carry_diagonal_"):
            continue
        info = meta[name]
        row = []
        for i in range(info["frames"]):
            pixels, x, y = crop(resize(clean(os.path.join(RAW, f"{name}__{i}.png")), SCALE))
            pivot = [coord * SCALE - trim for coord, trim in zip(info["origin"], [x, y])]
            row.append((pixels, pivot))
        rows.append((name, row))
    width = max(sum(pixels.shape[1] + PAD * 2 for pixels, _ in row) for _, row in rows)
    height = sum(max(pixels.shape[0] for pixels, _ in row) + PAD * 2 for _, row in rows)
    page = np.zeros((height, width, 4), np.uint8)
    page_name = "carry_diagonals.png"
    if page_name not in manifest["pages"]:
        manifest["pages"].append(page_name)
    index = manifest["pages"].index(page_name)
    y = PAD
    for name, row in rows:
        x = PAD
        manifest["sprites"][name] = []
        for pixels, pivot in row:
            h, w = pixels.shape[:2]
            page[y:y+h, x:x+w] = pixels
            manifest["sprites"][name].append([index, x, y, w, h, *pivot, SCALE])
            x += w + 2 * PAD
        y += max(pixels.shape[0] for pixels, _ in row) + PAD * 2
    Image.fromarray(bleed(page)).save(os.path.join(OUT, page_name), optimize=True)


def main():
    global RAW
    campaign = "--campaign" in sys.argv
    prefix = "campaign_atlas_" if campaign else "atlas_"
    if campaign:
        RAW = os.path.join(ROOT, "art", "bake", "out", "campaign")
    with open(os.path.join(RAW, "frames.json")) as handle:
        meta = json.load(handle)
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(ICONS, exist_ok=True)
    frames = []
    for name, info in meta.items():
        if name.startswith("icon_") or (not campaign and name.startswith("carry_diagonal_")):
            continue
        for index in range(info["frames"]):
            scale = SMALL_SCALE if name.startswith(SMALL) else SCALE
            pixels = resize(clean(os.path.join(RAW, f"{name}__{index}.png")), scale)
            cropped, x0, y0 = crop(pixels)
            pivot = (round(info["origin"][0] * scale - x0, 1), round(info["origin"][1] * scale - y0, 1))
            frames.append((group_of(name), name, index, cropped, pivot, scale))

    shelf = Skyline()
    sprites = {}
    # Groups in order, tallest first within each, so related sprites share pages.
    for frame in sorted(frames, key=lambda f: (f[0], -f[3].shape[0], -f[3].shape[1], f[1], f[2])):
        group, name, index, pixels, pivot, scale = frame
        height, width = pixels.shape[:2]
        page, x, y = shelf.place(width, height)
        shelf.pages[page][y:y + height, x:x + width] = pixels
        entry = sprites.setdefault(name, [None] * meta[name]["frames"])
        entry[index] = [page, x, y, width, height, pivot[0], pivot[1], scale]

    names = []
    used = 0
    for number, page in enumerate(shelf.pages):
        filename = f"{prefix}{number}.png"
        rows = np.nonzero(page[..., 3].max(axis=1) > 0)[0]
        # Trim unused rows at the bottom of a page, keeping a multiple of 64.
        page = page[:min(PAGE, (int(rows.max()) + PAD + 64) // 64 * 64)]
        Image.fromarray(bleed(page)).save(os.path.join(OUT, filename), optimize=True)
        names.append(filename)
        used += int((page[..., 3] > 0).sum())
    for stale in os.listdir(OUT):
        if stale.startswith(prefix) and stale.endswith(".png") and stale not in names:
            os.remove(os.path.join(OUT, stale))
            if os.path.exists(os.path.join(OUT, stale + ".import")):
                os.remove(os.path.join(OUT, stale + ".import"))

    manifest = {
        "tile_px": 128,
        "note": "Each frame is [page, x, y, width, height, pivot_x, pivot_y, export_scale] in atlas pixels.",
        "pages": names,
        "sprites": sprites,
    }
    if not campaign:
        add_diagonal_cargo(meta, manifest)
    manifest_name = "campaign_manifest.json" if campaign else "manifest.json"
    with open(os.path.join(OUT, manifest_name), "w") as handle:
        json.dump(manifest, handle, separators=(",", ":"), sort_keys=True)

    for name in meta:
        if not name.startswith("icon_"):
            continue
        pixels, _, _ = crop(clean(os.path.join(RAW, f"{name}__0.png")))
        Image.fromarray(pixels).save(os.path.join(ICONS, name[5:] + ".png"), optimize=True)

    print(f"packed {len(frames)} frames into {len(names)} pages, {used / (len(names) * PAGE * PAGE):.0%} covered")


if __name__ == "__main__":
    sys.exit(main())
