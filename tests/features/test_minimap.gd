extends "res://tests/test_base.gd"
## World map texture built off the main thread (#370).


func run() -> bool:
	await _test_map_texture_async()
	await _test_corner_minimap()
	await _test_world_map()
	await _test_world_map_pins()
	await _test_minimap_camera_jump()
	return true


## Builds the 256x256 map texture from WorldGen in under 1 s with no frame over 33 ms.
func _test_map_texture_async() -> void:
	print("Minimap texture")
	var gen := WorldGen.new().generate(42)
	var minimap := Minimap.new()
	add_child(minimap)

	var got_signal: Array[bool] = [false]
	minimap.map_ready.connect(func(_tex: ImageTexture) -> void: got_signal[0] = true)

	var t_start := Time.get_ticks_usec()
	var max_frame_ms := 0.0
	var last_tick := t_start
	minimap.start_build(gen)
	check(minimap.is_building, "start_build launches background work without blocking")
	while not minimap.is_ready():
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var frame_ms := float(now - last_tick) / 1000.0
		if frame_ms > max_frame_ms:
			max_frame_ms = frame_ms
		last_tick = now
		if float(now - t_start) / 1000.0 > 2000.0:
			break
	var total_ms := float(Time.get_ticks_usec() - t_start) / 1000.0

	check(minimap.is_ready() and got_signal[0], "map_ready fires once the texture is ready")
	check(minimap.texture != null and minimap.texture.get_width() == WorldGen.BASE_GRID and minimap.texture.get_height() == WorldGen.BASE_GRID,
		"map texture matches WorldGen.BASE_GRID (%dx%d)" % [WorldGen.BASE_GRID, WorldGen.BASE_GRID])
	check(total_ms < 1000.0, "map texture built in under 1 s (total %.2f ms, build %.2f ms)" % [total_ms, minimap.build_ms])
	check(max_frame_ms <= 33.0, "no frame over 33 ms while building (max %.2f ms)" % max_frame_ms)

	# Verify pixel colours match WorldGen regions at ocean corner (0,0) and spawn_cell.
	var img := minimap.texture.get_image()
	var corner_reg: int = gen.regions[0]
	var corner_want: Color = Minimap.REGION_COLORS.get(corner_reg, Minimap.FALLBACK_COLOR)
	var corner_got := img.get_pixel(0, 0)
	check(corner_got.is_equal_approx(corner_want), "corner pixel matches WorldGen region colour")
	var sc := gen.spawn_cell
	var spawn_reg: int = gen.regions[sc.y * WorldGen.BASE_GRID + sc.x]
	var spawn_want: Color = Minimap.REGION_COLORS.get(spawn_reg, Minimap.FALLBACK_COLOR)
	var spawn_got := img.get_pixel(sc.x, sc.y)
	check(spawn_got.is_equal_approx(spawn_want), "spawn pixel matches WorldGen region colour")

	minimap.queue_free()
	await get_tree().process_frame


## Corner minimap (#371): markers, no overlap with alerts or goal line at 1600x900, and low frame cost.
func _test_corner_minimap() -> void:
	print("Corner minimap")
	var main := await _fresh_run()
	var hud: Node = main.hud
	var world: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var mm: Minimap = hud.minimap
	check(mm != null and mm.visible, "corner minimap is mounted in the HUD")
	while not mm.is_ready():
		await get_tree().process_frame

	var spot := _open_block(world, Vector2i(2, 2), 2)
	world.place_building("crate", spot)
	mm.set_pins([{"cell": spot, "color": Color.CYAN}])
	var counts := mm.marker_counts()
	check(int(counts.player) == 1, "minimap tracks the player")
	check(int(counts.crash_pod) == 1, "minimap tracks the crash pod")
	check(int(counts.buildings) >= 1, "minimap tracks placed buildings (%d)" % int(counts.buildings))
	check(int(counts.pins) == 1, "minimap tracks pins")

	# Check rects at 1600x900 design space (no overlap with GoalOverlay or AlertStrip).
	var mm_rect := Rect2(Vector2(1600.0 - Minimap.FRAME_PX - Minimap.MARGIN_PX, 900.0 - Minimap.FRAME_PX - Minimap.MARGIN_PX),
		Vector2(Minimap.FRAME_PX, Minimap.FRAME_PX))
	var goal_rect := Rect2(Vector2(500.0, TopBar.TOP), Vector2(600.0, 120.0))
	if hud.goal_overlay != null and hud.goal_overlay.size.x > 0.0:
		goal_rect = Rect2(hud.goal_overlay.position, hud.goal_overlay.size)
	var alert_rect := Rect2(AlertStrip.POS, Vector2(360.0, 180.0))
	if hud.alert_strip != null and hud.alert_strip.size.x > 0.0 and hud.alert_strip.size.y > 0.0:
		alert_rect = Rect2(hud.alert_strip.position, hud.alert_strip.size)
	check(not mm_rect.intersects(goal_rect), "minimap clears goal line at 1600x900 (%s vs %s)" % [mm_rect, goal_rect])
	check(not mm_rect.intersects(alert_rect), "minimap clears alert strip at 1600x900 (%s vs %s)" % [mm_rect, alert_rect])

	# Frame cost of minimap on vs off over 20 frames each.
	mm.visible = false
	await get_tree().process_frame
	var t_off := Time.get_ticks_usec()
	for _i in 20:
		await get_tree().process_frame
	var off_ms := float(Time.get_ticks_usec() - t_off) / 1000.0 / 20.0
	mm.visible = true
	await get_tree().process_frame
	var t_on := Time.get_ticks_usec()
	for _i in 20:
		mm.queue_redraw()
		await get_tree().process_frame
	var on_ms := float(Time.get_ticks_usec() - t_on) / 1000.0 / 20.0
	var delta_ms := on_ms - off_ms
	check(delta_ms <= 0.5, "minimap frame cost delta <= 0.5 ms (on %.3f ms, off %.3f ms, delta %.3f ms)" % [on_ms, off_ms, delta_ms])

	await _test_minimap_base(world, mm)
	main.queue_free()
	await get_tree().process_frame


## Terrain and building dots are drawn again only after a building was placed or removed (#525).
func _test_minimap_base(world: World, mm: Minimap) -> void:
	var draws: Array[int] = [0]
	mm._base.draw.connect(func() -> void: draws[0] += 1)
	var redraw := func() -> int:
		draws[0] = 0
		for _i in 3:
			mm.queue_redraw()
			await get_tree().process_frame
		return draws[0]
	await redraw.call()
	check(await redraw.call() == 0, "a base nobody builds on is not drawn again")
	var crate := world.place_building("crate", _open_block(world, Vector2i(1, 1), 2))
	check(await redraw.call() == 1 and crate in mm._storages, "a placed crate is drawn once and can wear a badge")
	mm.visible = false
	world.remove_building(crate.cell)
	for _i in 3:
		await get_tree().process_frame
	mm.visible = true
	check(await redraw.call() >= 1 and mm._storages.all(func(b: Variant) -> bool: return is_instance_valid(b)),
		"a crate removed while the minimap is hidden is gone when it shows again")


## Full world map (#372): M opens/toggles, zoom clamped 1x..4x, pan clamped, Esc closes before PauseMenu.
func _test_world_map() -> void:
	print("Full world map")
	var main := await _fresh_run()
	var hud: Node = main.hud
	var wm: WorldMap = hud.world_map
	check(wm != null and not wm.is_open, "WorldMap starts closed in the HUD")
	var m_ev := InputEventAction.new()
	m_ev.action = "toggle_world_map"
	m_ev.pressed = true
	hud._unhandled_input(m_ev)
	check(wm.is_open and wm.visible and GameSession.map_open, "M opens the full world map and locks movement")
	var p1: Player = main.get_node("Logic/Objects/Player1")
	var start_pos := p1.global_position
	GameClock.set_speed_index(1)
	Input.action_press("p1_right")
	for _i in 6:
		await get_tree().physics_frame
	Input.action_release("p1_right")
	GameClock.set_speed_index(0)
	check(p1.global_position.is_equal_approx(start_pos), "pan keys do not walk the player while WorldMap is open")

	wm.set_zoom(0.2)
	check(is_equal_approx(wm.zoom, 1.0), "zoom clamps at 1.0x minimum")
	wm.set_zoom(9.0)
	check(is_equal_approx(wm.zoom, 4.0), "zoom clamps at 4.0x maximum")
	wm.set_zoom(2.0)
	wm.pan_by(Vector2(100.0, -80.0))
	check(wm.pan_offset.is_equal_approx(Vector2(100.0, -80.0)), "map pans smoothly when zoomed")
	wm.pan_by(Vector2(9999.0, 9999.0))
	check(wm.pan_offset.x <= WorldMap.MAP_AREA.x * 0.5 + 0.01 and wm.pan_offset.y <= WorldMap.MAP_AREA.y * 0.5 + 0.01,
		"pan clamps within map edges")
	wm.set_zoom(1.0)
	check(wm.pan_offset.is_zero_approx(), "zooming back to 1.0x recenters pan")

	var esc_ev := InputEventAction.new()
	esc_ev.action = "p1_cancel"
	esc_ev.pressed = true
	main.pause_menu._unhandled_input(esc_ev)
	hud._unhandled_input(esc_ev)
	check(not wm.is_open and not GameSession.map_open and not main.pause_menu.is_open, "Esc closes WorldMap, unlocks movement, and does not open PauseMenu")

	main.queue_free()
	await get_tree().process_frame


## Saved world map pins (#373): up to 12 pins, 6 icons, rename, delete, SaveSystem round trip, legacy save.
func _test_world_map_pins() -> void:
	print("World map pins")
	_clear_test_saves()
	var main := await _fresh_run()
	var hud: Node = main.hud
	var wm: WorldMap = hud.world_map
	var mm: Minimap = hud.minimap
	wm.open(main.world, main.get_node("Logic/Objects/Player1"), mm.texture)

	var icons := WorldMap.icon_ids()
	check(icons.size() == 6, "world map provides 6 pin icons")
	for i in WorldMap.MAX_PINS:
		var added := wm.add_pin(Vector2i(10 + i * 8, 20 + i * 5), "Site %d" % (i + 1), icons[i % icons.size()])
		check(added, "pin %d/%d added" % [i + 1, WorldMap.MAX_PINS])
	check(wm.pin_count() == WorldMap.MAX_PINS, "world map holds 12 pins")
	check(mm.pins.size() == WorldMap.MAX_PINS, "corner minimap stays synced with world map pins")
	check(not wm.add_pin(Vector2i(200, 200), "Too many", "marker"), "13th pin is rejected by 12-pin cap")
	check(wm.pin_count() == WorldMap.MAX_PINS, "pin count stays capped at 12")

	check(wm.rename_pin(0, "Iron Ridge"), "pin 0 can be renamed")
	check(not wm.rename_pin(0, "   "), "blank rename is rejected")
	check(str(wm.pins[0].name) == "Iron Ridge", "renamed pin keeps new name")
	check(wm.set_pin_icon(0, "danger"), "pin 0 icon can be changed to danger")
	check(str(wm.pins[0].icon) == "danger", "pin 0 keeps updated icon")
	check(not wm.set_pin_icon(0, "nonexistent"), "invalid icon id is rejected")

	# Persist via SaveSystem and round-trip into a fresh load.
	var data: Dictionary = main.save_data()
	check(SaveSystem.write(1, data) == OK, "save with map pins writes to slot 1")
	var loaded := SaveSystem.read(1)
	check((loaded.get("map_pins", []) as Array).size() == WorldMap.MAX_PINS, "SaveSystem reads back all 12 map pins")
	wm.load_pins(loaded.get("map_pins", []))
	check(wm.pin_count() == WorldMap.MAX_PINS and str(wm.pins[0].name) == "Iron Ridge" and str(wm.pins[0].icon) == "danger",
		"reloaded pins keep count, name, and icon")
	check((wm.pins[0].cell as Vector2i) == Vector2i(10, 20), "reloaded pin keeps exact cell")

	# Delete a pin and confirm cap frees a slot.
	check(wm.remove_pin(1), "pin 1 can be deleted")
	check(wm.pin_count() == WorldMap.MAX_PINS - 1, "deleting reduces pin count to 11")
	check(wm.add_pin(Vector2i(99, 88), "New Base", "home"), "deleting frees a slot for a new pin")
	check(wm.pin_count() == WorldMap.MAX_PINS, "pin count returns to 12")

	# Legacy save without map_pins loads cleanly with 0 pins.
	var legacy := {"world": {"seed": 42}, "players": [], "summary": {"day": 1, "minutes": 480, "buildings": 1, "settlers": 0}}
	var legacy_file := FileAccess.open(SaveSystem.slot_path(2), FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(legacy))
	legacy_file.close()
	var legacy_loaded := SaveSystem.read(2)
	check(legacy_loaded.has("map_pins") and (legacy_loaded.get("map_pins", [1]) as Array).is_empty(),
		"legacy save without map_pins loads cleanly with empty array")
	wm.load_pins(legacy_loaded.get("map_pins", []))
	check(wm.pin_count() == 0 and mm.pins.is_empty(), "loading legacy save clears pins on WorldMap and Minimap")

	wm.close()
	check(not GameSession.typing, "closing WorldMap leaves GameSession.typing false")
	_clear_test_saves()
	main.queue_free()
	await get_tree().process_frame


## Click-to-centre (#374): minimap click, pin click, WorldMap click/drag, and return-to-follow on move.
func _test_minimap_camera_jump() -> void:
	print("Minimap camera jump")
	var main := await _fresh_run()
	var hud: Node = main.hud
	var world: World = main.world
	var p1: Player = main.get_node("Logic/Objects/Player1")
	var cam: CameraRig = main.camera
	var mm: Minimap = hud.minimap
	var wm: WorldMap = hud.world_map
	while not mm.is_ready():
		await get_tree().process_frame

	cam.snap_to_target()
	var start_focus := cam.focus_px()
	var jumped: Array[Vector2i] = []
	mm.jump_requested.connect(func(cell: Vector2i) -> void: jumped.append(cell))

	# 1. Left-click on the corner minimap centres the camera on the clicked cell.
	var target_cell := Vector2i(140, 110)
	var click_pos := mm.cell_to_local(target_cell)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = click_pos
	mm._gui_input(press)
	check(jumped.size() == 1 and jumped[0] == target_cell, "minimap click emits jump_requested for clicked cell")
	check(cam.is_panning(), "minimap click activates camera pan hold")
	for _i in 60:
		cam._process(1.0 / 60.0)
	var expected_px := world.center_of(target_cell)
	check(cam.focus_px().distance_to(expected_px) < World.TILE,
		"camera centres on minimap clicked cell (got %s, want %s)" % [cam.focus_px(), expected_px])
	check(cam.focus_px().distance_to(start_focus) > World.TILE * 2.0,
		"camera moved away from player after minimap click")

	# 2. Moving the player returns the camera to follow the player immediately.
	p1.velocity = Vector2(120.0, 0.0)
	cam._process(1.0 / 60.0)
	check(not cam.is_panning(), "player movement cancels minimap pan hold")
	for _i in 60:
		cam._process(1.0 / 60.0)
	p1.velocity = Vector2.ZERO
	check(cam.focus_px().distance_to(p1.global_position) < World.TILE,
		"camera returns to follow player after moving (got %s, want %s)" % [cam.focus_px(), p1.global_position])

	# 2b. Default centre_on hold (e.g. alert_strip) stays held when the player moves.
	cam.centre_on(world.center_of(target_cell))
	p1.velocity = Vector2(120.0, 0.0)
	cam._process(1.0 / 60.0)
	check(cam.is_panning(), "default centre_on hold stays held when player moves")
	p1.velocity = Vector2.ZERO

	# 3. Clicking near a pin on the minimap snaps to that exact pin cell.
	var pin_cell := Vector2i(90, 150)
	wm.open(world, p1, mm.texture)
	wm.add_pin(pin_cell, "South Site", "star")
	wm.close()
	var near_pin := InputEventMouseButton.new()
	near_pin.button_index = MOUSE_BUTTON_LEFT
	near_pin.pressed = true
	near_pin.position = mm.cell_to_local(pin_cell) + Vector2(3.0, -2.0)
	mm._gui_input(near_pin)
	check(jumped.size() == 2 and jumped[1] == pin_cell, "clicking near a minimap pin snaps to the pin cell")

	# 4. WorldMap: drag pans without jumping; clicking a pin centres the camera there.
	var wm_jumped: Array[Vector2i] = []
	wm.jump_requested.connect(func(cell: Vector2i) -> void: wm_jumped.append(cell))
	wm.open(world, p1, mm.texture)
	wm.set_zoom(2.0)
	var drag_start := InputEventMouseButton.new()
	drag_start.button_index = MOUSE_BUTTON_LEFT
	drag_start.pressed = true
	drag_start.position = WorldMap.MAP_ORIGIN + WorldMap.MAP_AREA * 0.5
	wm._gui_input(drag_start)
	var drag_move := InputEventMouseMotion.new()
	drag_move.position = drag_start.position + Vector2(40.0, 0.0)
	wm._gui_input(drag_move)
	var drag_end := InputEventMouseButton.new()
	drag_end.button_index = MOUSE_BUTTON_LEFT
	drag_end.pressed = false
	drag_end.position = drag_move.position
	wm._gui_input(drag_end)
	check(wm_jumped.is_empty(), "dragging WorldMap pans without triggering camera jump")

	wm.set_zoom(1.0)
	var pin_map_pos := wm.cell_to_map(pin_cell)
	var pin_down := InputEventMouseButton.new()
	pin_down.button_index = MOUSE_BUTTON_LEFT
	pin_down.pressed = true
	pin_down.position = pin_map_pos
	wm._gui_input(pin_down)
	var pin_up := InputEventMouseButton.new()
	pin_up.button_index = MOUSE_BUTTON_LEFT
	pin_up.pressed = false
	pin_up.position = pin_map_pos
	wm._gui_input(pin_up)
	check(wm_jumped.size() == 1 and wm_jumped[0] == pin_cell, "clicking a pin on WorldMap jumps camera to that pin")
	for _i in 60:
		cam._process(1.0 / 60.0)
	check(cam.focus_px().distance_to(world.center_of(pin_cell)) < World.TILE,
		"camera centres on clicked WorldMap pin")

	# 5. Clicking empty WorldMap canvas jumps camera to that cell.
	var empty_cell := Vector2i(170, 70)
	var empty_pos := wm.cell_to_map(empty_cell)
	var e_down := InputEventMouseButton.new()
	e_down.button_index = MOUSE_BUTTON_LEFT
	e_down.pressed = true
	e_down.position = empty_pos
	wm._gui_input(e_down)
	var e_up := InputEventMouseButton.new()
	e_up.button_index = MOUSE_BUTTON_LEFT
	e_up.pressed = false
	e_up.position = empty_pos
	wm._gui_input(e_up)
	check(wm_jumped.size() == 2 and wm_jumped[1] == empty_cell, "clicking WorldMap canvas jumps camera to clicked cell")

	wm.close()
	main.queue_free()
	await get_tree().process_frame
