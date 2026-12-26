extends "res://scripts/buildings/crate.gd"
## The crash pod: the colony's home. A big crate that also makes a little power.

const POWER := 6.0


func noun() -> String:
	return "pod"


func can_name() -> bool:
	return false  # the pod is home, not one of the crates a player tells apart


func _on_setup() -> void:
	super._on_setup()


func power_output() -> float:
	return POWER


func is_power_source() -> bool:
	return true


func info_text() -> String:
	return "Crash pod: " + storage_text() + settings_text()
