extends "res://tests/features/test_building_panel.gd"
## The rover (#197): building it, driving it, what stops it, its trunk, the camera and the headlights. And its panel
## (#1128), one test for each acceptance criterion, driven with real keys, pad buttons and clicks; the co-op presses are
## in test_requests.

const DT := 1.0 / 60.0
const STRIP := Vector2i(26, 3)  # open land long enough for the drives below
const PACE_TICKS := 40  # ticks to reach full speed (the rover needs 24)
const CAMERA_TICKS := 90
const NOON := 12.0
const DUSK := 20.0  # hour: the light is half gone
const WOOD := "wood"
const SALT := "salt"

var _rover: Rover


func run() -> bool:
	await _test_rover()
	await _test_panel()
	return true


func _test_panel() -> void:
	print("Rover panel")
	_main = await _fresh_run()
	ControlHints.pad_in_use = false  # an earlier area's pad presses would turn the key caps into button names
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_panel = _player.building_panel
	_main.coop.pads.assign([PAD])
	_main.coop.devices.erase(1)
	_main.coop.adopt(_player)
	_player.message.connect(func(text: String) -> void: _said.append(text))
	for item: String in [WOOD, SALT, Rover.KIT]:
		_world.note_item(item)
	GameClock.set_speed_index(1)
	await _test_opens()
	await _test_drive_and_get_out()
	await _test_trunk()
	await _test_store_and_take_all()
	await _test_panel_inputs()
	_main.queue_free()
	await get_tree().process_frame


## A newly parked rover with an empty trunk, a player with an empty bag in front of it, and nothing open.
func _fresh_rover() -> void:
	_player.screen = null
	_player.rover.set_record(_player, {})
	_player.inventory.clear()
	_player.removal_cell = Player.NO_CELL
	var old := _world.find_building(Rover.ID)
	if old != null:
		_world.remove_building(old.cell)
	var near := _world.find_building("crash_pod").cell + Vector2i(8, 8)
	_rover = _world.place_building(Rover.ID, _spot_near(_world, Rover.ID, near)) as Rover
	_said.clear()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if _world.colony.is_open(_rover.cell + side):
			_player.global_position = _world.center_of(_rover.cell + side)
			_player.facing = Vector2(-side)
			break
	await _frames(3)


func _show_rover() -> RoverPage:
	RoverScreen.open(_player, _rover)
	await _frames(2)
	return _panel.page as RoverPage


func _test_opens() -> void:
	await _fresh_rover()
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var words := _texts(tag) if tag != null else ([] as Array[String])
	var chip: String = _main.hud.prompt_chip(_world, _rover.cell)
	await _tap("use")
	var opened := _player.panel_building == _rover and _panel.visible and not _player.rover.is_driving()
	var hidden := tag != null and not tag.action.is_visible_in_tree()
	check(words == [_key_name("use"), "Open"] and chip == "" and opened and hidden,
		"use: pressing use on a parked rover opens its panel, and the tag above it says Open (%s)" % [[words, chip, opened, hidden]])


func _test_drive_and_get_out() -> void:
	await _fresh_rover()
	await _tap("use")
	var page := _panel.page as RoverPage
	var focused := page != null and _panel.focused == page.drive_button
	var amber := page != null and _panel._buttons().filter(func(b: PanelButton) -> bool: return b.kind == PanelButton.Kind.MAIN) == [page.drive_button]
	await _tap("use")
	var drives := _player.rover.is_driving() and _player.screen == null and not _panel.visible
	check(focused and amber and drives,
		"drive: Drive has the focus when the panel opens, so pressing use twice drives off (%s)" % [[focused, amber, drives]])
	await _frames(3)
	await _tap("use")
	var out := not _player.rover.is_driving() and _player.screen == null and _world.find_building(Rover.ID) != null
	check(drives and out, "get out: while you drive, one press of use still gets you out (%s)" % [[drives, out]])


func _test_trunk() -> void:
	await _fresh_rover()
	_rover.storage.add(WOOD, 5)
	_rover.storage.add(SALT, 7)
	var page := await _show_rover()
	var shown := page.slot_tiles.filter(func(t: ItemTile) -> bool: return t.is_visible_in_tree()).size()
	await _press_with_mouse(page.slot_tiles[1])
	var took := _player.inventory.count(SALT) == 7 and _rover.storage.count(SALT) == 0 and _rover.storage.count(WOOD) == 5 \
		and _player.inventory.count(WOOD) == 0
	var bar: InventoryBar = _main.hud.bars[0]
	_click(bar.get_global_rect().position + bar.slot_rect(0).get_center())
	await _frames(1)
	var stored := _rover.storage.count(SALT) == 7 and _player.inventory.count(SALT) == 0
	check(shown == 16 and took and stored,
		"trunk: the panel shows all 16 slots; pressing a stack takes only that stack, and pressing one in the bag stores it (%s)" % [[shown, took, stored]])


func _test_store_and_take_all() -> void:
	await _fresh_rover()
	var stack: int = Inventory.STACK_MAX
	for i in _rover.storage.slots.size():  # room for 4 wood and nothing else
		_rover.storage.slots[i] = {"id": WOOD if i == 0 else SALT, "count": stack - 4 if i == 0 else stack}
	_player.inventory.add(WOOD, 10)
	var page := await _show_rover()
	var under := page.store_button.get_global_rect().position.y >= page.slot_tiles[15].get_global_rect().end.y \
		and page.take_button.get_global_rect().position.y >= page.slot_tiles[15].get_global_rect().end.y
	await _press_with_mouse(page.store_button)
	var stored := _rover.storage.count(WOOD) == stack and _player.inventory.count(WOOD) == 6
	for i in _player.inventory.slots.size():  # room for 4 wood again
		_player.inventory.slots[i] = {"id": WOOD if i == 0 else SALT, "count": stack - 4 if i == 0 else stack}
	await _frames(1)
	await _press_with_mouse(page.take_button)
	var taken := _player.inventory.count(WOOD) == stack and _rover.storage.count(WOOD) == stack - 4 \
		and _rover.storage.count(SALT) == stack * 15
	check(under and stored and taken,
		"store all and take all: both are buttons under the trunk, and what does not fit stays where it was (%s)" % [[under, stored, taken]])


func _test_panel_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["drive", "stack", "store", "take", "remove", "close"]:
			await _fresh_rover()
			_rover.storage.add(SALT, 2)
			_player.inventory.add(WOOD, 3)
			var page := await _show_rover()
			var button: PanelButton = {"drive": page.drive_button, "stack": page.slot_tiles[0], "store": page.store_button,
				"take": page.take_button, "remove": _panel._foot_left.get_child(0), "close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var done: bool = _player.rover.is_driving() if id == "drive" \
				else _player.inventory.count(SALT) == 2 if id in ["stack", "take"] \
				else _rover.storage.count(WOOD) == 3 if id == "store" \
				else _player.removal_cell == _rover.cell if id == "remove" \
				else _player.screen == null
			if not (is_reached and done):
				failed.append("%s (%s)" % [id, is_reached])
			_player.removal_cell = Player.NO_CELL
		check(failed.is_empty(), "input (%s): Drive, a trunk stack, Store all, Take all, Remove and Close all work (%s)" % [how, failed])
	_player.screen = null


func _test_rover() -> void:
	print("Rover")
	var elapsed := GameClock.elapsed
	var main := await _fresh_run()
	GameClock.set_speed_index(1)
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.set_physics_process(false)  # ticked by hand
	var strip := _find_block(world, world.gen.spawn_cell, STRIP.x, STRIP.y)
	var spot := strip + Vector2i(2, 0)
	var seat := spot + Vector2i(-1, 1)  # left of the rover's lower row
	p.global_position = world.center_of(seat)
	p.facing = Vector2.RIGHT
	p.inventory = Inventory.new(24)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Built at the fabricator, placed, entered, driven and left.
	var recipe: Dictionary = Recipes.RECIPES.rover_kit
	p.inventory.add("rover_kit", 1)
	world.note_item("rover_kit")
	p.start_placing(Rover.ID)
	p.cursor_cell = spot
	p.place_here()
	p.close_build()
	var built := world.building_at(spot)
	check(recipe.machine == "fabricator" and recipe["in"] == {"frame": 2, "circuit": 1, "power_cell": 1}
		and built is Rover and built.size == Vector2i(2, 2) and p.inventory.count("rover_kit") == 0,
		"a fabricator kit (2 frames, 1 circuit, 1 power cell) builds the 2x2 rover")
	_tick(p, Vector2.ZERO)  # picks the faced cell
	_tick(p, Vector2.ZERO, "use")  # opens the panel, with the focus on Drive
	_tick(p, Vector2.ZERO, "use")
	var entered := p.rover.is_driving() and world.building_at(spot) == null
	var start := p.global_position
	for i in PACE_TICKS:
		_tick(p, Vector2.RIGHT)
	var driven := p.global_position.x - start.x
	_tick(p, Vector2.ZERO, "use")
	var parked := world.find_building(Rover.ID)
	check(entered and driven > World.TILE * 3 and not p.rover.is_driving() and parked != null
		and parked.cells().has(p.target_cell) and world.building_at(world.cell_of(p.global_position)) == null,
		"Use twice gets in, the move keys drive (%.0f px) and Use gets out beside it" % driven)

	# Speed against walking on the same ground, grass and then road.
	var walk := _top_speed(p, world.center_of(strip + Vector2i(1, 2)))
	p.rover.enter(p, parked as Rover)
	var drive := _top_speed(p, world.center_of(strip + Vector2i(1, 1)))
	for x in STRIP.x:
		world.roads.lay(strip + Vector2i(x, 1))
	var road_drive := _top_speed(p, world.center_of(strip + Vector2i(1, 1)))
	var trunk := p.rover.record
	p.rover.set_record(p, {})
	var road_walk := _top_speed(p, world.center_of(strip + Vector2i(1, 1)))
	p.rover.set_record(p, trunk)
	for x in STRIP.x:
		world.roads.lift(strip + Vector2i(x, 1))
	check(is_equal_approx(walk, p.walk_speed()) and is_equal_approx(drive, walk * 3.0)
		and is_equal_approx(road_walk, walk * Roads.SPEED_MULT) and is_equal_approx(road_drive, road_walk * 3.0),
		"driving is 3x walking on grass (%.0f/%.0f px/s) and 3x walking on roads (%.0f/%.0f px/s)" % [drive, walk, road_drive, road_walk])

	_check_collisions(world, p)

	# The trunk.
	p.global_position = world.center_of(seat)
	p.facing = Vector2.RIGHT
	p.rover.park(p)
	var rover := world.find_building(Rover.ID) as Rover
	p.inventory.clear()
	p.inventory.add("iron_ore", 7)
	_tick(p, Vector2.ZERO)
	_tick(p, Vector2.ZERO, "load")
	var stored := rover.storage.count("iron_ore")
	_tick(p, Vector2.ZERO, "prev")
	var taken := p.inventory.count("iron_ore")
	_tick(p, Vector2.ZERO, "load")
	var cell := rover.cell
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(snapshot)
	var back := world.find_building(Rover.ID) as Rover
	p.rover.enter(p, back)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))
	p.rover.set_record(p, {})
	p.from_save(saved)
	var still_driving := p.rover.is_driving() and p.collision_mask == World.SOLID_LAYER
	p.rover.park(p)
	var resumed := world.find_building(Rover.ID) as Rover
	check(back != rover and rover.storage.slots.size() == 16 and stored == 7 and taken == 7 and back.cell == cell
		and still_driving and resumed.storage.count("iron_ore") == 7,
		"16 trunk slots load and unload from beside it; a save keeps a parked or driven rover's place and load")

	await _check_camera(main, p, world.center_of(strip + Vector2i(1, 1)))
	await _check_headlights(main, p, world)

	GameClock.elapsed = elapsed
	main.queue_free()
	await get_tree().process_frame


## One physics tick with `direction` held and `key` pressed.
func _tick(p: Player, direction: Vector2, key := "") -> void:
	var frame := PlayerInput.new()
	frame.direction = direction
	if key != "":
		frame.pressed.append(key)
	p.inject_input(frame)
	p._physics_process(DT)


func _top_speed(p: Player, from: Vector2) -> float:
	p.global_position = from
	p.velocity = Vector2.ZERO
	for i in PACE_TICKS:
		_tick(p, Vector2.RIGHT)
	return p.velocity.length()


## The driving player's body against each kind of obstacle, two cells from its west.
func _check_collisions(world: World, p: Player) -> void:
	var water := _approachable(world, func(c: Vector2i) -> bool: return world.gen.is_water(c))
	var rock := _approachable(world, func(c: Vector2i) -> bool: return world.deposit_at(c).get("type", "") == "rock")
	var tree := _approachable(world, func(c: Vector2i) -> bool: return Items.is_tree(world.deposit_at(c).get("type", "rock")), true)
	var plant := _approachable(world, func(c: Vector2i) -> bool: return world.deposit_at(c).get("type", "") == "plant", true)
	var crate := _find_block(world, world.gen.spawn_cell, 4, 3) + Vector2i(2, 1)
	world.place_building("crate", crate)
	var hits := func(c: Vector2i) -> bool:
		return p.test_move(Transform2D(0.0, world.center_of(c + Vector2i(-2, 0))), Vector2(World.TILE * 2, 0))
	var blocked: Array = [water, rock, crate].map(hits)
	var passed: Array = [tree, plant].map(hits)
	p.rover.set_record(p, {})
	var on_foot: Array = [tree, plant].map(hits)
	p.rover.set_record(p, {"id": Rover.ID})
	check(blocked == [true, true, true] and passed == [false, false] and on_foot == [true, true],
		"the rover stops at water, deposits and buildings and drives over trees and plants %s %s %s" % [blocked, passed, on_foot])


## The first cell matching `is_target` with clear land to its west, so only it can be in the way from there. With
## `open_around` the cells past it are clear too: a body that drives over it reaches into them.
func _approachable(world: World, is_target: Callable, open_around := false) -> Vector2i:
	for y in range(2, WorldGen.BASE_GRID - 2):
		for x in range(4, WorldGen.BASE_GRID - 2):
			var target := Vector2i(x, y)
			if not is_target.call(target):
				continue
			var clear := true
			for dx in range(-3, 2 if open_around else 0):
				for dy in range(-1, 2):
					var c := target + Vector2i(dx, dy)
					if c == target:
						continue
					clear = clear and world.gen.is_walkable(c) and not world.gen.deposits.has(c) and world.building_at(c) == null
			if clear:
				return target
	return Vector2i(-1, -1)


func _check_camera(main: Node, p: Player, from: Vector2) -> void:
	p.global_position = from
	p.facing = Vector2.RIGHT
	var camera: CameraRig = main.camera
	camera.snap_to_target()
	var worst := 0.0
	var last := camera.focus_px()
	var drives := 0
	for i in CAMERA_TICKS:
		if i == 1:
			p.rover.set_record(p, {"id": Rover.ID})
		drives += 1 if p.rover.is_driving() else 0
		_tick(p, Vector2.RIGHT)
		if i == CAMERA_TICKS - 10:
			p.rover.park(p)  # getting out moves the driver a cell or two at once
		await get_tree().process_frame
		worst = maxf(worst, camera.focus_px().distance_to(last))
		last = camera.focus_px()
	check(drives > CAMERA_TICKS / 2 and worst > 0.0 and worst < World.TILE,
		"the camera follows the drive and the get-out without a jump over 1 cell (worst %.1f px a frame)" % worst)


func _check_headlights(main: Node, p: Player, world: World) -> void:
	var parked := world.find_building(Rover.ID) as Rover
	var model: RoverModel = main.views.buildings._buildings[parked]
	_set_hour(NOON)
	model.refresh_lights()
	var off_at_noon := not model.lights_on and not model.beams()[0].visible
	_set_hour(DUSK)
	model.refresh_lights()
	var parked_on := model.lights_on and model.beams().all(func(b: SpotLight3D) -> bool: return b.visible)
	p.rover.enter(p, parked)
	var view: RoverView = main.views._players[p].rover
	await get_tree().process_frame
	await get_tree().process_frame
	var rolled := view.model.wheels()[0].rotation.x
	p.global_position += Vector2.RIGHT * World.TILE / 4.0
	await get_tree().process_frame
	check(view.model.wheels().size() == 4 and not is_equal_approx(view.model.wheels()[0].rotation.x, rolled),
		"the four wheels turn while the rover drives")
	check(off_at_noon and parked_on and view.model.visible and view.model.lights_on and view.model.beams().size() == 2,
		"headlights are off at noon and on at dusk, parked or driven")


func _set_hour(hour: float) -> void:
	while absf(GameClock.time_of_day() * 24.0 - hour) > 0.25:
		GameClock.elapsed += 1.0
