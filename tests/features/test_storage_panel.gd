extends "res://tests/features/test_building_panel.gd"
## The panel of a crate, silo or the crash pod (#1119, #1179), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op presses are in test_requests.

const WOOD := "wood"
const SALT := "salt"
const SILO_SLOTS := 24
const NEW_NAME := "Pantry"

var _crate: StorageScreen.CRATE


func run() -> bool:
	print("Storage panel")
	await _start_panel_run()
	ControlHints.pad_in_use = false  # an earlier area's pad presses would turn the key caps into button names
	_crate = _place("crate") as StorageScreen.CRATE
	GameClock.set_speed_index(1)
	await _test_opens()
	await _test_opens_at_top()
	await _test_take_and_store()
	await _test_one_stack()
	await _test_priority()
	await _test_filter()
	await _test_name_and_icon()
	await _test_silo()
	await _test_pod_contents()
	await _test_pod_panel()
	await _test_inputs()
	await _test_keys_and_pause()
	await _free_run(_main)
	return true


## An empty crate with default settings, a player with an empty bag in front of it, and nothing open.
func _fresh(crate := _crate) -> void:
	_player.screen = null
	_player.inventory.clear()
	crate.storage.clear()
	crate.filters.clear()
	crate.priority = Building.PRIORITY_NORMAL
	crate.label = ""
	crate.set_given_name("")
	_said.clear()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if _world.colony.is_open(crate.cell + side):
			_player.global_position = _world.center_of(crate.cell + side)
			_player.facing = Vector2(-side)
			break
	await _frames(3)


func _show(crate := _crate) -> StoragePage:
	StorageScreen.open(_player, crate)
	await _frames(1)
	return _panel.page as StoragePage


func _test_opens() -> void:
	var seen: Array = []
	for count: int in [0, 5]:
		await _fresh()
		_crate.storage.add(WOOD, count)
		await _frames(1)
		var tag: MachineTag = _main.hud.machine_tags.tag(0)
		var words := _texts(tag)
		var chip: String = _main.hud.prompt_chip(_world, _crate.cell)
		await _tap("use")
		seen.append([words == [_key_name("use"), "Open"], chip == "", _player.panel_building == _crate, _crate.storage.count(WOOD) == count,
			_player.inventory.count(WOOD) == 0])
	var silo := _place("silo") as StorageScreen.CRATE
	for count: int in [0, 5]:
		await _fresh(silo)
		silo.storage.add(WOOD, count)
		await _frames(1)
		var words := _texts(_main.hud.machine_tags.tag(0))
		await _tap("use")
		seen.append([words == [_key_name("use"), "Open"], true, _player.panel_building == silo, silo.storage.count(WOOD) == count,
			_player.inventory.count(WOOD) == 0])
	check(seen.all(func(s: Array) -> bool: return not s.has(false)),
		"use: pressing use on a crate or silo opens its panel, with or without items inside, and the tag above it says Open (%s)" % [seen])
	_player.screen = null
	_world.remove_building(silo.cell)


## The window is small enough that a silo's page scrolls, and it was left scrolled to its end.
func _test_opens_at_top() -> void:
	var silo := _place("silo") as StorageScreen.CRATE
	var window := get_window()
	var saved_size := window.size
	var saved_factor := window.content_scale_factor
	window.size = Vector2i(1600, 900)
	window.content_scale_factor = 1600.0 / VIEWS.back().x
	var seen := {}
	var bad: Array[String] = []
	for box: StorageScreen.CRATE in [_crate, silo]:
		for how: String in ["keyboard", "gamepad", "mouse"]:
			for count: int in [0, 5]:
				await _fresh(box)
				box.storage.add(WOOD, count)
				var page := await _show(box)
				await _frames(2)
				_panel._scroll.scroll_vertical = int(page.size.y)
				_player.screen = null
				await _frames(2)
				if how == "mouse":  # it lies over the panel's lower half while use opens it
					var motion := InputEventMouseMotion.new()
					motion.position = window.get_final_transform() * (_panel.get_global_rect().get_center() + Vector2(0, _panel.size.y * 0.25))
					Input.parse_input_event(motion)
					Input.flush_buffered_events()
				await _tap("use", how == "gamepad")
				await _frames(3)
				page = _panel.page as StoragePage
				var at := [_panel.focused == page.slot_tiles[0], _panel.focused == _panel._buttons()[0], _panel._scroll.scroll_vertical]
				if at != [true, true, 0]:
					bad.append("%s %s %d: %s" % [box.id, how, count, at])
				seen[box.id] = maxi(0, roundi(page.size.y - _panel._scroll.size.y))
				_player.screen = null
	window.content_scale_factor = saved_factor
	window.size = saved_size
	check(bad.is_empty() and seen.get("silo", 0) > 0,
		"open at the top: a crate or silo opens with the focus on its first slot and the panel scrolled to the top, with mouse, keys and gamepad (px to scroll: %s) (%s)" % [seen, bad])
	await _fresh()
	_world.remove_building(silo.cell)


func _test_take_and_store() -> void:
	await _fresh()
	_crate.storage.add(WOOD, 30)
	await _tap("use")
	var page := _panel.page as StoragePage
	var row := page.take_button.get_parent().get_children().map(func(b: PanelButton) -> String: return b.text)
	var amber := _panel._buttons().filter(func(b: PanelButton) -> bool: return b.kind == PanelButton.Kind.MAIN and b.why == "")
	await _press_with_keys(page.take_button, false)
	var emptied := _crate.used_slots() == 0 and _player.inventory.count(WOOD) == 30
	check(emptied and row == ["Store matching", "Store all", "Take all"] and amber == [page.take_button],
		"take and store: Take all empties the crate; Store matching, Store all, Take all in that order, Take all last and amber (%s, %s)"
		% [[emptied, amber == [page.take_button]], row])

	await _fresh()
	_player.inventory.add(WOOD, 3)
	await _tap("use")
	page = _panel.page as StoragePage
	var amber_store := page.store_button.kind == PanelButton.Kind.MAIN and page.take_button.kind != PanelButton.Kind.MAIN
	await _press_with_keys(page.store_button, false)
	check(amber_store and _crate.storage.count(WOOD) == 3 and _player.inventory.count(WOOD) == 0,
		"take and store: with no items inside Store all is amber and stores the bag (%s, %d inside)" % [amber_store, _crate.storage.count(WOOD)])

	await _fresh()
	_crate.storage.add(WOOD, 1)
	_player.inventory.add(WOOD, 4)
	_player.inventory.add(SALT, 2)
	page = await _show()
	await _press_with_mouse(page.match_button)
	check(_crate.storage.count(WOOD) == 5 and _crate.storage.count(SALT) == 0 and _player.inventory.count(SALT) == 2,
		"take and store: Store matching moves only what the crate already holds (%s)" % [_said])


func _test_one_stack() -> void:
	await _fresh()
	_crate.storage.add(WOOD, 5)
	_crate.storage.add(SALT, 7)
	var page := await _show()
	await _press_with_keys(page.slot_tiles[1], false)
	var took := _player.inventory.count(SALT) == 7 and _crate.storage.count(SALT) == 0 and _crate.storage.count(WOOD) == 5 \
		and _player.inventory.count(WOOD) == 0
	var focus_stays := _panel.focused == page.slot_tiles[1]
	var bar: InventoryBar = _main.hud.bars[0]
	_click(bar.get_global_rect().position + bar.slot_rect(0).get_center())
	await _frames(1)
	var stored := _crate.storage.count(SALT) == 7 and _player.inventory.count(SALT) == 0 and _player.inventory.count(WOOD) == 0
	check(took and stored and focus_stays,
		"one stack: pressing a stack in the crate moves only that stack to the bag, and pressing one in the bag stores it (%s)" % [[took, stored, focus_stays]])

	await _fresh()
	_crate.storage.add(WOOD, 10)
	var stack: int = Inventory.STACK_MAX
	for i in _player.inventory.slots.size():
		_player.inventory.slots[i] = {"id": WOOD if i == 0 else SALT, "count": stack - 4 if i == 0 else 1}
	page = await _show()
	await _press_with_mouse(page.slot_tiles[0])
	var rest: bool = _crate.storage.count(WOOD) == 6 and _player.inventory.count(WOOD) == stack
	await _press_with_mouse(page.slot_tiles[0])
	check(rest and _crate.storage.count(WOOD) == 6 and _said.back() == "Your bag is full",
		"one stack: what does not fit stays where it was (%s, %s)" % [rest, _said])


func _test_priority() -> void:
	await _fresh()
	var page := await _show()
	var names := page.priority_buttons.map(func(b: PanelChoice) -> String: return b.text)
	var seen: Array = []
	for i: int in [0, 2, 1]:
		await _press_with_mouse(page.priority_buttons[i])
		seen.append([_crate.priority, page.priority_buttons.map(func(b: PanelChoice) -> bool: return b.is_on).find(true)])
	var low := Building.PRIORITY_LOW
	var high := Building.PRIORITY_HIGH
	check(_texts(page).has("Drones fill this crate") and names == ["Last", "Normal", "First"]
		and seen == [[low, 0], [high, 2], [Building.PRIORITY_NORMAL, 1]],
		"priority: Drones fill this crate: Last / Normal / First sets low, normal and high (%s)" % [seen])


func _test_filter() -> void:
	await _fresh()
	var items: Array[String] = [WOOD, SALT, "regolith", IRON, COPPER]
	for item in items:
		_crate.storage.add(item, 1)
	var page := await _show()
	await _press_with_mouse(page.filter_tiles[0])
	var added := _crate.filters == [WOOD] and page.filter_tiles[0].is_on
	var one := _texts(page).has("Drones bring only wood")
	await _press_with_mouse(page.filter_tiles[0])
	var removed := _crate.filters.is_empty() and not page.filter_tiles[0].is_on
	var none := _texts(page).has("Drones bring anything. Pick up to 4 items to limit it")
	for i in 5:
		await _press_with_mouse(page.filter_tiles[i])
	var capped := _crate.filters == items.slice(0, 4) and not page.filter_tiles[4].is_on
	var line := "Drones bring only %s" % ", ".join(items.slice(0, 4).map(func(id: String) -> String: return Items.item_name(id).to_lower()))
	check(added and one and removed and none and capped and _texts(page).has(line),
		"filter: pressing an item adds or removes it, up to 4 items, and a line says what drones will bring (%s)"
		% [[added, one, removed, none, capped]])


func _test_name_and_icon() -> void:
	await _fresh()
	_crate.storage.add(WOOD, 1)
	_crate.storage.add(SALT, 1)
	var page := await _show()
	await _press_with_mouse(page.rename_button)
	var dialog: Control = _main.hud.name_dialog
	var asked: bool = dialog.visible and dialog.get_index() > _panel.get_index()
	_main.hud.name_dialog.input.text = NEW_NAME
	_main.hud.name_dialog.confirm()
	await _frames(1)
	var named := _crate.given_name() == NEW_NAME and _texts(_panel).has(NEW_NAME) and _player.panel_building == _crate
	var labels := page.label_tiles.filter(func(t: ItemTile) -> bool: return t.visible)
	var offered := labels.map(func(t: ItemTile) -> String: return t.item if t.item != "" else t.text)
	await _press_with_mouse(page.label_tiles[2])
	var picked := _crate.label == SALT and _crate.shown_label() == SALT
	await _press_with_mouse(page.filter_tiles[0])
	var none_at := _crate.label_choices().find(StorageScreen.CRATE.NO_LABEL)
	await _press_with_mouse(page.label_tiles[none_at])
	var hidden := _crate.label == StorageScreen.CRATE.NO_LABEL and _crate.shown_label() == ""
	await _press_with_mouse(page.label_tiles[0])
	check(asked and named and offered == ["Auto", WOOD, SALT] and picked and hidden and _crate.label == "" and _crate.shown_label() == WOOD,
		"name and icon: both can be set from the panel (%s, %s)" % [[asked, named, picked, hidden], offered])


func _test_silo() -> void:
	var silo := _place("silo") as StorageScreen.CRATE
	await _fresh(silo)
	var stack: int = Inventory.STACK_MAX
	for i in SILO_SLOTS:
		silo.storage.slots[i] = {"id": WOOD, "count": stack}
	var window := get_window()
	var saved_size := window.size
	var saved_factor := window.content_scale_factor
	window.size = Vector2i(1600, 900)
	var hud = _main.hud
	hud.goal_overlay.toasts.clear()
	var bad: Array[String] = []
	var tops := {}
	for view in VIEWS:
		window.content_scale_factor = 1600.0 / view.x
		var page := await _show(silo)
		await _frames(3)
		var shown := page.slot_tiles.filter(func(t: ItemTile) -> bool: return t.is_visible_in_tree() and t.count == stack)
		if page.slot_tiles.size() != SILO_SLOTS or shown.size() != SILO_SLOTS:
			bad.append("%s: %d of %d slots" % [view, shown.size(), page.slot_tiles.size()])
		var box := _panel.get_global_rect()
		var bar: InventoryBar = hud.bars[0]
		var others := {
			"goal line": Rect2(GoalOverlay.POS, Vector2(GoalOverlay.WIDTH, hud.goal_overlay.bottom() - GoalOverlay.POS.y)),
			"inventory bar": Rect2(bar.position + bar.inventory_frame().position, bar.inventory_frame().size),
			"minimap": hud.minimap.get_global_rect(),
		}
		for what: String in others:
			if box.intersects(others[what]):
				bad.append("%s: covers the %s" % [view, what])
		if not Rect2(Vector2.ZERO, view).encloses(box):
			bad.append("%s: %s leaves the screen" % [view, box])
		tops[view] = [roundi(box.position.y), roundi(page.size.y - _panel._scroll.size.y)]
		_player.screen = null
	window.content_scale_factor = saved_factor
	window.size = saved_size
	check(bad.is_empty(), "silo: the panel shows all 24 slots and stays clear of the goal line, inventory bar and minimap (top and px to scroll: %s) (%s)" % [tops, bad])
	_world.remove_building(silo.cell)


## The pod and what stands over it: a player beside it, nothing open, an empty bag.
func _at_pod() -> StorageScreen.CRATE:
	var pod := _world.find_building("crash_pod") as StorageScreen.CRATE
	await _fresh(pod)
	return pod


func _test_pod_contents() -> void:
	var pod := await _at_pod()
	pod.storage.add(WOOD, 12)
	pod.storage.add(SALT, 4)
	await _frames(2)
	var over: PodContents = _main.hud.machine_tags.pod_contents
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var shown := over.visible and _texts(over) == ["12", "4"] and over.pair_of(WOOD) != null and over.pair_of(SALT) != null \
		and over.get_rect().end.y <= tag.position.y
	await get_tree().create_timer(PodContents.POP_SECONDS * 2.0).timeout
	var steady := over.pair_of(WOOD).offset_transform_scale == Vector2.ONE
	pod.storage.add(WOOD, 4)  # what a drone does when it drops a load off
	await _frames(2)
	var jumped := _texts(over) == ["16", "4"] and over.pair_of(WOOD).offset_transform_scale.x > 1.0 and over.pair_of(SALT).offset_transform_scale == Vector2.ONE
	var near := _player.global_position
	_player.global_position = near + Vector2(World.TILE * 20, 0)
	await _frames(2)
	var gone := not over.visible
	pod.storage.add(WOOD, 4)
	_player.global_position = near
	await _frames(2)
	var quiet := over.visible and over.pair_of(WOOD).offset_transform_scale == Vector2.ONE
	check(shown and steady and jumped and gone and quiet,
		"pod contents: every item's icon and count stand above the pod while near, and the count jumps on a delivery (%s)"
		% [[shown, steady, jumped, gone, quiet]])
	pod.storage.clear()
	await _frames(2)
	check(not over.visible, "pod contents: nothing stands over an empty pod")


func _test_pod_panel() -> void:
	var pod := await _at_pod()
	pod.storage.add(WOOD, 5)
	await _frames(1)
	await _tap("use")
	var page := _panel.page as StoragePage
	var opened := _player.panel_building == pod and pod.storage.count(WOOD) == 5 and _player.inventory.count(WOOD) == 0
	var row := page.take_button.get_parent().get_children().map(func(b: PanelButton) -> String: return b.text) if page != null else []
	var buttons := _panel._buttons().map(func(b: PanelButton) -> String: return b.text)
	await _frames(1)
	check(opened and row == ["Store matching", "Store all", "Take all"] and buttons.has("Close")
		and not _main.hud.machine_tags.pod_contents.visible,
		"pod panel: use opens the crate panel and leaves the items in the pod (%s, %s)" % [opened, row])
	check(not buttons.has("Rename") and not buttons.has("Remove") and _texts(page).has("Drones fill this pod"),
		"pod panel: no Rename button, and no Remove for a building that stays (%s)" % [buttons])
	_player.screen = null
	pod.storage.clear()


func _test_inputs() -> void:
	for how: String in ["mouse", "keyboard", "gamepad"]:
		await _fresh()
		_crate.storage.add(WOOD, 1)
		_player.inventory.add(SALT, 1)
		var page := await _show()
		var missed: Array[String] = []
		var routes := _routes()
		var buttons := _panel._buttons()
		if how != "mouse":
			for button in buttons:
				if not routes.has(button):
					missed.append(button.text if button.text != "" else button.tooltip_text)
			for slot in _player.inventory.slots.size():
				if not routes.has(slot):
					missed.append("bag slot %d" % slot)
		var pressed: Array[PanelButton] = []
		for button: PanelButton in buttons:
			var note := func() -> void: pressed.append(button)
			var wired := button.chosen.get_connections()
			for connection: Dictionary in wired:
				button.chosen.disconnect(connection.callable)
			button.chosen.connect(note)
			var why := button.why
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				await _press_with_keys(button, how == "gamepad")
			if why == "" and button.why == "" and not pressed.has(button):
				missed.append("press %s" % (button.text if button.text != "" else button.tooltip_text))
			button.chosen.disconnect(note)
			for connection: Dictionary in wired:
				button.chosen.connect(connection.callable)
		_player.screen = null
		await _fresh()
		_crate.storage.add(WOOD, 1)
		_player.inventory.slots[1] = {"id": SALT, "count": 2}
		page = await _show()
		if how == "mouse":
			var bar: InventoryBar = _main.hud.bars[0]
			_click(bar.get_global_rect().position + bar.slot_rect(1).get_center())
			await _frames(1)
			await _press_with_mouse(page.slot_tiles[0])
		else:
			await _press_with_keys(page.slot_tiles[0], how == "gamepad")
			for step: String in _routes()[1]:
				await _tap(step, how == "gamepad")
			await _tap("use", how == "gamepad")
		if _player.inventory.count(WOOD) != 1 or _crate.storage.count(SALT) != 2:
			missed.append("a stack in the crate and one in the bag (%s)" % [_said])
		check(missed.is_empty(), "input: every button and slot works with the %s (%d buttons, missed: %s)" % [how, buttons.size(), missed])
	_player.screen = null


## The building keys stay as shortcuts, and a paused game moves nothing.
func _test_keys_and_pause() -> void:
	await _fresh()
	_crate.storage.add(WOOD, 1)
	_player.inventory.add(WOOD, 2)
	await _show()
	await _tap("prev")
	var stepped := _crate.priority == Building.PRIORITY_HIGH
	await _tap("load")
	var loaded := _crate.storage.count(WOOD) == 3 and _player.inventory.count(WOOD) == 0
	_player.inventory.add(WOOD, 2)
	await _tap("quick_stack")
	check(stepped and loaded and _crate.storage.count(WOOD) == 5,
		"shortcuts: Q, F and T still work with the panel open (%s)" % [[stepped, loaded, _crate.storage.count(WOOD)]])

	GameClock.set_speed_index(0)
	await _frames(1)
	var page := _panel.page as StoragePage
	await _press_with_mouse(page.take_button)
	await _press_with_mouse(page.slot_tiles[0])
	await _press_with_mouse(page.priority_buttons[0])
	check(_crate.storage.count(WOOD) == 5 and _crate.priority == Building.PRIORITY_HIGH and page.take_button.why == BuildingScreen.PAUSED,
		"pause: the panel changes nothing while the game is paused (%s)" % [_said])
	GameClock.set_speed_index(1)
	_player.screen = null
