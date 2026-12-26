extends "res://tests/test_base.gd"
## Placement of the hidden finds over many seeds (#248).


func run() -> bool:
	_test_find_placement()
	return true


func _test_find_placement() -> void:
	print("Find placement")
	var fewest := 999
	var most := 0
	var in_start := 0
	var unreachable := 0
	for seed_value in range(1, 21):
		var gen := WorldGen.new().generate(seed_value)
		var placed := Finds.place(gen)
		var land := Finds.reachable_land(gen)
		fewest = mini(fewest, placed.size())
		most = maxi(most, placed.size())
		for c: Vector2i in placed:
			# Same rule as the placement: the crash site's SPAWN_CLEAR radius stays empty.
			in_start += 1 if Vector2(c).distance_to(Vector2(gen.spawn_cell)) < WorldGen.SPAWN_CLEAR else 0
			unreachable += 0 if land.has(c) and not gen.is_water(c) else 1
	check(fewest >= 20 and most <= 40, "20 to 40 finds per map over 20 seeds (%d to %d)" % [fewest, most])
	check(in_start == 0, "no find within SPAWN_CLEAR of the start (%d)" % in_start)
	check(unreachable == 0, "no find unreachable on land (%d)" % unreachable)
