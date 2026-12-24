"""Bare geothermal vent (#242): a jagged hot crack through basalt slabs that lift towards it.

Metres, ground at z = 0, front -Y, pivot at the centre of the 2x2 cell footprint. Shape reference:
docs/art-direction/mockups/242-vent_b_game.png. Exports two meshes, so a vent stays cheap to draw:
- `geothermal_vent`  all stone, one vertex-coloured material.
- `emit_lava`        the melt, one `emit_` material per heat step.
and the empty `emit_steam`, where the game starts its steam.

The crack runs along the u axis with v across it; `_to_ground` bends that plan into the crooked crack.
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector, geometry, noise

from building_models import _lin

SEED = 242
REACH = 1.38  # nothing lies further from the centre than this; the footprint's half side is 1.47
CRACK_YAW = 0.42  # radians from the x axis, so the game camera looks into the crack at a slant
CRACK_HALF_LENGTH = 0.98
SLAB_REACH = 1.17  # slabs end here, rubble goes on to REACH
LAVA_Z = 0.045  # above the ground, so uneven terrain never covers the melt
SUNK_Z = -0.12  # skirts end this far below ground, so a slope shows no gap
SEAM_HEAT_REACH = 0.30  # distance from the crack at which the seams between slabs have gone cold
MAX_SLAB_Z = 0.33

# sRGB, dark to light where there are several. Warmer and lighter than the mockup, because the game's sky light
# turns shaded faces dark blue.
BASALT = ((0.24, 0.205, 0.205), (0.315, 0.275, 0.275), (0.39, 0.345, 0.34), (0.49, 0.44, 0.43))
SCORIA = ((0.46, 0.255, 0.20), (0.66, 0.34, 0.24))  # rock baked red by the heat
SINTER = ((0.84, 0.75, 0.64), (0.98, 0.91, 0.80))  # pale mineral crust
SULPHUR = ((0.96, 0.74, 0.16), (1.0, 0.88, 0.32))
GRAVEL = ((0.27, 0.23, 0.215), (0.345, 0.295, 0.27))
LAVA = (("emit_lava_deep", (0.72, 0.17, 0.04)), ("emit_lava_mid", (0.95, 0.40, 0.08)), ("emit_lava_hot", (1.0, 0.70, 0.25)))

# Crystal tufts as (u, side of the crack, crystal count, length, colours). Each stands on the slab nearest to that spot.
CRYSTALS = (
	(-0.42, 1, 7, 0.155, SULPHUR), (0.34, -1, 7, 0.155, SULPHUR), (0.70, 1, 5, 0.135, SINTER),
	(-0.70, -1, 5, 0.135, SINTER), (0.10, 1, 5, 0.135, SINTER),
)
# Cooled crust floating on the melt as (u, radius).
RAFTS = ((-0.55, 0.055), (-0.18, 0.075), (0.16, 0.055), (0.45, 0.065))
# Large rubble as (angle in radians, distance, radius).
BOULDERS = (
	(1.90, 1.10, 0.15), (2.16, 1.22, 0.08), (1.62, 1.22, 0.07), (4.95, 1.08, 0.16), (5.24, 1.18, 0.10),
	(4.68, 1.24, 0.07), (3.45, 1.17, 0.12), (0.30, 1.15, 0.13), (0.08, 1.25, 0.07), (2.75, 1.17, 0.09), (5.85, 1.20, 0.10),
)
PEBBLES = 34


def _wobble(x, y, layer=0.0, scale=1.0):
	"""Smooth noise of about -0.6 to 0.6. Each `layer` is independent of the others."""
	return noise.noise(Vector((x * scale, y * scale, layer * scale + 3.7)))


def _smooth(low, high, x):
	t = min(max((x - low) / (high - low), 0.0), 1.0)
	return t * t * (3 - 2 * t)


def _tone(tones, value):
	return tones[min(max(int(value), 0), len(tones) - 1)]


# ---------------------------------------------------------------- crack plan

def _turned(x, y, angle):
	return Vector((x * math.cos(angle) - y * math.sin(angle), x * math.sin(angle) + y * math.cos(angle)))


def _crack_mid(u):
	return 0.13 * math.sin(u * 3.1) + 0.05 * math.sin(u * 9.0 + 1.0)


def _crack_half_width(u):
	if abs(u) >= CRACK_HALF_LENGTH:
		return 0.0
	return (0.14 + 0.045 * math.sin(u * 7 + 0.6)) * (1 - (abs(u) / CRACK_HALF_LENGTH) ** 2.2)


def _to_ground(plan):
	"""(u, v) of the slab plan, where the crack is the line v = 0, to (x, y). Opens that line and bends it."""
	u, v = plan
	side = 1 if v >= 0 else -1
	bend = _crack_mid(u) * (1 - _smooth(0.3, 1.2, abs(v)))
	opening = _crack_half_width(u) * (1 - _smooth(0.5, 1.25, abs(v)))
	return _turned(u, bend + side * (opening + abs(v)), CRACK_YAW)


def _crack_distance(x, y):
	"""Metres outside the crack, 0 in it."""
	u, v = _turned(x, y, -CRACK_YAW)
	past_end = max(0.0, abs(u) - CRACK_HALF_LENGTH * 0.85)
	return max(0.0, abs(v - _crack_mid(u)) - _crack_half_width(u)) + past_end * 1.7


# ---------------------------------------------------------------- mesh building

class _Stone:
	"""Vertices and faces of the one stone mesh, with a flat colour per face."""

	def __init__(self, rng):
		self.rng = rng
		self.verts, self.faces, self.colours = [], [], []

	def points(self, points):
		first = len(self.verts)
		self.verts.extend(Vector(p) for p in points)
		return list(range(first, len(self.verts)))

	def face(self, corners, colour):
		self.faces.append(tuple(corners))
		light = self.rng.uniform(0.93, 1.07)
		self.colours.append(tuple(min(c * light, 1.0) for c in _lin(colour)) + (1.0,))

	def normal(self, corners):
		a, b, c = (self.verts[i] for i in corners[:3])
		return (b - a).cross(c - a).normalized()

	def mesh(self, name):
		mesh = bpy.data.meshes.new(name)
		mesh.from_pydata(self.verts, [], self.faces)
		layer = mesh.color_attributes.new(name="Stone", type="FLOAT_COLOR", domain="CORNER")
		for polygon in mesh.polygons:
			for corner in polygon.loop_indices:
				layer.data[corner].color = self.colours[polygon.index]
		mat = bpy.data.materials.new("vent_stone")
		mat.use_nodes = True
		bsdf = mat.node_tree.nodes["Principled BSDF"]
		bsdf.inputs["Roughness"].default_value = 0.92
		vertex = mat.node_tree.nodes.new("ShaderNodeVertexColor")
		vertex.layer_name = layer.name
		mat.node_tree.links.new(vertex.outputs["Color"], bsdf.inputs["Base Color"])
		mesh.materials.append(mat)
		return _link(name, mesh)


def _link(name, data):
	obj = bpy.data.objects.new(name, data)
	bpy.context.scene.collection.objects.link(obj)
	return obj


def _lava_material(name, colour):
	"""Glows in exactly `colour`: a black base, so the sun adds nothing to it."""
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
	bsdf.inputs["Roughness"].default_value = 1.0
	bsdf.inputs["Emission Color"].default_value = (*_lin(colour), 1)
	bsdf.inputs["Emission Strength"].default_value = 1.0
	return mat


# ---------------------------------------------------------------- parts

def _triangles(spacing, keep, rng):
	"""A jittered triangle grid over the patch: points `spacing` apart where `keep(x, y)` holds, as (points, triangles)."""
	points = []
	steps = int(REACH / spacing) + 2
	for i in range(-steps, steps + 1):
		for j in range(-steps, steps + 1):
			x = (i + 0.5 * (j % 2) + rng.uniform(-0.3, 0.3)) * spacing
			y = (j * 0.866 + rng.uniform(-0.3, 0.3)) * spacing  # 0.866 = sin 60, rows of even triangles
			if keep(x, y):
				points.append(Vector((x, y)))
	points, _, triangles, *_ = geometry.delaunay_2d_cdt(points, [], [], 0, 1e-6)
	return points, triangles


def _lava(rng):
	"""The melt: a flat glowing sheet in the crack that also shows in the seams beside it."""
	points, triangles = _triangles(0.085, lambda x, y: _crack_distance(x, y) < SEAM_HEAT_REACH, rng)
	verts = [(p.x, p.y, LAVA_Z + 0.03 * _wobble(p.x, p.y, 0, 5)) for p in points]
	faces, steps = [], []
	for triangle in triangles:
		x, y = (sum(points[i][axis] for i in triangle) / 3 for axis in (0, 1))
		outside = _crack_distance(x, y)
		if outside >= SEAM_HEAT_REACH:
			continue  # Delaunay also fills the hollows of the outline
		a, b, c = (points[i] for i in triangle)
		faces.append(tuple(triangle) if (b - a).cross(c - a) > 0 else tuple(reversed(triangle)))
		u, v = _turned(x, y, -CRACK_YAW)
		if outside > 0:
			steps.append(1 if outside < 0.16 and _wobble(x, y, 1, 9) > 0.05 else 0)
		else:
			off_middle = abs(v - _crack_mid(u)) / max(_crack_half_width(u), 0.02)
			heat = 2.75 - 1.1 * off_middle - 0.7 * abs(u) + 2.2 * _wobble(x, y, 1, 9)
			steps.append(_tone((0, 1, 2), heat))
	mesh = bpy.data.meshes.new("emit_lava")
	mesh.from_pydata(verts, [], faces)
	for name, colour in LAVA:
		mesh.materials.append(_lava_material(name, colour))
	mesh.polygons.foreach_set("material_index", steps)
	return _link("emit_lava", mesh)


def _gravel_bed(stone, rng):
	"""Dark grit under the slabs. Its wandering edge dips below the ground."""
	def height(x, y):
		rim = 1.24 + 0.16 * _wobble(x, y, 9, 2)
		return 0.03 + 0.03 * _wobble(x, y, 0, 5) + (SUNK_Z - 0.03) * _smooth(rim - 0.2, rim + 0.08, math.hypot(x, y))
	points, triangles = _triangles(0.17, lambda x, y: math.hypot(x, y) < REACH - 0.02, rng)
	ids = stone.points((p.x, p.y, height(p.x, p.y)) for p in points)
	for triangle in triangles:
		x, y = (sum(points[i][axis] for i in triangle) / 3 for axis in (0, 1))
		if _crack_distance(x, y) < 0.12 or max(stone.verts[ids[i]].z for i in triangle) < 0:
			continue  # the melt covers it, or the ground does
		a, b, c = (points[i] for i in triangle)
		corners = triangle if (b - a).cross(c - a) > 0 else reversed(triangle)
		stone.face([ids[i] for i in corners], _tone(GRAVEL, 1 + 2 * _wobble(x, y, 1, 9)))


def _clip(polygon, normal, limit):
	"""The part of a 2D polygon where p.normal <= limit."""
	kept = []
	for i, p in enumerate(polygon):
		q = polygon[(i + 1) % len(polygon)]
		a, b = p.dot(normal) - limit, q.dot(normal) - limit
		if a <= 0:
			kept.append(p)
		if a * b < 0:
			kept.append(p.lerp(q, a / (a - b)))
	return kept


def _slab_plans(rng):
	"""Voronoi cells of random points, cut along the crack: counterclockwise polygons in (u, v)."""
	sites = []
	for _ in range(4000):
		angle, distance = rng.uniform(0, math.tau), math.sqrt(rng.random()) * SLAB_REACH
		p = Vector((math.cos(angle) * distance, math.sin(angle) * distance))
		# Slabs at the crack stay narrow. Further out their size varies a lot, which keeps them from looking laid.
		gap = 0.245 if abs(p.y) < 0.42 else rng.uniform(0.20, 0.42)
		if abs(p.y) > 0.09 and all((p - q).length > gap for q in sites):
			sites.append(p)
	for site in sites:
		plan = [Vector(c) for c in ((-2, -2), (2, -2), (2, 2), (-2, 2))]
		for other in sites:
			if other is not site:
				normal = (other - site).normalized()
				plan = _clip(plan, normal, normal.dot((other + site) / 2))
		plan = _clip(plan, Vector((0, -1 if site.y > 0 else 1)), 0.0)
		for i in range(14):
			angle = math.tau * i / 14
			plan = _clip(plan, Vector((math.cos(angle), math.sin(angle))), SLAB_REACH + 0.07 * math.sin(i * 2.3))
		if len(plan) >= 3:
			yield plan


class _Slab:
	"""One broken plate: its outline on the ground, and the tilted plane of its top."""

	def __init__(self, plan, rng):
		centre = sum(plan, Vector((0, 0))) / len(plan)
		# 1 at the crack, 0 where the ground is undisturbed.
		self.lift = (1 - _smooth(0.05, 0.62, abs(centre.y))) * (1 - _smooth(0.75, 1.15, abs(centre.x)))
		self.edge = _smooth(0.55, 1.05, centre.length)
		if _crack_distance(*_to_ground(centre)) < SEAM_HEAT_REACH:
			self.edge = 0.0  # plates over the melt stay whole, or the crack would open into a puddle
		self.plan_centre = centre
		seam = rng.uniform(0.016, 0.03) + 0.012 * self.lift + 0.05 * self.edge * rng.random()
		corners = [p + (centre - p).normalized() * min((centre - p).length * 0.45, seam) for p in self._kinked(plan)]
		self.outline = [_to_ground(p) for p in corners]
		self.centre = sum(self.outline, Vector((0, 0))) / len(self.outline)
		if self.edge > 0.2:  # loose plates have shifted, so their seams no longer run parallel
			turn, size = rng.uniform(-0.3, 0.3) * self.edge, 1 - rng.uniform(0.0, 0.2) * self.edge
			self.outline = [self.centre + _turned(*(p - self.centre), turn) * size for p in self.outline]
		uphill = _to_ground((centre.x, math.copysign(0.0001, centre.y))) - self.centre
		uphill = uphill.normalized() if uphill.length > 1e-4 else uphill
		sway = 0.10 + 0.16 * self.edge
		self.slope = uphill * self.lift * rng.uniform(0.35, 0.85) + Vector((rng.uniform(-sway, sway), rng.uniform(-sway, sway)))
		self.base = 0.10 + 0.07 * self.lift - 0.055 * self.edge + rng.uniform(-0.03, 0.03)

	@staticmethod
	def _kinked(plan):
		"""Breaks every long side at its middle, so no slab has clean straight sides."""
		for i, p in enumerate(plan):
			yield p
			side = plan[(i + 1) % len(plan)] - p
			if side.length > 0.2:
				middle = p + side * 0.5
				yield middle + Vector((-side.y, side.x)) * 0.22 * _wobble(middle.x, middle.y, 2, 11)

	def top(self, p):
		return min(self.base + self.slope.dot(p - self.centre) + 0.02 * _wobble(p.x, p.y, 1, 9), MAX_SLAB_Z)

	def room(self):
		"""Radius of the largest circle round the centre that stays on the slab."""
		sides = zip(self.outline, self.outline[1:] + self.outline[:1])
		return min(abs((q - p).normalized().cross(self.centre - p)) for p, q in sides)


def _add_slab(stone, slab, rng):
	n = len(slab.outline)
	inset = [p.lerp(slab.centre, 0.12) for p in slab.outline]
	foot = stone.points((*p, SUNK_Z) for p in slab.outline)
	lip = stone.points((*p, slab.top(p) - 0.018) for p in slab.outline)
	rim = stone.points((*p, slab.top(p) + 0.006) for p in inset)
	shoulder = [p.lerp(slab.centre, rng.uniform(0.45, 0.6)) for p in slab.outline]
	inner = stone.points((*p, slab.top(p) + rng.uniform(0.004, 0.022)) for p in shoulder)
	peak = slab.centre.lerp(slab.outline[0], rng.uniform(0, 0.3))  # off centre, so the facets are uneven
	crown = stone.points([(*peak, slab.top(peak) + 0.012)])[0]
	tone = rng.uniform(1.1, 2.3)
	for i in range(n):
		j = (i + 1) % n
		middle = (slab.outline[i] + slab.outline[j]) / 2
		hot = _crack_distance(*middle) < 0.05
		grain = _wobble(middle.x, middle.y, 4, 7)
		stone.face((foot[i], foot[j], lip[j], lip[i]), SCORIA[1] if hot else SCORIA[0] if slab.lift > 0.55 else BASALT[0])
		stone.face((lip[i], lip[j], rim[j], rim[i]), SINTER[0] if hot and grain > 0.15 else BASALT[3])
		stained = SULPHUR[0] if hot and grain > 0.22 else SCORIA[0] if slab.lift > 0.45 and grain < -0.12 else None
		stone.face((rim[i], rim[j], inner[j]), stained or _tone(BASALT, tone + 2.2 * grain))
		stone.face((rim[i], inner[j], inner[i]), _tone(BASALT, tone + 0.4 + 1.5 * grain))
		stone.face((inner[i], inner[j], crown), _tone(BASALT, tone + 0.2 + 1.2 * _wobble(middle.x, middle.y, 6, 7)))


def _add_slabs(stone, rng):
	slabs = []
	for plan in _slab_plans(rng):
		slab = _Slab(plan, rng)
		if rng.random() < 0.22 * slab.edge:
			continue  # crumbled away, the grit shows
		_add_slab(stone, slab, rng)
		slabs.append(slab)
	return slabs


def _add_rock(stone, centre, radius, rng, squash=0.75, detail=2):
	"""A chiselled stone: a sphere cut by random planes. `detail` is the icosphere level, 1 (20 faces) or 2 (80)."""
	ball = bmesh.new()
	bmesh.ops.create_icosphere(ball, subdivisions=detail, radius=1.0)
	cuts = [(Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized(), rng.uniform(0.55, 0.86)) for _ in range(9)]
	yaw, stretch = rng.uniform(0, math.tau), rng.uniform(0.75, 1.0)
	points = []
	for vert in ball.verts:
		p = vert.co.copy()
		for normal, limit in cuts:
			p -= normal * max(0.0, p.dot(normal) - limit)
		flat = _turned(p.x, p.y * stretch, yaw) * radius
		points.append(Vector(centre) + Vector((*flat, p.z * squash * radius)))
	ids = stone.points(points)
	tone = rng.uniform(0.3, 1.4)
	for face in ball.faces:
		corners = [ids[v.index] for v in face.verts]
		normal = stone.normal(corners)
		if max(stone.verts[i].z for i in corners) > 0:  # the rest is buried
			stone.face(corners, _tone(BASALT, tone + (1.3 if normal.z > 0.55 else 0)))
	ball.free()


def _add_rubble(stone, rng):
	for angle, distance, radius in BOULDERS:
		_add_rock(stone, (math.cos(angle) * distance, math.sin(angle) * distance, 0.03 + radius * 0.2), radius, rng)
	for _ in range(PEBBLES):
		angle, radius = rng.uniform(0, math.tau), rng.uniform(0.028, 0.06)
		distance = rng.uniform(0.95, 1.30)
		_add_rock(stone, (math.cos(angle) * distance, math.sin(angle) * distance, radius * 0.35), radius, rng, detail=1)
	for u, radius in RAFTS:
		_add_rock(stone, (*_to_ground((u, 0.0001)), LAVA_Z + 0.01), radius, rng, squash=0.45, detail=1)


def _add_crystals(stone, slabs, rng):
	taken = []
	for u, side, count, length, colours in CRYSTALS:
		spot = Vector((u, side * 0.17))
		free = [s for s in slabs if s not in taken and s.plan_centre.y * side > 0]
		slab = min(free, key=lambda s: (s.plan_centre - spot).length)
		taken.append(slab)
		for i in range(count):
			angle, tall = math.tau * i / count + rng.uniform(-0.3, 0.3), length * rng.uniform(0.6, 1.2)
			thick = tall * rng.uniform(0.17, 0.22)
			# The whole foot stays on this one slab: a crystal over a seam would sink into it.
			spread = min(length * 0.5, max(slab.room() - thick, 0.0)) if i else 0.0
			foot = slab.centre + Vector((math.cos(angle), math.sin(angle))) * spread
			axis = Vector((math.cos(angle) * 0.5 * bool(i), math.sin(angle) * 0.5 * bool(i), 1)).normalized()
			_add_crystal(stone, Vector((*foot, slab.top(foot) - 0.02)), axis, tall, thick, colours)


def _add_crystal(stone, foot, axis, tall, thick, colours):
	"""A pointed five-sided prism."""
	sides = 5
	across = axis.orthogonal().normalized()
	other = axis.cross(across)
	ring = [(across * math.cos(math.tau * i / sides) + other * math.sin(math.tau * i / sides)) * thick for i in range(sides)]
	low = stone.points(foot + p for p in ring)
	high = stone.points(foot + p + axis * tall * 0.68 for p in ring)
	tip = stone.points([foot + axis * tall])[0]
	for i in range(sides):
		j = (i + 1) % sides
		stone.face((low[i], low[j], high[j], high[i]), colours[i % 2])
		stone.face((high[i], high[j], tip), colours[1])


# ---------------------------------------------------------------- model

def build():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	rng = random.Random(SEED)
	stone = _Stone(rng)
	_gravel_bed(stone, rng)
	slabs = _add_slabs(stone, rng)
	_add_rubble(stone, rng)
	_add_crystals(stone, slabs, rng)
	steam = _link("emit_steam", None)
	steam.location = (*_to_ground((0.0, 0.0001)), LAVA_Z)
	return [stone.mesh("geothermal_vent"), _lava(rng), steam]


def export(path, export_fn):
	export_fn(build(), path)
