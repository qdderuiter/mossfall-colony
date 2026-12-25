class_name GrowDome
extends Machine
## Turns water into biomass (one recipe, so the panel only shows status). Faster in fertile ground.


## A jungle bloom speeds the dome up (see `Weather.EVENTS`).
func tend_mult() -> float:
	return super.tend_mult() * Weather.grow_mult_now()


func _work_rate() -> float:
	return super() * Charter.rate_in(world, Charter.GARDEN)
