extends "res://tests/test_base.gd"
## World map texture built off the main thread (#370).


func run() -> bool:
	await _test_map_texture_async()
	await _test_corner_minimap()
	await _test_world_map()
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
	check(minimap.texture != null and minimap.texture.get_width() == WorldGen.SIZE and minimap.texture.get_height() == WorldGen.SIZE,
		"map texture matches WorldGen.SIZE (%dx%d)" % [WorldGen.SIZE, WorldGen.SIZE])
	check(total_ms < 1000.0, "map texture built in under 1 s (total %.2f ms, build %.2f ms)" % [total_ms, minimap.build_ms])
	check(max_frame_ms <= 33.0, "no frame over 33 ms while building (max %.2f ms)" % max_frame_ms)

	# Verify pixel colours match WorldGen regions at ocean corner (0,0) and spawn_cell.
	var img := minimap.texture.get_image()
	var corner_reg: int = gen.regions[0]
	var corner_want: Color = Minimap.REGION_COLORS.get(corner_reg, Minimap.FALLBACK_COLOR)
	var corner_got := img.get_pixel(0, 0)
	check(corner_got.is_equal_approx(corner_want), "corner pixel matches WorldGen region colour")
	var sc := gen.spawn_cell
	var spawn_reg: int = gen.regions[sc.y * WorldGen.SIZE + sc.x]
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

	main.queue_free()
	await get_tree().process_frame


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
