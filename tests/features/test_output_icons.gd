extends "res://tests/test_base.gd"
## Output-item badges above every RUNNING machine, stacked over its status lamp (#517).


func run() -> bool:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	print("Machine output icons")
	_test_recipe_output_icon(main)
	_test_no_icon_unless_running(main)
	_test_badge_is_above_machine(main)
	_test_every_recipe_output_has_a_tile()
	_test_one_extra_batch(main)
	_test_lamps_setting_hides_icons(main)
	main.queue_free()
	await get_tree().process_frame
	return true


## A RUNNING machine in range with a recipe `recipe` and enough inputs for one batch, powered.
func _running_smelter(main: Node, cell: Vector2i, recipe: String, building := "smelter") -> Machine:
	var world: World = main.world
	world.power.ratio = 1.0
	var m := world.place_building(building, cell) as Machine
	m.set_recipe(recipe)
	for item: String in Recipes.RECIPES[recipe]["in"]:
		m.deliver(item, Recipes.RECIPES[recipe]["in"][item])
	return m


func _focus_cell(main: Node) -> Vector2i:
	return main.world.cell_of(main.camera.focus_px())


func _test_recipe_output_icon(main: Node) -> void:
	var lamps: StatusLamps = main.status_lamps
	var m := _running_smelter(main, _free_cell_near(main.world, _focus_cell(main) + Vector2i(3, 0), []), "iron_plate")
	lamps.refresh()
	check(lamps.lamp_state_for(m) == Building.State.RUNNING, "the smelter is RUNNING")
	check(lamps.icon_tile_for(m) == StatusLamps.icon_tile("iron_plate"), "a RUNNING smelter on iron_plate shows the iron plate icon")

	m.set_recipe("copper_wire")
	m.deliver("copper_ore", 1)
	lamps.refresh()
	check(lamps.icon_tile_for(m) == StatusLamps.icon_tile("copper_wire") and StatusLamps.icon_tile("copper_wire") != StatusLamps.icon_tile("iron_plate"),
		"set_recipe(copper_wire) switches the badge to the copper wire icon on the next refresh")
	main.world.remove_building(m.cell)


func _test_badge_is_above_machine(main: Node) -> void:
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	var cases := [["smelter", "iron_plate"], ["refinery", "acid"]]
	for i in cases.size():
		var id: String = cases[i][0]
		for item: String in Buildings.def(id).cost:
			world.note_item(item)  # unlock the building
		var cell := _spot_near(world, id, _focus_cell(main) + Vector2i(i * 6 - 3, -7))
		check(cell.x >= 0, "%s: found room for the machine" % id)
		var m := _running_smelter(main, cell, cases[i][1], id)
		lamps.refresh()
		var icon := lamps.icon_position_for(m)
		var ground := world.terrain_view.height_at_px(m.global_position)
		var centre := Space.to_3d(m.global_position, 0.0)
		var box := StatusLamps.model_bounds(id, m.rot)
		var left_edge := centre.x + box.position.x
		var right_edge := centre.x + box.end.x
		var lamp_left := lamps.lamp_position_for(m).x - StatusLamps.LAMP_SIZE_M * 0.5
		var badge_right := icon.x + StatusLamps.ICON_SIZE_M * 0.5
		var wide_enough := box.size.x >= StatusLamps.LAMP_SIZE_M + StatusLamps.ICON_GAP_M + StatusLamps.ICON_SIZE_M
		check(icon != Vector3.INF, "%s: the running machine has a badge (state %d)" % [id, lamps.lamp_state_for(m)])
		check(icon.y - StatusLamps.ICON_SIZE_M * 0.5 > ground + box.end.y and box.end.y > 0.0,
			"%s: the badge sits above the top of the machine model" % id)
		check(is_equal_approx(icon.z, centre.z), "%s: the badge is on the machine's footprint row" % id)
		check(is_equal_approx(lamp_left, left_edge) if wide_enough else lamp_left <= left_edge + 0.001,
			"%s: the lamp starts at the structure's left edge (a narrower one is widened evenly)" % id)
		check(is_equal_approx(badge_right, right_edge) if wide_enough else badge_right >= right_edge - 0.001,
			"%s: the badge ends at the structure's right edge (a narrower one is widened evenly)" % id)
		check(icon.x - StatusLamps.ICON_SIZE_M * 0.5 >= lamp_left + StatusLamps.LAMP_SIZE_M, "%s: the badge does not overlap the lamp" % id)
		world.remove_building(m.cell)


func _test_no_icon_unless_running(main: Node) -> void:
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	var m := _running_smelter(main, _free_cell_near(world, _focus_cell(main) + Vector2i(-3, 0), []), "iron_plate")

	m.recipe = ""
	lamps.refresh()
	check(lamps.lamp_state_for(m) == Building.State.IDLE and lamps.icon_tile_for(m) == -1, "an IDLE machine shows no item icon")

	m.recipe = "iron_plate"
	m.inputs.clear()
	lamps.refresh()
	check(lamps.lamp_state_for(m) == Building.State.NO_INPUT and lamps.icon_tile_for(m) == -1, "a NO_INPUT machine shows no item icon")

	m.deliver("iron_ore", 1)
	m.storage.add("iron_plate", Machine.OUTPUT_MAX)
	lamps.refresh()
	check(lamps.lamp_state_for(m) == Building.State.OUTPUT_FULL and lamps.icon_tile_for(m) == -1, "an OUTPUT_FULL machine shows no item icon")

	m.storage.clear()
	world.power.ratio = 0.0
	lamps.refresh()
	check(lamps.lamp_state_for(m) == Building.State.NO_POWER and lamps.icon_tile_for(m) == -1, "a NO_POWER machine shows no item icon")
	world.power.ratio = 1.0
	world.remove_building(m.cell)


func _test_every_recipe_output_has_a_tile() -> void:
	var tiles := {}
	var outputs := {}
	var missing: Array[String] = []
	for id: String in Recipes.RECIPES:
		for item: String in Recipes.RECIPES[id]["out"]:
			var tile := StatusLamps.icon_tile(item)
			if tile < 0 or not StatusLamps.has_icon_glyph(item):
				missing.append("%s (%s)" % [item, id])
			tiles[tile] = true
			outputs[item] = true
	check(missing.is_empty(), "every Recipes.RECIPES output has an atlas tile and glyph (missing: %s)" % ", ".join(missing))
	check(tiles.size() == outputs.size(), "each recipe output has its own atlas tile")
	var atlas := StatusLamps.icon_atlas_image()
	check(atlas.get_width() == StatusLamps.ICON_COLUMNS * StatusLamps.ATLAS_TILE_PX
		and atlas.get_height() == StatusLamps.icon_rows() * StatusLamps.ATLAS_TILE_PX, "the icon atlas holds one tile per item")


func _test_one_extra_batch(main: Node) -> void:
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	var batches: Array[Node] = lamps.find_children("*", "MultiMeshInstance3D", false, false)
	check(batches.size() == 2 and lamps.icon_batch_node() is MultiMeshInstance3D and lamps.icon_batch_node() != lamps.batch_node(),
		"output icons add exactly one MultiMeshInstance3D beside the lamp batch")

	var recipes := ["iron_plate", "copper_wire", "glass"]
	var taken: Array = []
	var near_cell := _focus_cell(main) + Vector2i(0, 4)
	for i in recipes.size():
		var cell := _free_cell_near(world, near_cell + Vector2i(i * 2, 0), taken)
		taken.append(cell)
		_running_smelter(main, cell, recipes[i])
	var far_cell := _free_cell_near(world, _focus_cell(main) + Vector2i(24, 0), taken)
	var far_sm := _running_smelter(main, far_cell, "iron_plate")
	var idle_cell := _free_cell_near(world, near_cell + Vector2i(0, 3), taken + [far_cell])
	var idle_sm := world.place_building("smelter", idle_cell) as Machine
	idle_sm.recipe = ""

	var nodes_before := lamps.get_child_count()
	var tree_nodes_before := main.get_tree().get_node_count()
	lamps.refresh()
	var running_in_range := 0
	for b: Building in world.buildings.values():
		if b is Machine and lamps.lamp_state_for(b as Machine) == Building.State.RUNNING:
			running_in_range += 1
	check(running_in_range >= recipes.size(), "the test colony has running machines in range")
	check(lamps.visible_icon_count() == running_in_range, "visible icon count equals the running machines in range")
	check(lamps.icon_batch_node().multimesh.visible_instance_count == running_in_range, "the icon batch draws exactly the running machines")
	check(lamps.icon_tile_for(far_sm) == -1, "a running machine beyond the lamp radius shows no icon")
	check(lamps.icon_tile_for(idle_sm) == -1, "an idle machine adds no icon instance")
	check(lamps.get_child_count() == nodes_before and main.get_tree().get_node_count() == tree_nodes_before,
		"refreshing icons allocates no nodes per machine")


func _test_lamps_setting_hides_icons(main: Node) -> void:
	var lamps: StatusLamps = main.status_lamps
	var saved := GameSettings.machine_lamps
	lamps.refresh()
	check(lamps.visible_icon_count() > 0 and lamps.icon_batch_node().visible, "icons render while machine lamps are on")
	GameSettings.machine_lamps = false
	lamps.refresh()
	check(lamps.visible_lamp_count() == 0 and not lamps.batch_node().visible, "machine_lamps=false hides the lamps")
	check(lamps.visible_icon_count() == 0 and not lamps.icon_batch_node().visible, "machine_lamps=false hides the output icons too")
	GameSettings.machine_lamps = saved
	lamps.refresh()
	check(lamps.icon_batch_node().visible, "machine_lamps=true brings the icons back")
