"""The observatory (#334): a 3x3 rotunda with a slit dome and a telescope, from docs/art-direction/mockups/334/.

Two meshes: `observatory` stays still and `anim_dome` turns about its origin on the vertical axis, so everything on
the dome stays inside the circular base ring. Angles are measured from the front (-Y), positive toward +X.
"""
import math

import bmesh
import bpy
from mathutils import Vector

from building_models import BRUSHED, CHARCOAL, CYAN, IVORY, ORANGE

PIVOT_Z = 2.18
DOME_Z = 2.36  # where the dome shell starts
DOME_R = 1.66
RISE = 1.74  # shell height above DOME_Z
DOME_K = RISE / DOME_R
PANEL_DEPTH = 0.045  # the seam grooves are the gaps between raised panels
LINER_R = 1.54
CAVITY = ((0.022, 0.030, 0.040), 0.85, 0.05)  # darker than the frame: the game has no occlusion to shade the slit
SLIT_HALF = 0.44
SLIT_BACK = 1.0  # the slit runs from the front over the zenith to this +Y
SEAM = 0.022  # half width of a seam groove
RAIL_X = SLIT_HALF + 0.07  # the slit stays clear; the rails run beside it
DRUM_R = 1.68
FACES = 12


def _polar(r, a, z):
	return (r * math.sin(a), -r * math.cos(a), z)


class _Parts:
	"""The shared finishes and a helper for meshes built from vertex lists."""

	def __init__(self, k):
		self.k = k
		self.ivory = k.finish("observatory_hull", IVORY)
		self.dark = k.finish("observatory_frame", CHARCOAL)
		self.cavity = k.finish("observatory_cavity", CAVITY)
		self.steel = k.finish("observatory_steel", BRUSHED)
		self.orange = k.finish("paint_observatory_band", ORANGE)
		self.cyan = k.finish("emit_status", CYAN)

	def mesh(self, name, verts, faces, mat, bevel=0.0, smooth=False, recalc=True):
		data = bpy.data.meshes.new(name)
		data.from_pydata(verts, [], faces)
		if recalc:
			bm = bmesh.new()
			bm.from_mesh(data)
			bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
			bm.to_mesh(data)
			bm.free()
		o = bpy.data.objects.new(name, data)
		bpy.context.scene.collection.objects.link(o)
		bpy.ops.object.select_all(action="DESELECT")
		o.select_set(True)
		bpy.context.view_layer.objects.active = o
		self.k._finish(mat, name, bevel, None, smooth=False)
		if smooth:
			for poly in data.polygons:
				poly.use_smooth = True
			data.set_sharp_from_angle(angle=math.radians(35))
		return o

	def ring(self, name, r_in, r_out, z0, z1, mat, seg=FACES, bevel=0.02, a0=0.0, smooth=False):
		"""A solid prism (r_in 0) or a closed flat ring, its first corner at angle a0."""
		angles = [a0 + math.tau * i / seg for i in range(seg)]
		loops = [(r_out, z0), (r_out, z1)] + ([(r_in, z1), (r_in, z0)] if r_in else [])
		verts = [_polar(r, a, z) for r, z in loops for a in angles]
		faces = []
		for j in range(len(loops) if r_in else 1):
			n = (j + 1) % len(loops)
			faces += [(j * seg + i, j * seg + (i + 1) % seg, n * seg + (i + 1) % seg, n * seg + i) for i in range(seg)]
		if not r_in:
			faces += [tuple(range(seg)), tuple(range(seg, 2 * seg))]
		return self.mesh(name, verts, faces, mat, bevel=bevel, smooth=smooth)

	def sweep(self, name, sections, mat, bevel=0.012):
		"""A closed bar through a list of four-corner cross sections."""
		verts = [p for s in sections for p in s]
		faces = [(0, 1, 2, 3), tuple(len(verts) - 4 + i for i in range(4))]
		for j in range(len(sections) - 1):
			a, b = 4 * j, 4 * (j + 1)
			faces += [(a + i, a + (i + 1) % 4, b + (i + 1) % 4, b + i) for i in range(4)]
		return self.mesh(name, verts, faces, mat, bevel=bevel, smooth=True)

	def face_box(self, name, a, r, size, z, mat, along=0.0, bevel=0.02):
		"""A box lying against the drum at angle a: size is (width, depth, height), r is the box centre."""
		x, y, _ = _polar(r, a, 0)
		x += along * math.cos(a)
		y += along * math.sin(a)
		return self.k.box(name, size, (x, y, z), mat, rot=(0, 0, a), bevel=bevel)


def _dome_point(r, az, el):
	x, y, _ = _polar(r * math.cos(el), az, 0)
	return (x, y, DOME_Z + r * DOME_K * math.sin(el))


def _cut_slit(o):
	bm = bmesh.new()
	bm.from_mesh(o.data)
	for co, no in (((SLIT_HALF, 0, 0), (1, 0, 0)), ((-SLIT_HALF, 0, 0), (1, 0, 0)), ((0, SLIT_BACK, 0), (0, 1, 0))):
		bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
	gone = [f for f in bm.faces if abs(f.calc_center_median().x) < SLIT_HALF and f.calc_center_median().y < SLIT_BACK]
	bmesh.ops.delete(bm, geom=gone, context="FACES")
	bm.to_mesh(o.data)
	bm.free()


def _grid(nu, nv, offset=0, flip=False):
	faces = []
	for j in range(nv):
		for i in range(nu):
			a = offset + j * (nu + 1) + i
			f = (a, a + 1, a + nu + 2, a + nu + 1)
			faces.append(f[::-1] if flip else f)
	return faces


def _shell(p, name, r, mat, inward=False):
	"""One full dome surface, open along the slit."""
	nu, nv = 40, 10
	els = [math.pi / 2 * j / nv for j in range(nv + 1)]
	verts = [_dome_point(r, math.tau * i / nu, min(el, math.radians(89.5))) for el in els for i in range(nu + 1)]
	o = p.mesh(name, verts, _grid(nu, nv, flip=inward), mat, smooth=True, recalc=False)
	_cut_slit(o)


def _panel(p, az0, az1, el0, el1):
	nu = max(2, int(math.degrees(az1 - az0) / 12))
	nv = max(2, int(math.degrees(el1 - el0) / 11))
	verts = []
	for r in (DOME_R, DOME_R - PANEL_DEPTH):
		for j in range(nv + 1):
			el = el0 + (el1 - el0) * j / nv
			el = min(max(el, el0 + SEAM / DOME_R), el1 - SEAM / DOME_R)
			pad = SEAM / (DOME_R * max(math.cos(el), 0.12))
			verts += [_dome_point(r, az0 + pad + (az1 - az0 - 2 * pad) * i / nu, el) for i in range(nu + 1)]
	# The outer face and the walls of its groove; the core hides the inside.
	count = (nu + 1) * (nv + 1)
	rim = list(range(nu)) + [nu + j * (nu + 1) for j in range(nv)]
	rim += [count - 1 - i for i in range(nu)] + [(nv - j) * (nu + 1) for j in range(nv)]
	faces = _grid(nu, nv) + [(b, a, a + count, b + count) for a, b in zip(rim, rim[1:] + rim[:1])]
	o = p.mesh("dome_panel", verts, faces, p.ivory, smooth=True)
	_cut_slit(o)


def _rail_section(x0, x1, c, t, dr0, dr1):
	"""Cross section of a slit rail: the dome's profile in the plane x = c, at sweep angle t."""
	base = math.sqrt(DOME_R ** 2 - c ** 2)
	out = []
	for x, dr in ((x0, dr0), (x1, dr0), (x1, dr1), (x0, dr1)):
		out.append((x, -(base + dr) * math.cos(t), DOME_Z + (base + dr) * DOME_K * math.sin(t)))
	return out


def _rails(p):
	for side in (-1, 1):
		c = side * RAIL_X
		end = math.acos(-SLIT_BACK / math.sqrt(DOME_R ** 2 - c ** 2))
		ts = [end * i / 16 for i in range(17)]
		p.sweep("slit_rail", [_rail_section(c - 0.07, c + 0.07, c, t, -0.13, 0.045) for t in ts], p.dark)
		p.sweep("rail_flange", [_rail_section(c - 0.045 + side * 0.06, c + 0.045 + side * 0.06, c, t, 0.02, 0.075) for t in ts], p.steel)


def _height(x, y):
	return DOME_Z + DOME_K * math.sqrt(max(DOME_R ** 2 - x * x - y * y, 0.01))


def _hood(p):
	def plate(name, half, y0, y1, lift, thick, mat):
		nu, nv = 8, 6
		xs = [-half + 2 * half * i / nu for i in range(nu + 1)]
		ys = [y0 + (y1 - y0) * j / nv for j in range(nv + 1)]
		verts = [(x, y, _height(x, y) + lift + h) for h in (thick, 0.0) for y in ys for x in xs]
		count = (nu + 1) * (nv + 1)
		faces = _grid(nu, nv) + _grid(nu, nv, offset=count, flip=True)
		edge = [i for i in range(nu)] + [nu + j * (nu + 1) for j in range(nv)]
		edge += [count - 1 - i for i in range(nu)] + [(nv - j) * (nu + 1) for j in range(nv)]
		faces += [(b, a, a + count, b + count) for a, b in zip(edge, edge[1:] + edge[:1])]
		p.mesh(name, verts, faces, mat, bevel=0.03, smooth=True)

	plate("shutter_drive", 0.44, 0.84, 1.40, 0.0, 0.07, p.dark)
	plate("shutter_hood", 0.48, 0.78, 1.44, 0.055, 0.075, p.orange)


def _telescope(p):
	k = p.k
	tip = Vector((0, -1.22, 3.72))
	angle = math.radians(42)
	d = Vector((0, -math.cos(angle), math.sin(angle)))  # along the barrel, toward the lens
	up = Vector((0, math.sin(angle), math.cos(angle)))
	back = tip - d * 1.85

	def tube(name, a, b, r, mat, seg=24, bevel=0.015):
		p0, p1 = back + d * a, back + d * b
		rot = Vector((0, 0, 1)).rotation_difference(d).to_euler()
		return k.cyl(name, r, (p1 - p0).length, tuple((p0 + p1) / 2), mat, rot=tuple(rot), seg=seg, bevel=bevel)

	tube("barrel_back", 0.0, 0.42, 0.24, p.steel)
	tube("barrel", 0.40, 1.62, 0.29, p.ivory)
	tube("barrel_collar", 0.62, 0.76, 0.31, p.dark)
	tube("barrel_collar", 1.06, 1.18, 0.31, p.dark)
	tube("barrel_band", 1.46, 1.62, 0.305, p.orange, bevel=0.008)
	tube("baffle", 1.60, 1.84, 0.29, p.steel)
	tube("lens_seat", 1.83, 1.86, 0.25, p.dark, bevel=0)
	tube("lens", 1.84, 1.885, 0.215, p.cyan)
	finder = back + d * 0.75 + up * 0.27 + Vector((-0.33, 0, 0))
	rot = Vector((0, 0, 1)).rotation_difference(d).to_euler()
	for name, at, length, r, mat in (("finder", 0.0, 0.62, 0.07, p.ivory), ("finder_ring", 0.29, 0.08, 0.09, p.dark),
			("finder_ring", -0.2, 0.07, 0.085, p.steel), ("finder_lens", 0.33, 0.03, 0.06, p.cyan)):
		k.cyl(name, r, length, tuple(finder + d * at), mat, rot=tuple(rot), seg=14, bevel=0.008)
	for at in (-0.18, 0.15):
		k.beam("finder_mount", tuple(finder + d * at), tuple(back + d * (0.75 + at)), 0.025, p.dark)
	pivot = back + d * 0.82
	for side in (-1, 1):
		k.box("yoke_arm", (0.09, 0.26, pivot.z - 2.28), (side * 0.37, pivot.y, (pivot.z + 2.28) / 2), p.dark, bevel=0.025)
		k.cyl("trunnion", 0.13, 0.11, (side * 0.39, pivot.y, pivot.z), p.steel, rot=(0, math.pi / 2, 0), seg=16)
	k.box("yoke_base", (0.84, 0.34, 0.14), (0, pivot.y, 2.60), p.dark, bevel=0.03)
	p.ring("pedestal", 0, 0.56, 2.27, 2.45, p.steel, seg=32, bevel=0.01, smooth=True)
	p.ring("pedestal_cap", 0, 0.44, 2.45, 2.55, p.dark, seg=32, bevel=0.01, smooth=True)


def _dome(p):
	p.ring("dome_trim", 1.52, 1.73, 2.24, 2.37, p.orange, seg=56, bevel=0.022, smooth=True)
	p.ring("dome_floor", 0, 1.53, 2.235, 2.27, p.cavity, seg=48, bevel=0, smooth=True)
	p.ring("dome_lip", 1.50, 1.525, 2.26, 2.38, p.cavity, seg=56, bevel=0, smooth=True)  # hides the ring inside
	_shell(p, "dome_core", DOME_R - PANEL_DEPTH, p.ivory)
	_shell(p, "dome_liner", LINER_R, p.cavity, inward=True)
	els = [math.radians(v) for v in (0, 22, 44, 66, 90)]
	azs = [math.radians(v) for v in (-180, -135, -90, -45, 0, 45, 90, 135, 180)]
	for el0, el1 in zip(els, els[1:]):
		for az0, az1 in zip(azs, azs[1:]):
			_panel(p, az0, az1, el0, el1)
	_rails(p)
	_hood(p)
	_telescope(p)


def _drum(p):
	p.ring("base_plinth_low", 0, 2.05, 0.0, 0.14, p.dark, bevel=0.035)
	p.ring("base_plinth_top", 0, 1.92, 0.13, 0.24, p.dark, bevel=0.03)
	p.ring("rotunda_drum_low", 0, DRUM_R, 0.23, 1.29, p.ivory, bevel=0.025)
	p.ring("rotunda_seam", 0, DRUM_R - 0.035, 1.28, 1.34, p.ivory, bevel=0)
	p.ring("rotunda_drum_high", 0, DRUM_R, 1.33, 1.95, p.ivory, bevel=0.025)
	for i in range(1, FACES):
		if i == FACES // 2:
			continue
		a = math.tau * i / FACES
		p.face_box("pilaster", a, DRUM_R + 0.005, (0.14, 0.14, 1.70), 1.09, p.dark)
		p.face_box("pilaster_foot", a, DRUM_R + 0.05, (0.18, 0.16, 0.16), 0.30, p.dark)
	# Band: one straight piece per drum face, cut short at the door and the hatch.
	edge = 2 * (DRUM_R + 0.012) * math.sin(math.pi / FACES)
	mid = (DRUM_R + 0.012) * math.cos(math.pi / FACES)
	for i in range(FACES):
		a = math.tau * (i + 0.5) / FACES
		if i in (0, FACES - 1):  # the vestibule covers the inner part of the two front faces
			keep = edge - 0.72
			along = 0.36 if i == 0 else -0.36
		elif i in (FACES // 2 - 1, FACES // 2):
			keep = edge - 0.46
			along = -0.23 if i == FACES // 2 - 1 else 0.23
		else:
			keep, along = edge, 0.0
		p.face_box("band_low", a, mid, (keep, 0.05, 0.17), 0.56, p.orange, along=along, bevel=0.008)


def _collar(p):
	k = p.k
	p.ring("collar_underside", 0, 1.74, 1.93, 1.99, p.dark, bevel=0.02)
	p.ring("azimuth_collar", 0, 1.80, 1.97, 2.12, p.dark, bevel=0.03)
	p.ring("bearing_plate", 0, 1.72, 2.11, 2.16, p.dark, seg=48, bevel=0.008, smooth=True)
	k.torus("bearing_rail", 1.79, 0.04, (0, 0, 2.18), p.steel)
	for i in range(FACES):
		a = math.tau * i / FACES
		p.face_box("collar_lug", a, 1.79, (0.17, 0.12, 0.27), 2.055, p.dark)
		p.face_box("roller_bogie", a, 1.79, (0.19, 0.16, 0.12), 2.18, p.steel, bevel=0.015)


def _entry(p):
	k = p.k
	k.box("vestibule", (1.36, 0.50, 1.56), (0, -1.66, 1.02), p.dark, bevel=0.03)
	for x in (-0.57, 0.57):
		k.box("vestibule_jamb", (0.22, 0.14, 1.56), (x, -1.94, 1.02), p.dark, bevel=0.03)
	k.box("vestibule_head", (0.94, 0.14, 0.22), (0, -1.94, 1.69), p.dark, bevel=0.02)
	for x in (-0.227, 0.227):
		k.box("airlock_door", (0.44, 0.08, 1.22), (x, -1.93, 0.86), p.steel, bevel=0.012)
		k.box("door_panel", (0.27, 0.03, 0.80), (x, -1.975, 0.86), p.steel, bevel=0.012)
		k.box("door_handle", (0.035, 0.04, 0.22), (x * 0.35, -1.99, 0.84), p.dark, bevel=0.006)
	k.box("lintel_light", (0.38, 0.06, 0.08), (0, -2.02, 1.66), p.cyan, bevel=0.012)
	k.box("eyebrow_canopy", (1.46, 0.60, 0.14), (0, -1.74, 1.87), p.ivory, bevel=0.035)
	k.box("canopy_fascia", (1.20, 0.09, 0.13), (0, -2.07, 1.85), p.orange, bevel=0.02)
	for side in (-1, 1):
		k.box("canopy_corner", (0.24, 0.09, 0.13), (side * 0.66, -2.01, 1.82), p.orange,
			rot=(0, side * math.radians(30), 0), bevel=0.02)
		k.box("canopy_side", (0.07, 0.30, 0.11), (side * 0.73, -1.86, 1.81), p.orange, bevel=0.015)
	# Three steps up to the plinth, inside the 3x3 footprint.
	for i in range(3):
		front = -2.2 + i * 0.09
		k.box("entry_step", (0.96, -1.90 - front, 0.08), (0, (front - 1.90) / 2, 0.04 + i * 0.08), p.steel, bevel=0.012)
	for side in (-1, 1):
		x = side * 0.54
		section = [((x - 0.06, y, z0), (x + 0.06, y, z0), (x + 0.06, y, z1), (x - 0.06, y, z1))
			for y, z0, z1 in ((-2.2, 0.0, 0.11), (-1.95, 0.0, 0.29), (-1.85, 0.0, 0.29))]
		p.sweep("stair_stringer", section, p.dark)


def _flanks(p):
	k = p.k
	# Cooling louver on the asset's right (-X).
	a = -math.tau / 8
	r = DRUM_R * math.cos(math.pi / FACES)
	p.face_box("louver_housing", a, r + 0.09, (0.64, 0.24, 0.90), 1.14, p.dark, bevel=0.045)
	for i in range(5):
		p.face_box("louver_slat", a, r + 0.235, (0.48, 0.07, 0.065), 0.84 + i * 0.125, p.steel, bevel=0.012)
	p.face_box("louver_accent", a, r + 0.23, (0.30, 0.05, 0.055), 1.50, p.orange, bevel=0.008)
	# Telemetry cabinet on the asset's left (+X), with two conduits on its door side.
	a = math.tau / 8
	p.face_box("telemetry_cabinet", a, r + 0.15, (0.52, 0.32, 1.02), 0.99, p.ivory, along=0.06, bevel=0.05)
	p.face_box("cabinet_foot", a, r + 0.15, (0.46, 0.30, 0.24), 0.36, p.dark, along=0.06)
	p.face_box("screen_frame", a, r + 0.31, (0.34, 0.04, 0.34), 1.14, p.dark, along=0.08, bevel=0.012)
	p.face_box("screen", a, r + 0.335, (0.25, 0.03, 0.23), 1.16, p.cyan, along=0.08, bevel=0.006)
	p.face_box("cabinet_slot", a, r + 0.315, (0.24, 0.03, 0.05), 0.82, p.dark, along=0.08, bevel=0.006)

	def at(along, out, z):
		x, y, _ = _polar(r + out, a, 0)
		return (x + along * math.cos(a), y + along * math.sin(a), z)

	for along, out, top in ((-0.34, 0.22, 1.24), (-0.25, 0.30, 0.74)):
		k.beam("conduit", at(along, out, 0.16), at(along, out, top), 0.04, p.steel)
		k.beam("conduit_bend", at(along, out, top), at(along + 0.16, out - 0.06, top + 0.08), 0.04, p.steel)
		k.sphere("conduit_elbow", 0.045, at(along, out, top), p.steel, seg=10)
		k.cyl("conduit_clip", 0.055, 0.08, at(along, out, 0.42), p.steel, seg=10, bevel=0)


def _rear(p):
	k = p.k
	k.box("hatch_frame", (0.86, 0.16, 0.90), (0, 1.70, 0.70), p.dark, bevel=0.09)
	k.box("maintenance_hatch", (0.68, 0.06, 0.70), (0, 1.79, 0.70), p.dark, bevel=0.07)
	for z in (0.50, 0.90):
		k.box("hatch_hinge", (0.07, 0.05, 0.14), (-0.28, 1.83, z), p.steel, bevel=0.012)
	k.box("hatch_handle", (0.06, 0.05, 0.20), (0.24, 1.84, 0.70), p.steel, bevel=0.012)
	for x in (-0.60, 0.60):
		k.beam("rear_conduit", (x, 1.66, 0.20), (x, 1.66, 1.42), 0.045, p.steel)
		k.beam("rear_conduit_bend", (x, 1.66, 1.42), (x, 1.50, 1.52), 0.045, p.steel)
		k.sphere("rear_conduit_elbow", 0.05, (x, 1.66, 1.42), p.steel, seg=10)
		k.cyl("rear_conduit_clip", 0.065, 0.09, (x, 1.66, 0.55), p.steel, seg=10, bevel=0)
	# The ladder ends on the collar, outside the radius the dome turns in.
	for x in (-0.19, 0.19):
		k.box("ladder_rail", (0.08, 0.08, 1.02), (x, 1.885, 1.61), p.dark, bevel=0.012)
		k.box("ladder_standoff", (0.06, 0.24, 0.06), (x, 1.76, 1.48), p.dark, bevel=0.008)
	for i in range(5):
		k.box("ladder_rung", (0.34, 0.055, 0.055), (0, 1.885, 1.20 + i * 0.19), p.dark, bevel=0.01)


def _chamfer(objs):
	"""One-segment bevels: with this many small parts, rounder ones cost triangles nobody sees at game zoom."""
	for o in objs:
		for modifier in o.modifiers:
			modifier.segments = 1


def _join(k, parts, name):
	bpy.ops.object.select_all(action="DESELECT")
	for part in parts:
		part.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	bpy.ops.object.convert(target="MESH")
	bpy.ops.object.join()
	joined = bpy.context.active_object
	joined.name = name
	joined.data.name = name
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	return joined


def build(k):
	p = _Parts(k)
	for make in (_drum, _collar, _entry, _flanks, _rear):
		make(p)
	static = k.objs[:]
	k.objs = []
	_dome(p)
	turning = k.objs[:]
	_chamfer(static + turning)
	body = _join(k, static, "observatory")
	dome = _join(k, turning, "anim_dome")
	bpy.context.scene.cursor.location = (0, 0, PIVOT_Z)
	bpy.ops.object.select_all(action="DESELECT")
	dome.select_set(True)
	bpy.context.view_layer.objects.active = dome
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
	k.objs = [body, dome]
	for o in k.objs:
		top = max((o.matrix_world @ v.co).z for v in o.data.vertices)
		print(o.name, "triangles", sum(len(f.vertices) - 2 for f in o.data.polygons), "top %.3f" % top,
			"surfaces", len(o.data.materials))
	turn_radius = max(Vector((v.co.x, v.co.y)).length for v in dome.data.vertices)
	print("anim_dome turn radius %.3f" % turn_radius)
