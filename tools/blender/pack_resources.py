"""Packs rendered resource frames into the game's two sprite sheets.

Plain Python with Pillow and numpy (pip install pillow numpy), run outside Blender:
    python pack_resources.py <frames_dir> <repo>/assets/resources
Reads <type>_v<variant>.png written by resource_sprites.py and writes
  deposits.png: 13 columns (Items.DEPOSIT_SHEET order) x 3 variant rows, 224x256 cells
  trees.png:     3 columns (Items.TREE_SHEET order)    x 3 variant rows, 448x640 cells
"""
import os
import sys
import numpy as np
from PIL import Image

# The shadow catcher leaves a faint grey veil over the whole ground plane
# (sky light blocked by the object), which shows as a dark box in game.
# Shadow-only pixels are pure black; drop the veil and fade them out
# before the cell border so only the real cast shadow remains.
SHADOW_FLOOR = 0.10   # alpha below this (after scaling) is the veil
EDGE_FADE = 32        # px from the cell border where shadows fade to 0


def clean_shadow(im):
    a = np.asarray(im).astype(np.float32)
    rgb, alpha = a[..., :3], a[..., 3] / 255.0
    shadow = rgb.max(axis=2) < 6.0
    h, w = alpha.shape
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)) / EDGE_FADE
    edge = np.clip(edge, 0.0, 1.0)
    edge = edge * edge * (3 - 2 * edge)
    cleaned = np.clip((alpha - SHADOW_FLOOR) / (1.0 - SHADOW_FLOOR), 0.0, 1.0) * edge
    alpha = np.where(shadow, cleaned, alpha)
    a[..., 3] = alpha * 255.0
    a[..., :3] = np.where(shadow[..., None], 0.0, rgb)
    return Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8), "RGBA")

DEPOSITS = ["rock", "iron", "copper", "coal", "bauxite", "sulfur", "crystal",
            "gold", "titanium", "salt", "lithium", "uranium", "plant"]
TREES = ["tree_jungle", "tree_palm", "tree_golden"]
VARIANTS = 3


def pack(frames_dir, out_dir, names, cell, out_name):
    sheet = Image.new("RGBA", (cell[0] * len(names), cell[1] * VARIANTS), (0, 0, 0, 0))
    for col, name in enumerate(names):
        for v in range(VARIANTS):
            im = Image.open(os.path.join(frames_dir, "%s_v%d.png" % (name, v))).convert("RGBA")
            assert im.size == cell, (name, v, im.size)
            im = clean_shadow(im)
            sheet.paste(im, (col * cell[0], v * cell[1]))
    os.makedirs(out_dir, exist_ok=True)
    sheet.save(os.path.join(out_dir, out_name), optimize=True)


if __name__ == "__main__":
    frames, out = sys.argv[1], sys.argv[2]
    pack(frames, out, DEPOSITS, (224, 256), "deposits.png")
    pack(frames, out, TREES, (448, 640), "trees.png")
