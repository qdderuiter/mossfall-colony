extends "res://tests/features/test_building_panel.gd"
## The panel of a waypoint beacon (#1126), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op press is in test_requests.

const CELLS := 3  # power cells carried
const OFFSETS: Array[Vector2i] = [Vector2i(16, 0), Vector2i(0, 5), Vector2i(12, 5), Vector2i(6, 0), Vector2i(6, 5),
	Vector2i(11, 0), Vector2i(16, 5)]  # of the other beacons from the first, all in a POLE_BLOCK

var _beacons: Array[Beacon] = []  # [0] is the one in front; the others are "Beacon 2".."Beacon 8" in order
var _origin: Vector2i


func run() -> bool:
	print("Beacon panel")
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
	_origin = _open_block(_world, POLE_BLOCK, 8)
	check(_origin.x >= 0, "beacon panel: found open ground for the beacons")
	if _origin.x >= 0:
		await _test_use_opens_beacon()
		await _test_list()
		await _test_travel()
		await _test_unavailable()
		await _test_eight()
		await _test_only_beacon()
		await _test_rename()
		await _test_inputs()
	_main.queue_free()
	await get_tree().process_frame
	return true


## `count` beacons, those in `powered` (by number, 0 is the one in front) with a power link, the player in front of the
## first with CELLS power cells and nothing open.
func _fresh_beacons(count: int, powered: Array) -> void:
	_player.screen = null
	_player.travel.stop()
	_player.travel.cooldown_left = 0.0
	_player.removal_cell = Player.NO_CELL
	for b: Building in _world.buildings.values():
		if b is Beacon or b.id == "power_pole" or b.id == "solar":
			_world.remove_building(b.cell)
	_beacons.clear()
	for i in count:
		var cell := _origin + Vector2i(1, 2) + (OFFSETS[i - 1] if i > 0 else Vector2i.ZERO)
		var beacon := _world.place_building("beacon", cell) as Beacon
		_beacons.append(beacon)
		if i in powered:
			_world.place_building("power_pole", cell + Vector2i.RIGHT)
			_world.place_building("solar", cell + Vector2i(2, 0))
	_player.inventory.clear()
	_player.inventory.add(BeaconTravel.FUEL, CELLS)
	_player.global_position = _world.center_of(_beacons[0].cell + Vector2i.DOWN)
	_player.facing = Vector2.UP
	GameClock.set_speed_index(1)
	_said.clear()
	await _frames(3)


func _show_beacon() -> BeaconPage:
	BeaconScreen.open(_player, _beacons[0])
	await _frames(3)
	return _panel.page as BeaconPage


func _test_use_opens_beacon() -> void:
	await _fresh_beacons(2, [1])
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var says_open := tag != null and tag.building == _beacons[0] and tag.action.is_visible_in_tree() and tag.action.text == "Open"
	var no_prompt: bool = _main.hud.prompt_chip(_world, _beacons[0].cell) == ""
	await _tap("use")
	await _frames(2)
	var opened := _player.screen is BeaconScreen and _panel.visible
	var hidden: bool = tag != null and not tag.action.is_visible_in_tree()
	check(says_open and no_prompt and opened and hidden and not _player.travel.is_active(),
		"use: the tag over a beacon says Open, use opens its panel without a trip and Open goes (%s)" % [[says_open, no_prompt, opened, hidden]])
	var first := (_panel.page as BeaconPage)
	var on_first := _panel.focused == first.travel_buttons[0]
	await _fresh_beacons(2, [])
	await _show_beacon()
	check(on_first and _panel.focused == _panel.close_button,
		"use: the focus starts on the first beacon you can travel to, and on Close with none")


func _test_list() -> void:
	await _fresh_beacons(4, [1, 2])
	_beacons[1].set_given_name("A north mine")
	var page := await _show_beacon()
	var texts := _texts(_panel)
	var shown := page.travel_buttons.filter(func(b: PanelButton) -> bool: return b.is_visible_in_tree() and b.text == "Travel")
	var far := func(i: int) -> String: return "%d tiles away" % BeaconTravel.distance(_beacons[0], _beacons[i])
	var want := ["A north mine", far.call(1), "Beacon 3", far.call(2), "Beacon 4", far.call(3) + " · No power there", "You have 3"]
	var missing := want.filter(func(t: String) -> bool: return not texts.has(t))
	var prices := texts.filter(func(t: String) -> bool: return t.is_valid_int())
	check(missing.is_empty() and shown.size() == 3 and prices == ["1", "1", "1"] and page.state_text() == "You are here"
		and not texts.has(BeaconPage.ONLY_ONE),
		"list: each other beacon has its name, distance, price and a Travel button, under the cells you carry (missing %s, prices %s)" % [missing, prices])
	_world.remove_building(_beacons[3].cell)
	await _frames(2)
	check(page.travel_buttons.filter(func(b: PanelButton) -> bool: return b.is_visible_in_tree()).size() == 2 and not _texts(_panel).has("Beacon 4"),
		"list: a beacon removed while the panel is open loses its row")


func _test_travel() -> void:
	await _fresh_beacons(3, [1, 2])
	await _tap("use")
	await _frames(2)
	await _tap("use")
	await _frames(1)
	var started := _player.travel.is_active()
	var closed := _player.screen == null and not _panel.visible
	_player.travel.tick(_player, BeaconTravel.DURATION)
	var there := Vector2(_world.cell_of(_player.global_position) - _beacons[1].cell).length() <= 1.5
	check(started and closed and there and _player.inventory.count(BeaconTravel.FUEL) == CELLS - 1,
		"travel: use twice starts the trip to the first beacon, closes the panel and pays at the jump (%s)" % [[started, closed, there]])


func _test_unavailable() -> void:
	await _fresh_beacons(3, [1])
	var page := await _show_beacon()
	var seen := []
	seen.append(await _refusal(page.travel_buttons[1]))  # Beacon 3 has no power
	_player.inventory.clear()
	await _frames(1)
	seen.append(await _refusal(page.travel_buttons[0]))
	_player.inventory.add(BeaconTravel.FUEL, CELLS)
	_player.travel.cooldown_left = 12.0
	await _frames(1)
	var head := _texts(_panel).has("Recharging, 12 s")
	seen.append(await _refusal(page.travel_buttons[0]))
	var rows := page.travel_buttons.filter(func(b: PanelButton) -> bool: return b.is_visible_in_tree()).size()
	check(seen == ["No power there", "Not enough cells", "Recharging, 12 s"] and rows == 2 and head and _player.screen is BeaconScreen
		and not _player.travel.is_active(),
		"unavailable: a beacon you cannot travel to keeps its row, and its button says why when pressed (%s, rows %d)" % [seen, rows])
	_player.travel.cooldown_left = 0.0


## What a click on `button` says.
func _refusal(button: PanelButton) -> String:
	_said.clear()
	await _press_with_mouse(button)
	return "" if _said.is_empty() else _said.back()


func _test_eight() -> void:
	await _fresh_beacons(8, [1, 2, 3, 4, 5, 6, 7])
	var window := get_window()
	var saved_size := window.size
	var saved_factor := window.content_scale_factor
	window.size = Vector2i(1600, 900)
	var seen := {}
	for view in VIEWS:
		window.content_scale_factor = 1600.0 / view.x
		_player.screen = null
		var page := await _show_beacon()
		var rows := page.travel_buttons.filter(func(b: PanelButton) -> bool: return b.is_visible_in_tree()).size()
		var reached := 0
		for i in rows:
			await _frames(2)
			var button := page.travel_buttons[i]
			var inside := _panel._scroll.get_global_rect().grow(1.0).encloses(button.get_global_rect())
			if _panel.focused == button and inside and Rect2(Vector2.ZERO, view).encloses(_panel.get_global_rect()):
				reached += 1
			await _tap("down")
		seen[view] = [rows, reached]
	window.content_scale_factor = saved_factor
	window.size = saved_size
	check(seen.values() == [[7, 7], [7, 7]],
		"eight beacons: seven rows fit at 1600x900 and 1280x720, or the list scrolls with the focus (rows, reached: %s)" % seen)


func _test_only_beacon() -> void:
	await _fresh_beacons(1, [])
	await _tap("use")
	await _frames(2)
	var texts := _texts(_panel)
	check(texts.has("Build another beacon to travel between them.") and _panel.focused == _panel.close_button
		and (_panel.page as BeaconPage).travel_buttons.is_empty(),
		"only beacon: the panel says to build another one to travel between them (%s)" % [texts])


func _test_rename() -> void:
	await _fresh_beacons(2, [1])
	await _show_beacon()
	var names := _panel._foot_left.get_children().map(func(b: PanelButton) -> String: return b.text)
	await _press_with_mouse(_panel._foot_left.get_child(1))
	var dialog: NameDialog = _main.hud.name_dialog
	var asked: bool = dialog.visible and dialog.input.text == _beacons[0].beacon_name
	dialog.input.text = "Home base"
	dialog.confirm()
	await _frames(2)
	check(names == ["Remove", "Rename"] and asked and _beacons[0].beacon_name == "Home base" and _texts(_panel).has("Home base"),
		"name: Rename stands next to Remove and opens the name field (%s, asked %s)" % [names, asked])


func _test_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["first", "second", "remove", "rename", "close"]:
			await _fresh_beacons(3, [1, 2])
			var page := await _show_beacon()
			var button: PanelButton = {"first": page.travel_buttons[0], "second": page.travel_buttons[1],
				"remove": _panel._foot_left.get_child(0), "rename": _panel._foot_left.get_child(1), "close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var dialog: NameDialog = _main.hud.name_dialog
			var done: bool = {"first": _player.travel.is_active(), "second": _player.travel.is_active(),
				"remove": _player.removal_cell == _beacons[0].cell, "rename": dialog.visible, "close": _player.screen == null}[id]
			if not (is_reached and done):
				failed.append(id)
			if dialog.visible:
				dialog.confirm()
		check(failed.is_empty(), "input (%s): both Travel buttons, Remove, Rename and Close all work (%s)" % [how, failed])
	_player.screen = null
