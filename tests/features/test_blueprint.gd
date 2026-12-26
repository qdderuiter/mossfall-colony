extends "res://tests/test_base.gd"
## Copy a layout (#195): pipette, Shift-drag copy, paste, one-step undo and a copy that survives a restart. Driven by
## mouse and key events, the way a player does it.

const BLOCK := Vector2i(10, 8)  # open land: the copied buildings along the top, the paste below them
const PLAYER_AT := Vector2i(4, 4)  # cells into the block: in mouse range of both
const PASTE_AT := Vector2i(2, 5)  # top-left cell of the pasted layout
const PASTE_CURSOR := PASTE_AT + Vector2i.ONE  # middle of the 3 x 3 layout
const SELECT_TO := Vector2i(8, 2)  # the drag's far corner: past the extractor and the spire


func run() -> bool:
	var saved_layout := GameSettings.copied_layout
	await _test_pipette()
	await _test_copy_paste_undo()
	await _test_tiers_and_turning()
	await _test_host_paste()
	_test_hotkeys()
	GameSettings.copied_layout = saved_layout
	GameSettings.save()
	return true


func _test_pipette() -> void:
	print("Pipette")
	var main := await _fresh_run()
	GameClock.set_speed_index(1)  # using a building is frozen while paused
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var block := await _stand_in_block(world, p)
	var burner := world.place_building("burner_gen", block, 1)
	var crate := world.place_building("crate", block + Vector2i(3, 0))
	var lodge := world.place_building("lodge", block + Vector2i(5, 0))
	var heard := _listen(p)

	await _move_mouse(world, burner.cell)
	await _mouse_button(world, burner.cell, MOUSE_BUTTON_MIDDLE, true)
	await _mouse_button(world, burner.cell, MOUSE_BUTTON_MIDDLE, false)
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "burner_gen" and p.placing_rot == 1,
		"middle click on a building starts placing it, turned the same way (%s, rot %d)" % [p.placing_id, p.placing_rot])
	await _key(KEY_ESCAPE)

	var yaw := (get_viewport().get_camera_3d() as CameraRig).rotation.y
	await _move_mouse(world, crate.cell)
	await _key(KEY_C)
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "crate",
		"C with the mouse on a building starts placing it (%s)" % p.placing_id)
	check(is_equal_approx((get_viewport().get_camera_3d() as CameraRig).rotation.y, yaw), "that C does not turn the camera too")
	await _move_mouse(world, lodge.cell)
	await _key(KEY_C)  # already placing: the building under the placement cursor
	check(p.placing_id == "habitat" and heard.any(func(t: String) -> bool: return "Lodge is an upgrade" in t),
		"C on a Lodge while placing picks the Habitat it grows from (%s)" % p.placing_id)
	await _key(KEY_ESCAPE)

	p.facing = Vector2.UP
	p.global_position = world.center_of(crate.cell + Vector2i(0, 1))
	await _move_mouse(world, block + Vector2i(3, 3))  # empty ground
	await _key(KEY_Q)
	check(p.build_state == Player.BuildState.NONE and crate.priority != Building.PRIORITY_NORMAL,
		"with the mouse on empty ground Q still steps the priority of the crate you face")
	await _move_mouse(world, burner.cell)
	await _walk_a_step(p)
	p.global_position = world.center_of(crate.cell + Vector2i(0, 1))
	p.facing = Vector2.UP
	var priority: int = crate.priority
	await _key(KEY_Q)
	check(p.build_state == Player.BuildState.NONE and crate.priority != priority,
		"after walking, a resting mouse no longer takes Q from the building you face")
	main.queue_free()
	await get_tree().process_frame


## Copies solar, pole, smelter and burner beside a vein extractor and the spire, pastes them with one spot taken and
## too little iron plate, undoes it, and pastes again in a fresh run from the settings file.
func _test_copy_paste_undo() -> void:
	print("Copy, paste and undo")
	var extractor: Dictionary = Buildings.def("vein_extractor").duplicate()
	extractor.script = "res://scripts/buildings/decor.gd"  # the real one needs a vein under it; its zone rule is kept
	Buildings.test_defs["vein_extractor"] = extractor
	GameSettings.copied_layout = []
	var main := await _fresh_run()
	var world: World = main.world
	world.power.legacy_shared_grid = false  # so the pasted solar panel needs the pasted pole
	var p: Player = main.get_node("Logic/Objects/Player1")
	var block := await _stand_in_block(world, p)
	world.place_building("solar", block)
	world.place_building("power_pole", block + Vector2i(1, 0))
	world.place_building("smelter", block + Vector2i(2, 0))
	world.place_building("burner_gen", block + Vector2i(0, 1), 1)
	world.place_building("vein_extractor", block + Vector2i(4, 0))
	world.place_building("signal_spire", block + Vector2i(6, 0))
	var heard := _listen(p)

	await _move_mouse(world, block)
	await _mouse_button(world, block, MOUSE_BUTTON_LEFT, true, true)
	await _move_mouse(world, block + SELECT_TO, true)
	await _mouse_button(world, block + SELECT_TO, MOUSE_BUTTON_LEFT, false, true)
	var expected: Array[Dictionary] = [
		{"id": "solar", "offset": Vector2i(0, 0), "rot": 0},
		{"id": "power_pole", "offset": Vector2i(1, 0), "rot": 0},
		{"id": "smelter", "offset": Vector2i(2, 0), "rot": 0},
		{"id": "burner_gen", "offset": Vector2i(0, 1), "rot": 1},
	]
	check(GameSettings.copied_layout == expected, "Shift-drag copies ids, rotations and offsets (%s)" % [GameSettings.copied_layout])
	check(heard.any(func(t: String) -> bool: return "Skipped Vein extractor, Signal spire" in t),
		"the zone-bound extractor and the unique spire are skipped with a message")

	var cursor := block + PASTE_CURSOR
	var obstacle := world.place_building("crate", block + PASTE_AT + Vector2i(2, 0))  # where the smelter would go
	p.inventory = Inventory.new(Gear.BASE_SLOTS)
	p.inventory.add("regolith", 16)
	p.inventory.add("iron_plate", 12)  # pole 1 and solar 9 leave 2, the burner needs 6
	p.inventory.add("copper_wire", 2)
	var bag_before := p.inventory.to_save()
	var buildings_before := world.buildings.size()
	await _move_mouse(world, cursor)
	await _key(KEY_V, true)
	check(p.build_state == Player.BuildState.PASTING, "Ctrl+V starts pasting")
	await _point_at(p, cursor)
	var ghost: PasteGhost = _paste_ghost(p)
	ghost._process(0.0)
	var tints: Array[bool] = []
	for i in expected.size():
		tints.append(ghost._pieces[i].visible and ghost._pieces[i]._model_mat.emission == BuildGhost.VALID)
	check(tints == [true, true, false, false],
		"ghosts are green for solar and pole, red for the blocked smelter and the unaffordable burner (%s)" % [tints])
	check(main.hud._placing_text(p).contains("31 Rock") and main.hud._placing_text(p).contains("Pasting 4 buildings"),
		"while pasting the HUD shows what the whole layout costs")

	await _mouse_button(world, cursor, MOUSE_BUTTON_LEFT, true)
	await _mouse_button(world, cursor, MOUSE_BUTTON_LEFT, false)
	var at := block + PASTE_AT
	var solar := world.building_at(at)
	check(solar != null and solar.id == "solar" and world.building_at(at + Vector2i(1, 0)).id == "power_pole"
		and world.building_at(at + Vector2i(0, 1)) == null and world.building_at(at + Vector2i(2, 0)) == obstacle,
		"a click places the valid pieces (the pole before the panel it powers) and leaves the rest")
	check(p.inventory.count("regolith") == 10 and p.inventory.count("iron_plate") == 2 and p.inventory.count("copper_wire") == 0,
		"only the placed pieces are paid")
	var report: String = heard.back()
	check("Pasted 2 of 4" in report and "Total cost: " in report and "31 Rock" in report,
		"the paste reports the total cost (%s)" % report)
	check("Missing: " in report and "5 Iron ore" in report and "4 Iron plate" in report and "1 blocked: Something is already here" in report,
		"and what is missing or in the way")

	await _key(KEY_Z, true)
	check(world.buildings.size() == buildings_before and world.building_at(at) == null and p.inventory.to_save() == bag_before,
		"one Ctrl+Z takes back the whole paste and gives back exactly what it cost")
	main.queue_free()
	await get_tree().process_frame

	GameSettings.copied_layout = []  # a restart: the game reads the copy back from the settings file
	GameSettings.load_and_apply()
	check(GameSettings.copied_layout == expected, "the copy is read back from the settings file (%s)" % [GameSettings.copied_layout])
	var again := await _fresh_run()
	var next: Player = again.get_node("Logic/Objects/Player1")
	await _key(KEY_V, true)
	check(next.build_state == Player.BuildState.PASTING and next.paste_pieces == expected,
		"a new run pastes the copy made before the restart")
	again.queue_free()
	await get_tree().process_frame
	Buildings.test_defs.clear()


## Upgraded drills paste as they are and cost every step; R turns the whole layout.
func _test_tiers_and_turning() -> void:
	print("Upgrades and turning")
	var drill_cost: Dictionary = Buildings.def("drill").cost
	var step: Dictionary = Buildings.upgrade_of("drill").cost
	var mk2 := Blueprint.piece_cost("drill_mk2")
	check(mk2.circuit == step.circuit and mk2.frame == step.frame and mk2.regolith == drill_cost.regolith,
		"a pasted Drill Mk2 costs the drill and its upgrade, never nothing (%s)" % [mk2])
	var row: Array[Dictionary] = [{"id": "crate", "offset": Vector2i.ZERO, "rot": 0}, {"id": "burner_gen", "offset": Vector2i(1, 0), "rot": 0}]
	var turned := Blueprint.rotated(row)
	check(turned[0].offset == Vector2i(0, 0) and turned[1].offset == Vector2i(0, 1) and turned[1].rot == 1,
		"R turns the layout a quarter turn, rotatable pieces with it (%s)" % [turned])
	var bad := [{"id": "crash_pod", "offset": Vector2i.ZERO, "rot": 0}, {"id": "nothing", "offset": Vector2i.ZERO, "rot": 0},
		{"id": "crate", "offset": Vector2i(-5, 0), "rot": 0}, "junk", row[0]]
	check(Blueprint.sanitize(bad) == [row[0]], "a damaged settings file or a client can only paste real, copyable pieces")

	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	await _stand_in_block(world, p)
	GameSettings.copied_layout = row
	await _key(KEY_V, true)
	p.facing = Vector2.LEFT
	await get_tree().physics_frame
	await get_tree().physics_frame
	var right_edge := p.paste_origin().x + Blueprint.bounds(p.paste_pieces).x - 1
	check(right_edge == p.target_cell.x,
		"with no mouse the pasted row ends at the faced cell, clear of the player (%s, %s)" % [p.paste_origin(), p.target_cell])
	await _key(KEY_R)
	check(p.paste_pieces == turned, "R while pasting turns the ghost")
	p.remember_building("crate")
	await _key(KEY_1)
	check(p.build_state == Player.BuildState.PLACING and p.placing_id == "crate", "1 still picks from the hotbar while pasting")
	main.queue_free()
	await get_tree().process_frame


## The host of a co-op run pastes what a client asks for, making its cable by hand from wood.
func _test_host_paste() -> void:
	print("Paste for a co-op client")
	var main := await _fresh_run()
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var block := await _stand_in_block(world, p)
	p.inventory = Inventory.new(Gear.BASE_SLOTS)
	p.inventory.add("regolith", 8)
	p.inventory.add("wood", 1)
	var pieces: Array = [{"id": "crate", "offset": Vector2i.ZERO, "rot": 0}, {"id": "cable", "offset": Vector2i(1, 0), "rot": 0},
		{"id": "crash_pod", "offset": Vector2i(2, 0), "rot": 0}]
	var requests := Requests.new()
	requests._perform(p, Requests.Act.PASTE, [pieces, block + Vector2i(4, 6)])
	var crate := world.building_at(block + Vector2i(4, 6))
	var cable := world.building_at(block + Vector2i(5, 6))
	check(crate != null and crate.id == "crate" and cable != null and cable.id == "cable" and world.building_at(block + Vector2i(6, 6)) == null
		and p.inventory.count("wood") == 0 and p.inventory.count("cable") == 3,
		"the host pastes a client's pieces, drops what can't be copied and makes the cable from wood")
	requests.free()
	main.queue_free()
	await get_tree().process_frame


## V pastes (Ctrl+V still does) and C copies the building under the mouse.
func _test_hotkeys() -> void:
	print("Hotkeys")
	var paste := KEY_V
	check(InputSetup.keys_of("paste_layout") == [paste] and InputSetup.conflicts("paste_layout", paste).is_empty(),
		"V pastes and no other action uses it")
	check(InputSetup.keys_of("p1_copy") == [KEY_C] and InputSetup.conflicts("p1_copy", KEY_C).is_empty(),
		"C copies and no other action uses it")
	var free := true
	for slot in Player.HOTBAR_SIZE:
		var action := InputSetup.HOTBAR_PREFIX + str(slot + 1)
		var code: int = KEY_1 + slot
		free = free and InputSetup.keys_of(action) == [code] and InputSetup.conflicts(action, code).is_empty()
	check(free, "the quick-build hotbar keeps 1..5 to itself")


## The player in a block of open land, with the camera settled on them. Returns the block's top-left cell.
func _stand_in_block(world: World, p: Player) -> Vector2i:
	var block := _find_block(world, world.gen.spawn_cell, BLOCK.x, BLOCK.y)
	p.global_position = world.center_of(block + PLAYER_AT)
	p.velocity = Vector2.ZERO
	for item: String in ["aluminium", "circuit", "copper_wire", "frame", "glass", "iron_plate"]:
		world.note_item(item)  # everything built here is unlocked
	var cam := get_viewport().get_camera_3d() as CameraRig
	cam.snap_to_target()
	await get_tree().process_frame
	return block


func _listen(p: Player) -> Array[String]:
	var heard: Array[String] = []
	p.message.connect(func(text: String) -> void: heard.append(text))
	return heard


func _paste_ghost(p: Player) -> PasteGhost:
	for g: PasteGhost in get_tree().get_nodes_in_group("paste_ghosts"):
		if g.player == p and not g.is_queued_for_deletion():
			return g
	return null


func _screen_of(world: World, cell: Vector2i) -> Vector2:
	var px := world.center_of(cell)
	return get_viewport().get_camera_3d().unproject_position(Space.to_3d(px, world.terrain_view.height_at_px(px)))


func _move_mouse(world: World, cell: Vector2i, held := false) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	await _send_mouse(event, world, cell)


func _mouse_button(world: World, cell: Vector2i, button: MouseButton, down: bool, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.shift_pressed = shift
	await _send_mouse(event, world, cell)


## Sends `event` over `cell` through Input, as the OS would, so it takes window coordinates.
func _send_mouse(event: InputEventMouse, world: World, cell: Vector2i) -> void:
	event.position = get_viewport().get_final_transform() * _screen_of(world, cell)
	event.global_position = event.position
	await get_tree().physics_frame
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await get_tree().physics_frame
	await get_tree().physics_frame


## Presses and lets go of a key, with Ctrl held when `ctrl`.
func _key(code: Key, ctrl := false) -> void:
	await get_tree().physics_frame
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().physics_frame
		await get_tree().physics_frame


## One tick with the placement cursor on `cell`; headless has no pointer position for later ticks to read.
func _point_at(p: Player, cell: Vector2i) -> void:
	var frame := PlayerInput.new()
	frame.cursor_cell = cell
	await get_tree().physics_frame
	p.inject_input(frame)
	await get_tree().physics_frame


func _walk_a_step(p: Player) -> void:
	var step := PlayerInput.new()
	step.direction = Vector2.RIGHT
	await get_tree().physics_frame
	p.inject_input(step)
	await get_tree().physics_frame
	await get_tree().physics_frame
