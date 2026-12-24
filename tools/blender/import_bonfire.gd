@tool
extends "res://tools/blender/import_mineral.gd"
## Import step of bonfire.glb: the painted vertices of its body (see import_mineral.gd) and the flame shader.

const FLAME_MATERIAL := "emit_flame"
const FLAME_SHADER := preload("res://assets/models/buildings/flame.gdshader")


func _post_import(scene: Node) -> Object:
	super._post_import(scene)
	for instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var material := instance.mesh.surface_get_material(0)
		if material == null or material.resource_name != FLAME_MATERIAL:
			continue
		var flame := ShaderMaterial.new()
		flame.resource_name = FLAME_MATERIAL
		flame.shader = FLAME_SHADER
		instance.mesh.surface_set_material(0, flame)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene
