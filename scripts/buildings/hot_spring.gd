class_name HotSpring
extends Decor
## A warm pool built near a vent. Settlers close by get a mood thought (see Mood) and players can sit in it
## (see Decor.SEAT_ANCHORS). Also comforts nearby homes like other decor. Stop-gap model until #335.

const WARM_REACH_CELLS := 3  # settlers this close to the pool (square distance from its footprint) are warmed
const VENT_REACH_CELLS := 4  # the pool may stand at most this far from a vent
const NO_VENT_HINT := "Place it near a vent"

const STONE := Color(0.56, 0.55, 0.62)
const WATER := Color(0.36, 0.82, 0.86)
const RIM_STONES := 16
const RIM_RADIUS_M := 1.85  # a 3x3 pool is 4.4 m across
const WATER_RADIUS_M := 1.8
const WATER_TOP_M := 0.1
const STEAM_PUFFS := 22


## Is `cell` within WARM_REACH_CELLS of a standing hot spring?
static func warms(p_world: World, cell: Vector2i) -> bool:
	return p_world.buildings.values().any(func(b: Building) -> bool:
		if not b is HotSpring:
			return false
		var last: Vector2i = b.cell + b.size - Vector2i.ONE
		var gap: Vector2i = cell - cell.clamp(b.cell, last)
		return maxi(absi(gap.x), absi(gap.y)) <= WARM_REACH_CELLS)


func info_text() -> String:
	return "Hot spring: warms settlers within %d cells, sit to relax" % WARM_REACH_CELLS


func stopgap_model() -> Node3D:
	var root := Node3D.new()
	var water := CylinderMesh.new()
	water.top_radius = WATER_RADIUS_M
	water.bottom_radius = WATER_RADIUS_M
	water.height = WATER_TOP_M
	water.radial_segments = 24
	water.rings = 1
	_part(root, water, WATER, Vector3(0, WATER_TOP_M / 2.0, 0))
	for i in RIM_STONES:
		var angle := TAU * i / RIM_STONES
		var stone := _box(Vector3(0.62, 0.3 + 0.08 * (i % 3), 0.42))
		var at := Vector3(cos(angle) * RIM_RADIUS_M, 0.14, sin(angle) * RIM_RADIUS_M)
		_part(root, stone, STONE, at).rotation.y = PI / 2.0 - angle
	var steam := Steam.make(WATER_RADIUS_M * 0.7, STEAM_PUFFS)
	steam.position.y = WATER_TOP_M
	root.add_child(steam)
	return root
