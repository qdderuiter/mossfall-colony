class_name TruckView
extends Node3D
## Draws the haul trucks (#198), one per route. The model is an original placeholder built from boxes until the Codex
## one (#326) exists; its front is +Z. The crates on the bed show only while something is aboard.

const TURN_RATE := 10.0  # how quickly the body follows its heading, per game second
const WHEEL_RADIUS_M := 0.17
const WHEEL_WIDTH_M := 0.14
const WHEEL_X_M := 0.40
const WHEEL_Z_M: Array[float] = [-0.58, -0.16, 0.56]  # axles, back to front
const HULL := Color(0.90, 0.87, 0.79)
const FRAME := Color(0.20, 0.21, 0.24)
const TRIM := Color(0.93, 0.52, 0.20)
const GLASS := Color(0.20, 0.42, 0.52)
const LIGHT := Color(1.0, 0.92, 0.70)

var terrain: TerrainView
var _shown := {}  # Truck -> {node, wheels, crates, last: px where it was drawn}


func setup(p_terrain: TerrainView) -> void:
	name = "TruckView"
	terrain = p_terrain


func _process(delta: float) -> void:
	for truck in _shown.keys():  # untyped: a freed truck can't be assigned to a typed variable
		if not is_instance_valid(truck):
			(_shown[truck].node as Node3D).queue_free()
			_shown.erase(truck)
	for truck: Truck in get_tree().get_nodes_in_group("trucks"):
		if not _shown.has(truck):
			_shown[truck] = _make_truck(truck)
		_sync(truck, _shown[truck], delta)


func _sync(truck: Truck, shown: Dictionary, delta: float) -> void:
	var node: Node3D = shown.node
	var at := truck.global_position
	node.position = Space.to_3d(at, terrain.height_at_px(at))
	node.rotation.y = lerp_angle(node.rotation.y, _yaw(truck), minf(GameClock.scaled(delta) * TURN_RATE, 1.0))
	var turn := at.distance_to(shown.last) * Space.PX_TO_M / WHEEL_RADIUS_M  # rolls without slipping
	shown.last = at
	for wheel: Node3D in shown.wheels:
		wheel.rotate_x(turn)
	(shown.crates as Node3D).visible = truck.loaded


## Map x is world x and map y is world z, so a heading of (0, 1) is the model's own +Z.
static func _yaw(truck: Truck) -> float:
	return atan2(truck.facing.x, truck.facing.y)


func _make_truck(truck: Truck) -> Dictionary:
	var root := Node3D.new()
	root.name = "Truck"
	root.rotation.y = _yaw(truck)
	add_child(root)
	_box(root, Vector3(0.66, 0.12, 1.70), FRAME, Vector3(0, 0.28, 0))
	_box(root, Vector3(0.84, 0.62, 0.50), HULL, Vector3(0, 0.66, 0.56))
	_box(root, Vector3(0.76, 0.24, 0.06), GLASS, Vector3(0, 0.78, 0.81))
	_box(root, Vector3(0.88, 0.07, 0.54), TRIM, Vector3(0, 1.00, 0.56))
	_box(root, Vector3(0.88, 0.10, 0.08), FRAME, Vector3(0, 0.36, 0.84))
	for x: float in [-0.30, 0.30]:
		_box(root, Vector3(0.14, 0.09, 0.05), LIGHT, Vector3(x, 0.48, 0.82))
	_box(root, Vector3(0.90, 0.08, 1.12), TRIM, Vector3(0, 0.38, -0.30))
	for x: float in [-0.43, 0.43]:  # low side boards
		_box(root, Vector3(0.05, 0.16, 1.12), HULL, Vector3(x, 0.50, -0.30))
	var crates := Node3D.new()
	crates.name = "Crates"
	root.add_child(crates)
	_box(crates, Vector3(0.38, 0.36, 0.46), GLASS, Vector3(-0.20, 0.60, -0.02))
	_box(crates, Vector3(0.38, 0.30, 0.46), HULL, Vector3(0.20, 0.57, -0.02))
	_box(crates, Vector3(0.72, 0.42, 0.46), TRIM, Vector3(0, 0.63, -0.56))
	var wheels: Array[Node3D] = []
	for z in WHEEL_Z_M:
		for x: float in [-WHEEL_X_M, WHEEL_X_M]:
			wheels.append(_wheel(root, Vector3(x, WHEEL_RADIUS_M, z)))
	return {"node": root, "wheels": wheels, "crates": crates, "last": truck.global_position}


## A wheel on an axle node that turns round X; the cylinder in it lies on its side. The hub bar shows the turning.
func _wheel(root: Node3D, at: Vector3) -> Node3D:
	var axle := Node3D.new()
	axle.position = at
	root.add_child(axle)
	var tyre := CylinderMesh.new()
	tyre.top_radius = WHEEL_RADIUS_M
	tyre.bottom_radius = WHEEL_RADIUS_M
	tyre.height = WHEEL_WIDTH_M
	tyre.radial_segments = 16
	_piece(axle, tyre, FRAME, Vector3.ZERO).rotation.z = PI / 2.0
	_box(axle, Vector3(WHEEL_WIDTH_M + 0.02, WHEEL_RADIUS_M, 0.05), HULL, Vector3.ZERO)
	return axle


func _box(root: Node3D, size: Vector3, color: Color, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_piece(root, mesh, color, at)


func _piece(root: Node3D, mesh: PrimitiveMesh, color: Color, at: Vector3) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = at
	root.add_child(piece)
	return piece
