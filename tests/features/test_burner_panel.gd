extends "res://tests/features/test_building_panel.gd"
## The panel of a burner generator (#1127), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op presses are in test_requests.

var _burner: BurnerGen


func run() -> bool:
	print("Burner panel")
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_panel = _player.building_panel
	_main.coop.pads.assign([PAD])
	_main.coop.devices.erase(1)
	_main.coop.adopt(_player)
	_player.message.connect(func(text: String) -> void: _said.append(text))
	for item: String in Items.ITEMS:
		_world.note_item(item)
	await _test_use_opens()
	await _test_status()
	await _test_time_left()
	await _test_fuel_bar()
	await _test_add_fuel()
	await _test_unavailable()
	await _test_warning_sign()
	await _test_burner_inputs()
	_main.queue_free()
	await get_tree().process_frame
	return true


## A new burner without fuel, a player with an empty bag in front of it, and nothing open.
func _fresh_burner() -> void:
	_player.screen = null
	_player.inventory.clear()
	for p in get_tree().get_nodes_in_group("pickups"):
		p.free()
	if is_instance_valid(_burner):
		_world.remove_building(_burner.cell)
	GameClock.set_speed_index(1)
	var near := _world.find_building("crash_pod").cell + Vector2i(8, 8)
	_burner = _world.place_building("burner_gen", _spot_near(_world, "burner_gen", near)) as BurnerGen
	_said.clear()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if _world.colony.is_open(_burner.cell + side):
			_player.global_position = _world.center_of(_burner.cell + side)
			_player.facing = Vector2(-side)
			break
	await _frames(3)


func _show_burner() -> BurnerPage:
	BurnerScreen.open(_player, _burner)
	await _frames(2)
	return _panel.page as BurnerPage


func _tag() -> MachineTag:
	return _main.hud.machine_tags.tag(0)


func _test_use_opens() -> void:
	await _fresh_burner()
	var tag := _tag()
	var says_open := tag != null and tag.building == _burner and tag.action.is_visible_in_tree() and tag.action.text == "Open"
	var no_prompt: bool = _main.hud.prompt_chip(_world, _burner.cell) == ""
	await _tap("use")
	await _frames(2)
	var opened := _player.screen is BurnerScreen and _panel.visible
	var hidden := tag != null and not tag.action.is_visible_in_tree()
	check(says_open and no_prompt and opened and hidden,
		"use: a burner says Open above it, use opens its panel and Open goes while it is open (%s)" % [[says_open, no_prompt, opened, hidden]])
	_player.screen = null


func _test_status() -> void:
	await _fresh_burner()
	var page := await _show_burner()
	var idle := [page.state_text(), page.state_color() == MenuTheme.CORAL, _texts(_panel).has("No fuel, so no power")]
	_burner.deliver("coal", 1)
	await _frames(1)
	var burning := _texts(_panel).has("Generates 10 power")
	check(idle == ["No fuel, so no power", true, true] and burning,
		"status: the panel says Generates 10 power while it burns and No fuel, so no power when it does not (%s)" % [[idle, burning]])
	_player.screen = null


func _test_time_left() -> void:
	await _fresh_burner()
	_burner.set_process(false)  # the time stands still
	_burner.deliver("coal", 6)
	_burner.deliver("wood", 1)
	_burner.deliver("biofuel", 1)
	_burner._tick(42.0)  # 1 coal gone, 18 s of the second left: 18 + 4 coal + 1 wood + 1 biofuel = 3:33
	await _frames(3)
	var tag := _tag()
	var above := tag != null and tag.clock.is_visible_in_tree() and tag.time.text == "3:33"
	var page := await _show_burner()
	var in_panel := page.clock.is_visible_in_tree() and page.time_label.text == "3:33"
	var no_words := not _texts(_main.hud).any(func(t: String) -> bool: return t.contains("Fuel for"))
	var tag_gone := tag != null and not tag.clock.is_visible_in_tree()
	check(above and in_panel and no_words and tag_gone,
		"time left: a clock and 3:33, counting the burning unit and the hopper, stand in the panel and above the burner (%s)"
		% [[above, in_panel, no_words, tag_gone, page.time_label.text]])
	_player.screen = null


func _test_fuel_bar() -> void:
	await _fresh_burner()
	var page := await _show_burner()
	var empty := [page.hopper_label.text, page.share, page.time_label.text, page.clock.visible]
	_burner.set_process(false)
	_burner.deliver("coal", 9)
	await _frames(1)
	var some := page.hopper_label.text == "9 / 20" and is_equal_approx(page.share, 0.45)
	check(empty == ["0 / 20", 0.0, "Empty", false] and some,
		"fuel bar: it shows the units in the hopper out of 20 (%s)" % [[empty, page.hopper_label.text, page.share]])
	_player.screen = null


func _test_add_fuel() -> void:
	await _fresh_burner()
	_burner.set_process(false)
	_player.inventory.add("wood", 30)
	_player.inventory.add("biofuel", 2)
	await _tap("use")
	await _frames(2)
	var page := _panel.page as BurnerPage
	var buttons := page.fuel_buttons
	var shown := buttons.map(func(b: BurnerPage.FuelButton) -> Array:
		return [b.name_label.text, b.count_label.text, b.picture.texture != null and b.picture.is_visible_in_tree()])
	var focused := _panel.focused == buttons[1]  # the first fuel carried
	await _tap("use")
	await _frames(1)
	var filled: bool = _burner.fuel.get("wood", 0) == BurnerGen.MAX_FUEL and _player.inventory.count("wood") == 10
	_burner.fuel.clear()
	_player.screen.use_stack(_player.inventory.slots.find_custom(func(s: Variant) -> bool: return s != null and s.id == "biofuel"))
	var from_bag: bool = _burner.fuel.get("biofuel", 0) == 2 and _player.inventory.count("biofuel") == 0
	_burner.fuel.clear()
	_player.inventory.add("coal", 3)
	await _tap("load")
	var by_key: bool = _burner.fuel.get("coal", 0) == 3 and _burner.fuel.get("wood", 0) == 10 and _player.inventory.count("wood") == 0
	check(shown == [["Coal", "None", true], ["Wood", "You have 30", true], ["Biofuel", "You have 2", true]]
		and focused and filled and from_bag and by_key,
		"add fuel: coal, wood and biofuel are buttons with a picture and how many you carry, and a press loads as many as fit (%s)"
		% [[shown, focused, filled, from_bag, by_key]])
	_player.screen = null


func _test_unavailable() -> void:
	await _fresh_burner()
	_burner.set_process(false)
	await _tap("use")
	await _frames(2)
	var page := _panel.page as BurnerPage
	var coal := page.fuel_buttons[0]
	var on_close := _panel.focused == _panel.close_button
	await _press_with_mouse(coal)
	var none := coal.is_visible_in_tree() and coal.count_label.text == "None" and coal.why == "You carry no coal" \
		and _said.has("You carry no coal")
	_burner.deliver("wood", BurnerGen.MAX_FUEL)
	_player.inventory.add("coal", 4)
	await _frames(1)
	await _press_with_mouse(coal)
	var full := coal.why == "The burner is full" and _said.has("The burner is full") and page.hopper_label.text == "Full, 20 / 20" \
		and _player.inventory.count("coal") == 4 and coal.is_visible_in_tree()
	check(on_close and none and full,
		"unavailable: a fuel you do not carry stays and says so, and a full burner says it is full (%s)" % [[on_close, none, full]])
	_player.screen = null


func _test_warning_sign() -> void:
	await _fresh_burner()
	var lamps: StatusLamps = _main.status_lamps
	var tile := StatusLamps.icon_tile("coal")
	lamps.refresh()
	var tag := _tag()
	var faced := tag != null and tag.problem.is_visible_in_tree() and lamps.sign_tile_for(_burner) == -2
	_player.global_position += Vector2(World.TILE * 6, 0)
	await _frames(3)
	lamps.refresh()
	var away := lamps.sign_tile_for(_burner) == tile
	_burner.deliver("coal", 1)
	lamps.refresh()
	var gone := lamps.sign_tile_for(_burner) == -2
	check(tile >= 0 and faced and away and gone,
		"warning sign: coal with a warning sign hangs above a burner without fuel, with the panel closed too, one sign only (%s)"
		% [[faced, away, gone]])


func _test_burner_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["coal", "wood", "biofuel", "remove", "close"]:
			await _fresh_burner()
			for item: String in BurnerGen.FUELS:
				_player.inventory.add(item, 3)
			var page := await _show_burner()
			var button: PanelButton = {"coal": page.fuel_buttons[0], "wood": page.fuel_buttons[1], "biofuel": page.fuel_buttons[2],
				"remove": _panel._foot_left.get_child(0), "close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var done: bool = _player.removal_cell == _burner.cell if id == "remove" \
				else _player.screen == null if id == "close" else _player.inventory.count(id) == 0
			if not (is_reached and done):
				failed.append(id)
			_player.removal_cell = Player.NO_CELL
		check(failed.is_empty(), "input (%s): the three fuels, Remove and Close all work (%s)" % [how, failed])
	_player.screen = null
