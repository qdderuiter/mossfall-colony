extends RefCounted
## What the two parts of this folder share. It declares no row, so the world makes no part of it.

var world: World
var loaded := {}
var buildings_at_load := -1
var setups_on_main := 0
var setups_on_worker := 0
var ticks: Array[float] = []  # the delta of each `update`


func setup(p_world: World) -> void:
	world = p_world
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		setups_on_main += 1
	else:
		setups_on_worker += 1


func update(delta: float) -> void:
	ticks.append(delta)


func to_save() -> Dictionary:
	return {"n": 7}


func from_save(d: Dictionary) -> void:
	loaded = d
	buildings_at_load = world.buildings.size()
