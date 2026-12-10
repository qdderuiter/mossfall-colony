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
    for kind in ("color", "mask"):
        sheet = np.zeros((ROWS * CELL, COLS * CELL, 4), dtype=np.float32)  # rows top-down
        for d in range(ROWS):
            for f in range(COLS):
                im = bpy.data.images.load(os.path.join(frames_dir, "%s_d%d_f%d.png" % (kind, d, f)))
                px = np.empty(CELL * CELL * 4, dtype=np.float32)
                im.pixels.foreach_get(px)
                sheet[d * CELL:(d + 1) * CELL, f * CELL:(f + 1) * CELL] = px.reshape(CELL, CELL, 4)[::-1]
                bpy.data.images.remove(im)
        img = bpy.data.images.new("sheet_" + kind, COLS * CELL, ROWS * CELL, alpha=True)
        img.alpha_mode = "STRAIGHT"
        img.pixels.foreach_set(sheet[::-1].ravel())
        img.filepath_raw = os.path.join(out_dir, "colonist_%s.png" % kind)
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
