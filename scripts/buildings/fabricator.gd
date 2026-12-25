class_name Fabricator
extends Machine
## Parts recipes: frames, circuits, hull panels, power cells, focus lenses.


func _work_rate() -> float:
	return super() * Charter.rate_in(world, Charter.WORKSHOP)
