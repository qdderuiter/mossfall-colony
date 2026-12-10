"""Packs rendered resource frames into the game's two sprite sheets.

Plain Python with Pillow (pip install pillow), run outside Blender:
    python pack_resources.py <frames_dir> <repo>/assets/resources
Reads <type>_v<variant>.png written by resource_sprites.py and writes
  deposits.png: 13 columns (Items.DEPOSIT_SHEET order) x 3 variant rows, 224x256 cells
  trees.png:     3 columns (Items.TREE_SHEET order)    x 3 variant rows, 448x640 cells
"""
import os
import sys
from PIL import Image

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
            sheet.paste(im, (col * cell[0], v * cell[1]))
    os.makedirs(out_dir, exist_ok=True)
    sheet.save(os.path.join(out_dir, out_name), optimize=True)


if __name__ == "__main__":
    frames, out = sys.argv[1], sys.argv[2]
    pack(frames, out, DEPOSITS, (224, 256), "deposits.png")
    pack(frames, out, TREES, (448, 640), "trees.png")
