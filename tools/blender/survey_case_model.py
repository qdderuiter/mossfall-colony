"""The survey case (#476): the portable map case thrown out of the crash, from docs/art-direction/mockups/476/.

Size 0.88 x 0.70 x 0.48 m, origin at the footprint centre on the ground, handle toward -Y. The case's right flank
(-X, the viewer's left in game) carries the map tube. Parts are joined by finish, so the case draws five times:
one mesh per finish, plus the lens `emit_beacon` under the empty `lamp_beacon`.
"""
import math

import bpy

from building_models import BRUSHED, CHARCOAL, CYAN, IVORY, ORANGE, Kit

ALONG_X = (0.0, math.pi / 2.0, 0.0)  # turns a cylinder's axis onto X
ALONG_Y = (math.pi / 2.0, 0.0, 0.0)


def build():
	k = Kit()
	ivory = k.finish("survey_case_shell", IVORY)
	dark = k.finish("survey_case_frame", CHARCOAL)
	orange = k.finish("survey_case_accent", ORANGE)
	steel = k.finish("survey_case_steel", BRUSHED)
	lens = k.finish("emit_beacon", CYAN)

	k.box("shell", (0.76, 0.66, 0.34), (0.0, 0.0, 0.23), ivory, bevel=0.035)
	for x in (-0.34, 0.34):
		for y in (-0.28, 0.28):
			k.box("foot", (0.14, 0.14, 0.08), (x, y, 0.04), dark, bevel=0.015)
			k.box("guard", (0.12, 0.12, 0.34), (x, y, 0.245), dark, bevel=0.03)
	# the belt, in strips just proud of the shell
	for y in (-0.33, 0.33):
		k.box("belt", (0.58, 0.04, 0.07), (0.0, y, 0.21), orange, bevel=0.008)
	for x in (-0.38, 0.38):
		k.box("belt_side", (0.04, 0.46, 0.07), (x, 0.0, 0.21), orange, bevel=0.008)
	# front: two latches and the folding grip in its recess
	for x in (-0.22, 0.22):
		k.box("latch_base", (0.11, 0.04, 0.07), (x, -0.34, 0.31), dark, bevel=0.008)
		k.box("latch", (0.08, 0.05, 0.15), (x, -0.355, 0.24), orange, bevel=0.012)
	k.box("grip_recess", (0.31, 0.04, 0.15), (0.0, -0.325, 0.21), dark, bevel=0.012)
	k.box("grip", (0.28, 0.04, 0.04), (0.0, -0.37, 0.17), steel, bevel=0.01)
	for x in (-0.12, 0.12):
		k.box("grip_arm", (0.04, 0.04, 0.09), (x, -0.36, 0.21), steel, bevel=0.01)
	# right flank: the clipped map tube, its end cap over the compass
	k.cyl("tube", 0.05, 0.42, (-0.40, 0.0, 0.29), steel, rot=ALONG_Y, seg=12)
	for y in (-0.21, 0.21):
		k.cyl("tube_cap", 0.056, 0.05, (-0.40, y, 0.29), dark, rot=ALONG_Y, seg=12)
	for y in (-0.10, 0.10):
		k.cyl("tube_clip", 0.062, 0.05, (-0.40, y, 0.29), dark, rot=ALONG_Y, seg=12)
	# top: the telemetry bezel with its lens, between two open rails
	k.cyl("bezel", 0.16, 0.07, (0.0, 0.0, 0.425), dark, seg=16)
	k.cyl("lens", 0.11, 0.05, (0.0, 0.0, 0.445), lens, seg=16)
	for x in (-0.21, 0.21):
		k.box("rail", (0.04, 0.30, 0.04), (x, 0.0, 0.46), orange, bevel=0.012)
		for y in (-0.13, 0.13):
			k.box("rail_leg", (0.04, 0.04, 0.08), (x, y, 0.42), orange, bevel=0.01)
			k.box("rail_mount", (0.08, 0.07, 0.04), (x, y, 0.405), dark, bevel=0.01)
	# the whip aerial, folded along the rear lid edge
	k.box("whip_foot", (0.07, 0.07, 0.05), (-0.13, 0.26, 0.42), dark, bevel=0.012)
	k.cyl("whip", 0.022, 0.26, (0.0, 0.26, 0.435), dark, rot=ALONG_X, seg=8, bevel=0.0)

	out = [_join(k, mat) for mat in (ivory, dark, orange, steel, lens)]
	out[-1].name = "emit_beacon"
	out.append(k.empty("lamp_beacon", (0.0, 0.0, 0.52)))
	return out


def _join(k, mat):
	"""One mesh of every part with `mat`, bevels applied."""
	parts = [o for o in k.objs if o.type == "MESH" and o.data.materials[0] == mat]
	bpy.ops.object.select_all(action="DESELECT")
	for o in parts:
		o.select_set(True)
		bpy.context.view_layer.objects.active = o
		for modifier in list(o.modifiers):
			# one chamfer is enough at this size; only the shell is rounded. Keeps the cost near the crate's.
			modifier.segments = 2 if o.name.startswith("shell") else 1
			bpy.ops.object.modifier_apply(modifier=modifier.name)
	bpy.context.view_layer.objects.active = parts[0]
	if len(parts) > 1:
		bpy.ops.object.join()
	joined = bpy.context.view_layer.objects.active
	joined.name = mat.name
	k.objs = [o for o in k.objs if o not in parts]
	bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
	return joined


def export(path, export_plain):
	export_plain(build(), path)
