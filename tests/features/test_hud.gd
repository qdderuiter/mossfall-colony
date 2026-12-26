extends "res://tests/test_base.gd"
## HUD names, help, goal line, status block, status lamps, name tags and beacons.


func run() -> bool:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	_bind_stub_action()
	for stub: Script in [StubPanel, StubGoalsPanel, StubPlayerPanel, StubUpperPanel, StubLowerPanel]:  # before the boot, for the tests of the rows
		main.get_node("HUD").add_panel(stub)
	main.get_node("HUD").panel_roots += PackedStringArray(["res://tests/fixtures/hud_panels"])
	add_child(main)
	await get_tree().process_frame
	main.world.survey_map.from_save(true)  # the checks below are about a HUD with its minimap
	_test_panel_rows(main)
	_test_found_panels(main)
	_test_waiting_panels(main)
	await _test_hud_names(main)
	_test_stack_split_clicks(main)
	_test_ui_scale_bounds(main)
	_test_bars_clear_minimap(main)
	_test_hint_text_size(main)
	await _test_idle_redraws(main)
	_test_panel_actions(main)
	await _test_card_leaves_cancel_to_player(main)
	_test_panel_per_player(main)  # last: it leaves a second player on this HUD
	await _free_run(main)
	InputMap.erase_action(STUB_ACTION)
	await _test_log_column()
	await _test_goal_line()
	await _test_always_names()
	_test_fps_counter()
	await _test_beacons()
	await _test_online_own_colonist()
	return true


const TOAST_WAIT := 12.0  # seconds that outlast any HUD toast


## A panel only this test knows: its row puts it straight over the minimap, which is under the world map.
class StubPanel extends Control:
	const HUD_PANEL := {"name": "StubPanel", "when": "start", "order": Minimap.HUD_PANEL.order + 1}


## A panel that waits for the goals.
class StubGoalsPanel extends Control:
	const HUD_PANEL := {"name": "StubGoalsPanel", "when": "goals", "takes": "set_tracker"}
	var tracker: GoalTracker

	func set_tracker(t: GoalTracker) -> void:
		tracker = t


## A panel each player has. The HUD builds it in `add_player`, which the boot calls before `set_goals`.
class StubPlayerPanel extends Control:
	const HUD_PANEL := {"name": "StubPlayerPanel", "when": "player", "takes": "set_player"}
	var player: Player
	var goals_were_built := false  # whether the goals' stub was there as this one came

	func set_player(p: Player) -> void:
		player = p

	func _ready() -> void:
		goals_were_built = get_parent().has_node("StubGoalsPanel")


const STUB_ACTION := "test_toggle_stub"
const STUB_KEY := KEY_F8
const STUB_BUTTON := JOY_BUTTON_PADDLE1


## A panel that opens and closes.
class StubToggledPanel extends Control:
	func _init() -> void:
		visible = false

	func toggle() -> void:
		visible = not visible

	func close() -> void:
		visible = false


## Opens on an action only this test has. It is listed before the panel under it, so the list does not decide who closes first.
class StubUpperPanel extends StubToggledPanel:
	const HUD_PANEL := {"name": "StubUpperPanel", "when": "start", "order": 20, "toggle": STUB_ACTION, "closes_on": "p1_cancel"}


class StubLowerPanel extends StubToggledPanel:
	const HUD_PANEL := {"name": "StubLowerPanel", "when": "start", "order": 10, "closes_on": "p1_cancel"}


## The trade screen, which stays open with no ship at the pad.
class StubTradeScreen extends TradeScreen:
	func process(_frame: PlayerInput) -> void:
		pass


func _bind_stub_action() -> void:
	InputMap.add_action(STUB_ACTION)
	var key := InputEventKey.new()
	key.physical_keycode = STUB_KEY
	InputMap.action_add_event(STUB_ACTION, key)
	var button := InputEventJoypadButton.new()
	button.button_index = STUB_BUTTON
	InputMap.action_add_event(STUB_ACTION, button)


## #1060: the HUD builds the panels it starts with from the `HUD_PANEL` row on each panel's script.
func _test_panel_rows(main: Node) -> void:
	print("HUD panels from their rows")
	var hud = main.hud
	var stub: Node = hud.get_node_or_null("StubPanel")
	check(stub != null and stub.get_index() == hud.minimap.get_index() + 1 and hud.world_map.get_index() == stub.get_index() + 1,
		"a stub panel with a start row is a child of the HUD after the boot, between the minimap and the world map")

	var reads := [[hud.hotbar, QuickHotbar], [hud.status_block, StatusBlock], [hud.alert_strip, AlertStrip], [hud.settler_card, SettlerCard],
		[hud.name_dialog, NameDialog], [hud.deposit_list, DepositList], [hud.pinned_panel, PinnedRecipesPanel],
		[hud.work_panel, WorkPanel], [hud.fishing_hud, FishingHud], [hud.minimap, Minimap], [hud.world_map, WorldMap],
		[hud.event_dialog, EventDialog], [hud.recipe_book, RecipeBook]]
	var misses := _panel_misses(hud, ["_ready", "_build_weather_chips"], reads)
	check(misses.is_empty(), "_ready and _build_weather_chips name none of the %d start panels and each typed read returns the built panel (%s)" % [
		reads.size(), ", ".join(misses)])

	var cell := Vector2i(5, 5)
	hud.world_map.add_pin(cell, "Stub pin")
	var shown: Array[Dictionary] = hud.minimap.pins
	check(hud.pinned_panel.deposit_list == hud.deposit_list and shown.size() == 1 and shown[0].cell == cell,
		"the rows link the panels: the pinned panel has the HUD's deposit list and a pin set on the world map shows on the minimap")
	hud.world_map.remove_pin(0)


const FOUND_PANEL := preload("res://tests/fixtures/hud_panels/found_panel.gd")
const TIED_PANEL := preload("res://tests/fixtures/hud_panels/sub/tied_panel.gd")
## The named children of a one-player HUD at 12456bcb, the last commit whose hud.gd listed its panels.
const CHILDREN: Array[String] = [
	"ModelIcons", "PauseBackdrop", "Hotbar", "StatusBlock", "PauseBanner", "EventDialog", "RecipeBook", "LastEventChip",
	"WeatherForecastChip", "SpeedChip", "AlertStrip", "SettlerCard", "NameDialog", "DepositList", "PinnedPanel",
	"WorkPanel", "FishingHud", "Minimap", "WorldMap", "InventoryBar1", "RemoveDialog1", "BuildMenu1", "Sfx",
	"GoalOverlay", "ColonyLog", "MailboxDialog", "TradeDialog", "StatsPanel"
]


## #1063: the HUD finds the panel scripts below its roots, so hud.gd lists none.
func _test_found_panels(main: Node) -> void:
	print("HUD panels found by their rows")
	var hud = main.hud
	var found: Control = FOUND_PANEL.of(hud)
	check(found != null and found.get_script() == FOUND_PANEL,
		"a stub panel in a folder the HUD got as one more root is built, and its own script gives the way to reach it")

	var classes: Array = hud._rows.keys().map(func(script: Script) -> String: return script.get_global_name()).filter(
		func(id: String) -> bool: return id != "")
	var code := "\n".join(Array(FileAccess.get_file_as_string("res://scripts/ui/hud.gd").split("\n")).map(
		func(line: String) -> String: return line.get_slice("#", 0)))
	# A class may stand there as a type or before the dot of one of its constants or functions.
	var listed := RegEx.create_from_string("(?<!: )(?<!Array\\[)\\b(%s)\\b(?!\\.)" % "|".join(classes)).search_all(code).map(
		func(hit: RegExMatch) -> String: return hit.get_string())
	check(classes.size() >= 22 and code != "" and listed.is_empty(), "hud.gd lists none of its %d panel classes (%s)" % [classes.size(), ", ".join(listed)])

	var names: Array = hud.get_children().map(func(child: Node) -> String: return str(child.name)).filter(
		func(id: String) -> bool: return id in CHILDREN)
	check(names == Array(CHILDREN), "the HUD's children have the names and the order they had with the list (%s)" % ", ".join(names))

	var tied: Control = hud.get_node("StubTiedPanel")
	found.visible = true
	tied.visible = true
	_press_key(KEY_ESCAPE)
	var top_first := found.visible and not tied.visible
	_press_key(KEY_ESCAPE)
	check(tied.get_script() == TIED_PANEL and tied.get_index() == found.get_index() + 1 and top_first and not found.visible,
		"two rows with the same order are drawn in the order of their paths, and a cancel closes the one on top first")


## What is wrong with the panels `reads` lists as [how the HUD's users read it, its script]: one that is not the built
## panel, or whose class one of `functions` of hud.gd names.
func _panel_misses(hud: Node, functions: Array[String], reads: Array) -> Array[String]:
	var source := FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	var builders := ""
	var misses: Array[String] = []
	for function in functions:
		var body := source.get_slice("\nfunc %s(" % function, 1).get_slice("\nfunc ", 0)
		if body.is_empty():
			misses.append("hud.gd has no %s" % function)
		builders += body
	for read: Array in reads:
		var script: Script = read[1]
		var row: Dictionary = script.get_script_constant_map().HUD_PANEL
		var built: Node = hud.get_node_or_null(str(row.name) + ("1" if row.when == "player" else ""))
		if built == null or read[0] != built or not is_instance_of(built, script):
			misses.append("%s is not the HUD's typed read" % script.get_global_name())
		if builders.contains(script.get_global_name()):
			misses.append("hud.gd names %s" % script.get_global_name())
	return misses


## #1061: the panels that wait for the goals, the stats or a player come from their rows too.
func _test_waiting_panels(main: Node) -> void:
	print("HUD panels that wait")
	var hud = main.hud
	var early: StubPlayerPanel = hud.get_node_or_null("StubPlayerPanel1")
	var late: StubGoalsPanel = hud.get_node_or_null("StubGoalsPanel")
	check(early != null and not early.goals_were_built and late != null and late.tracker == main.goals,
		"a stub panel with a goals row is not built before set_goals runs, and has the tracker after it")

	var reads := [[hud.goal_overlay, GoalOverlay], [hud.colony_log, ColonyLog], [hud.mailbox_dialog, MailboxDialog],
		[hud.trade_dialog, TradeDialog], [hud.stats_panel, StatsPanel], [hud.bars[0], InventoryBar], [hud.menus[0], BuildMenu],
		[hud.find_child("RemoveDialog1", true, false), RemoveDialog]]
	var misses := _panel_misses(hud, ["set_goals", "set_stats", "add_player"], reads)
	check(misses.is_empty(), "set_goals, set_stats and add_player name none of the %d panels and each typed read returns the built panel (%s)" % [
		reads.size(), ", ".join(misses)])


## #1062: a panel opens and closes on the actions its row names, with a key and with a pad. The presses go through the
## viewport, so the pause menu gets each of them before the HUD does.
func _test_panel_actions(main: Node) -> void:
	print("HUD panel actions")
	var hud = main.hud
	main.coop.pads.assign([0])  # as if the pad was plugged in before the run
	main.coop.devices.erase(1)
	main.coop.adopt(hud.players[0])
	var upper: Control = hud.get_node("StubUpperPanel")
	var lower: Control = hud.get_node("StubLowerPanel")
	var cancels := {"key": _press_key.bind(KEY_ESCAPE), "pad": _press_button.bind(JOY_BUTTON_B)}
	var toggles := {"key": _press_key.bind(STUB_KEY), "pad": _press_button.bind(STUB_BUTTON)}

	var steps: Array[bool] = []
	for by: String in cancels:
		toggles[by].call()
		steps.append(upper.visible)
		cancels[by].call()
		steps.append(not upper.visible and not main.pause_menu.is_open)
	check(steps == [true, true, true, true],
		"a stub panel opens on the action its row names and closes on cancel, by key and by gamepad button (%s)" % [steps])

	var world: World = main.world
	world.note_item("frame")
	var settler := world.colony.spawn_settler(world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell + Vector2i(8, 6))) as Habitat)
	var todays := {"work": hud.work_panel, "settler": hud.settler_card, "map": hud.world_map, "recipes": hud.recipe_book, "stats": hud.stats_panel}
	var closed := {}
	for by: String in cancels:
		upper.visible = true
		lower.visible = true
		cancels[by].call()
		var one := lower.visible and not upper.visible
		cancels[by].call()
		var order: Array[String] = ["upper stub first" if one and not lower.visible else "stubs closed out of order"]
		hud.work_panel.open(world)
		hud.settler_card.open(settler)
		_press_key(KEY_M)
		_press_key(KEY_K)
		_press_key(KEY_G)
		for i in todays.size():
			var open_before: Array = todays.keys().filter(func(id: String) -> bool: return todays[id].visible)
			cancels[by].call()
			order.append("+".join(open_before.filter(func(id: String) -> bool: return not todays[id].visible)))
		closed[by] = order
	var wanted: Array[String] = ["upper stub first", "work", "settler", "map", "recipes", "stats"]
	check(closed == {"key": wanted, "pad": wanted} and not main.pause_menu.is_open,
		"one cancel closes only the open panel later in order, and five close the work panel, settler card, map, recipe book and stats in that order (%s)" % [closed])

	var panels: Array = hud._rows.keys().filter(func(script: Script) -> bool: return script.get_global_name() != &"")
	var body := FileAccess.get_file_as_string("res://scripts/ui/hud.gd").get_slice("\nfunc _unhandled_input(", 1).get_slice("\nfunc ", 0)
	var named: Array[String] = []
	for script: Script in panels:
		for word: String in [script.get_global_name(), str(script.get_script_constant_map().HUD_PANEL.name).to_snake_case()]:
			if body.contains(word):
				named.append(word)
	check(panels.size() == 25 and body != "" and named.is_empty(),
		"_unhandled_input names none of the %d panel classes nor their fields (%s)" % [panels.size(), ", ".join(named)])


## #1062: a player reads cancel from `Input` in the physics step, where an event the HUD marks as handled still counts. So
## these presses go through `Input` too: one press ends what the player has open and leaves the settler card up.
func _test_card_leaves_cancel_to_player(main: Node) -> void:
	print("One cancel with the settler card and something of the player's open")
	var hud = main.hud
	var p: Player = hud.players[0]
	var world: World = main.world
	var smelter := world.place_building("smelter", _spot_near(world, "smelter", world.gen.spawn_cell + Vector2i(-8, 6))) as Machine
	var bench := world.place_building("bench", _spot_near(world, "bench", world.gen.spawn_cell + Vector2i(-8, -6)))
	var cases := {
		"placement": [p.start_placing.bind("crate"), func() -> bool: return p.build_state != Player.BuildState.NONE],
		"colony log": [p._toggle_log, func() -> bool: return p.log_open],
		"machine panel": [p.open_panel.bind(smelter), func() -> bool: return p.panel_building != null],
		"trade screen": [func() -> void: p.screen = StubTradeScreen.new(p), func() -> bool: return p.trade_open],
		"removal question": [p.request_removal.bind(smelter.cell), func() -> bool: return p.removal_cell != Player.NO_CELL],
		"seat": [p.try_sit.bind(bench), p.is_sitting],
	}
	var cancels := {"key": _poll_cancel.bind(false), "pad": _poll_cancel.bind(true)}
	GameClock.set_speed_index(1)  # nobody gets up from a seat while the game is paused
	for id: String in cases:
		var is_open: Callable = cases[id][1]
		var after := {}
		for by: String in cancels:
			hud.settler_card.open(world.colony.settlers[0])
			cases[id][0].call()
			var was_open: bool = is_open.call()
			await cancels[by].call()
			after[by] = {"was open": was_open, "still open": is_open.call(), "card": hud.settler_card.visible, "menu": main.pause_menu.is_open}
			main.pause_menu.close()
		var wanted := {"was open": true, "still open": false, "card": true, "menu": false}
		check(after == {"key": wanted, "pad": wanted}, "one cancel ends the %s and leaves the settler card open (%s)" % [id, after])
	GameClock.set_speed_index(0)
	hud.settler_card.close()


## Esc, or B on the pad, held for a few physics steps.
func _poll_cancel(pad: bool) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if pad:
			event = InputEventJoypadButton.new()
			event.button_index = JOY_BUTTON_B
		else:
			event = InputEventKey.new()
			event.physical_keycode = KEY_ESCAPE
		event.pressed = down
		Input.parse_input_event(event)
		for i in 4:
			await get_tree().physics_frame


## #1061: one screen has one player, so a friend's colonist stands in for the second one.
func _test_panel_per_player(main: Node) -> void:
	print("HUD panels per player")
	var hud = main.hud
	var friend := _join_friend(main)
	hud.add_player(friend)
	var owners: Array[Player] = []
	for child: Node in hud.get_children():
		if child is StubPlayerPanel:
			owners.append(child.player)
	check(hud.players.size() == 2 and owners == hud.players and hud.has_node("StubPlayerPanel%d" % friend.player_index),
		"a stub panel with a per-player row exists once per player after add_player")


## #606: the last-event chip is a twin of the "H help  L log" badge, directly under it, in co-op too.
func _test_log_column() -> void:
	print("Icon under the Log badge")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.world_seed = 42
	add_child(main)
	await get_tree().process_frame
	_join_friend(main)
	var hud = main.hud
	var chip: Button = hud._event_chip
	var hidden_before := not chip.visible
	hud.event_dialog.last_event = {"key": "fog:1:warn", "id": "fog", "icon": "☁", "title": "Morning fog approaching",
		"body": "Hard to see far.", "color": Color.WHITE}
	await get_tree().process_frame
	await get_tree().process_frame

	var view: Vector2 = chip.get_viewport_rect().size
	var badge: Rect2 = hud.log_badge_rect(view.x)
	var rect := chip.get_global_rect()
	check(rect.size.is_equal_approx(badge.size) and chip.get_theme_stylebox("normal") is StyleBoxEmpty
		and chip.get_child_count() == 1 and (chip.get_child(0) as Control).show_behind_parent,
		"the event chip has the Log badge's size and draws its pill frame (%s, badge %s)" % [rect.size, badge.size])

	var misses: Array[String] = []
	if not (is_equal_approx(rect.end.x, badge.end.x) and is_equal_approx(rect.position.y - badge.end.y, hud.HUD_GAP)):
		misses.append("chip %s not under badge %s" % [rect, badge])
	for size: Vector2 in [Vector2(1280, 720), Vector2(1600, 900)]:
		var at := Rect2(rect.position + Vector2(size.x - view.x, 0.0), rect.size)
		var others := {
			"goal line and alerts": Rect2(GoalOverlay.POS, Vector2(GoalOverlay.WIDTH, size.y - GoalOverlay.POS.y)),
			"status block": Rect2(size - Vector2(Minimap.MARGIN_PX + StatusBlock.WIDTH, Minimap.MARGIN_PX + Minimap.FRAME_PX + StatusBlock.MAX_H),
				Vector2(StatusBlock.WIDTH, StatusBlock.MAX_H)),
			"minimap": hud.minimap_rect(size),
			"deposit list and pins": Rect2(0.0, minf(DepositList.TOP, PinnedRecipesPanel.TOP), size.x, size.y),
			"log badge": hud.log_badge_rect(size.x),
		}
		for other: String in others:
			if at.intersects(others[other]):
				misses.append("meets %s at %s" % [other, size])
	check(main.coop.players().size() == 2 and misses.is_empty(),
		"co-op: the chip shares the Log badge's right edge, HUD_GAP below it, clear of other controls at 1280x720 and 1600x900 %s" % [misses])

	chip.pressed.emit()
	check(hidden_before and chip.visible and chip.tooltip_text == "Morning fog approaching" and chip.text == "☁" and hud.event_dialog.is_open,
		"the chip still hides until an event, shows its icon and title, and reopens it on click")
	await _free_run(main)


## #988: the goal is one line in the top left and the status stands on the minimap. One check per acceptance bullet.
const LONG_DAY := 999
const LAST_MINUTE := 23 * 60 + 59


func _test_goal_line() -> void:
	print("Goal line and status block")
	var window := get_window()
	var saved_size := window.size
	var saved_factor := window.content_scale_factor
	var saved_pins := GameSettings.pinned_recipes.duplicate()
	window.size = Vector2i(1600, 900)
	var main := await _fresh_run()
	var hud = main.hud
	var overlay: GoalOverlay = hud.goal_overlay
	GameSettings.set_pinned_recipes(["iron_plate", "glass", "circuit"], false)
	hud.pinned_panel.refresh()

	var hits: Array[String] = []
	for view: Vector2 in [Vector2(1600, 900), Vector2(1280, 720)]:
		window.content_scale_factor = 1600.0 / view.x
		for i in 3:
			await get_tree().process_frame
		hud.set_process(false)  # keeps the model set below on the status block
		for open: bool in [false, true]:
			hits.append_array(_corner_hits(main, view, open))
		hud.set_process(true)
		hud.status_block.set_process(true)
		hud.alert_strip.set_process(true)
	check(hits.is_empty(), "at 1600x900 and 1280x720 the top centre is free, the status block is as wide as the minimap and stands on it, and no HUD corner meets another (%s)" % [hits])
	window.content_scale_factor = saved_factor
	window.size = saved_size
	GameSettings.set_pinned_recipes(saved_pins, false)

	overlay.toasts.clear()
	overlay.open_choice = null
	var tracker: GoalTracker = main.goals
	var starts_open := overlay.is_open()
	overlay.relayout()
	var open_h := overlay.bottom()
	_press_key(KEY_J)
	overlay.relayout()
	var folded_h := overlay.bottom()
	var by_key := not overlay.is_open() and folded_h < open_h
	_press_key(KEY_J)
	by_key = by_key and overlay.is_open()
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = GoalOverlay.POS + GoalOverlay.PAD
		get_viewport().push_input(click, true)
	var by_click := not overlay.is_open()
	overlay.open_choice = null
	var last: Dictionary = {}
	for g: Dictionary in Goals.in_chapter(1):
		if not Goals.is_optional(g):
			last = g
			tracker.done[g.id] = 1.0
	var folded_later := tracker.current_chapter() == 2 and not overlay.is_open()
	check(starts_open and folded_later and by_key and by_click and InputSetup.SHARED_KEYS.has("toggle_goal") and ControlsTab.ACTION_LABELS.has("toggle_goal"),
		"the line starts open in chapter 1 and folded from chapter 2, and a click or J (rebindable) opens and folds it (%s)" % [[starts_open, folded_later, by_key, by_click]])

	overlay.set_process(false)  # the test steps the notice's clock
	overlay.toasts.clear()
	overlay._on_goal_done(last, {"iron_plate": 4})
	var toast: Dictionary = overlay.toasts[0]
	var shows: bool = toast.text == InputSetup.with_keys(last.title) and toast.reward.begins_with("+") and toast.chapter == 1
	overlay._process(GoalOverlay.TOAST_SECONDS - 0.1)
	var still := overlay.toasts.size() == 1
	var named := overlay.clear_y(700.0, 900.0) > 0.0 and overlay._band_chapter() == 1  # the chapter title covers the centre
	overlay._process(0.2)
	overlay.relayout()
	var gone := overlay.toasts.is_empty() and overlay.clear_y(700.0, 900.0) == 0.0 and overlay.bottom() > GoalOverlay.POS.y
	overlay._on_medal_earned({"name": "First light"})
	var medal: bool = overlay.toasts[0].chapter == 0
	overlay.toasts.clear()
	overlay.set_process(true)
	check(GoalOverlay.TOAST_SECONDS == 3.5 and shows and still and named and gone and medal,
		"a finished goal shows its title and reward on the line for 3.5 s, then the next goal; closing a chapter also names it, a medal does not (%s)" % [[shows, still, named, gone, medal]])

	var still_covered: Array[String] = []
	overlay.show_toast("Waiting")
	for panel: Control in [hud.recipe_book, hud.world_map, hud.stats_panel, hud._help]:
		panel.visible = true
		var age: float = overlay.toasts[0].age
		for i in 2:
			await get_tree().process_frame
		if overlay.self_modulate.a != 0.0 or overlay.toasts[0].age != age:
			still_covered.append(str(panel.name))
		panel.visible = false
	await get_tree().process_frame
	check(still_covered.is_empty() and overlay.self_modulate.a == 1.0,
		"the line hides and its notice waits under the recipe book, world map, stats panel and help screen (%s)" % [still_covered])
	overlay.toasts.clear()
	await _free_run(main)


## What breaks the #988 layout on a `view` with the goal line `open` or folded: every HUD corner at its largest.
func _corner_hits(main: Node, view: Vector2, open: bool) -> Array[String]:
	var hud = main.hud
	var overlay: GoalOverlay = hud.goal_overlay
	var block: StatusBlock = hud.status_block
	var strip: AlertStrip = hud.alert_strip
	overlay.toasts.clear()
	overlay.open_choice = open
	overlay.relayout()
	strip.set_process(false)
	strip.size = Vector2((Alerts.MAX_SHOWN + 1) * (AlertStrip.ICON + AlertStrip.GAP) - AlertStrip.GAP, AlertStrip.ICON)
	strip._process(0.0)
	var grid := PowerGrid.new()
	grid.supply = 4.0
	grid.demand = 20.0
	grid.ratio = 0.2
	grid.unlinked = 12
	var model := StatusBlock.make_model(LONG_DAY, LAST_MINUTE, grid)
	model.solar = 0.3  # with the unlinked buildings, the tallest block
	block.set_process(false)
	block._model = model
	block._measure()
	block._place()
	hud._fit_bars(view)
	var badge: Rect2 = hud.log_badge_rect(view.x)
	var bar: InventoryBar = hud.bars[0]
	var rects := {
		"goal line": Rect2(GoalOverlay.POS, Vector2(GoalOverlay.WIDTH, overlay.bottom() - GoalOverlay.POS.y)),
		"alerts": Rect2(strip.position, strip.size),
		"help badge and event chip": Rect2(badge.position, Vector2(badge.size.x, badge.size.y * 2.0 + hud.HUD_GAP)),
		"pinned recipes": hud.pinned_panel.panel_rect(),
		"status block": Rect2(block.position, block.size),
		"minimap": Rect2(hud.minimap.position, hud.minimap.size),
		"inventory": Rect2(bar.position + bar.inventory_frame().position, bar.inventory_frame().size),
		"gear": Rect2(bar.position + bar.gear_frame().position, bar.gear_frame().size),
	}
	var out: Array[String] = []
	var at := "at %s, %s" % [view, "open" if open else "folded"]
	if not overlay.get_viewport_rect().size.is_equal_approx(view):
		out.append("the view is %s %s" % [overlay.get_viewport_rect().size, at])
	var top_centre := Rect2(view.x * 0.3, 0.0, view.x * 0.4, view.y * 0.2)
	if not is_equal_approx(block.size.x, Minimap.FRAME_PX) or not is_equal_approx(block.position.x, hud.minimap.position.x) \
			or not is_equal_approx(block.position.y + block.size.y, hud.minimap.position.y):
		out.append("status block %s is not on the minimap %s %s" % [rects["status block"], rects["minimap"], at])
	var names := rects.keys()
	for i in names.size():
		var r: Rect2 = rects[names[i]]
		if not r.has_area() or not Rect2(Vector2.ZERO, view).encloses(r):
			out.append("%s %s missing or off screen %s" % [names[i], r, at])
		if r.intersects(top_centre):
			out.append("%s in the top centre %s" % [names[i], at])
		for j in range(i + 1, names.size()):
			if r.intersects(rects[names[j]]):
				out.append("%s meets %s %s" % [names[i], names[j], at])
	return out


## Status lamps above machines (#368): 18-cell cap, single MultiMesh batch, distinct shapes, blue OUTPUT_FULL, <= 1s update, zero node allocations.
func _test_status_lamps(main: Node) -> void:
	var world: World = main.world
	var lamps: StatusLamps = main.status_lamps
	check(lamps != null, "main wires StatusLamps")
	check(StatusLamps.MAX_RADIUS_CELLS == 18.0, "status lamps are limited to 18 cells")
	check(lamps.get_child_count() == 2 and lamps.batch_node() is MultiMeshInstance3D, "status lamps use one batched MultiMeshInstance3D draw plus one for output badges (#517)")

	var shapes := {}
	var tiles := {}
	var all_states := [
		Building.State.RUNNING,
		Building.State.NO_INPUT,
		Building.State.OUTPUT_FULL,
		Building.State.NO_POWER,
		Building.State.IDLE,
	]
	for st: Building.State in all_states:
		shapes[StatusLamps.state_shape(st)] = true
		tiles[StatusLamps.state_tile(st)] = true
	check(shapes.size() == 5 and tiles.size() == 5, "all five lamp states have distinct shapes and atlas tiles")
	var out_col := StatusLamps.state_color(Building.State.OUTPUT_FULL)
	check(out_col.b > out_col.r and out_col.b > out_col.g, "OUTPUT_FULL lamp colour is blue (not red)")

	var prev_zoom: float = main.camera.zoom
	var prev_base_zoom: float = main.camera.base_zoom
	var prev_ratio := world.power.ratio
	var prev_speed := GameClock.speed_index
	GameClock.set_speed_index(1)
	main.camera.base_zoom = 1.25
	main.camera.snap_to_target()

	var focus_cell := world.cell_of(main.camera.focus_px())
	var near_cell := _free_cell_near(world, focus_cell + Vector2i(3, 0), [])
	var far_cell := _free_cell_near(world, focus_cell + Vector2i(24, 0), [near_cell])
	var near_sm := world.place_building("smelter", near_cell) as Machine
	var far_sm := world.place_building("smelter", far_cell) as Machine
	world.power.ratio = 1.0
	near_sm.recipe = ""
	lamps.refresh()

	check(lamps.lamp_state_for(near_sm) == Building.State.IDLE, "lamp shows nearby machine within 18 cells")
	check(lamps.lamp_state_for(far_sm) == -1, "lamp skips machine beyond 18 cells")
	check(lamps.batch_node().visible and main.camera.zoom == 1.25, "lamps are visible at zoom 1.25")

	var children_before := lamps.get_child_count()
	near_sm.recipe = "iron_plate"
	near_sm.inputs.clear()
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.NO_INPUT, "lamp updates to NO_INPUT within 1 game second")

	near_sm.inputs["iron_ore"] = 2
	near_sm.progress = float(Recipes.RECIPES["iron_plate"].time) * 0.5
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.RUNNING, "lamp updates to RUNNING within 1 game second")
	check(is_equal_approx(lamps.lamp_progress_for(near_sm), 0.5), "RUNNING lamp uploads live recipe progress ratio to MultiMesh (#497)")
	near_sm.progress = 0.0

	near_sm.storage.add("iron_plate", Machine.OUTPUT_MAX)
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.OUTPUT_FULL, "lamp updates to OUTPUT_FULL within 1 game second")

	world.power.ratio = 0.0
	lamps._process(1.0)
	check(lamps.lamp_state_for(near_sm) == Building.State.NO_POWER, "lamp updates to NO_POWER within 1 game second")
	check(lamps.get_child_count() == children_before, "lamp updates allocate no extra child nodes")

	var view_cam: Camera3D = main.get_viewport().get_camera_3d()
	var lamp_rects := lamps.screen_rects(view_cam)
	check(lamp_rects.size() == lamps.visible_lamp_count() and not lamp_rects.is_empty(), "every drawn lamp has a screen rect for tag layout")
	var on_lamp: Array[Rect2] = [Rect2(lamp_rects[0].get_center() - Vector2(40, 10), Vector2(80, 20))]
	var moved := TagLayout.resolve(on_lamp, lamp_rects, Rect2(-10000, -10000, 20000, 20000))
	check(not TagLayout.blocked(moved[0], [] as Array[Rect2], lamp_rects), "a tag over a status lamp is moved clear of it")
	check(main.hud.status_lamps == lamps, "the HUD lays its tags out around the status lamps")

	# #369: Settings toggle for machine lamps and no lamp/name-tag overlap at 1600x900
	var saved_lamps_setting := GameSettings.machine_lamps
	GameSettings.machine_lamps = false
	GameSettings.save()
	GameSettings.machine_lamps = true
	GameSettings.load_and_apply()
	check(not GameSettings.machine_lamps, "machine_lamps setting saves and loads back")
	lamps.refresh()
	check(not lamps.batch_node().visible and lamps.visible_lamp_count() == 0, "machine_lamps=false hides status lamps")
	GameSettings.machine_lamps = true
	GameSettings.save()
	lamps._process(0.01)
	check(lamps.batch_node().visible and lamps.visible_lamp_count() > 0, "machine_lamps=true shows status lamps again")

	var menu_lamps: Control = load("res://scenes/menu/main_menu.tscn").instantiate()
	add_child(menu_lamps)
	menu_lamps._on_settings()
	var lamp_toggle: CheckButton = null
	for cb in menu_lamps._panel.find_children("*", "CheckButton", true, false):
		if (cb as CheckButton).text == "MACHINE LAMPS":
			lamp_toggle = cb as CheckButton
			break
	check(lamp_toggle != null and lamp_toggle.button_pressed == GameSettings.machine_lamps, "Settings menu has MACHINE LAMPS toggle reflecting current setting")
	if lamp_toggle != null:
		lamp_toggle.button_pressed = false
		check(not GameSettings.machine_lamps, "toggling MACHINE LAMPS off updates GameSettings.machine_lamps")
		lamps._process(0.01)
		check(not lamps.batch_node().visible, "toggling MACHINE LAMPS off hides lamps")
		lamp_toggle.button_pressed = true
		check(GameSettings.machine_lamps, "toggling MACHINE LAMPS on restores GameSettings.machine_lamps")
	menu_lamps.free()
	lamps.refresh()

	var cam3d: Camera3D = main.camera.camera if main.camera.get("camera") != null else main.get_viewport().get_camera_3d()
	var view_1600 := Rect2(0, 0, 1600, 900)
	var live_lamp_rects := lamps.screen_rects(cam3d)
	check(not live_lamp_rects.is_empty(), "visible machine lamps report screen rects at 1600x900")
	var wanted_tags: Array[Rect2] = []
	for lr in live_lamp_rects:
		wanted_tags.append(Rect2(lr.position + Vector2(-20, 2), Vector2(88, 22)))
	var resolved_tags := TagLayout.resolve(wanted_tags, live_lamp_rects, view_1600)
	var any_overlap := false
	for tag_r in resolved_tags:
		for lr in live_lamp_rects:
			if tag_r.intersects(lr):
				any_overlap = true
	check(not any_overlap, "resolved name tags do not overlap status lamps at 1600x900")

	GameSettings.machine_lamps = saved_lamps_setting
	GameSettings.save()

	# #495: compact keycap chips replace verbose sentence pills, and status tags do not duplicate active lamps
	var chip_dual: String = main.hud.compact_use_hint("Space: take 3 iron plate · F: load iron ore")
	check(chip_dual == "[Space] ×3  [F] Load", "compact_use_hint condenses dual smelter hint (%s)" % chip_dual)
	var chip_recipe: String = main.hud.compact_use_hint("F: load iron ore · Space: pick a recipe")
	check(chip_recipe == "[F] Load  [Space] Recipe", "compact_use_hint condenses load/recipe hint (%s)" % chip_recipe)
	var chip_empty: String = main.hud.compact_use_hint("")
	check(chip_empty == "", "compact_use_hint returns empty string for empty input")
	lamps.refresh()
	check(main.hud.should_suppress_status_tag(near_sm), "status text tag is suppressed when a live status lamp covers the machine")

	world.remove_building(near_cell)
	world.remove_building(far_cell)
	world.power.ratio = prev_ratio
	GameClock.set_speed_index(prev_speed)
	main.camera.base_zoom = prev_base_zoom
	main.camera.zoom = prev_zoom
	lamps.refresh()


## The status block (#160, #988): speed highlight, short power, clicks, and the status toasts.
func _test_status_block(main: Node) -> void:  # leaves `main` for the caller to free
	var toast := Rect2(830.5, 96.3125, 350.0, 42.0)
	var points := MenuTheme.rounded_points(toast, toast.size.y * 0.5, 4)
	check(not Geometry2D.triangulate_polygon(points).is_empty(), "the rounded toast produces a valid fill polygon")
	var hud = main.hud
	var bar: StatusBlock = hud.status_block
	check(bar != null and bar.get_parent() == hud, "the HUD has a status block")
	var grid := PowerGrid.new()
	grid.supply = 26.0
	grid.demand = 8.0
	grid.capacity = 600.0
	var pill_battery: Building = load("res://scripts/buildings/battery.gd").new()  # `stored` is the batteries' charge
	grid._batteries.append(pill_battery)
	grid.stored = 300.0
	var m := StatusBlock.make_model(1, 515, grid)
	check(not m.has("speed_index") and not m.short and m.made == 26 and m.used == 8, "the status model omits speed and carries the power made / used")
	check(m.power_shape == "bolt" and not m.battery_low and m.battery_shape == "bar" and not m.unlinked_icon, "healthy power uses the plain bolt and battery bar shapes (#383)")
	check(m.day_text == "Day 1" and m.time_text == "08:35", "the status model shows day and time (%s %s)" % [m.day_text, m.time_text])
	check(m.has_battery and is_equal_approx(m.battery_k, 0.5), "the battery bar shows the stored share")
	grid.supply = 4.0
	grid.ratio = 0.5
	grid.unlinked = 2
	var short_m := StatusBlock.make_model(1, 0, grid)
	check(short_m.short and short_m.power_shape == "bolt_slash" and short_m.battery_low and short_m.battery_shape == "warning_bar" and short_m.unlinked_icon,
		"short power, low battery and unlinked counts carry shapes/icons as well as colour (#383)")
	check(AlertStrip.severity_shape("warn") == "triangle" and AlertStrip.severity_shape("info") == "circle"
		and AlertStrip.severity_shape("warn") != AlertStrip.severity_shape("info"),
		"alert severities use distinct shapes (warn=triangle, info=circle) (#383)")
	check(not StatusBlock.make_model(1, 0, null).has_power, "no grid: the block hides power")
	var weak_sun := short_m.duplicate()
	weak_sun.solar = 0.3
	bar.set_process(false)
	bar._model = weak_sun
	bar._measure()
	check(bar._lay.solar_y >= bar._lay.unlinked_y + StatusBlock.EXTRA_H and bar.size.y >= bar._lay.solar_y + StatusBlock.EXTRA_H
		and bar.size.y <= StatusBlock.MAX_H, "the unlinked row and the weak-sun row do not overlap, and both fit in the block (#1267)")
	bar.set_process(true)
	grid._batteries.clear()
	pill_battery.free()
	check(not bar.has_method("speed_label") and not bar.get_property_list().any(func(prop: Dictionary) -> bool: return prop.name == "_btns"), "the status block has no speed buttons or speed label")
	bar._process(0.0)
	check(is_equal_approx(bar.position.y + bar.size.y, hud.minimap.position.y) and is_equal_approx(bar.position.x, hud.minimap.position.x),
		"the status block stands on the minimap")
	hud._update_weather()
	var forecast_box := Rect2(hud._forecast_chip.position, hud._forecast_chip.size)
	var speed_box := Rect2(hud.speed_chip.position, hud.speed_chip.size)  # not get_rect(), which includes the pulse's scale
	var block := Rect2(bar.position, bar.size)
	check(block.encloses(forecast_box) and block.encloses(speed_box) and not forecast_box.intersects(speed_box),
		"the forecast and the speed chip sit in the status block")
	GameClock.set_speed_index(1)
	# Toasts: messages fade away; a machine's status shows once when faced, not as a permanent line.
	hud.show_message("Saved")
	check(hud.message_toast() == "Saved", "a message shows as a toast")
	hud._process(TOAST_WAIT)
	check(hud.message_toast() == "", "the message toast goes away by itself")
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cell := _free_cell_near(main.world, main.world.gen.spawn_cell + Vector2i(4, 4), [])
	var burner: Building = main.world.place_building("burner_gen", cell)
	check(main.world.building_at(cell) == burner, "the test burner stands in its cell")
	if burner != null:
		if hud.players.is_empty():  # an earlier test on this run may have emptied the list
			hud.players.append(p)
		p.target_cell = cell
		hud._process(0.01)
		check("no fuel" in hud.status_toast(0), "facing an empty burner shows a short 'no fuel' toast (%s)" % hud.status_toast(0))
		hud._process(TOAST_WAIT)
		check(hud.status_toast(0) == "", "the status toast fades instead of staying on screen")
		p.target_cell = cell + Vector2i(9, 9)
		hud._process(0.01)
		check(hud.status_toast(0) == "", "looking away clears the status toast")
	check(not FileAccess.get_file_as_string("res://scripts/ui/hud.gd").contains("_status_label"), "no permanent status label is left in the HUD")


## "Always show names": off by default, saved with the settings, the N key, and the capped, overlap-free tags.
const HUD_NAMES_CAP := 24  # keep in step with NAMES_CAP in hud.gd


func _test_fps_counter() -> void:
	var tag := "fps counter: "
	var saved := GameSettings.show_fps
	GameSettings.show_fps = false
	var counter := FpsCounter.new()
	add_child(counter)
	check(not counter.visible, tag + "hidden by default")
	var f3 := InputEventKey.new()
	f3.keycode = KEY_F3
	f3.pressed = true
	counter._unhandled_key_input(f3)
	check(counter.visible and GameSettings.show_fps, tag + "F3 shows it")
	GameSettings.show_fps = false
	GameSettings.load_and_apply()
	check(GameSettings.show_fps, tag + "the choice is saved and loaded back")
	for i in 5:
		counter._process(0.05)
	check(counter.label.text == "20 FPS  50.0 ms", tag + "shows FPS and frame time (%s)" % counter.label.text)
	check(counter.label.mouse_filter == Control.MOUSE_FILTER_IGNORE, tag + "does not block the mouse")
	counter._unhandled_key_input(f3)
	check(not counter.visible and not GameSettings.show_fps, tag + "F3 hides it again")
	GameSettings.show_fps = true  # as load_and_apply does after the counter already exists
	counter._process(0.0)
	check(counter.visible, tag + "a choice loaded after start-up shows it")
	GameSettings.show_fps = saved
	GameSettings.save()
	counter.free()


func _test_always_names() -> void:
	var tag := "always names: "
	var saved := GameSettings.always_names
	check(not saved, tag + "off by default")
	GameSettings.always_names = true
	GameSettings.save()
	GameSettings.always_names = false
	GameSettings.load_and_apply()
	check(GameSettings.always_names, tag + "saved and loaded back")
	GameSettings.always_names = false
	GameSettings.save()
	GameSettings.load_and_apply()
	check(not GameSettings.always_names, tag + "off again after saving off")
	check(InputMap.has_action("toggle_names") and InputMap.action_get_events("toggle_names").any(
		func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == KEY_N), tag + "N is bound")
	var cands: Array[Dictionary] = []
	for i in 40:
		cands.append({"rank": i % 4, "dist": float(i), "i": i})
	var picked := TagLayout.pick(cands, HUD_NAMES_CAP)
	check(picked.size() == HUD_NAMES_CAP, tag + "capped at %d" % HUD_NAMES_CAP)
	check(picked[0].rank == 0 and picked[9].rank == 0 and picked[10].rank == 1, tag + "buildings first, then deposits")
	var wanted: Array[Rect2] = []
	for c in picked:
		wanted.append(Rect2(700, 400, 90, 24))  # all piled on one spot
	var laid := TagLayout.resolve(wanted, [] as Array[Rect2], Rect2(0, 0, 1600, 900))
	var kept: Array[Rect2] = []
	var overlap := false
	for r in laid:
		if TagLayout.blocked(r, kept, [] as Array[Rect2]):
			continue  # the hud drops a tag that finds no free spot
		for k in kept:
			overlap = overlap or r.intersects(k)
		kept.append(r)
	check(kept.size() >= 8 and not overlap, tag + "piled tags that are drawn never overlap")
	var main := await _fresh_run()
	var hud = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var world: World = main.world
	var near: Array[Dictionary] = hud._scan_near_names(world)
	check(near.size() > 0, tag + "the scan finds names near the player")
	main.camera.snap_to_target()
	await get_tree().process_frame
	GameSettings.always_names = true
	hud._near_age = 1.0e9
	hud._queued_tags.clear()
	hud._queue_near_names(main.camera, world, {})
	check(hud._queued_tags.size() > 0 and hud._queued_tags.size() <= HUD_NAMES_CAP, tag + "queues between 1 and the cap")
	var hover: Dictionary = near[0]
	hud._queued_tags.clear()
	hud._queue_near_names(main.camera, world, {hover.cell: Color.WHITE})
	var dupes := 0
	for t in hud._queued_tags:
		if t.text == hover.text and t.at.distance_to(main.camera.unproject_position(Space.to_3d(hover.pos, world.terrain_view.height_at_px(hover.pos) + hover.h))) < 1.0:
			dupes += 1
	check(dupes == 0, tag + "a hovered thing is not tagged twice")
	hud._queued_tags.clear()
	GameSettings.always_names = false
	main.queue_free()


## #230: waypoint beacons and fast travel.
func _test_beacons() -> void:
	print("Waypoint beacons")
	PowerGrid.new_world_legacy = false
	var main := await _fresh_run()
	PowerGrid.new_world_legacy = true
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	check(not Buildings.is_unlocked("beacon", {"power_cell": true}) and Buildings.is_unlocked("beacon", {"power_cell": true, "focus_lens": true}), "the beacon unlocks with a power cell and a focus lens")
	for item: String in Items.ITEMS:
		world.note_item(item)
	var block := _open_block(world, POLE_BLOCK, 8)
	check(block.x >= 0, "found open ground for the beacon tests")
	if block.x < 0:
		main.queue_free()
		return
	var near := world.place_building("beacon", block + Vector2i(1, 1)) as Beacon
	var far := world.place_building("beacon", block + Vector2i(15, 1)) as Beacon
	p.global_position = world.center_of(near.cell + Vector2i.DOWN)
	p.inventory = Inventory.new(8)
	p.inventory.add("power_cell", 5)
	check(p.travel.start(p, near, far) == BeaconTravel.NO_POWER and not p.travel.is_active() and p.inventory.count("power_cell") == 5, "travel to an unlinked destination is refused with a message")
	world.place_building("power_pole", far.cell + Vector2i.RIGHT)
	world.place_building("solar", far.cell + Vector2i(2, 0))
	GameClock.set_speed_index(1)
	p.travel.start(p, near, far)
	p.travel.tick(p, 0.5)
	GameClock.set_speed_index(0)
	var frozen := p.travel.fade_alpha()
	p.travel.tick(p, 5.0)
	check(frozen > 0.0 and p.travel.fade_alpha() == frozen and p.travel.is_active(), "pause freezes the fade")
	await get_tree().process_frame
	var fade: BeaconFade = main.get_node("BeaconFade")
	check(is_equal_approx(fade.rect.color.a, frozen), "the screen darkens with the fade")
	GameClock.set_speed_index(1)
	p.travel.tick(p, 0.25)
	check(Vector2(world.cell_of(p.global_position) - far.cell).length() <= 1.5, "the player is at the target beacon within 1.5 s")
	check(main.camera.focus_px().distance_to(p.global_position) < World.TILE * 2, "the camera follows the jump")
	p.travel.tick(p, 0.75)
	check(not p.travel.is_active() and p.travel.fade_alpha() == 0.0, "the fade ends after 1.5 s")
	check(p.inventory.count("power_cell") == 4 and p.travel.cooldown_left > 0.0, "a 14 cell trip costs 1 power cell and starts the cooldown")
	GameClock.set_speed_index(0)
	var from := Beacon.new()
	var to := Beacon.new()
	to.cell = Vector2i(40, 0)
	var at_forty := BeaconTravel.cost(from, to)
	to.cell = Vector2i(41, 0)
	check(at_forty == 1 and BeaconTravel.cost(from, to) == 2, "1 power cell per 40 cells: 40 costs 1, 41 costs 2")
	from.free()
	to.free()
	p.travel.cooldown_left = BeaconTravel.COOLDOWN
	GameClock.set_speed_index(1)
	p.travel.tick(p, 19.0)
	var early := p.travel.start(p, far, near)
	p.travel.tick(p, 1.0)
	check(early.begins_with("Recharging") and p.travel.cooldown_left == 0.0, "the cooldown lasts 20 s")
	GameClock.set_speed_index(0)
	far.set_given_name("North mine")
	var data: Dictionary = JSON.parse_string(JSON.stringify(world.snapshot()))
	world.restore(data)
	var names := Beacon.all(world).map(func(b: Beacon) -> String: return b.beacon_name)
	check(names == ["Beacon 1", "North mine"], "beacon names and the list survive save and load")
	for i in 6:
		world.place_building("beacon", block + Vector2i(2 + i, 6))
	check(Beacon.all(world).size() == 8 and world.placement_error("beacon", block + Vector2i(10, 6)) == "Only 8 of these can stand", "no more than 8 beacons")
	await _free_run(main)
	_clear_test_saves()


func _test_hud_names(main: Node) -> void:
	print("HUD names and help")
	for t in Items.DEPOSITS:
		check(Items.DEPOSIT_NAMES.has(t), "deposit %s has a display name" % t)
	check(Items.deposit_name("iron") == "Iron deposit", "deposit name lookup")
	var hud = main.hud
	var tv: TerrainView = main.world.terrain_view
	check(tv.zone_img.get_width() == WorldGen.BASE_GRID and tv.zone_img.get_height() == WorldGen.BASE_GRID, "zone_tex matches the map size")
	var vein_cell := Vector2i(-1, -1)
	for z in main.world.gen.zones:
		if z.type == "vein":
			vein_cell = z.centre
			break
	check(tv.zone_img.get_pixelv(vein_cell).a > 0.0, "a vein cell has a non-empty zone texel")
	check(tv.zone_overlay_target == 0.0, "zone overlay is off by default")
	var zkey := InputEventAction.new()
	zkey.action = "toggle_zones"
	zkey.pressed = true
	tv._unhandled_input(zkey)
	check(tv.zone_overlay_target == 1.0, "Z turns the zone overlay on")
	tv._process(0.3)
	check(tv.zone_overlay == 1.0, "overlay fades in within 0.25 s")
	tv._unhandled_input(zkey)
	check(tv.zone_overlay_target == 0.0, "Z turns the zone overlay off")
	await _test_help_screen(hud)
	_test_walk_up_hints(main)
	await _test_status_block(main)
	print("Status lamps")
	_test_status_lamps(main)


func _bar_click(bar: InventoryBar, local_pos: Vector2, button: MouseButton, ctrl := false, shift := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = local_pos
	ev.global_position = bar.global_position + local_pos
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	bar._gui_input(ev)


## #388: Ctrl-click moves 100%, Shift-click moves 50% (rounded up), right-click moves 1 item, sort button sorts the bag.
## #840: H shows three short groups with the keys bound now, and nothing a building says itself.
func _test_help_screen(hud: Node) -> void:
	var help: HelpPanel = hud._help
	var key := InputEventAction.new()
	key.action = "toggle_help"
	key.pressed = true
	var hidden_first := not help.visible
	hud._unhandled_input(key)
	var shown := help.visible
	hud._unhandled_input(key)
	var text: String = hud.help_text()
	var listed := ["W A S D  Move", "Space  Mine, collect, use", "Ctrl 1-3  Speed"].all(
		func(line: String) -> bool: return line in text)
	var left_to_buildings := ["load", "recipe or", "Smelter", "crate icon"].all(
		func(word: String) -> bool: return not word in text)
	check(hidden_first and shown and not help.visible and listed and left_to_buildings,
		"H shows and hides the help screen with the bound keys, and no per-building lines")

	help.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	var labels := help.find_children("*", "Label", true, false)
	var titles := labels.filter(func(l: Label) -> bool: return l.get_index() == 0 and l.get_parent().get_child_count() == 2 and l.get_parent().get_child(1) is HBoxContainer)
	var above := titles.all(func(l: Label) -> bool:
		var caps: Control = l.get_parent().get_child(1)
		return caps.get_child_count() > 0 and l.get_global_rect().end.y <= caps.global_position.y)
	check(titles.size() == 20 and above, "#1131: all 20 entries have their title above their key caps (%d)" % titles.size())

	var columns: Array = HelpPanel.COLUMNS.map(func(column: Array) -> Array:
		var names: Array = []
		for group: Array in column:
			names.append(group[0])
			for row: Array in group[1]:
				names.append(" + ".join(PackedStringArray(row.map(func(entry: Array) -> String: return entry[1]))))
		return names)
	check(columns == [
		["BASICS", "Move", "Walk slowly", "Mine, collect, use", "Build", "Back / menu"],
		["LOOK", "Turn camera", "Zoom", "INFO", "Goal + Recipes", "Stats + Names", "Map + Zones"],
		["SHORTCUTS", "Copy an area", "Copy one building", "Paste + Undo", "Scanner + Pause", "Speed"]],
		"#1131: the columns and their order match the mockup")

	check(labels.all(func(l: Label) -> bool: return not "Walk up" in l.text), "#1131: the building hint is gone")

	var footer: Label = labels[-1]
	var page: Control = footer.get_parent()
	check(footer.text == InputSetup.with_keys("close  {toggle_help}") and footer.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
		and footer.get_index() == page.get_child_count() - 1 and is_equal_approx(footer.size.x, page.size.x),
		"#1131: close with the bound help key is at the bottom right")

	var first: Label = titles[0]
	var entry: Control = first.get_parent()
	var list: Control = entry.get_parent()
	var gaps := [entry.get_theme_constant("separation"), list.get_theme_constant("separation"),
		page.get_child(0).get_theme_constant("separation"),
		(page.get_parent() as Control).get_theme_stylebox("panel").get_content_margin(SIDE_LEFT)]
	check(gaps == [UiSpace.S, UiSpace.L, UiSpace.XXL, float(UiSpace.XL)],
		"#1131: spacing is S under a title, L between rows, XXL between columns and XL at the panel sides (%s)" % [gaps])

	var window := get_window()
	var scale_before := window.content_scale_factor
	window.content_scale_factor = GameSettings.UI_SCALE_MAX
	await get_tree().process_frame
	await get_tree().process_frame
	# The headless window is square, so the room is that of a 16:9 window: the project's canvas divided by the scale.
	var room := Vector2(float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height"))) / GameSettings.UI_SCALE_MAX
	var panel: Vector2 = (help.get_child(help.get_child_count() - 1) as Control).size
	check(panel.x <= room.x and panel.y <= room.y, "#1131: the panel fits on screen at the largest UI scale (%s in %s)" % [panel, room])
	window.content_scale_factor = scale_before
	help.visible = false


## #840: remove and fishing are explained where they apply.
func _test_walk_up_hints(main: Node) -> void:
	var world: World = main.world
	var hud: Node = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var crate := world.place_building("crate", _spot_near(world, "crate", world.gen.spawn_cell + Vector2i(12, 12)))
	p.build_state = Player.BuildState.NONE
	p.target_cell = crate.cell
	var facing: String = hud.remove_hint(world, crate.cell)
	p.build_state = Player.BuildState.PLACING
	var placing: String = hud.remove_hint(world, crate.cell)
	p.build_state = Player.BuildState.NONE
	var remove_key := InputSetup.with_keys("{demolish}")
	check(facing == "[%s] Remove" % remove_key and placing == "",
		"facing a building while not placing shows a hint with the bound remove key (%s)" % facing)
	world.remove_building(crate.cell)

	var shore := Vector2i(-1, -1)
	for y in world.gen.map_size:
		for x in world.gen.map_size:
			if shore.x < 0 and world.is_water_edge(Vector2i(x, y)):
				shore = Vector2i(x, y)
	p.target_cell = shore
	var no_rod: String = hud.cast_hint(world, p)
	p.inventory.add(Fishing.ROD, 1)
	var with_rod: String = hud.cast_hint(world, p)
	var use_key := InputSetup.with_keys("{use}")
	check(no_rod == "" and with_rod == "Tap %s to cast" % use_key,
		"facing water at the shore with a rod shows the cast hint (%s)" % with_rod)
	p.inventory.remove(Fishing.ROD, 1)


func _test_stack_split_clicks(main: Node) -> void:
	print("Stack split clicks")
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var bar: InventoryBar = main.hud.bars[0]
	var saved_target := p.target_cell
	var saved_menu := GameSession.menu_open
	GameSession.menu_open = false

	var cell := _free_cell_near(world, world.gen.spawn_cell + Vector2i(5, 5), [])
	var crate: Building = world.place_building("crate", cell)
	p.target_cell = cell
	crate.storage.clear()
	p.inventory.clear()

	# Helper unit checks for odd rounding
	check(InventoryBar.transfer_amount(5, false, true, false) == 3 and InventoryBar.transfer_amount(3, false, true, false) == 2
		and InventoryBar.transfer_amount(1, false, true, false) == 1 and InventoryBar.transfer_amount(10, true, false, false) == 10
		and InventoryBar.transfer_amount(10, false, false, true) == 1,
		"transfer_amount matches 100%, 50% rounded up, and 1 item")

	# Right-click moves 1 item
	p.inventory.slots[0] = {"id": "regolith", "count": 5}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_RIGHT)
	check(p.inventory.count("regolith") == 4 and crate.storage.count("regolith") == 1,
		"right-click moves 1 item to faced crate")

	# Shift-click moves 50% rounded up (5 -> 3)
	p.inventory.clear()
	crate.storage.clear()
	p.inventory.slots[0] = {"id": "regolith", "count": 5}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, false, true)
	check(p.inventory.count("regolith") == 2 and crate.storage.count("regolith") == 3,
		"Shift-click moves half of odd stack (5 -> 3 moved, 2 left)")

	# Ctrl-click moves 100%
	p.inventory.clear()
	crate.storage.clear()
	p.inventory.slots[0] = {"id": "iron_ore", "count": 17}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
	check(p.inventory.count("iron_ore") == 0 and crate.storage.count("iron_ore") == 17,
		"Ctrl-click moves entire stack (17 -> 17 moved, 0 left)")

	# Full destination loses or duplicates nothing
	p.inventory.clear()
	crate.storage.clear()
	for i in crate.storage.slots.size():
		crate.storage.slots[i] = {"id": "glass", "count": Inventory.STACK_MAX}
	crate.storage.slots[0] = {"id": "regolith", "count": Inventory.STACK_MAX - 2}
	p.inventory.slots[0] = {"id": "regolith", "count": 10}
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
	check(p.inventory.count("regolith") == 8 and crate.storage.count("regolith") == Inventory.STACK_MAX,
		"nearly full destination takes only what fits and keeps overflow in bag")
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_RIGHT)
	check(p.inventory.count("regolith") == 8 and crate.storage.count("regolith") == Inventory.STACK_MAX,
		"full destination rejects transfer with zero item loss")

	# No storage targeted leaves items untouched
	p.target_cell = cell + Vector2i(20, 20)
	_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
	check(p.inventory.count("regolith") == 8, "Ctrl-click without faced storage keeps all items")

	# Sort button uses Inventory.sort()
	p.target_cell = cell
	p.inventory.clear()
	p.inventory.slots[2] = {"id": "glass", "count": 2}
	p.inventory.slots[4] = {"id": "regolith", "count": 10}
	p.inventory.slots[6] = {"id": "regolith", "count": 5}
	_bar_click(bar, bar.sort_rect().get_center(), MOUSE_BUTTON_LEFT)
	check(p.inventory.slots[0] == {"id": "regolith", "count": 15} and p.inventory.slots[1] == {"id": "glass", "count": 2},
		"sort button merges and sorts bag deterministically")

	# Works across UI scales 80% to 150%
	var window := main.get_viewport() as Window
	var saved_scale := window.content_scale_factor if window != null else 1.0
	var scale_ok := true
	for s: float in [0.8, 1.0, 1.25, 1.5]:
		if window != null:
			window.content_scale_factor = s
		main.hud._fit_bars(Vector2(1600, 900) / s)
		crate.storage.clear()
		p.inventory.clear()
		p.inventory.slots[0] = {"id": "iron_ore", "count": 7}
		_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, false, true)
		_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_RIGHT)
		_bar_click(bar, bar.slot_rect(0).get_center(), MOUSE_BUTTON_LEFT, true, false)
		scale_ok = scale_ok and p.inventory.count("iron_ore") == 0 and crate.storage.count("iron_ore") == 7
	if window != null:
		window.content_scale_factor = saved_scale
	check(scale_ok, "Ctrl, Shift and right-click transfers work at UI scale 80% to 150%")

	world.remove_building(cell)
	p.target_cell = saved_target
	GameSession.menu_open = saved_menu
	p.inventory.clear()


const MAP_SHIFT := 100.0  # px the minimap is moved sideways to see the bars follow it


## #613: the inventory frames and quick hotbar keep clear of the minimap and each other.
func _test_bars_clear_minimap(main: Node) -> void:
	print("Bars clear of the minimap")
	var hud = main.hud
	var p: Player = main.get_node("Logic/Objects/Player1")
	var minimap: Minimap = hud.minimap
	var bad: Array[String] = []

	var view := Vector2(1600, 900)
	var bar: InventoryBar = hud.bars[0]
	p.wear("backpack", 2)
	var home := minimap.position
	var menu: BuildMenu = hud.menus[0]
	hud._fit_bars(view)
	var right_by_map: float = menu.room.y
	minimap.position.x -= MAP_SHIFT
	hud._fit_bars(view)
	var right_moved: float = menu.room.y
	minimap.visible = false
	hud._fit_bars(view)
	var right_hidden: float = menu.room.y
	minimap.visible = true
	minimap.position = home
	hud._fit_bars(view)
	check(is_equal_approx(right_moved, right_by_map - MAP_SHIFT) and is_equal_approx(right_hidden, right_by_map),
		"the bars' room follows the minimap when it moves (%.0f to %.0f), and keeps clear of the status block when it hides (%.0f)" % [right_by_map, right_moved, right_hidden])

	var last := p.inventory.slots.size() - 1
	bar.fit(view.y, 0.0, bar.narrowest_width())  # room for no more than the second row
	p.inventory.clear()
	p.inventory.slots[last] = {"id": "boots_1", "count": 1}
	var hovered := bar.hover_text(bar.slot_rect(last).get_center())
	var saved_menu := GameSession.menu_open
	GameSession.menu_open = false
	_bar_click(bar, bar.slot_rect(last).get_center(), MOUSE_BUTTON_LEFT)
	var equipped: bool = p.gear.boots == 1
	p.inventory.clear()
	p.inventory.slots[last] = {"id": "regolith", "count": 2}
	_bar_click(bar, bar.sort_rect().get_center(), MOUSE_BUTTON_LEFT)
	GameSession.menu_open = saved_menu
	check(bar.rows == InventoryBar.WRAPPED_ROWS and hovered.begins_with(Items.item_name("boots_1")) and equipped
		and p.inventory.slots[0] == {"id": "regolith", "count": 2},
		"on a wrapped bar, second-row equip and sort clicks land on what is drawn")

	bad.append_array(_bar_layouts(hud, [p]))
	check(bad.is_empty(), "8, 12 and 16 slots at 1280x720 and 1600x900: frames and hotbar never meet the minimap or each other %s" % [bad])
	p.wear("backpack", 0)
	p.wear("boots", 0)
	p.inventory.clear()


## The overlaps with every backpack tier on `wearers`, at both screen sizes.
func _bar_layouts(hud: CanvasLayer, wearers: Array) -> Array[String]:
	var out: Array[String] = []
	for view: Vector2 in [Vector2(1280, 720), Vector2(1600, 900)]:
		for tier in Gear.max_tier("backpack") + 1:
			for wearer: Player in wearers:
				wearer.wear("backpack", tier)
			hud._fit_bars(view)
			out.append_array(_bar_overlaps(hud, view))
	return out


## One line per pair of HUD rects that meet, and per bar frame that leaves the screen.
func _bar_overlaps(hud: CanvasLayer, view: Vector2) -> Array[String]:
	var rects := {
		"minimap": hud.minimap_rect(view),
		"hotbar": Rect2(Vector2(hud.hotbar.left, hud.hotbar.bottom - QuickHotbar.frame_size(Player.HOTBAR_SIZE).y), QuickHotbar.frame_size(Player.HOTBAR_SIZE)),
	}
	for i in hud.bars.size():
		var bar: InventoryBar = hud.bars[i]
		rects["inventory %d" % (i + 1)] = Rect2(bar.position + bar.inventory_frame().position, bar.inventory_frame().size)
		rects["gear %d" % (i + 1)] = Rect2(bar.position + bar.gear_frame().position, bar.gear_frame().size)
	var out: Array[String] = []
	var names := rects.keys()
	for i in names.size():
		var r: Rect2 = rects[names[i]]
		var at := "%s, %d slots, %d players" % [view, hud.players[0].inventory.slots.size(), hud.players.size()]
		if not Rect2(Vector2.ZERO, view).encloses(r):
			out.append("%s off screen at %s" % [names[i], at])
		for j in range(i + 1, names.size()):
			if r.intersects(rects[names[j]]):
				out.append("%s meets %s at %s" % [names[i], names[j], at])
	return out


## #381: HUD, StatusBlock, InventoryBar, BuildMenu, and Minimap stay inside 1920x1080 and 1280x720 across 80%-150%.
func _test_ui_scale_bounds(main: Node) -> void:
	print("UI scale bounds")
	var window := main.get_viewport() as Window
	var saved_scale := GameSettings.ui_scale
	var saved_content_scale := window.content_scale_factor if window != null else 1.0
	var p: Player = main.get_node("Logic/Objects/Player1")
	var hud = main.hud
	var bar: InventoryBar = hud.bars[0]
	var menu: BuildMenu = hud.menus[0]
	var block: StatusBlock = hud.status_block
	var prev_state := p.build_state
	p.build_state = Player.BuildState.MENU
	var clipped := []
	for res: Vector2 in [Vector2(1920, 1080), Vector2(1280, 720)]:
		for pct in [80, 90, 100, 110, 120, 130, 140, 150]:
			var s := float(pct) / 100.0
			GameSettings.ui_scale = s
			GameSettings.apply_ui_scale(window)
			# With stretch/mode="canvas_items" and aspect="expand" on 1600x900 base, both 16:9 sizes map to 1600x900 / s.
			var target_view := Vector2(1600.0, 900.0) / s
			var target_bounds := Rect2(Vector2.ZERO, target_view).grow(1.0)
			block._process(0.0)
			hud._fit_bars(target_view)
			menu._process(0.0)
			menu._place_dock(target_view)
			var vp_bounds := Rect2(Vector2.ZERO, menu.get_viewport_rect().size).grow(1.0)
			var bar_rect := Rect2(bar.position, bar.size)
			var menu_rect := menu.dock_rect()
			var top_rect := Rect2(block.position, block.size)
			if not target_bounds.encloses(bar_rect):
				clipped.append("%dx%d @ %d%% InventoryBar %s outside %s" % [int(res.x), int(res.y), pct, bar_rect, target_view])
			if not target_bounds.encloses(menu_rect):
				clipped.append("%dx%d @ %d%% BuildMenu %s exceeds %s" % [int(res.x), int(res.y), pct, menu_rect, target_view])
			if not vp_bounds.encloses(top_rect) or top_rect.size.x > target_view.x:
				clipped.append("%dx%d @ %d%% StatusBlock %s exceeds %s (vp %s)" % [int(res.x), int(res.y), pct, top_rect, target_view, vp_bounds.size])
	p.build_state = prev_state
	GameSettings.ui_scale = saved_scale
	if window != null:
		window.content_scale_factor = saved_content_scale
	check(clipped.is_empty(), "HUD and BuildMenu fit inside 1920x1080 and 1280x720 at 80%-150% (%s)" % [clipped])


## #525: with the clock stopped the status block is not redrawn and the goal line only looks for changes on its timer.
func _test_idle_redraws(main: Node) -> void:
	print("Idle HUD redraws")
	var bar: StatusBlock = main.hud.status_block
	var overlay: GoalOverlay = main.hud.goal_overlay
	overlay.toasts.clear()
	GameClock.set_speed_index(0)
	await get_tree().create_timer(GoalOverlay.SLIDE_SECONDS * 2.0).timeout
	var draws := {"bar": 0, "goal": 0, "items": 0}
	bar.draw.connect(func() -> void: draws.bar += 1)
	(main.hud._bar_canvas as Control).draw.connect(func() -> void: draws.items += 1)
	overlay.draw.connect(func() -> void: draws.goal += 1)
	const IDLE_SECONDS := 0.5
	await get_tree().create_timer(IDLE_SECONDS).timeout
	var allowed := int(IDLE_SECONDS / GoalOverlay.REFRESH_SECONDS) + 1
	check(draws.bar == 0 and draws.goal >= 1 and draws.goal <= allowed,
		"an idle HUD leaves the status block alone and checks the goal line on its timer (%s in %.1f s)" % [draws, IDLE_SECONDS])
	var idle_draws: int = draws.items
	var p: Player = main.get_node("Logic/Objects/Player1")
	p.inventory.add("iron_ore", 1)
	await get_tree().process_frame
	await get_tree().process_frame
	check(idle_draws == 0 and draws.items == 1,
		"the inventory bar is drawn again only when its content changes (idle %d, after one item %d)" % [idle_draws, draws.items])
	GameClock.elapsed += GameClock.DAY_LENGTH / 24.0  # one game hour
	for i in 3:
		await get_tree().process_frame
	check(draws.bar == 1 and bar._model.time_text == "%02d:%02d" % [GameClock.minutes_of_day() / 60, GameClock.minutes_of_day() % 60],
		"the status block is redrawn once when the clock moves on (%d, %s)" % [draws.bar, bar._model.time_text])
	draws.goal = 0
	overlay.show_toast("Test")
	for i in 5:
		await get_tree().process_frame
	check(draws.goal >= 4, "a toast still animates on every frame (%d)" % draws.goal)
	overlay.toasts.clear()


## #382: HUD goal hint scales font size and line height for small, normal and large.
func _test_hint_text_size(main: Node) -> void:
	print("Hint text size")
	var overlay: GoalOverlay = main.hud.goal_overlay
	var saved := GameSettings.hint_text_size
	var fonts: Array[int] = []
	var heights: Array[float] = []
	overlay.toasts.clear()
	overlay.open_choice = true
	for key: String in ["small", "normal", "large"]:
		GameSettings.hint_text_size = key
		fonts.append(overlay.hint_font_size())
		overlay.relayout()
		heights.append(overlay.bottom())
	GameSettings.hint_text_size = saved
	overlay.open_choice = null
	check(fonts == [11, 13, 17] and heights[0] < heights[1] and heights[1] < heights[2],
		"the opened goal line scales across small, normal and large (fonts=%s heights=%s)" % [fonts, heights])


const PARTNER_AWAY := Vector2(40.0, 0.0)  # cells the other colonist walks off, far outside any view


## #597: online, the camera and HUD belong to the colonist of the player at this screen.
func _test_online_own_colonist() -> void:
	print("Own colonist online")
	var host: Node = load("res://scenes/main.tscn").instantiate()
	host.world_seed = 42
	add_child(host)
	await get_tree().process_frame
	host.coop.join_remote(7)
	var host_p1: Player = host.coop.player(1)
	var host_p2: Player = host.coop.player(2)
	host_p2.set_physics_process(false)
	host_p2.global_position += PARTNER_AWAY * World.TILE
	for i in 3:
		await get_tree().process_frame
	var host_follows: bool = host.camera.player == host_p1
	var host_hides: bool = host.hud.bars.size() == 1 and host.hud.bars[0].player == host_p1 \
		and host.coop.overlay.arrow_player == host_p2
	host_p2.global_position = host_p1.global_position
	var save: Dictionary = host.save_data()
	save["seat"] = 2
	save["mirror"] = true
	host.free()

	GameSession.pending_load = save
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var p1: Player = main.coop.player(1)
	var p2: Player = main.coop.player(2)
	p1.set_physics_process(false)
	p2.set_physics_process(false)
	var world: World = main.world
	var crate_cell := world.gen.spawn_cell + Vector2i(3, 3)
	var crate := world.place_building("crate", crate_cell)
	p1.target_cell = world.gen.spawn_cell
	p2.target_cell = crate_cell
	await get_tree().process_frame
	var hud = main.hud
	check(hud.players == ([p2] as Array[Player]) and hud.hotbar.player == p2 and hud.minimap.player == p2
		and hud.should_suppress_status_tag(crate) and hud.status_block.focus == crate,
		"a client in slot 2 has its own hotbar, minimap, tags and status block")

	var partner_at := p2.global_position + PARTNER_AWAY * World.TILE
	p1.global_position = partner_at
	main.camera.snap_to_target()
	for i in 3:
		await get_tree().physics_frame
		await get_tree().process_frame
	check(host_follows and main.camera.player == p2 and p1.global_position == partner_at
		and main.camera.focus_px().distance_to(p2.global_position) < main.camera.focus_px().distance_to(partner_at),
		"each screen's camera follows its own colonist, without pulling the other back")
	check(host_hides and hud.bars.size() == 1 and hud.bars[0].player == p2 and main.coop.players().size() == 2
		and main.coop.overlay.arrow_player == p1 and main.coop.overlay.arrow_tip().is_finite(),
		"the other player's bar is hidden; they keep their name tag and get an edge arrow")

	hud._forecast_chip.pressed.emit()
	var opened := p2.log_open
	_press_key(KEY_ESCAPE)
	var closed: bool = not p2.log_open and not main.pause_menu.is_open
	_press_key(KEY_ESCAPE)
	var paused: bool = main.pause_menu.is_open
	main.pause_menu.close()
	_press_key(KEY_L)
	var by_key := p2.log_open and not p1.log_open
	_press_key(KEY_L)
	check(opened and closed and paused and by_key and not p2.log_open,
		"a client closes the log it opened with Esc or L, and Esc then opens the pause menu")
	await _free_run(main)


func _press_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event)


func _press_button(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		get_viewport().push_input(event)
