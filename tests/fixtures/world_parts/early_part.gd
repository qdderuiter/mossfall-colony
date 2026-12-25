extends "stub_part.gd"

const WORLD_PART := {"key": "test_early", "setup": [World.Setup.BEFORE_MAP, 0],
	"tick": [World.Tick.ON_HOST, 0, World.Clock.GAME],
	"phase": World.Phase.BEFORE_BUILDINGS, "order": 0, "default": {}, "shape": {}}
