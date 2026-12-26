"""#1277 hovering companion, the Courier Pod of docs/art-direction/mockups/1277.png. Ground pivot, front -Y."""
from math import copysign, cos, pi, radians, sin, tau

import bmesh
import bpy
from mathutils import Matrix, Vector

from building_models import BRUSHED, CHARCOAL, CYAN, IVORY, ORANGE, Kit, _batch

REST_HEIGHT = 0.53  # of the body's middle: the hover base stays 0.17 m clear of the ground
FACE_PITCH = -radians(20)  # tip the head toward the elevated camera
HEAD_AT = Vector((0, -0.045, 0.345))
SIDES = 12  # facets around the body and the head
CORNER = 3.0  # superellipse power: 2 is round, higher is boxier
JOG = 0.04  # rise of the body seam in the middle of the front
SCREEN = ((0.012, 0.018, 0.028), 0.30, 0.0)  # darker than CHARCOAL, so the eyes read from the game camera
FPS = 24
SHIVER_CYCLES = 6


def _outline(half_x, half_y):
	"""Faceted outline with a flat front, plus four points on that front for the step in the seam."""
	points = []
	for i in range(SIDES):
		angle = -pi / 2 - pi / SIDES + tau * i / SIDES
		points.append(tuple(half * copysign(abs(v) ** (2 / CORNER), v) for half, v in ((half_x, cos(angle)), (half_y, sin(angle)))))
	left, right = points[0][0], points[1][0]
	front = [(left + (right - left) * t, points[0][1]) for t in (0.14, 0.27, 0.73, 0.86)]
	return points[:1] + front + points[1:]


def _loft(k, name, rings, material, bevel=0.0, open_ends=()):
	"""Shell through rings of equal point count, from the first (its underside) to the last."""
	count = len(rings[0])
	caps = {0: tuple(reversed(range(count))), len(rings) - 1: tuple(range(count * (len(rings) - 1), count * len(rings)))}
	faces = [cap for r, cap in caps.items() if r not in open_ends]
	for r in range(len(rings) - 1):
		for i in range(count):
			j = (i + 1) % count
			faces.append((r * count + i, r * count + j, (r + 1) * count + j, (r + 1) * count + i))
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata([point for ring in rings for point in ring], [], faces)
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	mesh.materials.append(material)
	if bevel:
		modifier = obj.modifiers.new("bevel", "BEVEL")
		modifier.width, modifier.segments = bevel, 1
		modifier.limit_method, modifier.angle_limit = "ANGLE", radians(24)
	k.objs.append(obj)
	return obj


def _shell(k, name, sizes, material, bevel=0.0, jog=()):
	"""Upright loft. `sizes` holds (half width, half depth, z); the rings listed in `jog` are open and step up in front."""
	rings = []
	for r, (half_x, half_y, z) in enumerate(sizes):
		rings.append([(x, y, z + (JOG if r in jog and i in (2, 3) else 0)) for i, (x, y) in enumerate(_outline(half_x, half_y))])
	return _loft(k, name, rings, material, bevel, jog)


def _tube(k, name, points, radius, material, corner=0.05):
	"""Bent pipe: every inner point becomes a rounded corner."""
	path = [Vector(points[0])]
	for before, at, after in zip(points, points[1:], points[2:]):
		at = Vector(at)
		start = at + (Vector(before) - at).normalized() * corner
		end = at + (Vector(after) - at).normalized() * corner
		path += [start.lerp(at, t).lerp(at.lerp(end, t), t) for t in (0, 0.33, 0.67, 1)]
	return _pipe(k, name, path + [Vector(points[-1])], radius, material)


def _pipe(k, name, path, radius, material):
	curve = bpy.data.curves.new(name, "CURVE")
	curve.dimensions, curve.bevel_depth, curve.bevel_resolution, curve.use_fill_caps = "3D", radius, 1, True
	spline = curve.splines.new("POLY")
	spline.points.add(len(path) - 1)
	for point, at in zip(spline.points, path):
		point.co = (*at, 1)
	obj = bpy.data.objects.new(name, curve)
	bpy.context.scene.collection.objects.link(obj)
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj
	bpy.ops.object.convert(target="MESH")
	obj.data.materials.append(material)
	bpy.ops.object.shade_smooth()
	k.objs.append(obj)
	return obj


def _body(k, paint, trim, steel, safety):
	core = _shell(k, "core", [(0.20, 0.17, -0.20), (0.280, 0.228, -0.10), (0.297, 0.247, 0.02), (0.20, 0.17, 0.215)], trim)
	_shell(k, "chest", [(0.310, 0.260, -0.045), (0.310, 0.260, 0.105), (0.272, 0.226, 0.17), (0.19, 0.16, 0.185)],
		paint, 0.012, jog=(0,))
	_shell(k, "belly", [(0.205, 0.17, -0.205), (0.268, 0.224, -0.165), (0.308, 0.258, -0.078)], paint, 0.012, jog=(2,))
	_shell(k, "hover_base", [(0.17, 0.15, -0.36), (0.225, 0.198, -0.345), (0.235, 0.207, -0.315), (0.185, 0.163, -0.20)], trim, 0.008)
	_shell(k, "hover_ring", [(0.20, 0.176, -0.334), (0.241, 0.212, -0.328), (0.241, 0.212, -0.304), (0.20, 0.176, -0.296)],
		k.finish("jet", CYAN))
	k.cyl("hover_light", 0.12, 0.03, (0, 0, -0.36), k.finish("jet", CYAN), seg=16, bevel=0)
	for side in (-1, 1):
		k.cyl("shoulder", 0.085, 0.07, (side * 0.315, 0, 0.055), trim, rot=(0, pi / 2, 0), seg=12, bevel=0.01)
		k.cyl("shoulder_cap", 0.052, 0.03, (side * 0.355, 0, 0.055), paint, rot=(0, pi / 2, 0), seg=12, bevel=0.006)
		_arm(k, side, paint, trim, steel, safety)
	return core


def _arm(k, side, paint, trim, steel, safety):
	k.box("arm_socket", (0.10, 0.14, 0.12), (side * 0.275, -0.05, -0.115), paint, rot=(0, side * 0.5, 0), bevel=0.02)
	k.beam("upper_arm", (side * 0.29, -0.06, -0.12), (side * 0.352, -0.10, -0.18), 0.034, trim, seg=8)
	k.cyl("elbow", 0.042, 0.10, (side * 0.356, -0.10, -0.185), steel, rot=(pi / 2, 0, 0), seg=10, bevel=0.006)
	k.box("forearm", (0.115, 0.13, 0.13), (side * 0.333, -0.135, -0.255), paint, rot=(0.35, side * 0.2, 0), bevel=0.022)
	k.cyl("wrist", 0.036, 0.05, (side * 0.32, -0.165, -0.32), steel, rot=(0.35, 0, 0), seg=10, bevel=0)
	for name, x, material in (("claw_out", 0.342, safety), ("claw_in", 0.290, trim)):
		k.box(name, (0.042, 0.055, 0.075), (side * x, -0.19, -0.36), material, rot=(0.45, side * (0.25 if x > 0.3 else -0.25), 0), bevel=0.01)


def _head(k, paint, trim, safety):
	"""Built around its own middle, front -Y, then tipped back by FACE_PITCH."""
	first = len(k.objs)

	def ring(half_x, half_z, y, z=0.0):
		return [(x, y, z + up) for x, up in _outline(half_x, half_z)]

	_loft(k, "skull", [ring(0.235, 0.130, -0.215), ring(0.268, 0.158, -0.155), ring(0.272, 0.165, 0.03, 0.005), ring(0.215, 0.12, 0.17, -0.005)],
		paint, 0.014)
	# The screen stands in a raised frame, so the face reads as recessed without cutting the skull.
	_loft(k, "screen", [ring(0.198, 0.093, -0.226, -0.022), ring(0.208, 0.102, -0.20, -0.022)], k.finish("buddy_screen", SCREEN))
	inner, outer = ring(0.204, 0.099, 0, -0.022), ring(0.240, 0.134, 0, -0.018)
	count = len(inner)
	upper = [i for i in range(count) if min(outer[i][2], outer[(i + 1) % count][2]) > 0.012]
	_frame(k, "bezel", inner, outer, range(count), 1.0, -0.238, paint)
	_frame(k, "brow", inner, outer, upper, 1.045, -0.262, safety)
	for side in (-1, 1):
		k.cyl("ear", 0.088, 0.05, (side * 0.283, 0.015, 0), trim, rot=(0, pi / 2, 0), seg=12, bevel=0.01)
		fin = k.cyl("fin", 0.034, 0.15, (side * 0.045, -0.055, 0.215), paint, r2=0.012, seg=6, bevel=0)
		fin.scale.x = 0.62
	for obj in k.objs[first:]:
		obj.matrix_world = _head_frame() @ obj.matrix_basis


def _head_frame():
	return Matrix.Translation(HEAD_AT) @ Matrix.Rotation(FACE_PITCH, 4, "X")


def _frame(k, name, inner, outer, segments, grow, front, material):
	"""Raised border between two outlines, along the listed segments only."""
	back = -0.18
	points, faces, index = [], [], {}

	def corner(i, ring, y):
		if (i, ring, y) not in index:
			x, _, z = (inner, outer)[ring][i]
			size = grow if ring else 1.0
			index[(i, ring, y)] = len(points)
			points.append((x * size, y, z * size))
		return index[(i, ring, y)]

	ends = [*segments] + [(i + 1) % len(inner) for i in segments]
	for i in segments:
		j = (i + 1) % len(inner)
		a = [corner(i, 0, back), corner(i, 0, front), corner(i, 1, front), corner(i, 1, back)]
		b = [corner(j, 0, back), corner(j, 0, front), corner(j, 1, front), corner(j, 1, back)]
		faces += [(a[n], b[n], b[(n + 1) % 4], a[(n + 1) % 4]) for n in range(4)]
		for tip, loop in ((i, a), (j, b)):
			if ends.count(tip) == 1:
				faces.append(tuple(loop))
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata(points, [], faces)
	bm = bmesh.new()
	bm.from_mesh(mesh)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	mesh.materials.append(material)
	k.objs.append(obj)


def _pack(k, paint, trim, steel, safety):
	k.box("pack", (0.46, 0.22, 0.52), (0, 0.285, 0.235), paint, bevel=0.035)
	k.box("pack_lid", (0.48, 0.24, 0.11), (0, 0.285, 0.50), paint, bevel=0.03)
	k.box("pack_seam", (0.465, 0.225, 0.03), (0, 0.285, 0.435), trim, bevel=0)
	k.box("pack_plate", (0.17, 0.03, 0.22), (0, 0.395, 0.235), trim, bevel=0.01)
	for side in (-1, 1):
		k.box("strap", (0.055, 0.262, 0.60), (side * 0.155, 0.285, 0.262), safety, bevel=0.01)
		k.box("pouch", (0.10, 0.17, 0.24), (side * 0.29, 0.29, 0.235), paint, bevel=0.025)
		k.box("pouch_flap", (0.112, 0.182, 0.07), (side * 0.292, 0.29, 0.335), paint, bevel=0.015)
		k.box("pouch_tab", (0.02, 0.05, 0.075), (side * 0.352, 0.29, 0.285), safety, bevel=0.004)
		_tube(k, "side_rail", [(side * 0.265, 0.13, 0.08), (side * 0.265, 0.13, 0.545), (side * 0.265, 0.40, 0.545), (side * 0.265, 0.40, 0.02)],
			0.02, steel)
	_tube(k, "front_rail", [(-0.265, 0.13, 0.30), (-0.265, 0.13, 0.49), (0.265, 0.13, 0.49), (0.265, 0.13, 0.30)], 0.02, steel)
	_tube(k, "handle", [(-0.10, 0.285, 0.54), (-0.10, 0.285, 0.625), (0.10, 0.285, 0.625), (0.10, 0.285, 0.54)], 0.02, steel, 0.04)


def _chassis(k):
	paint = k.finish("buddy_ivory", IVORY)
	trim = k.finish("buddy_slate", CHARCOAL)
	safety = k.finish("buddy_orange", ORANGE)
	steel = k.finish("buddy_steel", BRUSHED)
	core = _body(k, paint, trim, steel, safety)
	_head(k, paint, trim, safety)
	_pack(k, paint, trim, steel, safety)
	_batch(k, core, *[obj for obj in k.objs if obj != core])
	core.name = "chassis"
	return core


def _visor(k, bob):
	# Two half hoops share a pivot so a half turn changes smiles into worried eyes.
	light = k.finish("emit_visor", CYAN)
	parts = []
	steps = 12
	for x in (-0.098, 0.098):
		arc = [(x + 0.05 * cos(pi * i / steps), 0, 0.05 * sin(pi * i / steps) - 0.022) for i in range(steps + 1)]
		parts.append(_pipe(k, "arc", arc, 0.016, light))
		for tip in (arc[0], arc[-1]):
			parts.append(k.sphere("tip", 0.016, tip, light, seg=8))
	eyes = parts.pop()
	_batch(k, eyes, *parts)
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
	eyes.name = "emit_visor"
	mount = k.empty("display_mount", _head_frame() @ Vector((0, -0.228, -0.022)), bob)
	mount.rotation_euler.x = FACE_PITCH
	eyes.parent = mount
	return eyes


def _pose(bob, eyes, clip, duration):
	cold = clip == "shiver"
	for obj in (bob, eyes):
		obj.animation_data_create().action = bpy.data.actions.new(clip + "_" + obj.name)
	for frame in range(duration + 1):
		phase = tau * frame / duration
		bob.location.z = REST_HEIGHT + (0.025 if cold else 0.08) * (1 - cos(phase))
		bob.rotation_euler.x = 0.16 if cold else 0
		bob.rotation_euler.y = 0.09 * sin(phase * (SHIVER_CYCLES if cold else 1))
		eyes.rotation_euler.x = (pi if cold else 0) + 0.08 * sin(phase)
		bob.keyframe_insert("location", frame=frame)
		for obj in (bob, eyes):
			obj.keyframe_insert("rotation_euler", frame=frame)
	# glTF combines identically named NLA tracks into one playable clip.
	for obj in (bob, eyes):
		data = obj.animation_data
		track = data.nla_tracks.new()
		track.name = clip
		track.strips.new(clip, 0, data.action)
		data.action = None
		track.mute = True


def export(path):
	k = Kit()
	body = _chassis(k)
	bob = k.empty("anim_bob", (0, 0, REST_HEIGHT), k.empty("buddy_bot", (0, 0, 0)))
	body.parent = bob
	eyes = _visor(k, bob)
	scene = bpy.context.scene
	scene.render.fps = FPS
	scene.frame_start, scene.frame_end = 0, 2 * FPS
	_pose(bob, eyes, "happy", 2 * FPS)
	_pose(bob, eyes, "shiver", FPS)
	eyes.rotation_euler.x = 0
	bob.rotation_euler = (0, 0, 0)
	scene.frame_set(0)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
		export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
		export_frame_range=False, export_optimize_animation_size=False)
