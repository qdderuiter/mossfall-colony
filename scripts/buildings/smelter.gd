class_name Smelter
extends Machine
## Heat recipes: ore into plates, wire, glass and bars. The load key loads inputs, use collects goods.

const FURNACE_MAT := "emit_furnace"
const FURNACE_IDLE := 0.0  # dark while stopped
const FURNACE_RUNNING := 2.0  # bright glow while actively smelting


## The furnace glows brighter while running a recipe than while idle (#363).
func emission_scale(mat_name: String) -> float:
	if mat_name == FURNACE_MAT:
		return FURNACE_RUNNING if status_state() == State.RUNNING else FURNACE_IDLE
	return super(mat_name)


func _work_rate() -> float:
	return super() * Charter.rate_in(world, Charter.WORKSHOP)
