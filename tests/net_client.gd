extends Node
## The joining game of tests/features/test_net_session.gd, which starts this scene as a second process:
##   godot --headless --path . res://tests/net_client.tscn -- port=<port> out=<file> [block_ms=<ms>] [stall_load=1] [refused=1] [host=1] [install=<name>] [watchdog=<s>]
## Joins 127.0.0.1 and writes what it got to `out` with store_var. `refused=1` tries every mismatch instead.
## `stall_load=1` stays in the loading of the colony, still running frames, and writes once it is there.
## `host=1` hosts a run of its own instead and writes its port, for a test that kills the host.
## `watchdog=<s>`: it quits this long after its start or the last question, so it does not outlive a test run that died.
## `install=<name>` keeps settings, and so the install id, apart from the other clients of this user folder.
## While `out` exists, a file `<out>.ask` is answered in `<out>.reply`: "movers" with what moves here
## (tests/features/test_mover_stream.gd), "built" and "meddle" with what is built and what time it is
## (tests/features/test_building_stream.gd), "world" with the map and what lies on it
## (tests/features/test_world_events.gd), "sections" with the records and toasts and "open_stats" after opening the
## statistics panel (tests/features/test_section_stream.gd), "do <act> [arguments]" with what this side's player was told,
## after using that panel or key here, and "screen" with what this side's own player has open
## (tests/features/test_requests.gd), "menu" with the scene this side is in, its notice, whether it has any save and
## when it showed that it waits for the host and lost it
## (tests/features/test_net_session.gd), "trail" with where this side's own colonist was at the start of each physics
## tick since "mark" (tests/features/test_prediction.gd).

const TEST_SAVE_DIR := "user://test_saves"
const LOOPBACK := "127.0.0.1"
const WATCHDOG_SECONDS := 150.0  # the test kills this process; this is for a test run that died itself
const WARM_UP_SECONDS := 3.0  # before a block; see PING_MS in the test
const CRAWL_STEP_MS := 5  # what each node of a slow load costs
const SETTLE_SECONDS := 2.0  # a dropped connection shows within this time after a block


## What moves in a run; the test asks the host's and the client's the same way.
class Movers:
	## Everything that moves in the run of `main`, under names that are the same on a host and on its client:
	## {at: name -> position, cargo: drone name -> item, visitor: its name or "", drone_models: drones the view draws}.
	static func of(main: Node) -> Dictionary:
		var world: World = main.world
		var at := {}
		var cargo := {}
		for p: Player in main.coop.players():
			at["player %d" % p.player_index] = p.global_position
			if p.buddy != null:
				at["buddy %d" % p.player_index] = p.buddy.global_position
		for d: Drone in main.get_tree().get_nodes_in_group("drones"):
			if d.is_queued_for_deletion():
				continue
			var label := str(d.name)  # a copy without a hub is named after it
			if d.hub != null:
				label = "Drone_%d_%d_%d" % [d.hub.cell.x, d.hub.cell.y, d.hub.drones.find(d)]
			at[label] = d.global_position
			cargo[label] = d.cargo_id if d.cargo > 0 else ""
		for t: Truck in world.haul.trucks():
			at["truck %s" % HaulRoutes.home_of(t)] = t.global_position
		for s: Settler in main.get_tree().get_nodes_in_group("settlers"):
			if not s.is_queued_for_deletion():
				at["settler " + s.settler_name] = s.global_position
		for i in world.fauna.animals.size():
			at["animal %d" % i] = world.fauna.position_of(world.fauna.animals[i])
		var visitor := world.colony.visitor
		return {"at": at, "cargo": cargo, "visitor": visitor.settler_name if visitor != null else "",
			"residents": world.colony.settlers.size(), "drone_models": main.views.drones._drones.size()}


## What is built in a run and what its power networks hold; the test asks the host's and the client's the same way.
class Built:
	## Anchor cell -> to_save() without the running timers.
	static func of(world: World) -> Dictionary:
		var out := {}
		for cell: Vector2i in world.buildings:
			var record: Dictionary = (world.buildings[cell] as Building).to_save()
			for key: String in Building.CLOCKS:
				record.erase(key)
			out[cell] = record
		return out

	## First member cell -> [member cells, supply, demand, stored, capacity, ratio].
	static func nets(world: World) -> Dictionary:
		var out := {}
		for net: PowerGrid.Net in world.power.nets:
			var cells: Array = net.members.map(func(b: Building) -> Vector2i: return b.cell)
			cells.sort()
			out[cells[0]] = [cells, net.supply, net.demand, net.stored, net.capacity, net.ratio]
		return out


## The map's state in a run; the test asks the host's and the client's the same way.
class Map:
	## {snapshot: World.snapshot(), drops: Pickup.to_stream() of each, falling: the meteor in the air,
	## bags: how many of `item` each player carries}.
	static func of(main: Node, item := "regolith") -> Dictionary:
		var world: World = main.world
		var drops: Array = []
		for p: Pickup in main.get_tree().get_nodes_in_group("pickups"):
			if not p.is_queued_for_deletion():
				drops.append(p.to_stream())
		var bags: Array = main.coop.players().map(func(p: Player) -> int: return p.inventory.count(item))
		return {"snapshot": world.snapshot(), "drops": drops, "falling": world.falling_meteor(), "bags": bags}


## The records of a run; the test asks the host's and the client's the same way.
class Sections:
	## {players: index -> bag, gear, hotbar and bot, goals, daily, letters, colony: to_save() with the settlers by name,
	## activities: name -> what a settler card says, chapter: the open one, seen, fish, prospected, stats, identity, called}.
	static func of(main: Node) -> Dictionary:
		var world: World = main.world
		var players := {}
		for p: Player in main.coop.players():
			var kit := p.to_save()
			for key: String in ["x", "y", "facing", "character", "name"]:
				kit.erase(key)
			for key: String in ["x", "y", "hold"]:
				(kit.buddy as Dictionary).erase(key)
			players[p.player_index] = kit
		var colony := world.colony.to_save()
		(colony.settlers as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name < b.name)
		var activities := {}
		for s: Settler in world.colony.settlers:
			activities[s.settler_name] = s.activity_text()
		var seen := world.seen_items.keys()
		seen.sort()
		var fish := world.caught_fish.keys()
		fish.sort()
		return {"players": players, "goals": main.goals.to_save(), "chapter": main.goals.current_chapter(), "daily": world.daily.to_save(),
			"letters": world.letters.to_save(), "colony": colony, "activities": activities, "seen": seen, "fish": fish,
			"prospected": world.prospected.duplicate(), "stats": main.stats.to_save(), "identity": world.colony_identity(),
			"called": Weather.called.duplicate(), "survey_map": [world.survey_map.has_map(), main.hud.minimap.visible]}

	## Everything that puts a toast on the screen of the run of `main`, appended to `log` as it happens.
	static func note_toasts(main: Node, log: Array) -> void:
		var world: World = main.world
		main.goals.goal_done.connect(func(g: Dictionary, _reward: Dictionary) -> void: log.append("goal " + str(g.id)))
		main.goals.medal_earned.connect(func(m: Dictionary) -> void: log.append("medal " + str(m.id)))
		world.colony.visitor_arrived.connect(func(s: Settler) -> void: log.append("arrival " + s.settler_name))
		world.colony.visitor_asked.connect(func(s: Settler) -> void: log.append("still waiting " + s.settler_name))
		world.colony.milestones.reached.connect(func(row: Dictionary) -> void: log.append("stage " + str(row.name)))
		world.item_picked_up.connect(func(p: Player, item: String, count: int) -> void:
			log.append("pickup %d %s %d" % [p.player_index, item, count]))


## Uses this side's panels and keys, as the player sitting here would.
class Panels:
	const SEAT := 2
	const NO_ACT := 999
	const TAP_SECONDS := 0.1
	const DRAG_CELLS := 4  # cursor moves of a "drag", one cell down each
	const LIE_PX := 2000.0  # how far this side moves its own copy of the colonist, and how hard it says it walks

	## `what` is an act and its arguments, separated by spaces.
	static func use(main: Node, what: String) -> void:
		var world: World = main.world
		var me: Player = main.coop.player(main.seat)
		var bar: InventoryBar = main.hud.bars[0]  # only its own colonist has a bar here
		var words := what.split(" ")
		var cell := Vector2i(int(words[-2]), int(words[-1])) if words.size() > 2 else Player.NO_CELL
		match words[0]:
			"save":
				main.autosave()
			"save_settings":
				GameSettings.save()
			"pause_key":
				var press := InputEventAction.new()
				press.action = "game_pause"
				press.pressed = true
				GameClock._unhandled_input(press)
			"menu_open":
				main.pause_menu.open()
			"menu_close":
				main.pause_menu.close()
			"auto_pause":  # this side's setting is on, and a settler arrives
				GameSettings.auto_pause_arrival = true
				GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ARRIVAL, "", "Mine")
			"accept_visitor", "wait_visitor":
				main.hud.show_settler(world.colony.visitor)
				var card: SettlerCard = main.hud.settler_card
				(card.accepted if words[0] == "accept_visitor" else card.waited).emit()
			"auto_jobs":
				main.hud.work_panel.open(world)
				main.hud.work_panel.auto_box.button_pressed = words[1] == "on"
			"job":
				main.hud.work_panel.choose(world.colony.settlers[0], words[1])
			"route_from", "route_to":
				main.hud.work_panel.set_route_end(world.colony.settlers[0], words[0] == "route_to", cell)
			"rename_settler":
				main.hud.show_settler(world.colony.settlers[0])
				main.hud.settler_card.confirm_rename("  %s  " % words[1])
			"move_stack":
				_click(bar, bar.slot_rect(int(words[1])), true)
			"sort_bag":
				_click(bar, bar.sort_rect(), false)
			"equip":
				_click(bar, bar.slot_rect(int(words[1])), false)
			"hotbar":
				me.use_hotbar(int(words[1]))
			"claim_task":
				LogScreen.claim_task(main.hud.colony_log.player, int(words[1]))
			"claim_gift":
				MailboxScreen.claim_letter_gift(main.hud.mailbox_dialog.player, words[1])
			"identity":
				_edit_colony(main.pause_menu, words[1], int(words[2]), int(words[3]))
			"place":
				me.start_placing(words[1])
				me.cursor_cell = cell
				me.place_here()
			"close_build":
				me.close_build()
			"ask_demolish":
				world.requests.ask(Requests.Act.DEMOLISH, [cell], me)
			"press":
				me.press_on(world.building_at(cell), words[1])
			"shift_use":
				me.press_on(world.building_at(cell), "use", true)
			"write_name":
				main.hud.name_dialog.input.text = words[1]
				main.hud.name_dialog.confirm()
			"panel_button":  # a click on a button of the open building panel, by its name on the page or its text
				_click_panel_button(me.building_panel, words[1])
			"bag_slot":
				me.press_slot(int(words[1]))
			"recipe":
				MachineScreen.pick_recipe(me, world.building_at(cell) as Machine, words[1])
			"pretend":  # this side now believes the bag holds what `words[1]` costs
				for item: String in Buildings.def(words[1]).cost:
					me.inventory.add(item, Buildings.def(words[1]).cost[item])
			"cheat":
				_cheat(world, me, cell)
			"tap":  # a short press of a real key
				_key(words[1], true)
				main.get_tree().create_timer(TAP_SECONDS).timeout.connect(_key.bind(words[1], false))
			"hold":
				_key(words[1], true)
			"release":
				_key(words[1], false)
			"mouse_hold", "mouse_release":
				_mouse(main, cell, words[0] == "mouse_hold")
			"click":
				_press_mouse(me, cell, true)
			"stroke":  # pressed on `cell` and dragged to the one below it
				_press_mouse(me, cell, true)
				await main.get_tree().physics_frame
				await main.get_tree().physics_frame  # the first one is the frame that takes the press
				_press_mouse(me, cell + Vector2i.DOWN, false)
			"drag":  # pressed on `cell`, then moved down a cell per physics frame
				_press_mouse(me, cell, true)
				await main.get_tree().physics_frame
				for i in DRAG_CELLS:
					await main.get_tree().physics_frame
					_press_mouse(me, cell + Vector2i.DOWN * (i + 1), false)
			"row":  # a stroke request from the cell in the last two words to the one before them
				var to := Vector2i(int(words[-4]), int(words[-3]))
				world.requests.ask(Requests.Act.PLACE_ROW, ["crate", to, 0, cell], me)
			"settler_card":
				main.hud.show_settler(world.colony.settlers[0])
			"card":  # the mouse over that card of the build dock
				me.menu.focus = me.menu.card_ids().find(words[1])
			"swatch":
				me.start_painting(words[1])
			"drag_stack":
				me.drag_stack(int(words[1]), int(words[2]))
			"lie":  # about where it is, what it wears and how fast it goes
				me.global_position += Vector2(LIE_PX, LIE_PX)
				me.gear.boots = Gear.max_tier("boots")
				world.requests._session.movers.holding.rpc_id(1, 0, Vector2(NAN, 0), Vector2.ZERO, 0)
				world.requests._session.movers.holding.rpc_id(1, 0, Vector2(LIE_PX, 0), Vector2.ZERO, 0)
			"wear_best_tool":  # on this side only
				me.gear.tool = Gear.max_tier("tool")

	## What the player sitting here has on screen.
	static func screen(main: Node) -> Dictionary:
		var me: Player = main.coop.player(main.seat)
		return {"dock": me.menu.visible, "placing": me.placing_id, "ghost": (main.views._players[me].ghost as BuildGhost).visible,
			"ghost_error": me.ghost_error(), "recipes": me.panel_building.cell if me.panel_building != null else Player.NO_CELL,
			"upgrade_focused": me.building_panel.page != null and me.building_panel.page.upgrade != null
				and me.building_panel.focused == me.building_panel.page.upgrade.button,
			"panel_name": me.building_panel._name.text if me.screen is BuildingScreen else "",
			"panel_state": me.building_panel.page.state_text() if me.building_panel.page != null else "",
			"panel_texts": me.building_panel.find_children("*", "Label", true, false).filter(func(l: Label) -> bool:
				return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text),
			"reader": main.hud.mailbox_dialog.visible, "target": me.target_cell, "scan_range": me.scanner.pulse_range,
			"ore": me.scanner.choice, "arrow": me.scanner.arrow_target, "marks": DepositList.marked_cells(main.world),
			"settler_card": main.hud.settler_card.visible, "goal_hint_hidden": main.hud.goal_overlay._menu_open(),
			"trade": me.trade_open, "mail": _mail(main), "board": me.board_open and main.hud.colony_log.visible}

	## What floats above the mailbox on this side, {} when nothing does.
	static func _mail(main: Node) -> Dictionary:
		var marker := (main.world as World).find_building(Letters.MAILBOX_ID).get_node("RewardMarker") as RewardMarker
		return marker._shown if marker.card.visible else {}

	static func _key(action: String, down: bool) -> void:
		if action.contains("_aim_"):  # only a stick has these, no key
			if down:
				Input.action_press(action)
			else:
				Input.action_release(action)
			return
		var event := InputEventKey.new()
		event.physical_keycode = InputSetup.keys_of(action)[0] as Key
		event.pressed = down
		Input.parse_input_event(event)

	## The real left button, put down or lifted where `cell` shows on this screen.
	static func _mouse(main: Node, cell: Vector2i, down: bool) -> void:
		var world: World = main.world
		var px := world.center_of(cell)
		var at: Vector2 = main.camera.unproject_position(Space.to_3d(px, world.terrain_view.height_at_px(px)))
		at = main.get_viewport().get_final_transform() * at  # input arrives in window pixels, and a headless window is tiny
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.global_position = at
		Input.parse_input_event(motion)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)

	## One frame with the mouse button down over `cell`, just now or still; a headless game has no mouse position of its own.
	static func _press_mouse(me: Player, cell: Vector2i, just_now: bool) -> void:
		var frame := PlayerInput.new()
		frame.mouse_left_pressed = just_now
		frame.mouse_left = true
		frame.cursor_cell = cell
		me.inject_input(frame)

	static func _click(bar: InventoryBar, at: Rect2, shift: bool) -> void:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.shift_pressed = shift
		click.position = at.get_center()
		bar._gui_input(click)

	## `id` is a button's name on the page, "name:place" for one of a row of tiles, its text, or a recipe.
	static func _click_panel_button(panel: BuildingPanel, id: String) -> void:
		panel.sync()
		if id.contains(":"):
			((panel.page.get(id.get_slice(":", 0)) as Array)[int(id.get_slice(":", 1))] as PanelButton).pressed.emit()
			return
		var buttons := panel.find_children("*", "PanelButton", true, false)
		var at := buttons.find_custom(func(b: PanelButton) -> bool:
			return b == panel.page.get(id) or b.text == id or (b is RecipeCard and (b as RecipeCard).recipe == id))
		panel.focus_on(buttons[at])  # as the mouse does on its way to a click
		(buttons[at] as PanelButton).pressed.emit()

	static func _edit_colony(menu: PauseMenu, colony_name: String, emblem: int, palette: int) -> void:
		menu.open()
		menu._show_colony_editor()
		menu._colony_edit_name.text = colony_name
		menu._colony_edit_emblem = emblem
		menu._colony_edit_palette = palette
		for button: NeonButton in menu.find_children("*", "NeonButton", true, false):
			if button.text == "APPLY":
				button.pressed.emit()
		menu.close()

	## Requests no panel of the game would send; `far` is a storage out of this player's reach.
	static func _cheat(world: World, me: Player, far: Vector2i) -> void:
		var requests := world.requests
		var here := world.cell_of(me.global_position)
		var settler := requests.settler_id(world.colony.settlers[0])
		var held: Dictionary = me.inventory.slots[0]
		var near := world.find_building("crate").cell
		for row: Array in [
			[1, Requests.Act.SORT_BAG, []],  # the host's bag
			[1, Requests.Act.PLACE, ["crate", here + Vector2i(2, 2), 0, Player.NO_CELL]],
			[SEAT, NO_ACT, []],
			[SEAT, Requests.Act.JOB, []],
			[SEAT, Requests.Act.JOB, ["1", 2]],
			[SEAT, Requests.Act.JOB, [settler, "king"]],
			[SEAT, Requests.Act.JOB, [NO_ACT, "farmer"]],
			[SEAT, Requests.Act.ROUTE, [settler, true, here]],
			[SEAT, Requests.Act.MOVE_STACK, [-1, held.id, far, true, false, false]],
			[SEAT, Requests.Act.MOVE_STACK, [0, "circuit", far, true, false, false]],
			[SEAT, Requests.Act.MOVE_STACK, [0, held.id, far, true, false, false]],
			[SEAT, Requests.Act.EQUIP, [NO_ACT, "tool_mk3"]],
			[SEAT, Requests.Act.EQUIP, [0, "tool_mk3"]],
			[SEAT, Requests.Act.HOTBAR, [-1]],
			[SEAT, Requests.Act.CLAIM_TASK, [-1]],
			[SEAT, Requests.Act.CLAIM_GIFT, ["none"]],
			[SEAT, Requests.Act.PLACE, ["crash_pod", here + Vector2i(2, 2), 0, Player.NO_CELL]],
			[SEAT, Requests.Act.PLACE, ["nothing", here + Vector2i(2, 2), 0, Player.NO_CELL]],
			[SEAT, Requests.Act.PLACE, ["crate", here + Vector2i(2, 2), 7, Player.NO_CELL]],
			[SEAT, Requests.Act.PLACE, ["crate", here + Vector2i(40, 0), 0, Player.NO_CELL]],
			[SEAT, Requests.Act.PLACE, ["cable", here + Vector2i(2, 2), 0, Player.NO_CELL]],
			[SEAT, Requests.Act.PRESS, [far, PlayerInput.to_bits(["use"]), false]],
			[SEAT, Requests.Act.PRESS, [far, PlayerInput.to_bits(["load"]), false]],
			[SEAT, Requests.Act.RECIPE, [far, "iron_plate"]],
			[1, Requests.Act.QUICK_STACK, []],
			[1, Requests.Act.UNDO, []],
			[SEAT, Requests.Act.KEYS, [-1, "yes"]],
			[SEAT, Requests.Act.PLACE_ROW, ["crate", here + Vector2i(40, 0), 0, here + Vector2i(39, 0)]],
			[SEAT, Requests.Act.PLACE_ROW, ["crash_pod", here + Vector2i(2, 2), 0, here + Vector2i(2, 1)]],
			[SEAT, Requests.Act.DEMOLISH, [far]],
			[SEAT, Requests.Act.PAINT, [here + Vector2i.RIGHT, "123456", true]],
			[SEAT, Requests.Act.PAINT, [far, "e85d4a", false]],
			[SEAT, Requests.Act.QUEUE, [far, "iron_plate", true]],
			[SEAT, Requests.Act.CLEAR_QUEUE, [far]],
			[SEAT, Requests.Act.TAKE_ALL, [far]],
			[SEAT, Requests.Act.STORE_MATCHING, [far]],
			[SEAT, Requests.Act.CRATE_STACK, [0, "circuit", far, true]],
			[SEAT, Requests.Act.CRATE_STACK, [-1, held.id, near, false]],
			[SEAT, Requests.Act.CRATE_STACK, [0, "circuit", near, false]],
			[SEAT, Requests.Act.CRATE_PRIORITY, [far, Building.PRIORITY_HIGH]],
			[SEAT, Requests.Act.CRATE_PRIORITY, [near, NO_ACT]],
			[SEAT, Requests.Act.CRATE_FILTER, [far, "circuit"]],
			[SEAT, Requests.Act.CRATE_FILTER, [near, "circuit"]],
			[SEAT, Requests.Act.CRATE_LABEL, [far, "circuit"]],
			[SEAT, Requests.Act.CRATE_LABEL, [near, "circuit"]],
			[SEAT, Requests.Act.CRYSTAL, [far]],
			[SEAT, Requests.Act.READ_LETTER, ["none"]],
			[SEAT, Requests.Act.DRAG_STACK, [0, "circuit", 1]],
			[SEAT, Requests.Act.DRAG_STACK, [0, held.id, NO_ACT]],
		]:
			requests.request.rpc_id(1, row[0], row[1], row[2])


## A client that can lie about itself and freeze while it loads.
class FakeClient extends NetSession:
	var fake_info := {}
	var seed_shift := 0  # builds another map than the seed says, like a generator that differs
	var block_ms := 0
	var stall_load := false
	var slow_load_ms := 0  # the load takes this much longer, a node at a time, so the network is answered all through it
	signal never  # what a stalled load waits for
	signal crawling  # a slow load is under way

	func local_info() -> Dictionary:
		return super().merged(fake_info, true)

	func _generate(world_seed: int, map_size: int, version: int) -> WorldGen:
		return super(world_seed + seed_shift, map_size, version)

	func _load(save: Dictionary) -> void:
		if stall_load:
			await never
		if block_ms > 0:
			await get_tree().create_timer(WARM_UP_SECONDS).timeout
			OS.delay_msec(block_ms)
		var until := [0]
		var crawl := func(_node: Node) -> void:
			if until[0] == 0:
				until[0] = Time.get_ticks_msec() + slow_load_ms
				crawling.emit()
			if Time.get_ticks_msec() < until[0]:
				OS.delay_msec(CRAWL_STEP_MS)
		if slow_load_ms > 0:
			get_tree().node_added.connect(crawl)  # before the session's own handler, so it answers after each step
		await super(save)
		if get_tree().node_added.is_connected(crawl):
			get_tree().node_added.disconnect(crawl)


## Notes [unix seconds, GameClock.elapsed] at the end of each frame, on the host's side and the client's. Read any
## earlier, before the clock has ticked, a long frame would count as drift that no player sees.
class ClockTrace extends Node:
	var times: Array = []

	func _init() -> void:
		process_priority = 1000  # after the clock and the streams

	func _process(_delta: float) -> void:
		times.append([Time.get_unix_time_from_system(), GameClock.elapsed])


## Survives the scene change into the joined run.
class Driver extends Node:
	var args := {}
	var session := FakeClient.new()
	var joined := false
	var ended := ""  # why the session closed
	var updates: Array = []  # this side's networks after each update of the building stream
	var clock_trace := ClockTrace.new()
	var toasts: Array = []
	var told: Array = []  # messages to this side's own colonist
	var trail := {"pressed": 0, "ticks": [], "spots": []}  # pressed: the tick after which the last "do hold" came
	var waited_at := 0.0  # unix seconds when "Waiting for the host" first showed
	var lost_at := 0.0  # unix seconds when the session closed
	var watchdog: SceneTreeTimer

	func _ready() -> void:
		get_tree().root.add_child.call_deferred(session)
		await session.ready
		session.joined.connect(func() -> void:
			joined = true
			Sections.note_toasts(get_tree().current_scene, toasts)
			(get_tree().current_scene.coop.player(get_tree().current_scene.seat) as Player).message.connect(func(text: String) -> void: told.append(text)))
		session.closed.connect(func(reason: String) -> void:
			ended = reason
			lost_at = Time.get_unix_time_from_system())
		get_tree().process_frame.connect(_note_waiting)
		session.buildings.applied.connect(func() -> void: updates.append(Built.nets(get_tree().current_scene.world)))
		add_child(clock_trace)
		get_tree().physics_frame.connect(_note_spot)
		watchdog = get_tree().create_timer(_watchdog_seconds())
		watchdog.timeout.connect(get_tree().quit.bind(1))
		if args.has("host"):
			_write(await _host())
		elif args.has("stall_load"):
			_write(await _stall())
		elif args.has("refused"):
			_write(await _try_mismatches())
		else:
			_write(await _join())
		while FileAccess.file_exists(str(args.out)):  # stays connected until the test has read it
			if FileAccess.file_exists(str(args.out) + ".ask"):
				_answer()
			await get_tree().process_frame
		session.close()
		get_tree().quit()

	func _watchdog_seconds() -> float:
		return float(args.get("watchdog", WATCHDOG_SECONDS))

	func _join() -> Dictionary:
		session.block_ms = int(args.get("block_ms", 0))
		session.slow_load_ms = int(args.get("slow_load_ms", 0))
		session.crawling.connect(func() -> void: _write({"loading": true}))  # for a test that acts in the load
		var started := Time.get_ticks_msec()
		session.join(LOOPBACK, int(args.port))
		while not joined and ended.is_empty():
			await get_tree().process_frame
		var load_ms := Time.get_ticks_msec() - started
		if not joined:
			return {"ended": ended, "load_ms": load_ms}
		var main := get_tree().current_scene
		await get_tree().create_timer(SETTLE_SECONDS).timeout
		return {"ended": ended, "load_ms": load_ms, "mirror": main.world.mirror_mode, "players": main.coop.players().size(), "snapshot": main.world.snapshot()}

	func _host() -> Dictionary:
		get_tree().change_scene_to_file(NetSession.GAME)
		await get_tree().scene_changed
		session.host_run(get_tree().current_scene, 0, LOOPBACK)
		return {"port": session.bound_port()}

	func _stall() -> Dictionary:
		session.stall_load = true
		session.join(LOOPBACK, int(args.port))
		await session.loading
		return {"loading": true}

	func _note_waiting() -> void:
		if waited_at == 0.0 and joined and ended.is_empty() \
				and get_tree().current_scene.hud.message_toast() == Presence.WAITING_TEXT:
			waited_at = Time.get_unix_time_from_system()

	## Joins once per mismatch; returns what each attempt was told.
	func _try_mismatches() -> Dictionary:
		var reasons := {}
		for info: Dictionary in [{"version": "v0.0.0"}, {"protocol": 999}, {"save_version": 998}]:
			reasons[info.keys()[0]] = await _refusal(info, 0)
		reasons["map_hash"] = await _refusal({}, 1)
		return reasons

	func _refusal(info: Dictionary, seed_shift: int) -> String:
		session.fake_info = info
		session.seed_shift = seed_shift
		session.join(LOOPBACK, int(args.port))
		return await session.closed

	func _note_spot() -> void:
		if joined and ended.is_empty():
			var me: Player = get_tree().current_scene.coop.player(get_tree().current_scene.seat)
			trail.ticks.append(Engine.get_physics_frames())
			trail.spots.append(me.global_position)

	func _answer() -> void:
		var ask := FileAccess.open(str(args.out) + ".ask", FileAccess.READ)
		if ask == null:  # Windows refuses a file another program, e.g. a virus scanner, still has open; the next frame tries again
			return
		var question: String = ask.get_var()
		ask.close()
		DirAccess.remove_absolute(str(args.out) + ".ask")
		watchdog.time_left = _watchdog_seconds()
		var main := get_tree().current_scene
		if question == "meddle":  # everything this side could do to the clock
			GameClock.set_speed_index(2)
			GameClock.set_speed_override(4.0, 2)
			GameClock.pause_for_event("Mine")
			GameClock.request_auto_pause(GameSettings.AUTO_PAUSE_ARRIVAL, "", "Mine")
		if question == "open_stats":
			main.hud.stats_panel.toggle()
		if question == "menu":
			_write(_title_screen(main), str(args.out) + ".reply")
			return
		if question == "mark":
			trail = {"pressed": 0, "ticks": [], "spots": []}
		if question.begins_with("do hold"):
			trail.pressed = Engine.get_physics_frames()
		if question.begins_with("do "):
			Panels.use(main, question.trim_prefix("do "))
		var reply: Dictionary
		match question:
			"movers":
				reply = Movers.of(main)
			"mark", "trail":
				reply = trail
			"charter":  # tries to choose, which only the host may
				reply = {"took": main.world.charter.choose(Charter.GARDEN), "id": main.world.charter.id,
					"dialog": CharterDialog.of(main.hud).visible, "walk": (main.coop.player(main.seat) as Player).walk_speed()}
			"world":
				reply = Map.of(main)
			"screen":
				reply = Panels.screen(main)
			"sections", "open_stats":
				reply = Sections.of(main)
				reply["toasts"] = toasts
				reply["told"] = told
				reply["placing"] = (main.coop.player(main.seat) as Player).placing_id
			_:
				reply = {"buildings": Built.of(main.world), "updates": updates, "times": clock_trace.times,
					"clock": [GameClock.speed_index, GameClock.speed(), GameClock.pause_reason],
					"banner": main.hud.pause_banner_text(), "spire_line": main.hud.goal_overlay.spire_text()}
		_write(reply, str(args.out) + ".reply")

	## What the player sees after being sent out of a run; `scene` is "" while the screen is changing.
	func _title_screen(scene: Node) -> Dictionary:
		var notice: Label = scene.get("notice") if scene != null else null
		return {"scene": scene.scene_file_path if scene != null else "",
			"notice": notice.text if notice != null else "", "saves": SaveSystem.has_any(),
			"waited_at": waited_at, "lost_at": lost_at}

	## Under its final name only when complete, because the test reads it as soon as it exists.
	func _write(result: Dictionary, out := str(args.out)) -> void:
		var file := FileAccess.open(out + ".tmp", FileAccess.WRITE)
		file.store_var(result)
		file.close()
		DirAccess.rename_absolute(out + ".tmp", out)


func _ready() -> void:
	SaveSystem.dir = TEST_SAVE_DIR  # on top of the user folder of its own the test gives this process
	DirAccess.make_dir_recursive_absolute(TEST_SAVE_DIR)  # ConfigFile.save does not create the folder
	var driver := Driver.new()
	for arg: String in OS.get_cmdline_user_args():
		driver.args[arg.get_slice("=", 0)] = arg.trim_prefix(arg.get_slice("=", 0) + "=")
	GameSettings.path = "%s/settings%s.cfg" % [TEST_SAVE_DIR, driver.args.get("install", "")]
	get_tree().root.add_child.call_deferred(driver)
