"""The kitchen (#939): a closed 2x2 canteen module with a serving hatch, a striped awning and crates of garden crops.

Built by building_models.py. Every matte finish is baked into vertex colours and shares one material, so the whole
building draws four surfaces plus the fan. Metres, Z up, front -Y, pivot on the ground at the footprint centre.
Shapes follow the approved mockup docs/art-direction/mockups/939-kitchen_b_game.png and 939-kitchen_b_side.png.

Parts that touch overlap by a few millimetres instead of meeting in one plane, because two surfaces in the same plane
flicker. tests/art/test_models.gd checks this.
"""
import math

import bpy

from building_models import BRUSHED, CHARCOAL, CYAN, IVORY, ORANGE, _batch, _join

MATTE = "kitchen_matte"
MATTE_ROUGHNESS = 0.68
OWN_MATERIAL = ("paint_", "emit_")  # name prefixes the game looks for, so these are never merged

# sRGB. Wood, food and roots are lighter than in the mockup: the game camera looks at their shaded side.
BOARD = (0.80, 0.57, 0.35)
WOOD_DARK = (0.58, 0.39, 0.24)
WORKTOP = (0.88, 0.73, 0.54)
IRON = (0.17, 0.18, 0.20)
CLOTH = (0.86, 0.80, 0.68)
PLATE = (0.93, 0.92, 0.88)
BREAD = (0.90, 0.49, 0.17)
CRUST = (1.0, 0.88, 0.60)
STEW = (0.86, 0.38, 0.15)
SOUP = (0.90, 0.66, 0.26)
LEAF = (0.40, 0.74, 0.30)
FIRE_GLOW = (1.0, 0.70, 0.28)
# The three garden crops (#327).
MOSS_BERRY = (0.56, 0.40, 0.90)
SUN_BEAN = (0.95, 0.76, 0.22)
GLOW_ROOT = (0.26, 0.86, 0.90)
HEAP_SHADE = 0.6  # the crop's colour between the pieces on top

GOLDEN_ANGLE = 2.4  # radians; spreads small pieces without visible rows
COUNTER_TOP = 0.84
ROOF_TOP = 1.665  # the raised panel that carries the fan, skylight and chimney
FAN_PIVOT = (-0.62, 0.66, 1.765)  # just under the rim of the fan's ring
FAN_BLADES = 4
FAN_FIRST_YAW = 0.4
FAN_PITCH = 0.25
CHIMNEY_XY = (0.66, 0.78)
CHIMNEY_TOP = 2.12
FIRE_LAMP = (0, 0.05, 1.12)  # inside the hatch, above the counter
CRATE_HEIGHT = 0.17
SLAT = 0.03  # thickness of a crate board


def _ring(k, name, outer, inner, bottom, top, centre, mat, seg):
	"""An open ring with a square section, standing on `bottom`."""
	x, y = centre
	profile = ((outer, bottom), (outer, top), (inner, top), (inner, bottom))
	verts = []
	for i in range(seg):
		a = math.tau * i / seg
		verts += [(x + math.cos(a) * r, y + math.sin(a) * r, z) for r, z in profile]
	faces = []
	for i in range(seg):
		here, there = i * 4, (i + 1) % seg * 4
		faces += [(here + j, there + j, there + (j + 1) % 4, here + (j + 1) % 4) for j in range(3)]
	return _mesh(k, name, verts, faces, mat)


def _mesh(k, name, verts, faces, mat):
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata(verts, [], faces)
	mesh.materials.append(mat)
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	k.objs.append(obj)
	return obj


class Finishes:
	"""The matte paints, plus the three materials the game changes at run time."""

	def __init__(self, k):
		self.ivory = k.finish("ivory", IVORY)
		self.charcoal = k.finish("charcoal", CHARCOAL)
		self.brushed = k.finish("brushed", BRUSHED)
		self.orange = k.finish("orange", ORANGE)
		self.wood = k.mat("wood", BOARD)
		self.wood_dark = k.mat("wood_dark", WOOD_DARK)
		self.worktop = k.mat("worktop", WORKTOP)
		self.iron = k.mat("iron", IRON)
		self.cloth = k.mat("cloth", CLOTH)
		self.plate = k.mat("plate", PLATE)
		self.bread = k.mat("bread", BREAD)
		self.crust = k.mat("crust", CRUST)
		self.stew = k.mat("stew", STEW)
		self.soup = k.mat("soup", SOUP)
		self.leaf = k.mat("leaf", LEAF)
		self.berry = k.mat("berry", MOSS_BERRY)
		self.bean = k.mat("bean", SUN_BEAN)
		self.root = k.mat("root", GLOW_ROOT)
		self.trim = k.finish("paint_kitchen_trim", ORANGE)
		self.fire = k.mat("emit_fire", FIRE_GLOW, emit=0.7)
		self.status = k.finish("emit_status", CYAN)


def _module(k, f):
	"""Plinth, walls and roof slab. The hatch is the gap between the two cheeks."""
	k.box("plinth", (2.82, 2.82, 0.08), (0, 0, 0.05), f.charcoal, bevel=0.03)
	for sx in (-1, 1):
		for sy in (-1, 1):
			k.box("foot", (0.30, 0.30, 0.16), (sx * 1.275, sy * 1.275, 0.08), f.brushed, bevel=0.03)
	k.box("apron", (2.60, 0.77, 0.05), (0, -0.98, 0.10), f.brushed, bevel=0.01)
	k.box("shell", (2.44, 1.86, 0.54), (0, 0.40, 0.34), f.ivory, bevel=0.09)
	k.box("belt", (2.48, 1.90, 0.09), (0, 0.40, 0.64), f.trim, bevel=0.03)
	for side in (-1, 1):
		k.box("cheek", (0.42, 1.86, 0.80), (side * 1.01, 0.40, 1.04), f.ivory, bevel=0.07)
	# Set back from the cheeks' outer face, so the rear wall reads as a panel.
	k.box("rear_wall", (1.80, 0.26, 0.78), (0, 1.175, 1.04), f.ivory, bevel=0)
	k.box("hatch_floor", (1.64, 1.56, 0.05), (0, 0.32, 0.705), f.charcoal, bevel=0)
	k.box("hatch_glow", (1.62, 0.05, 0.72), (0, 0.55, 1.07), f.fire, bevel=0)
	k.box("roof_seam", (2.48, 1.54, 0.06), (0, 0.55, 1.42), f.charcoal, bevel=0.01)
	k.box("roof", (2.54, 1.60, 0.17), (0, 0.55, 1.52), f.ivory, bevel=0.07)
	k.box("roof_border", (2.06, 1.12, 0.05), (0, 0.60, 1.62), f.charcoal, bevel=0.02)
	k.box("roof_panel", (1.94, 1.00, 0.05), (0, 0.60, ROOF_TOP - 0.025), f.ivory, bevel=0.02)


def _roof_fittings(k, f):
	x, y, _z = FAN_PIVOT
	_ring(k, "fan_ring", 0.27, 0.215, ROOF_TOP - 0.02, 1.785, (x, y), f.charcoal, seg=24)
	k.cyl("fan_well", 0.23, 0.04, (x, y, 1.69), f.iron, seg=24, bevel=0)
	k.box("skylight_frame", (0.62, 0.50, 0.08), (0.04, 0.60, 1.69), f.trim, bevel=0.03)
	k.box("skylight", (0.50, 0.38, 0.05), (0.04, 0.60, 1.725), f.fire, bevel=0.012)
	for bar_x in (-0.03, 0.11):
		k.box("skylight_bar", (0.03, 0.40, 0.05), (bar_x, 0.60, 1.74), f.charcoal, bevel=0)
	_chimney(k, f)


def _chimney(k, f):
	x, y = CHIMNEY_XY
	k.cyl("flue_foot", 0.24, 0.10, (x, y, ROOF_TOP + 0.04), f.charcoal, seg=20)
	flue_foot = ROOF_TOP - 0.035
	k.cyl("flue", 0.17, CHIMNEY_TOP - flue_foot, (x, y, (CHIMNEY_TOP + flue_foot) / 2), f.brushed, seg=20, bevel=0)
	k.cyl("flue_band", 0.19, 0.09, (x, y, 1.91), f.trim, seg=20)
	_ring(k, "flue_lip", 0.205, 0.14, CHIMNEY_TOP - 0.04, CHIMNEY_TOP + 0.03, (x, y), f.charcoal, seg=20)
	k.cyl("flue_mouth", 0.155, 0.03, (x, y, CHIMNEY_TOP), f.iron, seg=20, bevel=0)
	for i in range(4):
		a = math.tau * (i + 0.5) / 4
		k.cyl("cap_leg", 0.018, 0.19, (x + math.cos(a) * 0.17, y + math.sin(a) * 0.17, CHIMNEY_TOP + 0.07),
			f.charcoal, seg=5, bevel=0)
	k.cyl("cap", 0.26, 0.09, (x, y, CHIMNEY_TOP + 0.19), f.charcoal, seg=20, r2=0.05, bevel=0.01)


def _stripe(k, left, right, mat, ends):
	"""One awning stripe with a scalloped front. Only the outer edges in `ends` are closed: neighbours share theirs."""
	back_y, back_z, front_y, front_z = -0.22, 1.56, -0.66, 1.36
	thick, hem, drop, curve = 0.035, 0.03, 0.09, 6
	middle, half = (left + right) / 2, (right - left) / 2
	scallop = [(middle + math.cos(math.pi * j / curve) * half, front_z - thick - math.sin(math.pi * j / curve) * drop)
		for j in range(curve + 1)]  # right to left
	n = len(scallop)
	verts = [(x, front_y, z) for x, z in scallop] + [(x, front_y + hem, z) for x, z in scallop]
	verts += [(left, back_y, back_z), (right, back_y, back_z), (right, front_y, front_z), (left, front_y, front_z),
		(left, back_y, back_z - thick), (right, back_y, back_z - thick)]
	top_left, top_right, front_right, front_left, under_left, under_right = range(2 * n, 2 * n + 6)
	faces = [(front_left, front_right, top_right, top_left), (front_right, front_left, *reversed(range(n))),
		tuple(range(n, 2 * n)), (2 * n - 1, under_left, under_right, n)]
	faces += [(j, j + 1, n + j + 1, n + j) for j in range(n - 1)]
	if "left" in ends:
		faces.append((front_left, top_left, under_left, 2 * n - 1, n - 1))
	if "right" in ends:
		faces.append((front_right, 0, n, under_right, top_right))
	_mesh(k, "awning", verts, faces, mat)


def _awning(k, f, stripes=8, half_width=0.98):
	step = 2 * half_width / stripes
	for i in range(stripes):
		left = -half_width + i * step
		ends = ("left",) if i == 0 else ("right",) if i == stripes - 1 else ()
		_stripe(k, left, left + step, f.cloth if i % 2 else f.trim, ends)
	for side in (-1, 1):
		k.beam("awning_arm", (side * 0.94, -0.48, 1.02), (side * 0.94, -0.64, 1.34), 0.02, f.charcoal)


def _serving_bar(k, f):
	k.box("kick", (1.72, 0.38, 0.11), (0, -0.60, 0.155), f.charcoal, bevel=0.01)
	k.box("bar", (1.70, 0.36, 0.64), (0, -0.60, 0.415), f.ivory, bevel=0.04)
	for i in range(4):
		k.box("bar_panel", (0.30, 0.04, 0.30), (-0.60 + i * 0.40, -0.775, 0.44), f.wood, bevel=0.012)
	k.box("counter_shadow", (1.80, 0.56, 0.05), (0, -0.60, 0.74), f.charcoal, bevel=0)
	k.box("counter", (1.86, 0.62, 0.08), (0, -0.62, COUNTER_TOP - 0.04), f.worktop, bevel=0.02)
	_pot(k, f, -0.62, -0.60)
	_meal(k, f, -0.18, -0.72, f.soup, 1)
	_meal(k, f, 0.14, -0.72, f.stew, 2)
	_loaf(k, f, 0.50, -0.70, 0.35)
	_loaf(k, f, 0.62, -0.50, 0.1)


def _pot(k, f, x, y):
	radius, height, seg = 0.175, 0.21, 18
	bottom = COUNTER_TOP - 0.01
	top = bottom + height
	k.cyl("pot", radius, height, (x, y, bottom + height / 2), f.brushed, seg=seg, bevel=0)
	_ring(k, "pot_lip", radius + 0.015, radius - 0.02, top - 0.02, top + 0.025, (x, y), f.charcoal, seg=seg)
	k.cyl("pot_stew", radius - 0.012, 0.03, (x, y, top - 0.003), f.stew, seg=seg, bevel=0)
	for side in (-1, 1):
		k.box("pot_grip", (0.08, 0.10, 0.035), (x + side * (radius + 0.025), y, top - 0.045), f.charcoal, bevel=0)
	_garnish(k, x, y, top + 0.012, 0.026, 0.045, (f.berry, f.bean, f.leaf, f.crust, f.bean, f.leaf))
	k.beam("ladle", (x + 0.04, y - 0.02, top - 0.01), (x + 0.20, y - 0.10, top + 0.20), 0.018, f.wood_dark)


def _garnish(k, x, y, z, size, spread, paints, first_yaw=0.0):
	"""Small bits on food, spiralling outward by `spread` per square root of their number."""
	for i, paint in enumerate(paints):
		a = first_yaw + i * GOLDEN_ANGLE
		r = spread * math.sqrt(i + 0.6)
		k.sphere("garnish", size, (x + math.cos(a) * r, y + math.sin(a) * r, z), paint, scale=(1, 1, 0.7), seg=6)


def _meal(k, f, x, y, food, first_yaw):
	z = COUNTER_TOP
	k.cyl("plate", 0.13, 0.03, (x, y, z + 0.008), f.plate, seg=16, bevel=0)
	k.cyl("bowl", 0.07, 0.06, (x, y, z + 0.045), f.plate, seg=16, r2=0.105, bevel=0)
	k.cyl("food", 0.09, 0.02, (x, y, z + 0.074), food, seg=14, bevel=0)
	_garnish(k, x, y, z + 0.088, 0.022, 0.035, (f.leaf, f.berry, f.crust), first_yaw)


def _loaf(k, f, x, y, yaw):
	loaf = k.sphere("loaf", 0.1, (0, 0, 0), f.bread, scale=(1.7, 0.95, 0.8), seg=12)
	loaf.rotation_euler = (0, 0, yaw)
	loaf.location = (x, y, COUNTER_TOP + 0.05)
	for along in (-0.08, 0.0, 0.08):
		height = COUNTER_TOP + 0.126 - abs(along) * 0.14  # the scores follow the loaf's curved back
		k.box("score", (0.024, 0.12, 0.022), (x + math.cos(yaw) * along, y + math.sin(yaw) * along, height),
			f.crust, rot=(0, 0, yaw + 0.35), bevel=0)


def _crate(k, f, x, y, floor, width, depth, heap):
	"""An open crate of boards standing on `floor`; `heap` is the crop's colour."""
	k.box("crate_floor", (width - 0.02, depth - 0.02, 0.072), (x, y, floor), f.wood_dark, bevel=0)
	for side in (-1, 1):
		for z in (0.05, 0.135):
			k.box("slat", (width, SLAT, 0.07), (x, y + side * (depth - SLAT) / 2, floor + z), f.wood, bevel=0)
			# Runs into the other pair and sits a little higher, so no two boards share a face.
			k.box("slat", (SLAT, depth - SLAT, 0.07), (x + side * (width / 2 - SLAT / 2 - 0.006), y, floor + z + 0.008),
				f.wood, bevel=0)
	shade = k.mat("heap", tuple(channel * HEAP_SHADE for channel in heap))
	k.box("heap", (width - 0.05, depth - 0.05, 0.085), (x, y, floor + 0.088), shade, bevel=0)


def _grid(x, y, columns, rows, step):
	"""Staggered points round (x, y)."""
	return [(x + (i - (columns - 1) / 2 + (0.25 if j % 2 else -0.25)) * step, y + (j - (rows - 1) / 2) * step)
		for j in range(rows) for i in range(columns)]


def _berry_crate(k, f, x, y, floor):
	_crate(k, f, x, y, floor, 0.42, 0.40, MOSS_BERRY)
	z = floor + CRATE_HEIGHT
	spots = [(px, py, z - 0.012 + 0.008 * (i * 5 % 3)) for i, (px, py) in enumerate(_grid(x, y, 4, 4, 0.082))]
	spots += [(px, py, z + 0.054) for px, py in _grid(x, y, 2, 2, 0.095)]
	for i, spot in enumerate(spots):
		# Turned each its own way: two berries with parallel facets would flicker where they touch.
		berry = k.sphere("berry", 0.047, (0, 0, 0), f.berry, seg=8)
		berry.rotation_euler = (0, 0, i * GOLDEN_ANGLE)
		berry.location = spot
	for px, py, yaw in ((0.05, 0.04, 0.5), (-0.10, 0.10, 2.2), (0.09, -0.10, -0.4), (-0.06, -0.08, 1.0)):
		leaf = k.sphere("berry_leaf", 0.055, (0, 0, 0), f.leaf, scale=(1.3, 0.7, 0.25), seg=6)
		leaf.rotation_euler = (0.2, 0, yaw)
		leaf.location = (x + px, y + py, z + (0.095 if abs(px) < 0.06 and py > 0 else 0.05))


def _bean_crate(k, f, x, y, floor):
	_crate(k, f, x, y, floor, 0.40, 0.30, SUN_BEAN)
	# x, y, height above the boards, yaw
	pods = ((-0.09, 0.05, 0.0, 0.3), (0.07, 0.06, 0.0, -0.2), (-0.08, -0.05, 0.0, -0.5), (0.08, -0.05, 0.01, 0.5),
		(0.0, 0.0, 0.03, 1.2), (-0.05, 0.02, 0.05, 0.7), (0.05, -0.01, 0.055, -0.6), (0.0, -0.06, 0.045, 0.1), (0.01, 0.06, 0.05, 0.2))
	for px, py, lift, yaw in pods:
		pod = k.sphere("bean", 0.04, (0, 0, 0), f.bean, scale=(2.3, 0.9, 0.9), seg=8)
		pod.rotation_euler = (0, 0.15 * (-1 if px > 0 else 1), yaw)
		pod.location = (x + px, y + py, floor + CRATE_HEIGHT + lift)


def _root_crate(k, f, x, y, floor):
	_crate(k, f, x, y, floor, 0.40, 0.36, GLOW_ROOT)
	z = floor + CRATE_HEIGHT
	bulbs = ((-0.085, 0.066, 0.0), (0.082, 0.075, 0.006), (-0.080, -0.070, 0.012), (0.086, -0.062, 0.0), (0.0, 0.0, 0.05))
	for i, (px, py, lift) in enumerate(bulbs):
		k.sphere("root", 0.078, (x + px, y + py, z + lift), f.root, scale=(1, 1, 1.1), seg=10)
		for j in range(3):
			yaw = i + math.tau * j / 3
			k.cyl("root_leaf", 0.022, 0.13, (x + px + math.cos(yaw) * 0.028, y + py + math.sin(yaw) * 0.028, z + lift + 0.125),
				f.leaf, rot=(0, 0.45, yaw), seg=5, r2=0.008, bevel=0)


def _wall_panels(k, f):
	"""The menu with the three crops and the status lamp, one on each cheek."""
	front = -0.545
	k.box("menu", (0.26, 0.12, 0.34), (-1.03, front + 0.06, 1.08), f.charcoal, bevel=0.015)
	for i, crop in enumerate((f.berry, f.bean, f.root)):
		k.box("menu_mark", (0.16, 0.04, 0.055), (-1.03, front, 1.18 - i * 0.10), crop, bevel=0)
	k.box("status_panel", (0.27, 0.12, 0.15), (1.03, front + 0.06, 1.10), f.charcoal, bevel=0.015)
	k.box("status_lamp", (0.20, 0.04, 0.08), (1.03, front, 1.10), f.status, bevel=0)


def _bake_finishes(parts):
	"""Moves the matte colours into vertex colours, so the joined mesh needs one material for all of them."""
	shared = bpy.data.materials.get(MATTE)
	if shared is None:
		shared = bpy.data.materials.new(MATTE)
		shared.use_nodes = True
		nodes = shared.node_tree
		bsdf = nodes.nodes["Principled BSDF"]
		bsdf.inputs["Roughness"].default_value = MATTE_ROUGHNESS
		reader = nodes.nodes.new("ShaderNodeVertexColor")
		reader.layer_name = "paint"
		nodes.links.new(reader.outputs["Color"], bsdf.inputs["Base Color"])
	for part in parts:
		finish = part.data.materials[0]
		colour = (1.0, 1.0, 1.0, 1.0)  # a kept material shows its own colour
		if not finish.name.startswith(OWN_MATERIAL):
			colour = tuple(finish.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value)
			part.data.materials[0] = shared
		layer = part.data.color_attributes.new(name="paint", type="FLOAT_COLOR", domain="POINT")
		for vertex in layer.data:
			vertex.color = colour


def _fan(k, f):
	"""One mesh whose origin is the hub: the game turns the node round it."""
	blades = []
	for i in range(FAN_BLADES):
		yaw = FAN_FIRST_YAW + math.tau * i / FAN_BLADES
		blades.append(k.box("blade", (0.17, 0.07, 0.02), (math.cos(yaw) * 0.115, math.sin(yaw) * 0.115, 0),
			f.brushed, rot=(FAN_PITCH, 0, yaw), bevel=0))
	hub = k.cyl("hub", 0.05, 0.06, (0, 0, 0), f.orange, seg=12, bevel=0.01)
	parts = [hub, *blades]
	_bake_finishes(parts)
	_batch(k, *parts)
	hub.name = "anim_fan"
	hub.location = FAN_PIVOT


def build(k):
	f = Finishes(k)
	_module(k, f)
	_roof_fittings(k, f)
	_awning(k, f)
	_serving_bar(k, f)
	_wall_panels(k, f)
	k.box("pallet", (0.44, 0.44, 0.065), (-1.16, -0.98, 0.143), f.wood_dark, bevel=0)
	_berry_crate(k, f, -1.16, -0.98, 0.18)
	_root_crate(k, f, 1.16, -0.86, 0.12)
	_bean_crate(k, f, 1.14, -1.23, 0.12)
	_bake_finishes(k.objs)
	_join(k, "kitchen")
	_fan(k, f)
	k.empty("lamp_fire", FIRE_LAMP)
	k.empty("emit_steam", (*CHIMNEY_XY, CHIMNEY_TOP + 0.25))
