"""The two ancient points of interest (#333): the ruin ring and the glowing grotto (bpy, headless).

Mockups and part tables: docs/art-direction/mockups/333/. Blender Z is up and the front faces -Y, which becomes +Z
in the glb. Angles are measured from the front toward the asset's left (+X): see `_polar`. Each model exports one
static mesh named after the asset, one `emit_crystal` mesh and, for the grotto, a `lamp_grotto` empty.
"""
import math
import random

import bmesh
import bpy
from mathutils import Vector

from building_models import Kit

SEED = 333

# sRGB colours from the spec tables; (colour, roughness)
RUIN = {
	"curb": ((0x52, 0x57, 0x64), 0.9),
	"apron": ((0x6C, 0x72, 0x80), 0.9),
	"gap": ((0x45, 0x4A, 0x56), 0.95),
	"monolith": ((0x83, 0x88, 0x96), 0.85),
	"flank": ((0x7C, 0x82, 0x90), 0.85),
	"groove": ((0x4D, 0x52, 0x5E), 0.95),
	"plinth": ((0x72, 0x78, 0x86), 0.85),
	"moss": ((0x58, 0xA6, 0x38), 0.95),
	"grass": ((0x25, 0x6B, 0x4E), 0.9),
}
GROTTO = {
	"slate": ((0x7B, 0x80, 0x8A), 0.9),
	"brown": ((0x70, 0x64, 0x5E), 0.9),
	"inner": ((0x46, 0x7D, 0x80), 0.8),
	"throat": ((0x1C, 0x23, 0x2E), 1.0),
	"step": ((0x6D, 0x73, 0x7E), 0.9),
	"moss": ((0x58, 0xA6, 0x38), 0.95),
	"grass": ((0x25, 0x6B, 0x4E), 0.9),
}
# The crystals glow: emission strength stays at or below 1 so the glb needs no emissive-strength extension.
RUIN_CRYSTAL = ((0x35, 0xE6, 0xF5), 0.3, 0.4)
GROTTO_CRYSTAL = ((0x35, 0xEF, 0xF0), 0.3, 0.4)


def _mats(k, prefix, table):
	return {key: k.mat("%s_%s" % (prefix, key), tuple(v / 255.0 for v in col), rough) for key, (col, rough) in table.items()}


def _crystal_mat(k, preset):
	col, rough, emit = preset
	return k.mat("emit_crystal", tuple(v / 255.0 for v in col), rough, emit=emit)


def _polar(theta, radius):
	"""Ground position at `theta` degrees from the front (-Y) toward the asset's left (+X)."""
	a = math.radians(theta)
	return (radius * math.sin(a), -radius * math.cos(a))


def _mesh(k, name, verts, faces, mat, bevel=0.0):
	"""A flat-shaded mesh object with outward normals."""
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata([tuple(v) for v in verts], [], faces)
	bm = bmesh.new()
	bm.from_mesh(mesh)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(mesh)
	bm.free()
	mesh.materials.append(mat)
	o = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(o)
	if bevel:
		md = o.modifiers.new("bevel", "BEVEL")
		md.width = bevel
		md.segments = 1
		md.limit_method = "ANGLE"
	k.objs.append(o)
	return o


def _prism(k, name, outline, z0, z1, mat, bevel=0.02):
	"""Extrudes a convex or star-shaped outline [(x, y)] from z0 to z1."""
	n = len(outline)
	verts = [(x, y, z0) for x, y in outline] + [(x, y, z1) for x, y in outline]
	faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
	faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
	return _mesh(k, name, verts, faces, mat, bevel)


def _sector(k, name, t0, t1, r0, r1, z0, z1, mat, rng, steps=1, bevel=0.02, jitter=0.008):
	"""A paving or curb block between two angles and two radii; `steps` > 1 curves its arcs."""
	def pt(t, r):
		x, y = _polar(t, r + rng.uniform(-jitter, jitter))
		return (x, y)
	outline = [pt(t0 + (t1 - t0) * i / steps, r0) for i in range(steps + 1)]
	outline += [pt(t1 - (t1 - t0) * i / steps, r1) for i in range(steps + 1)]
	return _prism(k, name, outline, z0, z1, mat, bevel)


def _hull(k, name, center, radii, mat, rng, points=26, floor=0.0, jitter=0.1, bevel=0.012):
	"""A faceted boulder: the convex hull of points spread over an ellipsoid, cut flat at `floor`."""
	bm = bmesh.new()
	golden = math.pi * (3.0 - math.sqrt(5.0))
	spin = rng.uniform(0, math.tau)
	for i in range(points):
		z = 1.0 - 2.0 * (i + 0.5) / points
		r = math.sqrt(1.0 - z * z)
		a = golden * i + spin
		s = 1.0 + rng.uniform(-jitter, jitter)
		# A slight boxing (power < 1) gives chunkier shoulders than a pure ellipsoid.
		x, y, zz = (math.copysign(abs(v) ** 0.8, v) * s for v in (r * math.cos(a), r * math.sin(a), z))
		bm.verts.new((center[0] + x * radii[0], center[1] + y * radii[1], max(floor, center[2] + zz * radii[2])))
	result = bmesh.ops.convex_hull(bm, input=bm.verts[:])
	bmesh.ops.delete(bm, geom=list(set(result["geom_interior"] + result["geom_unused"])), context="VERTS")
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(8), verts=bm.verts[:], edges=bm.edges[:])
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	mesh.materials.append(mat)
	o = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(o)
	if bevel:
		md = o.modifiers.new("bevel", "BEVEL")
		md.width = bevel
		md.segments = 1
		md.limit_method = "ANGLE"
	k.objs.append(o)
	return o


def _cap(k, rock, mat, rng, width, toward=(0.0, -0.1), up=0.3, lift=0.025, thickness=0.05):
	"""Moss draped over the top of `rock`: a ragged patch `width` wide, its centre `toward` off the rock's middle."""
	bm = bmesh.new()
	bm.from_mesh(rock.data)
	bm.normal_update()
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < up], context="FACES")
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=3, use_grid_fill=True)
	xs, ys = [v.co.x for v in rock.data.vertices], [v.co.y for v in rock.data.vertices]
	mid = Vector(((min(xs) + max(xs)) / 2.0 + toward[0], (min(ys) + max(ys)) / 2.0 + toward[1]))

	def outside(face):
		offset = face.calc_center_median().xy - mid
		ragged = 1.0 + 0.22 * math.sin(3.0 * math.atan2(offset.y, offset.x) + mid.x * 7.0) + rng.uniform(-0.08, 0.08)
		return offset.length > width / 2.0 * ragged

	bmesh.ops.delete(bm, geom=[f for f in bm.faces if outside(f)], context="FACES")
	if not bm.faces:
		bm.free()
		raise ValueError("no room for moss on " + rock.name)
	bm.normal_update()
	for v in bm.verts:
		drop = rng.uniform(-0.035, 0.0) if v.is_boundary else rng.uniform(0.0, 0.02)
		v.co += v.normal * lift
		v.co.z += drop
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	extruded = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
	for v in [g for g in extruded["geom"] if isinstance(g, bmesh.types.BMVert)]:
		v.co.z += thickness
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(rock.name + "_moss")
	bm.to_mesh(mesh)
	bm.free()
	mesh.materials.append(mat)
	o = bpy.data.objects.new(mesh.name, mesh)
	bpy.context.scene.collection.objects.link(o)
	k.objs.append(o)
	return o


def _tuft(k, name, center, z, height, reach, mat, rng, clamp):
	"""A clump of broad pointed leaves; `clamp` = (half_x, half_y) keeps the footprint."""
	verts, faces = [], []
	blades = 8
	for i in range(blades):
		a = math.tau * i / blades + rng.uniform(-0.25, 0.25)
		tall = i % 2 == 0
		h = height * (rng.uniform(0.85, 1.0) if tall else rng.uniform(0.5, 0.7))
		out = reach * (rng.uniform(0.5, 0.7) if tall else rng.uniform(0.85, 1.0))
		d = Vector((math.cos(a), math.sin(a), 0.0))
		side = Vector((-d.y, d.x, 0.0)) * 0.05
		base = Vector((center[0], center[1], z))
		mid = base + d * out * 0.45 + Vector((0, 0, h * 0.7))
		tip = base + d * out + Vector((0, 0, h))
		ridge = mid + Vector((0, 0, 0.03))
		n = len(verts)
		for v in (base + side * 0.6, base - side * 0.6, mid + side, mid - side, ridge, tip):
			v.x = max(-clamp[0], min(clamp[0], v.x))
			v.y = max(-clamp[1], min(clamp[1], v.y))
			verts.append(v)
		b0, b1, m0, m1, rg, tp = range(n, n + 6)
		faces += [(b0, m0, rg), (b0, rg, b1), (b1, rg, m1), (m0, tp, rg), (rg, tp, m1),
			(b0, b1, m1), (b0, m1, m0), (m0, m1, tp)]
	return _mesh(k, name, verts, faces, mat)


def _crystal(k, name, base, radius, height, mat, lean=(0.0, 0.0), twist=0.0):
	"""A pointed hexagonal prism; `lean` shifts the tip sideways in x and y."""
	verts, faces = [], []
	for frac, r in ((0.0, 0.82), (0.66, 1.0)):
		for i in range(6):
			a = math.tau * i / 6 + twist
			verts.append((base[0] + lean[0] * frac + radius * r * math.cos(a),
				base[1] + lean[1] * frac + radius * r * math.sin(a), base[2] + height * frac))
	verts.append((base[0] + lean[0], base[1] + lean[1], base[2] + height))
	faces.append(tuple(range(5, -1, -1)))
	for i in range(6):
		j = (i + 1) % 6
		faces.append((i, j, 6 + j, 6 + i))
		faces.append((6 + i, 6 + j, 12))
	return _mesh(k, name, verts, faces, mat, 0.008)


def _join(k, name, parts):
	"""Bakes each part's modifiers and joins them into one mesh with its origin on the ground at the centre."""
	bpy.context.view_layer.update()
	deps = bpy.context.evaluated_depsgraph_get()
	meshes = [bpy.data.meshes.new_from_object(o.evaluated_get(deps)) for o in parts]
	bm = bmesh.new()
	mats = []
	for o, mesh in zip(parts, meshes):
		remap = []
		for m in mesh.materials:
			if m not in mats:
				mats.append(m)
			remap.append(mats.index(m))
		mesh.transform(o.matrix_world)
		for p in mesh.polygons:
			p.material_index = remap[p.material_index]
			p.use_smooth = False
		bm.from_mesh(mesh)
	joined = bpy.data.meshes.new(name)
	bm.to_mesh(joined)
	bm.free()
	for m in mats:
		joined.materials.append(m)
	for o in parts:
		k.objs.remove(o)
		bpy.data.objects.remove(o)
	obj = bpy.data.objects.new(name, joined)
	bpy.context.scene.collection.objects.link(obj)
	k.objs.append(obj)
	return obj


# ---------------------------------------------------------------- ruin ring

CURB_R = (1.28, 1.88)
CURB_TOP = 0.16
STONE_R = 1.56
# name, angle, width, depth, top, carving
STONES = (
	("monolith_zenith", 180.0, 0.64, 0.40, 1.95, "keyhole"),
	("monolith_back_left", 135.0, 0.54, 0.36, 1.75, "zigzag"),
	("monolith_back_right", -135.0, 0.54, 0.36, 1.70, "band"),
	("monolith_left", 90.0, 0.48, 0.34, 1.40, "ell"),
	("monolith_portal_left", 45.0, 0.44, 0.32, 1.08, "band"),
	("monolith_portal_right", -45.0, 0.44, 0.32, 1.05, "band"),
	("monolith_stump", -90.0, 0.46, 0.34, 0.80, "snapped"),
)


# Degrees added to a stone's facing: the left flank shows its carving to the front, as in the mockup.
YAW = {"monolith_left": -48.0}


def _turn(theta, x, y, at):
	"""Local stone coordinates (front = -Y) to world, with the front facing the ring centre."""
	a = math.radians(theta + 180.0)
	return (at[0] + x * math.cos(a) - y * math.sin(a), at[1] + x * math.sin(a) + y * math.cos(a))


def _monolith(k, spec, mats, rng):
	name, theta, width, depth, top, carving = spec
	at = _polar(theta, STONE_R)
	portal = "portal" in name
	theta += YAW.get(name, 0.0)
	stone = mats["flank"] if carving in ("ell", "snapped") else mats["monolith"]
	base = 0.08
	span = top - base
	# (height fraction, width scale, front depth scale): the front face stays upright up to the shoulder.
	if carving == "snapped":
		rings = ((0.0, 1.05, 1.05), (0.12, 1.0, 1.0), (0.62, 0.96, 1.0), (0.86, 0.86, 0.9))
	else:
		rings = ((0.0, 1.05, 1.0), (0.10, 0.98, 1.0), (0.70, 0.90, 1.0), (0.73, 0.76, 0.86),
			(0.93, 0.70, 0.82), (1.0, 0.44, 0.60))
	verts = []
	corners = ((-0.34, -0.5), (0.34, -0.5), (0.5, -0.22), (0.5, 0.28), (0.26, 0.5), (-0.26, 0.5), (-0.5, 0.28), (-0.5, -0.22))
	for n, (frac, ws, ds) in enumerate(rings):
		for i, (cx, cy) in enumerate(corners):
			front = i in (0, 1, 2, 7)
			jx = 0.0 if i in (0, 1) else rng.uniform(-0.028, 0.028)
			jy = 0.0 if front or portal else rng.uniform(-0.035, 0.035)
			z = base + span * frac
			if n == len(rings) - 1 and carving == "snapped":
				z += (0.14, -0.04, -0.08, 0.02, 0.1, 0.12, 0.05, 0.13)[i] - 0.04
			elif n == len(rings) - 1:
				z -= 0.0 if i in (4, 5, 6) else 0.02
			x = cx * width * ws + jx
			y = cy * depth * ds + jy
			verts.append((*_turn(theta, x, y, at), min(z, top)))
	m = len(corners)
	faces = [tuple(range(m - 1, -1, -1)), tuple(range((len(rings) - 1) * m, len(rings) * m))]
	for n in range(len(rings) - 1):
		for i in range(m):
			j = (i + 1) % m
			faces.append((n * m + i, n * m + j, (n + 1) * m + j, (n + 1) * m + i))
	_mesh(k, name, verts, faces, stone, 0.022)
	_carve(k, name, theta, at, depth, base, span, width, carving, mats["groove"])
	if portal:  # also on the outer face, the one the game camera sees
		_carve(k, name, theta + 180.0, at, depth, base, span, width, carving, mats["groove"])


def _carve(k, name, theta, at, depth, base, span, width, carving, groove):
	"""Grooves sit proud of the upright inner face by 8 mm and read as carved lines."""
	face = -depth * 0.5

	def bar(x0, z0, x1, z1, thick=0.045):
		d = Vector((x1 - x0, 0.0, z1 - z0))
		side = Vector((-d.z, 0.0, d.x)).normalized() * thick * 0.5
		ext = d.normalized() * thick * 0.5
		pts = [Vector((x0, 0, z0)) - ext + side, Vector((x1, 0, z1)) + ext + side,
			Vector((x1, 0, z1)) + ext - side, Vector((x0, 0, z0)) - ext - side]
		verts = [(*_turn(theta, p.x, face - 0.008, at), p.z) for p in pts]
		verts += [(*_turn(theta, p.x, face + 0.02, at), p.z) for p in pts]
		faces = [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)]
		_mesh(k, name + "_groove", verts, faces, groove)

	z = base + span * 0.5
	half = width * 0.29
	if carving == "keyhole":
		low, high = base + span * 0.42, base + span * 0.69
		bar(0.0, low, 0.0, high, 0.05)
		disc = base + span * 0.56
		ring = [(0.085 * math.cos(math.tau * i / 10), disc + 0.085 * math.sin(math.tau * i / 10)) for i in range(10)]
		verts = [(*_turn(theta, x, face - 0.012, at), zz) for x, zz in ring]
		verts += [(*_turn(theta, x, face + 0.02, at), zz) for x, zz in ring]
		faces = [tuple(range(10)), tuple(range(19, 9, -1))] + [(i, i + 10, (i + 1) % 10 + 10, (i + 1) % 10) for i in range(10)]
		_mesh(k, name + "_disc", verts, faces, groove)
	elif carving == "band":
		bar(-half, z + 0.06, half, z + 0.06)
	elif carving == "zigzag":
		bar(-half, z + 0.14, -0.04, z + 0.14)
		bar(-0.04, z + 0.14, 0.05, z + 0.03)
		bar(0.05, z + 0.03, half, z + 0.03)
	elif carving == "ell":
		bar(-half, z + 0.14, 0.04, z + 0.14, 0.055)
		bar(0.04, z + 0.14, 0.04, z - 0.08, 0.055)
		bar(0.04, z - 0.08, half * 0.8, z - 0.08, 0.055)
		bar(half * 0.8, z - 0.08, half * 0.8, z - 0.2, 0.055)
	elif carving == "snapped":
		bar(-half * 0.6, z + 0.08, 0.06, z - 0.12)


def _ruin_ring(k):
	rng = random.Random(SEED)
	m = _mats(k, "ruin", RUIN)
	crystal = _crystal_mat(k, RUIN_CRYSTAL)
	r0, r1 = CURB_R
	gap = 0.8
	# Joint filler under the curb and apron: the dark lines between slabs.
	_prism(k, "curb_bed", [_polar(t * 11.25, 1.83) for t in range(32)], 0.0, 0.03, m["gap"], 0.0)
	# Curb: seven full blocks, each cut into two stones, and the front one stepped down in two flights.
	for i in range(1, 8):
		t = i * 45.0
		top = CURB_TOP - (0.01 if i % 2 else 0.0)
		_sector(k, "curb", t - 22.5 + gap, t + 22.5 - gap, r0, r1, 0.0, top, m["curb"], rng, steps=3, bevel=0.028)
	for i, (t0, t1) in enumerate(((-22.5 + gap, -1.0), (1.0, 22.5 - gap))):
		_sector(k, "step_low", t0, t1, 1.60 + 0.012, r1, 0.0, 0.065, m["curb"], rng, steps=2)
		_sector(k, "step_high", t0 + i, t1 - 1 + i, r0, 1.60, 0.0, 0.115, m["curb"], rng, steps=2)
	# Apron: two octagonal rings of radial slabs, the outer one turned half a slab.
	for i in range(8):
		_sector(k, "apron_outer", i * 45.0 + 1.4, i * 45.0 + 43.6, 0.99, 1.262, 0.0, 0.06 - 0.006 * (i % 2),
			m["apron"], rng, bevel=0.012)
		_sector(k, "apron_inner", i * 45.0 - 21.0, i * 45.0 + 21.0, 0.60, 0.965, 0.0, 0.06 - 0.006 * ((i + 1) % 2),
			m["apron"], rng, bevel=0.012)
	# Central dais with its dial.
	octagon = lambda r: [_polar(t * 45.0 + 22.5, r) for t in range(8)]
	_prism(k, "dais_low", octagon(0.69), 0.0, 0.17, m["plinth"], 0.025)
	_prism(k, "dais_top", octagon(0.60), 0.17, 0.28, m["plinth"], 0.025)
	for i in range(12):
		t = i * 30.0 + 15.0
		_sector(k, "dial_tick", t - 2.4, t + 2.4, 0.41, 0.53, 0.27, 0.286, m["groove"], rng, bevel=0.0, jitter=0.0)
	for i in range(32):
		_sector(k, "emit_dial", i * 11.25, (i + 1) * 11.25, 0.30, 0.365, 0.27, 0.292, crystal, rng, bevel=0.0, jitter=0.0)
	_prism(k, "socket", octagon(0.20), 0.28, 0.33, m["plinth"], 0.015)
	_crystal(k, "emit_prism", (0.0, 0.0, 0.31), 0.15, 0.55, crystal, twist=0.3)
	_crystal(k, "emit_shard", (-0.16, -0.05, 0.31), 0.07, 0.28, crystal, lean=(-0.08, -0.02))
	_crystal(k, "emit_shard", (0.15, -0.07, 0.31), 0.07, 0.22, crystal, lean=(0.07, -0.04), twist=0.5)
	for spec in STONES:
		_monolith(k, spec, m, rng)
	# The stump's fallen top, lying flat on the curb just in front of it.
	at = _polar(-67.0, 1.50)
	fallen = []
	for i, (x, w, d, h) in enumerate(((-0.39, 0.30, 0.34, 0.24), (-0.22, 0.44, 0.44, 0.30), (0.16, 0.42, 0.42, 0.29),
			(0.39, 0.34, 0.36, 0.23))):
		for cy, cz in ((-0.5, 0.06), (-0.34, 0.0), (0.34, 0.0), (0.5, 0.06), (0.5, 0.78), (0.3, 1.0), (-0.3, 1.0), (-0.5, 0.78)):
			jx = rng.uniform(-0.025, 0.025)
			fallen.append((*_turn(-67.0, x + jx, cy * w, at), CURB_TOP - 0.01 + cz * h))
	faces = [tuple(range(7, -1, -1)), tuple(range(24, 32))]
	for n in range(3):
		for i in range(8):
			j = (i + 1) % 8
			faces.append((n * 8 + i, n * 8 + j, (n + 1) * 8 + j, (n + 1) * 8 + i))
	_mesh(k, "fallen_block", fallen, faces, m["flank"], 0.022)
	cx, cy = _turn(-67.0, 0.03, -0.228, at)
	_prism(k, "fallen_groove", [(cx + 0.03 * math.cos(t), cy + 0.03 * math.sin(t)) for t in (0.6, 2.2, 3.7, 5.3)],
		CURB_TOP + 0.04, CURB_TOP + 0.24, m["groove"], 0.0)
	# Moss cushions: at the stone bases, along the inner curb joint and at the threshold.
	moss = ((165.0, 1.34, 0.56, 0.28), (192.0, 1.38, 0.30, 0.22), (127.0, 1.37, 0.34, 0.22), (-127.0, 1.37, 0.38, 0.24),
		(100.0, 1.40, 0.40, 0.20), (-100.0, 1.36, 0.46, 0.22), (38.0, 1.38, 0.34, 0.24), (-37.0, 1.40, 0.32, 0.24),
		(9.0, 1.24, 0.40, 0.16), (-81.0, 1.62, 0.34, 0.22))
	for i, (t, r, w, d) in enumerate(moss):
		w, d = min(0.56, w * 1.2), d * 1.15
		x, y = _polar(t, r)
		a = math.radians(t)
		height = 0.11 if r > 1.3 else 0.08
		pts = []
		for level, scale, z in ((0, 1.0, 0.0), (1, 0.82, height * 0.65), (2, 0.42, height)):
			for n in range(9):
				u = math.tau * n / 9 + level * 0.35
				px = math.cos(u) * w * 0.5 * scale * rng.uniform(0.82, 1.1)
				py = math.sin(u) * d * 0.5 * scale * rng.uniform(0.82, 1.1)
				floor = CURB_TOP - 0.02 if r > 1.29 else 0.04
				pts.append((x + px * math.cos(a) - py * math.sin(a), y + px * math.sin(a) + py * math.cos(a), floor + z))
		faces = [tuple(range(8, -1, -1)), tuple(range(18, 27))]
		for n in range(2):
			for j in range(9):
				jj = (j + 1) % 9
				faces.append((n * 9 + j, n * 9 + jj, (n + 1) * 9 + jj, (n + 1) * 9 + j))
		_mesh(k, "moss", pts, faces, m["moss"])
	for i, t in enumerate((-116.0, -92.0, -59.0, -27.0, 27.0, 59.0, 102.0)):
		_tuft(k, "tuft", _polar(t, 1.85), 0.02, 0.28 - 0.02 * (i % 3), 0.16 - 0.01 * (i % 2), m["grass"], rng, (1.91, 1.91))
	_join(k, "emit_crystal", [o for o in k.objs if o.name.startswith("emit_")])
	_join(k, "ruin_ring", [o for o in k.objs if not o.name.startswith("emit_")])


# ---------------------------------------------------------------- glowing grotto

HALF = (1.985, 1.84)  # half footprint in x and y

# name, centre, radii, colour
MOUND = (
	("peak", (-0.22, 0.28, 1.57), (0.48, 0.55, 0.53), "slate"),
	("crown", (0.24, 0.62, 1.22), (0.52, 0.55, 0.46), "brown"),
	("shoulder", (0.72, 0.30, 1.24), (0.60, 0.60, 0.42), "slate"),
	("upper_left", (-0.82, 0.28, 1.04), (0.50, 0.56, 0.46), "slate"),
	("brow_left", (-0.46, -0.14, 1.46), (0.40, 0.42, 0.27), "brown"),
	("brow_right", (0.44, -0.10, 1.42), (0.42, 0.42, 0.27), "slate"),
	("back_mid", (-0.02, 1.14, 0.78), (0.76, 0.66, 0.78), "slate"),
	("back_left", (-0.88, 1.04, 0.60), (0.70, 0.66, 0.66), "brown"),
	("back_right", (0.90, 1.02, 0.60), (0.70, 0.66, 0.64), "slate"),
	("rear_low_left", (-0.42, 1.44, 0.28), (0.52, 0.40, 0.42), "brown"),
	("rear_low_right", (0.56, 1.42, 0.30), (0.60, 0.42, 0.46), "brown"),
	("side_left", (-1.32, 0.34, 0.42), (0.54, 0.68, 0.62), "brown"),
	("side_right", (1.33, 0.32, 0.42), (0.55, 0.68, 0.60), "brown"),
	("side_back_left", (-1.30, 0.90, 0.30), (0.52, 0.56, 0.44), "slate"),
	("side_back_right", (1.30, 0.92, 0.28), (0.52, 0.56, 0.40), "slate"),
	("wall_left", (-1.02, -0.22, 0.74), (0.36, 0.55, 0.62), "slate"),
	("wall_right", (1.02, -0.22, 0.70), (0.36, 0.55, 0.58), "slate"),
	("jaw_left", (-1.00, 0.42, 0.55), (0.40, 0.55, 0.60), "slate"),
	("jaw_right", (1.00, 0.42, 0.55), (0.40, 0.55, 0.60), "slate"),
)
# rock, patch width in metres, patch centre off the rock's middle; three more sit on the arch
MOSS = (
	("shoulder", 0.86, (0.06, -0.12)),
	("upper_left", 0.62, (-0.08, -0.14)),
	("side_right", 0.48, (0.14, -0.20)),
	("side_left", 0.40, (-0.14, -0.24)),
	("back_mid", 0.82, (0.0, 0.14)),
	("back_left", 0.66, (-0.08, 0.10)),
	("back_right", 0.62, (0.10, 0.08)),
	("crown", 0.44, (0.06, 0.10)),
)
# centre, radii, colour
SKIRT = (
	((-1.66, -0.52, 0.12), (0.32, 0.30, 0.30), "brown"),
	((1.66, -0.50, 0.12), (0.32, 0.32, 0.30), "slate"),
	((-1.68, 0.40, 0.08), (0.30, 0.34, 0.24), "slate"),
	((1.70, 0.62, 0.08), (0.28, 0.32, 0.22), "brown"),
	((-1.20, 1.45, 0.08), (0.32, 0.28, 0.24), "slate"),
	((1.25, 1.42, 0.08), (0.34, 0.28, 0.26), "slate"),
	((0.05, 1.68, 0.06), (0.24, 0.16, 0.18), "slate"),
	((-1.02, -1.44, 0.07), (0.21, 0.19, 0.20), "brown"),
	((1.04, -1.46, 0.07), (0.22, 0.20, 0.21), "brown"),
	((-1.52, -1.14, 0.05), (0.17, 0.17, 0.14), "slate"),
	((1.55, -1.10, 0.06), (0.20, 0.20, 0.17), "slate"),
	((-0.80, -1.72, 0.04), (0.12, 0.11, 0.10), "slate"),
)


def _throat(k, m, rng):
	"""The dark cavity behind the arch (which leans back so the game camera sees into the mouth): an inward-facing jagged tunnel closed at the back."""
	sections = ((-0.52, 0.76, 1.42), (-0.30, 0.80, 1.40), (-0.05, 0.74, 1.30), (0.24, 0.52, 1.05))
	n = 9
	verts = []
	for i, (y, half, top) in enumerate(sections):
		for j in range(n):
			a = math.pi * j / (n - 1)
			x = half * math.cos(a) * (1.0 + rng.uniform(-0.06, 0.06))
			z = top * math.sin(a) ** 0.6 if 0 < j < n - 1 else 0.0
			verts.append((x, y + rng.uniform(-0.05, 0.05), max(0.0, z + (rng.uniform(-0.05, 0.05) if z else 0.0))))
	faces = []
	for i in range(len(sections) - 1):
		for j in range(n - 1):
			a, b, c, d = i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j
			faces += [(a, b, c), (a, c, d)]
	faces.append(tuple((len(sections) - 1) * n + j for j in range(n)))
	mesh = bpy.data.meshes.new("throat")
	mesh.from_pydata(verts, [], faces)
	bm = bmesh.new()
	bm.from_mesh(mesh)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	# The tunnel is seen from inside, so its faces point into the cavity.
	bmesh.ops.reverse_faces(bm, faces=bm.faces)
	bm.to_mesh(mesh)
	bm.free()
	mesh.materials.append(m["throat"])
	o = bpy.data.objects.new("throat", mesh)
	bpy.context.scene.collection.objects.link(o)
	k.objs.append(o)


def _arch(k, m, rng):
	centre_z = 0.44
	blocks = []
	for i in range(9):
		a = math.radians(8.0 + 164.0 * i / 8)
		x, z = 0.95 * math.cos(a), centre_z + 1.23 * math.sin(a)
		crown = math.sin(a)
		size = 0.32 if i % 2 else 0.29
		rock = _hull(k, "arch", (x, -0.98 + 0.48 * crown, z), (size, 0.30, size), m["slate"], rng, points=22,
			jitter=0.1, bevel=0.015)
		# Faces that look into the mouth take the crystals' cool light.
		rock.data.materials.append(m["inner"])
		for p in rock.data.polygons:
			inward = Vector((-p.center.x, 0.0, centre_z + 0.2 - p.center.z)).normalized()
			if p.normal.dot(inward) > 0.45:
				p.material_index = 1
		blocks.append(rock)
	return blocks


def _glowing_grotto(k):
	rng = random.Random(SEED + 1)
	m = _mats(k, "grotto", GROTTO)
	crystal = _crystal_mat(k, GROTTO_CRYSTAL)
	rocks = {name: _hull(k, name, centre, radii, m[colour], rng) for name, centre, radii, colour in MOUND}
	blocks = _arch(k, m, rng)
	_throat(k, m, rng)
	# Cheek pedestals carry the two small clusters.
	for sx in (-1, 1):
		_hull(k, "pedestal", (sx * 1.18, -0.98, 0.34), (0.47, 0.54, 0.46), m["slate"], rng, points=24, jitter=0.07)
	for centre, radii, colour in SKIRT:
		_hull(k, "skirt", centre, radii, m[colour], rng, points=16, jitter=0.14, bevel=0.01)
	# Three stepped courses of flagstones out of the mouth, and the cave floor behind them.
	_prism(k, "step_bed", [(-0.66, -1.74), (0.66, -1.74), (0.70, -0.90), (-0.70, -0.90)], 0.0, 0.025, m["slate"], 0.0)
	courses = ((-1.22, -0.90, 0.16, 1.42), (-1.53, -1.20, 0.11, 1.62), (-1.83, -1.51, 0.06, 1.55))
	for row, (y0, y1, top, width) in enumerate(courses):
		cuts = [-width / 2.0]
		count = 3 + row % 2
		cuts += [-width / 2.0 + width * i / count + rng.uniform(-0.12, 0.12) for i in range(1, count)]
		cuts.append(width / 2.0)
		for x0, x1 in zip(cuts, cuts[1:]):
			# The outer corners fall back, so the apron reads as a rounded fan.
			bow0, bow1 = 0.16 * (x0 / (width / 2.0)) ** 2, 0.16 * (x1 / (width / 2.0)) ** 2
			xm = (x0 + x1) / 2.0 + rng.uniform(-0.08, 0.08)
			front = y0 + rng.uniform(0.0, 0.05)
			outline = [(x0 + 0.018, front + bow0 + rng.uniform(0.0, 0.05)), (xm, y0 + (bow0 + bow1) / 2.0),
				(x1 - 0.018, front + bow1 + rng.uniform(0.0, 0.05)), (x1 - rng.uniform(0.01, 0.07), y1),
				(x0 + rng.uniform(0.01, 0.07), y1)]
			_prism(k, "flagstone", outline, 0.0, top - rng.uniform(0.0, 0.02), m["step"], 0.022)
	_prism(k, "cave_floor", [(-0.72, -0.92), (0.72, -0.92), (0.68, 0.0), (0.45, 0.2), (-0.45, 0.2), (-0.68, 0.0)],
		0.0, 0.12, m["inner"], 0.012)
	# Interior cluster: one spire, two flankers and four shards on a low rock plinth.
	_hull(k, "plinth", (0.0, -0.70, 0.12), (0.48, 0.30, 0.14), m["slate"], rng, points=20, jitter=0.08)
	_crystal(k, "emit_spire", (0.02, -0.66, 0.18), 0.16, 0.94, crystal, twist=0.25)
	_crystal(k, "emit_flank", (-0.24, -0.72, 0.18), 0.11, 0.66, crystal, lean=(-0.13, 0.0))
	_crystal(k, "emit_flank", (0.27, -0.70, 0.18), 0.11, 0.60, crystal, lean=(0.14, 0.0), twist=0.4)
	for x, y, h, lean in ((-0.40, -0.80, 0.30, -0.08), (-0.12, -0.90, 0.36, -0.03), (0.16, -0.90, 0.28, 0.04),
			(0.42, -0.79, 0.34, 0.09)):
		_crystal(k, "emit_low", (x, y, 0.17), 0.072, h, crystal, lean=(lean, -0.04), twist=x * 3)
	# Cheek clusters: three spires on the asset's right (-X), four on its left (+X).
	for x, y, r, h, lx in ((-1.17, -1.14, 0.13, 0.56, 0.0), (-1.37, -1.16, 0.095, 0.34, -0.09), (-0.98, -1.20, 0.095, 0.38, 0.08),
			(1.19, -1.14, 0.125, 0.50, 0.01), (1.39, -1.15, 0.09, 0.32, 0.09), (1.00, -1.18, 0.09, 0.36, -0.08),
			(1.14, -1.33, 0.07, 0.24, -0.03)):
		_crystal(k, "emit_cheek", (x, y, 0.74), r, h, crystal, lean=(lx, -0.02), twist=x)
	for name, width, toward in MOSS:
		_cap(k, rocks[name], m["moss"], rng, width * 0.9, toward)
	for i, width in ((2, 0.34), (5, 0.30), (7, 0.28)):  # the front brow of the arch
		_cap(k, blocks[i], m["moss"], rng, width, (0.0, -0.12), up=0.2, lift=0.02, thickness=0.045)
	tufts = ((-0.82, -1.46), (0.84, -1.48), (-1.38, -1.52), (1.38, -1.50), (-1.80, -0.14), (1.80, -0.10),
		(-1.76, 0.90), (1.74, 1.10), (-0.76, 1.68), (0.84, 1.68))
	for i, (x, y) in enumerate(tufts):
		_tuft(k, "tuft", (x, y), 0.02, 0.38 - 0.03 * (i % 3), 0.23 - 0.01 * (i % 2), m["grass"], rng, HALF)
	_join(k, "emit_crystal", [o for o in k.objs if o.name.startswith("emit_")])
	_join(k, "grotto", [o for o in k.objs if not o.name.startswith("emit_")])
	k.empty("lamp_grotto", (0.0, -0.62, 0.85))


BUILDERS = {"poi_ruin_ring": _ruin_ring, "poi_grotto": _glowing_grotto}


def build(name):
	k = Kit()
	BUILDERS[name](k)
	return k.objs


def export(name, path, export_fn):
	export_fn(build(name), path)
