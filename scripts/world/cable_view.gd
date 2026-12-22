class_name CableView
extends Node3D
## Draws the power links: a sagging wire between poles that reach each other and to the buildings they power, and
## ground cable lying flat, curved at corners, with a small plug where it meets a building or ends. Everything is rebuilt once after
## buildings change. Between changes nothing runs per wire: the light on cables and plugs is in their shaders.

const WIRE_MODEL := "res://assets/models/buildings/power_cable.glb"  # one metre along +Z
const RUN_SHADER := preload("res://scripts/world/cable_run.gdshader")
const LENS_SHADER := preload("res://scripts/world/cable_lens.gdshader")
const POLE_TOP_M := 2.88  # height of the pole's upper collar, where wires are tied
const ROOF_MIN_M := 1.0  # wire height on a building that has no model to measure
const GROUND_LIFT_M := 0.035  # half sunk, so grass hides part of the cable
const CABLE_RADIUS_M := 0.055
const CURVE_STEPS := 4  # straight pieces in a corner
const PLUG_RADIUS_M := 0.11
const PLUG_HEIGHT_M := 0.12
const INTO_BUILDING_M := 0.25  # how far a cable runs on past the cell edge, so it meets the model
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var posts := {}  # cell of each cable with a plug -> true while its network has a power source
var run_powered: Array[bool] = []  # per ground piece; kept because headless cannot read a MultiMesh back
var world: World
var terrain: TerrainView
var _wires: MultiMesh
var _runs: MultiMesh
var _posts: MultiMesh
var _dirty := true


func setup(p_world: World, p_terrain: TerrainView) -> void:
	name = "CableView"
	world = p_world
	terrain = p_terrain
	_wires = _batch(_mesh_of(WIRE_MODEL))
	_runs = _batch(_run_mesh(), true)
	_posts = _batch(_plug_mesh(), true)
	(get_child(0) as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # a thin wire's shadow breaks into dots
	for changed: Signal in [world.building_placed, world.building_removed, world.building_upgraded]:
		changed.connect(func(_b: Building) -> void: _dirty = true)


func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		rebuild()


## Pairs [a, b] of buildings joined by an overhead wire. Of poles (and the pod) that all reach each other only the
## short links get a wire, and a building hangs on its nearest pole, so a dense base does not become a web.
static func wire_pairs(p_world: World) -> Array[Array]:
	var out: Array[Array] = []
	var hubs: Array[Building] = []
	for b: Building in p_world.buildings.values():
		if Buildings.power_link_of(b.id) > 0:
			hubs.append(b)
	for i in hubs.size():
		for j in range(i + 1, hubs.size()):
			if PowerGrid.connects(hubs[i], hubs[j]) and not _has_shorter_way(hubs[i], hubs[j], hubs):
				out.append([hubs[i], hubs[j]])
	for b: Building in p_world.buildings.values():
		if b in hubs or not (b.power_use() > 0.0 or b.is_power_source()):
			continue
		var nearest: Building = null
		for hub in hubs:
			if hub is PowerPole and PowerGrid.connects(hub, b) and (nearest == null or _apart(hub, b) < _apart(nearest, b)):
				nearest = hub
		if nearest != null:
			out.append([nearest, b])
	return out


static func _has_shorter_way(a: Building, b: Building, hubs: Array[Building]) -> bool:
	return hubs.any(func(via: Building) -> bool:
		return via != a and via != b and maxf(_apart(a, via), _apart(via, b)) < _apart(a, b) \
			and PowerGrid.connects(a, via) and PowerGrid.connects(via, b))


static func _apart(a: Building, b: Building) -> float:
	return a.global_position.distance_to(b.global_position)


func rebuild() -> void:
	var wires: Array[Transform3D] = []
	for pair in wire_pairs(world):
		wires.append(_between(_wire_end(pair[0]), _wire_end(pair[1])))
	_fill(_wires, wires)
	posts.clear()
	var runs: Array[Transform3D] = []
	run_powered.clear()
	var plugs: Array[Transform3D] = []
	var plug_powered: Array[bool] = []
	for b: Building in world.buildings.values():
		if not b is Cable:
			continue
		var powered := world.power.is_linked(b)
		var plugs_before := plugs.size()
		_add_cable(b, runs, plugs)
		if plugs.size() > plugs_before:
			posts[b.cell] = powered
		while run_powered.size() < runs.size():
			run_powered.append(powered)
		while plug_powered.size() < plugs.size():
			plug_powered.append(powered)
	_fill(_runs, runs)
	_fill(_posts, plugs)
	_set_powered(_runs, run_powered)
	_set_powered(_posts, plug_powered)


## Cable towards every neighbour it joins, a curve where it turns a corner, and a plug where it meets a building
## or ends.
func _add_cable(b: Building, runs: Array[Transform3D], plugs: Array[Transform3D]) -> void:
	var joined := SIDES.filter(func(side: Vector2i) -> bool: return world.building_at(b.cell + side) != null)
	var half := World.TILE / 2.0
	var middle := b.global_position
	var cables := joined.filter(func(side: Vector2i) -> bool: return world.building_at(b.cell + side) is Cable)
	if cables.size() == 2 and joined.size() == 2 and joined[0] != -joined[1]:
		var from := _low(middle + Vector2(joined[0]) * half)
		for step in range(1, CURVE_STEPS + 1):
			# a quadratic Bezier from one cell edge to the other, pulled towards the middle
			var t := float(step) / CURVE_STEPS
			var px := (middle + Vector2(joined[0]) * half).lerp(middle, t).lerp(middle.lerp(middle + Vector2(joined[1]) * half, t), t)
			var to := _low(px)
			runs.append(_between(from, to))
			from = to
		return
	for side: Vector2i in joined:
		var edge := middle + Vector2(side) * half
		var end := _low(edge)
		if not world.building_at(b.cell + side) is Cable:
			plugs.append(Transform3D(Basis(), _ground(edge) + Vector3.UP * PLUG_HEIGHT_M / 2.0))
			end += Vector3(side.x, 0.0, side.y) * INTO_BUILDING_M
		runs.append(_between(_low(middle), end))
	if joined.size() < 2 and cables.size() == joined.size():  # a loose end, joined to nothing on one side
		plugs.append(Transform3D(Basis(), _ground(middle) + Vector3.UP * PLUG_HEIGHT_M / 2.0))


func _ground(px: Vector2) -> Vector3:
	return Space.to_3d(px, terrain.height_at_px(px))


func _low(px: Vector2) -> Vector3:
	return _ground(px) + Vector3.UP * GROUND_LIFT_M


static func _set_powered(batch: MultiMesh, powered: Array[bool]) -> void:
	for i in powered.size():
		batch.set_instance_custom_data(i, Color(1.0 if powered[i] else 0.0, 0.0, 0.0))


func _wire_end(b: Building) -> Vector3:
	var height := POLE_TOP_M if b is PowerPole else maxf(StatusLamps.model_bounds(b.id, b.rot).end.y, ROOF_MIN_M)
	return _ground(b.global_position) + Vector3.UP * height


## Places a model of one metre along +Z so that it runs from `a` to `b`, keeping its thickness.
static func _between(a: Vector3, b: Vector3) -> Transform3D:
	var along := b - a
	var right := Vector3.UP.cross(along).normalized()
	return Transform3D(Basis(right, along.cross(right).normalized(), along), a)


static func _fill(batch: MultiMesh, at: Array[Transform3D]) -> void:
	batch.instance_count = at.size()
	for i in at.size():
		batch.set_instance_transform(i, at[i])


func _batch(mesh: Mesh, custom_data := false) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = custom_data
	batch.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	add_child(node)
	return batch


static func _mesh_of(path: String) -> Mesh:
	var model := ModelLoader.instance(path)
	var mesh := ModelLoader.mesh_instances(model)[0].mesh
	model.free()
	return mesh


## A straight tube one metre along +Z. Not the pole wire's model: that one has a sag built in and would dip underground.
static func _run_mesh() -> Mesh:
	var tube := CylinderMesh.new()
	tube.top_radius = CABLE_RADIUS_M
	tube.bottom_radius = CABLE_RADIUS_M
	tube.height = 1.0
	tube.radial_segments = 6
	tube.rings = 1
	var tool := SurfaceTool.new()
	# a CylinderMesh stands along Y around its middle: tip it over and move its near end to the origin
	tool.append_from(tube, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, 0.0, 0.5)))
	var mesh := tool.commit()
	var material := ShaderMaterial.new()
	material.shader = RUN_SHADER
	mesh.surface_set_material(0, material)
	return mesh


## A low six-sided plug that glows and pulses like the status lamp it replaces.
static func _plug_mesh() -> Mesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = PLUG_RADIUS_M
	mesh.bottom_radius = PLUG_RADIUS_M
	mesh.height = PLUG_HEIGHT_M
	mesh.radial_segments = 6
	mesh.rings = 1
	var lens := ShaderMaterial.new()
	lens.shader = LENS_SHADER
	mesh.material = lens
	return mesh
