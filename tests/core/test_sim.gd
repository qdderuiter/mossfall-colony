extends "res://tests/test_base.gd"
## Fast subset of the production simulation.


func run() -> bool:
	await _test_sim()
	return true


## The fast part of tests/production_sim.gd: by-hand and spire targets and a 2-minute drill + hub + smelter line.
func _test_sim() -> void:
	print("Production simulation (fast subset)")
	var sim := ProductionSim.new()
	sim.autorun = false
	add_child(sim)
	sim.check_by_hand()
	sim.check_spire_estimate()
	await sim.run_line(2.0)
	failures += sim.failures
	sim.queue_free()
	await get_tree().process_frame
