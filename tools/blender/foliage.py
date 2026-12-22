"""Leaf cards for trees and solid, folded meadow plants (bpy, headless).

The 2D sprites render thousands of real leaves. In 3D that is far too many triangles, and
decimating them gives flat triangles. Instead: render one leaf-cluster texture with alpha
from the real leaf material, then build the crown from a few hundred cards that use it,
with normals bent outward (crowns shade like soft balls) and vertex colour AO (inner darker).
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector

CLUSTER_PX = 512
CLUSTER_LEAVES = 110
CLUSTER_RADIUS = 0.5  # metres, the cluster fills a 1 m square before it is scaled onto a card
CARD_LEAVES = 8  # one card stands in for this many 2D leaves
CARD_SCALE = 5.5  # card edge in leaf sizes


def render_cluster(g, leaf_mat, path, seed=1):
	"""Renders a disc of leaves from above onto a transparent background."""
	g["setup"]()
	scene = g["S"]["scene"]
	rng = random.Random(seed)
	ls = g["LeafSet"]()
	for i in range(CLUSTER_LEAVES):
		r = CLUSTER_RADIUS * 0.92 * math.sqrt(rng.random())
		a = rng.uniform(0, math.tau)
		base = Vector((math.cos(a) * r, math.sin(a) * r, rng.uniform(0.0, 0.12)))
		th = rng.uniform(0, math.tau)
		direction = Vector((math.cos(th), math.sin(th), rng.uniform(0.1, 0.5)))
		ls.leaf(base, direction, Vector((0, 0, 1)), 0.22 * rng.uniform(0.8, 1.2), 0.11,
			rng.random(), droop=0.15, fold=0.25, shape="ellipse", segs=5)
	# Mirror x/y so the disc is centred: leaves start at base and extend along direction.
	ls.finish("cluster", leaf_mat)
	cam_data = bpy.data.cameras.new("cc")
	cam_data.type = "ORTHO"
	cam_data.ortho_scale = 1.1
	cam = bpy.data.objects.new("cc", cam_data)
	scene.collection.objects.link(cam)
	cam.location = (0.0, 0.0, 3.0)
	scene.camera = cam
	sun = bpy.data.lights.new("cs", "SUN")
	sun.energy = 3.0
	so = bpy.data.objects.new("cs", sun)
	scene.collection.objects.link(so)
	so.rotation_euler = (math.radians(35), 0, math.radians(30))
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 48
	scene.cycles.use_denoising = False
	scene.render.threads_mode = "FIXED"
	scene.render.threads = 4
	scene.render.resolution_x = scene.render.resolution_y = CLUSTER_PX
	scene.render.film_transparent = True
	scene.render.image_settings.file_format = "PNG"
	scene.render.image_settings.color_mode = "RGBA"
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True, scene=scene.name)
	return path


def foliage_material(png_path, name="foliage"):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nt = m.node_tree
	b = nt.nodes["Principled BSDF"]
	img = bpy.data.images.load(png_path)
	img.alpha_mode = "STRAIGHT"
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = img
	vc = nt.nodes.new("ShaderNodeVertexColor")
	vc.layer_name = "Col"
	mul = nt.nodes.new("ShaderNodeMix")
	mul.data_type = "RGBA"
	mul.blend_type = "MULTIPLY"
	mul.inputs["Factor"].default_value = 1.0
	nt.links.new(tex.outputs["Color"], mul.inputs["A"])
	nt.links.new(vc.outputs["Color"], mul.inputs["B"])
	nt.links.new(mul.outputs["Result"], b.inputs["Base Color"])
	nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
	b.inputs["Roughness"].default_value = 0.7
	return m


def make_cards(crowns, mat, name, rng, leaf_size, up=0.55):
	"""crowns: list of (center, radii, count). Returns the card object with bent normals and AO colours."""
	bm = bmesh.new()
	col_layer = bm.loops.layers.color.new("Col")
	uv_layer = bm.loops.layers.uv.new("UVMap")
	normals = []
	for c, radii, count in crowns:
		n = max(10, count // CARD_LEAVES)
		for _ in range(n):
			z = rng.uniform(-1, 1)
			a = rng.uniform(0, math.tau)
			s = math.sqrt(1 - z * z)
			d = Vector((s * math.cos(a), s * math.sin(a), z))
			if d.z < -0.55:
				d.z = -d.z * 0.5
			shell = rng.uniform(0.55, 1.0) ** 0.5
			p = Vector(c) + Vector((d.x * radii[0], d.y * radii[1], d.z * radii[2])) * shell
			out = (d + Vector((0, 0, up))).normalized()
			t1 = out.cross(Vector((0, 0, 1)))
			if t1.length < 0.1:
				t1 = Vector((1, 0, 0))
			t1.normalize()
			t2 = out.cross(t1).normalized()
			roll = rng.uniform(0, math.tau)
			u = t1 * math.cos(roll) + t2 * math.sin(roll)
			v = out.cross(u).normalized()
			h = leaf_size * CARD_SCALE * rng.uniform(0.8, 1.15) * 0.5
			ao = 0.55 + 0.45 * shell + 0.1 * max(d.z, 0.0)
			tint = rng.uniform(0.9, 1.1)
			corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
			vs = [bm.verts.new(p + u * cx * h + v * cy * h) for cx, cy in corners]
			f = bm.faces.new(vs)
			for loop, (cx, cy) in zip(f.loops, corners):
				loop[uv_layer].uv = ((cx + 1) / 2, (cy + 1) / 2)
				k = min(1.0, ao * tint)
				loop[col_layer] = (k, k, k, 1.0)
			normals.extend([(Vector((d.x * 0.8, d.y * 0.8, d.z * 0.8 + 0.35)).normalized())] * 4)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(mat)
	try:
		me.normals_split_custom_set_from_vertices([tuple(n) for n in normals])
	except Exception as e:  # the API moved between Blender versions
		print("custom normals skipped:", e)
	ob = bpy.data.objects.new(name, me)
	return ob


# Meadow ground cover uses solid-colour geometry. One unit is one metre.
# Leaf count, length, width, elevation range in degrees, sRGB root and tip colour (#498 spec).
MEADOW = {
	"grass": (7, .18, .045, (30, 66), "#3E7546", "#6BA84A"),
	"tuft": (11, .33, .09, (43, 82), "#5C9948", "#84BD4C"),
	"rosette": (12, .39, .165, (25, 68), "#2D826E", "#469E7E"),
	"lime": (9, .30, .14, (32, 75), "#5C9948", "#84BD4C"),
	"blossom": (3, .085, .05, (20, 45), "#3E7546", "#6BA84A"),
}
# Pinpoint flower heads of the blossom cluster: sRGB petal colour, x, y, height in metres.
# Heads are 0.06 to 0.08 m wide on 0.10 to 0.20 m stems once MeadowScatter has scaled them, so the
# heights here stay close together.
FLOWER_HEADS = [
	("#F4F1DC", -.085, .010, .135), ("#B8D9F2", .045, .075, .13), ("#F2D26B", .080, -.040, .125),
	("#F4F1DC", -.015, -.085, .12), ("#B8D9F2", -.050, .085, .128), ("#F4F1DC", .020, .005, .14),
	("#E88B7D", .105, .045, .122),
]
FLOWER_EYE = "#E9B84A"  # the yellow centre of every head
HEAD_RADIUS = .032  # metres, so a head reads at 0.06 m and stays above the 0.04 m silhouette floor
STEM_HALF = .008  # metres, half the width of a stem strip


def _lin(hex_colour):
	"""'#RRGGBB' in sRGB to the linear RGB that vertex colours store."""
	channels = (int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5))
	return tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in channels)


def _flower_heads(point, faces, stem_colour):
	for petal, x, y, height in FLOWER_HEADS:
		foot = Vector((x * .5, y * .5, 0))
		head = Vector((x, y, height))
		across = Vector((-y, x, 0)).normalized() * STEM_HALF
		stem = [point(foot - across, stem_colour), point(foot + across, stem_colour),
			point(head + across, stem_colour), point(head - across, stem_colour)]
		faces.append(tuple(stem))
		centre = point(head + Vector((0, 0, .008)), _lin(FLOWER_EYE))
		colour = _lin(petal)
		ring = [point(head + Vector((math.cos(a), math.sin(a), 0)) * HEAD_RADIUS, colour)
			for a in (i * math.tau / 5 for i in range(5))]
		for i in range(5):
			faces.append((centre, ring[i], ring[(i + 1) % 5]))


def meadow_model(kind):
	"""Folded leaves in a spiral, with the old rock clump as the medium scale."""
	count, length, width, pitch, root, tip_colour = MEADOW[kind]
	root, tip_colour = _lin(root), _lin(tip_colour)
	rng = random.Random(kind)
	verts, colours, faces = [], [], []
	up = Vector((0, 0, 1))

	def point(pos, colour, light=1.0):
		verts.append(pos)
		colours.append(tuple(x * light for x in colour) + (1.0,))
		return len(verts) - 1

	for i in range(count):
		inner = i / (count - 1)
		yaw = i * math.pi * (3 - math.sqrt(5)) + rng.uniform(-.23, .23)
		out = Vector((math.cos(yaw), math.sin(yaw), 0))
		across = up.cross(out)
		angle = math.radians(pitch[0] + inner * (pitch[1] - pitch[0]) + rng.uniform(-7, 7))
		bend = angle - math.radians(rng.uniform(20, 42))
		size = length * rng.uniform(.86, 1.14) * (1 - .18 * inner)
		half = width * rng.uniform(.40, .57)
		base = out * (.045 * (1 - inner))
		mid = base + (out * math.cos(angle) + up * math.sin(angle)) * size * .57
		tip = mid + (out * math.cos(bend) + up * math.sin(bend)) * size * .43
		tip += across * rng.uniform(-half, half)
		value = rng.uniform(.9, 1.1)
		low = tuple(channel * value for channel in root)
		high = tuple(channel * value for channel in tip_colour)
		half_way = tuple((a + b) * .5 for a, b in zip(low, high))
		a = point(base - across * half * .34, low)
		b = point(base + across * half * .34, low)
		c = point(mid - across * half, half_way, .88)  # one side darker, so the folded leaf reads as faceted
		d = point(mid + across * half, half_way, 1.1)
		e = point(tip, high)
		if kind in ("grass", "tuft"):
			faces.extend([(a, c, b), (b, c, d), (c, e, d)])
		else:
			ridge = point(mid + up * half * .46, half_way)
			faces.extend([(a, c, ridge), (a, ridge, b), (b, ridge, d), (c, e, ridge), (ridge, e, d)])

	if kind == "blossom":
		_flower_heads(point, faces, root)

	mesh = bpy.data.meshes.new(kind)
	mesh.from_pydata(verts, [], faces)
	attr = mesh.color_attributes.new(name="Meadow", type="FLOAT_COLOR", domain="POINT")
	for v, colour in zip(attr.data, colours):
		v.color = colour
	mat = bpy.data.materials.get("meadow")
	if mat is None:
		mat = bpy.data.materials.new("meadow")
		mat.use_nodes = True
		bsdf = mat.node_tree.nodes.get("Principled BSDF")
		bsdf.inputs["Roughness"].default_value = .88
		vertex = mat.node_tree.nodes.new("ShaderNodeVertexColor")
		vertex.layer_name = attr.name
		mat.node_tree.links.new(vertex.outputs["Color"], bsdf.inputs["Base Color"])
	mesh.materials.append(mat)
	obj = bpy.data.objects.new(kind, mesh)
	bpy.context.scene.collection.objects.link(obj)
	return obj
