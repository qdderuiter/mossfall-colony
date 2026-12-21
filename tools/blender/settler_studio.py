"""Build the game GLBs and an editable studio lineup from the same Blender geometry.

blender -b -P tools/blender/settler_studio.py -- /absolute/path/colonists.blend
"""
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from export_glb import SETTLERS, export_colonist
from colonist_motion import CYCLES, FPS

SPACING = 1.24
HEIGHT = 1.14
WIDTH = 5.2


def _studio_material(material):
	"""Use the exported paint layer and add close-up fabric grain in Cycles."""
	tree = material.node_tree
	shader = tree.nodes["Principled BSDF"]
	material.diffuse_color = shader.inputs["Base Color"].default_value
	paint = tree.nodes.new("ShaderNodeVertexColor")
	paint.layer_name = "paint"
	paint.location = (-840, 270)
	mix = tree.nodes.new("ShaderNodeMixRGB")
	mix.blend_type = "MULTIPLY"
	mix.inputs[0].default_value = .7
	mix.inputs[1].default_value = shader.inputs["Base Color"].default_value
	mix.location = (-540, 270)
	tree.links.new(paint.outputs["Color"], mix.inputs[2])
	tree.links.new(mix.outputs[0], shader.inputs["Base Color"])
	if material.name in ("skin", "warm_ochre", "muzzle"):
		shader.inputs["Subsurface Weight"].default_value = .12
		shader.inputs["Subsurface Scale"].default_value = .009
	if material.name.startswith(("denim", "linen", "slate", "leather", "graphite", "ivory")):
		noise = tree.nodes.new("ShaderNodeTexNoise")
		noise.location = (-840, -90)
		noise.inputs["Scale"].default_value = 320
		bump = tree.nodes.new("ShaderNodeBump")
		bump.location = (-480, -90)
		bump.inputs["Strength"].default_value = .28
		bump.inputs["Distance"].default_value = .001
		tree.links.new(noise.outputs["Fac"], bump.inputs["Height"])
		tree.links.new(bump.outputs["Normal"], shader.inputs["Normal"])
		shader.inputs["Roughness"].default_value = .78


def _worker(species, folder):
	export_colonist(species)
	collection = bpy.data.collections.new(species)
	materials = set()
	for obj in bpy.context.scene.objects:
		collection.objects.link(obj)
		if obj.type == "ARMATURE":
			obj.show_in_front = False
			obj.animation_data.nla_tracks["idle"].mute = False
			obj.hide_set(True)
		if obj.type == "MESH":
			for mat in obj.data.materials:
				if mat and mat not in materials:
					materials.add(mat)
					_studio_material(mat)
	path = folder / (species + ".blend")
	bpy.data.libraries.write(str(path), {collection})
	return path


def _stage(scene):
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 10
	scene.cycles.use_denoising = True
	scene.render.resolution_x = 1920
	scene.render.resolution_y = 1080
	scene.render.resolution_percentage = 100
	scene.render.fps = FPS
	scene.frame_start, scene.frame_end = 0, CYCLES["idle"]
	scene.frame_set(0)
	scene.world = bpy.data.worlds.new("Soft grey")
	scene.world.color = (.39, .42, .47)
	bpy.ops.mesh.primitive_plane_add(size=200)
	floor = bpy.context.object
	floor.name = "Studio floor"
	mat = bpy.data.materials.new("Warm grey")
	mat.diffuse_color = (.47, .46, .45, 1)
	floor.data.materials.append(mat)
	target = Vector((0, 0, HEIGHT))
	for location, power, size, tint in [
		((-4, -4, 5), 620, 4, (1, .84, .71)), ((4, -3, 3), 365, 3, (.75, .86, 1)),
		((1, 3, 5), 830, 3, (1, .94, .85))]:
		bpy.ops.object.light_add(type="AREA", location=location)
		light = bpy.context.object
		light.rotation_euler = (target-light.location).to_track_quat("-Z", "Y").to_euler()
		light.data.energy, light.data.size, light.data.color = power, size, tint
	bpy.ops.object.camera_add(location=(0, -9, 2.45))
	scene.camera = bpy.context.object
	scene.camera.rotation_euler = (target-scene.camera.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera.data.type = "ORTHO"
	scene.camera.data.ortho_scale = WIDTH
	for area in bpy.context.screen.areas:
		if area.type == "VIEW_3D":
			space = area.spaces.active
			space.region_3d.view_perspective = "CAMERA"
			space.overlay.show_overlays = False
			space.shading.color_type = "MATERIAL"


def build(output):
	with TemporaryDirectory() as temp:
		paths = [_worker(name, Path(temp)) for name in SETTLERS]
		bpy.ops.wm.read_factory_settings(use_empty=True)
		scene = bpy.context.scene
		for i, path in enumerate(paths):
			with bpy.data.libraries.load(str(path), link=False) as (source, dest):
				dest.collections = source.collections
			collection = dest.collections[0]
			scene.collection.children.link(collection)
			root = next(obj for obj in collection.objects if not obj.parent)
			root.location.x = SPACING*(i-(len(paths)-1)/2)
			root.rotation_euler.z = .31 if i < 2 else -.31
		_stage(scene)
		scene.render.filepath = "//"+output.with_suffix(".png").name
		bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True)
		bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
	build(Path(sys.argv[sys.argv.index("--")+1]).resolve())
