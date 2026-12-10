"""Packs rendered colonist frames into the two sprite sheets.

Run inside Blender (no extra Python packages needed):
    g = {}; exec(open(r"<repo>/tools/blender/pack_sheets.py").read(), g)
    g["pack"](r"<out>/frames", r"<repo>/assets/characters")
Rows are directions 0-7, columns are frame 0 (idle) and 1-8 (walk).
"""
import os
import bpy
import numpy as np

CELL, COLS, ROWS = 256, 9, 8


def pack(frames_dir, out_dir):
    """Walk sheets: colonist_color.png / colonist_mask.png (9 x 8)."""
    _pack(frames_dir, out_dir, "", list(range(ROWS)), COLS, CELL)


def pack_mine(frames_dir, out_dir):
    """Mining sheets: colonist_mine_color.png / colonist_mine_mask.png
    (8 swing frames x rows down, right, up, left; 256 x 320 cells)."""
    _pack(frames_dir, out_dir, "mine_", [0, 2, 4, 6], 8, 320)


def _pack(frames_dir, out_dir, prefix, dirs, cols, cell_h):
    for kind in ("color", "mask"):
        rows = len(dirs)
        sheet = np.zeros((rows * cell_h, cols * CELL, 4), dtype=np.float32)  # rows top-down
        for r, d in enumerate(dirs):
            for f in range(cols):
                im = bpy.data.images.load(os.path.join(frames_dir, "%s%s_d%d_f%d.png" % (prefix, kind, d, f)))
                px = np.empty(cell_h * CELL * 4, dtype=np.float32)
                im.pixels.foreach_get(px)
                sheet[r * cell_h:(r + 1) * cell_h, f * CELL:(f + 1) * CELL] = px.reshape(cell_h, CELL, 4)[::-1]
                bpy.data.images.remove(im)
        img = bpy.data.images.new("sheet_" + kind, cols * CELL, rows * cell_h, alpha=True)
        img.alpha_mode = "STRAIGHT"
        img.pixels.foreach_set(sheet[::-1].ravel())
        img.filepath_raw = os.path.join(out_dir, "colonist_%s%s.png" % (prefix, kind))
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
