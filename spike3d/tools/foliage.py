"""Spike: leaf-card foliage for 3D trees (bpy, headless).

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
