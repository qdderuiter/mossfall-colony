"""Fishing items in mockup 264 order. Metres, Z up, broadside facing -Y.
Fish and float fit one 1.47 m cell. The rod leans across one cell, ~1.9 m tall.
"""
import math

import bpy
from mathutils import Matrix, Vector

from building_models import BRUSHED, CHARCOAL, IVORY, ORANGE, Kit

# Species colours are sRGB, matching the six swatches rather than the machine palette.
# Body length, half-height, back and fin.
FISH = {
	"fish_coral_flounder": (0.77, 0.26, (0.99, 0.49, 0.17), (0.87, 0.34, 0.08)),
	"fish_silver_dart": (1.12, 0.16, (0.36, 0.61, 0.74), (0.23, 0.43, 0.58)),
	"fish_amber_perch": (0.67, 0.31, (1.0, 0.81, 0.08), (1.0, 0.68, 0.04)),
	"fish_reed_minnow": (1.1, 0.20, (0.56, 0.63, 0.35), (0.36, 0.41, 0.23)),
	"fish_moon_ray": (0.68, 0.16, (0.65, 0.54, 0.87), (0.83, 0.57, 0.94)),
	"fish_lantern_eel": (1.08, 0.19, (0.51, 0.53, 0.56), (0.36, 0.37, 0.41)),
}
ITEMS = ["fishing_rod", "fishing_float", *FISH]
SIDE = (math.pi / 2, 0, 0)
LINE_RADIUS = 0.009  # The thread stays finer than the structural guides.
GRIP_END = 0.25


def _fin(k, points, mat, y=0):
	# A raised centre ridge catches light along each side of the fin.
	verts = [(x, y, z) for x, z in points]
	center = sum(map(Vector, verts), Vector()) / len(verts)
	verts.extend([center + Vector((0, offset, 0)) for offset in (-0.045, 0.045)])
	faces = []
	for i in range(len(points)):
		previous = (i - 1) % len(points)
		faces.extend([(previous, i, len(points)), (i, previous, len(points) + 1)])
	mesh = bpy.data.meshes.new("fin")
	mesh.from_pydata(verts, [], faces)
	obj = bpy.data.objects.new("fin", mesh)
	bpy.context.collection.objects.link(obj)
	mesh.materials.append(mat)
	k.objs.append(obj)


def _fish(k, name, cream, dark):
	length, h, color, accent = FISH[name]
	back = k.mat("scales", color)
	fin = k.mat("fins", accent)
	width = min(h, 0.18)
	body = k.sphere("body", 1, (0, 0, 0), back, (length / 2, width, h), seg=16)
	mesh = body.data
	mesh.materials.append(cream)
	mesh.materials.append(dark)
	# Shift the widest section toward the head and narrow the tail stock.
	for v in mesh.vertices:
		v.co.x -= 0.075 * length * (1 - (2 * v.co.x / length) ** 2)
	mesh.update()
	for face in mesh.polygons:
		face.use_smooth = False
		x, _, z = face.center
		if z < -0.36 * h:
			face.material_index = 1
		elif name == "fish_amber_perch" and (abs(x) < 0.07 or 0.14 < x < 0.24):
			face.material_index = 2
	tail = length * 0.4
	if name == "fish_moon_ray":
		# Overlapping rays form a pleated violet fan.
		for i in range(-3, 4):
			a = i * 0.31
			rim = [(tail + 0.51 * math.cos(t), 0.45 * math.sin(t)) for t in (a - 0.18, a, a + 0.18)]
			_fin(k, [(tail - 0.16, 0), *rim], fin if i % 2 else back, i * 0.004)
	else:
		reach = tail + 0.28
		_fin(k, [(tail - 0.12, 0), (reach, -0.21), (reach - 0.05, 0), (reach, 0.21)], fin)
	crest = 0.28 if name == "fish_amber_perch" else 0.16
	_fin(k, [(-0.15, h * 0.62), (0.18, h * 0.64), (0.12, h + crest * 0.6), (0.18, h + crest), (0, h + crest * 0.75)], fin)
	for side in (-1, 1):
		eye = -length * 0.33
		for radius, depth, mat in [(0.064, 0.73, cream), (0.048, 0.85, dark)]:
			k.sphere("eye", radius, (eye, side * width * depth, 0.035), mat, (1, 0.55, 1), seg=12)
		_fin(k, [(-0.15, -0.04), (0, -h - 0.12), (0.05, -h - 0.1), (-0.04, -0.045)],
			k.finish("orange", ORANGE) if name == "fish_reed_minnow" else fin, side * width * 0.78)
		if name == "fish_reed_minnow":
			for i in range(7):
				x = i * 0.078 - 0.18
				z = 0.025 + 0.048 * (i % 2)
				# Project the spots onto the tapered flank.
				depth = width * math.sqrt(1 - ((x + 0.07) / (length / 2)) ** 2 - (z / h) ** 2)
				k.sphere("spot", 0.025, (x, side * depth, z), dark, seg=8)
		if name == "fish_lantern_eel":
			for i in range(2):
				root = (-0.45 + 0.1 * i, side * 0.07, -0.04)
				bend = (root[0] - 0.1, side * 0.18, -0.15)
				k.beam("barbel", root, bend, 0.02, cream)
				k.beam("tip", bend, (bend[0] + 0.035, side * 0.23, -0.32), 0.016, cream)


def _ring(k, point, mat):
	bpy.ops.mesh.primitive_torus_add(major_radius=0.043, minor_radius=0.015,
		major_segments=12, minor_segments=6, location=point, rotation=SIDE)
	k._finish(mat, "guide", 0, None)


def _rod(k, cream, dark):
	orange = k.finish("orange", ORANGE)
	steel = k.finish("steel", BRUSHED)
	axis = Vector((1.13, 0, 1.77))
	k.beam("grip", axis * 0, axis * 0.26, 0.094, orange)
	k.beam("blank", axis * GRIP_END, axis, 0.036, dark)
	for t in (0, 0.21, 0.41, 0.65, 0.84, 0.97):
		k.beam("band", axis * t, axis * (t + 0.032), 0.1 if t < GRIP_END else 0.053, dark if t < GRIP_END else orange)
	reel = Vector((0.52, 0, 0.29))
	k.beam("seat", axis * 0.24, reel, 0.04, steel)
	k.cyl("spool", 0.12, 0.26, reel, cream, SIDE, seg=16)
	for side in (-1, 1):
		k.cyl("rim", 0.153, 0.045, reel + Vector((0, side * 0.13, 0)), dark, SIDE, seg=16)
	k.cyl("hub", 0.095, 0.056, reel + Vector((0, -0.145, 0)), orange, SIDE, seg=16)
	k.beam("crank", (0.52, -0.18, 0.29), (0.64, -0.18, 0.36), 0.021, steel)
	k.beam("knob", (0.64, -0.16, 0.36), (0.64, -0.26, 0.36), 0.036, dark)
	prev = reel
	for t in (0.43, 0.67, 0.86, 1):
		point = axis * t + Vector((0.064, 0, -0.039))
		_ring(k, point, dark)
		k.beam("line", prev, point, LINE_RADIUS, cream)
		prev = point
	end = prev - Vector((0, 0, 1.21))
	k.beam("drop", prev, end, LINE_RADIUS, cream)
	_ring(k, end, steel)


def _float(k, cream, dark):
	k.beam("stem", (0, 0, -0.28), (0, 0, 0.42), 0.026, dark)
	for z in (-0.31, 0.45):
		_ring(k, (0, 0, z), dark)
	body = k.sphere("bobber", 0.21, (0, 0, 0), cream, (1, 1, 1.1), seg=16)
	body.data.materials.append(k.mat("signal_red", (0.98, 0.25, 0.12)))
	for face in body.data.polygons:
		face.use_smooth = False
		face.material_index = int(face.center.z > 0)


def export(name, path):
	k = Kit()
	cream = k.finish("ivory", IVORY)
	dark = k.finish("charcoal", CHARCOAL)
	if name in FISH:
		_fish(k, name, cream, dark)
	elif name == "fishing_rod":
		_rod(k, cream, dark)
	else:
		_float(k, cream, dark)
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.convert(target="MESH")
	bpy.ops.object.join()
	obj = bpy.context.object
	obj.name = name
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.normals_make_consistent(inside=False)
	bpy.ops.object.mode_set(mode="OBJECT")
	# Centre the actual silhouette, including asymmetric parts like the reel crank.
	x, y, z = zip(*(v.co for v in obj.data.vertices))
	pivot = Vector(((min(x) + max(x)) / 2, (min(y) + max(y)) / 2, min(z)))
	obj.data.transform(Matrix.Translation(-pivot))
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_animations=False)
