class_name CableView
extends Node3D
## Draws the power links: a sagging wire between poles that reach each other and to the buildings they power, ground
## cable, and a junction post where cable ends, branches or meets a building. Everything is rebuilt once after
## buildings change. Between changes nothing runs per wire: the pulse of the lenses is in their shader.

const WIRE_MODEL := "res://assets/models/buildings/power_cable.glb"  # one metre along +Z
const RUN_MODEL := "res://assets/models/buildings/power_run.glb"  # one metre along +Z, coupler at the far end
const POST_MODEL := "res://assets/models/buildings/power_junction.glb"  # ports along X
const LENS_SHADER := preload("res://scripts/world/cable_lens.gdshader")
const LENS_MATERIAL := "emit_status"
const POLE_TOP_M := 2.88  # height of the pole's upper collar, where wires are tied
const ROOF_MIN_M := 1.0  # wire height on a building that has no model to measure
const GROUND_LIFT_M := 0.05  # the cable's radius, so it lies on the ground
const PORT_HEIGHT_M := 0.40  # the post's ports (building_models.py)
const PORT_OUT_M := 0.26  # from the post's middle to the mouth of a port
const INTO_BUILDING_M := 0.25  # how far a cable runs on past the cell edge, so it meets the model
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var posts := {}  # cell of each junction post -> true while its network has a power source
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
	_runs = _batch(_mesh_of(RUN_MODEL))
	_posts = _batch(_post_mesh(), true)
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
	var post_at: Array[Transform3D] = []
	for b: Building in world.buildings.values():
		if b is Cable:
			_add_cable(b, runs, post_at)
	_fill(_runs, runs)
	_fill(_posts, post_at)
	var powered: Array = posts.values()
	for i in powered.size():
		_posts.set_instance_custom_data(i, Color(1.0 if powered[i] else 0.0, 0.0, 0.0))


## Half a cell of cable towards every neighbour it joins, and a post unless the cable just passes through.
func _add_cable(b: Building, runs: Array[Transform3D], post_at: Array[Transform3D]) -> void:
	var joined := SIDES.filter(func(side: Vector2i) -> bool: return world.building_at(b.cell + side) != null)
	var passes := joined.size() == 2 and joined.all(func(side: Vector2i) -> bool: return world.building_at(b.cell + side) is Cable)
	var middle := _ground(b.global_position)
	if not passes:
		posts[b.cell] = world.power.is_linked(b)
		var sideways: bool = joined.is_empty() or joined[0].x != 0
		post_at.append(Transform3D(Basis(Vector3.UP, 0.0 if sideways else PI / 2.0), middle))
	for side: Vector2i in joined:
		var out := Vector3(side.x, 0.0, side.y)
		var edge := _ground(b.global_position + Vector2(side) * World.TILE / 2.0)
		var from := middle + Vector3.UP * GROUND_LIFT_M if passes else middle + out * PORT_OUT_M + Vector3.UP * PORT_HEIGHT_M
		if world.building_at(b.cell + side) is Cable:
			runs.append(_between(from, edge + Vector3.UP * GROUND_LIFT_M))
		else:
			runs.append(_between(from, edge + out * INTO_BUILDING_M + Vector3.UP * PORT_HEIGHT_M))


func _ground(px: Vector2) -> Vector3:
	return Space.to_3d(px, terrain.height_at_px(px))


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


## The junction with its lens on the pulsing shader (a copy: the build ghost and menu icon keep the plain model).
static func _post_mesh() -> Mesh:
	var mesh := _mesh_of(POST_MODEL).duplicate() as ArrayMesh
	var lens := ShaderMaterial.new()
	lens.shader = LENS_SHADER
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name == LENS_MATERIAL:
			mesh.surface_set_material(i, lens)
	return mesh
