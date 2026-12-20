class_name ForestryView
extends Node3D
## Draws what Forestry tracks: sprouts, young trees and stumps. Stop-gap art built in code until models exist;
## full-grown trees are ordinary deposits and are drawn by StopgapViews.

const TRUNK := Color(0.42, 0.28, 0.18)
const CUT_WOOD := Color(0.78, 0.60, 0.38)
const LEAF := Color(0.38, 0.78, 0.34)
const SPROUT_LEAF_R_M := 0.22
const SPROUT_H_M := 0.45
const YOUNG_TRUNK_R_M := 0.08
const YOUNG_TRUNK_H_M := 0.8
const YOUNG_CROWN_R_M := 0.45
const YOUNG_CROWN_H_M := 1.0
const STUMP_R_M := 0.28
const STUMP_H_M := 0.22
const STUMP_TOP_H_M := 0.03  # the pale cut face on top of the stump

var world: World
var terrain: TerrainView
var _nodes := {}  # Vector2i cell -> Node3D


func setup(p_world: World, p_terrain: TerrainView) -> void:
	world = p_world
	terrain = p_terrain
	name = "ForestryView"
	world.forestry.changed.connect(_refresh)
	for cell: Vector2i in world.forestry.saplings.keys() + world.forestry.stumps.keys():
		_refresh(cell)


## True if a sapling or stump is drawn at `cell` (for tests).
func shows(cell: Vector2i) -> bool:
	return _nodes.has(cell)


func _refresh(cell: Vector2i) -> void:
	if _nodes.has(cell):
		(_nodes[cell] as Node3D).queue_free()
		_nodes.erase(cell)
	var stage := world.forestry.stage(cell)
	if stage == "" and not world.forestry.stumps.has(cell):
		return
	var root := Node3D.new()
	var px := world.center_of(cell)
	root.position = Space.to_3d(px, terrain.height_at_px(px))
	match stage:
		Forestry.STAGE_SPROUT:
			_cylinder(root, LEAF, SPROUT_LEAF_R_M, 0.0, SPROUT_H_M, 0.0)
		Forestry.STAGE_YOUNG:
			_cylinder(root, TRUNK, YOUNG_TRUNK_R_M, YOUNG_TRUNK_R_M, YOUNG_TRUNK_H_M, 0.0)
			_cylinder(root, LEAF, YOUNG_CROWN_R_M, 0.0, YOUNG_CROWN_H_M, YOUNG_TRUNK_H_M)
		_:
			_cylinder(root, TRUNK, STUMP_R_M, STUMP_R_M, STUMP_H_M, 0.0)
			_cylinder(root, CUT_WOOD, STUMP_R_M, STUMP_R_M, STUMP_TOP_H_M, STUMP_H_M)
	add_child(root)
	_nodes[cell] = root


## A cylinder or cone standing with its base `base_m` above the ground.
func _cylinder(root: Node3D, color: Color, bottom_m: float, top_m: float, height_m: float, base_m: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom_m
	mesh.top_radius = top_m
	mesh.height = height_m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.y = base_m + height_m / 2.0
	root.add_child(mi)
