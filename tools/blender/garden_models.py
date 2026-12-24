"""The garden plot and its crops (#327): one empty bed, and one plant per crop and growth stage.

Used by export_glb.py. The game draws nine plants per bed as one MultiMesh, so every plant is a single low-poly mesh.
All matte finishes are baked into vertex colours and share one material; only the paintable caps and the glowing
bulb keep their own. Metres, Z up, front -Y, pivot on the ground (bed) or at soil level (plants).
Shapes follow the approved mockups docs/art-direction/mockups/327-plot_grid.png and 327-plot_scale.png.
"""
import math

import bpy
from mathutils import Euler, Vector

from building_models import CHARCOAL, ORANGE, WOOD, Kit, _join

SOIL_TOP = 0.14  # GardenPlot.SOIL_TOP_M in the game: plants stand on it
EDGE = 1.23  # centre line of the timber edge and the corner posts
ROW_GAP = 0.75  # GardenPlot.PLANT_GAP_M in the game: one furrow behind each plant row
FURROW_OFFSET = 0.36  # from a plant row to the furrow behind it
GOLDEN_ANGLE = 2.4  # radians; spreads leaves and berries evenly without visible rows
MATTE_ROUGHNESS = 0.85
OWN_MATERIAL = ("paint_", "emit_")  # name prefixes the game looks for, so these are never merged

# sRGB
TIMBER = (0.66, 0.48, 0.30)
SOIL = (0.30, 0.20, 0.14)
FURROW = (0.22, 0.14, 0.10)
MOUND = (0.34, 0.23, 0.16)
LEAF = (0.30, 0.62, 0.26)
LEAF_LIGHT = (0.48, 0.74, 0.30)
STEM = (0.34, 0.50, 0.22)
CROP_COLOURS = {"moss_berry": (0.54, 0.41, 0.90), "sun_bean": (1.00, 0.80, 0.16), "glow_root": (0.16, 0.72, 0.80)}
# Lighter than the crop, so the small pips and buds stay readable on dark soil at the game's zoom.
SEED_COLOURS = {"moss_berry": (0.72, 0.60, 1.00), "sun_bean": (1.00, 0.85, 0.30), "glow_root": (0.35, 0.92, 0.95)}
STAGES = ("seed", "sprout", "ripe")
# Moss berry bush as (centre, radius) of its lumps, each flattened by BUSH_FLATTEN.
BUSH = (((0, 0, 0.20), 0.24), ((-0.14, -0.05, 0.14), 0.17), ((0.14, 0.06, 0.15), 0.18), ((0.02, -0.14, 0.13), 0.15))
BUSH_FLATTEN = 0.8


def _matte(k, name, colour):
	return k.mat(name, colour, MATTE_ROUGHNESS)


def _bed(k):
	timber, slate = _matte(k, "timber", TIMBER), k.finish("slate", CHARCOAL)
	caps = k.finish("paint_caps", ORANGE)
	k.box("soil", (2.45, 2.45, SOIL_TOP), (0, 0, SOIL_TOP / 2), _matte(k, "soil", SOIL), bevel=0)
	for row in (-1, 0, 1):
		k.box("furrow", (2.3, 0.16, 0.02), (0, row * ROW_GAP + FURROW_OFFSET, SOIL_TOP), _matte(k, "furrow", FURROW), bevel=0)
	for side in (-1, 1):
		k.box("plank", (2.5, 0.16, 0.24), (0, side * EDGE, 0.12), timber, bevel=0.035)
		k.box("plank", (0.16, 2.5, 0.24), (side * EDGE, 0, 0.12), timber, bevel=0.035)
		for end in (-1, 1):
			k.box("post", (0.24, 0.24, 0.34), (side * EDGE, end * EDGE, 0.17), slate, bevel=0.04)
			k.box("cap", (0.18, 0.18, 0.08), (side * EDGE, end * EDGE, 0.36), caps, bevel=0.02)


def _leaf(k, x, y, z, tilt, yaw, colour, length):
	"""A flat pointed leaf, its middle at (x, y, z), pointing along `yaw` and raised by `tilt` radians."""
	leaf = k.sphere("leaf", 1.0, (0, 0, 0), _matte(k, "leaf", colour), scale=(length, length * 0.5, 0.035), seg=6)
	leaf.rotation_euler = Euler((0, -tilt, yaw))
	leaf.location = (x, y, z)


def _leaf_ring(k, count, radius, z, tilt, colours, length, first_yaw=0.0):
	for i in range(count):
		yaw = first_yaw + math.tau * i / count
		_leaf(k, math.cos(yaw) * radius, math.sin(yaw) * radius, z, tilt, yaw, colours[i % len(colours)], length)


def _seed(k, crop):
	k.sphere("mound", 0.12, (0, 0, 0), _matte(k, "mound", MOUND), scale=(1.1, 1.1, 0.6), seg=10)
	k.sphere("pip", 0.07, (0, 0, 0.09), _matte(k, "pip", SEED_COLOURS[crop]), seg=8)


def _sprout(k, crop):
	height = 0.32 if crop == "sun_bean" else 0.18  # the climber shoots up first
	k.cyl("stem", 0.024, height, (0, 0, height / 2), _matte(k, "stem", STEM), seg=6, bevel=0)
	_leaf_ring(k, 4 if crop == "glow_root" else 2, 0.11, height, 0.4, (LEAF_LIGHT,), 0.14)
	k.sphere("bud", 0.07, (0, 0, height + 0.04), _matte(k, "bud", SEED_COLOURS[crop]), seg=8)


def _bush_surface(direction):
	"""The point where a ray from the bush's middle leaves its outermost lump."""
	origin = Vector((0, 0, 0.12))
	reach = 0.0
	for centre, radius in BUSH:
		# Stretch z so the flattened lump becomes a sphere, then solve the ray-sphere equation.
		stretch = Vector((1, 1, 1 / BUSH_FLATTEN))
		d = direction * stretch
		o = (origin - Vector(centre)) * stretch
		b, c = o.dot(d), o.dot(o) - radius * radius
		root = b * b - d.dot(d) * c
		if root > 0:
			reach = max(reach, (-b + math.sqrt(root)) / d.dot(d))
	return origin + direction * reach


def _ripe_moss_berry(k):
	for centre, radius in BUSH:
		k.sphere("bush", radius, centre, _matte(k, "bush", LEAF), scale=(1, 1, BUSH_FLATTEN), seg=10)
	berry = _matte(k, "berry", CROP_COLOURS["moss_berry"])
	count = 12
	for i in range(count):
		up = 0.95 - 0.75 * i / (count - 1)  # from near the crown down to the sides
		out = math.sqrt(1 - up * up)
		yaw = i * GOLDEN_ANGLE
		k.sphere("berry", 0.055, _bush_surface(Vector((math.cos(yaw) * out, math.sin(yaw) * out, up))), berry, seg=6)


def _ripe_sun_bean(k):
	k.cyl("stake", 0.028, 1.05, (0, 0, 0.525), _matte(k, "stake", WOOD), seg=6, bevel=0)
	for i in range(12):
		yaw = i * GOLDEN_ANGLE
		_leaf(k, math.cos(yaw) * 0.13, math.sin(yaw) * 0.13, 0.12 + i * 0.075, 0.25, yaw, (LEAF, LEAF_LIGHT)[i % 2], 0.14)
	pod = _matte(k, "pod", CROP_COLOURS["sun_bean"])
	for i in range(7):
		yaw = i * GOLDEN_ANGLE + 1.1
		k.sphere("pod", 1.0, (math.cos(yaw) * 0.2, math.sin(yaw) * 0.2, 0.3 + i * 0.1), pod, scale=(0.06, 0.06, 0.15), seg=6)


def _ripe_glow_root(k):
	_leaf_ring(k, 7, 0.19, 0.21, 0.65, (LEAF, LEAF_LIGHT), 0.21, first_yaw=math.pi / 2)
	glow = k.mat("emit_glow_root", CROP_COLOURS["glow_root"], 0.3, emit=0.45)
	k.sphere("bulb", 0.14, (0, 0, 0.09), glow, scale=(1, 1, 1.15), seg=12)
	for i in range(3):
		yaw = math.tau * i / 3 - math.pi / 2  # one bulblet in front, where the camera sees it
		k.sphere("bulblet", 0.06, (math.cos(yaw) * 0.22, math.sin(yaw) * 0.22, 0.04), glow, seg=8)


RIPE = {"moss_berry": _ripe_moss_berry, "sun_bean": _ripe_sun_bean, "glow_root": _ripe_glow_root}
CROP_MODELS = {"crop_%s_%s" % (crop, stage): (crop, stage) for crop in RIPE for stage in STAGES}


def _bake_finishes(k):
	"""Moves every matte part's colour into vertex colours, so the joined mesh needs one material for all of them."""
	shared = bpy.data.materials.new("garden_matte")
	shared.use_nodes = True
	bsdf = shared.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Roughness"].default_value = MATTE_ROUGHNESS
	colour_node = shared.node_tree.nodes.new("ShaderNodeVertexColor")
	colour_node.layer_name = "Garden"
	shared.node_tree.links.new(colour_node.outputs["Color"], bsdf.inputs["Base Color"])
	for part in k.objs:
		finish = part.data.materials[0]
		colour = (1.0, 1.0, 1.0, 1.0)  # a kept material shows its own colour
		if not finish.name.startswith(OWN_MATERIAL):
			colour = tuple(finish.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value)
			part.data.materials[0] = shared
		layer = part.data.color_attributes.new(name="Garden", type="FLOAT_COLOR", domain="POINT")
		for vertex in layer.data:
			vertex.color = colour


def build(name):
	k = Kit()
	if name == "garden_plot":
		_bed(k)
	else:
		crop, stage = CROP_MODELS[name]
		if stage == "seed":
			_seed(k, crop)
		elif stage == "sprout":
			_sprout(k, crop)
		else:
			RIPE[crop](k)
	_bake_finishes(k)
	_join(k, name)
	return k.objs
