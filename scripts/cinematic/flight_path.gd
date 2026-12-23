@tool
class_name FlightPath
extends Path3D
## The line the pod flies in one shot, with the soft orbit ribbon it leaves behind. The Timeline
## moves `progress`; everything else is fixed for the shot.

const RIBBON_SHADER := preload("res://scripts/cinematic/ribbon.gdshader")
const RIBBON_STEPS := 200

@export_range(0.0, 1.0) var progress := 0.0  ## Share of the path flown.
@export var ribbon_tail := 40.0  ## Metres of ribbon that stay visible.
@export var ribbon_width := 0.3  ## Half the width of the glow, in metres.
@export var ribbon_energy := 0.0  ## 0 leaves the ribbon out.

var _ribbon_material: ShaderMaterial


func _ready() -> void:
	if ribbon_energy > 0.0:
		_build_ribbon()


## Where the pod is now, in world space.
func pod_position() -> Vector3:
	return global_transform * curve.sample_baked(progress * curve.get_baked_length(), true)


## Moves the head of the ribbon to the pod.
func draw_ribbon() -> void:
	if _ribbon_material == null:
		return
	_ribbon_material.set_shader_parameter("head", progress * curve.get_baked_length())
	_ribbon_material.set_shader_parameter("energy", ribbon_energy)


## A flat strip of quads along the curve. The shader turns it toward the camera.
func _build_ribbon() -> void:
	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var uvs := PackedVector2Array()
	var length := curve.get_baked_length()
	for i in RIBBON_STEPS + 1:
		var at := length * i / RIBBON_STEPS
		var ahead := curve.sample_baked(minf(at + 0.1, length), true) - curve.sample_baked(maxf(at - 0.1, 0.0), true)
		for side: float in [-1.0, 1.0]:
			points.append(curve.sample_baked(at, true))
			tangents.append(ahead.normalized())
			uvs.append(Vector2(at, side))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	_ribbon_material = ShaderMaterial.new()
	_ribbon_material.shader = RIBBON_SHADER
	_ribbon_material.set_shader_parameter("tail", ribbon_tail)
	_ribbon_material.set_shader_parameter("width", ribbon_width)
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = mesh
	ribbon.material_override = _ribbon_material
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon)
