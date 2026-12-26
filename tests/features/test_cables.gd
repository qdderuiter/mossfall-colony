extends "res://tests/test_base.gd"
## Power cables (#609): one check per acceptance bullet, with the real costs and link ranges.

const BLOCK := Vector2i(20, 6)  # open ground every scene here fits on
const GAP := 8  # cells from the crash pod, so its own reach plays no part
const HUB_AT := Vector2i(10, 2)  # a drone hub this many cells from the block's corner; the pole stands on column 2
const POLE_AT := Vector2i(2, 2)
const ROUTE_CELLS := 7  # free cells between those two
const FAR := CableRoute.MAX_CELLS + 10  # cells to a building no single run reaches
const WOOD_FOR_ROUTE := 2  # 4 cables per wood: 8 made, 1 left over
const PATHS: Array[String] = ["mouse", "keys", "pad"]
const PAD := 0  # player 1's pad


func run() -> bool:
	await _test_cables()
	await _test_big_buildings()
	return true


func _test_cables() -> void:
	print("Power cables")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var p: Player = main.get_node("Logic/Objects/Player1")
	var o := _open_block(world, BLOCK, GAP)
	check(o.x >= 0, "found open ground for the cables")
	if o.x < 0:
		main.queue_free()
		return
	p.global_position = world.center_of(o + Vector2i(5, 2))  # on the route: people stand and walk on cables
	var pole := world.place_building("power_pole", o + POLE_AT)
	world.place_building("battery", o + POLE_AT + Vector2i(0, 1))
	var hub := world.place_building("drone_hub", o + HUB_AT)
	var said: Array[String] = []
	p.message.connect(func(text: String) -> void: said.append(text))

	_check_recipe(p)
	await _check_placing(world, p, pole, hub, said)
	_check_ghost(main, p, pole, hub)
	_check_reach(world, pole, hub)
	await _check_pylons(main, pole)
	await _check_quiet_look(main, hub)  # before _check_wires, whose restores free `hub`
	await _check_wires(main, pole, hub)
	await _free_run(main)


func _check_recipe(p: Player) -> void:
	var recipe: Dictionary = Recipes.RECIPES[Buildings.CABLE]
	p.inventory.clear()
	p.inventory.add("wood", WOOD_FOR_ROUTE)
	check(recipe["in"] == {"wood": 1} and recipe.out == {"cable": 4} and recipe.machine == Recipes.HAND and recipe.time == 0.0
		and Items.ITEMS.has("cable") and Buildings.def("cable").cost == {"cable": 1} and Buildings.is_listed("cable", {"wood": true})
		and Recipes.in_stock("cable", [p.inventory] as Array[Inventory]) == 8,
		"1 Wood makes 4 Cable by hand at once, 1 Cable per cell, in the menu as soon as wood was seen")


## Two clicks, then the same route again as one drag, all as mouse input. Undo in between.
func _check_placing(world: World, p: Player, pole: Building, hub: Building, said: Array[String]) -> void:
	p.start_placing(Buildings.CABLE)
	await _mouse(p, pole.cell, pole.cell)
	var waiting := _cables(world)
	await _mouse(p, hub.cell, hub.cell)
	var clicked := _cables(world)
	var joined := world.power.net_of(hub) == world.power.net_of(pole) and world.power.is_linked(hub)
	var paid := p.inventory.count("wood") == 0 and p.inventory.count("cable") == 8 - ROUTE_CELLS
	var walkable := world.building_at(pole.cell + Vector2i.RIGHT).collision_layer == 0
	p.undo_last()
	var undone := _cables(world) == 0 and p.inventory.count("cable") == 8 and not world.power.is_linked(hub)
	await _mouse(p, pole.cell, hub.cell)
	check(waiting == 0 and clicked == ROUTE_CELLS and joined and paid and walkable and undone and _cables(world) == ROUTE_CELLS
		and p.inventory.count("cable") == 8 - ROUTE_CELLS and said.has("Built Power cable x%d" % ROUTE_CELLS),
		"two clicks or one drag join a pole and a drone hub %d cells apart for 2 Wood, 1 Cable left; one undo takes it back" % ROUTE_CELLS)


## The ghost paints the planned cells and gives one readable reason per kind of invalid link.
func _check_ghost(main: Node, p: Player, pole: Building, hub: Building) -> void:
	var world: World = main.world
	var ghost: BuildGhost = main.find_children("*", "BuildGhost", true, false)[0]
	var open := hub.cell + Vector2i(4, 1)
	p.start_placing(Buildings.CABLE)
	p.cursor_cell = open
	var reasons := [p.ghost_error()]
	p.place_here()  # nothing under the cursor yet
	p.cursor_cell = hub.cell
	p.place_here()
	for cell: Vector2i in [open, hub.cell, pole.cell]:
		p.cursor_cell = cell
		reasons.append(p.ghost_error())
	var crate := world.place_building("crate", hub.cell + Vector2i(6, 0))
	p.cursor_cell = crate.cell
	ghost._process(0.0)
	var shown := ghost._cells.filter(func(cell: MeshInstance3D) -> bool: return cell.visible).size()
	var cost: Dictionary = ghost.cost_parts()[0]
	reasons.append(p.ghost_error())  # 5 cells, 1 cable in the bag
	p.inventory.add("wood", 1)
	var valid := p.ghost_error() == ""
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		world.place_building("lamp_post", crate.cell + side)
	reasons.append(p.ghost_error())
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		world.remove_building(crate.cell + side)
	world.remove_building(crate.cell)
	var away := FAR if hub.cell.x < WorldGen.BASE_GRID / 2 else -FAR
	var distant := world.place_building("crate", _spot_near(world, "crate", hub.cell + Vector2i(away, 0)))
	p.cursor_cell = distant.cell
	reasons.append(p.ghost_error())
	world.remove_building(distant.cell)
	check(shown == 5 and cost.text == "Cable 1/5" and valid and reasons == ["Start at a building, pole or cable",
		"End at a building, pole or cable", "Pick another building to connect to", "Already connected", "Need 4 more Cable",
		"No free way through", "Too far, 32 cells at most"],
		"the ghost shows the 5-cell route with its price and says why a link is refused (%s)" % [reasons])


## #733: a corner is a curve of short pieces, a loose end gets a plug, and a run with no source is not lit.
## How flat it lies is checked in a capture: headless cannot read instance transforms.
func _check_quiet_look(main: Node, hub: Building) -> void:
	var world: World = main.world
	var view: CableView = main.cable_view
	await get_tree().process_frame
	var runs_before := view._runs.instance_count
	var plugs_before := view._posts.instance_count
	var lit_before := view.run_powered.count(true)
	var corner := _spot_near(world, "cable", hub.cell + Vector2i(0, 10))
	for cell: Vector2i in [corner + Vector2i.LEFT, corner, corner + Vector2i.DOWN]:
		world.place_building(Buildings.CABLE, cell)
	await get_tree().process_frame
	var added := view._runs.instance_count - runs_before
	check(added == CableView.CURVE_STEPS + 2, "a cable corner is a curve (%d pieces)" % added)
	check(view._posts.instance_count - plugs_before == 2 and not view.posts.has(corner),
		"small plugs at the two loose ends and none on the corner")
	check(lit_before > 0 and view.run_powered.count(true) == lit_before and view.run_powered.size() == runs_before + added,
		"the light runs on powered cable only")
	for cell: Vector2i in [corner + Vector2i.LEFT, corner, corner + Vector2i.DOWN]:
		world.remove_building(cell)
	await get_tree().process_frame

	# a turn on the last cell into a building, then that cell's cable alone beside it
	world.place_building(Buildings.CABLE, corner + Vector2i.LEFT)
	world.place_building(Buildings.CABLE, corner)
	world.place_building("crate", corner + Vector2i.DOWN)
	await get_tree().process_frame
	added = view._runs.instance_count - runs_before
	check(added == CableView.CURVE_STEPS + 2, "a turn into a building is a curve too (%d pieces)" % added)
	world.remove_building(corner + Vector2i.LEFT)
	await get_tree().process_frame
	check(view._posts.instance_count - plugs_before == 2, "a single cable beside a building is plugged at both ends")
	world.remove_building(corner)
	world.remove_building(corner + Vector2i.DOWN)


## A panel beside the run is on its network, and off it once the run is cut from the pole. Poles 6 apart link alone.
func _check_reach(world: World, pole: Building, hub: Building) -> void:
	var panel := world.place_building("solar", pole.cell + Vector2i(5, 1))  # 5 cells from the pole, touching the cable
	var powered := world.power.net_of(panel) == world.power.net_of(pole)
	for i in Buildings.POLE_REACH:  # the pole also reaches over a smaller gap
		world.remove_building(pole.cell + Vector2i(i + 1, 0))
	var dead := world.power.net_of(panel) != world.power.net_of(pole)  # the panel still powers what is left of the run
	for i in Buildings.POLE_REACH:
		world.place_building(Buildings.CABLE, pole.cell + Vector2i(i + 1, 0))
	world.remove_building(panel.cell)
	var second := world.place_building("power_pole", pole.cell + Vector2i(Buildings.POLE_LINK, -2))
	var pairs := CableView.wire_pairs(world)
	var auto := pairs.has([pole, second]) and world.power.net_of(second) == world.power.net_of(pole)
	world.remove_building(second.cell)
	var far := world.place_building("power_pole", pole.cell + Vector2i(Buildings.POLE_LINK + 1, -2))
	var too_far := CableView.wire_pairs(world).has([pole, far])
	world.remove_building(far.cell)
	check(powered and dead and auto and not too_far and world.power.is_linked(hub),
		"a panel on the run is powered until the run is cut, and poles link by themselves at 6 cells, not 7")


## #1002: two wires from arm tip to arm tip, one to a building from the nearer tip, arms square to the line.
func _check_pylons(main: Node, pole: Building) -> void:
	var world: World = main.world
	var view: CableView = main.cable_view
	var battery := world.building_at(pole.cell + Vector2i.DOWN)
	var second := world.place_building("power_pole", pole.cell + Vector2i(4, -2))
	await get_tree().process_frame
	await get_tree().process_frame  # the first wait ends before CableView's _process
	var here := _flat(pole)
	var there := _flat(second)
	var line := (there - here).normalized()
	var between := 0
	var square := true
	var to_battery: Array[PackedVector3Array] = []
	for ends in view.wire_ends:
		var from := Vector2(ends[0].x, ends[0].z)
		var to := Vector2(ends[1].x, ends[1].z)
		if _at_tip(from, here) and _at_tip(to, there):
			between += 1
			square = square and absf((from - here).normalized().dot(line)) < 0.01 and (from - here).dot(to - there) > 0.0 \
				and absf(ends[0].y - main.world.terrain_view.height_at_px(pole.global_position) - CableView.WIRE_HEIGHT_M) < 0.01
		elif _at_tip(from, here) and to.distance_to(_flat(battery)) < 0.01:
			to_battery.append(ends)
	check(between == 2 and square, "two poles are joined by two wires, from the tips under the 2.88 m arm, uncrossed (%d)" % between)
	var nearer := false
	if to_battery.size() == 1:
		var end: Vector3 = to_battery[0][1]
		var tip: Vector3 = to_battery[0][0]
		var middle := Vector3(here.x, tip.y, here.y)
		nearer = tip.distance_to(end) <= (middle * 2.0 - tip).distance_to(end)
	check(nearer, "a building gets one wire, from the nearer tip")
	var models: Dictionary = main.views.buildings._buildings
	var turned: float = (models[pole] as Node3D).rotation.y
	var faces := Vector2(cos(turned), -sin(turned))  # the model's arm axis on the ground
	var square_model := absf(faces.dot(line)) < 0.01 and pole.rot == 0
	world.remove_building(second.cell)
	await get_tree().process_frame
	await get_tree().process_frame  # the first wait ends before CableView's _process
	check(square_model and is_zero_approx((models[pole] as Node3D).rotation.y),
		"a pole turns its arms square to its line, keeps its saved rot, and turns back when the line goes")


func _flat(b: Building) -> Vector2:
	var at := Space.to_3d(b.global_position, 0.0)
	return Vector2(at.x, at.z)


func _at_tip(at: Vector2, centre: Vector2) -> bool:
	return absf(at.distance_to(centre) - CableView.ARM_REACH_M) < 0.01


## The wires and posts follow the network, also after a save and in the snapshot a co-op client joins with.
func _check_wires(main: Node, pole: Building, hub: Building) -> void:
	var world: World = main.world
	var view: CableView = main.cable_view
	await get_tree().process_frame
	var source := pole.cell + Vector2i.DOWN  # the battery
	var first := pole.cell + Vector2i.RIGHT
	var last := hub.cell + Vector2i.LEFT
	var battery := world.building_at(source)
	var drawn := view.posts == {first: true, last: true} and view._runs.instance_count == ROUTE_CELLS * 2 \
		and CableView.wire_pairs(world).has([pole, battery]) and view._wires.instance_count == CableView.wire_pairs(world).size()
	var save: Dictionary = main.save_data()
	var raw := var_to_bytes(save)
	var joined := NetSession.unpack(raw.compress(FileAccess.COMPRESSION_ZSTD), raw.size())
	var wires := view._wires.instance_count
	world.restore(JSON.parse_string(JSON.stringify(save.world)))
	await get_tree().process_frame
	var restored := view.posts == {first: true, last: true} and view._runs.instance_count == ROUTE_CELLS * 2 and view._wires.instance_count == wires
	world.restore(joined.world)
	await get_tree().process_frame
	var client := view.posts == {first: true, last: true} and view._runs.instance_count == ROUTE_CELLS * 2
	world.remove_building(source)  # the only one
	await get_tree().process_frame
	check(drawn and restored and client and view.posts == {first: false, last: false} and not view._dirty,
		"wires, runs and posts match the network after a save and a co-op join, and the posts go dark without a source")


## #1264: a cable is easy to hit on a building bigger than one cell, with the mouse, the keys and a pad.
func _test_big_buildings() -> void:
	print("Cables on big buildings")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	for item: String in Items.ITEMS:
		world.note_item(item)
	var p: Player = main.get_node("Logic/Objects/Player1")
	var ghost: BuildGhost = main.find_children("*", "BuildGhost", true, false)[0]
	main.coop.pads.assign([PAD])  # as if the pad was plugged in before the run
	main.coop.devices.erase(1)
	main.coop.adopt(p)
	GameClock.set_speed_index(1)  # a paused colonist does not turn, so keys and pad would face nothing new
	var o := _open_block(world, Vector2i(14, 10), GAP)
	check(o.x >= 0, "found open ground for the big buildings")
	if o.x < 0:
		await _free_run(main)
		return
	var at := o + Vector2i(7, 4)
	var pole := world.place_building("power_pole", o + Vector2i(1, 4))
	var turbine := world.place_building("wind_turbine", at)
	p.inventory.clear()
	p.inventory.add("cable", 90)
	p.start_placing(Buildings.CABLE)

	var missed: Array[String] = []
	var dark: Array[String] = []
	for path: String in PATHS:
		for cell: Vector2i in _around(turbine):
			var label := "%s %s" % [path, cell - at]
			# the cable ends on or beside the turbine
			p.global_position = world.center_of(o + Vector2i(4, 7))  # everything in mouse range
			await _place_at_cell(p, path, pole.cell)
			await _hover(p, path, cell)
			if not _lit(main, ghost, turbine):
				dark.append(label + " not lit at the end")
			await _place_at_cell(p, path, cell)
			if not _wired(world, pole, turbine):
				missed.append(label + " as end")
			await _place_at_cell(p, path, pole.cell)
			await _hover(p, path, cell)
			if _lit(main, ghost, turbine):
				dark.append(label + " still lit once joined")
			p.cable.start = Player.NO_CELL
			p.undo_last()
			# and it starts there
			await _hover(p, path, cell)
			if not _lit(main, ghost, turbine):
				dark.append(label + " not lit at the start")
			await _place_at_cell(p, path, cell)
			var picked: bool = world.building_at(p.cable.start) == turbine and _cables(world) == 0
			await _place_at_cell(p, path, pole.cell)
			if not (picked and _wired(world, pole, turbine)):
				missed.append(label + " as start")
			p.undo_last()
		p.global_position = world.center_of(o + Vector2i(4, 7))
		await _place_at_cell(p, path, pole.cell)
		await _hover(p, path, at + Vector2i(0, 4))
		if _lit(main, ghost, turbine):
			dark.append(path + " lit over empty ground")
		p.cable.start = Player.NO_CELL
	check(missed.is_empty(), "a cable starting or ending on any of the turbine's 4 cells or the 8 beside them connects, "
		+ "by mouse, keys and pad (missed=%s)" % [missed])

	await _place_at_cell(p, "mouse", pole.cell)
	await _hover(p, "mouse", at)
	var was_lit := _lit(main, ghost, turbine)
	p.close_build()
	check(dark.is_empty() and was_lit and not _lit(main, ghost, turbine),
		"the turbine lights up while laying exactly when the cable would connect, not once joined or put away (%s)" % [dark])

	p.start_placing(Buildings.CABLE)
	var other := world.place_building("wind_turbine", at + Vector2i(3, 0))
	var between := at + Vector2i(2, 0)
	p.global_position = world.center_of(o + Vector2i(8, 7))
	await _place_at_cell(p, "mouse", between)
	var waits := _cables(world) == 0 and world.building_at(p.cable.start) != null
	await _place_at_cell(p, "mouse", between)
	check(waits and _cables(world) == 1 and _wired(world, turbine, other),
		"one click between two turbines only picks one, a second click there joins them")
	p.undo_last()
	world.remove_building(other.cell)
	world.remove_building(turbine.cell)

	var failed: Array[String] = []
	var big := Buildings.DEFS.keys().filter(func(id: String) -> bool:
		return Buildings.size_of(id, 0) != Vector2i.ONE and id != "wind_turbine")
	for id: String in big:
		var b := world.place_building(id, at)
		if b is VeinExtractor:
			(b as VeinExtractor).ore = "iron"  # this ground is no vein zone
		p.start_placing(Buildings.CABLE)
		for cell: Vector2i in _around(b):
			p.cursor_cell = pole.cell
			p.place_here()
			p.cursor_cell = cell
			var lit := _lit(main, ghost, b)
			p.place_here()
			var ended := _wired(world, pole, b)
			p.undo_last()
			p.cursor_cell = cell
			lit = lit and _lit(main, ghost, b)
			p.place_here()
			p.cursor_cell = pole.cell
			p.place_here()
			if not (lit and ended and _wired(world, pole, b)):
				failed.append("%s %s" % [id, cell - at])
			p.undo_last()
		var beside := at + Vector2i(-1, 0)
		for path: String in PATHS:
			p.global_position = world.center_of(o + Vector2i(4, 7))
			await _place_at_cell(p, path, pole.cell)
			await _hover(p, path, beside)
			var lit := _lit(main, ghost, b)
			await _place_at_cell(p, path, beside)
			if not (lit and _wired(world, pole, b)):
				failed.append("%s by %s" % [id, path])
			p.undo_last()
		world.remove_building(at)
	check(big.size() > 5 and failed.is_empty(),
		"the same holds for all %d other buildings bigger than one cell (failed=%s)" % [big.size(), failed])
	await _free_run(main)


## The cells of `b` and those with a side against it.
func _around(b: Building) -> Array[Vector2i]:
	var out: Array[Vector2i] = b.cells()
	for c: Vector2i in b.cells():
		for side in PowerGrid.SIDES:
			if not c + side in out:
				out.append(c + side)
	return out


func _wired(world: World, a: Building, b: Building) -> bool:
	return _cables(world) > 0 and world.power.net_of(a) == world.power.net_of(b)


## Is every mesh of `b`'s model lit for the cable after the ghost's next frame?
func _lit(main: Node, ghost: BuildGhost, b: Building) -> bool:
	ghost._process(0.0)
	var meshes := ModelLoader.mesh_instances(main.views.buildings.model_of(b))
	return not meshes.is_empty() and meshes.all(func(mi: MeshInstance3D) -> bool: return mi.material_overlay == CableGlow._mat)


## Puts `p`'s cursor on `cell`: the mouse points at it, keys and pad stand next to it and face it.
func _hover(p: Player, path: String, cell: Vector2i) -> void:
	if path != "mouse":
		for step in PowerGrid.SIDES:
			if p.world.building_at(cell - step) == null:
				p.global_position = p.world.center_of(cell - step)
				p.facing = Vector2(step)
				break
	await get_tree().physics_frame
	if path == "mouse":
		var frame := PlayerInput.new()
		frame.cursor_cell = cell
		p.inject_input(frame)
	await get_tree().physics_frame


## One press and release of the place key on `cell`: a mouse click, the Space bar or the pad's A.
func _place_at_cell(p: Player, path: String, cell: Vector2i) -> void:
	if path == "mouse":
		await _mouse(p, cell, cell)
		await get_tree().physics_frame  # the release is read
		return
	await _hover(p, path, cell)
	for down: bool in [true, false]:
		var event: InputEvent
		if path == "keys":
			event = InputEventKey.new()
			event.keycode = KEY_SPACE
			event.physical_keycode = KEY_SPACE
		else:
			event = InputEventJoypadButton.new()
			event.device = PAD
			event.button_index = JOY_BUTTON_A
		event.pressed = down
		Input.parse_input_event(event)
		for i in 2:
			await get_tree().physics_frame


func _cables(world: World) -> int:
	return world.buildings.values().filter(func(b: Building) -> bool: return b is Cable).size()


## Presses the left button over `from` and lets it go over `to`, one physics tick each, back to back: a tick in between
## would read the idle local mouse and count as letting go.
func _mouse(p: Player, from: Vector2i, to: Vector2i) -> void:
	await get_tree().physics_frame  # the start of a tick: the players have not read their input yet
	var released := false
	for cell: Vector2i in [from, to]:
		var frame := PlayerInput.new()
		frame.cursor_cell = cell
		frame.mouse_left_pressed = not released
		released = true
		p.inject_input(frame)
		await get_tree().physics_frame
