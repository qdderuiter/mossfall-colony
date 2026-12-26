extends "stub_part.gd"

const WORLD_PART := {"key": "test_late", "setup": [World.Setup.ON_WORKER, 0],
	"tick": [World.Tick.EVERYWHERE, 0, World.Clock.REAL],
	"phase": World.Phase.AFTER_BUILDINGS, "order": 0, "default": {},
	"shape": {"n": SnapshotShape.NUMBER}}
const LATE_PART := preload("late_part.gd")


static func of(p_world: World) -> LATE_PART:
	return p_world.part("test_late")
