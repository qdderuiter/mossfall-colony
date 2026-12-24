extends "res://tests/test_base.gd"
## Build menu, hotbar, drag, undo and ghost cost.


func run() -> bool:
	await _test_build_menu_model()
	await _test_left_aligned_dock()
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
	_test_build_dock_layout(menu, p)
	main.queue_free()


## Build costs use the same map-wide storages for the menu and placement.
func _test_storage_costs() -> void:
	var main := await _fresh_shared_run()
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
	var header := p.menu._header_rows("crate")
	check(lines[0].have == 7 and Buildings.missing_text("crate", p.inventory, sources) == "Need 1 more Rock" and ghost_parts[0].have == 7 and header[0][1].text == "7/8 Rock", "info and ghost counts include silo stock and preserve the missing wording")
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
	main.coop.join(InputSetup.KEYS_RIGHT)
	main.coop.finish_join(main.coop.overlay.picker_choice())
	var p2: Player = main.coop.player(2)
	p2.inventory = Inventory.new(8)
	p.inventory.add("regolith", 8)
	check(p.menu.entries()[index].affordable and not p2.menu.entries()[index].affordable, "co-op menus count only their own player bag")
	silo.storage.add("regolith", 8)
	check(p2.menu.entries()[index].affordable, "shared silo stock contributes to the second player's menu")
	main.queue_free()
	await get_tree().process_frame


## The HUD cost line and quick hotbar count the player's own bag plus every crate and silo (#630).
func _test_hud_storage_costs() -> void:
	var main := await _fresh_shared_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	main.coop.join(InputSetup.KEYS_RIGHT)
	main.coop.finish_join(main.coop.overlay.picker_choice())
	var p2: Player = main.coop.player(2)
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
	var co_op_clash := false
	for slot in Player.HOTBAR_SIZE:
		for key: Key in BuildMenu.DIGIT_KEYS[2]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			event.pressed = true
			event.ctrl_pressed = true
			co_op_clash = co_op_clash or event.is_action("hotbar_%d" % (slot + 1))
	check(not co_op_clash, "player 2's keypad does not drive the hotbar")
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


## The build dock (#446): grouped grids, no scrolling, tab switching, 1-9 in open group, 1280x720 fit.
func _test_build_dock_layout(menu: BuildMenu, _p: Player) -> void:
	# 2. Active group lays cards out in rows of COLUMNS with no sideways scrolling.
	menu.set_group("base")
	var base_ids := menu.open_card_ids()
	var lay: Dictionary = menu._layout()
	var rects: Array[Rect2] = lay.rects
	var widest := 0.0
	for r in rects:
		widest = maxf(widest, r.end.x)
	check(rects.size() == base_ids.size() and widest <= BuildMenu.DOCK_MIN_W - BuildMenu.PAD,
		"base group shows all %d cards inside the dock with no scrolling" % base_ids.size())
	check(lay.tabs.size() == menu.group_ids().size(), "each non-empty group has a clickable tab")
	var no_overlap := true
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				no_overlap = false
	check(no_overlap, "grid cards never overlap")
	# 3. Switching groups via Q/E (jump_group) and set_group; 1-9 picks nth card in the open group.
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
	# 4. Fits 1280x720 without overlapping the top bar or the goal overlay.
	var goal_bottom := GoalOverlay.TOAST_Y + GoalOverlay.LINE_H + 60.0  # generous max with 2-line hint
	var max_top := 720.0 - BuildMenu.BOTTOM - menu.dock_height()
	menu.set_group("base")
	var base_top := 720.0 - BuildMenu.BOTTOM - menu.dock_height()
	check(max_top > goal_bottom and base_top > goal_bottom,
		"grouped grid fits 1280x720 clear of top bar and goal overlay (base top %.0f > %.0f)" % [base_top, goal_bottom])
	# 4b. With everything unlocked every group still fits the reserved two rows.
	var p_world: World = menu.player.world
	var saved_seen := p_world.seen_items.duplicate()
	for item_id: String in Items.ITEMS:
		p_world.note_item(item_id)
	menu.set_group("base")
	var tall_h := menu.dock_height()
	menu._place_dock()
	check(menu.open_card_ids().size() >= 7 and is_equal_approx(tall_h, BuildMenu.DOCK_H) and is_equal_approx(menu.size.y, tall_h),
		"all %d base cards fit the two reserved rows (%.0f)" % [menu.open_card_ids().size(), tall_h])
	# 5. Arrow navigation stays inside the open group grid.
	menu.set_group("base")
	var b0 := menu.focused_id()
	menu.move_focus(0, 1)
	check(menu.active_group() == "base" and menu.focused_id() != b0,
		"down moves to the next row inside the active group grid")
	p_world.seen_items = saved_seen
	menu.focus = 0
	# 6. De-cluttered dock (#577): <=2 header lines, relevant-now hints, <=main DOCK_H (306), paint bar collapsed by default.
	check(menu.header_line_count() == 2 and menu._header_rows("").is_empty(),
		"build dock header draws 2 lines for a focused building, none without (%d)" % menu.header_line_count())
	var hints := menu.visible_hints()
	check(hints.size() == 4 and hints.has("WASD move") and hints.has("Space place")
		and hints.has("R rotate") and hints.has("Esc leave"),
		"build dock shows only the 4 relevant-now hints (%s)" % [hints])
	var own_index := menu.player.player_index
	menu.player.player_index = 2
	var p2_hints := menu.visible_hints()
	menu.player.player_index = own_index
	check(hints[0] == "WASD move" and p2_hints[0] == "Arrows move",
		"each player's build dock names their own movement keys (%s / %s)" % [hints[0], p2_hints[0]])
	menu.player.player_index = 2
	InputSetup.bind_player(2, [InputSetup.pad_device(1)])  # pad only: proves the names follow the input map
	var pad_hints := menu.visible_hints()
	InputSetup.reset_bindings()
	menu.player.player_index = own_index
	check(p2_hints.slice(1) == PackedStringArray(["Enter place", "End rotate", "Backspace leave"])
		and pad_hints.slice(1) == PackedStringArray(["A place", "RS rotate", "B leave"]),
		"each player's build dock names their own place, rotate and leave keys (%s / %s)" % [p2_hints, pad_hints])
	const MAIN_DOCK_H := 306.0
	check(BuildMenu.DOCK_H <= MAIN_DOCK_H,
		"build dock height does not grow vs main (%.0f <= %.0f)" % [BuildMenu.DOCK_H, MAIN_DOCK_H])
	menu.paint_expanded = false
	menu.player.build_state = Player.BuildState.MENU
	check(not menu.is_paint_expanded() and menu.visible_paint_controls() == 1
		and menu.paint_swatch_at(menu.paint_swatch_rects()[0].get_center()) == -1,
		"paint bar collapses to one compact control when not painting")
	menu.paint_expanded = true
	check(menu.is_paint_expanded() and menu.visible_paint_controls() == 1 + ModelLoader.PAINT_PALETTE.size() + 1
		and menu.paint_swatch_at(menu.paint_swatch_rects()[0].get_center()) == 0,
		"paint bar expands to show toggle, 12 swatches, and Reset")
	# Click path: the collapsed Paint pill toggles paint_expanded through _gui_input.
	menu.paint_expanded = false
	var pill_click := InputEventMouseButton.new()
	pill_click.button_index = MOUSE_BUTTON_LEFT
	pill_click.pressed = true
	pill_click.position = menu.paint_toggle_rect().get_center()
	menu._gui_input(pill_click)
	var opened_by_click := menu.paint_expanded
	menu._gui_input(pill_click)
	check(opened_by_click and not menu.paint_expanded,
		"clicking the Paint pill expands the bar, a second click collapses it")
	menu.paint_expanded = false
	menu.player.build_state = Player.BuildState.NONE
	menu.focus = 0


## #585: a bottom-left dock whose cards and tabs keep one left origin, no taller than before, clear of the HUD.
func _test_left_aligned_dock() -> void:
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
		"player 1's dock and the settler card are never open together: the one asked for last wins")
	p.open_menu()
	menu._process(0.0)
	var views: Array[Vector2] = [Vector2(1280, 720), Vector2(1600, 900)]
	var off_origin: Array[String] = []
	var too_tall: Array[String] = []
	for view in views:
		for group in menu.group_ids():
			menu.set_group(group)
			menu._place_dock(view)
			var lay: Dictionary = menu._layout()
			var card: Rect2 = lay.rects[0]
			var tab: Rect2 = lay.tabs[0].rect
			if menu.position.x != BuildMenu.MARGIN or card.position.x != BuildMenu.PAD or tab.position.x != BuildMenu.PAD:
				off_origin.append("%s %s: dock %.0f card %.0f tab %.0f" % [view, group, menu.position.x, card.position.x, tab.position.x])
			if menu.size.y > BuildMenu.DOCK_H:
				too_tall.append("%s %s: %.0f" % [view, group, menu.size.y])
	check(menu.group_ids().size() == Buildings.CATEGORIES.size() and off_origin.is_empty(),
		"first card and first tab sit on the dock's left padding on every tab and resolution %s" % [off_origin])
	const MAIN_DOCK_H := 306.0
	check(BuildMenu.DOCK_H <= MAIN_DOCK_H and too_tall.is_empty(),
		"the dock is no taller than main's on any tab (%.0f <= %.0f) %s" % [BuildMenu.DOCK_H, MAIN_DOCK_H, too_tall])
	var bad := _dock_overlaps(main, views)
	var second := GameSession.character_for(2)
	main.spawn_player(2, second.suit, second.accent)
	hud.players[1].build_state = Player.BuildState.MENU
	hud.menus[1]._process(0.0)
	bad.append_array(_dock_overlaps(main, views))
	check(bad.is_empty(), "open docks clear the inventory bars, the wrapped bar, the hotbar, alerts and minimap, solo and co-op %s" % [bad])
	main.queue_free()
	await get_tree().process_frame


## One line per HUD rect an open dock meets, at every view and backpack tier (the top tier wraps the bar).
func _dock_overlaps(main: Node, views: Array[Vector2]) -> Array[String]:
	var hud: CanvasLayer = main.hud
	var strip: AlertStrip = hud.alert_strip
	# The tallest the alert column can get: MAX_SHOWN icons and the "+N" chip.
	strip.size = Vector2(AlertStrip.ICON, (Alerts.MAX_SHOWN + 1) * (AlertStrip.ICON + AlertStrip.GAP) - AlertStrip.GAP)
	var out: Array[String] = []
	for view in views:
		for tier in Gear.max_tier("backpack") + 1:
			for p: Player in hud.players:
				p.wear("backpack", tier)
				p.remember_building("crate")
			hud._fit_bars(view)
			for group: String in Buildings.CATEGORIES:
				for m: BuildMenu in hud.menus:
					m.set_group(group)
					m._place_dock(view)
				var hotbar_size := QuickHotbar.frame_size(Player.HOTBAR_SIZE)
				var rects := {
					"minimap": hud.minimap_rect(view),
					"hotbar": Rect2(Vector2(hud.hotbar.left, hud.hotbar.bottom - hotbar_size.y), hotbar_size),
					"alerts": Rect2(Vector2(strip._left_edge(), AlertStrip.POS.y), strip.size),
				}
				if hud.settler_card.visible:
					var card_ui: SettlerCard = hud.settler_card
					var card_anchor := view * Vector2(card_ui.anchor_left, card_ui.anchor_top)  # anchored like the minimap, so placed per view
					rects["settler card"] = Rect2(card_anchor + Vector2(card_ui.offset_left, card_ui.offset_top), card_ui.size)
				for i in hud.bars.size():
					var bar: InventoryBar = hud.bars[i]
					rects["inventory %d" % (i + 1)] = Rect2(bar.position, bar.size)
				for m: BuildMenu in hud.menus:
					var dock := Rect2(m.position, m.size)
					var at := "%s, %s, tier %d, %d players" % [view, group, tier, hud.players.size()]
					if not Rect2(Vector2.ZERO, view).encloses(dock):
						out.append("%s off screen at %s" % [m.name, at])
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
	check(InputMap.has_action("p1_undo") and InputMap.has_action("p2_undo"), tag + "undo is bound for both players")
	check(main.hud.help_text().contains("undo") and main.hud.help_text().contains("row"), tag + "the help text mentions undo and dragging")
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
	var dock := TagLayout.dock_rect(view, BuildMenu.DOCK_H, BuildMenu.BOTTOM)
	var building_tag := Rect2(740.0, dock.position.y - 30.0, 120.0, 26.0)
	var ghost_tag := Rect2(720.0, dock.position.y - 10.0, 180.0, 56.0)
	var laid := TagLayout.resolve([building_tag, ghost_tag], [dock], Rect2(Vector2.ZERO, view))
	check(not laid[1].intersects(dock) and not laid[1].intersects(laid[0]),
		"ghost tag clears bottom dock and nearby building tag (%s, %s, %s)" % [laid[0], laid[1], dock])
