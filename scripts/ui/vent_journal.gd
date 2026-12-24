class_name VentJournal
## The Colony log's vents page (#242): one line for every vent that has been seen.

const EMPTY_TEXT := "No vents found yet. They steam on the highlands, far from the crash site."


## "Vent 1: North-east of the pod, 40 cells (tapped)" per seen vent, nearest first.
static func lines(world: World) -> Array[String]:
	var seen := world.vents.mapped_cells()
	var pod := world.gen.spawn_cell
	seen.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - pod).length_squared() < Vector2(b - pod).length_squared())
	var out: Array[String] = []
	for anchor in seen:
		var away := Vector2(anchor - pod)
		var step := posmod(roundi(away.angle() / (TAU / WorldGen.COMPASS.size())), WorldGen.COMPASS.size())
		var tapped := world.building_at(anchor) is GeothermalTap
		out.append("Vent %d: %s of the pod, %d cells (%s)" % [out.size() + 1, WorldGen.COMPASS[step],
			roundi(away.length()), "tapped" if tapped else "open"])
	return out
