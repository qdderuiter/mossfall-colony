extends "res://tests/features/test_building_panel.gd"
## The panel of a drill (#1120), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op presses are in test_requests.

const ORE := "iron_ore"

var _drill: Drill
var _spot: Vector2i


func run() -> bool:
	print("Drill panel")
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
	_world.power.legacy_shared_grid = true  # everything is linked
	for i in 3:
		_place("solar")
	_spot = _iron_spot()
	GameClock.set_speed_index(1)
	await _fresh_drill()
	await _test_use_takes_or_opens()
	await _test_second_press()
	await _test_drill_tag()
	await _test_drill_page()
	await _test_upgrade()
	await _test_card_gone()
	await _test_drill_inputs()
	_main.queue_free()
	await get_tree().process_frame
	return true


func _iron_spot() -> Vector2i:
	for c: Vector2i in _world.gen.deposits:
		if _world.gen.deposits[c].type == "iron" and _world.placement_error("drill", c) == "" \
				and (_world.colony.is_open(c + Vector2i.LEFT) or _world.colony.is_open(c + Vector2i.UP)):
			return c
	return Vector2i(-1, -1)


## A new, empty drill on a normal iron deposit, a player with an empty bag in front of it, and nothing open.
func _fresh_drill(ore := 0) -> void:
	_player.screen = null
	_player.inventory.clear()
	if _world.building_at(_spot) != null:
		_world.remove_building(_spot)
	_world.gen.purity[_spot] = "normal"
	_drill = _world.place_building("drill", _spot) as Drill
	_drill.storage.add(ORE, ore)
	_player._taken_ago = INF
	_said.clear()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if _world.colony.is_open(_spot + side):
			_player.global_position = _world.center_of(_spot + side)
			_player.facing = Vector2(-side)
			break
	await _frames(3)


func _show_drill() -> DrillPage:
	DrillScreen.open(_player, _drill)
	await _frames(1)
	return _panel.page as DrillPage


func _test_use_takes_or_opens() -> void:
	await _fresh_drill(4)
	await _tap("use")
	var took := _player.inventory.count(ORE) == 4 and _drill.storage.count(ORE) == 0 and _player.panel_building == null
	await _fresh_drill()
	await _tap("use")
	check(took and _player.panel_building == _drill and _panel.page is DrillPage,
		"use: pressing use on a drill with ore takes it, and with no ore it opens the panel (%s, %s)" % [took, _said])
	_player.screen = null


func _test_second_press() -> void:
	await _fresh_drill(4)
	await _tap("use")
	_drill.storage.add(ORE, 2)  # mined since
	await _tap("use")
	var opened := _player.panel_building == _drill and _drill.storage.count(ORE) >= 2 and _player.inventory.count(ORE) == 4
	_player.screen = null
	_player._taken_ago = Player.AFTER_TAKE
	await _frames(1)
	await _tap("use")
	check(opened and _player.panel_building == null and _player.inventory.count(ORE) >= 6,
		"second press: for 3 seconds after a take use opens the panel, though the drill has mined new ore, and after that it takes again (%s, %d)"
		% [opened, _player.inventory.count(ORE)])


func _test_drill_tag() -> void:
	await _fresh_drill(3)
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	_drill._timer = 0.0
	await _frames(1)
	var key := _key_name("use")
	var seconds := _drill.seconds_left()
	var working := tag != null and tag.clock.is_visible_in_tree() and tag.time.text == "0:%02d" % seconds and seconds > 0 \
		and _texts(tag.goods) == [str(_drill.storage.count(ORE))] and _texts(tag).has("Take") and _texts(tag).has(key) \
		and not tag.problem.is_visible_in_tree()
	await _tap("use")
	await _frames(1)
	var then_open := _texts(tag).has("Open")
	check(working and then_open and _main.hud.prompt_chip(_world, _spot) == "",
		"tag: above a drill stand a clock with the time to the next ore, the ore with how many are ready, and Take or Open (%s, %s)"
		% [[working, then_open], _texts(tag) if tag != null else []])
	await _fresh_drill(Drill.CAPACITY)
	check(tag.problem.is_visible_in_tree() and tag._sign_icon.texture == _main.hud.icons.icon_for(ORE) and not tag.clock.is_visible_in_tree(),
		"tag: a full drill shows its ore with a warning sign and no clock")


func _test_drill_page() -> void:
	await _fresh_drill(14)
	_world.gen.purity[_spot] = "rich"
	var page := await _show_drill()
	var words := _texts(_panel)
	var ore := _drill.storage.count(ORE)  # it goes on drilling
	var shown := words.has("Iron deposit") and words.has("rich, 2x speed") and words.has("%d / %d ready" % [ore, Drill.CAPACITY]) \
		and words.has("Drilling") and ore >= 14
	_drill.storage.add(ORE, Drill.CAPACITY - ore)
	await _frames(1)
	var full := page.state_text() == "Full, take the ore" and _texts(_panel).has("20 / 20 ready")
	_world.power.legacy_shared_grid = false
	_world.power.rebuild(_world.buildings.values())
	await _frames(1)
	var unlinked := _texts(_panel).has("No power link")
	_world.power.legacy_shared_grid = true
	_world.power.rebuild(_world.buildings.values())
	check(shown and full and unlinked,
		"panel: it shows the deposit and its richness, the ore waiting out of 20, and the state: drilling, full or no power link (%s, %s)"
		% [[shown, full, unlinked], words])
	_player.screen = null


func _test_upgrade() -> void:
	await _fresh_drill()
	var page := await _show_drill()
	var block := page.upgrade
	var words := _texts(block)
	var named := words.has("Upgrade to Drill Mk2") and words.has("Mines 50% faster than a Drill") \
		and words.has("0 / 2 circuit") and words.has("0 / 1 frame")
	var short := words.has(UpgradeBlock.SHORT_TEXT) and block.button.is_visible_in_tree() and block.button.why == UpgradeBlock.SHORT_TEXT
	await _press_with_mouse(block.button)
	short = short and _drill.id == "drill" and _said.back() == UpgradeBlock.SHORT_TEXT
	var start_close := _panel.focused == _panel.close_button
	check(named and short, "upgrade: the panel names the next tier, what it improves and have / need for each material; without them the button stays and says so (%s, %s, %s)"
		% [named, short, words])

	_player.screen = null
	_player.inventory.add("circuit", 2)
	var crate := _place("crate") as StorageScreen.CRATE
	crate.storage.add("frame", 1)  # materials in storage count
	_drill.storage.add(ORE, 3)
	page = await _show_drill()
	var on_take := _panel.focused == page.take_button
	await _press_with_mouse(page.upgrade.button)
	await _frames(1)
	var upgraded := _drill.id == "drill_mk2" and _world.building_at(_spot) == _drill and _player.inventory.count("circuit") == 0 \
		and crate.storage.count("frame") == 0 and _drill.storage.count(ORE) >= 3
	var next := _texts(_panel).has("Drill Mk2") and _texts(_panel).has("Upgrade to Drill Mk3") \
		and _texts(_panel).has("Mines twice as fast as a Drill") and _player.panel_building == _drill
	check(start_close and on_take and upgraded and next,
		"upgrade: the button pays, from the bag and storage, and upgrades, the panel then shows the new tier, and it never opens with the focus on it (%s)"
		% [[start_close, on_take, upgraded, next]])

	var cost: Dictionary = Buildings.upgrade_of("drill_mk2").cost
	for item: String in cost:
		_player.inventory.add(item, cost[item])
	await _tap("prev")  # Q stays as a shortcut
	await _frames(1)
	words = _texts(_panel)
	check(_drill.id == "drill_mk3" and words.has("Drill Mk3") and words.has(DrillPage.FASTEST) and not page.upgrade.button.is_visible_in_tree(),
		"upgrade: Q still upgrades, and a Drill Mk3 says it is the fastest (%s)" % [words])
	_player.screen = null
	_world.remove_building(crate.cell)

	await _fresh_drill()
	_drill.id = "drill_mk2"
	for item: String in cost:
		_player.inventory.add(item, cost[item])
	page = await _show_drill()
	await _press_with_keys(page.upgrade.button, false)
	await _frames(1)
	check(_drill.id == "drill_mk3" and _panel.focused == _panel.close_button,
		"upgrade: when the button goes with the last tier the focus moves to Close (%s)" % _drill.id)
	_player.screen = null


func _test_card_gone() -> void:
	await _fresh_drill()
	_player.target_cell = _spot
	var cards: UpgradeCards = _main.hud.upgrade_cards
	cards.update(get_viewport().get_camera_3d(), _main.hud.players, _main.hud.icons)
	var over_drill := cards.card(0)
	var home := _place("cottage")
	_player.target_cell = home.cell
	cards.update(get_viewport().get_camera_3d(), _main.hud.players, _main.hud.icons)
	check(over_drill == null and cards.card(0) != null,
		"card gone: the upgrade card no longer appears over a drill, and another building keeps it")
	_world.remove_building(home.cell)


func _test_drill_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in ["take", "upgrade", "remove", "close"]:
			await _fresh_drill()
			_player.inventory.add("circuit", 2)
			_player.inventory.add("frame", 1)
			var page := await _show_drill()
			_drill.storage.add(ORE, 4)
			await _frames(1)
			var button: PanelButton = {"take": page.take_button, "upgrade": page.upgrade.button,
				"remove": _panel._foot_left.get_child(0), "close": _panel.close_button}[id]
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			var done: bool = {"take": _player.inventory.count(ORE) >= 4, "upgrade": _drill.id == "drill_mk2",
				"remove": _player.removal_cell == _spot, "close": _player.screen == null}[id]
			if not is_reached or not done:
				failed.append("%s (%s, %s)" % [id, is_reached, _said])
			if _player.removal_cell != Player.NO_CELL:
				await _tap("cancel", how == "gamepad")
		check(failed.is_empty(), "input: take, upgrade, remove and close each work with the %s (%s)" % [how, failed])
	_player.screen = null
