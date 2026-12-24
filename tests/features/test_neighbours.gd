extends "res://tests/test_base.gd"
## Neighbour bonuses (#875): one check per acceptance bullet.


func run() -> bool:
	print("Neighbour bonuses")
	var main := await _fresh_run()
	var world: World = main.world
	var spot := _clear_row(world)
	var smelter := world.place_building("smelter", spot) as Machine
	var alone := smelter.neighbour_mult()
	var burner := world.place_building("burner_gen", spot + Vector2i(smelter.size.x, 0))
	check(alone == 1.0 and is_equal_approx(smelter.neighbour_mult(), 1.15) and smelter.bonus_text().contains("burner"),
		"a smelter touching a burner generator runs 15%% faster (%.2f)" % smelter.neighbour_mult())

	world.remove_building(smelter.cell)
	world.remove_building(burner.cell)
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost: BuildGhost = get_tree().get_nodes_in_group("build_ghosts")[0]
	p.placing_id = "smelter"
	p.build_state = Player.BuildState.PLACING
	await get_tree().process_frame
	await get_tree().process_frame
	var size := Buildings.size_of("smelter", p.placing_rot)
	var before := ghost.has_bonus_link()
	# The cursor follows the mouse or the facing, so the burner goes beside wherever the ghost stands.
	var beside := p.ghost_anchor() + Vector2i(size.x, 0)
	var neighbour := world.place_building("burner_gen", beside)
	await get_tree().process_frame
	await get_tree().process_frame
	check(not before and neighbour != null and ghost.has_bonus_link() and ghost.bonus_hint().contains("burner"), "the build ghost draws the bonus link before placing")
	p.build_state = Player.BuildState.NONE
	world.remove_building(beside)

	for item: String in ["glass", "iron_plate", "copper_wire"]:  # what unlocks the pump and the dome
		world.note_item(item)
	var shore := _pump_and_dome(world)
	var pump: Building = shore[0]
	var dome := shore[1] as Machine
	pump.storage.add("water", 5)
	world.logistics.push_adjacent(pump)
	check(int(dome.inputs.get("water", 0)) == 1 and dome.bonus_text().contains("pump"),
		"a grow dome touching a shore pump gets its water with no delivery")
	main.queue_free()
	await get_tree().process_frame
	return true


## A free stretch of flat land with room for two buildings side by side and a player below.
func _clear_row(world: World) -> Vector2i:
	for r in range(3, 40):
		for x in range(-r, r):
			var c := world.gen.spawn_cell + Vector2i(x, r)
			var free := true
			for dx in 6:
				for dy in 6:
					var cell := c + Vector2i(dx - 1, dy - 1)
					free = free and world.gen.is_walkable(cell) and world.building_at(cell) == null \
						and world.deposit_at(cell).is_empty()
			if free:
				return c
	return Vector2i(-1, -1)


## A shore pump with a grow dome against one of its sides.
func _pump_and_dome(world: World) -> Array:
	for y in world.gen.map_size:
		for x in world.gen.map_size:
			var c := Vector2i(x, y)
			if world.placement_error("shore_pump", c) != "":
				continue
			var pump := world.place_building("shore_pump", c)
			for at: Vector2i in [c + Vector2i(1, 0), c + Vector2i(1, -1), c + Vector2i(-2, 0), c + Vector2i(-2, -1),
					c + Vector2i(0, 1), c + Vector2i(-1, 1), c + Vector2i(0, -2), c + Vector2i(-1, -2)]:
				if world.placement_error("grow_dome", at) == "":
					return [pump, world.place_building("grow_dome", at)]
			world.remove_building(c)
	return []
