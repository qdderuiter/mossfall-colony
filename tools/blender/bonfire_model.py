"""The festival bonfire: a stone ring with stacked logs, embers, flames and four lantern posts.

Built by building_models.py. Everything solid is one mesh whose colours sit in its vertices, so the whole fire
costs five draws: the body, the embers, the lantern glass, the lantern roofs a player can paint, and the flames.
The flame mesh carries what assets/models/buildings/flame.gdshader needs in its UVs, see `_flame_object`.
"""
import bmesh
import bpy
import math
import random
from mathutils import Vector, geometry, noise

TAU = math.tau
UP = Vector((0, 0, 1))

# Paints in sRGB, wood and iron lighter than the mockup because the game camera looks at their shaded side. EMBER and
# GLASS glow and ROOF takes the building paint; these have their own material, every other colour sits in the vertices.
EMBER = "emit_ember"
GLASS = "emit_lantern"
ROOF = "paint_lantern_roof"
EMBER_DIM = (0.52, 0.12, 0.05)
SOIL = ((0.45, 0.39, 0.26), (0.37, 0.30, 0.22), (0.24, 0.205, 0.185))  # outer edge to the stone ring
SOOT = (0.155, 0.14, 0.14)
ASH = ((0.40, 0.38, 0.365), (0.58, 0.555, 0.53))
STONE = ((0.60, 0.585, 0.565), (0.50, 0.485, 0.48), (0.62, 0.565, 0.49), (0.45, 0.465, 0.50))
STONE_SOOTY = ((0.31, 0.285, 0.28), (0.17, 0.155, 0.155))
BARK = ((0.33, 0.23, 0.165), (0.45, 0.32, 0.23), (0.56, 0.41, 0.295), (0.66, 0.505, 0.37))
CUT_WOOD = ((0.80, 0.62, 0.41), (0.70, 0.51, 0.32), (0.55, 0.37, 0.22))
CHAR = ((0.085, 0.075, 0.075), (0.14, 0.125, 0.12), (0.40, 0.38, 0.36))
TIMBER = ((0.88, 0.58, 0.34), (0.78, 0.50, 0.29))
TIMBER_TOP = (0.95, 0.72, 0.48)
IRON = (0.36, 0.40, 0.44)  # a step above building_models.CHARCOAL
ORANGE = (0.955, 0.455, 0.160)  # building_models.ORANGE in sRGB
BRUSHED = (0.627, 0.663, 0.688)  # building_models.BRUSHED in sRGB

# Metres.
HEARTH_RADIUS = 0.715
HEARTH_STEP = 0.068  # spacing of the ground patch's points
RING_RADIUS = 0.445  # centre line of the stones
POST_OFFSET = 0.62  # Bonfire.LANTERN_POSTS holds the same number
POST_HEIGHT = 0.98
ARM_REACH = 0.135  # post to the lantern's axis
LANTERN_TOP = 0.80
FIRE_LAMP_HEIGHT = 0.45
SMOKE_HEIGHT = 1.10

# Log: foot angle and distance, how far the tip swings past the centre, tip height, radius, split.
LEANING_LOGS = (
	(0.30, 0.35, 0.5, 0.46, 0.047, False), (1.35, 0.33, 0.4, 0.43, 0.050, True), (2.45, 0.36, 0.6, 0.47, 0.044, False),
	(3.35, 0.34, 0.4, 0.44, 0.052, False), (4.12, 0.36, 0.5, 0.47, 0.043, True), (4.98, 0.35, 0.35, 0.46, 0.050, False),
	(5.72, 0.34, 0.5, 0.46, 0.046, True))
# Angle, sideways offset and length of the logs that burn flat on the embers.
LYING_LOGS = ((3.85, 0.05, 0.42), (5.35, -0.03, 0.40), (0.85, 0.04, 0.42), (2.05, -0.05, 0.40))
# Firewood stack: sideways offset, height, split. Its cut ends face the camera.
FIREWOOD = ((-0.086, 0.041, False), (0.0, 0.043, True), (0.086, 0.041, False), (-0.044, 0.114, True), (0.043, 0.113, False))
FIREWOOD_CENTRE = Vector((0.550, 0.375, 0))  # shows above the front-right post, clear of the seat on the left
FIREWOOD_LENGTH = 0.25
FIREWOOD_YAW = 0.12

# Flame tongue: x, y, height, belly radius, lean x, lean y, heat at its foot (0 = yellow heart, 1 = red tip).
TONGUES = (
	(0.0, 0.02, 1.00, 0.150, 0.05, 0.02, 0.0), (-0.07, 0.02, 0.76, 0.115, -0.10, 0.03, 0.05),
	(0.08, 0.03, 0.82, 0.110, 0.10, 0.02, 0.05), (0.01, -0.07, 0.66, 0.110, -0.02, -0.05, 0.0),
	(-0.15, -0.03, 0.50, 0.075, -0.10, -0.03, 0.12), (0.15, -0.05, 0.54, 0.080, 0.09, -0.05, 0.12),
	(-0.05, 0.13, 0.62, 0.080, -0.05, 0.08, 0.15), (0.10, 0.14, 0.52, 0.075, 0.08, 0.06, 0.15),
	(-0.06, -0.17, 0.33, 0.060, -0.03, -0.05, 0.10), (0.08, -0.19, 0.30, 0.055, 0.03, -0.05, 0.10),
	(0.19, 0.06, 0.34, 0.050, 0.06, 0.02, 0.2), (-0.19, 0.07, 0.36, 0.050, -0.06, 0.02, 0.2),
	(0.0, -0.01, 0.55, 0.120, 0.0, 0.0, 0.0))
# Licks that have torn loose above the fire: x, y, z, height, radius.
LOOSE_LICKS = ((0.10, 0.03, 0.98, 0.13, 0.022), (-0.13, 0.05, 0.80, 0.11, 0.018), (0.21, 0.02, 0.82, 0.10, 0.017))
SPARKS = 16


def _clamp(value, low=0.0, high=1.0):
	return max(low, min(high, value))


def _smooth(start, end, value):
	t = _clamp((value - start) / (end - start))
	return t * t * (3 - 2 * t)


def _noise(x, y, z=0.0, scale=1.0):
	"""Smooth noise, about -0.6..0.6."""
	return noise.noise(Vector((x * scale, y * scale, z * scale + 3.7)))


def _shade(palette, position):
	"""The palette entry at `position`, held inside the palette."""
	return palette[int(_clamp(position, 0, len(palette) - 1))]


def _polar(angle, radius, z=0.0):
	return Vector((math.cos(angle) * radius, math.sin(angle) * radius, z))


def _around(direction):
	"""Two unit vectors square to `direction` and to each other."""
	side = direction.orthogonal().normalized()
	return side, direction.cross(side)


class Body:
	"""Collects faces with one paint each and turns them into a single object."""

	def __init__(self):
		self.verts, self.faces, self.paints = [], [], []

	def add(self, verts, faces, paint):
		"""`paint` is one paint, or a function of the face's index, centre and normal."""
		base = len(self.verts)
		self.verts += verts
		for i, face in enumerate(faces):
			self.faces.append([base + v for v in face])
			if callable(paint):
				corners = [verts[v] for v in face]
				centre = sum(corners, Vector()) / len(corners)
				normal = (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
				self.paints.append(paint(i, centre, normal))
			else:
				self.paints.append(paint)

	def loft(self, rings, paints, start=None, end=None):
		"""Joins rings of equally many points. `paints` has one paint per band, `start` and `end` close the ends."""
		n = len(rings[0])
		verts = [p for ring in rings for p in ring]
		for band, paint in enumerate(paints):
			a = band * n
			self.add(verts[a:a + 2 * n], [(j, (j + 1) % n, n + (j + 1) % n, n + j) for j in range(n)], paint)
		if start:
			self.add(rings[0], [tuple(reversed(range(n)))], start)
		if end:
			self.add(rings[-1], [tuple(range(n))], end)

	def bar(self, start, end, radius, paint, sides=5, caps=False):
		side, up = _around((end - start).normalized())
		rings = [[p + (side * math.cos(TAU * j / sides) + up * math.sin(TAU * j / sides)) * radius for j in range(sides)]
			for p in (start, end)]
		self.loft(rings, [paint], paint if caps else None, paint if caps else None)

	def object(self, k, name, linear):
		mesh = bpy.data.meshes.new(name)
		mesh.from_pydata(self.verts, [], self.faces)
		slots = [name, EMBER, GLASS, ROOF]
		painted = k.mat(name, (1.0, 1.0, 1.0), 0.88)
		for material in (painted, k.mat(EMBER, (0.93, 0.29, 0.05), 1.0, emit=1.0), k.mat(GLASS, (1.0, 0.60, 0.20), 0.5, emit=2.0),
				k.mat(ROOF, ORANGE, 0.5)):
			mesh.materials.append(material)
		attribute = mesh.color_attributes.new(name="paint", type="FLOAT_COLOR", domain="CORNER")
		for polygon, paint in zip(mesh.polygons, self.paints):
			own_material = isinstance(paint, str)
			polygon.material_index = slots.index(paint) if own_material else 0
			for corner in polygon.loop_indices:
				attribute.data[corner].color = (1, 1, 1, 1) if own_material else (*linear(paint), 1)
		# The exporter only writes vertex colours that the material reads.
		nodes = painted.node_tree
		reader = nodes.nodes.new("ShaderNodeVertexColor")
		reader.layer_name = "paint"
		nodes.links.new(reader.outputs["Color"], nodes.nodes["Principled BSDF"].inputs["Base Color"])
		return _link(k, name, mesh)


def _link(k, name, mesh):
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	k.objs.append(obj)
	return obj


# ---------------------------------------------------------------- hearth

def _hearth(body):
	"""Trampled earth, soot, then embers and ash in the middle. Its ragged edge sinks into the ground."""
	rng = random.Random(3)
	points = []
	reach = int(HEARTH_RADIUS / HEARTH_STEP) + 2
	for i in range(-reach, reach + 1):
		for j in range(-reach, reach + 1):
			x = (i + 0.5 * (j % 2) + rng.uniform(-0.3, 0.3)) * HEARTH_STEP
			y = (j * 0.866 + rng.uniform(-0.3, 0.3)) * HEARTH_STEP  # 0.866 = sin 60: rows of an equilateral grid
			radius = math.hypot(x, y)
			if 0 < radius < HEARTH_RADIUS:
				# The power pulls points inward, so the embers get smaller facets than the soil.
				points.append(Vector((x, y)) / radius * HEARTH_RADIUS * (radius / HEARTH_RADIUS) ** 1.25)
	points, _, triangles, *_ = geometry.delaunay_2d_cdt(points, [], [], 0, 1e-6)

	def height(x, y):
		r = math.hypot(x, y)
		wander = 0.2 * _noise(x, y, 2, 3.2)
		return 0.012 + 0.035 * (1 - _smooth(0.15, 0.5, r)) + 0.012 * _noise(x, y, 0, 9) - 0.05 * _smooth(0.5 + wander, 0.7 + wander, r)

	def paint(_i, centre, _normal):
		r = math.hypot(centre.x, centre.y) + 0.1 * _noise(centre.x, centre.y, 1, 7)
		q = _noise(centre.x, centre.y, 4, 17)
		if r < 0.27:
			return EMBER if q > 0.02 else EMBER_DIM if q > -0.16 else SOOT
		if r < 0.36:
			return EMBER if q > 0.30 else ASH[0] if q > 0.10 else ASH[1] if q < -0.30 else SOOT
		return SOOT if r < 0.42 else SOIL[2] if r < 0.49 else SOIL[1] if r < 0.57 else SOIL[0]

	verts = [Vector((p.x, p.y, height(p.x, p.y))) for p in points]
	faces = []
	for a, b, c in triangles:
		if max(verts[a].z, verts[b].z, verts[c].z) <= 0:
			continue  # under the ground
		faces.append((a, b, c) if (verts[b] - verts[a]).cross(verts[c] - verts[a]).z > 0 else (a, c, b))
	body.add([Vector((v.x, v.y, max(v.z, 0.0))) for v in verts], faces, paint)


def _rock(body, position, size, rng, paint, squash=0.75, detail=2):
	"""A chiselled stone: a sphere flattened by random planes, open where it meets the ground."""
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=1.0)
	planes = [(Vector([rng.gauss(0, 1) for _ in range(3)]).normalized(), rng.uniform(0.55, 0.86)) for _ in range(9)]
	stretch = Vector((rng.uniform(1.0, 1.25), rng.uniform(0.78, 1.0), squash)) * size * 1.12
	yaw = rng.uniform(0, TAU)
	for vert in bm.verts:
		for normal, distance in planes:
			vert.co -= normal * max(0.0, vert.co.dot(normal) - distance)
		x, y, z = (a * b for a, b in zip(vert.co, stretch))
		vert.co = position + Vector((x * math.cos(yaw) - y * math.sin(yaw), x * math.sin(yaw) + y * math.cos(yaw), z))
		vert.co.z = max(vert.co.z, 0.0)
	# The chisel cuts leave flat groups of triangles: merge those, the outline stays the same.
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(9), verts=bm.verts, edges=bm.edges)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	bm.normal_update()
	hidden = [f for f in bm.faces if f.normal.z < -0.45 or max(v.co.z for v in f.verts) <= 0]
	bmesh.ops.delete(bm, geom=hidden, context="FACES")
	bm.verts.index_update()
	body.add([v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], paint)
	bm.free()


def _stone_ring(body, rng):
	def stone(clean):
		def paint(_i, centre, normal):
			outward = Vector((centre.x, centre.y, 0)).normalized()
			# Soot gathers on faces that look at the fire and fades with the distance.
			soot = 0.8 * _noise(*centre, 14) - normal.dot(outward) - (math.hypot(centre.x, centre.y) - 0.43) * 4
			return STONE_SOOTY[1] if soot > 0.62 else STONE_SOOTY[0] if soot > 0.18 else clean
		return paint

	angle = 0.1
	while angle < TAU:
		size = rng.choice((0.062, 0.075, 0.085, 0.098))
		centre = _polar(angle, RING_RADIUS + rng.uniform(-0.015, 0.02), size * 0.42)
		_rock(body, centre, size, rng, stone(rng.choice(STONE)), rng.uniform(0.66, 0.85))
		if rng.random() < 0.45:
			_rock(body, _polar(angle + 0.12, 0.53, 0.015), rng.uniform(0.022, 0.04), rng, stone(rng.choice(STONE)), 0.6, detail=1)
		angle += size * 2.05 / RING_RADIUS


def _coals(body, rng):
	"""Loose coals and burnt chunks: hot in the middle, black towards the stones."""
	for _ in range(44):
		radius = 0.08 + math.sqrt(rng.random()) * 0.27
		hot = rng.random() < 0.95 - radius * 2.0
		paint = rng.choice((EMBER, EMBER, EMBER_DIM)) if hot else rng.choice((SOOT, ASH[0]))
		_rock(body, _polar(rng.uniform(0, TAU), radius, 0.05 - 0.05 * radius), rng.uniform(0.016, 0.031), rng, paint, detail=1)


# ---------------------------------------------------------------- firewood

UNBURNT = 9.0  # char_from past the end of the log
LOG_SIDES = 10
LOG_SEGMENT = 0.085  # metres


def _log_profile(split):
	"""Cross-section as x, y and whether the edge that starts there is bark."""
	if not split:
		return [(math.cos(TAU * j / LOG_SIDES), math.sin(TAU * j / LOG_SIDES), True) for j in range(LOG_SIDES)]
	bark = [(math.cos(a), math.sin(a), a < 0.9) for a in (-0.95 + 1.9 * i / 5 for i in range(6))]
	(x0, y0, _), (x1, y1, _) = bark[-1], bark[0]
	wedge = bark + [(x0 / 2, y0 / 2, False), (0, 0, False), (x1 / 2, y1 / 2, False)]
	return [((x - 0.52) * 1.35, y * 1.35, is_bark) for x, y, is_bark in wedge]  # centred and as thick as a round log


def _log(body, start, end, radius, seed, char_from=UNBURNT, split=False, stub=False):
	"""Firewood with furrowed bark and a ringed cut end at `start`. It chars and glows past `char_from` (0..1)."""
	rng = random.Random(seed)
	length = (end - start).length
	along = (end - start) / length
	side, up = _around(along)
	spin = rng.uniform(0, TAU)
	drift = seed * 7.31  # moves every log to its own part of the noise
	slant = rng.uniform(-0.35, 0.35)  # the saw cut is never square
	profile = _log_profile(split)
	n = len(profile)
	segments = max(2, round(length / LOG_SEGMENT))
	furrows = [(1.0 if j % 2 else 0.86) + rng.uniform(-0.05, 0.05) for j in range(n)]

	def ring(i):
		t = i / segments
		burnt = _smooth(char_from, 1.0, t) if char_from < 1 else 0.0
		points = []
		for j, (px, py, is_bark) in enumerate(profile):
			grow = furrows[j] + 0.16 * _noise(j * 0.9 + drift, t * length * 8) if is_bark else 1 + 0.1 * _noise(j * 1.3 + drift, t * length * 7)
			grow *= 1 - 0.72 * burnt ** 1.6
			x, y = px * math.cos(spin) - py * math.sin(spin), px * math.sin(spin) + py * math.cos(spin)
			cut = along * slant * radius * x if i == 0 else Vector()
			points.append(start.lerp(end, t) + (side * x + up * y) * radius * grow + cut)
		return points

	rings = [ring(i) for i in range(segments + 1)]
	verts = [p for r in rings for p in r]
	faces, places = [], []
	for i in range(segments):
		for j in range(n):
			a, b, c, d = i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j
			faces += [(a, b, c), (a, c, d)]
			places += [((i + 0.5) / segments, j, 0), ((i + 0.5) / segments, j, 1)]

	def paint(index, _centre, _normal):
		t, j, half = places[index]
		grain = _noise(j * 0.8 + drift, t * length * (4.5 + 0.1 * half))
		if t > char_from + grain * 0.16:
			heat = _noise(j * 1.7 + drift, t * length * 23, 5.0 + half)
			return EMBER if heat > 0.22 else CHAR[2] if heat < -0.36 else CHAR[1] if grain > 0.05 else CHAR[0]
		if profile[j][2]:
			return _shade(BARK, 1.6 + (0.9 if j % 2 else -0.7) + grain * 2.6)
		return _shade(CUT_WOOD, 0.7 + grain * 2.6)

	body.add(verts, faces, paint)
	centre = sum(rings[0], Vector()) / n
	growth = [[centre + (p - centre) * scale for p in rings[0]] for scale in (1.0, 0.86, 0.5, 0.36)]
	# Wound against the log's sides, so the cut end faces outward.
	body.loft([list(reversed(r)) for r in growth], [CUT_WOOD[2], CUT_WOOD[0], CUT_WOOD[1]], end=CUT_WOOD[0])
	body.add(rings[-1], [tuple(range(n))], CHAR[0] if char_from < 1 else CUT_WOOD[0])
	if stub:
		out = side * math.cos(spin + 1) + up * math.sin(spin + 1)
		root = start.lerp(end, 0.3)
		_log(body, root + out * radius * 1.75 + along * 0.03, root + out * radius * 0.5, radius * 0.42, seed + 500)


def _logs(body):
	for i, (angle, foot, swing, top, radius, split) in enumerate(LEANING_LOGS):
		_log(body, _polar(angle, foot, 0.055), _polar(angle + math.pi - swing, 0.055, top), radius, 20 + i,
			0.50 + 0.05 * (i % 3), split, stub=i in (0, 3))
	for i, (angle, offset, length) in enumerate(LYING_LOGS):
		sideways = _polar(angle + math.pi / 2, offset)
		_log(body, _polar(angle, length, 0.085) + sideways, _polar(angle, 0.03, 0.075) + sideways, 0.040, 40 + i, 0.36, i % 2 == 0)
	along = _polar(FIREWOOD_YAW - math.pi / 2, FIREWOOD_LENGTH / 2)  # towards the camera (-Y)
	across = _polar(FIREWOOD_YAW, 1.0)
	for i, (offset, z, split) in enumerate(FIREWOOD):
		middle = FIREWOOD_CENTRE + across * offset + UP * z + along * 0.12 * (i % 3 - 1)
		_log(body, middle + along, middle - along, 0.041, 60 + i, split=split)


# ---------------------------------------------------------------- lanterns

def _square(centre, half, yaw, corner=0.3):
	"""A square ring with its corners cut off by `corner` of its half width."""
	inner = half * (1 - corner)
	points = ((half, -inner), (half, inner), (inner, half), (-inner, half), (-half, inner), (-half, -inner), (-inner, -half), (inner, -half))
	return [centre + Vector((x * math.cos(yaw) - y * math.sin(yaw), x * math.sin(yaw) + y * math.cos(yaw), 0)) for x, y in points]


def _octagon(centre, radius):
	return [centre + _polar(TAU * j / 8, radius) for j in range(8)]


def _lantern_post(body, x, y):
	"""Timber post in an iron shoe. Its braced arm points at the fire and carries a storm lantern."""
	foot = Vector((x, y, 0))
	yaw = math.atan2(-y, -x)

	def at(reach, z):
		return foot + _polar(yaw, reach, z)

	def timber(_i, _centre, normal):
		return TIMBER[0] if abs(normal.dot(_polar(yaw, 1.0))) > 0.5 else TIMBER[1]

	# Outline from the ground up: half width, height, and the paint of the band above it.
	outline = ((0.068, 0.0, IRON), (0.068, 0.036, IRON), (0.056, 0.050, IRON), (0.046, 0.052, IRON), (0.046, 0.128, IRON),
		(0.038, 0.140, IRON), (0.033, 0.140, timber), (0.033, POST_HEIGHT - 0.045, timber), (0.025, POST_HEIGHT - 0.03, TIMBER_TOP),
		(0.025, POST_HEIGHT - 0.008, TIMBER_TOP), (0.018, POST_HEIGHT, TIMBER_TOP))
	body.loft([_square(at(0, z), half, yaw) for half, z, _ in outline], [paint for *_, paint in outline[:-1]], end=TIMBER_TOP)
	for z in (0.60, 0.86):  # straps
		body.loft([_square(at(0, z + side), 0.041, yaw) for side in (-0.015, 0.015)], [IRON], IRON, IRON)
	body.bar(at(0, 0.86), at(0.17, 0.86), 0.014, IRON, caps=True)
	body.bar(at(0.025, 0.70), at(0.12, 0.855), 0.011, IRON)
	body.loft([[at(0.175 + reach, 0.86) + spoke for spoke in (_polar(yaw + math.pi / 2, r), UP * r, -_polar(yaw + math.pi / 2, r), -UP * r)]
		for reach, r in ((-0.018, 0.012), (0.0, 0.022), (0.018, 0.012))], [IRON, IRON], end=IRON)
	link = [at(ARM_REACH + math.cos(TAU * i / 6) * 0.024, 0.838 + math.sin(TAU * i / 6) * 0.024) for i in range(6)]
	for start, end in zip(link, link[1:] + link[:1]):
		body.bar(start, end, 0.007, IRON, sides=3)
	_lantern(body, at(ARM_REACH, 0))


def _lantern(body, axis):
	# Outline from the bottom up, as in _lantern_post.
	outline = ((0.045, -0.239, BRUSHED), (0.050, -0.221, IRON), (0.074, -0.215, IRON), (0.074, -0.188, IRON), (0.054, -0.184, GLASS),
		(0.054, -0.072, IRON), (0.092, -0.072, IRON), (0.092, -0.058, ROOF), (0.030, -0.010, IRON), (0.027, 0.018, IRON))
	body.loft([_octagon(axis + UP * (LANTERN_TOP + z), radius) for radius, z, _ in outline], [paint for *_, paint in outline[:-1]], BRUSHED, IRON)
	middle = LANTERN_TOP - 0.128
	body.loft([_octagon(axis + UP * (middle + z), radius) for radius, z in ((0.061, -0.006), (0.061, 0.006), (0.054, 0.006))], [IRON, IRON])
	for i in range(8):
		rib = axis + _polar(TAU * i / 8, 0.056)
		body.bar(rib + UP * (LANTERN_TOP - 0.19), rib + UP * (LANTERN_TOP - 0.07), 0.0065, IRON, sides=3)


# ---------------------------------------------------------------- flames

def _tongue(foot, height, radius, lean, seed, heat, sides=8, steps=10, narrow=0.12):
	"""One licking flame: a wide belly low down and an S-curved whip on top. Returns points, faces and heat per point."""
	rng = random.Random(seed)
	wave_x, wave_y = rng.uniform(0, TAU), rng.uniform(0, TAU)
	twist, yaw = rng.uniform(-1.6, 1.6), rng.uniform(0, TAU)
	points, heats = [], []
	for i in range(steps + 1):
		t = i / steps
		belly = (narrow + (1 - narrow) * _smooth(-0.04, 0.26, t) ** 0.7) * (1 - _smooth(0.2, 1.0, t)) ** 0.85
		sway = 0.13 * height * t ** 1.3
		centre = foot + Vector((lean[0] * t ** 1.5 + math.sin(t * 5.2 + wave_x) * sway,
			lean[1] * t ** 1.5 + math.cos(t * 4.4 + wave_y) * sway * 0.7, height * t))
		turn = yaw + twist * t
		for j in range(sides):
			angle = TAU * j / sides
			r = radius * belly * (1 + 0.16 * math.sin(2 * angle + t * 6 + wave_x))
			x, y = math.cos(angle) * r, math.sin(angle) * r * 0.6  # flattened, so it reads as a sheet of fire
			points.append(centre + Vector((x * math.cos(turn) - y * math.sin(turn), x * math.sin(turn) + y * math.cos(turn), 0)))
			heats.append(heat + (1 - heat) * t ** 1.15)
	faces = [(i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j)
		for i in range(steps) for j in range(sides)]
	return points, faces, heats


def _flame_object(k):
	"""Every tongue, loose lick and spark in one mesh, sorted back to front for the shader.

	UV.x is the heat (0 = yellow heart, 1 = red tip), UV.y a random phase, UV2.x is 1 for parts that fly up."""
	rng = random.Random(31)
	parts = []  # (depth, points, faces, heats, loose)
	for i, (x, y, height, radius, lean_x, lean_y, heat) in enumerate(TONGUES):
		parts.append((-y, *_tongue(Vector((x, y, 0.03)), height, radius, (lean_x, lean_y), 100 + i, heat), 0.0))
	for i, (x, y, z, height, radius) in enumerate(LOOSE_LICKS):
		parts.append((-y, *_tongue(Vector((x, y, z)), height, radius, (0.02, 0), 140 + i, 0.55, sides=5, steps=5, narrow=0.1), 1.0))
	for _ in range(SPARKS):
		centre = _polar(rng.uniform(0, TAU), 0.05 + 0.16 * rng.random(), rng.uniform(0.7, 1.2))
		size = rng.uniform(0.008, 0.013)
		points = [centre + Vector(d) * size for d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))]
		faces = [(j, (j + 1) % 4, 4) for j in range(4)] + [((j + 1) % 4, j, 5) for j in range(4)]
		parts.append((-centre.y, points, faces, [rng.choice((0.25, 0.5))] * 6, 1.0))
	parts.sort(key=lambda part: part[0])
	verts, faces, data = [], [], []
	for _, points, part_faces, heats, loose in parts:
		phase = rng.random()
		faces += [[len(verts) + v for v in face] for face in part_faces]
		verts += points
		data += [(heat, phase, loose) for heat in heats]
	mesh = bpy.data.meshes.new("flames")
	mesh.from_pydata(verts, [], faces, shade_flat=False)
	mesh.materials.append(k.mat("emit_flame", (1.0, 0.55, 0.10), 1.0, emit=1.0))  # the game swaps in its shader
	for name, pick in (("heat_phase", lambda d: (d[0], d[1])), ("loose", lambda d: (d[2], 0.0))):
		layer = mesh.uv_layers.new(name=name)
		for loop in mesh.loops:
			layer.data[loop.index].uv = pick(data[loop.vertex_index])
	_link(k, "flames", mesh)


def build(k, linear):
	"""Adds the bonfire to the Kit `k`. `linear` turns sRGB into linear RGB."""
	rng = random.Random(12)
	body = Body()
	_hearth(body)
	_stone_ring(body, rng)
	_coals(body, rng)
	_logs(body)
	for x in (-POST_OFFSET, POST_OFFSET):
		for y in (-POST_OFFSET, POST_OFFSET):
			_lantern_post(body, x, y)
	body.object(k, "bonfire", linear)
	_flame_object(k)
	k.empty("lamp_fire", (0, 0, FIRE_LAMP_HEIGHT))
	k.empty("emit_smoke", (0, 0, SMOKE_HEIGHT))
