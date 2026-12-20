extends "res://tests/test_base.gd"
## Camera step rotation, smooth zoom clamping/persistence, screen vs world movement, and edge pan return.


func run() -> bool:
	print("Camera controls")
	var orig_zoom := GameSettings.camera_zoom
	var orig_edge := GameSettings.camera_edge_pan
	var orig_rel := GameSettings.camera_screen_relative_move

	check(InputMap.has_action("camera_rotate_left") and InputMap.has_action("camera_rotate_right"),
		"camera rotation actions are registered in InputMap")

	var rig := CameraRig.new()
	rig.base_zoom = 1.25
	rig.snap_to_target()
	var start_basis := rig.transform.basis

	# 1. Yaw steps of 90 degrees over 0.35 s ease; 4 presses return to start basis
	rig.rotate_step(1)
	rig._process(0.1)
	check(rig.yaw_deg > 0.0 and rig.yaw_deg < 90.0,
		"camera yaw eases smoothly during 0.35 s step (%.1f deg at 0.1 s)" % rig.yaw_deg)
	rig._process(0.35)
	check(is_equal_approx(rig.yaw_deg, 90.0), "single yaw step lands on 90 degrees")
	for _i in 3:
		rig.rotate_step(1)
		rig._process(0.4)
	check(is_equal_approx(rig.yaw_deg, 0.0) and rig.transform.basis.is_equal_approx(start_basis),
		"four 90-degree yaw steps return to the start basis")

	# 2. Zoom clamped 0.8..2.4 with 0.12 s smoothing, persisted in settings
	check(is_equal_approx(CameraRig.ZOOM_MIN, 0.8) and is_equal_approx(CameraRig.ZOOM_MAX, 2.4),
		"camera zoom bounds are 0.8..2.4")
	rig.zoom_by(100.0, true)
	check(is_equal_approx(rig.base_zoom, 2.4) and is_equal_approx(GameSettings.camera_zoom, 2.4),
		"camera zoom clamps to 2.4 and updates settings")
	GameSettings.camera_zoom = 1.0
	GameSettings.load_and_apply()
	check(is_equal_approx(GameSettings.camera_zoom, 2.4),
		"camera zoom persists across settings save/load")
	rig.zoom_by(0.0001, true)
	check(is_equal_approx(rig.base_zoom, 0.8), "camera zoom clamps to 0.8")
	rig.base_zoom = 1.6
	rig.zoom = 1.0
	rig._process(0.02)
	check(rig.zoom > 1.0 and rig.zoom < 1.6,
		"camera zoom interpolates smoothly over 0.12 s (%.3f after 0.02 s)" % rig.zoom)
	for _i in 6:
		rig._process(0.12)
	check(absf(rig.zoom - 1.6) < 0.01, "camera zoom settles at target after smoothing")

	# 3. Movement input respects screen-relative vs world-relative setting
	rig.yaw_deg = 90.0
	rig.target_yaw_deg = 90.0
	GameSettings.camera_screen_relative_move = true
	var scr := rig.map_move_input(Vector2(1.0, 0.0))
	check(scr.distance_to(Vector2(0.0, -1.0)) < 0.001,
		"screen-relative movement rotates right input with camera yaw (%s)" % [scr])
	GameSettings.camera_screen_relative_move = false
	var wrd := rig.map_move_input(Vector2(1.0, 0.0))
	check(wrd.distance_to(Vector2(1.0, 0.0)) < 0.001,
		"world-relative movement ignores camera yaw (%s)" % [wrd])

	# 4. Optional edge pan returns to player after 3 s of moving
	var view := Rect2(Vector2.ZERO, Vector2(1600, 900))
	check(CameraRig.edge_pan_dir(Vector2(4, 450), view).is_equal_approx(Vector2(-1, 0))
		and CameraRig.edge_pan_dir(Vector2(800, 450), view) == Vector2.ZERO,
		"edge_pan_dir triggers near viewport edges only")
	GameSettings.camera_edge_pan = false
	rig.pan_by_screen(Vector2(1.0, 0.0), 0.5)
	rig._process(0.05)
	check(rig._edge_offset.is_zero_approx(), "disabling edge pan clears camera offset")
	var mover := Player.new()
	mover.velocity = Vector2(100.0, 0.0)
	rig.player = mover
	GameSettings.camera_edge_pan = true
	rig.yaw_deg = 0.0
	rig.target_yaw_deg = 0.0
	rig.pan_by_screen(Vector2(1.0, 0.0), 0.5)
	check(rig._edge_offset.x > 0.0, "edge pan offsets the camera when enabled")
	rig._process(1.5)
	check(rig._edge_offset.x > 0.0, "edge pan stays offset before 3 s of movement")
	rig._process(1.6)
	check(rig._edge_offset.is_zero_approx(), "edge pan returns to player after 3 s of movement")
	mover.free()
	rig.free()

	# 5. Rotation yields to Q/E world interactions and open UI states (#227 review fix)
	var main := await _fresh_run()
	var w: World = main.world
	var p: Player = main.get_node("Logic/Objects/Player1")
	var cam: CameraRig = main.camera
	var open_cell := _open_block(w, Vector2i(1, 1), 1)
	p.target_cell = open_cell
	p.build_state = Player.BuildState.NONE
	p.board_open = false
	p.log_open = false
	p.panel_machine = null
	GameSession.menu_open = false
	check(cam._can_rotate() and cam._can_edge_pan(), "camera rotates and edge-pans on open ground with no UI open")
	p.board_open = true
	check(not cam._can_rotate() and not cam._can_edge_pan(), "camera rotation and edge pan suppressed while bulletin board is open")
	p.board_open = false
	p.build_state = Player.BuildState.MENU
	check(not cam._can_rotate() and not cam._can_edge_pan(), "camera rotation and edge pan suppressed while build menu is open")
	p.build_state = Player.BuildState.PLACING
	check(not cam._can_rotate() and cam._can_edge_pan(), "camera rotation suppressed while placing, edge pan still enabled")
	p.build_state = Player.BuildState.NONE
	var crate := w.place_building("crate", open_cell)
	check(crate != null and not cam._can_rotate() and cam._can_edge_pan(), "camera rotation suppressed when facing a building, edge pan still enabled")
	w.remove_building(open_cell)
	var dep_cell: Vector2i = w.gen.deposits.keys()[0]
	p.target_cell = dep_cell
	check(not cam._can_rotate(), "camera rotation suppressed when facing a deposit")
	main.queue_free()
	await get_tree().process_frame

	GameSettings.camera_zoom = orig_zoom
	GameSettings.camera_edge_pan = orig_edge
	GameSettings.camera_screen_relative_move = orig_rel
	GameSettings.save()
	return true
