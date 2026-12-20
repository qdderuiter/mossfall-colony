extends "res://tests/test_base.gd"
## Chopping trees and planting saplings: one check() per acceptance bullet of #222.


func run() -> bool:
	await _test_forestry()
	return true


## Puts the game clock on the first mid-hour with these strengths (0 or 1) of rain and jungle bloom.
func _set_weather(rain: float, bloom: float) -> void:
	for h in range(24, 5000):
		var at := h + 0.5
		var s := Weather.world_seed
		if is_equal_approx(Weather.intensity(s, "rain", at), rain) and is_equal_approx(Weather.intensity(s, "jungle_bloom", at), bloom):
			GameClock.elapsed = (at / Weather.HOURS_PER_DAY - GameClock.START_TIME) * GameClock.DAY_LENGTH
			GameClock.sync_day()
			return
	check(false, "no hour with rain %s and bloom %s" % [rain, bloom])


## Days of growth one dry, rainy or blooming game day gives a fresh sapling on `cell`.
func _one_day(world: World, cell: Vector2i, rain: float, bloom: float) -> float:
	_set_weather(rain, bloom)
	world.forestry.plant(cell)
	world.forestry.update(GameClock.DAY_LENGTH)
	var days: float = world.forestry.saplings[cell]
	world.forestry.take(cell)
	return days


## The first cell after `skip` others that takes a sapling and has nobody on it.
func _open_ground(world: World, skip: int) -> Vector2i:
	var spawn := world.gen.spawn_cell
	for r in range(5, 40):
		for dx in range(-r, r + 1):
			var c := spawn + Vector2i(dx, r)
			if world.forestry.can_plant(c) and world.fauna.animal_at(c) == null:
				if skip == 0:
					return c
				skip -= 1
	return Vector2i(-1, -1)


## A tree with free ground to its left, so a player can stand there and face it.
func _tree_cell(world: World) -> Vector2i:
	for c: Vector2i in world.gen.deposits:
		if Items.is_tree(world.gen.deposits[c].type) and world.gen.is_walkable(c + Vector2i.LEFT):
			return c
	return Vector2i(-1, -1)


func _wood_on_ground() -> int:
	return get_tree().get_nodes_in_group("pickups").filter(func(p: Node) -> bool: return p.item_id == "wood").size()


## Holds use on the player's target for `seconds` of game time, in one step.
func _hold_use(player: Player, seconds: float) -> void:
	GameClock.set_speed_index(1)
	Input.action_press("p1_use")
	player._process_use(seconds)
	Input.action_release("p1_use")
	GameClock.set_speed_index(0)


func _test_forestry() -> void:
	print("Chop trees and plant saplings (#222)")
	var main := await _fresh_run()
	var world: World = main.world
	var player: Player = main.get_node("Logic/Objects/Player1")
	var tree := _tree_cell(world)

	# Walking into a tree, or using it without the tool, fells nothing.
	player.global_position = world.center_of(tree + Vector2i.LEFT)
	player.facing = Vector2.RIGHT
	GameClock.set_speed_index(1)
	Input.action_press("p1_right")
	for i in 40:
		await get_tree().physics_frame
	Input.action_release("p1_right")
	GameClock.set_speed_index(0)
	var walked: int = world.deposit_at(tree).hits
	player.target_cell = tree
	player.gear.erase("tool")
	_hold_use(player, 10.0)
	var bare: int = world.deposit_at(tree).hits
	player.gear["tool"] = 0
	check(walked == 3 and bare == 3 and player.mine_progress == 0.0, "chopping needs the tool: walking into a tree or using it bare-handed leaves all %d chops" % walked)

	# 1.5 s per chop, three chops, 3 wood, a 40% sapling and a stump for one day.
	var timed := ["tree_jungle", "tree_palm", "tree_golden"].all(func(t: String) -> bool: return is_equal_approx(player.hit_time(t), 1.5))
	var wood := _wood_on_ground()
	_hold_use(player, 1.49)
	timed = timed and world.deposit_at(tree).hits == 3
	_hold_use(player, 0.02)
	timed = timed and world.deposit_at(tree).hits == 2
	_hold_use(player, 1.5)
	var standing: bool = world.deposit_at(tree).get("hits", 0) == 1
	_hold_use(player, 1.5)
	var felled := world.deposit_at(tree).is_empty() and _wood_on_ground() == wood + 3
	var chance := Forestry.drops_sapling(0.39) and not Forestry.drops_sapling(0.4)
	var view: ForestryView = main.forestry_view
	var stump := world.forestry.stumps.has(tree) and view.shows(tree)
	GameClock.elapsed += 0.99 * GameClock.DAY_LENGTH
	world.forestry.update(0.0)
	stump = stump and world.forestry.stumps.has(tree)
	GameClock.elapsed += 0.02 * GameClock.DAY_LENGTH
	world.forestry.update(0.0)
	stump = stump and not world.forestry.stumps.has(tree) and not view.shows(tree)
	check(timed and standing and felled and chance and stump, "1.5 s per chop (%s), 3 chops to fell (%s) giving 3 wood (%s), 40%% sapling (%s), stump for 1 day (%s)" % [timed, standing, felled, chance, stump])

	# 4 game days through sprout, young and tree; rain x1.25, bloom x1.5.
	var spot := _open_ground(world, 0)
	player.inventory.clear()
	player.inventory.add("sapling", 1)
	player.target_cell = spot
	var planted := player.plant_sapling() and player.inventory.count("sapling") == 0 \
		and world.placement_error("crate", spot) == "A sapling grows there"
	_set_weather(0.0, 0.0)
	var stages: Array[String] = [world.forestry.stage(spot)]
	world.forestry.update(1.99 * GameClock.DAY_LENGTH)
	stages.append(world.forestry.stage(spot))
	world.forestry.update(0.02 * GameClock.DAY_LENGTH)
	stages.append(world.forestry.stage(spot))
	world.forestry.update(1.98 * GameClock.DAY_LENGTH)
	var early := world.deposit_at(spot).is_empty()
	world.forestry.update(0.02 * GameClock.DAY_LENGTH)
	var grown: bool = early and Items.is_tree(world.deposit_at(spot).get("type", "")) and world.forestry.stage(spot) == ""
	var other := _open_ground(world, 0)
	var rain := _one_day(world, other, 1.0, 0.0)
	var bloom := _one_day(world, other, 0.0, 1.0)
	check(planted and stages == ["sprout", "sprout", "young"] and grown and is_equal_approx(rain, 1.25) and is_equal_approx(bloom, 1.5),
		"a planted sapling is a tree after 4 game days (%s) through %s; rain grows %.2f, bloom %.2f days a day" % [grown, str(stages), rain, bloom])

	# Saves: a felled tree, a grown one (on a mined-out rock), a half-grown sapling and a stump.
	var rock := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "rock" and world.gen.region_at(c) == WorldGen.Region.RED_PLAINS:
			rock = c
			break
	for i in Items.DEPOSITS.rock.hits:
		world.hit_deposit(rock)
	world.forestry.plant(rock)
	world.forestry.update(10.0 * GameClock.DAY_LENGTH)
	var second := _tree_cell(world)
	for i in 3:
		world.hit_deposit(second)
	world.forestry.plant(other)
	world.forestry.saplings[other] = 2.5
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(saved)
	var kept: bool = world.deposit_at(second).is_empty() and world.forestry.stumps.has(second) \
		and world.deposit_at(rock).get("type", "") == "tree_jungle" and world.deposit_at(spot).get("hits", 0) == 3 \
		and is_equal_approx(world.forestry.saplings.get(other, 0.0), 2.5) and view.shows(other)
	# An old save has no forestry entry, and may hold a tree with more chops left than a tree has now.
	saved.erase("forestry")
	saved.deposits = [[tree.x, tree.y, 4]]
	world.restore(saved)
	var old_ok: bool = world.forestry.saplings.is_empty() and world.deposit_at(rock).get("type", "") == "rock" \
		and world.deposit_at(second).get("hits", 0) == 3 and world.deposit_at(tree).get("hits", 0) == 3
	check(kept and old_ok, "felled and grown trees, saplings and stumps load back (%s); an old save loads with its trees intact (%s)" % [kept, old_ok])

	check(Recipes.used_in("wood").size() >= 2, "wood is used by at least 2 recipes (%s)" % str(Recipes.used_in("wood")))

	main.queue_free()
	await get_tree().process_frame
