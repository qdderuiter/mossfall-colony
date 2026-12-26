"""The two colony points of interest (#332): the wrecked descent pod and the old survey station.

Built to docs/art-direction/mockups/332/spec.md. Blender Z up, front -Y (+Z in the glb), origin at the
footprint centre on the ground. Each model is one mesh, so its draw surfaces equal its materials.
`emit_console` (the station's dim cyan LED) stays a mesh of its own.
"""
import math
import random

import bpy
from mathutils import Matrix, Vector

from building_models import BRUSHED, CHARCOAL, CYAN, IVORY, ORANGE, Kit

SOIL = (0.478, 0.353, 0.259)  # sRGB #7A5A42
SOIL_DARK = (0.361, 0.263, 0.196)  # sRGB #5C4332
MOSS = (0.345, 0.651, 0.220)  # sRGB #58A638
GRASS = (0.122, 0.353, 0.271)  # sRGB #1F5A45
GRASS_LIGHT = (0.32, 0.55, 0.30)
FADED_ORANGE = ((0.58, 0.225, 0.085), 0.62, 0.05)  # linear: sun-faded paint
DARK_GLASS = (0.05, 0.19, 0.22)
CELL_FACE = (0.22, 0.28, 0.42)
CONSOLE_GLOW = 0.45  # dim: the station is dormant


def _materials(k):
	return {
		"ivory": k.finish("poi_ivory", IVORY), "frame": k.finish("poi_frame", CHARCOAL),
		"steel": k.finish("poi_steel", BRUSHED), "orange": k.finish("poi_orange", FADED_ORANGE),
		"soil": k.mat("poi_soil", SOIL, 0.95), "soil_dark": k.mat("poi_soil_dark", SOIL_DARK, 0.95),
		"moss": k.mat("poi_moss", MOSS, 0.9), "grass": k.mat("poi_grass", GRASS, 0.85),
		"glass": k.mat("poi_glass", DARK_GLASS, 0.25, 0.2),
		"grass_light": k.mat("poi_grass_light", GRASS_LIGHT, 0.85),
	}


def _mesh(k, name, verts, faces, mat, smooth=False):
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata([tuple(v) for v in verts], [], faces)
	mesh.materials.append(mat)
	for face in mesh.polygons:
		face.use_smooth = smooth
	mesh.update()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	k.objs.append(obj)
	return obj


def _prism(k, name, outline, z0, z1, mat, bevel=0.02):
	"""A convex or notched 2D outline (anticlockwise, seen from above) extruded from z0 to z1."""
	n = len(outline)
	verts = [(x, y, z0) for x, y in outline] + [(x, y, z1) for x, y in outline]
	faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
	faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
	obj = _mesh(k, name, verts, faces, mat)
	if bevel:
		mod = obj.modifiers.new("bevel", "BEVEL")
		mod.width = bevel
		mod.segments = 2
		mod.limit_method = "ANGLE"
	return obj


def _octagon(w, d, cut):
	x, y = w / 2, d / 2
	return [(-x + cut, -y), (x - cut, -y), (x, -y + cut), (x, y - cut), (x - cut, y), (-x + cut, y),
		(-x, y - cut), (-x, -y + cut)]


def _basis(direction, up=(0, 0, 1)):
	"""Rotation whose local +Z is `direction` and local +Y points as far up as it can."""
	z = Vector(direction).normalized()
	y = Vector(up) - z * z.dot(Vector(up))
	if y.length < 1e-4:
		y = Vector((0, 1, 0)) - z * z.y
	y.normalize()
	return Matrix((y.cross(z), y, z)).transposed()


def _place(obj, centre, basis):
	obj.matrix_world = Matrix.Translation(centre) @ basis.to_4x4()
	return obj


def _box(k, name, size, centre, mat, basis=None, bevel=0.015):
	obj = k.box(name, size, (0, 0, 0), mat, bevel=bevel)
	return _place(obj, Vector(centre), basis or Matrix.Identity(3))


def _cyl(k, name, r, depth, centre, mat, axis=(0, 0, 1), seg=16, r2=None, bevel=0.012):
	obj = k.cyl(name, r, depth, (0, 0, 0), mat, seg=seg, r2=r2, bevel=bevel)
	return _place(obj, Vector(centre), _basis(axis))


def _tube(k, name, points, r, mat, seg=8):
	"""Straight segments between points, with a ball at each bend so the joints stay closed."""
	for i, (a, b) in enumerate(zip(points, points[1:])):
		k.beam(name, a, b, r, mat, seg=seg)
		if i:
			k.sphere(name + "_joint", r, a, mat, seg=8)


def _clump(k, name, centre, size, mat, seed, basis=None, detail=2):
	"""A faceted cushion: a jittered low icosphere squashed to `size`."""
	rng = random.Random(seed)
	bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=0.5)
	obj = bpy.context.active_object
	obj.name = name
	for v in obj.data.vertices:
		v.co *= 1 + rng.uniform(-0.22, 0.18)
		v.co.x *= size[0]
		v.co.y *= size[1]
		v.co.z *= size[2]
	obj.data.materials.append(mat)
	k.objs.append(obj)
	return _place(obj, Vector(centre), basis or Matrix.Identity(3))


def _tuft(k, centre, width, height, mat, seed, blades=7):
	"""A leafy clump: solid three-sided blades that lean outward."""
	rng = random.Random(seed)
	for i in range(blades):
		a = math.tau * (i + rng.uniform(-0.25, 0.25)) / blades
		out = Vector((math.cos(a), math.sin(a), 0))
		side = Vector((-out.y, out.x, 0))
		reach = width * 0.5 * rng.uniform(0.7, 1.0)
		tall = height * (1.0 if i % 3 == 0 else rng.uniform(0.55, 0.85))
		root = Vector(centre) + out * 0.02
		mid = root + out * reach * 0.45 + Vector((0, 0, tall * 0.7))
		tip = root + out * reach + Vector((0, 0, tall))
		verts = [root - side * 0.03, root + side * 0.03, root + out * 0.04,
			mid - side * 0.038, mid + side * 0.038, mid + out * 0.03, tip]
		faces = [(0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5), (3, 4, 6), (4, 5, 6), (5, 3, 6), (0, 2, 1)]
		_mesh(k, "grass", verts, faces, mat)


def _finish_model(k, name, keep=()):
	"""Bakes every bevel and transform, then joins the static parts into one mesh called `name`."""
	bpy.context.view_layer.update()
	parts = [o for o in k.objs if o.name not in keep]
	# One chamfer segment reads the same at game size and keeps the triangle count near the silo's.
	for o in k.objs:
		for mod in o.modifiers:
			if mod.type == "BEVEL":
				mod.segments = 1
	kept = [o for o in k.objs if o.name in keep]
	bpy.ops.object.select_all(action="DESELECT")
	for o in parts:
		o.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	bpy.ops.object.convert(target="MESH")
	bpy.ops.object.join()
	joined = bpy.context.active_object
	joined.name = name
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	# Nothing reaches below the ground: what the impact buried is flattened onto it.
	for v in joined.data.vertices:
		v.co.z = max(v.co.z, 0.0)
	return [joined] + kept


# ---------------------------------------------------------------- wrecked pod

R = 0.95
POD = Vector((0.0, 0.10, 0.74))
AXIS = Vector((-0.52, 0.10, 0.85)).normalized()
POD_FRONT = (Vector((0, -1, 0)) - AXIS * AXIS.dot(Vector((0, -1, 0)))).normalized()
POD_RIGHT = AXIS.cross(POD_FRONT).normalized()
DOOR = Vector((-0.40, -0.80, 0.45)).normalized()
BREACH = Vector((0.33, -0.45, 0.83)).normalized()
DOOR_HALF = (0.26, 0.32)  # the doorway, inside the 0.68 x 0.82 frame
BREACH_HALF = (0.55, 0.47)  # angles in radians across and up
BAY_ANGLE = 0.33  # 0.62 m diameter opening on the top of the axis
BAND_ANGLES = (math.acos(-0.11 / R), math.acos(-0.29 / R))  # measured from the axis
LON_CELLS, LAT_CELLS = 48, 18
PANEL_LON, PANEL_LAT = 8, 6
SEAM = 0.009  # radians each panel pulls back from its neighbour


def _sphere_dir(theta, lon):
	return AXIS * math.cos(theta) + (POD_FRONT * math.cos(lon) + POD_RIGHT * math.sin(lon)) * math.sin(theta)


def _tangent(direction):
	basis = _basis(direction)
	return basis.col[0], basis.col[1], basis.col[2]


def _in_doorway(d, grow=0.0):
	right, up, out = _tangent(DOOR)
	x, y = d.dot(right) * R, d.dot(up) * R
	hx, hy = DOOR_HALF[0] + grow, DOOR_HALF[1] + grow
	return d.dot(out) > 0 and abs(x) < hx and abs(y) < hy and abs(x) / hx + abs(y) / hy < 1.7


def _in_breach(d, grow=0.0, jagged=True):
	right, up, out = _tangent(BREACH)
	if d.dot(out) < 0.3:
		return False
	x, y = math.asin(max(-1, min(1, d.dot(right)))), math.asin(max(-1, min(1, d.dot(up))))
	edge = 1.0 + (0.13 * math.sin(7 * math.atan2(y, x)) + 0.07 * math.sin(17 * math.atan2(y, x)) if jagged else 0)
	return (x / (BREACH_HALF[0] + grow)) ** 2 + (y / (BREACH_HALF[1] + grow)) ** 2 < edge


def _hull_panels(k, m):
	"""Ivory skin in separate panels with rimmed edges, so seams and the torn edges read as thickness."""
	top, bottom = BAY_ANGLE, BAND_ANGLES[0] + 0.03
	d_theta, d_lon = (bottom - top) / LAT_CELLS, math.tau / LON_CELLS
	for row in range(0, LAT_CELLS, PANEL_LAT):
		for col in range(0, LON_CELLS, PANEL_LON):
			# Stagger alternate courses, as on the drawn plates.
			shift = PANEL_LON // 2 if (row // PANEL_LAT) % 2 else 0
			cells = []
			for i in range(row, row + PANEL_LAT):
				for j in range(col + shift, col + shift + PANEL_LON):
					d = _sphere_dir(top + (i + 0.5) * d_theta, (j + 0.5) * d_lon)
					if not _in_doorway(d, 0.03) and not _in_breach(d):
						cells.append((i, j))
			if not cells:
				continue
			index, verts, faces = {}, [], []

			def vertex(i, j):
				if (i, j) not in index:
					theta, lon = top + i * d_theta, j * d_lon
					theta += SEAM if i == row else (-SEAM if i == row + PANEL_LAT else 0)
					pull = SEAM / max(math.sin(theta), 0.3)
					lon += pull if j == col + shift else (-pull if j == col + shift + PANEL_LON else 0)
					index[(i, j)] = len(verts)
					verts.append(POD + _sphere_dir(theta, lon) * R)
				return index[(i, j)]

			edges = {}
			for i, j in cells:
				quad = [vertex(i, j), vertex(i + 1, j), vertex(i + 1, j + 1), vertex(i, j + 1)]
				faces.append(tuple(quad))
				for a, b in zip(quad, quad[1:] + quad[:1]):
					edges[(a, b)] = True
			inner = {}
			for a, b in list(edges):
				if (b, a) in edges:
					continue
				for v in (a, b):
					if v not in inner:
						inner[v] = len(verts)
						verts.append(POD + (verts[v] - POD) * ((R - 0.075) / R))
				faces.append((b, a, inner[a], inner[b]))
			_mesh(k, "hull_panel", verts, faces, m["ivory"])


def _shell(k, name, radius, top, bottom, mat, open_door=True, open_breach=True, rows=12, lons=40):
	verts = [POD + _sphere_dir(top + (bottom - top) * i / rows, math.tau * j / lons) * radius
		for i in range(rows + 1) for j in range(lons)]
	faces = []
	for i in range(rows):
		for j in range(lons):
			d = _sphere_dir(top + (bottom - top) * (i + 0.5) / rows, math.tau * (j + 0.5) / lons)
			if (open_door and _in_doorway(d)) or (open_breach and _in_breach(d, -0.04, False)):
				continue
			a, b = i * lons + j, i * lons + (j + 1) % lons
			faces.append((a, a + lons, b + lons, b))
	return _mesh(k, name, verts, faces, mat)


def _lathe(k, name, profile, mat, segments=40, gap=0.0, smooth=False):
	"""Revolves (radius, height along the axis) pairs round the pod; `gap` leaves seams every 1/10 turn."""
	verts, faces = [], []
	n = len(profile)
	for j in range(segments):
		a0 = math.tau * j / segments + (gap if j % (segments // 10) == 0 else 0)
		a1 = math.tau * (j + 1) / segments - (gap if (j + 1) % (segments // 10) == 0 else 0)
		start = len(verts)
		for a in (a0, a1):
			radial = POD_FRONT * math.cos(a) + POD_RIGHT * math.sin(a)
			verts += [POD + radial * r + AXIS * h for r, h in profile]
		faces += [(start + i, start + i + 1, start + n + i + 1, start + n + i) for i in range(n - 1)]
	return _mesh(k, name, verts, faces, mat, smooth)


def _belly(k, m):
	"""Safety belt, then the charcoal heat-shield plates below it."""
	def radius(h):
		return math.sqrt(max(R * R - h * h, 0.0))

	hi, lo = -0.11, -0.29
	_lathe(k, "safety_belt", [(radius(hi) - 0.02, hi + 0.01), (radius(hi) + 0.03, hi - 0.015),
		(radius(lo) + 0.045, lo + 0.015), (radius(lo), lo - 0.01)], m["orange"], 60)
	shield = [(radius(h) + 0.012, h) for h in (-0.30, -0.45, -0.60, -0.72, -0.82)]
	_lathe(k, "heat_shield", shield + [(0.30, -0.91), (0.0, -0.93)], m["frame"], 40, gap=0.018)
	_lathe(k, "shield_liner", [(radius(h) - 0.04, h) for h in (-0.27, -0.45, -0.66, -0.82)] + [(0.0, -0.9)],
		m["frame"])


def _cabin(k, m):
	_shell(k, "cabin_liner", R - 0.13, BAY_ANGLE, BAND_ANGLES[1], m["frame"])
	# A floor closes the view down into the hull.
	_lathe(k, "cabin_floor", [(0.0, -0.26), (0.84, -0.26)], m["frame"], 24)
	right, up, out = _tangent(BREACH)

	def on_sphere(x, y, radius=R - 0.055):
		return POD + (out + right * math.tan(x) + up * math.tan(y)).normalized() * radius

	steps = 6
	for x in (-0.28, 0.0, 0.28):
		_tube(k, "rib", [on_sphere(x, -0.55 + 1.1 * i / steps) for i in range(steps + 1)], 0.032, m["steel"], seg=6)
	for y in (-0.24, 0.0, 0.24):
		_tube(k, "cross_rib", [on_sphere(-0.62 + 1.24 * i / steps, y, R - 0.085) for i in range(steps + 1)],
			0.028, m["steel"], seg=6)


def _doorway(k, m):
	right, up, out = _tangent(DOOR)
	face = POD + out * (R - 0.005)
	tilt = Matrix((right, up, out)).transposed()

	def at(x, y, z=0.0, origin=face):
		return origin + right * x + up * y + out * z

	outer = _octagon(0.68, 0.82, 0.13)
	inner = _octagon(DOOR_HALF[0] * 2, DOOR_HALF[1] * 2, 0.10)

	def ring(name, a, b, z0, z1, mat, origin, basis):
		n = len(a)
		verts = [origin + basis @ Vector((x, y, z)) for z in (z0, z1) for loop in (a, b) for x, y in loop]
		faces = []
		for i in range(n):
			j = (i + 1) % n
			faces.append((2 * n + i, 2 * n + j, 3 * n + j, 3 * n + i))  # front
			faces.append((i, n + i, n + j, j))  # back
			faces.append((i, j, 2 * n + j, 2 * n + i))  # outside
			faces.append((n + i, 3 * n + i, 3 * n + j, n + j))  # inside
		return _mesh(k, name, verts, faces, mat)

	ring("door_frame", outer, inner, -0.14, 0.05, m["orange"], face, tilt)
	ring("door_seal", inner, _octagon(DOOR_HALF[0] * 2 - 0.1, DOOR_HALF[1] * 2 - 0.1, 0.08), -0.12, -0.02,
		m["frame"], face, tilt)

	# The door swings out on its left edge.
	swing = math.radians(118)
	door_x = right * math.cos(swing) + out * math.sin(swing)
	door_z = door_x.cross(up).normalized()  # the outer face, turned away from the doorway
	door_basis = Matrix((door_x, up, door_z)).transposed()
	hinge = at(-0.36, 0.0, 0.06)
	centre = hinge + door_x * 0.36
	_prism_at(k, "hatch_door", outer, 0.10, m["orange"], centre, door_basis)
	for side in (1, -1):
		z = door_z * side
		ring("hatch_step", _octagon(0.54, 0.68, 0.11), _octagon(0.46, 0.60, 0.09), 0.04, 0.07, m["orange"],
			centre, Matrix((door_x * side, up, z)).transposed())
		port = centre + up * 0.05 + z * 0.062
		_cyl(k, "porthole_ring", 0.16, 0.04, port, m["steel"], axis=z, seg=20)
		_cyl(k, "porthole_glass", 0.11, 0.03, port + z * 0.02, m["glass"], axis=z, seg=20)
		handle = centre - up * 0.21 + door_x * 0.16 + z * 0.07
		_tube(k, "grab_handle", [handle + up * 0.09 - z * 0.04, handle + up * 0.07, handle - up * 0.07,
			handle - up * 0.09 - z * 0.04], 0.022, m["steel"], seg=6)
	for y in (0.17, -0.17):
		_box(k, "hinge_bracket", (0.17, 0.085, 0.085), hinge + up * y + out * 0.01, m["steel"], tilt)
		_cyl(k, "hinge_pin", 0.035, 0.12, hinge + up * y + out * 0.055, m["steel"], axis=up, seg=10)


def _prism_at(k, name, outline, depth, mat, centre, basis):
	obj = _prism(k, name, outline, -depth / 2, depth / 2, mat)
	return _place(obj, centre, basis)


def _seat(k, m):
	right, up, out = _tangent(DOOR)
	flat_out = Vector((out.x, out.y, 0)).normalized()
	side = Vector((0, 0, 1)).cross(flat_out).normalized()
	side = side if side.dot(right) > 0 else -side
	upright = Vector((0, 0, 1))
	base = POD + out * (R - 0.26) - upright * 0.24
	lean = (upright * 1.0 - flat_out * 0.28).normalized()
	front = side.cross(lean).normalized()
	front = front if front.dot(flat_out) > 0 else -front
	back_basis = Matrix((side, lean, front)).transposed()
	flat = Matrix((side, flat_out, upright)).transposed()
	_box(k, "seat_pan", (0.40, 0.30, 0.09), base + flat_out * 0.08, m["frame"], flat, 0.03)
	spine = base - flat_out * 0.07 + lean * 0.24
	_box(k, "seat_back", (0.42, 0.46, 0.09), spine, m["steel"], back_basis, 0.04)
	_box(k, "seat_pad", (0.30, 0.36, 0.06), spine + front * 0.05, m["frame"], back_basis, 0.025)
	_box(k, "headrest", (0.24, 0.13, 0.10), spine + lean * 0.28, m["steel"], back_basis, 0.04)
	for x in (-0.09, 0.09):
		_box(k, "harness", (0.055, 0.34, 0.04), spine + side * x + front * 0.09, m["orange"], back_basis, 0.008)
	_box(k, "buckle", (0.16, 0.08, 0.05), spine - lean * 0.14 + front * 0.11, m["frame"], back_basis, 0.01)


def _surface(direction, lift=0.0):
	d = Vector(direction).normalized()
	return POD + d * (R + lift), d


def _bay(k, m):
	mouth = POD + AXIS * (R * math.cos(BAY_ANGLE))
	bay = _basis(AXIS, (0, 1, 0))
	_lathe(k, "bay_rim", [(0.29, 0.885), (0.32, 0.975), (0.40, 0.955), (0.41, 0.87)], m["frame"], 30)
	_cyl(k, "bay_floor", 0.31, 0.04, mouth - AXIS * 0.14, m["frame"], axis=AXIS, seg=30)
	_lathe(k, "bay_wall", [(0.30, 0.75), (0.30, 0.9)], m["frame"], 30)
	along = (bay.col[0] * 0.85 + bay.col[1] * 0.5).normalized()
	canister = mouth - AXIS * 0.03
	_cyl(k, "chute_canister", 0.09, 0.40, canister, m["steel"], axis=along, seg=14)
	for end in (-0.16, 0.16):
		_cyl(k, "canister_band", 0.105, 0.05, canister + along * end, m["steel"], axis=along, seg=14)
	cap_at, cap_dir = _surface((-0.12, -0.02, 1.0), 0.055)
	cap_axis = (cap_dir + Vector((0.14, -0.14, 0))).normalized()
	_cyl(k, "bay_cap", 0.25, 0.09, cap_at, m["ivory"], axis=cap_axis, seg=28, bevel=0.025)
	_cyl(k, "cap_ring", 0.19, 0.02, cap_at + cap_axis * 0.048, m["orange"], axis=cap_axis, seg=28, bevel=0)
	_cyl(k, "cap_face", 0.135, 0.02, cap_at + cap_axis * 0.058, m["ivory"], axis=cap_axis, seg=28, bevel=0)


def _masts(k, m):
	base, d = _surface((0.30, 0.30, 0.88))
	_cyl(k, "mast_socket", 0.085, 0.09, base + d * 0.02, m["frame"], axis=d)
	knee = base + d * 0.20
	tip_dir = (d + Vector((0.75, -0.05, 0.1))).normalized()
	tip = knee + tip_dir * 0.20
	_tube(k, "mast_bent", [base, knee, tip], 0.05, m["steel"], seg=10)
	_cyl(k, "mast_collar", 0.085, 0.07, tip, m["frame"], axis=tip_dir)
	k.sphere("beacon_dome", 0.085, tip + tip_dir * 0.085, m["glass"], seg=12)
	base, d = _surface((0.62, 0.16, 0.76))
	_cyl(k, "stub_socket", 0.08, 0.09, base + d * 0.02, m["frame"], axis=d)
	end = base + d * 0.16
	_tube(k, "mast_stub", [base, end], 0.05, m["steel"], seg=10)
	_tube(k, "stub_break", [end, end + (d + Vector((0.9, 0, -0.3))).normalized() * 0.09], 0.024, m["steel"], seg=6)


def _fittings(k, m):
	for direction in ((0.90, -0.34, -0.05), (0.99, 0.12, 0.04)):
		at, d = _surface(direction)
		d = (d + Vector((0, 0, -0.08))).normalized()
		_cyl(k, "bell_collar", 0.17, 0.10, at + d * 0.03, m["frame"], axis=d, seg=18)
		_cyl(k, "bell", 0.12, 0.24, at + d * 0.17, m["steel"], axis=d, seg=18, r2=0.165)
		_cyl(k, "bell_lip", 0.18, 0.06, at + d * 0.29, m["steel"], axis=d, seg=18)
		_cyl(k, "throat", 0.125, 0.02, at + d * 0.322, m["frame"], axis=d, seg=18, bevel=0)

	def plate(direction, width, height, slats):
		at, d = _surface(direction, 0.0)
		basis = _basis(d)
		_box(k, "port_frame", (width, height, 0.07), at + d * 0.005, m["steel"], basis)
		_box(k, "port_recess", (width - 0.07, height - 0.07, 0.03), at + d * 0.038, m["frame"], basis, 0.006)
		for i in range(slats):
			y = (i - (slats - 1) / 2) * 0.062
			_box(k, "louver_slat", (width - 0.06, 0.028, 0.03), at + d * 0.06 + basis.col[1] * y, m["steel"],
				basis, 0.004)

	plate((0.80, -0.02, 0.60), 0.22, 0.30, 4)
	for direction in ((0.13, -0.90, 0.33), (-0.15, 0.82, 0.50)):
		plate(direction, 0.17, 0.17, 0)
	# A service hatch outline on the back, as drawn.
	at, d = _surface((0.30, 0.92, 0.30), -0.026)
	_box(k, "rear_access", (0.34, 0.38, 0.05), at, m["ivory"], _basis(d), 0.04)


def _mound_radius(angle):
	return 1.0 + 0.055 * math.sin(5 * angle + 0.7) + 0.04 * math.sin(11 * angle)


def _mound(k, m):
	rng = random.Random(332)
	segments = 26
	# (share of the outline, height, jitter)
	rings = [(1.0, 0.02, 0.01), (0.86, 0.19, 0.03), (0.66, 0.26, 0.05), (0.46, 0.33, 0.035), (0.20, 0.12, 0.03)]
	verts = []
	for level, (share, height, jitter) in enumerate(rings):
		for i in range(segments):
			a = math.tau * (i + 0.5 * (level % 2)) / segments
			r = share * _mound_radius(a) * (1 + rng.uniform(-0.03, 0.03))
			verts.append((1.66 * r * math.cos(a), 1.33 * r * math.sin(a), height + rng.uniform(-jitter, jitter)))
	verts.append((0, 0, 0.1))
	faces = [[], []]
	for level in range(len(rings) - 1):
		for i in range(segments):
			a, b = level * segments + i, level * segments + (i + 1) % segments
			c, d = a + segments, b + segments
			for tri in (((a, b, c), (b, d, c)) if level % 2 == 0 else ((a, b, d), (a, d, c))):
				faces[rng.random() < 0.35].append(tri)
	last = (len(rings) - 1) * segments
	faces[1] += [(last + i, last + (i + 1) % segments, len(verts) - 1) for i in range(segments)]
	skirt = [(i, (i + 1) % segments) for i in range(segments)]
	base = len(verts)
	verts += [(x, y, 0.0) for x, y, _z in verts[:segments]]
	faces[1] += [(base + i, base + j, j, i) for i, j in skirt]
	_mesh(k, "soil_mound", verts, faces[0], m["soil"])
	_mesh(k, "soil_mound_dark", verts, faces[1], m["soil_dark"])
	for i, (x, y, s) in enumerate(((-1.38, -0.42, 0.11), (-1.06, -0.62, 0.07), (0.42, -1.18, 0.07),
			(1.47, 0.30, 0.09), (1.30, -0.30, 0.07), (-0.62, 1.20, 0.10), (0.85, 1.08, 0.08), (-1.45, 0.45, 0.07))):
		_clump(k, "pebble", (x, y, 0.18), (s, s, s * 0.7), m["steel" if i % 3 == 0 else "soil"], 40 + i, detail=1)


def _loose_parts(k, m):
	# The torn-off skin panel lies hollow side up at the front left.
	turn = Matrix.Rotation(math.radians(-24), 3, "Z")
	origin = Vector((-0.68, -1.33, 0.20))

	def bend(x, y, z=0.0):
		return origin + turn @ Vector((x, y, z + 0.11 * (x / 0.47) ** 2 + 0.06 * y))

	def slab(name, x0, x1, y0, y1, z0, z1, mat, steps=6):
		verts = [bend(x0 + (x1 - x0) * i / steps, y, z) for z in (z0, z1) for y in (y0, y1) for i in range(steps + 1)]
		n = steps + 1
		faces = []
		for i in range(steps):
			faces.append((2 * n + i, 2 * n + i + 1, 3 * n + i + 1, 3 * n + i))
			faces.append((i, n + i, n + i + 1, i + 1))
			faces.append((i, i + 1, 2 * n + i + 1, 2 * n + i))
			faces.append((n + i, 3 * n + i, 3 * n + i + 1, n + i + 1))
		faces += [(0, 2 * n, 3 * n, n), (steps, n + steps, 3 * n + steps, 2 * n + steps)]
		return _mesh(k, name, verts, faces, mat)

	slab("shard", -0.47, 0.47, -0.33, 0.33, -0.06, 0.0, m["ivory"])
	slab("shard_lining", -0.37, 0.37, -0.25, 0.25, 0.0, 0.012, m["frame"])
	for x in (-0.22, 0.0, 0.22):
		slab("stiffener_cross", x - 0.028, x + 0.028, -0.28, 0.28, 0.01, 0.065, m["steel"], 1)
	for y in (-0.11, 0.11):
		slab("stiffener", -0.39, 0.39, y - 0.028, y + 0.028, 0.012, 0.055, m["frame"])
	for x in (-0.45, 0.33):
		slab("edge_tab", x, x + 0.12, -0.34, -0.27, -0.055, 0.012, m["orange"], 1)
	# The service cover rests on the soil at the front right.
	basis = Matrix.Rotation(math.radians(28), 3, "Z") @ Matrix.Rotation(math.radians(7), 3, "X")
	at = Vector((1.14, -0.90, 0.20))
	_box(k, "service_cover", (0.46, 0.38, 0.07), at, m["steel"], basis)
	for x in (-0.17, 0.17):
		for y in (-0.13, 0.13):
			_cyl(k, "cover_boss", 0.028, 0.03, at + basis @ Vector((x, y, 0.04)), m["frame"],
				axis=basis.col[2], seg=8, bevel=0)


def _pod_overgrowth(k, m):
	# Moss creeping over the hull: overlapping cushions that follow the surface.
	patches = [((-0.93, -0.30, 0.20), 0.30), ((0.12, -0.97, -0.02), 0.36), ((0.55, -0.83, 0.10), 0.26),
		((0.80, -0.40, 0.44), 0.30), ((-0.55, 0.30, 0.79), 0.24), ((0.55, 0.45, 0.70), 0.30),
		((-0.30, -0.62, -0.16), 0.22)]
	for i, (direction, size) in enumerate(patches):
		rng = random.Random(70 + i)
		at, d = _surface(direction, 0.0)
		basis = _basis(d)
		for j in range(4):
			offset = basis.col[0] * rng.uniform(-size, size) * 0.4 + basis.col[1] * rng.uniform(-size, size) * 0.45
			point = POD + (at + offset - POD).normalized() * (R + 0.005)
			away = (point - POD).normalized()
			if _in_breach(away, 0.02) or _in_doorway(away, 0.08) or away.angle(AXIS) < BAY_ANGLE + 0.2:
				continue
			s = size * rng.uniform(0.45, 0.75)
			_clump(k, "hull_moss", point, (s, s * 0.8, 0.07), m["moss"], 80 + 5 * i + j, _basis((point - POD)))
	for i, (x, y, size) in enumerate(((-1.28, -0.30, 0.50), (0.55, -1.12, 0.55), (1.28, -0.45, 0.34),
			(1.30, 0.62, 0.34), (-1.20, 0.68, 0.34), (-0.50, 1.10, 0.30))):
		_clump(k, "ground_moss", (x, y, 0.21), (size, size * 0.72, 0.12), m["moss"], 120 + i)
		_clump(k, "ground_moss_lobe", (x + size * 0.38, y + size * 0.16, 0.20), (size * 0.5, size * 0.4, 0.09),
			m["moss"], 140 + i)
	for i, (x, y, z) in enumerate(((-1.66, 0.02, 0.10), (1.63, 0.05, 0.11), (0.10, -1.24, 0.16),
			(0.30, -1.33, 0.08), (-1.36, -0.72, 0.12), (-0.80, 1.14, 0.16), (0.90, 1.12, 0.14))):
		big = i in (0, 1, 2, 5)
		_tuft(k, (x, y, z), 0.38 if big else 0.27, 0.34 if big else 0.24, m["grass_light" if i % 2 else "grass"], 200 + i)


def _wreck(k):
	m = _materials(k)
	_mound(k, m)
	_hull_panels(k, m)
	_cabin(k, m)
	_belly(k, m)
	_doorway(k, m)
	_seat(k, m)
	_bay(k, m)
	_masts(k, m)
	_fittings(k, m)
	_loose_parts(k, m)
	_pod_overgrowth(k, m)
	return _finish_model(k, "poi_wreck")


# ---------------------------------------------------------------- survey station

HUT_X = -0.15  # the shelter sits toward the crate side of the sled
HUT_W, HUT_D = 1.85, 1.55
DECK_Z = 0.24
MAST_X, MAST_Y = 1.34, -0.14


def _sled(k, m):
	for y in (-1.34, 1.34):
		_box(k, "runner", (3.46, 0.19, 0.09), (0, y, 0.045), m["frame"], bevel=0.02)
		for side in (-1, 1):
			# The upturned tip: a short block that climbs away from the runner's end.
			basis = Matrix.Rotation(math.radians(-32 * side), 3, "Y")
			_box(k, "runner_tip", (0.30, 0.19, 0.09), (side * 1.80, y, 0.115), m["frame"], basis, 0.02)
	for x in (-1.25, 0.0, 1.25):
		_box(k, "cross_bearer", (0.20, 2.72, 0.07), (x, 0, 0.11), m["frame"])
	_prism(k, "deck", _octagon(3.50, 2.72, 0.17), 0.12, DECK_Z, m["frame"], 0.03)
	for x in (-1.0, 1.0):
		_box(k, "deck_seam", (0.04, 0.42, 0.012), (x, -1.08, DECK_Z), m["steel"], bevel=0.003)


def _shelter(k, m):
	half_w, half_d = HUT_W / 2, HUT_D / 2
	_box(k, "hull", (HUT_W, HUT_D, 1.06), (HUT_X, 0, 0.76), m["ivory"], bevel=0.04)
	for sx in (-1, 1):
		for sy in (-1, 1):
			at = (HUT_X + sx * (half_w - 0.035), sy * (half_d - 0.035))
			_box(k, "corner_post", (0.15, 0.15, 1.04), (*at, 0.76), m["frame"], bevel=0.025)
			_box(k, "post_foot", (0.20, 0.20, 0.12), (*at, 0.30), m["frame"], bevel=0.025)
			_box(k, "post_head", (0.19, 0.19, 0.09), (*at, 1.24), m["frame"], bevel=0.02)
	# The two panel seams and the waist stripe run on all four faces, broken at the bay and the hatch.
	front = [(-half_w + 0.10, -0.43), (0.43, half_w - 0.10)]
	back = [(-half_w + 0.10, -0.02), (0.62, half_w - 0.10)]
	for z, height, mat, proud, broken in ((0.49, 0.14, m["orange"], 0.018, True), (0.74, 0.018, m["frame"], 0.006, False),
			(0.99, 0.018, m["frame"], 0.006, False)):
		for sy, spans in ((-1, front), (1, back)):
			for x0, x1 in (spans if broken else [(-half_w + 0.10, half_w - 0.10)]):
				_box(k, "stripe", (x1 - x0, proud * 2, height), (HUT_X + (x0 + x1) / 2, sy * half_d, z), mat, bevel=0.004)
		for sx in (-1, 1):
			_box(k, "stripe_side", (proud * 2, HUT_D - 0.20, height), (HUT_X + sx * half_w, 0, z), mat, bevel=0.004)


def _roof(k, m):
	x, y, cut = 1.05, 0.90, 0.11

	def outline(inset):
		w, d = x - inset, y - inset
		# Anticlockwise, with a cracked notch in the front edge near each corner.
		points = [(-w + cut, -d), (-0.80, -d), (-0.76, -d + 0.07), (-0.69, -d), (0.66, -d), (0.75, -d + 0.09),
			(0.79, -d), (w - cut, -d), (w, -d + cut), (w, d - cut), (w - cut, d), (-w + cut, d), (-w, d - cut),
			(-w, -d + cut)]
		return [(HUT_X + px, py) for px, py in points]

	_prism(k, "fascia_lip", outline(0.0), 1.28, 1.37, m["orange"], 0.015)
	_prism(k, "roof_bed", outline(0.07), 1.36, 1.40, m["frame"], 0.0)
	# Three roof panels with recessed seams between them.
	for x0, x1 in ((-0.99, -0.50), (-0.46, 0.46), (0.50, 0.99)):
		_box(k, "roof_panel", (x1 - x0, 1.68, 0.09), (HUT_X + (x0 + x1) / 2, 0, 1.415), m["frame"], bevel=0.025)
	for px in (-0.82, 0.82):
		for py in (-0.66, 0.66):
			_cyl(k, "roof_bolt", 0.04, 0.02, (HUT_X + px, py, 1.465), m["steel"], seg=10, bevel=0.004)


def _solar(k, m):
	lean = math.radians(30)  # from upright, the face turned up and forward
	normal = Vector((0, -math.cos(lean), math.sin(lean)))
	basis = _basis(normal)
	up = basis.col[1]
	centre = Vector((HUT_X - 0.05, 0.64, 1.77))
	_box(k, "solar_frame", (0.98, 0.52, 0.07), centre, m["steel"], basis, 0.02)
	face = centre + normal * 0.032
	_box(k, "solar_cells", (0.89, 0.43, 0.02), face, k.mat("poi_cells", CELL_FACE, 0.35, 0.1), basis, 0.0)
	for i in range(1, 6):
		_box(k, "cell_line", (0.022 if i % 2 else 0.04, 0.43, 0.012), face + basis.col[0] * (i * 0.89 / 6 - 0.445)
			+ normal * 0.012, m["steel"], basis, 0.0)
	_box(k, "cell_rail", (0.89, 0.022, 0.012), face + normal * 0.012, m["steel"], basis, 0.0)
	for side in (-1, 1):
		x = HUT_X - 0.05 + side * 0.53
		foot = Vector((x, 0.70, 1.46))
		pivot = Vector((x, centre.y, centre.z))
		_box(k, "bracket_foot", (0.13, 0.20, 0.06), foot + Vector((0, 0, 0.02)), m["frame"])
		_tube(k, "bracket", [foot, pivot], 0.035, m["steel"])
		_cyl(k, "bracket_pivot", 0.055, 0.08, pivot - Vector((side * 0.02, 0, 0)), m["frame"], axis=(1, 0, 0), seg=10)
		_tube(k, "bracket_brace", [foot + Vector((-side * 0.16, 0.10, 0)), centre - normal * 0.06
			+ basis.col[0] * side * 0.34 - up * 0.02], 0.028, m["steel"], seg=6)


def _console(k, m):
	y = -HUT_D / 2
	cx = HUT_X + 0.0
	frame = m["frame"]
	_box(k, "bay_back", (0.80, 0.10, 0.68), (cx, y - 0.03, 0.90), frame, bevel=0.02)
	for sx in (-1, 1):
		_box(k, "bay_cheek", (0.10, 0.20, 0.64), (cx + sx * 0.38, y - 0.09, 0.90), frame, bevel=0.03)
	_box(k, "visor_hood", (0.88, 0.18, 0.08), (cx, y - 0.08, 1.225), frame, bevel=0.025)
	_box(k, "screen_bezel", (0.62, 0.07, 0.42), (cx, y - 0.10, 0.95), m["steel"], bevel=0.02)
	_box(k, "screen", (0.52, 0.04, 0.33), (cx, y - 0.135, 0.955), k.mat("poi_screen", (0.09, 0.15, 0.14), 0.2, 0.2),
		bevel=0.008)
	slope = Matrix.Rotation(math.radians(24), 3, "X")
	deck = Vector((cx, y - 0.19, 0.61))
	_box(k, "keypad_deck", (0.84, 0.30, 0.10), deck, m["steel"], slope, 0.025)
	for dx, width in ((-0.19, 0.30), (0.09, 0.19), (0.30, 0.13)):
		_box(k, "keys", (width, 0.17, 0.045), deck + slope @ Vector((dx, -0.02, 0.055)), frame, slope, 0.012)
	k.cyl("emit_console", 0.033, 0.04, (cx + 0.24, y - 0.15, 0.735), k.mat("emit_console", CYAN[0], 0.4,
		emit=CONSOLE_GLOW, linear=True), rot=(math.pi / 2, 0, 0), seg=10, bevel=0)


def _rear(k, m):
	y = HUT_D / 2
	hx = HUT_X + 0.30  # left as seen from behind
	_box(k, "hatch_surround", (0.62, 0.07, 0.80), (hx, y + 0.015, 0.70), m["frame"], bevel=0.04)
	_box(k, "hatch_door", (0.52, 0.06, 0.70), (hx, y + 0.055, 0.70), m["steel"], bevel=0.05)
	for z in (0.50, 0.92):
		_box(k, "hatch_hinge", (0.09, 0.06, 0.11), (hx + 0.27, y + 0.085, z), m["steel"], bevel=0.012)
	_tube(k, "hatch_handle", [(hx - 0.18, y + 0.08, 0.80), (hx - 0.18, y + 0.125, 0.78), (hx - 0.18, y + 0.125, 0.64),
		(hx - 0.18, y + 0.08, 0.62)], 0.022, m["frame"], seg=6)
	lx = HUT_X - 0.47
	_box(k, "louver_frame", (0.44, 0.06, 0.44), (lx, y + 0.02, 0.99), m["frame"], bevel=0.02)
	for i in range(5):
		_box(k, "slat", (0.34, 0.07, 0.042), (lx, y + 0.055, 0.85 + 0.07 * i), m["steel"],
			Matrix.Rotation(math.radians(-25), 3, "X"), 0.006)


def _mast(k, m):
	at = (MAST_X, MAST_Y)
	_prism(k, "pedestal_flange", [(MAST_X + x, MAST_Y + y) for x, y in _octagon(0.62, 0.62, 0.18)],
		DECK_Z, DECK_Z + 0.09, m["frame"])
	for i in range(4):
		a = math.tau * i / 4 + math.tau / 8
		out = Vector((math.cos(a), math.sin(a), 0))
		side = Vector((-out.y, out.x, 0)) * 0.03
		low = Vector((*at, DECK_Z + 0.08))
		verts = [low + out * 0.27 + side * s for s in (1, -1)]
		verts += [low + out * 0.10 + side * s for s in (1, -1)]
		verts += [low + out * 0.10 + Vector((0, 0, 0.27)) + side * s for s in (1, -1)]
		_mesh(k, "gusset", verts, [(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)], m["frame"])
		_cyl(k, "flange_bolt", 0.035, 0.03, low + out * 0.30 + Vector((0, 0, 0.02)), m["steel"], seg=8, bevel=0.004)
	for name, r, z0, z1, mat in (("mast_low", 0.155, 0.32, 0.82, "frame"), ("mast_mid", 0.095, 0.82, 1.55, "steel"),
			("mast_top", 0.068, 1.55, 2.26, "steel")):
		_cyl(k, name, r, z1 - z0, (*at, (z0 + z1) / 2), m[mat], seg=14)
	for r, z in ((0.19, 0.82), (0.13, 1.55)):
		_cyl(k, "mast_collar", r, 0.11, (*at, z), m["frame"], seg=14)
	front = MAST_Y - 0.17
	_tube(k, "conduit_loop", [(MAST_X, front + 0.02, 0.84), (MAST_X + 0.02, front - 0.10, 0.82),
		(MAST_X + 0.04, front - 0.13, 0.66), (MAST_X + 0.03, front - 0.11, 0.50), (MAST_X, front, 0.46)],
		0.035, m["frame"])
	for z in (0.84, 0.46):
		_cyl(k, "conduit_gland", 0.055, 0.07, (MAST_X, front + 0.02, z), m["frame"], axis=(0, 1, 0), seg=10)
	side = HUT_X + HUT_W / 2
	_tube(k, "power_cable", [(MAST_X - 0.07, MAST_Y, 2.18), (MAST_X - 0.26, MAST_Y, 2.06), (MAST_X - 0.33, MAST_Y, 1.76),
		(MAST_X - 0.33, MAST_Y, 1.42), (MAST_X - 0.31, MAST_Y, 1.18), (side + 0.10, MAST_Y, 1.05),
		(side - 0.02, MAST_Y, 1.06)], 0.030, m["frame"])


def _dish(k, m):
	normal = Vector((-0.04, -0.70, 0.71)).normalized()
	basis = _basis(normal)
	right, up = basis.col[0], basis.col[1]
	centre = Vector((MAST_X - 0.01, MAST_Y - 0.08, 2.48))
	sides = 12

	def ring(radius, depth):
		return [centre + (right * math.cos(math.tau * i / sides) + up * math.sin(math.tau * i / sides)) * radius
			+ normal * depth for i in range(sides)]

	def bands(name, profile, mat):
		verts = [v for radius, depth in profile for v in ring(radius, depth)]
		faces = []
		for row in range(len(profile) - 1):
			for i in range(sides):
				a, b = row * sides + i, row * sides + (i + 1) % sides
				faces.append((a, b, b + sides, a + sides))
		return _mesh(k, name, verts, faces, mat)

	bands("dish_bowl", [(0.485, 0.07), (0.34, -0.05), (0.14, -0.12)], m["ivory"])
	bands("dish_back", [(0.485, 0.05), (0.36, -0.12), (0.17, -0.22)], m["ivory"])
	bands("dish_rim", [(0.485, 0.07), (0.49, 0.095), (0.54, 0.09), (0.53, 0.04), (0.485, 0.05)], m["orange"])
	_cyl(k, "bowl_floor", 0.15, 0.03, centre - normal * 0.12, m["ivory"], axis=normal, seg=sides)
	_cyl(k, "backing_hub", 0.19, 0.10, centre - normal * 0.23, m["frame"], axis=normal, seg=sides)
	_cyl(k, "bowl_hub", 0.11, 0.05, centre - normal * 0.085, m["frame"], axis=normal, seg=16)
	focus = centre + normal * 0.27
	_tube(k, "feed_stem", [centre - normal * 0.08, focus], 0.04, m["steel"], seg=10)
	_cyl(k, "feed_head", 0.072, 0.12, focus, m["steel"], axis=normal, seg=12)
	_cyl(k, "feed_cap", 0.045, 0.03, focus + normal * 0.075, m["ivory"], axis=normal, seg=12, bevel=0.004)
	for angle in (math.radians(160), math.radians(35), math.radians(265)):
		tip = centre + (right * math.cos(angle) + up * math.sin(angle)) * 0.36 + normal * 0.0
		_tube(k, "feed_strut", [tip, focus], 0.024, m["steel"], seg=6)
		_box(k, "strut_foot", (0.075, 0.075, 0.06), tip, m["frame"], basis, 0.01)
	# The yoke: two cheeks from the mast head up to a pivot behind the hub.
	head = Vector((MAST_X, MAST_Y, 2.27))
	pivot = centre - normal * 0.30
	_cyl(k, "yoke_base", 0.11, 0.14, head, m["frame"], seg=12)
	for side in (-0.085, 0.085):
		_tube(k, "yoke_cheek", [head + Vector((side, 0, 0)), pivot + Vector((side, 0, 0))], 0.045, m["frame"])
	_cyl(k, "yoke_pivot", 0.07, 0.27, pivot, m["steel"], axis=(1, 0, 0), seg=12)


def _crate(k, m):
	cx, cy = -1.40, 0.18
	_box(k, "crate_body", (0.50, 0.68, 0.34), (cx, cy, DECK_Z + 0.18), m["ivory"], bevel=0.035)
	_box(k, "crate_lid", (0.52, 0.70, 0.13), (cx, cy, DECK_Z + 0.415), m["ivory"], bevel=0.035)
	_box(k, "crate_seam", (0.50, 0.68, 0.025), (cx, cy, DECK_Z + 0.35), m["frame"], bevel=0.004)
	for sx in (-1, 1):
		for sy in (-1, 1):
			for z in (DECK_Z + 0.06, DECK_Z + 0.43):
				_box(k, "bumper", (0.11, 0.11, 0.12), (cx + sx * 0.22, cy + sy * 0.31, z), m["frame"], bevel=0.025)
	_box(k, "latch", (0.05, 0.15, 0.13), (cx - 0.27, cy, DECK_Z + 0.33), m["orange"], bevel=0.012)
	_box(k, "latch_clasp", (0.05, 0.08, 0.05), (cx - 0.285, cy, DECK_Z + 0.27), m["frame"], bevel=0.008)


def _tripod(k, m):
	head = Vector((HUT_X - HUT_W / 2 - 0.10, -0.55, 1.13))
	feet = [Vector((-1.50, -0.52, DECK_Z)), Vector((-1.29, -0.72, DECK_Z)), Vector((-1.25, -0.42, DECK_Z))]
	for foot in feet:
		top = head + (foot - head).normalized() * 0.10
		_tube(k, "leg", [foot, top], 0.034, m["steel"])
		axis = (top - foot).normalized()
		_cyl(k, "leg_collar", 0.052, 0.09, foot.lerp(top, 0.16), m["orange"], axis=axis, seg=10)
		_cyl(k, "leg_clamp", 0.055, 0.14, foot.lerp(top, 0.84), m["orange"], axis=axis, seg=10)
		_cyl(k, "leg_shoe", 0.042, 0.06, foot + axis * 0.02, m["frame"], axis=axis, seg=8)
	_cyl(k, "tripod_neck", 0.075, 0.10, head - Vector((0, 0, 0.04)), m["frame"], seg=12)
	_cyl(k, "tripod_head", 0.11, 0.07, head + Vector((0, 0, 0.04)), m["frame"], seg=12)


def _station_overgrowth(k, m):
	# Flat cushions over the deck edge, one stone-like cushion on the ground beside the sled.
	for i, (x, y, z, size) in enumerate(((-1.45, -1.05, 0.25, 0.46), (1.28, -1.02, 0.25, 0.48),
			(1.50, 0.95, 0.25, 0.36), (-1.66, -0.30, 0.20, 0.26))):
		for j, (dx, dy, s) in enumerate(((0, 0, 1.0), (0.24, 0.07, 0.45), (-0.09, -0.22, 0.34))):
			_clump(k, "moss", (x + dx * size * 1.6, y + dy, z), (size * s, size * s * 0.66, 0.07 if z > 0.21 else 0.20),
				m["moss"], 300 + 5 * i + j)
	_clump(k, "moss", (-0.95, -1.52, 0.07), (0.46, 0.34, 0.24), m["moss"], 340)
	for i, (x, y, z, size) in enumerate(((-0.62, -1.50, 0.0, 0.34), (0.95, -1.55, 0.0, 0.24), (1.62, -0.72, DECK_Z, 0.32),
			(1.02, 1.08, DECK_Z, 0.30), (-1.48, 1.05, DECK_Z, 0.24))):
		_tuft(k, (x, y, z), size, size * 0.85, m["grass_light" if i % 2 else "grass"], 400 + i)


def _survey_station(k):
	m = _materials(k)
	_sled(k, m)
	_shelter(k, m)
	_roof(k, m)
	_solar(k, m)
	_console(k, m)
	_rear(k, m)
	_mast(k, m)
	_dish(k, m)
	_crate(k, m)
	_tripod(k, m)
	_station_overgrowth(k, m)
	return _finish_model(k, "poi_survey_station", keep=("emit_console",))


BUILDERS = {"poi_wreck": _wreck, "poi_survey_station": _survey_station}


def export(name, path, export_fn):
	export_fn(BUILDERS[name](Kit()), path)
