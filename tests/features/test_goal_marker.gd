extends "res://tests/test_base.gd"
## #989: the world marker for the current goal. One function per acceptance bullet, one for what the issue left open.

const BEFORE_HANDS_OFF: Array[String] = ["mine_regolith", "mine_iron", "build_smelter", "wire_smelter", "first_plate", "build_drill", "build_hub"]
const ZOOM_OUT := 0.75


func run() -> bool:
	print("Goal marker")
	await _test_on_screen()
	await _test_off_screen()
	await _test_no_place_and_done()
	await _test_status_tags()
	await _test_menus_and_coop()
	return true


func _test_on_screen() -> void:
	var main := await _run_at(BEFORE_HANDS_OFF)
	var world: World = main.world
	var p: Player = main.coop.player(1)
	var marker: GoalMarker = main.hud.goal_marker
	world.place_building("drone_hub", _spot_near(world, "drone_hub", world.cell_of(p.global_position) + Vector2i(8, -2)))
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.cell_of(p.global_position) + Vector2i(3, -1)))
	await _settle(main)
	var cam: Camera3D = main.camera
	var roof := cam.unproject_position(Space.to_3d(hub.global_position, world.terrain_view.height_at_px(hub.global_position)))
	var shown := [marker.state, marker.title, marker.detail]
	var above := marker.diamond.y < roof.y and absf(marker.diamond.x - roof.x) < 1.0 and marker.tag.end.y < marker.diamond.y
	for i in 3:
		world.goal_event.emit(Goals.STORED_PLATE, 1)
	await _settle(main)
	check(shown == [GoalMarker.State.ON_SCREEN, "Drone hub", "0 / 10"] and above and marker.target == hub.global_position and marker.detail == "3 / 10",
		"with 'hands_off' current, a diamond and 'Drone hub 0 / 10' sit above the nearest hub and follow the count (%s, %s)" % [shown, marker.detail])
	main.queue_free()
	await get_tree().process_frame


func _test_off_screen() -> void:
	var main := await _run_at(BEFORE_HANDS_OFF)
	var world: World = main.world
	var p: Player = main.coop.player(1)
	var marker: GoalMarker = main.hud.goal_marker
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.gen.spawn_cell + Vector2i(3, -1)))
	var view := get_viewport().get_visible_rect()
	var bad: Array[String] = []
	# the hub to the left, right, above and below, and behind the goal line, the minimap and the bars
	for away: Vector2 in [Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40), Vector2(30, 17), Vector2(-30, -17), Vector2(30, -17)]:
		p.global_position = hub.global_position + away * World.TILE
		await _settle(main)
		var symbols: Array[Rect2] = [marker.tag, Rect2(marker.arrow - Vector2.ONE * 8.0, Vector2.ONE * 16.0), Rect2(marker.diamond - GoalMarker.DIAMOND * 0.5, GoalMarker.DIAMOND)]
		var inside := symbols.all(func(r: Rect2) -> bool: return view.encloses(r))
		var clear := symbols.all(func(r: Rect2) -> bool: return marker.hud_rects().all(func(h: Rect2) -> bool: return not h.intersects(r)))
		var aim: Vector2 = (main.camera as Camera3D).unproject_position(Space.to_3d(hub.global_position, world.terrain_view.height_at_px(hub.global_position) + GoalMarker.AIM_M))
		var points := marker.arrow_dir.dot((aim - marker.arrow).normalized()) > 0.99
		var metres := "%d m" % roundi(p.global_position.distance_to(hub.global_position) * Space.PX_TO_M)
		if not (marker.state == GoalMarker.State.OFF_SCREEN and inside and clear and points and marker.detail == metres):
			bad.append("%s state %d inside %s clear %s points %s '%s' vs '%s'" % [away, marker.state, inside, clear, points, marker.detail, metres])
	check(bad.is_empty() and marker.hud_rects().size() >= 3,
		"with the hub out of view the marker stays on screen, clear of the HUD, points at it and shows whole metres (%s)" % ", ".join(bad))
	main.queue_free()
	await get_tree().process_frame


func _test_no_place_and_done() -> void:
	var main := await _run_at(["mine_regolith", "mine_iron", "build_smelter", "wire_smelter"])
	var world: World = main.world
	var tracker: GoalTracker = main.goals
	var p: Player = main.coop.player(1)
	var marker: GoalMarker = main.hud.goal_marker
	await _settle(main)
	var no_machine: bool = tracker.next_goal().id == "first_plate" and marker.state == GoalMarker.State.HIDDEN
	for id in ["first_plate", "build_drill", "build_hub", "hands_off", "build_crate", "build_solar", "build_battery"]:
		tracker.done[id] = 1.0
	world.place_building("drone_hub", _spot_near(world, "drone_hub", world.cell_of(p.global_position) + Vector2i(3, -1)))
	await _settle(main)
	var no_place: bool = tracker.next_goal().id == "night_power" and marker.state == GoalMarker.State.HIDDEN
	tracker.done.erase("hands_off")
	await _settle(main)
	for i in 10:
		world.goal_event.emit(Goals.STORED_PLATE, 1)
	await _settle(main)
	var ticked: bool = tracker.is_done("hands_off") and marker.state == GoalMarker.State.DONE and not marker.tag.has_area()
	main.hud.goal_overlay.toasts[0].chapter = 2
	await _settle(main)
	check(no_machine and no_place and ticked and marker.state == GoalMarker.State.HIDDEN,
		"no marker for 'night_power' or a missing smelter; a finished goal gets a tick, hidden under a chapter title (%s %s %s)" % [no_machine, no_place, ticked])
	main.queue_free()
	await get_tree().process_frame


## A status tag that meets the marker gives way; one away from it is painted.
func _test_status_tags() -> void:
	var main := await _run_at(["mine_regolith", "mine_iron", "build_smelter", "wire_smelter"])
	var world: World = main.world
	var p: Player = main.coop.player(1)
	var marker: GoalMarker = main.hud.goal_marker
	var lamps := GameSettings.machine_lamps
	GameSettings.machine_lamps = false  # a lamp would stand in for the status tag
	var near := world.place_building("smelter", _spot_near(world, "smelter", world.cell_of(p.global_position) + Vector2i(3, -1)))
	var other := world.place_building("smelter", _spot_near(world, "smelter", world.cell_of(p.global_position) + Vector2i(-4, 2)))
	(main.camera as CameraRig).base_zoom = ZOOM_OUT  # far enough out for the smelter's status tag to reach the marker
	await _settle(main)
	await get_tree().process_frame
	var painted: Array = main.hud.painted_tags.filter(func(t: Dictionary) -> bool: return t.status)
	var cam: Camera3D = main.camera
	var over := func(b: Building) -> bool:
		var at := cam.unproject_position(Space.to_3d(b.global_position, world.terrain_view.height_at_px(b.global_position) + main.hud.STATUS_TAG_M))
		return painted.any(func(t: Dictionary) -> bool: return (t.at as Vector2).distance_to(at) < 1.0)
	check(marker.target == near.global_position and not over.call(near) and over.call(other),
		"the status tag that meets the goal marker is not painted, the one away from it is (%s)" % [painted.map(func(t: Dictionary) -> String: return t.text)])
	GameSettings.machine_lamps = lamps
	main.queue_free()
	await get_tree().process_frame


## Menus hide the marker, and a friend on another machine does not move it.
func _test_menus_and_coop() -> void:
	var main := await _run_at(BEFORE_HANDS_OFF)
	var world: World = main.world
	var p: Player = main.coop.player(1)
	var marker: GoalMarker = main.hud.goal_marker
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.cell_of(p.global_position) + Vector2i(3, -1)))
	var hidden: Array[bool] = []
	GameSession.menu_open = true
	await _settle(main)
	hidden.append(marker.state == GoalMarker.State.HIDDEN)
	GameSession.menu_open = false
	GameSession.map_open = true
	await _settle(main)
	hidden.append(marker.state == GoalMarker.State.HIDDEN)
	GameSession.map_open = false
	p.build_state = Player.BuildState.MENU
	await _settle(main)
	hidden.append(marker.state == GoalMarker.State.HIDDEN)
	p.build_state = Player.BuildState.NONE
	var friend := _join_friend(main)
	friend.global_position = hub.global_position
	p.global_position = hub.global_position + Vector2(40, 0) * World.TILE
	await _settle(main)
	var own := marker.detail == "%d m" % roundi(40.0 * World.TILE * Space.PX_TO_M)
	check(hidden == [true, true, true] and own,
		"the marker hides for menus and the map, and measures from this screen's colonist (%s %s)" % [hidden, marker.detail])
	main.queue_free()
	await get_tree().process_frame


## A fresh run with `done` already ticked off.
func _run_at(done: Array) -> Node:
	var main := await _fresh_run()
	for id: String in done:
		main.goals.done[id] = 1.0
	return main


## Lets the camera jump to the player and the marker look again.
func _settle(main: Node) -> void:
	(main.camera as CameraRig).snap_to_target()
	await get_tree().create_timer(GoalMarker.SEARCH_SECONDS + 0.1).timeout
	await get_tree().process_frame
