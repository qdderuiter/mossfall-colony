extends "res://tests/test_base.gd"
## Drill head rotation checks on the actual `anim_drill_bit` node (#362).


func run() -> bool:
	await _test_drill_head_spin()
	return true


func _spinner_node(views: StopgapViews, b: Building, node_name: String) -> Node3D:
	for sp: Dictionary in views._spinners[b]:
		if sp.name == node_name:
			return sp.node as Node3D
	return null


func _test_drill_head_spin() -> void:
	print("Drill head spin")
	var main := await _fresh_run()
	var world: World = main.world
	var views: StopgapViews = main.views
	GameClock.set_speed_index(1)
	world.power.ratio = 1.0

	var cell := Vector2i(-1, -1)
	for c: Vector2i in world.gen.deposits:
		if world.gen.deposits[c].type == "iron" and world.placement_error("drill", c) == "":
			cell = c
			break
	check(cell.x >= 0, "found an iron deposit for the drill")
	var drill := world.place_building("drill", cell) as Drill
	await get_tree().process_frame

	var bit := _spinner_node(views, drill, "anim_drill_bit")
	check(bit != null, "drill model exposes anim_drill_bit")
	check(drill.status_state() == Building.State.RUNNING, "powered drill with room reports RUNNING")

	# Advances while RUNNING and unpaused.
	var rot_before := bit.rotation.y
	for _i in 20:
		views._update_effects(0.05)
	check(not is_equal_approx(bit.rotation.y, rot_before),
		"drill head rotation advances while RUNNING (%.3f -> %.3f)" % [rot_before, bit.rotation.y])

	# Does not advance while paused.
	GameClock.set_speed_index(0)
	var rot_paused := bit.rotation.y
	for _i in 20:
		views._update_effects(0.05)
	check(bit.rotation.y == rot_paused,
		"drill head rotation stays frozen while paused (%.3f)" % bit.rotation.y)

	# Stops advancing after ease-out when unpowered (NO_POWER).
	GameClock.set_speed_index(1)
	world.power.ratio = 0.0
	check(drill.status_state() == Building.State.NO_POWER, "unpowered drill reports NO_POWER")
	for _i in 20:
		views._update_effects(0.05)
	var rot_stopped := bit.rotation.y
	for _i in 20:
		views._update_effects(0.05)
	check(bit.rotation.y == rot_stopped,
		"drill head stops advancing when NO_POWER (%.3f)" % bit.rotation.y)

	# Resumes advancing when powered again.
	world.power.ratio = 1.0
	check(drill.status_state() == Building.State.RUNNING, "re-powered drill reports RUNNING")
	for _i in 20:
		views._update_effects(0.05)
	check(not is_equal_approx(bit.rotation.y, rot_stopped),
		"drill head resumes advancing when RUNNING again (%.3f -> %.3f)" % [rot_stopped, bit.rotation.y])

	# Stops advancing after ease-out when output is full (OUTPUT_FULL).
	drill.storage.add(drill.item_id(), Drill.CAPACITY)
	check(drill.status_state() == Building.State.OUTPUT_FULL, "full drill reports OUTPUT_FULL")
	for _i in 20:
		views._update_effects(0.05)
	var rot_full := bit.rotation.y
	for _i in 20:
		views._update_effects(0.05)
	check(bit.rotation.y == rot_full,
		"drill head stops advancing when OUTPUT_FULL (%.3f)" % bit.rotation.y)

	main.queue_free()
	await get_tree().process_frame
	GameClock.set_speed_index(0)
