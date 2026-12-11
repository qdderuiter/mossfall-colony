"""Spike: exports generator assets from tools/blender to baked glTF (.glb) for Godot 3D.

Run: /tmp/venv/bin/python export_glb.py --asset tree|copper|colonist|all  (bpy 5.x, headless).
Reads tools/blender/*.py without modifying them. 1 unit = 1 m, Y-up in the glb.
"""
import bpy
import os
import sys
import math

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(REPO, "spike3d", "assets")
BAKE_SAMPLES = 16  # low: diffuse colour and normals only need a few samples
THREADS = 4  # CPU budget for the container


def _load(name):
	g = {}
	exec(open(os.path.join(REPO, "tools", "blender", name)).read(), g)
	return g


def _cycles(scene):
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = BAKE_SAMPLES
	scene.cycles.use_denoising = False
	scene.render.threads_mode = "FIXED"
	scene.render.threads = THREADS


def _select(obj):
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj


def _bake_group(scene, highs, name, target_tris, size, ao_fold=False):
	"""Joins `highs` into one object, decimates a copy, bakes colour + normal into an atlas."""
	for o in highs:
		_select(o)
		bpy.ops.object.convert(target="MESH") if o.type != "MESH" else None
	bpy.ops.object.select_all(action="DESELECT")
	for o in highs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = highs[0]
	dup = [o.copy() for o in highs]
	for d, o in zip(dup, highs):
		d.data = o.data.copy()
		scene.collection.objects.link(d)
	bpy.ops.object.select_all(action="DESELECT")
	for d in dup:
		d.select_set(True)
	bpy.context.view_layer.objects.active = dup[0]
	bpy.ops.object.join()
	low = bpy.context.view_layer.objects.active
	low.name = name
	tris = sum(len(p.vertices) - 2 for p in low.data.polygons)
	mod = low.modifiers.new("dec", "DECIMATE")
	mod.ratio = min(1.0, target_tris / max(tris, 1))
	_select(low)
	bpy.ops.object.modifier_apply(modifier="dec")
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
	bpy.ops.object.mode_set(mode="OBJECT")
	low.data.materials.clear()
	mat = bpy.data.materials.new(name + "_baked")
	mat.use_nodes = True
	nt = mat.node_tree
	col_img = bpy.data.images.new(name + "_col", size, size)
	nrm_img = bpy.data.images.new(name + "_nrm", size, size)
	nrm_img.colorspace_settings.name = "Non-Color"
	tex = nt.nodes.new("ShaderNodeTexImage")
	tex.image = col_img
	low.data.materials.append(mat)
	nt.nodes.active = tex
	bpy.ops.object.select_all(action="DESELECT")
	for o in highs:
		o.select_set(True)
	low.select_set(True)
	bpy.context.view_layer.objects.active = low
	bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
		cage_extrusion=0.03, max_ray_distance=0.2, margin=8)
	if ao_fold:
		_fold_ao(col_img, low, highs, size, size_ao_img := bpy.data.images.new(name + "_ao", size, size))
	tex.image = nrm_img
	bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.03,
		max_ray_distance=0.2, margin=8)
	# Final material: baked colour + normal map into Principled.
	bsdf = nt.nodes["Principled BSDF"]
	t_col = nt.nodes.new("ShaderNodeTexImage")
	t_col.image = col_img
	t_n = nt.nodes.new("ShaderNodeTexImage")
	t_n.image = nrm_img
	nm = nt.nodes.new("ShaderNodeNormalMap")
	nt.links.new(t_col.outputs["Color"], bsdf.inputs["Base Color"])
	nt.links.new(t_n.outputs["Color"], nm.inputs["Color"])
	nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
	nt.nodes.remove(tex)
	bsdf.inputs["Roughness"].default_value = 0.8
	return low


def _fold_ao(col_img, low, highs, size, ao_img):
	"""Bakes ambient occlusion and multiplies it into the colour atlas; also tames saturated specks."""
	import numpy as np
	mat = low.data.materials[0]
	tex = [n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE"][0]
	tex.image = ao_img
	bpy.ops.object.bake(type="AO", use_selected_to_active=True, cage_extrusion=0.03, max_ray_distance=0.2, margin=8)
	c = np.array(col_img.pixels[:], dtype=np.float32).reshape(-1, 4)
	a = np.array(ao_img.pixels[:], dtype=np.float32).reshape(-1, 4)
	occ = 0.55 + 0.45 * a[:, 0:1]
	rgb = c[:, :3]
	lum = (rgb * np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)).sum(axis=1, keepdims=True)
	sat_cap = 0.55  # pull very saturated specks toward grey: azurite baked as bright blue dots
	hi = rgb.max(axis=1, keepdims=True)
	lo = rgb.min(axis=1, keepdims=True)
	sat = (hi - lo) / np.maximum(hi, 1e-4)
	k = np.where(sat > sat_cap, sat_cap / np.maximum(sat, 1e-4), 1.0)
	rgb = lum + (rgb - lum) * k
	c[:, :3] = rgb * occ
	col_img.pixels.foreach_set(c.ravel())
	tex.image = col_img


def _export(objs, path):
	bpy.ops.object.select_all(action="DESELECT")
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objs[0]
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
		export_yup=True, export_image_format="JPEG", export_image_quality=90, export_apply=True)
	print("exported", path, os.path.getsize(path) // 1024, "KB",
		sum(len(o.data.polygons) for o in objs), "faces")


def _meshes(scene, skip=("res_ground",)):
	return [o for o in scene.collection.all_objects
		if o.type == "MESH" and o.name not in skip and len(o.data.materials) > 0]  # no materials = shadow-catcher ground


def export_resource(kind, tris_by_mat, size, outname, single=False):
	g = _load("resource_sprites.py")
	g["setup"]()
	g["build"](kind, 0)
	scene = g["S"]["scene"]
	bpy.context.window_manager  # noqa
	_cycles(scene)
	if bpy.context.window:
		bpy.context.window.scene = scene
	highs = _meshes(scene)
	groups = {}
	for o in highs:
		groups.setdefault("all" if single else (o.data.materials[0].name if o.data.materials else "x"), []).append(o)
	lows = []
	for i, (mname, objs) in enumerate(groups.items()):
		lows.append(_bake_group(scene, objs, "%s_%d" % (outname, i), tris_by_mat(mname), size, ao_fold=single))
	for o in highs:
		o.hide_set(True)
		o.hide_viewport = True
	os.makedirs(OUT, exist_ok=True)
	_export(lows, os.path.join(OUT, outname + ".glb"))


def _flat(name, col, rough=0.5, metal=0.0):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	b = m.node_tree.nodes["Principled BSDF"]
	b.inputs["Base Color"].default_value = (*col, 1.0)
	b.inputs["Roughness"].default_value = rough
	b.inputs["Metallic"].default_value = metal
	return m


def export_building():
	"""Simple habitat module: placeholder to judge how buildings read in 3D."""
	bpy.ops.wm.read_factory_settings(use_empty=True)
	hull = _flat("hull", (0.80, 0.82, 0.80), 0.35, 0.2)
	trim = _flat("trim", (0.25, 0.28, 0.30), 0.5, 0.6)
	glass = _flat("glass", (0.30, 0.65, 0.80), 0.1, 0.0)
	pad = _flat("pad", (0.55, 0.53, 0.48), 0.9)
	objs = []

	def add(op, mat, name, **kw):
		op(**kw)
		o = bpy.context.active_object
		o.name = name
		o.data.materials.append(mat)
		bpy.ops.object.shade_smooth()
		objs.append(o)
		return o

	add(bpy.ops.mesh.primitive_cylinder_add, pad, "pad", radius=2.0, depth=0.15, location=(0, 0, 0.075), vertices=48)
	body = add(bpy.ops.mesh.primitive_cylinder_add, hull, "body", radius=1.4, depth=1.6, location=(0, 0, 0.95), vertices=48)
	bv = body.modifiers.new("bv", "BEVEL")
	bv.width = 0.08
	bv.segments = 3
	add(bpy.ops.mesh.primitive_uv_sphere_add, hull, "dome", radius=1.4, location=(0, 0, 1.75), segments=48, ring_count=24)
	objs[-1].scale = (1, 1, 0.55)
	add(bpy.ops.mesh.primitive_cube_add, trim, "door", size=1.0, location=(0, -1.38, 0.85))
	objs[-1].scale = (0.5, 0.12, 0.8)
	add(bpy.ops.mesh.primitive_torus_add, trim, "ring", major_radius=1.42, minor_radius=0.06, location=(0, 0, 1.5), major_segments=48)
	add(bpy.ops.mesh.primitive_cylinder_add, glass, "window", radius=0.3, depth=0.1, location=(0.8, -1.15, 1.2), rotation=(math.pi / 2, 0, 0.5), vertices=24)
	add(bpy.ops.mesh.primitive_cylinder_add, trim, "mast", radius=0.04, depth=1.4, location=(-0.6, 0.4, 2.3), vertices=12)
	add(bpy.ops.mesh.primitive_uv_sphere_add, trim, "dish", radius=0.18, location=(-0.6, 0.4, 3.0), segments=16, ring_count=8)
	os.makedirs(OUT, exist_ok=True)
	_export(objs, os.path.join(OUT, "habitat.glb"))


def export_tree_cards(kind, outname, tris_trunk=2500, size=1024, seed=0):
	"""Tree with a baked trunk and a crown of alpha leaf cards (see foliage.py)."""
	import random as _r
	sys.path.insert(0, HERE)
	import foliage
	g = _load("resource_sprites.py")
	stops = {"tree_jungle": [(0.0, (0.015, 0.12, 0.03)), (0.45, (0.04, 0.28, 0.06)), (0.8, (0.12, 0.42, 0.06)), (1.0, (0.3, 0.5, 0.08))]}[kind]
	os.makedirs(OUT, exist_ok=True)
	tex_path = os.path.join(OUT, outname + "_leaves.png")
	g["setup"]()
	leaf_mat = g["mat_leaf"](kind + "_cluster_leaf", stops, translucency=0.35)
	foliage.render_cluster(g, leaf_mat, tex_path, seed)
	crowns = []
	leaf_size = [0.17]

	def fake_leaf_cloud(leaves, rng, center, radii, count, size_, **kw):
		crowns.append((tuple(center), tuple(radii), count))
		leaf_size[0] = size_
	g["leaf_cloud"] = fake_leaf_cloud
	g["setup"]()
	g["build"](kind, 0)
	scene = g["S"]["scene"]
	_cycles(scene)
	if bpy.context.window:
		bpy.context.window.scene = scene
	trunks = _meshes(scene)
	low = _bake_group(scene, trunks, outname + "_trunk", tris_trunk, size // 2)
	mat = foliage.foliage_material(tex_path, "foliage_" + outname)
	cards = foliage.make_cards(crowns, mat, outname + "_crown", _r.Random(seed), leaf_size[0])
	scene.collection.objects.link(cards)
	for o in trunks:
		o.hide_set(True)
	_export([low, cards], os.path.join(OUT, outname + ".glb"))


SUIT = (0.80, 0.42, 0.16)   # spike colonist palette, stands in for the 2D mask tint
VISOR = (0.35, 0.75, 0.95)
ACCENT = (0.95, 0.80, 0.35)


def export_colonist():
	"""Colonist with rigid parts kept; idle and walk keyed on the pivot empties."""
	g = _load("colonist_sprites.py")
	g["build"]()
	S = g["S"]
	scene = S["scene"]
	if bpy.context.window:
		bpy.context.window.scene = scene
	for m in bpy.data.materials:  # name the recolour slots; the game tints them per preset
		if not m.name.startswith("col_") or "mask" not in m.keys():
			continue
		mk = tuple(round(v) for v in m["mask"])
		slot = {(1, 0, 0): "suit", (0, 1, 0): "visor", (0, 0, 1): "accent"}.get(mk)
		b = m.node_tree.nodes.get("Principled BSDF")
		for l in list(m.node_tree.links):  # drop the AO grime link, keep a flat colour
			if b is not None and l.to_socket.name == "Base Color":
				m.node_tree.links.remove(l)
		if slot:
			m.name = "tint_%s__%s" % (slot, m.name[4:])
	g["show_pick"](False)
	root = S["root"]
	pivots = [S["pelvis"], S["torso"], S["head"], S["wrist"]]
	for k in ("hips", "knees", "shoulders", "elbows"):
		pivots += list(S[k])
	g["set_direction"](0)
	root.rotation_euler = (0, 0, 0)
	bpy.context.view_layer.update()
	scene.render.fps = 12
	tracks = {}
	for act_name, frames in (("idle", [-1, -1]), ("walk", list(range(8)) + [0])):
		act = bpy.data.actions.new(act_name)
		for p in pivots:
			p.animation_data_create()
			p.animation_data.action = act
		for i, f in enumerate(frames):
			g["pose"](f)
			if act_name == "idle":
				S["pelvis"].location.z -= 0.01 * i  # breathing bob
			for p in pivots:
				p.keyframe_insert("rotation_euler", frame=i + 1)
			S["pelvis"].keyframe_insert("location", frame=i + 1)
		tracks[act_name] = act
	for p in pivots:  # leave the walk cycle assigned: ACTIVE_ACTIONS exports what is assigned
		p.animation_data.action = tracks["walk"]
	scene.frame_start, scene.frame_end = 1, 9
	os.makedirs(OUT, exist_ok=True)
	path = os.path.join(OUT, "colonist.glb")
	meshes = [o for o in scene.collection.all_objects if o.type == "MESH" and not o.hide_render]
	bpy.ops.object.select_all(action="DESELECT")
	for o in scene.collection.all_objects:
		if o.type == "MESH" and (max(o.dimensions) > 3.0 or len(o.data.materials) == 0):
			continue  # the render scene's shadow-catcher ground
		if o.type in ("MESH", "EMPTY"):
			o.select_set(not o.hide_get() if o.type == "MESH" else True)
	bpy.context.view_layer.objects.active = root
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
		export_apply=True, export_animations=True, export_animation_mode="ACTIVE_ACTIONS", export_force_sampling=True, export_frame_range=True,
		export_image_format="JPEG")
	print("exported", path, os.path.getsize(path) // 1024, "KB", len(meshes), "meshes")


if __name__ == "__main__":
	which = sys.argv[sys.argv.index("--asset") + 1] if "--asset" in sys.argv else "all"
	if which in ("tree", "all"):
		export_resource("tree_jungle", lambda m: 9000 if "leaf" in m else 2500, 1024, "tree_jungle")
	if which.startswith("dep_"):  # dep_<kind>: one deposit type, single atlas with baked AO
		kind = which[4:]
		export_resource(kind, lambda m: 3500, 1024, kind, single=True)
	if which == "tree_cards":
		export_tree_cards("tree_jungle", "tree_jungle_cards")
	if which in ("tree_lod", "all"):  # far-away / MultiMesh version
		export_resource("tree_jungle", lambda m: 1200 if "leaf" in m else 300, 256, "tree_jungle_lod")
	if which in ("building", "all"):
		export_building()
	if which in ("colonist", "all"):
		export_colonist()
	if which in ("copper", "all"):
		export_resource("copper", lambda m: 3500, 1024, "copper", single=True)
