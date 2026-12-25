extends RefCounted
## What the two parts of this folder share. It declares no row, so the world makes no part of it.

var world: World
var loaded := {}
var buildings_at_load := -1


func to_save() -> Dictionary:
	return {"n": 7}


func from_save(d: Dictionary) -> void:
	loaded = d
	buildings_at_load = world.buildings.size()
