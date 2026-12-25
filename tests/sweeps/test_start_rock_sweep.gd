extends "res://tests/test_base.gd"
## A new player finds rocks, which give regolith, beside the pod.


func run() -> bool:
	_test_start_rocks()
	return true


func _test_start_rocks() -> void:
	print("Rocks near the start")
	var short_seeds: Array[int] = []
	for s in range(1, 21):
		var g := WorldGen.new().generate(s)
		var rocks := 0
		for c: Vector2i in g.deposits:
			if g.deposits[c].type == "rock" and Vector2(c).distance_to(Vector2(g.spawn_cell)) <= 10.0:
				rocks += 1
		if rocks < 2:
			short_seeds.append(s)
	check(short_seeds.is_empty(), "seeds 1..20 have at least 2 rock deposits within 10 cells of spawn (short: %s)" % [short_seeds])
