"""Detailed mineral deposits: a sculpted high-poly cluster baked onto a light game mesh (#779, #780).

Metres, Z up, -Y towards the gameplay camera. Colours are sRGB. Needs only bpy and numpy.
Names and palettes come from minerals.py, whose faceted model also sets each footprint.
"""
import math
import random
import re

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

import minerals

TEXTURE_PX = 1024  # tileable source maps, one tile per metre
BAKE_PX = 512  # a deposit is at most a few hundred pixels wide on screen
GAME_TRIANGLES = 2600
AO_SAMPLES = 48  # ambient occlusion is the only noisy pass
HEIGHT_GAIN = 1.15  # the angular clusters read lower than the faceted ones at the same height

# --------------------------------------------------------------------------- tileable textures

_Y, _X = np.mgrid[0:TEXTURE_PX, 0:TEXTURE_PX] / TEXTURE_PX


def _noise(rng, scale, beta=2.0, stretch=(1.0, 1.0)):
	"""Tileable fractal noise in 0..1 with features about 1/scale of the tile."""
	freq = np.fft.fftfreq(TEXTURE_PX) * TEXTURE_PX
	fx, fy = np.meshgrid(freq * stretch[0], freq * stretch[1])
	f = np.sqrt(fx * fx + fy * fy)
	amp = np.where(f > 0, np.maximum(f, scale) ** -(beta / 2 + 0.6), 0.0) * np.exp(-((f / (scale * 24)) ** 2))
	v = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((TEXTURE_PX, TEXTURE_PX))) * amp))
	low, high = np.percentile(v, (0.5, 99.5))
	return np.clip((v - low) / (high - low), 0, 1)


def _cells(rng, n, jitter=0.9, warp=0.0):
	"""Tileable Worley noise: nearest distance, second distance and a random id per cell."""
	px = _X * n + (_noise(rng, n) - 0.5) * warp
	py = _Y * n + (_noise(rng, n) - 0.5) * warp
	points = rng.random((n, n, 2)) * jitter + (1 - jitter) / 2
	ids = rng.random((n, n))
	first = np.full(px.shape, 9.0)
	second = np.full(px.shape, 9.0)
	nearest = np.zeros(px.shape)
	ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
	for dy in (-1, 0, 1):
		for dx in (-1, 0, 1):
			cx, cy = (ix + dx) % n, (iy + dy) % n
			d = np.hypot(ix + dx + points[cy, cx, 0] - px, iy + dy + points[cy, cx, 1] - py)
			closer = d < first
			second = np.where(closer, first, np.minimum(second, d))
			nearest = np.where(closer, ids[cy, cx], nearest)
			first = np.where(closer, d, first)
	return first, second, nearest


def _smooth(a, b, v):
	t = np.clip((v - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def _rgb(colour):
	return np.array(colour, dtype=float) / 255.0


def _mix(a, b, t):
	return a + (b - a) * t[..., None]


def _image(name, rgb):
	img = bpy.data.images.new(name, TEXTURE_PX, TEXTURE_PX, alpha=True)
	rgba = np.ones((TEXTURE_PX, TEXTURE_PX, 4), dtype=np.float32)
	rgba[..., :3] = np.clip(rgb, 0, 1)
	img.pixels.foreach_set(rgba.ravel())
	img.pack()
	return img


def _stone(dark, light, fleck, share):
	"""Cracked, layered stone with `share` of its surface flecked."""
	def paint(rng):
		first, second, cell = _cells(rng, 5, 1.0, 1.4)
		crack = (1 - _smooth(0.0, 0.05, second - first)) * _smooth(0.35, 0.65, _noise(rng, 6))
		big = _noise(rng, 5, 2.2)
		fine = _noise(rng, 60, 1.2)
		strata = _noise(rng, 3, 2.0, (0.4, 2.5))
		albedo = _mix(_rgb(dark), _rgb(light), _smooth(0.2, 0.8, big * 0.6 + strata * 0.4))
		albedo = albedo * ((0.8 + 0.4 * fine) * (1 - 0.45 * crack))[..., None]
		return _mix(albedo, _rgb(fleck), _smooth(1 - share, 1 - share + 0.03, _noise(rng, 14, 1.4)))
	return paint


def _meadow(rng):
	"""Moss and short blades, used for the patches on grey rock."""
	albedo = _mix(_rgb((54, 88, 44)), _rgb((88, 124, 56)), _smooth(0.25, 0.75, _noise(rng, 4, 2.2)))
	for layer in range(3):
		first, _, cell = _cells(rng, 90 - layer * 14, 1.0, 2.6)
		blade = np.clip(1 - first / 0.55, 0, 1) * (cell > 0.3)
		tint = _mix(_rgb((76, 118, 40)), _rgb((132, 166, 80)), (cell * 7) % 1)
		albedo = _mix(albedo, tint, _smooth(0.05, 0.6, blade))
	dry = _smooth(0.62, 0.82, _noise(rng, 5, 2.0))
	return _mix(albedo, albedo * _rgb((255, 222, 150)) * 1.1, dry * 0.6)


def _brushed(rng):
	"""Long streaks, the metallic sheen of hematite."""
	streak = _noise(rng, 3, 0.6, (14.0, 0.25))
	broad = _noise(rng, 2, 1.6, (6.0, 0.2))
	return _rgb((176, 182, 188)) * (0.86 + 0.18 * streak + 0.06 * broad)[..., None]


# --------------------------------------------------------------------------- materials

def _material(name, textures, layers, roughness, metallic, metal_patches=False):
	"""`layers` are (texture, tint, patch scale, threshold), painted over each other in order.

	`metal_patches` makes only the last layer's patches metallic.
	"""
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	nt = mat.node_tree
	bsdf = nt.nodes["Principled BSDF"]
	position = nt.nodes.new("ShaderNodeNewGeometry").outputs["Position"]
	colour = mask = None
	for texture, tint, scale, threshold in layers:
		img = nt.nodes.new("ShaderNodeTexImage")
		img.image = textures[texture]
		img.projection, img.projection_blend = "BOX", 0.3
		nt.links.new(position, img.inputs["Vector"])
		tinted = nt.nodes.new("ShaderNodeVectorMath")
		tinted.operation = "MULTIPLY"
		nt.links.new(img.outputs["Color"], tinted.inputs[0])
		tinted.inputs[1].default_value = tint
		if colour is None:
			colour = tinted.outputs[0]
			continue
		patches = nt.nodes.new("ShaderNodeTexNoise")
		patches.inputs["Scale"].default_value = scale
		patches.inputs["Detail"].default_value = 6
		nt.links.new(position, patches.inputs["Vector"])
		step = nt.nodes.new("ShaderNodeMapRange")
		step.inputs["From Min"].default_value = threshold
		step.inputs["From Max"].default_value = threshold + 0.04
		nt.links.new(patches.outputs["Fac"], step.inputs["Value"])
		mask = step.outputs["Result"]
		mix = nt.nodes.new("ShaderNodeMix")
		mix.data_type = "RGBA"
		nt.links.new(mask, mix.inputs["Factor"])
		nt.links.new(colour, mix.inputs["A"])
		nt.links.new(tinted.outputs[0], mix.inputs["B"])
		colour = mix.outputs["Result"]
	nt.links.new(colour, bsdf.inputs["Base Color"])
	bsdf.inputs["Roughness"].default_value = roughness
	bsdf.inputs["Metallic"].default_value = metallic
	if metal_patches:
		nt.links.new(mask, bsdf.inputs["Metallic"])
	return mat


# --------------------------------------------------------------------------- shapes

def _select(objs, active):
	bpy.ops.object.select_all(action="DESELECT")
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = active


def _points(shape, rnd):
	"""Unit-sized corner points; their convex hull is the raw shape."""
	if shape == "boulder":
		return [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() * rnd.uniform(0.8, 1.15)
			for _ in range(26)]
	if shape == "block":
		return [Vector((x, y, z)) * 0.8 * rnd.uniform(0.85, 1.15) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
	# prism: a six-sided crystal with a pointed tip
	ring = [(math.cos(i * math.tau / 6), math.sin(i * math.tau / 6)) for i in range(6)]
	return [Vector((x, y, z)) for z in (-1, 0.5) for x, y in ring] + [Vector((0, 0, 1))]


def _chunk(name, shape, centre, radii, mat, seed, voxel, lean=0.0):
	"""One weathered piece: a hull, remeshed and pitted with noise. Prisms stay smoother and cleaner."""
	rnd = random.Random(seed)
	bm = bmesh.new()
	for p in _points(shape, rnd):
		bm.verts.new((p.x * radii[0], p.y * radii[1], p.z * radii[2]))
	hull = bmesh.ops.convex_hull(bm, input=bm.verts)
	bmesh.ops.delete(bm, geom=[e for e in hull["geom_interior"] if isinstance(e, bmesh.types.BMVert)], context="VERTS")
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	obj.location = centre
	if shape == "prism":
		obj.rotation_euler = (rnd.uniform(-0.1, 0.1), lean, rnd.uniform(0, math.tau))
	else:
		obj.rotation_euler = (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(0, math.tau))
	_select([obj], obj)
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	obj.data.remesh_voxel_size = voxel
	bpy.ops.object.voxel_remesh()
	mesh = obj.data
	rough, crack = (0.004, 0.002) if shape == "prism" else (0.03, 0.02)
	offset = Vector((seed * 1.7, seed * 0.9, seed * 2.3))
	normals = [v.normal.copy() for v in mesh.vertices]
	for v, n in zip(mesh.vertices, normals):
		p = v.co + offset
		d = noise.fractal(p * 3.2, 0.9, 2.1, 5) * rough
		warp = Vector((noise.noise(p * 5), noise.noise(p * 5 + Vector((7, 1, 3))), 0)) * 0.6
		dist = noise.voronoi(p * 3.6 + warp)[0]
		d -= max(0.0, 1.0 - (dist[1] - dist[0]) / 0.09) * crack
		v.co += n * d
	mesh.materials.clear()
	mesh.materials.append(mat)
	mesh.shade_smooth()
	mesh.set_sharp_from_angle(angle=math.radians(32))
	return obj


# Each piece: shape, centre (x, y in footprint radii, z in heights), half-size (same units), lean in radians.
HOSTS = {
	"mound": [("boulder", (-.10, .05, .34), (.60, .54, .50), 0), ("boulder", (.52, -.22, .18), (.38, .34, .30), 0),
		("boulder", (-.42, .46, .14), (.30, .28, .24), 0)],
	"base": [("boulder", (0, .06, .16), (.72, .62, .26), 0), ("boulder", (.40, .34, .14), (.34, .30, .22), 0)],
}

# Ore breaking out of the host rock, in the same units; "s" pieces are (x, y, z, size).
SEATS = [(-.28, -.32, .66, .20), (.14, -.05, .84, .23), (-.38, .12, .70, .16), (.18, -.40, .40, .17),
	(.55, -.34, .40, .14), (-.45, .50, .34, .11), (.02, -.62, .10, .12), (.72, .10, .08, .10)]
NUGGETS = [(-.34, -.38, .50, .17), (.10, -.30, .70, .19), (-.12, .10, .82, .15), (.38, -.30, .38, .16),
	(.62, -.24, .36, .11), (-.56, .00, .34, .13), (.20, -.62, .10, .13), (-.30, -.66, .08, .09), (.34, .28, .50, .12)]
SPIRES = [("prism", (-.10, .02, .56), (.19, .19, .56), -.10), ("prism", (.24, -.14, .40), (.15, .15, .40), .34),
	("prism", (-.42, -.16, .32), (.14, .14, .34), -.40), ("prism", (.10, .32, .44), (.13, .13, .46), .12),
	("prism", (-.30, .34, .34), (.11, .11, .34), -.22), ("prism", (.48, .14, .24), (.09, .09, .26), .48),
	("prism", (.02, -.46, .20), (.09, .09, .22), .05)]
SLABS = [("block", (-.24, .08, .46), (.24, .34, .46), 0), ("block", (.22, -.08, .38), (.24, .32, .38), 0),
	("block", (.00, .34, .56), (.20, .22, .52), 0), ("block", (.50, -.28, .18), (.16, .18, .20), 0),
	("block", (-.56, -.22, .14), (.13, .15, .16), 0)]
CUBES = [("block", (-.18, .08, .40), (.30, .28, .40), 0), ("block", (.30, -.10, .30), (.24, .24, .30), 0),
	("block", (.04, .36, .26), (.20, .20, .28), 0), ("block", (-.48, -.26, .18), (.17, .16, .20), 0),
	("block", (.14, -.48, .12), (.13, .13, .13), 0), ("block", (.56, .24, .12), (.12, .12, .13), 0),
	("block", (-.14, -.10, .84), (.15, .15, .18), 0)]
LUMPS = [("boulder", (-.20, .06, .40), (.42, .40, .46), 0), ("boulder", (.34, -.04, .30), (.34, .32, .34), 0),
	("boulder", (-.02, -.36, .18), (.24, .22, .22), 0), ("boulder", (.06, .36, .36), (.26, .26, .34), 0),
	("boulder", (-.54, -.22, .14), (.18, .17, .18), 0)]


def _seated(seats, shape):
	return [(shape, (x, y, z), (s, s * 0.85, s * 1.1), 0) for x, y, z, s in seats]


# Mineral: host layout, ore pieces, ore roughness, ore metalness.
RECIPES = {
	"iron": ("mound", _seated(SEATS, "boulder"), 0.42, 0.75),
	"copper": ("mound", _seated(NUGGETS, "boulder"), 0.40, 0.85),
	"gold": ("mound", _seated(NUGGETS, "block"), 0.30, 0.95),
	"coal": (None, SLABS, 0.28, 0.25),
	"titanium": ("base", SLABS, 0.34, 0.80),
	"bauxite": ("base", _seated(NUGGETS + SEATS, "boulder"), 0.82, 0.0),
	"sulfur": ("base", LUMPS, 0.70, 0.0),
	"salt": ("base", CUBES, 0.30, 0.0),
	"crystal": ("base", SPIRES, 0.12, 0.0),
	"lithium": ("base", SPIRES, 0.22, 0.0),
	"uranium": ("mound", _seated(SEATS, "block"), 0.45, 0.20),
}


def _shade(hex_colour, factor):
	return tuple(min(255, v * factor) for v in bytes.fromhex(hex_colour))


def _textures(recipes):
	"""Paints each texture from its own seed, so adding one never changes another."""
	images = {}
	for seed, (name, paint) in enumerate(recipes.items()):
		images[name] = _image(name, paint(np.random.default_rng(42 + seed)))
	return images


def _rock_material(kind):
	"""The three rock variants share the approved prototype's stone, with their own colours."""
	if kind == "rock":
		textures = _textures({
			"grey": _stone((92, 96, 102), (168, 170, 172), (205, 205, 200), 0.06),
			"brown": _stone((90, 62, 46), (170, 126, 92), (205, 170, 130), 0.08),
			"meadow": _meadow})
		layers = [("grey", (1.5, 1.32, 1.08), 0, 0), ("brown", (1.45, 1.3, 1.05), 2.2, 0.55),
			("meadow", (0.7, 0.8, 0.55), 4.5, 0.62)]
	else:
		body, ore, _ = minerals.MINERALS[kind]
		textures = _textures({"main": _stone(_shade(body, 0.75), _shade(body, 1.3), _shade(ore, 1.2), 0.10)})
		layers = [("main", (1.2, 1.2, 1.2), 0, 0), ("main", (0.85, 0.85, 0.85), 2.2, 0.55)]
	return _material(kind, textures, layers, 0.82, 0.0)


def _iron_materials():
	textures = _textures({
		"brown": _stone((90, 62, 46), (170, 126, 92), (205, 170, 130), 0.08),
		"brushed": _brushed})
	host = _material("iron_host", textures, [("brown", (1.35, 0.78, 0.55), 0, 0),
		("brown", (2.0, 0.8, 0.35), 3.0, 0.5), ("brushed", (0.8, 0.74, 0.72), 4.2, 0.57)], 0.72, 0.0, metal_patches=True)
	ore = _material("iron_ore", textures, [("brushed", (0.92, 0.86, 0.84), 0, 0),
		("brown", (1.9, 0.75, 0.35), 6.0, 0.56)], 0.42, 0.75)
	return host, ore


def _ore_materials(kind):
	"""Host rock and ore in the mineral's two identifying colours."""
	if kind == "iron":
		return _iron_materials()
	body, ore_colour, _ = minerals.MINERALS[kind]
	_, _, roughness, metallic = RECIPES[kind]
	textures = _textures({
		"host": _stone(_shade(body, 0.7), _shade(body, 1.2), _shade(ore_colour, 1.0), 0.07),
		"ore": _stone(_shade(ore_colour, 0.8), _shade(ore_colour, 1.2), _shade(ore_colour, 1.4), 0.10)})
	host = _material(kind + "_host", textures, [("host", (1.1, 1.1, 1.1), 0, 0), ("ore", (0.9, 0.9, 0.9), 4.2, 0.60)],
		0.80, 0.0)
	ore = _material(kind + "_ore", textures, [("ore", (1.15, 1.15, 1.15), 0, 0), ("host", (1.0, 1.0, 1.0), 6.0, 0.66)],
		roughness, metallic)
	return host, ore


def _cluster(kind, radius, height):
	"""The main stones, plus the material and seed their rubble uses."""
	seed = sum(map(ord, kind))

	def piece(name, spec, mat, voxel, index):
		shape, centre, half, lean = spec
		return _chunk(name, shape, (centre[0] * radius, centre[1] * radius, centre[2] * height),
			(half[0] * radius, half[1] * radius, half[2] * height), mat, seed + index, voxel, lean)

	if kind.startswith("rock"):
		stone = _rock_material(kind)
		rubble_material = stone
		parts = [piece("hero", ("boulder", (-.12, .05, .40), (.62, .55, .60), 0), stone, 0.014, 0),
			piece("side", ("boulder", (.55, -.20, .20), (.36, .33, .34), 0), stone, 0.012, 5),
			piece("back", ("boulder", (-.45, .45, .15), (.30, .28, .26), 0), stone, 0.012, 2)]
	else:
		host_layout, ores, _, _ = RECIPES[kind]
		host, ore = _ore_materials(kind)
		rubble_material = host if host_layout else ore
		parts = [piece("host%d" % i, spec, host, 0.012, i) for i, spec in enumerate(HOSTS.get(host_layout, []))]
		parts += [piece("ore%d" % i, spec, ore, 0.008, 40 + i) for i, spec in enumerate(ores)]
	return parts, rubble_material, seed


def _rubble(kind, size_m, mat, seed):
	"""Loose pieces at the foot, inside the footprint so they never widen it."""
	rnd = random.Random(kind)
	half_width, half_depth = size_m[0] / 2, size_m[1] / 2
	parts = []
	for i in range(14):
		angle, reach = rnd.uniform(0, math.tau), rnd.uniform(0.85, 1.0)
		size = rnd.uniform(0.02, 0.05) * size_m[0]
		# The noise can push a piece past its radius, hence the margin of two sizes.
		centre = ((half_width - 2 * size) * reach * math.cos(angle), (half_depth - 2 * size) * reach * math.sin(angle),
			size * 0.5)
		parts.append(_chunk("rubble%d" % i, "boulder", centre, (size, size, size * 0.7), mat, seed + 100 + i, 0.008))
	return parts


# --------------------------------------------------------------------------- bake and export

def _bake(low, high, kind, colour_space, samples):
	img = bpy.data.images.new(kind, BAKE_PX, BAKE_PX, alpha=True)
	img.colorspace_settings.name = colour_space
	nt = low.data.materials[0].node_tree
	node = nt.nodes["target"]
	node.image = img
	nt.nodes.active = node
	bpy.context.scene.cycles.samples = samples
	_select([high, low], low)
	extra = {"pass_filter": {"COLOR"}} if kind == "DIFFUSE" else {}
	bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=0.05, max_ray_distance=0.12,
		margin=8, **extra)
	pixels = np.empty(BAKE_PX * BAKE_PX * 4, dtype=np.float32)
	img.pixels.foreach_get(pixels)
	return img, pixels.reshape(BAKE_PX, BAKE_PX, 4)


def _packed(name, colour_space, pixels):
	img = bpy.data.images.new(name, BAKE_PX, BAKE_PX, alpha=True)
	img.colorspace_settings.name = colour_space
	img.pixels.foreach_set(pixels.astype(np.float32).ravel())
	img.pack()
	return img


def _bake_maps(low, high, name):
	_, ao = _bake(low, high, "AO", "Non-Color", AO_SAMPLES)
	normal, _ = _bake(low, high, "NORMAL", "Non-Color", 4)
	_, roughness = _bake(low, high, "ROUGHNESS", "Non-Color", 4)
	# Cycles has no metallic pass: route metalness through emission, then switch it off so
	# the colour pass returns the base colour of the metal parts too.
	for mat in high.data.materials:
		nt = mat.node_tree
		bsdf = nt.nodes["Principled BSDF"]
		metal_in = bsdf.inputs["Metallic"]
		if metal_in.links:
			nt.links.new(metal_in.links[0].from_socket, bsdf.inputs["Emission Color"])
		else:
			bsdf.inputs["Emission Color"].default_value = (metal_in.default_value,) * 3 + (1,)
		bsdf.inputs["Emission Strength"].default_value = 1.0
	_, metal = _bake(low, high, "EMIT", "Non-Color", 1)
	for mat in high.data.materials:
		nt = mat.node_tree
		bsdf = nt.nodes["Principled BSDF"]
		for link in list(bsdf.inputs["Metallic"].links):
			nt.links.remove(link)
		bsdf.inputs["Metallic"].default_value = 0.0
	_, albedo = _bake(low, high, "DIFFUSE", "sRGB", 4)
	albedo[..., :3] *= 0.75 + 0.25 * ao[..., :1]
	albedo[..., 3] = 1
	orm = np.ones_like(albedo)
	orm[..., 0], orm[..., 1], orm[..., 2] = ao[..., 0], roughness[..., 0], metal[..., 0]
	normal.pack()
	return _packed(name + "_albedo", "sRGB", albedo), normal, _packed(name + "_orm", "Non-Color", orm)


def _game_material(mat, maps):
	albedo, normal, orm = maps
	nt = mat.node_tree
	nt.nodes.remove(nt.nodes["target"])
	bsdf = nt.nodes["Principled BSDF"]

	def texture(img):
		node = nt.nodes.new("ShaderNodeTexImage")
		node.image = img
		return node.outputs["Color"]

	nt.links.new(texture(albedo), bsdf.inputs["Base Color"])
	channels = nt.nodes.new("ShaderNodeSeparateColor")
	nt.links.new(texture(orm), channels.inputs["Color"])
	nt.links.new(channels.outputs["Green"], bsdf.inputs["Roughness"])
	nt.links.new(channels.outputs["Blue"], bsdf.inputs["Metallic"])
	normal_map = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(texture(normal), normal_map.inputs["Color"])
	nt.links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])


def _fit(obj, size_m):
	"""Centres the mesh on its pivot, stands it on the ground and gives it the given width, depth and height."""
	points = np.array([v.co for v in obj.data.vertices])
	low, high = points.min(axis=0), points.max(axis=0)
	centre = (low + high) / 2
	for v in obj.data.vertices:
		v.co.x = (v.co.x - centre[0]) * size_m[0] / (high[0] - low[0])
		v.co.y = (v.co.y - centre[1]) * size_m[1] / (high[1] - low[1])
		v.co.z = max(0.0, v.co.z) * size_m[2] / high[2]


def _footprint(kind):
	"""Width, depth and height of the faceted model, so the detailed one takes the same space."""
	obj = minerals.build(kind)
	points = np.array([v.co for v in obj.data.vertices])
	bpy.data.objects.remove(obj)
	return points.max(axis=0) - points.min(axis=0)


def _joined(parts):
	_select(parts, parts[0])
	bpy.ops.object.join()
	return parts[0]


def build(kind):
	"""One opaque mesh with baked albedo, normal and ORM maps."""
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.context.scene.render.engine = "CYCLES"
	size_m = _footprint(kind)
	size_m[2] *= HEIGHT_GAIN
	# angular hulls fill less of their radius
	stones, rubble_material, seed = _cluster(kind, max(size_m[0], size_m[1]) / 2 * 1.25, size_m[2])
	body = _joined(stones)
	_fit(body, size_m)  # before the rubble, which must not count towards the footprint
	high = _joined([body] + _rubble(kind, size_m, rubble_material, seed))
	high.name = kind + "_high"
	low = high.copy()
	low.data = high.data.copy()
	low.name = kind
	bpy.context.scene.collection.objects.link(low)
	_select([low], low)
	triangles = sum(len(p.vertices) - 2 for p in low.data.polygons)
	modifier = low.modifiers.new("decimate", "DECIMATE")
	modifier.ratio = GAME_TRIANGLES / triangles
	bpy.ops.object.modifier_apply(modifier=modifier.name)
	_fit(low, size_m)  # decimation can move the extremes a little
	atlas = bpy.data.materials.new(kind)
	atlas.use_nodes = True
	atlas.node_tree.nodes.new("ShaderNodeTexImage").name = "target"
	low.data.materials.clear()
	low.data.materials.append(atlas)
	for polygon in low.data.polygons:
		polygon.material_index = 0
	low.data.shade_smooth()
	low.data.set_sharp_from_angle(angle=math.radians(40))
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.008)
	bpy.ops.object.mode_set(mode="OBJECT")
	_game_material(atlas, _bake_maps(low, high, kind))
	bpy.data.objects.remove(high)
	print("triangles", kind, "game", sum(len(p.vertices) - 2 for p in low.data.polygons), "sculpt", triangles)
	return low


def _hide_colour_profile(path):
	"""Godot cannot decode the ICC profile Blender puts in the colour JPEG.

	Turning its APP2 marker (FF E2) into a comment (FF FE) keeps every offset in the .glb.
	"""
	with open(path, "rb") as f:
		data = f.read()
	with open(path, "wb") as f:
		f.write(re.sub(rb"\xff\xe2(?=..ICC_PROFILE)", b"\xff\xfe", data, flags=re.DOTALL))


def export(kind, path):
	low = build(kind)
	_select([low], low)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
		export_image_format="JPEG", export_jpeg_quality=92, export_tangents=True)
	_hide_colour_profile(path)
	print("exported", path)
