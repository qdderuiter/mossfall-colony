extends "res://tests/test_base.gd"
## Vent placement over many seeds and every map size (#242).

const SEEDS := 20


func run() -> bool:
	_test_vent_placement()
	return true


func _test_vent_placement() -> void:
	print("Vent placement")
	var fewest := 999
	var most := 0
	var nearest := INF
	var bad := 0
	for map_size: int in GameRules.MAP_SIZES:
		for seed_value in range(1, SEEDS + 1):
			var gen := WorldGen.new().generate(seed_value, map_size)
			var placed := Vents.place(gen)
			fewest = mini(fewest, placed.size())
			most = maxi(most, placed.size())
			if placed != Vents.place(gen):
				bad += 1
			for anchor: Vector2i in placed:
				for c in Vents.cells_of(anchor):
					nearest = minf(nearest, c.distance_to(gen.spawn_cell))
					if not gen.is_walkable(c):
						bad += 1
	check(fewest >= 3 and most <= 8 and nearest >= WorldGen.SPAWN_CLEAR and nearest >= Vents.MIN_POD_CELLS and bad == 0,
		"3 to 8 vents per map and none within SPAWN_CLEAR over %d seeds and 3 map sizes (%d to %d vents, nearest cell %.1f)"
		% [SEEDS, fewest, most, nearest])
