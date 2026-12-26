class_name CableGlow
extends RefCounted
## Lights up the models of the buildings a cable would join, over whatever overlay they had, and puts that back.

const ALPHA := 0.65

static var _mat := _material()

var _was := {}  # MeshInstance3D -> the overlay it had


## Lights exactly `models`. Call every frame: a model may be swapped or tinted again at any time.
func light(models: Array[Node3D]) -> void:
	var meshes: Array[MeshInstance3D] = []
	for m in models:
		meshes.append_array(ModelLoader.mesh_instances(m))
	for mi: Variant in _was.keys():
		if is_instance_valid(mi) and mi in meshes:
			continue
		if is_instance_valid(mi) and mi.material_overlay == _mat:
			mi.material_overlay = _was[mi]
		_was.erase(mi)
	for mi in meshes:
		if mi.material_overlay != _mat:
			_was[mi] = mi.material_overlay
			mi.material_overlay = _mat


static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(BuildGhost.VALID, ALPHA)
	return mat
