extends RefCounted
## A world part that only blocks building: nothing can stand on `CELL`.

const WORLD_PART := {"key": "test_blocking", "blocks": [0, 0]}
const CELL := Vector2i(10, 10)


func build_error(cell: Vector2i, _rule: String) -> String:
	return "Stub in the way" if cell == CELL else ""
