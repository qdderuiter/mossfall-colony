extends "res://tests/features/test_building_panel.gd"
## The panel of a habitat, cottage and lodge (#1125), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op presses are in test_requests.

const TIERS: Array[String] = ["habitat", "cottage", "lodge"]
const NIGHT := 20.01  # just past 20:00, so float error cannot land on 19:59
const NOON := 12.0

var _home: Habitat


func run() -> bool:
	print("Habitat panel")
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
	await _test_beds()
	await _test_sleep()
	await _test_food()
	await _test_upgrade()
	await _test_better_bed()
	await _test_warning_sign()
	await _test_card_gone()
	await _test_home_inputs()
	_main.queue_free()
	await get_tree().process_frame
	return true


func _set_hour(hour: float) -> void:
	GameClock.elapsed = (hour / 24.0 - GameClock.START_TIME) * GameClock.DAY_LENGTH
	GameClock.sync_day()


## A new, empty home of tier `id`, a player with an empty bag in front of it, by day, and nothing open.
func _fresh_home(id: String, hour := NOON) -> void:
	_player.screen = null
	_world.sleep.wake()
	_player.inventory.clear()
	for p in get_tree().get_nodes_in_group("pickups"):
		p.free()
	if is_instance_valid(_home):
		_world.remove_building(_home.cell)  # its residents go with it
	_set_hour(hour)
	GameClock.set_speed_index(1)
	var near := _world.find_building("crash_pod").cell + Vector2i(8, 8)
	_home = _world.place_building(id, _spot_near(_world, id, near)) as Habitat
	_player._taken_ago = INF
	_said.clear()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if _world.colony.is_open(_home.cell + side):
			_player.global_position = _world.center_of(_home.cell + side)
			_player.facing = Vector2(-side)
			break
	await _frames(3)


func _show_home() -> HabitatPage:
	HabitatScreen.open(_player, _home)
	await _frames(2)
	return _panel.page as HabitatPage


func _test_use_opens() -> void:
	var seen := []
	for id: String in TIERS:
		await _fresh_home(id)
		var tag: MachineTag = _main.hud.machine_tags.tag(0)
		var says_open := tag != null and tag.building == _home and tag.action.is_visible_in_tree() and tag.action.text == "Open"
		var no_prompt: bool = _main.hud.prompt_chip(_world, _home.cell) == ""
		await _tap("use")
		await _frames(2)
		var opened := _player.screen is HabitatScreen and _panel.visible
		var hidden: bool = not tag.action.is_visible_in_tree()
		seen.append(says_open and no_prompt and opened and hidden)
	check(seen == [true, true, true],
		"use: a habitat, cottage and lodge each say Open above them, use opens their panel and Open goes while it is open (%s)" % [seen])
	_player.screen = null


func _test_beds() -> void:
	await _fresh_home("cottage")
	var page := await _show_home()
	var day := [page.beds_label.text, page.why_label.text]
	_set_hour(NIGHT)
	await _frames(1)
	var night := page.why_label.text
	GameClock.following_host = true
	await _frames(1)
	var client := [page.why_label.text, page.sleep_button.visible]
	GameClock.following_host = false
	for i in _home.beds():
		_world.colony.spawn_settler(_home)
	await _frames(1)
	var full := [page.beds_label.text, page.why_label.text, page.sleep_button.visible]
	check(day == ["3 free beds", "You can sleep here from 20:00"] and night == "Sleep until 06:00"
		and client == ["Only the host can sleep", false]
		and full == ["All beds are taken", "You need a free bed to sleep here", false],
		"beds: the panel shows the free beds or All beds are taken, and why you cannot sleep now (%s)" % [[day, night, client, full]])
	var named := page.state_text()
	await _fresh_home("habitat")
	page = await _show_home()
	check(named == "3 settlers live here" and _texts(_panel).has("Nobody lives here yet, a settler needs %d biomass" % Colony.ARRIVAL_FOOD),
		"beds: the line under the name says who lives there, and what an empty home needs (%s)" % named)
	_player.screen = null


func _test_sleep() -> void:
	var seen := []
	for id: String in TIERS:
		await _fresh_home(id)
		var page := await _show_home()
		var by_day := not page.sleep_button.visible
		_player.screen = null
		_set_hour(NIGHT)
		await _tap("use")
		await _frames(2)
		page = _panel.page as HabitatPage
		var focused := page != null and page.sleep_button.is_visible_in_tree() and _panel.focused == page.sleep_button
		await _tap("use")
		await _frames(1)
		seen.append(by_day and focused and _world.sleep.is_active() and _world.sleep.bed == _home and _player.screen == null)
		_world.sleep.wake()
	check(seen == [true, true, true],
		"sleep: the Sleep button only shows when you can sleep, has the focus, and use twice sleeps (%s)" % [seen])


func _test_food() -> void:
	await _fresh_home("habitat")
	_player.inventory.add(Habitat.FOOD, 6)
	await _tap("use")
	await _frames(2)
	var page := _panel.page as HabitatPage
	var kept: bool = _home.pantry == 0 and _player.inventory.count(Habitat.FOOD) == 6
	var empty := page.food_label.text
	var is_red := page.food_label.get_theme_color("font_color") == MenuTheme.CORAL
	var focused := _panel.focused == page.add_button and page.add_button.kind == PanelButton.Kind.MAIN
	await _tap("use")
	await _frames(1)
	var filled: bool = _home.pantry == 6 and _player.inventory.count(Habitat.FOOD) == 0 and page.food_label.text == "Food 6 / 10" \
		and is_equal_approx(page.share, 0.6)
	await _press_with_mouse(page.add_button)
	var no_bag := page.add_button.why == "You carry no biomass" and _said.has("You carry no biomass")
	_player.inventory.add(Habitat.FOOD, 9)
	var slot := _player.inventory.slots.find_custom(func(s: Variant) -> bool: return s != null and s.id == Habitat.FOOD)
	_player.screen.use_stack(slot)
	await _frames(1)
	var full := _home.pantry == 10 and _player.inventory.count(Habitat.FOOD) == 5 and page.add_button.text == "Full" \
		and page.add_button.why == "The pantry is full"
	_home.pantry = 0
	_player.screen = null
	_home.load_interact(_player)
	check(kept and empty == "Food 0 / 10" and is_red and focused and filled and no_bag and full and _home.pantry == 5,
		"food: a line shows the food out of 10 with a bar, Add biomass and the load key fill it, and use no longer does (%s)"
		% [[kept, empty, is_red, focused, filled, no_bag, full]])


func _test_upgrade() -> void:
	for tier: String in ["habitat", "cottage"]:
		await _fresh_home(tier)
		var next: String = Buildings.upgrade_of(tier).to
		var page := await _show_home()
		var button := page.upgrade.button
		var words := _texts(_panel)
		var named := words.has("Upgrade to %s" % Buildings.def(next).tier) \
			and words.has("1 more bed" if next == "cottage" else "1 more bed, and room for a better bed") \
			and page.upgrade.amounts.size() == Buildings.price(Buildings.upgrade_of(tier).cost).size()
		var short := button.is_visible_in_tree() and button.why == UpgradeBlock.SHORT_TEXT and words.has(UpgradeBlock.SHORT_TEXT)
		var never := _panel.focused != button
		var cost := Buildings.price(Buildings.upgrade_of(tier).cost)
		for item: String in cost:
			_player.inventory.add(item, cost[item])
		var right := _home.cell + Vector2i(_home.size.x, 0)
		var is_blocked := true
		if Buildings.size_of(next, _home.rot).x > _home.size.x:
			var crate := _world.place_building("crate", right)
			await _frames(1)
			var why := "" if crate == null else _world.upgrade_error(_home)
			is_blocked = why != "" and button.is_visible_in_tree() and button.why == why and _texts(_panel).has(why)
			await _press_with_mouse(button)
			is_blocked = is_blocked and _home.id == tier
			_world.remove_building(right)
		await _frames(1)
		await _press_with_mouse(button)
		var grown := _home.id == next and _panel.focused != button
		check(named and short and never and is_blocked and grown,
			"upgrade (%s): the panel names the next tier, what it gives and its price, keeps the button with the reason when it cannot, and upgrades when it can (%s)"
			% [tier, [named, short, never, is_blocked, grown]])
	_player.screen = null


func _test_better_bed() -> void:
	await _fresh_home("lodge")
	var page := await _show_home()
	var words := _texts(_panel)
	var offered := words.has("Better bed") and words.has("+2 comfort for everyone here") \
		and page.upgrade.button.text == "Add" and page.upgrade.button.why == UpgradeBlock.SHORT_TEXT
	_player.inventory.add("wood", 6)
	_player.inventory.add("glass", 2)
	await _tap("prev")
	await _frames(1)
	var placed := _home.furniture == ["bed_upgrade"] and _home.comfort() == 2
	var gone := not page.upgrade.is_visible_in_tree()
	check(offered and placed and gone,
		"better bed: a lodge with a free slot offers +2 comfort in the place of the upgrade, Q takes it and the section goes (%s)"
		% [[offered, placed, gone]])
	_player.screen = null


func _test_warning_sign() -> void:
	await _fresh_home("habitat")
	var lamps: StatusLamps = _main.status_lamps
	var tile := StatusLamps.icon_tile(Habitat.FOOD)
	var s := _world.colony.spawn_settler(_home)
	s.hungry = true
	await _frames(2)
	lamps.refresh()
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var faced := tag != null and tag.building == _home and tag.problem.is_visible_in_tree() and lamps.sign_tile_for(_home) == -2
	_player.global_position += Vector2(World.TILE * 6, 0)
	await _frames(3)
	lamps.refresh()
	var away := lamps.sign_tile_for(_home) == tile
	var no_text := _home.status_text() == ""
	s.hungry = false
	lamps.refresh()
	var gone := lamps.sign_tile_for(_home) == -2
	check(tile >= 0 and faced and away and no_text and gone,
		"warning sign: biomass with a warning sign hangs above a home with hungry settlers, one sign only, and no Hungry text (%s)"
		% [[faced, away, no_text, gone]])


func _test_card_gone() -> void:
	await _fresh_home("habitat")
	var cards: Array = _main.hud.get_children().filter(func(n: Node) -> bool:
		var script: Script = n.get_script()
		return script != null and script.resource_path.contains("upgrade_card"))
	check(cards.is_empty() and not ("upgrade_cards" in _main.hud) and not DirAccess.dir_exists_absolute("res://scripts/features/upgrade_card"),
		"card gone: the upgrade card no longer appears over a home, and its folder is deleted")


func _test_home_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["sleep", "food", "upgrade", "remove", "close"]:
			await _fresh_home("habitat", NIGHT)
			_player.inventory.add(Habitat.FOOD, 3)
			_player.inventory.add("glass", 6)
			_player.inventory.add("iron_plate", 10)
			var page := await _show_home()
			var button: PanelButton = {"sleep": page.sleep_button, "food": page.add_button, "upgrade": page.upgrade.button,
				"remove": _panel._foot_left.get_child(0), "close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var done: bool = {"sleep": _world.sleep.is_active(), "food": _home.pantry == 3, "upgrade": _home.id == "cottage",
				"remove": _player.removal_cell == _home.cell, "close": _player.screen == null}[id]
			if not (is_reached and done):
				failed.append(id)
			_player.removal_cell = Player.NO_CELL
			_world.sleep.wake()
		check(failed.is_empty(), "input (%s): Sleep, Add biomass, Upgrade, Remove and Close all work (%s)" % [how, failed])
	_player.screen = null
