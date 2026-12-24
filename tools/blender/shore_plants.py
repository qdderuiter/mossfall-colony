"""Shoreline scatter kit (#337): reeds, cattails and lily pads, opaque faceted vertex-coloured solids.
Metres, soil (or water) level at z = 0, front -Y, pivot at the footprint centre.
Sizes and colours are the part table of docs/art-direction/mockups/337/spec.md.
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector

from foliage import _lin

COLLAR = _lin("#4A3B28")
BLADE_ROOT = _lin("#1F5A45")
BLADE_MID = _lin("#58A638")
BLADE_TIP = _lin("#9BC946")
BLADE_UPPER = tuple((a + b) / 2 for a, b in zip(BLADE_MID, BLADE_TIP))
STALK = _lin("#58A638")
HEAD = _lin("#6E3F24")
HEAD_LIGHT = _lin("#8C5632")
PAD_TOP = _lin("#5BA83A")
PAD_RIM = _lin("#23664E")
PETAL = _lin("#EAE2D0")
POLLEN = _lin("#E89B2D")

# Reed blades as (yaw degrees, tip reach in metres, bend height, tip height): an upright inner tier and an
# arching outer one. A bend height (the Bezier control point) well above the tip makes the blade arch over; one
# near or below it keeps the blade upright. -90 is the front, left open like a fan. The kit is then stretched to
# REEDS_REACH and REEDS_HEIGHT.
REED_BLADES = [
	(100, .10, .70, .85), (20, .19, .90, .74), (165, .20, .85, .70), (-40, .22, .80, .60),
	(0, .37, 1.00, .40), (55, .34, 1.04, .50), (125, .37, .90, .34), (180, .37, .94, .38),
	(-118, .37, .82, .24), (-62, .37, .74, .20),
]
REEDS_REACH, REEDS_HEIGHT = .37, .85
# Cattail stalks as (x, y, lean x, lean y, tip height): the tallest heads stand forward-right.
STALKS = [
	(.035, -.020, .02, -.02, 1.15), (.075, .015, .15, -.04, 1.02), (-.070, .010, -.15, .02, .98),
	(.000, -.050, -.03, -.09, .88), (-.020, .055, .02, .12, .85),
]
SWORD_LEAVES = [
	(5, .40, 1.06, .46), (48, .34, 1.10, .66), (95, .40, .97, .40), (140, .34, 1.15, .72),
	(182, .40, 1.01, .42), (-122, .40, .87, .28), (-80, .30, .83, .34), (-48, .40, .93, .34),
]
# Lily pads as (x, y, diameter, height, notch yaw degrees), before the group is centred on the origin.
PADS = [(.00, -.07, .48, .045, -125), (-.24, .25, .34, .040, 170), (.37, .10, .26, .040, 30)]
PAD_SIDES = 11
NOTCH = math.radians(38)


class _Solid:
	"""Vertices, vertex colours and faces of one model, built from closed parts."""

	def __init__(self):
		self.verts, self.colours, self.faces = [], [], []

	def point(self, pos, colour, light=1.0):
		self.verts.append(Vector(pos))
		self.colours.append(tuple(min(c * light, 1.0) for c in colour) + (1.0,))
		return len(self.verts) - 1

	def ring(self, centre, radius, sides, colour, axis=Vector((0, 0, 1))):
		u = axis.orthogonal().normalized()
		v = axis.cross(u).normalized()
		return [self.point(Vector(centre) + (u * math.cos(a) + v * math.sin(a)) * radius, colour,
			1.0 + .12 * math.cos(a + 1.0)) for a in (i * math.tau / sides for i in range(sides))]

	def skin(self, lower, upper):
		"""Joins two loops of equal length with quads."""
		n = len(lower)
		for i in range(n):
			j = (i + 1) % n
			self.faces.append((lower[i], lower[j], upper[j], upper[i]))

	def fan(self, ring, tip):
		for i in range(len(ring)):
			self.faces.append((ring[i], ring[(i + 1) % len(ring)], tip))

	def cap(self, ring):
		self.faces.append(tuple(ring))

	def mesh(self, name, material):
		mesh = bpy.data.meshes.new(name)
		mesh.from_pydata(self.verts, [], self.faces)
		attr = mesh.color_attributes.new(name="Shore", type="FLOAT_COLOR", domain="POINT")
		for v, colour in zip(attr.data, self.colours):
			v.color = colour
		bm = bmesh.new()
		bm.from_mesh(mesh)
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)  # every part is closed, so this points them all out
		bm.to_mesh(mesh)
		bm.free()
		mesh.materials.append(_material(material, attr.name))
		obj = bpy.data.objects.new(name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		return obj


def _material(name, layer):
	mat = bpy.data.materials.get(name)
	if mat is None:
		mat = bpy.data.materials.new(name)
		mat.use_nodes = True
		bsdf = mat.node_tree.nodes.get("Principled BSDF")
		bsdf.inputs["Roughness"].default_value = .88
		vertex = mat.node_tree.nodes.new("ShaderNodeVertexColor")
		vertex.layer_name = layer
		mat.node_tree.links.new(vertex.outputs["Color"], bsdf.inputs["Base Color"])
	return mat


def _collar(solid, diameter, height):
	low = solid.ring((0, 0, 0), diameter / 2, 8, COLLAR)
	high = solid.ring((0, 0, height), diameter * .34, 8, COLLAR)
	solid.cap(low)
	solid.skin(low, high)
	solid.fan(high, solid.point((0, 0, height * 1.02), COLLAR, 1.15))


def _blade(solid, yaw, reach, bend_height, tip_height, width, rng):
	"""A leaf that rises from the root and arches over: a triangular cross section (two edges and a back
	ridge, 0.04 m thick) that widens from the root and closes in a pointed tip."""
	a = math.radians(yaw)
	out = Vector((math.cos(a), math.sin(a), 0))
	across = Vector((-out.y, out.x, 0))
	up = Vector((0, 0, 1))
	root = out * .045
	bend = out * (reach * .42) + up * bend_height  # quadratic Bezier control
	end = out * reach + up * tip_height
	loops = []
	for t, w, colour in ((0.0, .80, BLADE_ROOT), (.3, 1.0, BLADE_ROOT), (.58, 1.0, BLADE_MID), (.82, .72, BLADE_UPPER)):
		spot = root * (1 - t) ** 2 + bend * 2 * t * (1 - t) + end * t ** 2 + up * .05 * (1 - t) ** 2
		along = ((bend - root) * (1 - t) + (end - bend) * t).normalized()
		ridge = across.cross(along).normalized()
		if ridge.dot(out) < 0:
			ridge = -ridge
		half = width * w / 2
		value = rng.uniform(.95, 1.06)
		loops.append([solid.point(spot - across * half, colour, value * .84),
			solid.point(spot + ridge * .04 * w, colour, value),
			solid.point(spot + across * half, colour, value * 1.16)])
	solid.cap(loops[0])
	for lower, upper in zip(loops, loops[1:]):
		solid.skin(lower, upper)
	solid.fan(loops[-1], solid.point(end, BLADE_TIP))


def _scale_to(solid, first, reach, height):
	"""Stretches the vertices from `first` on so they span exactly +-reach in x and y and `height` in z. Each side
	of the root is stretched on its own, so the root stays put under the collar."""
	part = solid.verts[first:]
	for axis in (0, 1):
		ahead = reach / max(v[axis] for v in part)
		behind = -reach / min(v[axis] for v in part)
		for v in part:
			v[axis] *= ahead if v[axis] > 0 else behind
	up = height / max(v.z for v in part)
	for v in part:
		v.z *= up


def reeds():
	solid, rng = _Solid(), random.Random("reeds")
	_collar(solid, .34, .08)
	first = len(solid.verts)
	for yaw, reach, bend, tip in REED_BLADES:
		_blade(solid, yaw, reach, bend, tip, rng.uniform(.062, .07), rng)
	_scale_to(solid, first, REEDS_REACH, REEDS_HEIGHT)
	return solid.mesh("reeds", "shore_plant")


def _cattail(solid, x, y, lean_x, lean_y, tip_height):
	"""A stalk with a bevelled seed head (0.10 x 0.26) and a spike (0.08) on top, ending at `tip_height`."""
	foot = Vector((x, y, .02))  # inside the collar, so a leaning stalk's end never dips below the soil
	axis = Vector((lean_x, lean_y, 1)).normalized()
	length = (tip_height - foot.z) / axis.z
	neck = foot + axis * (length - .34)
	low = solid.ring(foot, .025, 5, STALK, axis)
	high = solid.ring(neck, .025, 5, STALK, axis)
	solid.cap(low)
	solid.skin(low, high)
	solid.cap(high)
	rings = [solid.ring(neck + axis * z, r, 6, colour, axis)
		for z, r, colour in ((0.0, .032, HEAD), (.03, .05, HEAD), (.23, .05, HEAD), (.26, .032, HEAD_LIGHT))]
	solid.cap(rings[0])
	for lower, upper in zip(rings, rings[1:]):
		solid.skin(lower, upper)
	solid.cap(rings[-1])
	spike = solid.ring(neck + axis * .255, .02, 4, HEAD_LIGHT, axis)
	solid.cap(spike)
	solid.fan(spike, solid.point(neck + axis * .34, HEAD_LIGHT, 1.1))


def cattails():
	solid, rng = _Solid(), random.Random("cattails")
	_collar(solid, .38, .09)
	for stalk in STALKS:
		_cattail(solid, *stalk)
	first = len(solid.verts)
	for yaw, reach, bend, tip in SWORD_LEAVES:
		_blade(solid, yaw, reach, bend, tip, rng.uniform(.06, .07), rng)
	_scale_to(solid, first, .40, .85)
	return solid.mesh("cattails", "shore_plant")


def _pad(solid, x, y, diameter, height, notch_yaw):
	"""A notched pad with a raised lip: teal side and underside, a slightly sunken green top."""
	radius = diameter / 2
	start = math.radians(notch_yaw) + NOTCH / 2
	angles = [start + i * (math.tau - NOTCH) / (PAD_SIDES - 1) for i in range(PAD_SIDES)]

	def loop(scale, z, colour, shade=0.0):
		ids = [solid.point((x + math.cos(a) * radius * scale, y + math.sin(a) * radius * scale, z), colour,
			1.0 + shade * (i % 2)) for i, a in enumerate(angles)]
		return ids + [solid.point((x, y, z), colour)]  # the notch apex closes the loop

	under = loop(.93, 0.0, PAD_RIM)
	side = loop(1.0, height * .72, PAD_RIM, .1)
	lip = loop(.985, height, PAD_TOP)
	inner = loop(.88, height * .76, PAD_TOP, -.14)
	solid.cap(under)
	solid.skin(under, side)
	solid.skin(side, lip)
	solid.skin(lip, inner)
	solid.cap(inner)


def _petal(solid, centre, yaw, reach, rise, half):
	out = Vector((math.cos(yaw), math.sin(yaw), 0))
	across = Vector((-out.y, out.x, 0))
	up = Vector((0, 0, 1))
	base = centre + out * .012
	a = solid.point(base - across * half * .5, PETAL, .92)
	b = solid.point(base + across * half * .5, PETAL, .92)
	keel = solid.point(centre + out * reach * .62 + up * rise * .3, PETAL, .82)
	left = solid.point(centre + out * reach * .66 + up * rise * .62 - across * half, PETAL, .96)
	right = solid.point(centre + out * reach * .66 + up * rise * .62 + across * half, PETAL, 1.04)
	tip = solid.point(centre + out * reach + up * rise, PETAL, 1.1)
	solid.faces.extend([(a, b, keel), (a, keel, left), (b, right, keel), (left, right, tip),
		(a, left, b), (b, left, right), (keel, left, tip), (keel, tip, right)])


def _lotus(solid, x, y, z):
	centre = Vector((x, y, z))
	for i in range(8):  # open outer ring, 0.18 m across
		_petal(solid, centre, i * math.tau / 8, .09, .07, .027)
	for i in range(6):  # upright inner ring, the top of the 0.12 m blossom
		_petal(solid, centre, (i + .5) * math.tau / 6, .048, .12, .022)
	low = solid.ring(centre + Vector((0, 0, .02)), .036, 6, POLLEN)
	high = solid.ring(centre + Vector((0, 0, .085)), .03, 6, POLLEN)
	solid.cap(low)
	solid.skin(low, high)
	solid.fan(high, solid.point(centre + Vector((0, 0, .1)), POLLEN, 1.15))


def lily_pads():
	solid = _Solid()
	for pad in PADS:
		_pad(solid, *pad)
	_lotus(solid, PADS[0][0], PADS[0][1] - .02, PADS[0][3] * .7)
	mid_x = (min(v.x for v in solid.verts) + max(v.x for v in solid.verts)) / 2
	mid_y = (min(v.y for v in solid.verts) + max(v.y for v in solid.verts)) / 2
	for v in solid.verts:
		v.x, v.y = v.x - mid_x, v.y - mid_y
	return solid.mesh("lily_pads", "lily_pad")


SHORE = {"reeds": reeds, "cattails": cattails, "lily_pads": lily_pads}
