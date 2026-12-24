class_name VentView
extends Node3D
## Draws the vents of Vents: a hot crack through basalt slabs, gently steaming. Hidden under a building (the tap).

const MODEL := "res://assets/models/deposits/geothermal_vent.glb"  # made by tools/blender/vent_model.py
const STEAM_NODE := "emit_steam"  # empty node in the model where the steam starts
const STEAM_RADIUS_M := 0.55  # spreads the puffs along the crack
const STEAM_PUFFS := 16

var world: World
var terrain: TerrainView
var _nodes := {}  # Vector2i anchor -> Node3D


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "VentView"
	for anchor: Vector2i in world.vents.spots:
		var px := world.center_of(anchor) + Vector2.ONE * (Vents.SIZE_CELLS - 1) * World.TILE / 2.0
		var root := ModelLoader.instance(MODEL)  # every vent shares the imported mesh and materials
		root.position = Space.to_3d(px, terrain.height_at_px(px))
		add_child(root)
		root.find_child(STEAM_NODE, true, false).add_child(SteamPuffs.make(STEAM_RADIUS_M, STEAM_PUFFS))
		_nodes[anchor] = root
	_refresh_all()
	world.vents.changed.connect(_refresh_all)
	world.building_placed.connect(func(_b: Building) -> void: _refresh_all())
	world.building_removed.connect(func(_b: Building) -> void: _refresh_all())


## True if the vent at `anchor` is drawn (for tests).
func shows(anchor: Vector2i) -> bool:
	return _nodes.has(anchor) and (_nodes[anchor] as Node3D).visible


func _refresh_all() -> void:
	for anchor: Vector2i in _nodes:
		var covered := Vents.cells_of(anchor).any(func(c: Vector2i) -> bool: return world.building_at(c) != null)
		(_nodes[anchor] as Node3D).visible = world.vents.is_vent(anchor) and not covered
