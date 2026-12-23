extends "res://tests/features/test_mover_stream.gd"
## Photo mode (#240): pause and camera restore, the 2x PNG, the filters, the hidden HUD and no input leaking.

const PHOTO_DIR := "user://test_saves/photos"
const HELD_FRAMES := 20
const RANGE_FADE_SECONDS := 0.5  # the Z overlay fades in 1 / TerrainView.ZONE_FADE_SPEED = 0.25 s


func _run_tests() -> bool:
	var old_dir := PhotoMode.dir
	PhotoMode.dir = PHOTO_DIR
	var main := await _fresh_run()
	var photo: PhotoMode = main.photo_mode
	_test_restore(main, photo)
	_test_saved_png(photo)
	_test_filters(photo)
	await _test_hidden_hud(main, photo)
	await _test_hidden_ranges(main, photo)
	await _test_no_leak(main, photo)
	await _test_online(main, photo)
	await _end_run(main)
	NetSession.of(get_tree()).close()
	GameClock.set_speed_index(0)
	PhotoMode.dir = old_dir
	return true


func _test_restore(main: Node, photo: PhotoMode) -> void:
	print("Photo mode restores pause and camera (#240)")
	var cam: CameraRig = main.camera
	var results: Array[bool] = []
	for speed: int in [2, 0]:
		GameClock.set_speed_index(speed)
		var before := [cam.transform, cam.size]
		_press(KEY_F12)
		var held := photo.is_open and GameClock.is_paused()
		cam.photo_orbit(Vector2(70.0, 15.0))
		cam.photo_roll_by(12.0)
		cam.photo_zoom_by(1.8)
		cam.photo_pan(Vector2.RIGHT, 1.0)
		var moved := not cam.transform.is_equal_approx(before[0])
		_press(KEY_ESCAPE)
		results.append(held and moved and not photo.is_open and GameClock.speed_index == speed
				and cam.transform.is_equal_approx(before[0]) and is_equal_approx(cam.size, before[1])
				and cam.attributes == null and not main.pause_menu.is_open and not GameSession.menu_open)
	check(results == [true, true], "F12 and Esc restore the pause state (running and paused) and the camera (%s)" % [results])


func _test_saved_png(photo: PhotoMode) -> void:
	print("Saved photo (#240)")
	var window := get_window().size
	photo.open()
	var path := photo.save_photo(Image.create(window.x, window.y, false, Image.FORMAT_RGBA8))
	var saved := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	check(path.begins_with(PHOTO_DIR) and saved != null and saved.get_width() == window.x * 2,
		"the PNG exists with width 2x the window (%s, window %d, saved %d)" % [path, window.x, 0 if saved == null else saved.get_width()])
	photo.close()
	DirAccess.remove_absolute(path)


func _test_filters(photo: PhotoMode) -> void:
	print("Photo filters (#240)")
	photo.open()
	var tints := {}
	var names: Array[String] = []
	for i in 3:
		_press(KEY_TAB)
		tints[photo._material.get_shader_parameter("tint")] = true
		names.append(str(PhotoMode.FILTERS[photo.filter_index].name))
	check(names == ["Warm", "Cool", "Golden hour"] and tints.size() == 3 and not tints.has(Vector3.ONE),
		"Tab applies three filters, each with its own colour tint (%s)" % [names])
	photo.set_filter(0)
	photo.close()


func _test_hidden_hud(main: Node, photo: PhotoMode) -> void:
	print("Photo mode hides the HUD (#240)")
	var hud: CanvasLayer = main.hud
	photo.open()
	var shown := main.find_children("*", "CanvasLayer", true, false).filter(
			func(n: Node) -> bool: return (n as CanvasLayer).visible and (n as CanvasLayer).layer > 0 and n.get_parent() != photo)
	var hidden: bool = not hud.visible and not main.status_lamps.visible and shown.is_empty()
	photo.close()
	check(hidden and hud.visible and main.status_lamps.visible,
		"the HUD and markers are hidden in photo mode and back after it (still shown: %s)" % [shown])
	await _test_hidden_per_frame(main, photo)


## The placement ghost and the FPS readout set their own visibility every frame, so they are checked a frame later.
func _test_hidden_per_frame(main: Node, photo: PhotoMode) -> void:
	var player: Player = main.coop.player(1)
	var ghost: BuildGhost = get_tree().get_nodes_in_group("build_ghosts")[0]
	var counter: FpsCounter = InputSetup.find_children("*", "CanvasLayer", false, false).filter(
			func(n: Node) -> bool: return n is FpsCounter)[0]
	var fps_setting := GameSettings.show_fps
	GameSettings.show_fps = true
	player.start_placing("crate")
	await _frames(1)
	var before := ghost.visible and counter.visible
	photo.open()
	await _frames(1)
	var during := not ghost.visible and not counter.visible
	photo.close()
	await _frames(1)
	check(before and during and ghost.visible and counter.visible,
		"the placement ghost and the FPS readout stay out of photo mode and come back after it (%s)" % [[before, during, ghost.visible, counter.visible]])
	player.close_build()
	GameSettings.show_fps = fps_setting


## Both drone hub range outlines (#715): around a targeted hub, and on the ground under the Z overlay.
func _test_hidden_ranges(main: Node, photo: PhotoMode) -> void:
	print("Photo mode hides the drone hub ranges (#715)")
	var world: World = main.world
	var tv: TerrainView = world.terrain_view
	var player: Player = main.coop.player(1)
	var cell := _spot_near(world, "drone_hub", world.gen.spawn_cell)
	var hub := world.place_building("drone_hub", cell)
	player.target_cell = cell  # the clock is stopped, so nothing moves the target again
	tv.zone_overlay_user = true
	var shown := func() -> Array:
		var ring: Node3D = main.views.drones._rings.get(hub)
		return [ring != null and ring.visible, tv.range_overlay > 0.0]
	await _seconds(RANGE_FADE_SECONDS)
	var before: Array = shown.call()
	photo.open()
	await _frames(1)  # no wait for the fade: a picture can be saved at once
	var during: Array = shown.call()
	photo.close()
	await _seconds(RANGE_FADE_SECONDS)
	var after: Array = shown.call()
	check(before == [true, true] and during == [false, false] and after == [true, true],
		"no drone hub range outline shows in photo mode, and both return on exit (%s)" % [[before, during, after]])
	tv.zone_overlay_user = false
	world.remove_building(cell)


## Lets the ground overlay finish its fade, which runs on frame time and not on frame count.
func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout
	await _frames(1)


func _test_no_leak(main: Node, photo: PhotoMode) -> void:
	print("Photo mode input (#240)")
	var player: Player = main.coop.player(1)
	GameClock.set_speed_index(1)
	await _frames(HELD_FRAMES)
	photo.open()
	var at := player.global_position
	var yaw: float = main.camera.target_yaw_deg
	Input.action_press("p1_right")
	await _frames(HELD_FRAMES)
	Input.action_release("p1_right")
	for code: Key in [KEY_B, KEY_P, KEY_2, KEY_Q, KEY_M, KEY_F5, KEY_F9]:
		_press(code)
	await _frames(2)
	var quiet: bool = photo.is_open and player.global_position.is_equal_approx(at) and player.build_state == Player.BuildState.NONE \
			and GameClock.speed_index == 0 and main.camera.target_yaw_deg == yaw and not main.hud.world_map.is_open
	photo.close()
	check(quiet and GameClock.speed_index == 1,
		"moving, building, clock, camera, map and save keys do nothing to the game in photo mode")


func _test_online(main: Node, photo: PhotoMode) -> void:
	print("Photo mode online (#240, #596)")
	var session := NetSession.of(get_tree())
	GameClock.set_speed_index(1)
	var joined := session.host_run(main, 0, LOOPBACK) == OK and not (await _client([])).is_empty()
	check(joined, "a client joins the run")
	if not joined:
		return
	photo.open()
	var before := GameClock.elapsed
	await _frames(HELD_FRAMES)
	check(photo.is_open and not GameClock.is_paused() and GameClock.elapsed > before,
		"online, photo mode leaves the other player's clock running")
	photo.close()


## A key tap as the window delivers it.
func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		get_viewport().push_input(event)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame
