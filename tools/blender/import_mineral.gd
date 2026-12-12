@tool
extends EditorScenePostImport
## Godot 4.7 imports COLOR_0 but leaves vertex albedo disabled on the material.
## Apply this once at import so direct scene instances and ModelLoader agree.

func _post_import(scene: Node) -> Object:
	for instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := instance.mesh
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as StandardMaterial3D
			if material and mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
				material.vertex_color_use_as_albedo = true
	return scene
