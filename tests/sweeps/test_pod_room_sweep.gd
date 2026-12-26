extends "res://tests/test_base.gd"
## The first goals (smelter, hub, crate, and a drill beside the pod) have room for short cables.

const POLE_PROBE_SEEDS := 20  # maps checked for the early goals without a pole
const POD_ROOM := 5  # cells around the pod where the first machines go
const POD_ROOM_MIN := 12  # free cells the early machines need there


func run() -> bool:
	_test_pod_room()
	return true


func _test_pod_room() -> void:
	print("Room beside the pod")
	var thin := 0
	var nearest := 0
	for seed_value in POLE_PROBE_SEEDS:
		var gen := WorldGen.new()
		gen.generate(seed_value)
		var free := 0
		for dy in range(-POD_ROOM, POD_ROOM + 1):
			for dx in range(-POD_ROOM, POD_ROOM + 1):
				var c := gen.spawn_cell + Vector2i(dx, dy)
				if gen.in_bounds(c) and gen.is_walkable(c) and not gen.deposits.has(c):
					free += 1
		if free < POD_ROOM_MIN:
			thin += 1
		var best := 1 << 20
		for c: Vector2i in gen.deposits:
			if gen.deposits[c].type == "iron":
				best = mini(best, maxi(absi(c.x - gen.spawn_cell.x), absi(c.y - gen.spawn_cell.y)))
		nearest = maxi(nearest, best)
	check(thin == 0, "every one of %d maps has room for a smelter, hub and crate close to the pod (farthest iron deposit %d cells)" % [POLE_PROBE_SEEDS, nearest])
