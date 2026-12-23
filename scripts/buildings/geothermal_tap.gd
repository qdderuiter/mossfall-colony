class_name GeothermalTap
extends Building
## Stands on a vent (Vents) and makes the same power day and night in any weather: `power_make` on its
## Buildings row. Stop-gap model until #335.

const HULL := Color(0.86, 0.84, 0.76)
const FRAME := Color(0.22, 0.23, 0.28)
const PIPE := Color(0.62, 0.64, 0.68)
const ACCENT := Color(0.93, 0.48, 0.18)


func power_output() -> float:
	return float(Buildings.def(id).power_make)


func info_text() -> String:
	return "Geothermal tap: %d power, day and night" % roundi(power_output())


## A 2x2 cell (2.9 m) well head: a base slab, a domed drum with a glowing band, four pipes and a chimney.
func stopgap_model() -> Node3D:
	var root := Node3D.new()
	_part(root, _box(Vector3(2.6, 0.24, 2.6)), FRAME, Vector3(0, 0.12, 0))
	_part(root, _cylinder(0.85, 0.9), HULL, Vector3(0, 0.69, 0))
	_part(root, _cylinder(0.9, 0.14), ACCENT, Vector3(0, 0.78, 0), true)
	_part(root, _cylinder(0.55, 0.35), HULL, Vector3(0, 1.3, 0))
	_part(root, _cylinder(0.2, 0.8), FRAME, Vector3(0, 1.8, 0))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_part(root, _cylinder(0.16, 0.7), PIPE, Vector3(corner.x * 0.95, 0.55, corner.y * 0.95))
	return root


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14  # low-poly like the other stop-gap shapes
	mesh.rings = 1
	return mesh
