class_name HotSpring
extends Decor
## A warm pool built near a vent. Settlers close by get a mood thought (see Mood) and players can sit in it
## (see Decor.SEAT_ANCHORS). Also comforts nearby homes like other decor. Its lantern lights after dark.

const WARM_REACH_CELLS := 3  # settlers this close to the pool (square distance from its footprint) are warmed
const VENT_REACH_CELLS := 4  # the pool may stand at most this far from a vent
const NO_VENT_HINT := "Place it near a vent"

const STEAM_RADIUS_M := 1.1  # inside the rim of the 1.55 m pool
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


## Stone and water only: the model has no paint_ accent to recolour.
func can_paint() -> bool:
	return false


func lamp_material() -> String:
	return Decor.LAMP_MATERIAL


func make_steam() -> CPUParticles3D:
	return SteamPuffs.make(STEAM_RADIUS_M, STEAM_PUFFS)
