extends "res://tests/test_base.gd"
## Build menu, hotbar, drag, undo and ghost cost.


func run() -> bool:
	await _test_build_menu_model()
	await _test_goal_buildings()
	await _test_build_bar()
	await _test_bar_placing()
	await _test_bar_paint()
	await _test_bar_reads_on_change()
	await _test_bar_rows()
	await _test_storage_costs()
	await _test_hud_storage_costs()
	await _test_quick_hotbar()
	await _test_drag_undo()
	await _test_build_ghost_cost()
	return true


## Simple build menu model: flat entry list in four groups, affordability, ordering, reveal rule.
func _test_build_menu_model() -> void:
	print("Build menu model")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	check(Buildings.CATEGORIES.size() <= 4, "the build menu has at most four groups")
	world.seen_items.clear()
	p.inventory = Inventory.new(8)
	var ids := menu.card_ids()
	check(ids.size() >= 2 and ids.size() <= 6, "the first minutes list only a handful of buildings (%d)" % ids.size())
	check("crate" in ids and "smelter" in ids, "the early menu has crate and smelter")
	check(not "drill" in ids and not "solar" in ids and not "shore_pump" in ids, "buildings that need plates wait until a plate was seen")
	check(not "silo" in ids and not "battery" in ids and not "refinery" in ids, "later buildings stay hidden until their item is seen")
	var entry: Dictionary = menu.entries()[ids.find("crate")]
	check(not entry.affordable and entry.missing == "Need 8 more Rock", "an unaffordable entry says what is missing")
	var gray := menu.icons.gray_icon_for("crate").get_image()
	var middle := gray.get_pixelv(gray.get_size() / 2)
	check(middle.r == middle.g and middle.g == middle.b, "an unaffordable card draws a grey icon (%s)" % middle)
	p.inventory.add("regolith", 8)
	entry = menu.entries()[menu.card_ids().find("crate")]
	check(entry.affordable and entry.missing == "", "the same entry is affordable once the items are there")
	var groups: Array[String] = []
	for e in menu.entries():
		if not e.group in groups:
			groups.append(e.group)
	var in_order := true
	for i in groups.size() - 1:
		in_order = in_order and Buildings.CATEGORIES.find(groups[i]) < Buildings.CATEGORIES.find(groups[i + 1])
	check(in_order, "entries come in group order")
	world.note_item("iron_plate")
	check("silo" in menu.card_ids() and "solar" in menu.card_ids() and "drill" in menu.card_ids(), "making iron plate reveals the drill, power and storage buildings")
	check(not "battery" in menu.card_ids(), "the battery waits for crystal, which needs a trip to the highlands")
	world.note_item("crystal")
	check("battery" in menu.card_ids(), "holding crystal reveals the battery")
	check(not "refinery" in menu.card_ids() and menu.is_locked("refinery"), "locked buildings are not listed")
	world.note_item("glass")
	check("refinery" in menu.card_ids() and menu.card_ids().find("smelter") < menu.card_ids().find("refinery"), "unlocked buildings appear in progression order")
	# A listed card can be picked even when the colony can't pay yet: placement starts, the ghost explains.
	menu.focus = menu.card_ids().find("drill")
	check(menu._pick("drill") == "drill", "an unaffordable building can still be chosen")
	menu.jump_group(1)
	check(Buildings.category_of(menu.focused_id()) == "make", "jumping groups lands on the next group")
	menu.focus = 0
	menu.move_focus(1, 0)
	check(menu.active_group() == "gather" and menu.focused_id() != menu.open_card_ids()[0], "right moves within the open group")
	_test_build_bar_layout(menu)
	main.queue_free()


## #967: the menu and the goal line show what the open goal asks you to build, one check per acceptance bullet.
func _test_goal_buildings() -> void:
	print("Goal buildings")
	var main := await _fresh_run()
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var overlay: GoalOverlay = main.hud.goal_overlay
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	world.seen_items.clear()
	p.inventory = Inventory.new(8)
	_open_chapter(tracker, 3)
	tracker.done["build_solar"] = 1.0
	var battery: Dictionary = menu.entries()[menu.card_ids().find("battery")] if "battery" in menu.card_ids() else {}
	var battery_grey := not battery.is_empty() and BuildMenu.is_dimmed(battery) and p.inventory.count("crystal") == 0
	var unasked := ["refinery", "fabricator", "silo", "signal_spire"].filter(func(id: String) -> bool: return id in menu.card_ids())
	overlay.relayout()
	var goal := tracker.next_goal()
	var chip := overlay.build_costs(goal)
	var chip_text := ", ".join(chip[0].costs.map(func(l: Dictionary) -> String: return "%s %d/%d" % [l.item, l.have, l.need])) if chip.size() == 1 else ""
	var chip_height := overlay._head_height(goal) - overlay._title_height(goal)
	tracker.done["build_battery"] = 1.0
	var battery_after := "battery" in menu.card_ids()
	_open_chapter(tracker, 4)
	tracker.done["first_glass"] = 1.0
	p.open_menu()
	var refinery: Dictionary = menu.entries()[menu.card_ids().find("refinery")] if "refinery" in menu.card_ids() else {}
	menu.focus = menu.card_ids().find("refinery")
	var card := menu.card_info()
	var picked := menu._pick("refinery")
	world.seen_items["glass"] = true
	var spot := _spot_near(world, "refinery", world.gen.spawn_cell)  # free ground, so only the lock can refuse it
	world.seen_items.erase("glass")
	var refused := world.placement_error("refinery", spot)
	check(battery_grey and not refinery.is_empty() and BuildMenu.is_dimmed(refinery) and card.info == "Make Glass to unlock" and picked == "" and refused == "Make Glass to unlock",
		"a goal's building is listed grey with no materials (battery), a locked one says what unlocks it and can't be placed (refinery: '%s', '%s')" % [card.info, refused])
	_open_chapter(tracker, 8)
	var lodge: Array = overlay.build_costs(Goals.row("raise_lodge"))[0].costs.map(func(l: Dictionary) -> String: return "%s %d" % [l.item, l.need])
	check(goal.id == "build_battery" and chip.size() == 1 and chip[0].id == "battery" and chip_text == "crystal 0/4, iron_plate 0/4"
		and overlay.icons == main.hud.icons and chip_height >= GoalOverlay.BUILD_ICON and lodge == ["frame 6", "circuit 4", "glass 6", "iron_plate 10"],
		"the goal line shows the asked building's icon and have/need costs (%s; lodge %s)" % [chip_text, lodge])
	check(unasked.is_empty() and not battery_after, "buildings no open goal names stay hidden, and the battery hides again once its goal is done (%s)" % [unasked])
	main.queue_free()
	await get_tree().process_frame


## Finishes every goal of the chapters before `chapter`, so that one is the open one.
func _open_chapter(tracker: GoalTracker, chapter: int) -> void:
	for c in range(1, chapter):
		for g in Goals.in_chapter(c):
			tracker.done[g.id] = 1.0


## Build costs use the same map-wide storages for the menu and placement.
func _test_storage_costs() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.inventory = Inventory.new(8)
	var silo_at := _spot_near(world, "silo", world.gen.spawn_cell + Vector2i(12, 12))
	var silo := world.place_building("silo", silo_at)
	var spot := _spot_near(world, "crate", world.gen.spawn_cell)
	p.start_placing("crate")
	p.cursor_cell = spot
	var index := p.menu.card_ids().find("crate")
	check(not p.menu.entries()[index].affordable and p._place_at(spot, true) == Player.PlaceResult.BROKE, "empty storage leaves the card dim and placement unaffordable")
	silo.storage.add("regolith", 7)
	var sources := p.stock_sources([spot] as Array[Vector2i])
	var lines := Buildings.cost_lines("crate", p.inventory, sources)
	var ghost := BuildGhost.new()
	ghost.player = p
	ghost.world = world
	var ghost_parts := ghost.cost_parts()
	var card: Dictionary = p.menu.card_info("crate").costs[0]
	check(lines[0].have == 7 and Buildings.missing_text("crate", p.inventory, sources) == "Need 1 more Rock" and ghost_parts[0].have == 7 and card.have == 7 and card.need == 8 and card.name == "Rock", "info and ghost counts include silo stock and preserve the missing wording")
	ghost.free()
	silo.storage.add("regolith", 1)
	check(p.menu.entries()[index].affordable and p._cost_error() == "", "stocking the silo immediately brightens the card and allows payment")
	p._place_at(spot, true)
	check(world.building_at(spot) != null and silo.storage.count("regolith") == 0, "placement consumes the stock shown by the card")
	check(not p.menu.entries()[index].affordable, "consuming storage immediately dims the card")
	var crate := world.building_at(spot)
	crate.storage.add("regolith", 8)
	check(p.menu.entries()[index].affordable, "crate stock also brightens the card")
	crate.storage.remove("regolith", 8)
	var friend := _join_friend(main)
	friend.inventory = Inventory.new(8)
	friend.start_placing("crate")
	p.inventory.add("regolith", 8)
	check(p.menu.entries()[index].affordable and friend._cost_error() != "", "each player's cost check counts only their own bag")
	silo.storage.add("regolith", 8)
	check(friend._cost_error() == "", "shared silo stock counts for a friend's cost too")
	main.queue_free()
	await get_tree().process_frame


## The HUD cost line and quick hotbar count the player's own bag plus every crate and silo (#630).
func _test_hud_storage_costs() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var p2 := _join_friend(main)
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 1)
	p2.inventory = Inventory.new(8)
	p2.inventory.add("regolith", 4)
	var silo := world.place_building("silo", _spot_near(world, "silo", world.gen.spawn_cell + Vector2i(12, 12)))
	silo.storage.add("regolith", 4)
	p.start_placing("crate")
	p2.start_placing("crate")
	var hud: Node = main.hud
	var line: String = hud._placing_text(p)
	var line2: String = hud._placing_text(p2)
	world.remove_building(silo.cell)
	var emptied: String = hud._placing_text(p)
	check(line.ends_with("Cost: Rock 5/8") and line2.ends_with("Cost: Rock 8/8") and emptied.ends_with("Cost: Rock 1/8"), "the HUD cost line counts the own bag plus shared storage (#630)")
	p.close_build()
	var messages: Array[String] = []
	p.message.connect(func(text: String) -> void: messages.append(text))
	p.remember_building("crate")
	var hotbar: QuickHotbar = hud.hotbar
	hotbar.player = p
	var short_look: bool = hotbar._look()[4]
	p.use_hotbar(0)
	p.close_build()
	var crate := world.place_building("crate", _spot_near(world, "crate", world.gen.spawn_cell))
	crate.storage.add("regolith", 7)
	var stocked_look: bool = hotbar._look()[4]
	p.use_hotbar(0)
	check(not short_look and stocked_look and messages == (["Need 7 more Rock"] as Array[String]), "the quick hotbar affordability and message count the own bag plus shared storage (#630)")
	main.queue_free()
	await get_tree().process_frame


## Quick-build hotbar (#159): most-recent order, keys 1..5, missing-cost message, save round trip.
func _test_quick_hotbar() -> void:
	print("Quick hotbar")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	for item: String in Items.ITEMS:
		world.note_item(item)
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 50)
	var spot := _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(-6, -4))
	p.start_placing("crate")
	p._place_at(spot, true)
	check(p.recent_buildings == (["crate"] as Array[String]), "placing a building puts it in the hotbar")
	for id: String in ["smelter", "silo", "solar", "battery", "drill"]:
		p.remember_building(id)
	check(p.recent_buildings == (["drill", "battery", "solar", "silo", "smelter"] as Array[String]), "the hotbar keeps the last 5, newest first")
	p.remember_building("silo")
	check(p.recent_buildings == (["silo", "drill", "battery", "solar", "smelter"] as Array[String]), "placing a listed building moves it to slot 1 without a duplicate")
	var messages: Array[String] = []
	p.message.connect(func(text: String) -> void: messages.append(text))
	p.close_build()
	p.inventory = Inventory.new(8)
	for slot in Player.HOTBAR_SIZE:
		_press_key(KEY_1 + slot, false)
		await get_tree().process_frame
		check(p.build_state == Player.BuildState.PLACING and p.placing_id == p.recent_buildings[slot], "%d starts placing slot %d" % [slot + 1, slot + 1])
		p.close_build()
	check(messages.size() == Player.HOTBAR_SIZE and messages[0] == Buildings.missing_text("silo", p.inventory), "an unaffordable slot says what is missing")
	_press_key(KEY_1, true)
	await get_tree().process_frame
	check(p.build_state == Player.BuildState.NONE, "Ctrl+1 leaves the hotbar alone")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))
	var kept := p.recent_buildings.duplicate()
	p.recent_buildings.clear()
	p.from_save(saved)
	check(p.recent_buildings == kept, "the hotbar survives save and load")
	saved.erase("recent_buildings")
	p.from_save(saved)
	check(p.recent_buildings.is_empty(), "a save without the field loads with an empty hotbar")
	await _test_hotbar_clicks(main.hud.hotbar, p, messages)
	await _test_dock_ctrl_digits(p)
	main.queue_free()
	await get_tree().process_frame


## Real left clicks, routed by the viewport to the hotbar, on an affordable and an unaffordable slot.
func _test_hotbar_clicks(hotbar: QuickHotbar, p: Player, messages: Array[String]) -> void:
	p.close_build()
	p.inventory = Inventory.new(8)
	p.inventory.add("regolith", 8)  # exactly a crate
	p.remember_building("silo")
	p.remember_building("crate")
	await get_tree().process_frame
	await get_tree().process_frame
	messages.clear()
	_click(hotbar.global_position + hotbar.slot_rect(0).get_center())
	await get_tree().process_frame
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "crate" and messages.is_empty(), "clicking an affordable slot starts placing it")
	p.close_build()
	_click(hotbar.global_position + hotbar.slot_rect(1).get_center())
	await get_tree().process_frame
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "silo", "clicking an unaffordable slot starts placing it")
	check(messages == ([Buildings.missing_text("silo", p.inventory)] as Array[String]) and messages[0] != "", "and says what is missing")
	p.close_build()
	var draws := [0]
	hotbar.draw.connect(func() -> void: draws[0] += 1)
	for i in 3:  # the last change above is drawn first
		await get_tree().process_frame
	draws[0] = 0
	for i in 10:
		await get_tree().process_frame
	var idle_draws: int = draws[0]
	p.inventory.remove("regolith", 1)  # one short of a crate
	for i in 3:
		await get_tree().process_frame
	check(idle_draws == 0 and draws[0] == 1, "the hotbar redraws when a slot changes, not on every frame (%d idle, %d after)" % [idle_draws, draws[0]])


## With the build dock open a bare digit picks the nth card (not the hotbar), Ctrl+digit does not.
func _test_dock_ctrl_digits(p: Player) -> void:
	p.recent_buildings.assign(["crate", "crate"])  # a bare 2 must not reach hotbar slot 2
	p.open_menu()
	await get_tree().process_frame
	await get_tree().physics_frame
	_hold_key(KEY_CTRL, true, true)
	_hold_key(KEY_2, true, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(p.build_state == Player.BuildState.MENU, "Ctrl+2 does not pick a dock card")
	_hold_key(KEY_2, false, true)
	_hold_key(KEY_CTRL, false, false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_hold_key(KEY_2, true, false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == p.menu.card_ids()[1], "a bare 2 still picks the second card")
	_hold_key(KEY_2, false, false)
	p.close_build()


func _hold_key(key: int, down: bool, ctrl: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key as Key
	event.ctrl_pressed = ctrl
	event.pressed = down
	Input.parse_input_event(event)


## Sends a key press and release, with or without Ctrl.
func _press_key(key: int, ctrl: bool) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key as Key
		event.ctrl_pressed = ctrl
		event.pressed = down
		Input.parse_input_event(event)


## The build bar's groups (#446): no scrolling, non-overlapping slots, 1-9 in the open group, per-player key names.
func _test_build_bar_layout(menu: BuildMenu) -> void:
	menu.set_group("base")
	var base_ids := menu.open_card_ids()
	var lay: Dictionary = menu._layout()
	var rects: Array[Rect2] = lay.slots
	var inside := true
	var no_overlap := true
	for i in rects.size():
		inside = inside and Rect2(Vector2.ZERO, lay.size).encloses(rects[i])
		for j in range(i + 1, rects.size()):
			no_overlap = no_overlap and not rects[i].intersects(rects[j])
	check(rects.size() == base_ids.size() and inside, "the base group shows all %d slots inside the bar with no scrolling" % base_ids.size())
	check(lay.tabs.size() == menu.group_ids().size() + 1, "each non-empty group and Paint has a button")
	check(no_overlap, "slots never overlap")
	menu.set_group("gather")
	var gather_ids := menu.open_card_ids()
	check(menu.pick_nth(0) == gather_ids[0] and menu.focused_id() == gather_ids[0],
		"key 1 picks the first card in Gather")
	check(menu.pick_nth(gather_ids.size()) == "" and menu.pick_nth(-1) == "",
		"a number past the last card in the open group picks nothing")
	check(menu.pick_nth(BuildMenu.MAX_HOTKEYS) == "", "only keys 1-9 pick cards")
	menu.jump_group(1)
	var make_ids := menu.open_card_ids()
	check(menu.active_group() == "make" and menu.pick_nth(0) == make_ids[0],
		"jump_group switches to Make and key 1 picks its first card")
	var p := menu.player
	p.build_state = Player.BuildState.MENU
	var hints := _hint_text(menu)
	InputSetup.bind_player(1, [InputSetup.pad_device(1)])  # pad only: proves the names follow the input map
	var pad_hints := _hint_text(menu)
	InputSetup.reset_bindings()
	p.build_state = Player.BuildState.NONE
	check(hints == "Q E group, Space pick, Esc close" and pad_hints == "LB RB group, A pick, B close",
		"the card names the bound group, pick and close keys (%s / %s)" % [hints, pad_hints])
	var saved_bindings := GameSettings.key_bindings.duplicate()
	var long_keys := {"p1_prev": KEY_PAGEUP, "p1_next": KEY_PAGEDOWN, "p1_use": KEY_ENTER, "p1_cancel": KEY_BACKSPACE}
	for action: String in long_keys:
		InputSetup.rebind(action, long_keys[action])
	p.build_state = Player.BuildState.MENU
	var inner := menu.card_rect().size.x - 2.0 * BuildMenu.CARD_PAD.x
	var rows := menu.hint_rows(inner)
	var fits := rows.size() == 2
	for row: Array in rows:
		var row_w := -float(UiSpace.M)
		for hint: Dictionary in row:
			row_w += float(hint.w) + UiSpace.M
		fits = fits and row_w <= inner
	p.build_state = Player.BuildState.NONE
	InputSetup.reset_key_bindings()
	GameSettings.key_bindings = saved_bindings
	InputSetup.apply_key_bindings()
	check(fits, "longer key hints wrap to a second row inside the card")


func _hint_text(menu: BuildMenu) -> String:
	return ", ".join(menu.hints().map(func(h: Dictionary) -> String: return "%s %s" % [h.key, h.verb]))


## #1010: the bar stands in for the bag bar and hotbar, never meets the HUD or the other bar, and fits 1280x720.
func _test_build_bar() -> void:
	var main := await _fresh_run()
	var world: World = main.world
	var hud: CanvasLayer = main.hud
	var p: Player = hud.players[0]
	var menu: BuildMenu = hud.menus[0]
	for item_id: String in Items.ITEMS:
		world.note_item(item_id)
	var settler := Settler.new()
	settler.world = world
	settler.visitor = true
	world.add_child(settler)
	var settler_card: SettlerCard = hud.settler_card
	hud.show_settler(settler)
	p.open_menu()
	menu._process(0.0)
	var dock_closed_card := menu.visible and not settler_card.visible
	hud.show_settler(settler)
	menu._process(0.0)
	check(dock_closed_card and settler_card.visible and not menu.visible and p.build_state == Player.BuildState.NONE,
		"player 1's bar and the settler card are never open together: the one asked for last wins")
	settler_card.close()
	p.remember_building("crate")
	await get_tree().process_frame
	await get_tree().process_frame
	var before: bool = hud.bars[0].visible and hud.hotbar.visible
	p.open_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	var during: bool = menu.visible and not hud.bars[0].visible and not hud.hotbar.visible
	p.close_build()
	await get_tree().process_frame
	await get_tree().process_frame
	var after: bool = hud.bars[0].visible and hud.hotbar.visible
	p.open_menu()
	menu._process(0.0)
	var views: Array[Vector2] = [Vector2(1280, 720), Vector2(1600, 900)]
	var bad := _dock_overlaps(main, views)
	check(before and during and after and bad.is_empty(),
		"the open bar hides the bag bar and hotbar, clears the other HUD, slots stay 40 px or more (%s %s %s %s)" % [before, during, after, bad])
	main.queue_free()
	await get_tree().process_frame


## #1010: the bar stays while placing from it, digits and clicks switch, cancel returns; hotbar placing just ends.
func _test_bar_placing() -> void:
	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	for item_id: String in Items.ITEMS:
		main.world.note_item(item_id)
	p.open_menu()
	await get_tree().process_frame
	menu.set_group("base")
	var ids := menu.open_card_ids()
	_click_bar(menu, 0)
	await get_tree().process_frame
	var clicked := p.build_state == Player.BuildState.PLACING and p.placing_id == ids[0] and menu.visible
	await _tap_key(KEY_2)
	var by_digit := p.placing_id == ids[1] and menu.visible
	_click_bar(menu, 2)
	var by_click := p.placing_id == ids[2]
	await _tap_key(KEY_ESCAPE)
	var back := p.build_state == Player.BuildState.MENU and menu.visible
	p.close_build()
	p.remember_building(ids[0])
	await get_tree().process_frame
	await _tap_key(KEY_1)
	var from_hotbar := p.build_state == Player.BuildState.PLACING and not menu.visible
	await _tap_key(KEY_ESCAPE)
	var ended := p.build_state == Player.BuildState.NONE
	check(clicked and by_digit and by_click and back and from_hotbar and ended,
		"placing from the bar keeps it and cancel returns to it; hotbar placing just ends (%s %s %s %s %s %s)" % [clicked, by_digit, by_click, back, from_hotbar, ended])
	main.queue_free()
	await get_tree().process_frame


## #1010: Paint is the last group, reached with next, its swatches moved over with right and picked with use.
func _test_bar_paint() -> void:
	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	p.open_menu()
	await get_tree().process_frame
	for i in menu.group_ids().size():
		await _tap_key(KEY_E)
	var on_paint: bool = menu.open_tab() == BuildMenu.PAINT and menu.tab_ids()[-1] == BuildMenu.PAINT and menu._layout().slots.size() == 13
	await _tap_key(KEY_D)
	await _tap_key(KEY_SPACE)
	check(on_paint and p.build_state == Player.BuildState.PAINTING and p.paint_color == String(ModelLoader.PAINT_PALETTE[1]["hex"]) and menu.visible,
		"Paint is the last group and picking its second swatch starts painting (%s %d '%s')" % [on_paint, p.build_state, p.paint_color])
	main.queue_free()
	await get_tree().process_frame


## #1177: the open bar works its building list out when something changes, not on every frame.
func _test_bar_reads_on_change() -> void:
	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	p.inventory = Inventory.new(8)
	p.open_menu()
	menu.focus = menu.card_ids().find("crate")
	await get_tree().process_frame
	menu._process(BuildMenu.REFRESH_SECONDS)
	var first := menu._now()
	for i in 10:
		menu._process(0.0)
		menu.dock_rect()
		menu.slot_at(Vector2.ZERO)
	var kept := menu._now() == first
	menu.set_group("make")
	var followed := menu.selected_slot() == 0 and menu._now() != first and menu._now().tab == "make"
	check(kept and followed, "the open bar is read once while nothing changes, and again for a new selection (%s %s)" % [kept, followed])

	await get_tree().process_frame
	var draws := [0]
	menu.draw.connect(func() -> void: draws[0] += 1)
	menu.set_group("base")
	menu.dock_rect()  # the HUD or the mouse may read the new selection before the bar's own frame
	await get_tree().process_frame
	await get_tree().process_frame
	check(draws[0] == 1, "a new selection is drawn at once, and once (%d)" % draws[0])

	menu.focus = menu.card_ids().find("crate")
	menu._process(BuildMenu.REFRESH_SECONDS)
	var crate := func() -> Dictionary: return menu._now().open[menu.selected_slot()]
	var short: bool = BuildMenu.is_dimmed(crate.call()) and not menu._now().card.costs[0].ok
	p.inventory.add("regolith", 8)
	await get_tree().create_timer(0.2).timeout
	var paid: bool = not BuildMenu.is_dimmed(crate.call()) and menu._now().card.costs[0].ok
	check(short and paid, "picked-up rock shows on the crate's card and icon within 0.2 s (%s %s)" % [short, paid])
	main.queue_free()
	await get_tree().process_frame


## The open group's slots stand on a row over the group buttons, in one panel, at full size where there is room.
func _test_bar_rows() -> void:
	var main := await _fresh_run()
	var p: Player = main.get_node("Logic/Objects/Player1")
	var menu: BuildMenu = p.menu
	for item_id: String in Items.ITEMS:
		main.world.note_item(item_id)
	p.open_menu()
	await get_tree().process_frame
	var bad: Array[String] = []
	for group: String in menu.tab_ids():
		menu.set_group(group)
		for wide: float in [1390.0, 640.0, 300.0]:
			menu.room = Vector2(12.0, 12.0 + wide)
			menu._place_dock(Vector2(1600, 900))
			var lay := menu._layout()
			var bar := Rect2(Vector2.ZERO, lay.size)
			var tabs: Array[Rect2] = []
			for t: Dictionary in lay.tabs:
				tabs.append(t.rect)
			var slots: Array[Rect2] = lay.slots
			var at := "%s at %.0f px" % [group, wide]
			if bar.size.x > wide:
				bad.append("%s is %.0f px wide" % [at, bar.size.x])
			for r: Rect2 in slots + tabs:
				if not bar.encloses(r):
					bad.append("%s has a button outside the bar" % at)
			for slot in slots:
				if slot.end.y >= lay.divider or tabs[0].position.y <= lay.divider or slot.size.x < BuildMenu.MIN_SLOT:
					bad.append("%s has a slot of %s at %s" % [at, slot.size, slot.position])
				if wide > 1000.0 and (slot.size != Vector2.ONE * BuildMenu.SLOT or slot.position.y != slots[0].position.y):
					bad.append("%s is not one row of full slots" % at)
			if slots[0].position.x != tabs[0].position.x:
				bad.append("%s: the rows start at different x" % at)
	check(bad.is_empty(), "every group's slots stand over the group buttons, full size with room and 40 px or more without (%s)" % [bad])
	main.queue_free()
	await get_tree().process_frame


func _click_bar(menu: BuildMenu, slot: int) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var slots: Array[Rect2] = menu._layout().slots
	click.position = slots[slot].get_center()
	menu._gui_input(click)


## Holds a key over two physics frames so the player's polled input sees it.
func _tap_key(key: int) -> void:
	for down: bool in [true, false]:
		_hold_key(key, down, false)
		await get_tree().physics_frame
		await get_tree().physics_frame
	await get_tree().process_frame


## One line per HUD rect an open bar or its card meets, and per slot under 40 px, at every view and backpack tier.
func _dock_overlaps(main: Node, views: Array[Vector2]) -> Array[String]:
	var hud: CanvasLayer = main.hud
	var strip: AlertStrip = hud.alert_strip
	# The widest the alert row can get: MAX_SHOWN icons and the "+N" chip.
	strip.size = Vector2((Alerts.MAX_SHOWN + 1) * (AlertStrip.ICON + AlertStrip.GAP) - AlertStrip.GAP, AlertStrip.ICON)
	var out: Array[String] = []
	for view in views:
		for tier in Gear.max_tier("backpack") + 1:
			for p: Player in hud.players:
				p.wear("backpack", tier)
			hud._fit_bars(view)
			for group: String in hud.menus[0].tab_ids():
				for m: BuildMenu in hud.menus:
					m.set_group(group)
					m._place_dock(view)
				var rects := {
					"minimap": hud.minimap_rect(view),
					"alerts": Rect2(Vector2(strip._left_edge(), strip._top_edge()), strip.size),
				}
				for i in hud.bars.size():
					var bar: InventoryBar = hud.bars[i]
					if bar.visible:
						rects["inventory %d" % (i + 1)] = Rect2(bar.position, bar.size)
				for i in hud.menus.size():
					var m: BuildMenu = hud.menus[i]
					if not m.visible:
						continue
					var dock := m.dock_rect()
					var at := "%s, %s, tier %d" % [view, group, tier]
					if not Rect2(Vector2.ZERO, view).encloses(dock):
						out.append("%s off screen at %s" % [m.name, at])
					for slot: Rect2 in m._layout().slots:
						if slot.size.x < BuildMenu.MIN_SLOT:
							out.append("%s slot %.0f px at %s" % [m.name, slot.size.x, at])
					for other: String in rects:
						if dock.intersects(rects[other]):
							out.append("%s meets %s at %s" % [m.name, other, at])
	return out


## Counts of every item in the inventory, for exact refund checks.
func _inv_counts(inv: Inventory, items: Array) -> Dictionary:
	var out := {}
	for item: String in items:
		out[item] = inv.count(item)
	return out


func _test_drag_undo() -> void:
	var tag := "drag/undo: "
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	GameClock.set_speed_index(0)
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cost: Dictionary = Buildings.def("crate").cost
	var items: Array = cost.keys()
	# the cell list of a drag is a gapless line that ends at the target
	var line := Player.drag_cells(Vector2i(0, 0), Vector2i(5, 2))
	check(line.size() == 7 and line.back() == Vector2i(5, 2), tag + "a drag line reaches its target in 7 steps (%s)" % [line])
	var prev := Vector2i.ZERO
	var gapless := true
	for c in line:
		gapless = gapless and (absi(c.x - prev.x) + absi(c.y - prev.y)) == 1
		prev = c
	check(gapless, tag + "a drag line has no gaps or diagonal jumps")
	check(Player.drag_cells(Vector2i(3, 3), Vector2i(3, 3)).is_empty(), tag + "no movement drags nothing")
	# a free straight row of cells
	var row_start := Vector2i(-1, -1)
	var found := false
	for r in range(4, 30):
		for dx in range(-r, r + 1):
			var c := world.gen.spawn_cell + Vector2i(dx, r)
			var ok := true
			for i in 6:
				ok = ok and world.placement_error("crate", c + Vector2i(i, 0)) == ""
			if ok and not found:
				row_start = c
				found = true
	check(found, tag + "found a free row of 6 cells")
	p.global_position = world.center_of(row_start + Vector2i(0, -2))
	p.inventory = Inventory.new(8)
	for item: String in items:
		p.inventory.add(item, cost[item] * 4 + 1)  # pays for four crates and a bit
	var start := _inv_counts(p.inventory, items)
	p.start_placing("crate")
	p.cursor_cell = row_start
	p.place_here()
	check(world.building_at(row_start) != null, tag + "the press places the first building")
	var built := p.drag_place_to(row_start + Vector2i(5, 0))
	check(built == 3, tag + "dragging stops when the fourth is unaffordable (built %d more)" % built)
	check(world.building_at(row_start + Vector2i(3, 0)) != null and world.building_at(row_start + Vector2i(4, 0)) == null,
		tag + "the row has four crates and then a gap")
	var spent := _inv_counts(p.inventory, items)
	for item: String in items:
		check(start[item] - spent[item] == cost[item] * 4, tag + "each of four crates was charged once (%s)" % item)
	# undo takes the whole stroke back, exactly
	check(p.can_undo() and p.undo_last(), tag + "undo works after a drag")
	var back := _inv_counts(p.inventory, items)
	check(back == start, tag + "undo of the stroke refunds exactly what it cost")
	check(world.building_at(row_start) == null and world.building_at(row_start + Vector2i(3, 0)) == null, tag + "the whole stroke is gone")
	check(not p.undo_last(), tag + "undo is one step deep")
	# blocked cells are skipped, not charged
	p.inventory = Inventory.new(8)
	for item: String in items:
		p.inventory.add(item, cost[item] * 6)
	world.place_building("crate", row_start + Vector2i(2, 0))
	p.cursor_cell = row_start
	p.place_here()
	var b2 := p.drag_place_to(row_start + Vector2i(4, 0))
	check(b2 == 3 and p.inventory.count(items[0]) == cost[items[0]] * 6 - cost[items[0]] * 4, tag + "an occupied cell is skipped without a charge")
	p.undo_last()
	check(world.building_at(row_start + Vector2i(2, 0)) != null, tag + "undo leaves buildings it did not place")
	world.remove_building(row_start + Vector2i(2, 0))
	# removal: contents and exact cost come back
	var b := world.place_building("crate", row_start)
	b.storage.add("regolith", 7)
	p.close_build()
	p.inventory = Inventory.new(8)
	var before := _inv_counts(p.inventory, items)
	p.demolish_at(row_start)
	check(world.building_at(row_start) == null and _inv_counts(p.inventory, items)[items[0]] == before[items[0]] + cost[items[0]], tag + "removal refunds the cost")
	check(p.undo_last(), tag + "the removal can be undone")
	var again := world.building_at(row_start)
	check(again != null and again.storage.count("regolith") == 7, tag + "undo of a removal restores the contents")
	check(_inv_counts(p.inventory, items) == before, tag + "undo of a removal charges exactly what the removal refunded")
	# a removal cannot be undone when the cell was taken or it cannot be paid for
	p.demolish_at(row_start)
	p.inventory = Inventory.new(8)
	check(not p.undo_last() and world.building_at(row_start) == null, tag + "undo of a removal needs the cost")
	# undo is per player and does not survive a load
	var p2 := Player.new()
	check(not p2.can_undo(), tag + "another player has their own (empty) undo")
	p2.free()
	p.inventory.add(items[0], cost[items[0]] * 2)
	p.start_placing("crate")
	p.cursor_cell = row_start
	p.place_here()
	check(p.can_undo(), tag + "a placement is undoable")
	world.restore_count += 1
	check(not p.can_undo(), tag + "a loaded save clears the undo step")
	# ghost: the reason and per-cell colour
	p.cursor_cell = row_start
	check(p.ghost_error() == "Something is already here" and not p.ghost_cell_ok(row_start), tag + "the ghost says why (occupied) and marks the cell")
	p.close_build()
	check(not InputMap.action_get_events("p1_undo").is_empty(), tag + "undo is bound")
	check(main.hud.help_text().contains("Undo"), tag + "the help text mentions undo")
	main.queue_free()
	await get_tree().process_frame


func _test_build_ghost_cost() -> void:
	# 1. Compact have/need formatting: missing items colored red/coral, affordable items neutral/bright.
	var parts := BuildGhost.format_cost_parts({"iron_plate": 4, "wood": 2}, func(id: String) -> int:
		return 2 if id == "iron_plate" else 3)
	check(parts.size() == 2, "ghost cost lists all required ingredients")
	check(parts[0].text == "Iron plate 2/4" and parts[0].missing and parts[0].color == BuildGhost.COST_MISSING,
		"missing ghost cost item uses have/need format and coral color (%s)" % str(parts[0]))
	check(parts[1].text == "Wood 3/2" and not parts[1].missing and parts[1].color == BuildGhost.COST_OK,
		"affordable ghost cost item uses have/need format and neutral color (%s)" % str(parts[1]))

	# 2. Placement hint shows for first 3 placements and hides afterward.
	var saved_count := GameSettings.buildings_placed
	var ghost := BuildGhost.new()
	GameSettings.buildings_placed = 0
	var show0 := ghost.placement_hint() == InputSetup.with_keys(BuildGhost.HINT_TEXT)
	GameSettings.buildings_placed = 2
	var show2 := ghost.placement_hint() == InputSetup.with_keys(BuildGhost.HINT_TEXT)
	GameSettings.buildings_placed = 3
	var hide3 := ghost.placement_hint() == ""
	GameSettings.buildings_placed = saved_count
	ghost.free()
	check(show0 and show2 and hide3,
		"ghost placement hint shows for first 3 placements and hides at 3+ (%s %s %s)" % [show0, show2, hide3])

	# 3. TagLayout keeps ghost tag clear of bottom dock and nearby building tag with zero overlap.
	var view := Vector2(1600.0, 900.0)
	var hud_constants := (load("res://scripts/ui/hud.gd") as Script).get_script_constant_map()
	var dock := TagLayout.dock_rect(view, hud_constants.TOAST_ROOM, hud_constants.MIN_BAR_CLEARANCE)
	var building_tag := Rect2(740.0, dock.position.y - 30.0, 120.0, 26.0)
	var ghost_tag := Rect2(720.0, dock.position.y - 10.0, 180.0, 56.0)
	var laid := TagLayout.resolve([building_tag, ghost_tag], [dock], Rect2(Vector2.ZERO, view))
	check(not laid[1].intersects(dock) and not laid[1].intersects(laid[0]),
		"ghost tag clears bottom dock and nearby building tag (%s, %s, %s)" % [laid[0], laid[1], dock])
