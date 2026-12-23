extends "res://tests/test_base.gd"
## A paused game freezes the world.


func run() -> bool:
	await _test_paused_world()
	return true


## The `node_name` model node the views turn for building `b`.
func _spinner(views: StopgapViews, b: Building, node_name: String) -> Node3D:
	for sp: Dictionary in views.buildings._spinners[b]:
		if sp.name == node_name:
			return sp.node
	return null


## Pause (#343): every moving thing is started, then the world is paused for 120 frames and must not change.
func _test_paused_world() -> void:
	print("Paused world")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	var p: Player = main.get_node("Logic/Objects/Player1")
	GameClock.set_speed_index(1)
	var hab := world.place_building("habitat", _spot_near(world, "habitat", world.gen.spawn_cell)) as Habitat
	var settler := world.colony.spawn_settler(hab)
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.gen.spawn_cell))
	await get_tree().process_frame
	var drone: Drone = hub.drones[0]
	var far := p.global_position + Vector2(2000, 0)
	drone.global_position = far  # it now flies home
	var pickup := preload("res://scripts/world/pickup.gd").new()
	pickup.item_id = "regolith"
	pickup.global_position = far
	main.objects.add_child(pickup)
	PlacePulse.spawn(world, hab)
	var pulse: PlacePulse = world.terrain_view.get_children().filter(func(n: Node) -> bool: return n is PlacePulse).back()
	p.inventory.add(Fishing.ROD)
	p.fishing.cast(world.cell_of(p.global_position) + Vector2i(3, 0))
	var iron: Array = world.gen.deposits.keys().filter(func(c: Vector2i) -> bool:
		return world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "")
	var drill := world.place_building("drill", iron[0]) as Drill
	var turbine := world.place_building("wind_turbine", _spot_near(world, "wind_turbine", world.gen.spawn_cell))
	var bit := _spinner(views, drill, "anim_drill_bit")
	var rotor := _spinner(views, turbine, WindTurbine.ROTOR_NODE)
	var bit_start := bit.transform
	var rotor_start := rotor.transform
	Input.action_press("p1_right")
	for i in 10:
		await get_tree().physics_frame
	main.juice.emit_chunks(far, Color.GRAY)
	main.juice.record_pickup("regolith", 1, p, false)
	await get_tree().process_frame

	check(bit.transform != bit_start and rotor.transform != rotor_start, "the drill and the turbine spin before the pause")

	GameClock.set_speed_index(0)
	await get_tree().process_frame  # let every node see the pause once
	await get_tree().physics_frame
	var player_anim: AnimationPlayer = views._players[p].anim
	var settler_anim: AnimationPlayer = views._settlers[settler].anim
	var state := func() -> Dictionary:
		return {"player": p.global_position, "facing": views._players[p].model.rotation,
			"player_pose": [player_anim.current_animation, player_anim.current_animation_position],
			"settler": settler.global_position, "settler_model": views._settlers[settler].model.transform,
			"settler_pose": [settler_anim.current_animation, settler_anim.current_animation_position],
			"drone": [drone.global_position, drone.cargo], "pickup": [pickup.global_position, pickup.height, pickup.age],
			"chunks": [main.juice.active_chunk_count(), main.juice.chunk_position_at(0)],
			"labels": main.juice.floating_labels().map(func(f: Dictionary) -> float: return f.age),
			"pulse": [pulse._age, pulse._mat.albedo_color, pulse._quads[0].global_position],
			"float": views._floats[p].position,
			"drill_bit": bit.transform, "turbine_rotor": rotor.transform, "water_and_wind": GameClock.anim_time,
			"goal_poll": main.goals._poll, "clock": GameClock.elapsed}
	var before: Dictionary = state.call()
	check(before.chunks[0] > 0 and before.labels.size() > 0, "chunks and a floating label are in flight when paused")
	for i in 120:
		await get_tree().process_frame
		await get_tree().physics_frame
	var after: Dictionary = state.call()
	for key: String in before:
		check(before[key] == after[key], "paused for 120 frames: %s is unchanged" % key)

	var strip: AlertStrip = main.hud.alert_strip
	GameSettings.muted_alerts.clear()
	var drill_alert := func() -> bool: return strip.shown.rows.any(func(g: Dictionary) -> bool: return g.id == "drill_full")
	check(not drill_alert.call(), "no drill alert while the drill has room")
	drill.storage.add(drill.item_id(), Drill.CAPACITY)
	await get_tree().create_timer(AlertStrip.SCAN_SECONDS * 2.0).timeout
	check(drill_alert.call(), "the alert strip shows a full drill while paused")
	drill.take_item(drill.item_id(), Drill.CAPACITY)
	await get_tree().create_timer(AlertStrip.SCAN_SECONDS * 2.0).timeout
	check(not drill_alert.call(), "and clears it while paused")
	await get_tree().physics_frame  # a timer ends late in a frame; resume from the same point as the loop above

	GameClock.set_speed_index(1)
	await get_tree().physics_frame
	await get_tree().process_frame
	var resumed: Dictionary = state.call()
	check(resumed.player.x > after.player.x and resumed.player.x - after.player.x < Player.SPEED * 0.1,
		"unpausing walks on from the same spot, without a jump")
	check(resumed.drone[0] != after.drone[0] and resumed.drone[0].distance_to(after.drone[0]) < Drone.SPEED * 0.1,
		"the drone flies on from the same spot, without a jump")
	check(resumed.water_and_wind > after.water_and_wind and resumed.water_and_wind - after.water_and_wind < 0.1,
		"the water and wind clock runs on without a jump")
	check(player_anim.speed_scale == 1.0, "the colonist animates again")
	check(resumed.drill_bit != after.drill_bit and resumed.turbine_rotor != after.turbine_rotor,
		"the drill and the turbine spin again")
	GameClock.set_speed_index(1)
	var t := GameClock.anim_time
	await get_tree().process_frame
	await get_tree().process_frame
	var anim_dt := GameClock.anim_time - t
	check(anim_dt > 0.01 and anim_dt < 0.05, "1x speed advances the water and wind at real pace (%.4f s)" % anim_dt)
	GameClock.set_speed_index(0)
	var effects := world.terrain_view.get_child_count()
	PlacePulse.spawn(world, hab)
	check(world.terrain_view.get_child_count() == effects, "a paused game starts no placement pulse")
	Input.action_release("p1_right")

	p.fishing.stop()
	Input.action_press("p1_build")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_build")
	check(p.build_state == Player.BuildState.MENU, "the build dock still opens while paused")
	Input.action_press("p1_cancel")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("p1_cancel")
	check(p.build_state == Player.BuildState.NONE and not main.pause_menu.is_open, "and cancel closes it")
	main.pause_menu.open()
	await get_tree().process_frame
	before = state.call()
	for i in 10:
		await get_tree().process_frame
	check(state.call().player_pose == before.player_pose and GameClock.anim_time == before.water_and_wind,
		"the pause menu freezes the world too")
	var zoom: float = main.camera.zoom
	main.camera.base_zoom += 0.5
	await get_tree().process_frame
	check(main.camera.zoom > zoom, "the camera still zooms while paused")
	main.pause_menu.close()
	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)
