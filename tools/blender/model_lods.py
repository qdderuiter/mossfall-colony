"""Build screen-size LODs from the shipped near meshes, including their baked UVs."""
import os

import bpy

# Fraction of the near triangles to retain. Thin fronds need a gentler reduction.
RATIOS = {
	"trees": {"tree_jungle": .32, "tree_golden": .32, "tree_palm": .55},
	"deposits": {"plant_0": .55, "plant_1": .55, "plant_2": .55, "rock": .72},
	"buildings": {"refinery": .38, "grow_dome": .42, "silo": .38},
}
SMALL_PART_TRIANGLES = 48  # Leave thin struts and bolts intact.
SEAM_TOLERANCE = .00001  # metres, for glTF vertices split at UV and normal seams


# Never simplify or join these: the liquid sits only 0.015 m above the closed vat top.
VAT_PARTS = ("vat", "vat_liquid")


def _simplify(obj, ratio):
	if obj.name in VAT_PARTS or obj.name == "cap":
		return
	material = obj.active_material
	if material.name.startswith(("foliage", "emit_")) or len(obj.data.polygons) <= SMALL_PART_TRIANGLES:
		return
	bpy.context.view_layer.objects.active = obj
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.mesh.remove_doubles(threshold=SEAM_TOLERANCE)
	bpy.ops.object.mode_set(mode="OBJECT")
	modifier = obj.modifiers.new("Far", "DECIMATE")
	modifier.ratio = ratio
	bpy.ops.object.modifier_apply(modifier=modifier.name)


def _batch_static(meshes, name):
	# A single mesh batches matching materials. Keep moving children in pivot space.
	static = [obj for obj in meshes if obj.parent is None and obj.name not in VAT_PARTS]
	bpy.ops.object.select_all(action="DESELECT")
	for obj in static:
		obj.select_set(True)
	root = static[0]
	bpy.context.view_layer.objects.active = root
	bpy.ops.object.join()
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	root.name = name + "_static"


def export_lod(directory, category, name):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	source = os.path.join(directory, category, name + ".glb")
	bpy.ops.import_scene.gltf(filepath=source)
	# Some sprite bakes contain a second, unused scene with the Blender startup cube.
	scene = bpy.context.scene
	if category in ("trees", "deposits") and "Cube" in scene.objects:
		bpy.data.objects.remove(scene.objects["Cube"], do_unlink=True)
	meshes = [obj for obj in scene.objects if obj.type == "MESH"]
	for obj in meshes:
		_simplify(obj, RATIOS[category][name])
	if category == "buildings":
		_batch_static(meshes, name)
	bpy.ops.export_scene.gltf(filepath=source.replace(".glb", "_lod.glb"), use_active_scene=True,
		export_format="GLB", export_image_format="AUTO", export_extras=True, export_yup=True)
