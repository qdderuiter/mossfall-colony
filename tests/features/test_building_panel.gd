extends "res://tests/test_base.gd"
## The panel of a machine, the tag over it and its recipe screen (#838), driven with real keys, pad buttons and clicks.
## One test for each acceptance criterion; the co-op presses are in test_requests.

const PAD := 0  # player 1's pad
const PLATE := "iron_plate"
const WIRE := "copper_wire"
const IRON := "iron_ore"
const COPPER := "copper_ore"
const BATCH_SECONDS := 3.0  # of plates and of wire
const VIEWS: Array[Vector2] = [Vector2(1600, 900), Vector2(1280, 720)]
const STEPS := {Vector2i.UP: "up", Vector2i.DOWN: "down", Vector2i.LEFT: "left", Vector2i.RIGHT: "right"}

var _main: Node
var _world: World
var _player: Player
var _panel: BuildingPanel
var _smelter: Machine
var _said: Array[String] = []  # every message to the player


func run() -> bool:
	print("Building panel")
	await _start_panel_run([IRON, COPPER, "regolith", "salt", "wood"])
	_world.power.legacy_shared_grid = true  # everything is linked
	for i in 3:
		_place("solar")
	_smelter = _place("smelter") as Machine
	GameClock.set_speed_index(1)  # the building keys wait while the game is paused
	await _reset()
	await _test_use()
	await _test_tag()
	await _test_stopped()
	await _test_signs()
	await _test_bottleneck_view()
	await _test_bottleneck_buildings()
	await _test_panel_order()
	await _test_panel_fits()
	await _test_recipe_screen()
	await _test_no_recipe_unlocked()
	await _test_unlock_keeps_focus()
	await _test_queue()
	await _test_load_for_the_queue()
	await _test_nonstop_to_queue()
	await _test_queue_done()
	await _test_clear()
	await _test_leftovers()
	await _test_every_button()
	await _test_focus()
	await _test_panel_rules()
	await _free_run(_main)
	return true


## A fresh run with player 1 on the keyboard and PAD, who has seen `items`.
func _start_panel_run(items: Array = Items.ITEMS.keys()) -> void:
	_main = await _fresh_run()
	_world = _main.world
	_player = _main.get_node("Logic/Objects/Player1")
	_panel = _player.building_panel
	_main.coop.pads.assign([PAD])  # next to the keyboard
	_main.coop.devices.erase(1)
	_main.coop.adopt(_player)
	_player.message.connect(func(text: String) -> void: _said.append(text))
	for item: String in items:
		_world.note_item(item)


func _place(id: String) -> Building:
	return _world.place_building(id, _spot_near(_world, id, _world.find_building("crash_pod").cell + Vector2i(6, 6)))


## An empty smelter that makes plates nonstop, a player with an empty bag in front of it, and nothing open.
func _reset(m := _smelter) -> void:
	_player.screen = null
	_player.inventory.clear()
	m.storage.clear()
	m.inputs.clear()
	m.queue.clear()
	m._queue_stopped = false
	m.progress = 0.0
	m.overdrive = false
	m.auto_restock = true
	m.crystal = ""
	m.sparkle_left = 0.0
	m.burst_left = 0.0
	m.set_recipe(m.available_recipes()[0] if m != _smelter else PLATE)
	_player._taken_ago = INF
	_said.clear()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP]:
		if _world.colony.is_open(m.cell + side):
			_player.global_position = _world.center_of(m.cell + side)
			_player.facing = Vector2(-side)
			break
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
	await get_tree().process_frame


## Presses and lets go of the control for `action` on the keyboard, or on the pad.
func _tap(action: String, by_pad := false) -> void:
	for down: bool in [true, false]:
		if by_pad:
			var event := _pad_event(action)
			if event is InputEventJoypadMotion and not down:
				event.axis_value = 0.0
			elif event is InputEventJoypadButton:
				event.pressed = down
			Input.parse_input_event(event)
		else:
			var event := InputEventKey.new()
			event.physical_keycode = InputSetup.keys_of("p1_" + action)[0] as Key
			event.pressed = down
			Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames(2)


func _pad_event(action: String) -> InputEvent:
	const TILTS := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0]}
	const BUTTONS := {"use": JOY_BUTTON_A, "cancel": JOY_BUTTON_B}
	if TILTS.has(action):
		var tilt := InputEventJoypadMotion.new()
		tilt.device = PAD
		tilt.axis = TILTS[action][0]
		tilt.axis_value = TILTS[action][1]
		return tilt
	var button := InputEventJoypadButton.new()
	button.device = PAD
	button.button_index = BUTTONS[action]
	return button


func _open(m := _smelter) -> MachinePage:
	_player.open_panel(m)
	await _frames(1)
	return _panel.page as MachinePage


func _open_recipes(m := _smelter) -> RecipePage:
	await _open(m)
	_player.screen.view = MachineScreen.RECIPES
	await _frames(1)
	return _panel.page as RecipePage


func _press_with_mouse(button: PanelButton) -> void:
	if _panel._scroll.is_ancestor_of(button):
		_panel._scroll.ensure_control_visible(button)
	await _frames(1)
	_click(button.get_global_rect().get_center())
	await _frames(1)


## What the focus is on now: a button, or the number of a bag slot.
func _focus() -> Variant:
	return _panel.focused if _panel.focused_slot == BuildingPanel.NO_SLOT else _panel.focused_slot


## The direction presses that lead to each place the focus can reach from where it is, found on the panel itself.
func _routes() -> Dictionary:
	var start: Variant = _focus()
	var routes := {start: []}
	var open: Array = [start]
	while not open.is_empty():
		var from: Variant = open.pop_front()
		for step: Vector2i in STEPS:
			_set_focus(from)
			_panel.move_focus(step)
			if not routes.has(_focus()):
				routes[_focus()] = routes[from] + [STEPS[step]]
				open.append(_focus())
	_set_focus(start)
	return routes


func _set_focus(place: Variant) -> void:
	if place is int:
		_panel._set_focus(null, place)
	else:
		_panel.focus_on(place)


## Moves the focus to `button` with the keys or the stick and presses use. False when the focus does not get there.
func _press_with_keys(button: PanelButton, by_pad: bool) -> bool:
	for step: String in _routes().get(button, []):
		await _tap(step, by_pad)
	var is_there := _panel.focused == button
	await _tap("use", by_pad)
	return is_there


func _texts(of: Node) -> Array[String]:
	var out: Array[String] = []
	for l: Label in of.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text != "":
			out.append(l.text)
	return out


func _test_use() -> void:
	await _reset()
	_smelter.storage.add(PLATE, 3)
	await _tap("use")
	var took := _player.inventory.count(PLATE) == 3 and _smelter.storage.count(PLATE) == 0 and _player.screen == null
	_smelter.storage.add(PLATE, 2)
	await _tap("use")
	var opened := _player.panel_building == _smelter and _smelter.storage.count(PLATE) == 2 and _player.inventory.count(PLATE) == 3
	await _tap("cancel")
	var closed := _player.screen == null
	await _frames(ceili(Player.AFTER_TAKE * Engine.physics_ticks_per_second))
	await _tap("use")
	var took_later := _player.screen == null and _player.inventory.count(PLATE) == 5
	await _reset()
	await _tap("use")
	var opened_empty := _player.panel_building == _smelter
	check(took and opened and closed and took_later and opened_empty and is_equal_approx(Player.AFTER_TAKE, 3.0),
		"use: use takes the output when there is any, else opens the panel; within 3 s of a take it opens the panel although new output is ready, and after that it takes again (%s)"
		% [[took, opened, closed, took_later, opened_empty]])

	await _reset()
	_smelter.storage.add(PLATE, 1)
	_smelter.inputs["iron_ore"] = 4  # only a running machine keeps its sparkle
	_smelter.sparkle_left = 5.0
	await _tap("use")
	check(_smelter.burst_left > 0.0 and _player.inventory.count(PLATE) == 1 and _player.screen == null and _said.size() == 1,
		"use: it still taps the sparkle for double speed, in one message with the take (%s)" % [_said])


func _test_tag() -> void:
	await _reset()
	_smelter.inputs = {IRON: 6}
	_smelter.storage.add(PLATE, 2)
	GameClock.set_speed_index(0)
	await _frames(1)
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var ready := _texts(tag)
	var by_key := ready == ["0:03", "2", _key_name("use"), "Take"]
	var pictures := tag.goods.find_children("*", "TextureRect", true, false)
	var has_icon: bool = pictures.size() == 1 and pictures[0].texture == _main.hud.icons.icon_for(PLATE)
	_smelter.storage.clear()
	await _frames(1)
	var empty := _texts(tag)
	var by_pad := false
	var was_pad := ControlHints.pad_in_use
	ControlHints.pad_in_use = true
	await _frames(1)
	by_pad = _texts(tag)[-2] == ControlHints.fill("{use}") and _texts(tag)[-2] != _key_name("use")
	ControlHints.pad_in_use = was_pad
	check(by_key and has_icon and by_pad and empty == ["0:03", "0", _key_name("use"), "Open"],
		"tag: a clock with the time to the next item, the item's icon with how many are ready, and only Take or Open with the key or pad button; no name and no Running (%s, %s)"
		% [ready, empty])
	var chip: String = _main.hud.prompt_chip(_world, _smelter.cell)
	check(chip == "" and _main.hud.should_suppress_status_tag(_smelter), "tag: no other text stands over the machine (%s)" % chip)
	GameClock.set_speed_index(1)


func _key_name(action: String) -> String:
	return InputSetup.with_keys("{%s}" % action)


func _test_stopped() -> void:
	await _reset()
	GameClock.set_speed_index(0)
	var icons: ModelIcons = _main.hud.icons
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var seen := {}
	for state: String in ["missing", "full", "done", "done without power"]:
		_smelter.inputs = {} if state == "missing" else {IRON: 5}
		_smelter.storage.clear()
		_smelter.storage.add(PLATE, Machine.OUTPUT_MAX if state == "full" else 0)
		_smelter._queue_stopped = state.begins_with("done")
		_world.power.legacy_shared_grid = state != "done without power"
		await _frames(1)
		seen[state] = [tag.problem.is_visible_in_tree(), tag.clock.is_visible_in_tree(), tag._sign_icon.texture]
	check(seen.missing == [true, false, icons.icon_for(IRON)] and seen.full == [true, false, icons.icon_for(PLATE)]
		and seen.done.slice(0, 2) == [false, false] and seen["done without power"].slice(0, 2) == [false, false],
		"stopped: a machine that misses a material shows that item with a warning sign and no clock, a full one its product, and a finished queue neither (%s)"
		% [seen.values().map(func(s: Array) -> Array: return s.slice(0, 2))])
	_world.power.legacy_shared_grid = true
	GameClock.set_speed_index(1)


## The warning signs over the machines no player faces (#1147), drawn by the lamp batch.
func _test_signs() -> void:
	await _reset()
	GameClock.set_speed_index(1)
	var lamps: StatusLamps = _main.status_lamps
	var iron := StatusLamps.icon_tile(IRON)
	var missing := _place("smelter") as Machine
	var full := _place("smelter") as Machine
	var spot := Vector2i(-1, -1)
	for c: Vector2i in _world.gen.deposits:
		if _world.gen.deposits[c].type == "iron" and _world.placement_error("drill", c) == "":
			spot = c
			break
	var drill := _world.place_building("drill", spot) as Drill
	missing.set_recipe(PLATE)
	full.set_recipe(PLATE)
	full.inputs = {IRON: 5}
	full.storage.add(PLATE, Machine.OUTPUT_MAX)
	_player.global_position = drill.global_position + Vector2(0.0, 4.0 * World.TILE)  # in view of all, facing none
	_player.facing = Vector2.DOWN
	await _frames(30)
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	check(tag == null and lamps.sign_tile_for(missing) == iron,
		"missing material: a machine no player faces shows the item it misses with a warning sign (%d)" % lamps.sign_tile_for(missing))
	check(lamps.sign_tile_for(full) == StatusLamps.icon_tile(PLATE),
		"full: a full machine shows its own product with the sign (%d)" % lamps.sign_tile_for(full))

	_world.power.ratio = 0.0
	lamps.refresh()  # before the power step sets the ratio again
	check(lamps.sign_tile_for(missing) == -1,
		"no power: a machine without power shows the bolt with the sign (%d)" % lamps.sign_tile_for(missing))
	_world.power.ratio = 1.0

	drill.storage.add(IRON, Drill.CAPACITY)
	await _frames(30)
	check(lamps.sign_tile_for(drill) == iron,
		"drill: a full drill shows its ore with the sign (%d)" % lamps.sign_tile_for(drill))

	full._queue_stopped = true
	missing.inputs = {IRON: 40}
	await _frames(30)
	check(lamps.sign_tile_for(missing) == -2 and lamps.lamp_state_for(missing) == Building.State.RUNNING
		and lamps.sign_tile_for(full) == -2 and lamps.lamp_state_for(full) == Building.State.IDLE,
		"no sign: a running machine and one with a finished queue keep their lamp and show no sign (%s)"
		% [[lamps.sign_tile_for(missing), lamps.sign_tile_for(full)]])
	full._queue_stopped = false

	missing.inputs.clear()
	full.inputs = {IRON: 5}
	await _frames(30)
	# one instance of the lamp batch per building that has one, so the sign is where the lamp was, not beside it
	var drawn := _world.buildings.values().filter(func(b: Building) -> bool: return lamps.lamp_position_for(b) != Vector3.INF)
	var only_sign := lamps.sign_tile_for(missing) == iron and lamps.visible_lamp_count() == drawn.size()
	await _reset()
	await _frames(1)
	tag = _main.hud.machine_tags.tag(0)
	var faced := tag != null and tag.building == _smelter and tag.problem.is_visible_in_tree() \
		and lamps.sign_tile_for(_smelter) == -2 and lamps.lamp_position_for(_smelter) == Vector3.INF
	var saved := GameSettings.machine_lamps
	GameSettings.machine_lamps = false
	await _frames(2)
	var off := lamps.sign_tile_for(missing) == -2 and lamps.sign_tile_for(drill) == -2 and tag.problem.is_visible_in_tree()
	GameSettings.machine_lamps = saved
	check(only_sign and faced and off,
		"one signal: the sign replaces the lamp, the machine a player faces has only its tag's sign, and with machine lamps off only that one shows (%s)"
		% [[only_sign, faced, off]])

	_player.global_position = drill.global_position + Vector2(0.0, 4.0 * World.TILE)
	await _frames(30)
	var was := lamps.sign_tile_for(missing)
	missing.inputs = {IRON: 40}
	await _frames(Engine.physics_ticks_per_second)
	check(was == iron and lamps.sign_tile_for(missing) == -2 and lamps.lamp_state_for(missing) == Building.State.RUNNING,
		"goes away: the sign is gone within a second after the machine starts again (%d, %d)" % [was, lamps.sign_tile_for(missing)])
	for b: Building in [missing, full, drill]:
		_world.remove_building(b.cell)
	await _reset()


## The bottleneck view (#917): one key, one check per acceptance bullet.
func _test_bottleneck_view() -> void:
	await _reset()
	GameClock.set_speed_index(1)
	var lamps: StatusLamps = _main.status_lamps
	var missing := _place("smelter") as Machine
	var full := _place("smelter") as Machine
	missing.set_recipe(PLATE)
	full.set_recipe(PLATE)
	full.inputs = {IRON: 5}
	full.storage.add(PLATE, Machine.OUTPUT_MAX)
	var saved := GameSettings.machine_lamps
	GameSettings.machine_lamps = false  # the view shows its marks without the lamps too
	_player.global_position = missing.global_position + Vector2((StatusLamps.MAX_RADIUS_CELLS + 8.0) * World.TILE, 0.0)
	await _frames(30)
	var nodes := lamps.find_children("*", "", true, false).size()
	var off_before := [lamps.visible_lamp_count(), lamps.sign_tile_for(missing), lamps.sign_tile_for(full), lamps.full_mark_for(full)]
	await _press_bottlenecks()
	var iron := StatusLamps.icon_tile(IRON)
	var far := lamps.sign_tile_for(missing)
	var full_far := [lamps.sign_tile_for(full), lamps.full_mark_for(full), lamps.full_mark_for(missing)]
	_world.power.ratio = 0.0
	lamps.refresh()  # before the power step sets the ratio again
	var bolt := lamps.sign_tile_for(missing)
	_world.power.ratio = 1.0
	check(lamps.bottlenecks and far == iron and bolt == -1,
		"bottleneck view: the key marks a machine far off with the item it waits for, or the bolt without power (%s)" % [[far, bolt]])

	await _reset()
	_smelter.inputs = {IRON: 5}
	_smelter.storage.add(PLATE, Machine.OUTPUT_MAX)
	await _frames(30)
	var tag: MachineTag = _main.hud.machine_tags.tag(0)
	var tagged := tag != null and tag.building == _smelter and tag._full.is_visible_in_tree() and not tag._warning.is_visible_in_tree()
	check(full_far == [StatusLamps.icon_tile(PLATE), true, false] and tagged,
		"bottleneck view: a full output has the crate mark and a missing input does not, also on the tag (%s)" % [[full_far, tagged]])

	_player.global_position = missing.global_position + Vector2((StatusLamps.MAX_RADIUS_CELLS + 8.0) * World.TILE, 0.0)
	await _press_bottlenecks()
	await _frames(30)
	var off_after := [lamps.visible_lamp_count(), lamps.sign_tile_for(missing), lamps.sign_tile_for(full), lamps.full_mark_for(full)]
	check(not lamps.bottlenecks and off_before == [0, -2, -2, false] and off_after == off_before
		and lamps.find_children("*", "", true, false).size() == nodes,
		"bottleneck view: off it draws nothing more and adds no node (%s, %s)" % [off_before, off_after])
	GameSettings.machine_lamps = saved
	for b: Building in [missing, full]:
		_world.remove_building(b.cell)
	await _reset()


## The buildings besides machines and drills that can stand still (#917).
func _test_bottleneck_buildings() -> void:
	await _reset()
	var lamps: StatusLamps = _main.status_lamps
	_world.note_item("aluminium")  # unlocks the extractor
	var vein := Vector2i(-1, -1)
	for z: Dictionary in _world.gen.zones:
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				if vein.x < 0 and _world.placement_error("vein_extractor", z.centre + Vector2i(dx, dy)) == "":
					vein = z.centre + Vector2i(dx, dy)
	var water := Vector2i(-1, -1)
	for x in _world.gen.grid:
		for y in _world.gen.grid:
			if water.x < 0 and _world.placement_error("shore_pump", Vector2i(x, y)) == "":
				water = Vector2i(x, y)
	var extractor := _world.place_building("vein_extractor", vein) as VeinExtractor
	var pump := _world.place_building("shore_pump", water) as ShorePump
	var burner := _place("burner_gen") as BurnerGen
	var spire := _place("signal_spire") as SignalSpire
	var hub := _place("drone_hub") as DroneHub
	var view := func(b: Building) -> Array:
		lamps.refresh()
		return [lamps.sign_tile_for(b), lamps.full_mark_for(b)]
	var none := [-2, false]
	var bolt := [-1, false]
	await _press_bottlenecks()

	var seen := [view.call(extractor)]
	extractor.storage.add(extractor.item_id(), VeinExtractor.CAPACITY)
	seen.append(view.call(extractor))
	_world.power.ratio = 0.0
	seen.append(view.call(extractor))
	_world.power.ratio = 1.0
	check(seen == [none, [StatusLamps.icon_tile(extractor.item_id()), true], bolt],
		"bottleneck view: a vein extractor shows the crate when full and the bolt without power (%s)" % [seen])

	seen = [view.call(pump)]
	pump.storage.add("water", ShorePump.CAPACITY)
	seen.append(view.call(pump))
	_world.power.ratio = 0.0
	seen.append(view.call(pump))
	_world.power.ratio = 1.0
	check(seen == [none, [StatusLamps.icon_tile("water"), true], bolt],
		"bottleneck view: a shore pump shows the crate when full and the bolt without power (%s)" % [seen])

	seen = [view.call(burner)]
	burner.deliver("wood", 1)
	seen.append(view.call(burner))
	check(seen == [[StatusLamps.icon_tile("coal"), false], none],
		"bottleneck view: a burner without fuel shows fuel, one with fuel shows nothing (%s)" % [seen])

	check(not spire.repaired and view.call(spire) == none, "bottleneck view: a broken signal spire shows no missing-part sign (%s)" % [view.call(spire)])

	spire.repaired = true
	seen = [view.call(spire)]
	spire.delivered = SignalSpire.NEEDS.duplicate()
	_world.power.ratio = 0.0
	seen.append(view.call(spire))
	_world.power.ratio = 1.0
	check(seen == [[StatusLamps.icon_tile(str(SignalSpire.NEEDS.keys()[0])), false], bolt],
		"bottleneck view: a repaired signal spire shows the part it misses, or the bolt without power (%s)" % [seen])

	_world.power.ratio = 0.0
	seen = [view.call(hub)]
	await _press_bottlenecks()
	seen.append(view.call(hub))
	_world.power.ratio = 1.0
	check(seen == [bolt, none], "bottleneck view: a drone hub without power shows the bolt, only in the view (%s)" % [seen])
	for b: Building in [extractor, pump, burner, spire, hub]:
		_world.remove_building(b.cell)
	await _reset()


func _press_bottlenecks() -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = InputSetup.keys_of("toggle_bottlenecks")[0] as Key
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames(2)


## Every text and button on the panel from top to bottom, then left to right.
func _reading_order() -> Array[String]:
	var found: Array[Array] = []
	for node: Control in _panel.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree():
			continue
		if node is Label and node.text != "" or node is Button and node.text != "":
			found.append([roundi(node.global_position.y / 24.0), node.global_position.x, node.text])
	found.sort()
	var out: Array[String] = []
	for entry in found:
		out.append(entry[2])
	return out


func _test_panel_order() -> void:
	var wrong: Array[String] = []
	var ids: Array[String] = ["smelter", "refinery", "fabricator", "grow_dome"]
	for item: String in Items.ITEMS:
		_world.note_item(item)
	for id in ids:
		var m := _smelter if id == "smelter" else _place(id) as Machine
		await _reset(m)
		await _open(m)
		var texts := _reading_order()
		var at := [m.display_name(), _panel.page.state_text(), "Load", "Take", "Change", "Overdrive", "Refill by drone", "Crystal slot",
			"Remove", "Close"].map(func(text: String) -> int: return texts.find(text))
		var sorted := at.duplicate()
		sorted.sort()
		if at.has(-1) or at != sorted:
			wrong.append("%s: %s" % [id, texts])
		if m != _smelter:
			_player.screen = null
			_world.remove_building(m.cell)
	check(wrong.is_empty(), "panel: every machine has name and status, load and take, recipe, then Overdrive, Refill by drone and last the crystal slot (%s)" % [wrong])


## The panel in its tallest states against the goal line, the inventory bar, the minimap and the status block.
func _test_panel_fits() -> void:
	var window := get_window()
	var saved_size := window.size
	var saved_factor := window.content_scale_factor
	window.size = Vector2i(1600, 900)
	var hud = _main.hud
	var fabricator := _place("fabricator") as Machine
	var hits: Array[String] = []
	var tops := {}
	hud.goal_overlay.toasts.clear()
	for view in VIEWS:
		window.content_scale_factor = 1600.0 / view.x
		for state: String in ["smelter", "queue", "fabricator recipes"]:
			var m := fabricator if state == "fabricator recipes" else _smelter
			await _reset(m)
			for recipe: String in [] if state == "smelter" else m.available_recipes().slice(0, Machine.MAX_QUEUE):
				m.queue_recipe(recipe, 5)
			if state == "fabricator recipes":
				await _open_recipes(m)
			else:
				await _open(m)
			await _frames(3)
			var at := "%s at %s" % [state, view]
			var box := _panel.get_global_rect()
			var bar: InventoryBar = hud.bars[0]
			var others := {
				"goal line": Rect2(GoalOverlay.POS, Vector2(GoalOverlay.WIDTH, hud.goal_overlay.bottom() - GoalOverlay.POS.y)),
				"alerts": Rect2(hud.alert_strip.position, Vector2(GoalOverlay.WIDTH, AlertStrip.ICON)),
				"inventory bar": Rect2(bar.position + bar.inventory_frame().position, bar.inventory_frame().size),
				"minimap": hud.minimap.get_global_rect(), "status block": hud.status_block.get_global_rect(),
			}
			for id: String in others:
				if box.intersects(others[id]):
					hits.append("%s meets the %s: %s and %s" % [at, id, box, others[id]])
			if not hud.goal_overlay.get_viewport_rect().size.is_equal_approx(view) or not Rect2(Vector2.ZERO, view).encloses(box):
				hits.append("%s is off the screen: %s" % [at, box])
			var gap: float = others["inventory bar"].position.y - box.end.y
			if gap < 0.0 or gap > UiSpace.WIDE or not is_equal_approx(box.position.x, bar.position.x + bar.inventory_frame().position.x):
				hits.append("%s does not stand on the inventory bar, %s px apart" % [at, gap])
			tops[at] = [roundi(box.position.y), roundi(_panel.page.size.y - _panel._scroll.size.y)]
	window.content_scale_factor = saved_factor
	window.size = saved_size
	_player.screen = null
	_world.remove_building(fabricator.cell)
	await _frames(3)
	check(hits.is_empty(), "panel: at 1600x900 and 1280x720 it stands at the left on the inventory bar and meets neither goal line, inventory bar nor minimap (top and px to scroll: %s) (%s)" % [tops, hits])
	var scrolled := VIEWS.slice(0, 1).any(func(view: Vector2) -> bool:
		return tops.keys().any(func(at: String) -> bool: return at.ends_with(str(view)) and tops[at][1] > 0))
	check(not scrolled, "panel: at 1600x900 nothing has to scroll")


func _test_recipe_screen() -> void:
	await _reset()
	var page := await _open()
	await _press_with_mouse(page.change_button)
	var recipes := _panel.page as RecipePage
	var before := _smelter.to_save()
	var card: RecipeCard = recipes._cards.filter(func(c: RecipeCard) -> bool: return c.recipe == WIRE)[0]
	await _press_with_mouse(card)
	var texts := _texts(recipes)
	var after := _smelter.to_save()
	for key: String in ["progress", "sparkle_left"]:
		before.erase(key)
		after.erase(key)
	var needs := "1 " + Items.item_name(COPPER).to_lower()
	check(recipes != null and texts.has(needs) and texts.has(Recipes.recipe_name(WIRE)) and before == after,
		"recipe screen: Change opens it, and a card shows what its recipe takes and changes nothing in the machine (%s)" % [texts])
	var wrong: Array[String] = []
	for c in recipes._cards:
		await _press_with_mouse(c)
		var labels: Array = recipes.find_children("*", "PanelButton", true, false).filter(
			func(b: PanelButton) -> bool: return b is not RecipeCard and b.is_visible_in_tree()).map(func(b: PanelButton) -> String: return b.text)
		if labels != ["Queue 1", "Queue 10"]:
			wrong.append("%s: %s" % [c.recipe, labels])
	check(wrong.is_empty() and recipes._cards.size() == _smelter.available_recipes().size() and recipes._cards.size() > 1,
		"recipe screen: each of the %d recipes has exactly the buttons Queue 1 and Queue 10 (%s)" % [recipes._cards.size(), wrong])


func _test_no_recipe_unlocked() -> void:
	await _reset()
	var seen := _world.seen_items.duplicate()
	_world.seen_items.clear()
	var page := await _open_recipes()
	var texts := _texts(page)
	var focus_on_close := _panel.focused == _panel.close_button
	await _tap("use")
	check(texts.size() == 1 and texts[0].contains("unlock") and focus_on_close and _player.screen == null,
		"recipe screen: without an unlocked recipe it says how they unlock, and use closes it (%s)" % [texts])
	_world.seen_items.assign(seen)


func _test_unlock_keeps_focus() -> void:
	await _reset()
	var seen := _world.seen_items.duplicate()
	_world.seen_items.erase("gold_ore")
	var page := await _open_recipes()
	var cards := page._cards.size()
	for card in page._cards:
		if card.recipe == WIRE:
			_panel.focus_on(card)
	_world.seen_items.assign(seen)
	_world.seen_items["gold_ore"] = true
	await _frames(1)
	var focused := _panel.focused as RecipeCard
	check(page._cards.size() == cards + 1 and focused in page._cards and focused.recipe == WIRE,
		"recipe screen: a recipe that unlocks leaves the focus on the card that had it")
	_world.seen_items.assign(seen)


func _pick(page: RecipePage, recipe: String) -> void:
	for card in page._cards:
		if card.recipe == recipe:
			await _press_with_mouse(card)


func _chips(page: RecipePage) -> Array:
	return page._queue_chips.filter(func(c: RecipeChip) -> bool: return c.visible).map(func(c: RecipeChip) -> String: return c.count_text())


func _test_queue() -> void:
	await _reset()
	_smelter.set_recipe("glass")  # so the first press replaces a recipe it makes nonstop
	_player.inventory.add(IRON, 11)
	var page := await _open_recipes()
	await _pick(page, PLATE)
	await _press_with_mouse(page.queue_one)
	await _press_with_mouse(page.queue_many)
	await _pick(page, WIRE)
	await _press_with_mouse(page.queue_one)
	await _pick(page, "glass")
	await _press_with_mouse(page.queue_one)
	var order := MachinePage.queue_entries(_smelter, _player)
	var badges := {}
	for card in page._cards:
		badges[card.recipe] = card.look.slice(1)
	var coral := page._queue_chips.map(func(c: RecipeChip) -> bool: return c.is_short())
	var chip := page._queue_chips[0].get_global_rect()
	var is_top_right := chip.position.x > _panel.get_global_rect().get_center().x and chip.end.y < page.global_position.y
	var fourth: String = _smelter.available_recipes().filter(func(r: String) -> bool: return not badges[r][0].is_valid_int())[0]
	_said.clear()
	await _pick(page, fourth)
	await _press_with_mouse(page.queue_one)
	var refused := _smelter.queue.size() == 3 and _said.size() == 1 and not _said[0].begins_with("Queued")
	check(order == [[PLATE, 11, false], [WIRE, 1, true], ["glass", 1, true]] and _chips(page) == ["11", "1", "1"] and is_top_right
		and badges[PLATE] == ["11", false] and badges[WIRE] == ["1", true] and coral == [false, true, true] and refused,
		"queue: up to 3 recipes in order, one that is in it gets a higher count, shown at the top right and on the cards, and coral when materials are missing (%s, %s, %s)"
		% [order, badges, _said])
	await _pick(page, PLATE)
	for i in 9:
		await _press_with_mouse(page.queue_many)
	var said_last := _said[-1]
	await _press_with_mouse(page.queue_one)
	check(_smelter.queued_batches(PLATE) == 99 and said_last == "Queued 8 Iron plate" and page.queue_one.why != "" and _said[-1] == page.queue_one.why,
		"queue: a count stops at 99 and the message says how many were added (%s, then %s)" % [said_last, _said[-1]])

	await _reset()
	_smelter.queue_recipe(PLATE, 1)
	_smelter.queue_recipe(WIRE, 1)
	_smelter.queue_recipe("glass", 1)
	_smelter.inputs = {IRON: 1, COPPER: 1, "regolith": 2, "salt": 1}
	var made: Array[String] = []
	for i in 80:
		_smelter._tick(0.25)
		for item: String in [PLATE, WIRE, "glass"]:
			if _smelter.storage.count(item) > 0 and not made.has(item):
				made.append(item)
				_smelter.storage.clear()
	check(made == [PLATE, WIRE, "glass"] and _smelter.is_done(), "queue: the recipes run in order (%s)" % [made])


func _test_load_for_the_queue() -> void:
	await _reset()
	_smelter.queue_recipe(PLATE, 20)
	_smelter.queue_recipe(WIRE, 20)
	_player.inventory.add(IRON, 30)
	_player.inventory.add(COPPER, 30)
	var page := await _open()
	await _press_with_mouse(page.load_button)
	var loaded := [30 - _player.inventory.count(IRON), 30 - _player.inventory.count(COPPER)]
	_player.screen = null
	for i in 45:
		_smelter._tick(BATCH_SECONDS)
	var wire: int = 20 * int(Recipes.RECIPES[WIRE].out[WIRE])
	check(loaded == [20, 20] and _smelter.storage.count(PLATE) == 20 and _smelter.storage.count(WIRE) == wire and _smelter.is_done(),
		"load for the whole queue: one Load takes 20 iron ore and 20 copper ore, and the machine makes both without another visit (%s, %d plates, %d wire)"
		% [loaded, _smelter.storage.count(PLATE), _smelter.storage.count(WIRE)])


func _test_nonstop_to_queue() -> void:
	await _reset()
	_smelter.inputs = {IRON: 3}
	var page := await _open_recipes()
	await _pick(page, WIRE)
	await _press_with_mouse(page.queue_one)
	var chips := _chips(page)
	_player.screen = null
	_smelter.inputs[COPPER] = 1
	var wire_early := false
	for i in 80:
		_smelter._tick(0.25)
		wire_early = wire_early or (_smelter.storage.count(WIRE) > 0 and _smelter.storage.count(PLATE) < 3)
	check(chips == ["3", "1"] and not wire_early and _smelter.storage.count(PLATE) == 3 and _smelter.storage.count(WIRE) > 0 and _smelter.is_done(),
		"from nonstop to a queue: the loaded batches are finished first, then the queue goes on (%s)" % [chips])


func _test_queue_done() -> void:
	await _reset()
	_smelter.queue_recipe(PLATE, 2)
	_smelter.inputs = {IRON: 2}
	for i in 4:
		_smelter._tick(BATCH_SECONDS)
	await _open()
	check(_texts(_panel).has("All done") and not _smelter.working() and _smelter.storage.count(PLATE) == 2,
		"queue done: the machine stops and its panel says All done (%s)" % _panel.page.state_text())


func _test_clear() -> void:
	await _reset()
	_smelter.queue_recipe(PLATE, 2)
	_smelter.queue_recipe(WIRE, 5)
	_smelter.inputs = {IRON: 6, COPPER: 5}
	var page := await _open()
	await _press_with_keys(page.clear_button, false)
	var back := _player.inventory.count(COPPER) == 5 and _player.inventory.count(IRON) == 0
	var focus_stays := _panel.focused == page.change_button and not page.clear_button.is_visible_in_tree()
	_player.screen = null
	for i in 7:
		_smelter._tick(BATCH_SECONDS)
	check(back and focus_stays and _smelter.queue.is_empty() and _smelter.storage.count(PLATE) == 6 and not _smelter.is_done(),
		"clear: it empties the queue, the machine goes on with its recipe without a limit, and the materials that recipe does not use are back in the bag (%s, %d plates)"
		% [[back, focus_stays, _smelter.queue, _smelter.is_done()], _smelter.storage.count(PLATE)])


## A nonstop machine without a whole batch switches at once, which leaves the old recipe's materials inside.
func _test_leftovers() -> void:
	await _reset()
	_smelter.set_recipe("glass")
	_smelter.inputs = {"regolith": 1, "salt": 1}
	_smelter.queue_recipe(PLATE, 1)
	_smelter.inputs[IRON] = 1
	for i in 3:
		_smelter._tick(BATCH_SECONDS)
	var page := await _open()
	var texts := _texts(page)
	await _press_with_mouse(page.clear_button)
	check(texts.has("Left over") and _player.inventory.count("regolith") == 1 and _player.inventory.count("salt") == 1
		and _smelter.unused_inputs().is_empty() and not page.clear_button.is_visible_in_tree() and _smelter.is_done(),
		"clear: with an empty queue it hands back what an earlier recipe left inside")


## Each case: what stands ready, the button to press, whether it worked.
func _button_cases() -> Dictionary:
	var page := func(field: String) -> Callable: return func() -> PanelButton: return _panel.page.get(field)
	var foot := func() -> PanelButton: return _panel._foot_left.get_child(0)
	var recipes := func() -> void: _player.screen.view = MachineScreen.RECIPES
	var queued := func(count: int) -> Callable: return func() -> bool: return _smelter.queue.size() == 1 and _smelter.queued_batches(PLATE) == count
	return {
		"load": [func() -> void: _player.inventory.add(IRON, 4), page.call("load_button"), func() -> bool: return _smelter.inputs.get(IRON, 0) == 4],
		"take": [func() -> void: _smelter.storage.add(PLATE, 4), page.call("take_button"), func() -> bool: return _player.inventory.count(PLATE) == 4],
		"change": [func() -> void: pass, page.call("change_button"), func() -> bool: return _panel.page is RecipePage],
		"queue 1": [recipes, page.call("queue_one"), queued.call(1)],
		"queue 10": [recipes, page.call("queue_many"), queued.call(10)],
		"clear": [func() -> void: _smelter.queue_recipe(PLATE, 5), page.call("clear_button"), func() -> bool: return _smelter.queue.is_empty()],
		"crystal": [func() -> void: _player.inventory.add(Items.CRYSTAL_AMBER, 1), page.call("crystal_button"),
			func() -> bool: return _smelter.crystal == Items.CRYSTAL_AMBER],
		"overdrive": [func() -> void: pass, page.call("overdrive_switch"), func() -> bool: return _smelter.overdrive],
		"drone refill": [func() -> void: pass, page.call("refill_switch"), func() -> bool: return not _smelter.auto_restock],
		"remove": [func() -> void: pass, foot, func() -> bool: return _player.removal_cell == _smelter.cell],
		"back": [recipes, foot, func() -> bool: return _panel.page is MachinePage],
		"close": [func() -> void: pass, func() -> PanelButton: return _panel.close_button, func() -> bool: return _player.screen == null],
	}


func _test_every_button() -> void:
	await _reset()
	for item: String in Buildings.upgrade_of("drone_hub").cost:
		_player.inventory.add(item, Buildings.upgrade_of("drone_hub").cost[item])
	var hub := _place("drone_hub") as DroneHub
	hub.prev_interact(_player)
	var cases := _button_cases()
	for how: String in ["mouse", "keyboard", "gamepad"]:
		var failed: Array[String] = []
		for id: String in cases:
			await _reset()
			await _open()
			cases[id][0].call()
			await _frames(1)
			var button: PanelButton = cases[id][1].call()
			var is_reached := true
			if how == "mouse":
				await _press_with_mouse(button)
			else:
				is_reached = await _press_with_keys(button, how == "gamepad")
			if not is_reached or not cases[id][2].call():
				failed.append("%s (%s, %s)" % [id, is_reached, _said])
			if _player.removal_cell != Player.NO_CELL:
				await _tap("cancel", how == "gamepad")
		check(failed.is_empty(), "buttons: load, take, change, queue 1, queue 10, clear, crystal, overdrive, drone refill, remove, back and close each work with the %s (%s)" % [how, failed])
	_player.screen = null
	_world.remove_building(hub.cell)


func _test_focus() -> void:
	await _reset()
	_smelter.queue_recipe(PLATE, 5)
	_player.inventory.slots[1] = {"id": IRON, "count": 5}
	for view: String in ["", MachineScreen.RECIPES]:
		await _open()
		_player.screen.view = view
		await _frames(1)
		var routes := _routes()
		var missed: Array[String] = []
		for button in _panel._buttons():
			if not routes.has(button):
				missed.append(button.text if button.text != "" else button.get_class())
		for slot in _player.inventory.slots.size():
			if not routes.has(slot):
				missed.append("slot %d" % slot)
		check(missed.is_empty(), "focus: the direction keys reach all %d buttons and the %d bag slots on %s (missed: %s)"
			% [_panel._buttons().size(), _player.inventory.slots.size(), "the recipe screen" if view != "" else "the panel", missed])
	for by_pad: bool in [false, true]:
		await _open()
		var outlined := _panel._buttons().filter(func(b: PanelButton) -> bool: return b.is_focused)
		var one_outline: bool = outlined.size() == 1 and outlined[0] == _panel.focused
		_smelter.inputs.clear()
		_player.inventory.slots[1] = {"id": IRON, "count": 5}
		for step: String in _routes()[1]:
			await _tap(step, by_pad)
		var on_slot: bool = _panel.focused_slot == 1 and _main.hud._focused_slot(_player) == 1 \
			and not _panel._buttons().any(func(b: PanelButton) -> bool: return b.is_focused)
		await _tap("use", by_pad)
		var loaded: bool = _smelter.inputs.get(IRON, 0) == 5 and _player.inventory.count(IRON) == 0
		await _tap("cancel", by_pad)
		check(one_outline and on_slot and loaded and _player.screen == null and not _main.pause_menu.is_open,
			"focus: one place has the amber outline, use on a bag stack loads it, and %s closes the panel (%s)"
			% ["pad B" if by_pad else "Esc", [one_outline, on_slot, loaded, _player.screen == null]])
	await _reset()
	_player.inventory.slots[2] = {"id": COPPER, "count": 3}
	_player.inventory.slots[3] = {"id": IRON, "count": 3}
	await _open()
	var hand_work: Array[int] = []
	var note := func(event: String, count: int) -> void:
		if event == Goals.HAND_WORK:
			hand_work.append(count)
	_world.goal_event.connect(note)
	var bar: InventoryBar = _main.hud.bars[0]
	_click(bar.get_global_rect().position + bar.slot_rect(2).get_center())
	_click(bar.get_global_rect().position + bar.slot_rect(3).get_center())
	await _frames(1)
	_world.goal_event.disconnect(note)
	check(_smelter.inputs.get(IRON, 0) == 3 and _player.inventory.count(COPPER) == 3 and _said.size() == 2 and hand_work == [1],
		"focus: a click on a bag stack loads it when the machine uses it and counts as work by hand, else says why not (%s, %s)" % [_said, hand_work])


## The rules that hold for every building's panel (owner, 2026-12-25).
func _test_panel_rules() -> void:
	var broken: Array[String] = []
	for state: String in ["idle", "loadable", "ready", "recipes"]:
		await _reset()
		_player.inventory.add(IRON, 5 if state != "idle" else 0)
		_smelter.storage.add(PLATE, 5 if state == "ready" else 0)
		await _open()
		if state == "recipes":
			_player.screen.view = MachineScreen.RECIPES
			await _frames(1)
		var amber := _panel._buttons().filter(func(b: PanelButton) -> bool: return b.kind == PanelButton.Kind.MAIN and b.why == "")
		var wanted: int = {"idle": 0, "loadable": 1, "ready": 1, "recipes": 0}[state]
		if amber.size() != wanted:
			broken.append("%s: %d amber buttons" % [state, amber.size()])
		if _panel.focused == null or _panel.focused.text == "Remove":
			broken.append("%s: the focus starts on Remove" % state)
		var close := _panel.close_button.get_global_rect()
		var left: Rect2 = (_panel._foot_left.get_child(0) as Control).get_global_rect()
		var box := _panel.get_global_rect()
		if not left.size.is_equal_approx(close.size) or not is_equal_approx(left.position.x - box.position.x, box.end.x - close.end.x) \
				or not is_equal_approx(left.position.y, close.position.y) or left.position.x > close.position.x:
			broken.append("%s: %s and %s are not mirrored in the bottom corners of %s" % [state, left, close, box])
		for text in _texts(_panel) + _panel._buttons().map(func(b: PanelButton) -> String: return b.text):
			if text.containsn("esc ") or text == "Esc" or text.contains("["):
				broken.append("%s names a key: %s" % [state, text])
		for section: PanelContainer in _panel.page.find_children("*", "PanelContainer", false, false):
			var inner := section.get_theme_stylebox("panel")
			if [inner.content_margin_top, inner.content_margin_bottom, inner.content_margin_left, inner.content_margin_right] != [24.0, 24.0, 20.0, 20.0] \
					or section.get_child(0).get_theme_constant("separation") != 16:
				broken.append("%s: the spacing in a section is off" % state)
		if _panel.page.get_theme_constant("separation") != 16:
			broken.append("%s: the sections are not 16 px apart" % state)
	check(broken.is_empty(), "panel rules: spacing, Close and Remove in the bottom corners, one amber button, no key names (%s)" % [broken])
