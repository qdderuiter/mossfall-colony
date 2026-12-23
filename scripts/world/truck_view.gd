class_name TruckView
extends Node3D
## Draws the haul trucks (#198), one per route, with the #325 model; its front is +Z. The cargo on the bed shows only
## while something is aboard.

const TURN_RATE := 10.0  # how quickly the body follows its heading, per game second
const MODEL := "res://assets/models/vehicles/truck.glb"
const WHEEL_RADIUS_M := 0.21  # as built in tools/blender/vehicle_models.py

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
	var root := ModelLoader.instance(MODEL)
	root.name = "Truck"
	root.rotation.y = _yaw(truck)
	add_child(root)
	var wheels: Array[Node3D] = []
	wheels.assign(root.find_children("anim_wheel_*", "Node3D", true, false))
	return {"node": root, "wheels": wheels, "crates": root.find_child("cargo", true, false), "last": truck.global_position}
