class_name DroneRangeView
extends Node
## While Z has the zone overlay on, paints every drone hub's range on the ground and tints the
## buildings the drones reach, the hubs more strongly. Reads the logic, never changes it.

const HUB_A := 0.35  # tint strength on a hub
const REACHED_A := 0.16  # tint strength on a building inside some hub's range

var _world: World
var _terrain: TerrainView
var _models: Dictionary  # Building -> Node3D, owned by StopgapViews
var _hub_mat := _tint()
var _reached_mat := _tint()
var _dirty := true  # buildings changed since the last paint
var _shown := false  # models carry a tint


func setup(world: World, terrain: TerrainView, models: Dictionary) -> void:
	name = "DroneRangeView"
	_world = world
	_terrain = terrain
	_models = models
	world.building_placed.connect(_mark_dirty)
	world.building_removed.connect(_mark_dirty)
	world.building_upgraded.connect(_mark_dirty)


func _mark_dirty(_b: Building) -> void:
	_dirty = true


## Repaints on the next frame; called when a machine's model node was replaced (LOD tier swap) and lost its overlay.
func refresh() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	var fade := _terrain.range_overlay
	if fade == 0.0:
		if _shown:
			_clear()
		return
	_hub_mat.albedo_color.a = HUB_A * fade
	_reached_mat.albedo_color.a = REACHED_A * fade
	if _dirty or not _shown:
		_apply()


func _apply() -> void:
	var hubs: Array[DroneHub] = []
	var cells: Array[Vector2i] = []
	for b: Building in _world.buildings.values():
		if b is DroneHub:
			hubs.append(b)
			cells.append(b.cell)
	_terrain.set_hub_ranges(cells)
	for b: Building in _models:
		var mat: Material = null
		if b is DroneHub:
			mat = _hub_mat
		elif hubs.any(func(h: DroneHub) -> bool: return h.in_range(b)):
			mat = _reached_mat
		_overlay(_models[b], mat)
	_dirty = false
	_shown = true


func _clear() -> void:
	for m: Node3D in _models.values():
		_overlay(m, null)
	_shown = false


func _overlay(model: Node3D, mat: Material) -> void:
	for mi in ModelLoader.mesh_instances(model):
		mi.material_overlay = mat


static func _tint() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(TerrainView.RANGE_COLOR, 0.0)
	return mat
