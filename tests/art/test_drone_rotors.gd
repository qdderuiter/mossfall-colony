extends "res://tests/test_base.gd"
## Drone rotor motion.


func run() -> bool:
	await _test_drone_rotors()
	return true


func _check_rotor_motion(rotors: Array[Node3D], phase: String, moving := true) -> void:
	var angles: Array[float] = []
	for rotor in rotors:
		angles.append(rotor.rotation.y)
	await get_tree().process_frame
	for i in rotors.size():
		var turned := not is_equal_approx(rotors[i].rotation.y, angles[i])
		check(turned == moving, "drone rotor %d during %s" % [i, phase])


func _test_drone_rotors() -> void:
	const FLEET_SIZE := 2
	const ROTORS_PER_DRONE := 4
	const DESTINATION_OFFSET := Vector2i(4, 0)
	const DELIVERY_STEP_SECONDS := 10.0  # longer than either flight to the nearby crate
	var main := await _fresh_run()
	var world: World = main.world
	var hub := world.place_building("drone_hub", _spot_near(world, "drone_hub", world.gen.spawn_cell)) as DroneHub
	var crate := world.place_building("crate", _spot_near(world, "crate", hub.cell + DESTINATION_OFFSET))
	await get_tree().process_frame
	var rotors: Array[Node3D] = []
	var fleet := hub.drones.slice(0, FLEET_SIZE)
	for drone: Drone in fleet:
		var model: Node3D = main.views.drones._drones[drone].node
		for pivot in model.find_children("anim_rotor_*", "Node3D", true, false):
			rotors.append(pivot)
	check(rotors.size() == FLEET_SIZE * ROTORS_PER_DRONE, "two drones expose four rotor pivots each")
	GameClock.set_speed_index(1)
	await _check_rotor_motion(rotors, "hover")
	for drone: Drone in fleet:
		drone.cargo_id = "iron_plate"
		drone.cargo = Drone.CARRY
		drone.dest = crate
	await _check_rotor_motion(rotors, "delivery")
	GameClock.set_speed_index(0)
	await _check_rotor_motion(rotors, "mid-flight pause", false)
	GameClock.set_speed_index(1)
	await _check_rotor_motion(rotors, "resumed delivery")
	for drone: Drone in fleet:
		check(drone.global_position != drone.home and drone.cargo > 0, "loaded drone left home")
		# Skip the rest of the outbound trip so the next live frame exercises return.
		drone._deliver(DELIVERY_STEP_SECONDS)
	check(crate.storage.count("iron_plate") == FLEET_SIZE * Drone.CARRY, "both drones delivered")
	await _check_rotor_motion(rotors, "return")
	GameClock.set_speed_index(0)
	main.queue_free()
	await get_tree().process_frame
